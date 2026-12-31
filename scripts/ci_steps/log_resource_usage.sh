#!/bin/bash

# Logs memory, swap, disk & CPU use on a Mac, one line per interval, until killed.
# Used to find out what slows down CI jobs that run tests on simulators.
#
# Usage: log_resource_usage.sh [interval in seconds, default 10]
#
# Columns:
#   time            UTC, to match the timestamps in the GitHub Actions log
#   pressure        kernel memory pressure level: 1 = normal, 2 = warning, 4 = critical
#   free%           memory available, as estimated by the kernel
#   comprMB         physical memory taken by the memory compressor
#   swapMB          swap space in use
#   swapin, swapout MB per second read from & written to swap, averaged over the interval
#   diskMB          MB per second read & written on the first disk
#   usr, sys, idle  CPU time in percent
#   load            1 minute load average
#   sim, build, java, other
#                   resident memory in MB / CPU percent (100 = 1 core), for processes
#                   that belong to the simulator, the Xcode build, Java, & everything else

# No "set -e": a sample that fails must not end the logging.
set -u

INTERVAL="${1:-10}"
PAGE_SIZE="$(sysctl -n hw.pagesize)"

# Prints the number of MB swapped in & out since boot
swap_totals() {
  vm_stat | awk -v page="$PAGE_SIZE" '
    /^Swapins:/  { i = $2 }
    /^Swapouts:/ { o = $2 }
    END { printf "%.1f %.1f\n", i * page / 1048576, o * page / 1048576 }'
}

# Prints resident memory & CPU use for each group of processes
process_groups() {
  ps -Awwo rss=,pcpu=,comm= | awk '
    {
      if ($0 ~ /simruntime|CoreSimulator|Simulator\.app/) g = "sim"
      else if ($0 ~ /\/swift-(frontend|driver|build)|\/swiftc$|\/clang|xcodebuild|SWBBuildService|XCBBuildService|\/ld$/) g = "build"
      else if ($0 ~ /\/java$/) g = "java"
      else g = "other"
      rss[g] += $1; cpu[g] += $2
    }
    END {
      n = split("sim build java other", names, " ")
      for (i = 1; i <= n; i++) printf " %13s", sprintf("%d/%d%%", rss[names[i]] / 1024, cpu[names[i]])
    }'
}

HEADER="$(printf '%-8s %8s %5s %7s %7s %7s %7s %7s %4s %4s %4s %6s %13s %13s %13s %13s' \
  time pressure free% comprMB swapMB swapin swapout diskMB usr sys idle load sim build java other)"

echo "Memory: $(($(sysctl -n hw.memsize) / 1048576)) MB, CPU cores: $(sysctl -n hw.ncpu), interval: ${INTERVAL}s"

LINES_LOGGED=0
read -r LAST_IN LAST_OUT <<< "$(swap_totals)"
while true; do
  if ((LINES_LOGGED % 30 == 0)); then echo "$HEADER"; fi

  # iostat's second report covers the time since its first, so this also waits for the interval
  read -r DISK USR SYS IDLE LOAD <<< "$(iostat -n 1 -c 2 -w "$INTERVAL" \
    | awk 'END { print $(NF-6), $(NF-5), $(NF-4), $(NF-3), $(NF-2) }')"

  # If iostat fails it doesn't wait, so wait here instead of looping at full speed
  if [[ -z "${LOAD:-}" ]]; then DISK="-" USR="-" SYS="-" IDLE="-" LOAD="-"; sleep "$INTERVAL"; fi

  read -r IN OUT <<< "$(swap_totals)"
  read -r SWAPIN SWAPOUT <<< "$(awk -v i="$IN" -v li="$LAST_IN" -v o="$OUT" -v lo="$LAST_OUT" -v t="$INTERVAL" \
    'BEGIN { printf "%.1f %.1f\n", (i - li) / t, (o - lo) / t }')"
  LAST_IN="$IN" LAST_OUT="$OUT"

  COMPRESSOR="$(vm_stat | awk -v page="$PAGE_SIZE" '/occupied by compressor/ { printf "%d", $NF * page / 1048576 }')"
  SWAP="$(sysctl -n vm.swapusage | awk '{ printf "%d", $6 }')"

  printf '%-8s %8s %5s %7s %7s %7s %7s %7s %4s %4s %4s %6s%s\n' \
    "$(date -u +%H:%M:%S)" \
    "$(sysctl -n kern.memorystatus_vm_pressure_level)" \
    "$(sysctl -n kern.memorystatus_level)" \
    "$COMPRESSOR" "$SWAP" "$SWAPIN" "$SWAPOUT" "$DISK" "$USR" "$SYS" "$IDLE" "$LOAD" \
    "$(process_groups)"
  LINES_LOGGED=$((LINES_LOGGED + 1))
done
