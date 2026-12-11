#!/usr/bin/env bash
# runs outside Git Bash: Linux, with git, tar, clang, libc++ and GNU coreutils' timeout
# Compiles repro.cpp's three TurboModule method invokers against react/react-native's main: one returning
# std::vector<double>, one std::vector<bool> and one std::optional<std::vector<bool>>, each with libc++ and with
# libstdc++, called through bridging::callFromJs as codegen's invoker calls them.
# Exits 1 while a std::vector<bool> return fails to compile with libc++ for want of a bridging::toJs, 0 once every
# case compiles, 2 on anything else.
#   bash repro.sh                              takes react/bridging and jsi from react/react-native's main
#   REACT_NATIVE_DIR=<checkout> bash repro.sh  compiles against a react-native checkout instead
#   Ubuntu 24.04: apt-get install clang git libc++-dev libc++abi-dev
set -euo pipefail

stop() {
  echo "summary: $1"
  exit 2
}

# Runs a step under a deadline: timeout ends the step's whole process group once it passes.
bounded() {
  local seconds=$1
  shift
  timeout --kill-after=10 "$seconds" "$@"
}

compiler=${CXX:-clang++}
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || stop "cannot find the folder repro.sh is in"
work=$(mktemp -d) || stop "mktemp -d failed"
trap 'rm -rf "$work"' EXIT

if [[ -n ${REACT_NATIVE_DIR:-} ]]; then
  react_native=$REACT_NATIVE_DIR
  commit=$(git -C "$react_native" rev-parse --short HEAD) || stop "$react_native is not a git checkout"
else
  repository=$work/react-native.git
  react_native=$work/react-native
  bounded 600 git clone --quiet --depth 1 --filter=blob:none --no-checkout https://github.com/react/react-native.git \
    "$repository" || stop "git clone of react/react-native failed or did not finish within 600 seconds"
  commit=$(git -C "$repository" rev-parse --short HEAD) || stop "the clone of react/react-native has no HEAD"
  mkdir -p "$react_native"
  bounded 600 git -C "$repository" archive --output="$work/headers.tar" HEAD \
    packages/react-native/ReactCommon/react/bridging packages/react-native/ReactCommon/react/cxxstableapi \
    packages/react-native/ReactCommon/jsi/jsi ||
    stop "reading react/bridging and jsi from react/react-native $commit failed or did not finish within 600 seconds"
  tar -x -f "$work/headers.tar" -C "$react_native" || stop "unpacking react/bridging and jsi failed"
fi
compiler_version=$("$compiler" --version | sed -n 1p) || stop "$compiler does not run"
system=$(uname -sm)
echo "react/react-native $commit, $compiler_version, $system"

react_common=$react_native/packages/react-native/ReactCommon
[[ -f $react_common/react/bridging/Array.h ]] || stop "no react/bridging/Array.h below $react_common"

# Shortens the paths a diagnostic names to the folder each tree is in.
short_paths() {
  sed -E "s#$react_common/#ReactCommon/#g; s#$script_dir/##g"
}

names=(numbers flags nullable-flags)
types=("std::vector<double>" "std::vector<bool>" "std::optional<std::vector<bool>>")
failed=()
# Compiles case $1 with standard library $2 and prints its verdict; returns 0 when it compiles and 1 when it fails for
# want of a bridging::toJs, and stops the run on any other failure.
compile_case() {
  local index=$1 library=$2
  local name=${names[index - 1]} type=${types[index - 1]} diagnostics status
  set +e
  diagnostics=$(bounded 300 "$compiler" -std=c++20 -stdlib="$library" -fsyntax-only -DREPRO_CASE="$index" \
    -I "$react_common" -I "$react_common/jsi" "$script_dir/repro.cpp" 2>&1)
  status=$?
  set -e
  if [[ $status -eq 0 ]]; then
    echo "$name ($type), $library: compiles"
    return 0
  fi
  if [[ $status -eq 124 || $status -eq 137 ]]; then
    stop "compiling $name with $library did not finish within 300 seconds"
  fi
  if grep -q "error: no matching function for call to 'toJs'" <<< "$diagnostics"; then
    echo "$name ($type), $library: does not compile"
    # The error, the line it points at, and the bridging::toJs overloads clang tried.
    grep -E -m 1 -A 1 "error: no matching function for call to 'toJs'" <<< "$diagnostics" | short_paths
    grep -E "Base\\.h:[0-9]+:[0-9]+: note: candidate" <<< "$diagnostics" | short_paths
    return 1
  fi
  grep -E -m 5 'error' <<< "$diagnostics" | short_paths || true
  stop "$name with $library failed to compile for another reason than a missing bridging::toJs"
}

compile_case 1 libc++ || stop "the numbers case, std::vector<double>, does not compile with libc++"
for index in 2 3; do
  compile_case "$index" libc++ || failed+=("${names[index - 1]}")
done
failed_libstdcxx=()
for index in 1 2 3; do
  compile_case "$index" libstdc++ || failed_libstdcxx+=("${names[index - 1]}")
done
if [[ ${#failed_libstdcxx[@]} -eq 0 ]]; then
  libstdcxx_verdict="with libstdc++ all three compile"
else
  libstdcxx_cases=$(IFS=,; echo "${failed_libstdcxx[*]}")
  libstdcxx_verdict="with libstdc++, ${libstdcxx_cases//,/ and } fail the same way"
fi

if [[ ${#failed[@]} -gt 0 ]]; then
  cases=$(IFS=,; echo "${failed[*]}")
  echo "summary: react/react-native $commit: with libc++, ${cases//,/ and } (std::vector<bool>) find no bridging::toJs while numbers (std::vector<double>) compiles; $libstdcxx_verdict"
  exit 1
fi
if [[ ${#failed_libstdcxx[@]} -gt 0 ]]; then
  stop "react/react-native $commit: every case compiles with libc++, but $libstdcxx_verdict"
fi
echo "summary: react/react-native $commit: numbers, flags and nullable-flags compile with libc++ and with libstdc++"
exit 0
