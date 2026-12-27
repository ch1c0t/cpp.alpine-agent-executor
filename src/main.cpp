#include "config.hpp"
#include "executor.hpp"

#include <csignal>
#include <exception>
#include <iostream>

int main(int argc, char** argv) {
  std::signal(SIGPIPE, SIG_IGN);
  try {
    const auto config = parse_config(argc, argv);
    if (!config) return 0;
    run_executor(*config);
  } catch (const std::exception& error) {
    std::cerr << "alpine-agent-executor: " << error.what() << '\n';
    return 1;
  }
  return 0;
}
