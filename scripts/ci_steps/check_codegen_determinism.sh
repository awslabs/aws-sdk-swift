#!/bin/bash

# Checks that the Swift-native code generator (SmithyCodegenCLI in smithy-swift)
# produces identical output every time it is run on the same input.
#
# For every service with a swift-settings.json, the generator is run several
# times, each in a fresh process and with a different output directory.  Swift
# seeds its hash function randomly in each process, so any output that depends
# on Dictionary or Set iteration order differs between runs.  The output files
# from every run are then compared byte for byte.
#
# On success, a manifest of SHA-256 hashes for every generated file is written,
# so that the output of runs on different platforms can be compared too.
#
# Usage:
#   check_codegen_determinism.sh <path to smithy-swift> [manifest output path]
#
# Environment:
#   CODEGEN_DETERMINISM_RUNS  number of runs per service (default 3, minimum 2)
#   CODEGEN_DETERMINISM_JOBS  number of generator processes to run in parallel
#                             (default: number of CPU cores)

set -euo pipefail

if [ $# -lt 1 ]; then
  echo "usage: $0 <path to smithy-swift> [manifest output path]" >&2
  exit 2
fi

# Resolve the path arguments against the caller's working directory.
smithy_swift="$(cd "$1" && pwd)"
manifest="${2:-codegen-determinism-manifest.txt}"
case "$manifest" in
  /*) ;;
  *) manifest="$(pwd)/$manifest" ;;
esac

# The swift-settings.json model paths are relative to the aws-sdk-swift root.
cd "$(dirname "$0")/../.."
runs="${CODEGEN_DETERMINISM_RUNS:-3}"
jobs="${CODEGEN_DETERMINISM_JOBS:-$(getconf _NPROCESSORS_ONLN)}"

if [ "$runs" -lt 2 ]; then
  echo "CODEGEN_DETERMINISM_RUNS must be at least 2" >&2
  exit 2
fi

# Deterministic hashing would hide the very ordering bugs this check looks for.
unset SWIFT_DETERMINISTIC_HASHING

echo "Building SmithyCodegenCLI from $smithy_swift"
swift build -c release --package-path "$smithy_swift" --product SmithyCodegenCLI
cli="$(swift build -c release --package-path "$smithy_swift" --product SmithyCodegenCLI --show-bin-path)/SmithyCodegenCLI"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/logs"

settings_list="$work/settings.txt"
find Sources/Services -name swift-settings.json | LC_ALL=C sort > "$settings_list"
service_count="$(wc -l < "$settings_list" | tr -d ' ')"
if [ "$service_count" -eq 0 ]; then
  echo "No swift-settings.json files found under Sources/Services" >&2
  exit 1
fi
echo "Generating $service_count services $runs times each, $jobs at a time"

# Runs the generator once for one service.  Arguments: run number, settings path.
# Output goes to $work/run<N>/<module>/, using the file names the SPM plugin uses.
generate() {
  local run="$1" settings="$2"
  local dir module model_path model out
  dir="$(dirname "$settings")"
  module="$(basename "$dir")"
  model_path="$(sed -n 's/.*"modelPath"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$settings")"
  model="${model_path:-$dir/model.json}"
  out="$work/run$run/$module"
  mkdir -p "$out"
  if ! "$cli" \
    --swift-settings-path "$settings" \
    --model-path "$model" \
    --schemas-path "$out/${module}Schemas.swift" \
    --serialize-path "$out/${module}Serialize.swift" \
    --deserialize-path "$out/${module}Deserialize.swift" \
    --type-registry-path "$out/${module}TypeRegistry.swift" \
    --operations-path "$out/${module}Operations.swift" \
    > "$work/logs/run$run-$module.log" 2>&1; then
    echo "error: code generation failed for $module (run $run):" >&2
    cat "$work/logs/run$run-$module.log" >&2
    return 1
  fi
}
export -f generate
export cli work

for run in $(seq 1 "$runs"); do
  sed "s/^/$run /" "$settings_list"
done | xargs -P "$jobs" -L 1 bash -c 'generate "$@"' _

# Compare every later run against the first.
failed=0
for run in $(seq 2 "$runs"); do
  if ! diff -r "$work/run1" "$work/run$run" > "$work/diff$run.txt"; then
    failed=1
    echo "error: run $run of the code generator differs from run 1:" >&2
    head -n 200 "$work/diff$run.txt" >&2
  fi
done
if [ "$failed" -ne 0 ]; then
  echo "error: Swift-native code generation is not deterministic" >&2
  exit 1
fi

(cd "$work/run1" && find . -type f -name '*.swift' | LC_ALL=C sort | while read -r file; do
  if command -v sha256sum > /dev/null; then sha256sum "$file"; else shasum -a 256 "$file"; fi
done) > "$manifest"

file_count="$(wc -l < "$manifest" | tr -d ' ')"
echo "Code generation is deterministic: $runs runs of $service_count services produced identical output ($file_count files)."
echo "Hash manifest written to $manifest"
