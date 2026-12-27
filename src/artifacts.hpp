#pragma once

#include "protocol.hpp"

#include <filesystem>
#include <string>

struct RunFiles {
  RunFiles() = default;
  std::filesystem::path directory;
  std::filesystem::path stdout_path;
  std::filesystem::path stderr_path;
  int stdout_fd{-1};
  int stderr_fd{-1};
  std::string manifest_sha;
  ~RunFiles();
  RunFiles(const RunFiles&) = delete;
  RunFiles& operator=(const RunFiles&) = delete;
  RunFiles(RunFiles&& other) noexcept;
  RunFiles& operator=(RunFiles&& other) noexcept;
};

RunFiles create_run_files(const std::filesystem::path& root,
                          const Request& request,
                          std::uint64_t started_ms);
void write_output(RunFiles& files, const std::string& stream,
                  const unsigned char* bytes, std::size_t size);
void close_outputs(RunFiles& files);
void write_json_file(const std::filesystem::path& path,
                     const nlohmann::json& value);
