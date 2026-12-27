#include "audit.hpp"

#include <cerrno>
#include <chrono>
#include <fcntl.h>
#include <stdexcept>
#include <system_error>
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
        errno, std::generic_category(), "write audit log");
    offset += static_cast<std::size_t>(count);
  }
}
}

std::uint64_t timestamp_ms() {
  return static_cast<std::uint64_t>(
      std::chrono::duration_cast<std::chrono::milliseconds>(
          std::chrono::system_clock::now().time_since_epoch()).count());
}

AuditLog::AuditLog(const std::filesystem::path& path) {
  if (!path.parent_path().empty()) {
    std::filesystem::create_directories(path.parent_path());
  }
  fd_ = ::open(path.c_str(), O_WRONLY | O_CREAT | O_APPEND |
               O_CLOEXEC | O_NOFOLLOW, 0600);
  if (fd_ < 0) throw std::system_error(
      errno, std::generic_category(), "open audit log");
  if (::fchmod(fd_, 0600) != 0) throw std::system_error(
      errno, std::generic_category(), "chmod audit log");
}
AuditLog::~AuditLog() {
  if (fd_ >= 0) ::close(fd_);
}
void AuditLog::record(const std::string& event,
                      const nlohmann::json& details) {
  nlohmann::json value{
      {"timestamp_unix_ms", timestamp_ms()},
      {"event", event}, {"details", details}};
  write_all(fd_, value.dump() + "\n");
  if (::fdatasync(fd_) != 0) throw std::system_error(
      errno, std::generic_category(), "sync audit log");
}
