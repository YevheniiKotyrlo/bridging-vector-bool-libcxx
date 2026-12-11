#!/usr/bin/env bash
# Runs repro.sh in a fresh ubuntu:24.04 container with the packages it needs, from Linux, macOS or Git Bash on
# Windows. Exits with repro.sh's exit code, or 2 when the container or its packages fail.
#   bash run-in-docker.sh
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && { pwd -W 2> /dev/null || pwd; })
packages="clang git libc++-dev libc++abi-dev"
echo "== ubuntu:24.04, ${packages// /, } from apt, then bash repro.sh"
status=0
# Inside the container each step runs under timeout, which ends the step's process group once its deadline passes.
docker run --rm -v "${here}:/repro:ro" ubuntu:24.04 bash -c "
  { timeout --kill-after=10 600 apt-get update -qq &&
    DEBIAN_FRONTEND=noninteractive timeout --kill-after=10 900 apt-get install -y -qq ${packages}; } > /dev/null 2>&1 ||
    { echo 'summary: installing ${packages} failed or did not finish in time'; exit 2; }
  bash /repro/repro.sh" || status=$?
if [[ ${status} -gt 2 ]]; then
  echo "summary: docker run ended with exit code ${status}"
  exit 2
fi
exit "${status}"
