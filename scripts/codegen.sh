#!/bin/bash

# Stop on any failed step of this script
set -eo pipefail

# Regenerates the SDK.  For use during development only.
# Arguments passed into this script are passed on to the manifest generator.

# May be used on Mac or Linux.
# When run on Mac, kills Xcode before codegen & restarts it after.

# Run this script from the SDK project root directory.

# If on Mac, quit Xcode so it doesn't get overwhelmed by source file changes.
if [ -x "$(command -v osascript)" ]; then
  osascript -e 'quit app "Xcode"'
fi

# Delete all previous Smithy build products
rm -rf codegen/sdk-codegen/build/smithyprojections/sdk-codegen/*

# Delete all previous staged code
rm -rf ServiceClients/*
rm -rf Sources/Services/*
rm -rf Tests/Services/*
rm -rf SmokeTests/*
rm -rf Sources/Core/aws-sdk-swift.AWSSDKIdentity/InternalClients/*

# Regenerate code
./gradlew -p codegen/sdk-codegen build

# Move generated Swift code into place in the Sources/ dir
./gradlew -p codegen/sdk-codegen stageSdks -PwithManifests

# Regenerate the package manifest and doc index, with args passed into this script
unset AWS_SWIFT_SDK_USE_LOCAL_DEPS
./scripts/ci_steps/run_cli.sh generate-package-manifest "$@" .
./scripts/ci_steps/run_cli.sh generate-smoke-tests-package-manifest .
./scripts/ci_steps/run_cli.sh generate-doc-index .
./scripts/ci_steps/run_cli.sh generate-partitions .
# Updating package version not needed for development, and clutters PR diffs
# Uncomment for development if testing versioning
# ./scripts/ci_steps/run_cli.sh generate-package-version .

# If on Mac, open Xcode to the newly refreshed SDK
if [ -x "$(command -v osascript)" ]; then
  open -a Xcode
fi
