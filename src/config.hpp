#pragma once

#include <chrono>
#include <cstddef>
#include <filesystem>
#include <optional>
#include <string>

struct Config {
  std::string port_name = "org.alpine.agent.exec.0";
  std::filesystem::path sysfs_root = "/sys/class/virtio-ports";
  std::filesystem::path dev_root = "/dev";
  std::filesystem::path audit_log =
      "/var/log/alpine-agent-executor/audit.jsonl";
  std::filesystem::path runs_dir =
      "/var/lib/alpine-agent-executor/runs";
  std::chrono::milliseconds scan_interval{250};
  std::size_t max_frame_bytes = 1024 * 1024;
};

std::optional<Config> parse_config(int argc, char** argv);
