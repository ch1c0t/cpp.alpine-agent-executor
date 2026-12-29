#include "process.hpp"

#include "crypto.hpp"

#include <array>
#include <cerrno>
#include <chrono>
#include <csignal>
#include <signal.h>
#include <cstring>
#include <fcntl.h>
#include <poll.h>
#include <stdexcept>
#include <system_error>
#include <sys/wait.h>
#include <unistd.h>

namespace {
using Strings = std::vector<std::string>;

void close_fd(int& fd) {
  if (fd >= 0) { ::close(fd); fd = -1; }
}
void make_pipe(int fds[2]) {
  if (::pipe2(fds, O_CLOEXEC) != 0) throw std::system_error(
      errno, std::generic_category(), "create process pipe");
}
void set_nonblock(int fd) {
  const int flags = ::fcntl(fd, F_GETFL);
  if (flags < 0 || ::fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
    throw std::system_error(errno, std::generic_category(),
                            "set process pipe nonblocking");
  }
}
void kill_and_wait(pid_t pid) {
  ::kill(-pid, SIGKILL);
  ::kill(pid, SIGKILL);
  int status = 0;
  while (::waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
}
void child_error(int fd) {
  const int error = errno;
  (void)::write(fd, &error, sizeof(error));
  _exit(127);
}
void record_interrupted(AuditLog& audit, const std::string& id,
                        pid_t pid) {
  audit.record("process_interrupted", {
    {"request_id", id}, {"pid", pid},
    {"reason", "virtio_device_disconnected"}
  });
}

pid_t spawn(const Request& request, int out[2], int err[2]) {
  int exec_pipe[2];
  make_pipe(out);
  try { make_pipe(err); } catch (...) {
    close_fd(out[0]); close_fd(out[1]); throw;
  }
  try { make_pipe(exec_pipe); } catch (...) {
    close_fd(out[0]); close_fd(out[1]);
    close_fd(err[0]); close_fd(err[1]); throw;
  }
  Strings args{request.executable};
  args.insert(args.end(), request.args.begin(), request.args.end());
  std::vector<char*> argv;
  for (auto& item : args) argv.push_back(item.data());
  argv.push_back(nullptr);
  Strings env{"PATH=/usr/sbin:/usr/bin:/sbin:/bin"};
  for (const auto& [key, value] : request.env) {
    env.push_back(key + "=" + value);
  }
  std::vector<char*> envp;
  for (auto& item : env) envp.push_back(item.data());
  envp.push_back(nullptr);

  const pid_t pid = ::fork();
  if (pid < 0) throw std::system_error(
      errno, std::generic_category(), "fork command");
  if (pid == 0) {
    struct sigaction action {};
    action.sa_handler = SIG_DFL;
    if (::sigemptyset(&action.sa_mask) < 0 ||
        ::sigaction(SIGPIPE, &action, nullptr) < 0) {
      child_error(exec_pipe[1]);
    }
    close_fd(out[0]); close_fd(err[0]); close_fd(exec_pipe[0]);
    if (::setsid() < 0) child_error(exec_pipe[1]);
    if (request.cwd && ::chdir(request.cwd->c_str()) != 0) {
      child_error(exec_pipe[1]);
    }
    const int input = ::open("/dev/null", O_RDONLY);
    if (input < 0 || ::dup2(input, STDIN_FILENO) < 0 ||
        ::dup2(out[1], STDOUT_FILENO) < 0 ||
        ::dup2(err[1], STDERR_FILENO) < 0) {
      child_error(exec_pipe[1]);
    }
    ::close(input); close_fd(out[1]); close_fd(err[1]);
    ::execve(request.executable.c_str(), argv.data(), envp.data());
    child_error(exec_pipe[1]);
  }
  close_fd(out[1]); close_fd(err[1]); close_fd(exec_pipe[1]);
  int child_errno = 0;
  ssize_t count;
  do { count = ::read(exec_pipe[0], &child_errno, sizeof(child_errno)); }
  while (count < 0 && errno == EINTR);
  close_fd(exec_pipe[0]);
  if (count > 0) {
    int status = 0;
    while (::waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
    close_fd(out[0]); close_fd(err[0]);
    throw std::system_error(child_errno, std::generic_category(),
                            "spawn executable");
  }
  try { set_nonblock(out[0]); set_nonblock(err[0]); }
  catch (...) {
    kill_and_wait(pid); close_fd(out[0]); close_fd(err[0]); throw;
  }
  return pid;
}

void send_chunk(Port& port, RunFiles& files, const std::string& id,
                const std::string& stream,
                const unsigned char* bytes, std::size_t size) {
  write_output(files, stream, bytes, size);
  const auto encoded = base64(
      std::span<const unsigned char>(bytes, size));
  nlohmann::json event{
    {"protocol", 1}, {"type", "output"},
    {"request_id", id}, {"stream", stream},
    {"data_base64", encoded}
  };
  port.write_all(event.dump() + "\n");
}
bool drain(int& fd, const std::string& stream, Port& port,
           RunFiles& files, const std::string& id) {
  std::array<unsigned char, 8192> buffer{};
  for (;;) {
    const auto count = ::read(fd, buffer.data(), buffer.size());
    if (count == 0) { close_fd(fd); return false; }
    if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      return true;
    }
    if (count < 0 && errno == EINTR) continue;
    if (count < 0) throw std::system_error(
        errno, std::generic_category(), "read command output");
    send_chunk(port, files, id, stream, buffer.data(),
               static_cast<std::size_t>(count));
  }
}
int exit_code(int status) {
  if (WIFEXITED(status)) return WEXITSTATUS(status);
  if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
  return 1;
}
}

ProcessResult run_process(Port& port, const Request& request,
                          RunFiles& files, const std::string& id,
                          AuditLog& audit) {
  int out[2]{-1, -1}, err[2]{-1, -1};
  const pid_t pid = spawn(request, out, err);
  try {
    audit.record("process_started", {
      {"request_id", id}, {"pid", pid},
      {"executable", request.executable}, {"args", request.args},
      {"uid", ::getuid()}, {"euid", ::geteuid()},
      {"gid", ::getgid()}, {"egid", ::getegid()}
    });
  } catch (...) {
    kill_and_wait(pid);
    close_fd(out[0]); close_fd(err[0]);
    throw;
  }
  const auto deadline = std::chrono::steady_clock::now() +
      std::chrono::milliseconds(request.timeout_ms.value_or(30000));
  bool out_open = true, err_open = true;
  bool child_done = false, timed_out = false;
  bool interrupted_recorded = false;
  int status = 0;
  auto interrupted = [&] {
    kill_and_wait(pid);
    child_done = true;
    close_fd(out[0]); close_fd(err[0]);
    record_interrupted(audit, id, pid);
    interrupted_recorded = true;
    throw std::system_error(ENOTCONN, std::generic_category(),
                            "virtio device disconnected");
  };
  try {
    while (out_open || err_open || !child_done) {
      if (port.is_disconnected()) interrupted();
      if (!child_done) {
        const auto waited = ::waitpid(pid, &status, WNOHANG);
        if (waited == pid) child_done = true;
        else if (waited < 0 && errno != EINTR) throw std::system_error(
            errno, std::generic_category(), "wait for command");
        if (!child_done && !timed_out &&
            std::chrono::steady_clock::now() >= deadline) {
          timed_out = true;
          ::kill(-pid, SIGKILL);
          ::kill(pid, SIGKILL);
        }
      }
      pollfd items[3]{{port.fd(), 0, 0},
        {out_open ? out[0] : -1, POLLIN, 0},
        {err_open ? err[0] : -1, POLLIN, 0}};
      const int ready = ::poll(items, 3, 20);
      if (ready < 0 && errno != EINTR) throw std::system_error(
          errno, std::generic_category(), "poll command");
      if (items[0].revents & (POLLHUP | POLLERR | POLLNVAL)) {
        interrupted();
      }
      if (out_open && (items[1].revents &
          (POLLIN | POLLHUP | POLLERR))) {
        out_open = drain(out[0], "stdout", port, files, id);
      }
      if (err_open && (items[2].revents &
          (POLLIN | POLLHUP | POLLERR))) {
        err_open = drain(err[0], "stderr", port, files, id);
      }
    }
  } catch (const std::system_error& error) {
    const int code = error.code().value();
    if (!child_done) kill_and_wait(pid);
    if (!interrupted_recorded &&
        (code == ENOTCONN || code == EPIPE || code == EIO ||
         code == ENODEV)) {
      record_interrupted(audit, id, pid);
    }
    close_fd(out[0]); close_fd(err[0]);
    throw;
  } catch (...) {
    if (!child_done) kill_and_wait(pid);
    close_fd(out[0]); close_fd(err[0]);
    throw;
  }
  close_fd(out[0]); close_fd(err[0]);
  if (timed_out) {
    audit.record("process_timed_out", {
      {"request_id", id}, {"pid", pid},
      {"timeout_ms", request.timeout_ms ?
        nlohmann::json(*request.timeout_ms) : nlohmann::json(nullptr)}
    });
  }
  return {timed_out ? 124 : exit_code(status), timed_out, pid};
}
