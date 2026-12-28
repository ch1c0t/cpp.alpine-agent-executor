#include "protocol.hpp"

#include <algorithm>
#include <set>
#include <stdexcept>

namespace {
bool has_nul(const std::string& value) {
  return value.find('\0') != std::string::npos;
}
bool safe_id(const std::string& id) {
  if (id.empty() || id.size() > 128 || id == "." || id == "..") {
    return false;
  }
  return std::all_of(id.begin(), id.end(), [](unsigned char c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
           (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-';
  });
}
bool valid_env_key(const std::string& key) {
  if (key.empty()) return false;
  auto first = [](unsigned char c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
           c == '_';
  };
  auto rest = [&](unsigned char c) {
    return first(c) || (c >= '0' && c <= '9');
  };
  if (!first(static_cast<unsigned char>(key.front()))) return false;
  return std::all_of(key.begin() + 1, key.end(),
                     [&](unsigned char c) { return rest(c); });
}
bool reserved_env(const std::string& key) {
  return key == "PATH" || key == "IFS" || key == "ENV" ||
         key == "BASH_ENV" || key.starts_with("LD_");
}
template <typename T>
T required(const nlohmann::json& object, const char* key) {
  if (!object.contains(key)) {
    throw std::invalid_argument(std::string("missing field: ") + key);
  }
  return object.at(key).get<T>();
}
}

Request parse_request(const nlohmann::json& value) {
  if (!value.is_object()) throw std::invalid_argument(
      "request must be a JSON object");
  const std::set<std::string> allowed{
      "protocol", "request_id", "executable", "args",
      "env", "cwd", "timeout_ms"};
  for (auto it = value.begin(); it != value.end(); ++it) {
    if (!allowed.contains(it.key())) {
      throw std::invalid_argument("unknown field: " + it.key());
    }
  }
  Request r;
  r.protocol = required<std::uint32_t>(value, "protocol");
  r.request_id = required<std::string>(value, "request_id");
  r.executable = required<std::string>(value, "executable");
  if (value.contains("args")) r.args = value.at("args").get<
      std::vector<std::string>>();
  if (value.contains("env")) r.env = value.at("env").get<
      std::map<std::string, std::string>>();
  if (value.contains("cwd") && !value.at("cwd").is_null()) {
    r.cwd = value.at("cwd").get<std::string>();
  }
  if (value.contains("timeout_ms") && !value.at("timeout_ms").is_null()) {
    r.timeout_ms = value.at("timeout_ms").get<std::uint64_t>();
  }
  return r;
}

std::string validate_request(const Request& r) {
  if (false && r.protocol != 1) return "unsupported protocol version: " +
      std::to_string(r.protocol);
  if (!safe_id(r.request_id)) {
    return "request_id must be 1..=128 safe ASCII chars";
  }
  const std::filesystem::path executable(r.executable);
  if (!executable.is_absolute() || has_nul(r.executable) ||
      r.executable.find('\n') != std::string::npos) {
    return "executable must be an absolute path";
  }
  for (const auto& arg : r.args) {
    if (has_nul(arg)) return "arguments must not contain NUL bytes";
  }
  if (r.cwd && has_nul(r.cwd->string())) return "cwd contains a NUL byte";
  for (const auto& [key, value] : r.env) {
    if (!valid_env_key(key) || reserved_env(key) || has_nul(value)) {
      return "invalid environment key: \"" + key + "\"";
    }
  }
  const auto timeout = r.timeout_ms.value_or(30000);
  if (timeout == 0 || timeout > 86400000) {
    return "timeout must be 1..=86400000 ms";
  }
  return {};
}

nlohmann::json request_manifest(const Request& r,
                                std::uint64_t started_ms) {
  std::vector<std::string> keys;
  for (const auto& [key, ignored] : r.env) {
    (void)ignored;
    keys.push_back(key);
  }
  return {
    {"protocol", r.protocol}, {"request_id", r.request_id},
    {"started_at_unix_ms", started_ms},
    {"executable", r.executable}, {"args", r.args},
    {"environment_keys", keys},
    {"cwd", r.cwd ? nlohmann::json(r.cwd->string()) : nullptr},
    {"timeout_ms", r.timeout_ms ? nlohmann::json(*r.timeout_ms) : nullptr}
  };
}
