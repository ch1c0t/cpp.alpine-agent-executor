cmake_minimum_required(VERSION 3.24)
project(cpp_alpine_agent_executor VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(OpenSSL REQUIRED COMPONENTS Crypto)
find_package(nlohmann_json 3.10 REQUIRED)

add_executable(alpine-agent-executor
  src/main.cpp
  src/config.cpp
  src/protocol.cpp
  src/audit.cpp
  src/device.cpp
  src/crypto.cpp
  src/artifacts.cpp
  src/process.cpp
  src/executor.cpp
)
target_include_directories(alpine-agent-executor PRIVATE src)
target_link_libraries(alpine-agent-executor PRIVATE
  OpenSSL::Crypto nlohmann_json::nlohmann_json
)
target_compile_options(alpine-agent-executor PRIVATE
  -Wall -Wextra -Wpedantic
)
install(TARGETS alpine-agent-executor
  RUNTIME DESTINATION sbin
)
