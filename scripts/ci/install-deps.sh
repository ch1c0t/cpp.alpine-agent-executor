#!/usr/bin/env bash
set -euo pipefail

sudo apt-get update
DEBIAN_FRONTEND=noninteractive sudo apt-get install -y \
  build-essential cmake libssl-dev nlohmann-json3-dev
