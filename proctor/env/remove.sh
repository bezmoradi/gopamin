#!/bin/sh
# Deletes one generated project from the instance's work folder.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
rm -rf "$project"
