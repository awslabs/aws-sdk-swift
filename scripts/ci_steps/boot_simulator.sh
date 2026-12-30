#!/bin/bash

# Boots the simulator for an xcodebuild destination & waits until it is ready to use.
#
# xcodebuild boots a simulator that isn't running, and shuts it down again when it's done.
# A simulator that is already running is left running, so that several xcodebuild calls can
# use it. Booting a simulator takes minutes on a CI runner.
#
# Usage: boot_simulator.sh 'platform=iOS Simulator,OS=27.2,name=iPhone 17'

set -euo pipefail

DESTINATION="$1"

# Prints the value of one key in the destination
destination_value() {
  tr ',' '\n' <<< "$DESTINATION" | sed -n "s/^$1=//p"
}

PLATFORM="$(destination_value platform)"
RUNTIME="${PLATFORM% Simulator} $(destination_value OS)"
NAME="$(destination_value name)"

UDID="$(xcrun simctl list -j | jq -r --arg runtime "$RUNTIME" --arg name "$NAME" '
  [.runtimes[] | select(.name == $runtime) | .identifier] as $runtimes
  | [.devices | to_entries[] | select(.key | IN($runtimes[])) | .value[]
      | select(.name == $name and .isAvailable) | .udid]
  | first // empty')"

if [[ -z "$UDID" ]]; then
  echo "No available simulator named '$NAME' with $RUNTIME" >&2
  exit 1
fi

echo "Booting $NAME, $RUNTIME ($UDID)"
xcrun simctl bootstatus "$UDID" -b
