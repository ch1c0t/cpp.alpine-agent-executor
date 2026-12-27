#pragma once

#include <filesystem>
#include <span>
#include <string>
#include <string_view>

std::string base64(std::span<const unsigned char> bytes);
std::string sha256(std::string_view bytes);
std::string sha256_file(const std::filesystem::path& path);
