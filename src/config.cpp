#include "config.hpp"

#include <charconv>
#include <iostream>
#include <stdexcept>
#include <string_view>

namespace {
constexpr std::string_view help = R"(alpine-agent-executor [OPTIONS]

Run JSONL requests over a named virtio-serial port.

--port-name NAME          Port name
--sysfs-root PATH         Virtio port sysfs root
--dev-root PATH           Device node directory
--audit-log PATH          Append-only JSONL audit log
--runs-dir PATH           Per-request output directory
--scan-interval-ms N      Hot-plug scan interval
--max-frame-bytes N       Maximum request frame size
-h, --help                Show this help
--version                 Show version
)";

std::string value(int& index, int argc, char** argv) {
  if (++index >= argc) throw std::invalid_argument(
      "missing option value");
  return argv[index];
}

template <typename T>
T number(std::string_view text, std::string_view option) {
  T result{};
  const auto [end, error] = std::from_chars(
      text.data(), text.data() + text.size(), result);
  if (error != std::errc{} || end != text.data() + text.size()) {
    throw std::invalid_argument("invalid " + std::string(option));
  }
  return result;
}
}

std::optional<Config> parse_config(int argc, char** argv) {
  Config config;
  for (int i = 1; i < argc; ++i) {
    const std::string option = argv[i];
    if (option == "-h" || option == "--help") {
      std::cout << help;
      return std::nullopt;
    }
    if (option == "--version") {
      std::cout << "0.1.0\n";
      return std::nullopt;
    }
    if (option == "--port-name") config.port_name = value(i, argc, argv);
    else if (option == "--sysfs-root") config.sysfs_root = value(i, argc, argv);
    else if (option == "--dev-root") config.dev_root = value(i, argc, argv);
    else if (option == "--audit-log") config.audit_log = value(i, argc, argv);
    else if (option == "--runs-dir") config.runs_dir = value(i, argc, argv);
    else if (option == "--scan-interval-ms") {
      auto ms = number<unsigned long long>(value(i, argc, argv), option);
      if (ms == 0 || ms > 60000) throw std::invalid_argument(
          "scan interval must be 1..=60000");
      config.scan_interval = std::chrono::milliseconds(ms);
    } else if (option == "--max-frame-bytes") {
      auto bytes = number<std::size_t>(value(i, argc, argv), option);
      if (bytes < 1024 || bytes > 16 * 1024 * 1024) {
        throw std::invalid_argument("frame size must be 1024..=16777216");
      }
      config.max_frame_bytes = bytes;
    } else {
      throw std::invalid_argument("unknown argument: " + option);
    }
  }
  if (config.port_name.empty() ||
      config.port_name.find('\n') != std::string::npos) {
    throw std::invalid_argument(
        "port name must be a non-empty single line");
  }
  return config;
}
