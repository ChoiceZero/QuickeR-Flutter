#!/usr/bin/env bash
# Reads VERSION (x.y.z or x.y.z.N, the 4th digit marks a preview build) and
# prints the Flutter build flags for it:
#
#   --build-name=x.y.z --build-number=<code> --dart-define=APP_VERSION=x.y.z[.N]
#
# The build number (Android versionCode) is MAJOR*1000000 + MINOR*10000 +
# PATCH*100 + N, so every release and preview installs over the previous one.
set -euo pipefail
VERSION=$(tr -d '[:space:]' < "$(dirname "$0")/../VERSION")
IFS='.' read -r MAJOR MINOR PATCH PREVIEW <<< "$VERSION"
CODE=$(( MAJOR * 1000000 + MINOR * 10000 + PATCH * 100 + ${PREVIEW:-0} ))
echo "--build-name=$MAJOR.$MINOR.$PATCH --build-number=$CODE --dart-define=APP_VERSION=$VERSION"
