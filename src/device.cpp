#include "device.hpp"

#include <algorithm>
#include <cerrno>
#include <fstream>
#include <fcntl.h>
#include <poll.h>
#include <stdexcept>
#include <system_error>
#include <sys/stat.h>
#include <unistd.h>

namespace {
[[noreturn]] void disconnected() {
  throw std::system_error(ENOTCONN, std::generic_category(),
                          "virtio-serial device disconnected");
}
bool hangup(short events) {
  return (events & (POLLHUP | POLLERR | POLLNVAL)) != 0;
}
short wait_fd(int fd, short events, int ms) {
  pollfd item{fd, events, 0};
  const int result = ::poll(&item, 1, ms);
  if (result < 0 && errno == EINTR) return 0;
  if (result < 0) throw std::system_error(
      errno, std::generic_category(), "poll virtio port");
  return item.revents;
}
std::string trim(std::string value) {
  while (!value.empty() &&
         (value.back() == '\n' || value.back() == '\r' ||
          value.back() == ' ' || value.back() == '\t')) {
    value.pop_back();
  }
  return value;
}
}

Port::~Port() {
  if (fd_ >= 0) ::close(fd_);
}
Port::Port(Port&& other) noexcept : fd_(other.fd_) {
  other.fd_ = -1;
}
Port& Port::operator=(Port&& other) noexcept {
  if (this != &other) {
    if (fd_ >= 0) ::close(fd_);
    fd_ = other.fd_;
    other.fd_ = -1;
  }
  return *this;
}
Port Port::open(const std::filesystem::path& path) {
  const int fd = ::open(path.c_str(),
      O_RDWR | O_NONBLOCK | O_CLOEXEC | O_NOCTTY);
  if (fd < 0) throw std::system_error(
      errno, std::generic_category(), "open virtio port");
  return Port(fd);
}
std::optional<std::vector<unsigned char>> Port::read_available(
    std::chrono::milliseconds timeout) {
  const auto events = wait_fd(fd_, POLLIN,
      static_cast<int>(timeout.count()));
  if (hangup(events) && !(events & POLLIN)) disconnected();
  if (!(events & POLLIN)) return std::nullopt;
  std::vector<unsigned char> bytes(16384);
  const auto count = ::read(fd_, bytes.data(), bytes.size());
  if (count == 0) disconnected();
  if (count < 0) {
    if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
      return std::nullopt;
    }
    if (errno == EIO || errno == ENODEV) disconnected();
    throw std::system_error(errno, std::generic_category(),
                            "read virtio port");
  }
  bytes.resize(static_cast<std::size_t>(count));
  return bytes;
}
bool Port::is_disconnected() const {
  return hangup(wait_fd(fd_, 0, 0));
}
void Port::write_all(std::string_view bytes) {
  std::size_t offset = 0;
  while (offset < bytes.size()) {
    const auto events = wait_fd(fd_, POLLOUT, 250);
    if (hangup(events)) disconnected();
    if (!(events & POLLOUT)) continue;
    const auto count = ::write(fd_, bytes.data() + offset,
                               bytes.size() - offset);
    if (count < 0 && (errno == EINTR || errno == EAGAIN)) continue;
    if (count < 0 && (errno == EIO || errno == EPIPE ||
                      errno == ENODEV)) disconnected();
    if (count < 0) throw std::system_error(
        errno, std::generic_category(), "write virtio port");
    if (count == 0) disconnected();
    offset += static_cast<std::size_t>(count);
  }
}

std::optional<FoundPort> discover_port(
    const std::filesystem::path& sysfs,
    const std::filesystem::path& dev,
    const std::string& expected) {
  if (!std::filesystem::exists(sysfs)) return std::nullopt;
  std::vector<std::filesystem::path> entries;
  for (const auto& item : std::filesystem::directory_iterator(sysfs)) {
    entries.push_back(item.path());
  }
  std::sort(entries.begin(), entries.end());
  for (const auto& entry : entries) {
    std::ifstream input(entry / "name");
    if (!input) continue;
    std::string name;
    std::getline(input, name);
    if (trim(name) != expected) continue;
    const auto device = dev / entry.filename();
    struct stat info {};
    if (::stat(device.c_str(), &info) == 0 && S_ISCHR(info.st_mode)) {
      return FoundPort{entry.filename().string(), device};
    }
  }
  return std::nullopt;
}
