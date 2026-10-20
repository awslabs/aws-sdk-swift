#!/bin/bash

# Stop on any failed step of this script
set -eo pipefail

# Regenerates the SDK package manifest.  For use during development only.

# May be used on Mac or Linux.
# When run on Mac, kills Xcode before codegen & restarts it after.

# Run this script from the SDK project root directory.

# If on Mac, quit Xcode so it doesn't get overwhelmed by source file changes.
if [ -x "$(command -v osascript)" ]; then
  osascript -e 'quit app "Xcode"'
fi

# Regenerate the package manifest and doc index, with args passed into this script
unset AWS_SWIFT_SDK_USE_LOCAL_DEPS
./scripts/ci_steps/run_cli.sh generate-package-manifest "$@" .
./scripts/ci_steps/run_cli.sh generate-doc-index .

# If on Mac, open Xcode to the newly refreshed SDK
if [ -x "$(command -v osascript)" ]; then
  open -a Xcode
fi
