#!/bin/sh
# Deletes one generated project from the instance's work folder.
set -eu
. "$(dirname "$0")/project.sh"
rm -rf "$project"
