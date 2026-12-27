#include "artifacts.hpp"

#include "audit.hpp"
#include "crypto.hpp"

#include <cerrno>
#include <fcntl.h>
#include <initializer_list>
#include <stdexcept>
#include <system_error>
#include <utility>
#include <sys/stat.h>
#include <unistd.h>

namespace {
void write_all(int fd, const std::string& data) {
  std::size_t offset = 0;
  while (offset < data.size()) {
    const auto count = ::write(fd, data.data() + offset,
                               data.size() - offset);
    if (count < 0 && errno == EINTR) continue;
    if (count < 0) throw std::system_error(
        errno, std::generic_category(), "write run artifact");
    offset += static_cast<std::size_t>(count);
  }
}
int create_file(const std::filesystem::path& path) {
  const int fd = ::open(path.c_str(), O_WRONLY | O_CREAT | O_EXCL |
      O_CLOEXEC | O_NOFOLLOW, 0600);
  if (fd < 0) throw std::system_error(
      errno, std::generic_category(), "create run artifact");
  return fd;
}
}

RunFiles::~RunFiles() { close_outputs(*this); }
RunFiles::RunFiles(RunFiles&& other) noexcept
    : directory(std::move(other.directory)),
      stdout_path(std::move(other.stdout_path)),
      stderr_path(std::move(other.stderr_path)),
      stdout_fd(other.stdout_fd), stderr_fd(other.stderr_fd),
      manifest_sha(std::move(other.manifest_sha)) {
  other.stdout_fd = other.stderr_fd = -1;
}
RunFiles& RunFiles::operator=(RunFiles&& other) noexcept {
  if (this != &other) {
    close_outputs(*this);
    directory = std::move(other.directory);
    stdout_path = std::move(other.stdout_path);
    stderr_path = std::move(other.stderr_path);
    stdout_fd = other.stdout_fd;
    stderr_fd = other.stderr_fd;
    manifest_sha = std::move(other.manifest_sha);
    other.stdout_fd = other.stderr_fd = -1;
  }
  return *this;
}
RunFiles create_run_files(const std::filesystem::path& root,
                          const Request& request,
                          std::uint64_t started_ms) {
  RunFiles files;
  for (unsigned suffix = 0; suffix < 1000; ++suffix) {
    const auto name = request.request_id + "-" +
        std::to_string(started_ms) + "-" + std::to_string(suffix);
    auto path = root / name;
    std::error_code error;
    if (std::filesystem::create_directory(path, error)) {
      files.directory = path;
      std::filesystem::permissions(path,
          std::filesystem::perms::owner_all);
      break;
    }
    if (error && error != std::errc::file_exists) {
      throw std::system_error(error, "create run directory");
    }
  }
  if (files.directory.empty()) throw std::runtime_error(
      "could not allocate run directory");
  files.stdout_path = files.directory / "stdout.bin";
  files.stderr_path = files.directory / "stderr.bin";
  files.stdout_fd = create_file(files.stdout_path);
  files.stderr_fd = create_file(files.stderr_path);
  const auto manifest = request_manifest(request, started_ms);
  files.manifest_sha = sha256(manifest.dump());
  write_json_file(files.directory / "request.json", manifest);
  return files;
}
void write_output(RunFiles& files, const std::string& stream,
                  const unsigned char* bytes, std::size_t size) {
  const int fd = stream == "stdout" ? files.stdout_fd : files.stderr_fd;
  std::size_t offset = 0;
  while (offset < size) {
    const auto count = ::write(fd, bytes + offset, size - offset);
    if (count < 0 && errno == EINTR) continue;
    if (count < 0) throw std::system_error(
        errno, std::generic_category(), "write command output");
    offset += static_cast<std::size_t>(count);
  }
}
void close_outputs(RunFiles& files) {
  for (int* fd : {&files.stdout_fd, &files.stderr_fd}) {
    if (*fd >= 0) {
      ::fsync(*fd);
      ::close(*fd);
      *fd = -1;
    }
  }
}
void write_json_file(const std::filesystem::path& path,
                     const nlohmann::json& value) {
  const int fd = create_file(path);
  try {
    write_all(fd, value.dump(2) + "\n");
    if (::fsync(fd) != 0) throw std::system_error(
        errno, std::generic_category(), "sync JSON artifact");
  } catch (...) { ::close(fd); throw; }
  ::close(fd);
}
