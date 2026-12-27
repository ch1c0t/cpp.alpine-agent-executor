#include "executor.hpp"

#include "artifacts.hpp"
#include "audit.hpp"
#include "crypto.hpp"
#include "device.hpp"
#include "process.hpp"
#include "protocol.hpp"

#include <cerrno>
#include <chrono>
#include <fstream>
#include <iostream>
#include <thread>
#include <system_error>
#include <nlohmann/json.hpp>
#include <sys/stat.h>

namespace {
using Json = nlohmann::json;

void send_json(Port& port, const Json& value) {
  port.write_all(value.dump() + "\n");
}
void send_event(Port& port, const std::string& type,
                const Json& request_id = nullptr,
                const Json& detail = nullptr) {
  send_json(port, {
    {"protocol", 1}, {"type", type},
    {"request_id", request_id}, {"detail", detail}
  });
}
void reject_json(Port& port, AuditLog& audit, const std::string& error) {
  const auto detail = "invalid JSON request: " + error;
  send_event(port, "request_rejected", nullptr, detail);
  audit.record("request_rejected", {
    {"reason", "invalid_json"}, {"error", detail}
  });
}
void reject_request(Port& port, AuditLog& audit,
                    const Request& request, const std::string& error) {
  send_event(port, "request_rejected", request.request_id, error);
  audit.record("request_rejected", {
    {"request_id", request.request_id}, {"reason", error}
  });
}
void finish_start_failed(Port& port, AuditLog& audit,
                         const Request& request, RunFiles& files,
                         std::uint64_t started, const std::string& error) {
  close_outputs(files);
  const auto finished = timestamp_ms();
  Json result{
    {"protocol", 1}, {"type", "command_finished"},
    {"request_id", request.request_id}, {"pid", nullptr},
    {"started_at_unix_ms", started},
    {"finished_at_unix_ms", finished},
    {"duration_ms", finished >= started ? finished - started : 0},
    {"exit_code", 127}, {"timed_out", false}, {"error", error},
    {"stdout_sha256", sha256_file(files.stdout_path)},
    {"stderr_sha256", sha256_file(files.stderr_path)},
    {"manifest_sha256", files.manifest_sha}
  };
  write_json_file(files.directory / "result.json", result);
  audit.record("command_start_failed", result);
  send_json(port, result);
}
void execute_request(Port& port, const Config& config, AuditLog& audit,
                     const Request& request) {
  const auto started = timestamp_ms();
  auto files = create_run_files(config.runs_dir, request, started);
  audit.record("command_accepted", {
    {"request_id", request.request_id},
    {"manifest_sha256", files.manifest_sha},
    {"executable", request.executable}, {"args", request.args},
    {"environment_keys", request_manifest(request, started)
        .at("environment_keys")},
    {"cwd", request.cwd ? Json(request.cwd->string()) : Json(nullptr)},
    {"timeout_ms", request.timeout_ms ?
        Json(*request.timeout_ms) : Json(nullptr)}
  });
  send_event(port, "command_started", request.request_id);
  ProcessResult process;
  try {
    process = run_process(port, request, files, request.request_id, audit);
  } catch (const std::system_error& error) {
    const int code = error.code().value();
    if (code == ENOENT || code == EACCES || code == EINVAL) {
      finish_start_failed(port, audit, request, files, started,
                          error.what());
      return;
    }
    throw;
  }
  close_outputs(files);
  const auto finished = timestamp_ms();
  Json result{
    {"protocol", 1}, {"type", "command_finished"},
    {"request_id", request.request_id}, {"pid", process.pid},
    {"started_at_unix_ms", started},
    {"finished_at_unix_ms", finished},
    {"duration_ms", finished >= started ? finished - started : 0},
    {"exit_code", process.exit_code},
    {"timed_out", process.timed_out},
    {"stdout_sha256", sha256_file(files.stdout_path)},
    {"stderr_sha256", sha256_file(files.stderr_path)},
    {"manifest_sha256", files.manifest_sha}
  };
  write_json_file(files.directory / "result.json", result);
  audit.record("command_finished", result);
  send_json(port, result);
}
void handle_frame(Port& port, const Config& config, AuditLog& audit,
                  const std::string& frame) {
  Json value;
  try {
    value = Json::parse(frame);
  } catch (const std::exception& error) {
    reject_json(port, audit, error.what());
    return;
  }
  Request request;
  try {
    request = parse_request(value);
  } catch (const std::exception& error) {
    reject_json(port, audit, error.what());
    return;
  }
  const auto invalid = validate_request(request);
  if (!invalid.empty()) {
    reject_request(port, audit, request, invalid);
    return;
  }
  execute_request(port, config, audit, request);
}
void serve_port(Port& port, const Config& config, AuditLog& audit) {
  std::string buffer;
  bool discard = false;
  for (;;) {
    auto chunk = port.read_available(config.scan_interval);
    if (!chunk) {
      if (port.is_disconnected()) throw std::system_error(
          ENOTCONN, std::generic_category(), "device disconnected");
      continue;
    }
    for (const auto byte : *chunk) {
      if (byte == '\n') {
        if (discard) { discard = false; buffer.clear(); }
        else if (!buffer.empty()) {
          handle_frame(port, config, audit, buffer);
          buffer.clear();
        }
      } else if (!discard) {
        buffer.push_back(static_cast<char>(byte));
        if (buffer.size() > config.max_frame_bytes) {
          send_event(port, "protocol_error", nullptr, "frame too large");
          buffer.clear();
          discard = true;
        }
      }
    }
  }
}
}

void run_executor(const Config& config) {
  std::filesystem::create_directories(config.runs_dir);
  std::filesystem::permissions(config.runs_dir,
      std::filesystem::perms::owner_all);
  AuditLog audit(config.audit_log);
  audit.record("executor_started", {
    {"protocol", 1}, {"port_name", config.port_name},
    {"sysfs_root", config.sysfs_root.string()},
    {"dev_root", config.dev_root.string()}
  });
  for (;;) {
    std::optional<FoundPort> found;
    try {
      found = discover_port(config.sysfs_root, config.dev_root,
                            config.port_name);
    } catch (const std::exception& error) {
      std::cerr << "virtio port scan failed: " << error.what() << '\n';
    }
    if (!found) {
      std::this_thread::sleep_for(config.scan_interval);
      continue;
    }
    try {
      Port port = Port::open(found->device_path);
      audit.record("device_connected", {
        {"class_entry", found->class_entry},
        {"device_path", found->device_path.string()}
      });
      std::string reason;
      try {
        serve_port(port, config, audit);
      } catch (const std::exception& error) {
        reason = error.what();
      }
      audit.record("device_disconnected", {
        {"reason", reason.empty() ? Json(nullptr) : Json(reason)}
      });
    } catch (const std::exception& error) {
      std::cerr << "virtio port connection failed: "
                << error.what() << '\n';
      std::this_thread::sleep_for(config.scan_interval);
    }
  }
}
