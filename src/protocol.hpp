#pragma once

#include <cstdint>
#include <filesystem>
#include <map>
#include <optional>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

struct Request {
  std::uint32_t protocol{};
  std::string request_id;
  std::string executable;
  std::vector<std::string> args;
  std::map<std::string, std::string> env;
  std::optional<std::filesystem::path> cwd;
  std::optional<std::uint64_t> timeout_ms;
};

Request parse_request(const nlohmann::json& value);
std::string validate_request(const Request& request);
nlohmann::json request_manifest(const Request& request,
                                std::uint64_t started_ms);
