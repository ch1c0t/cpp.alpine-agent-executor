#pragma once

#include <chrono>
#include <cstddef>
#include <filesystem>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

struct FoundPort {
  std::string class_entry;
  std::filesystem::path device_path;
};

class Port {
 public:
  explicit Port(int fd) : fd_(fd) {}
  ~Port();
  Port(const Port&) = delete;
  Port& operator=(const Port&) = delete;
  Port(Port&& other) noexcept;
  Port& operator=(Port&& other) noexcept;
  static Port open(const std::filesystem::path& path);
  std::optional<std::vector<unsigned char>> read_available(
      std::chrono::milliseconds timeout);
  bool is_disconnected() const;
  void write_all(std::string_view bytes);
  int fd() const { return fd_; }
 private:
  int fd_{-1};
};

std::optional<FoundPort> discover_port(
    const std::filesystem::path& sysfs,
    const std::filesystem::path& dev,
    const std::string& expected);
