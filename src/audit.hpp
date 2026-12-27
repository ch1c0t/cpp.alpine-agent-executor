#pragma once

#include <cstdint>
#include <filesystem>
#include <string>
#include <nlohmann/json.hpp>

class AuditLog {
 public:
  explicit AuditLog(const std::filesystem::path& path);
  ~AuditLog();
  AuditLog(const AuditLog&) = delete;
  AuditLog& operator=(const AuditLog&) = delete;
  void record(const std::string& event, const nlohmann::json& details);
 private:
  int fd_{-1};
};
std::uint64_t timestamp_ms();
