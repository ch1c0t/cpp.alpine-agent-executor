#pragma once

#include "artifacts.hpp"
#include "audit.hpp"
#include "device.hpp"
#include "protocol.hpp"

#include <sys/types.h>

struct ProcessResult {
  int exit_code{};
  bool timed_out{};
  pid_t pid{};
};

ProcessResult run_process(Port& port, const Request& request,
                          RunFiles& files, const std::string& id,
                          AuditLog& audit);
