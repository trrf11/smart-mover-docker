#!/bin/bash
# Bump the version in the VERSION file (single source of truth).
# Usage: tools/bump-version.sh patch|minor|major
#   patch: bug fixes            1.8.0 -> 1.8.1
#   minor: new features         1.8.0 -> 1.9.0
#   major: breaking changes     1.8.0 -> 2.0.0
set -euo pipefail

cd "$(dirname "$0")/.."
current=$(tr -d '[:space:]' < VERSION)
IFS=. read -r major minor patch <<< "$current"

case "${1:-}" in
    patch) patch=$((patch + 1)) ;;
    minor) minor=$((minor + 1)); patch=0 ;;
    major) major=$((major + 1)); minor=0; patch=0 ;;
    *) echo "Usage: $0 patch|minor|major (current: $current)"; exit 1 ;;
esac

new="$major.$minor.$patch"
echo "$new" > VERSION
echo "Version: $current -> $new"
