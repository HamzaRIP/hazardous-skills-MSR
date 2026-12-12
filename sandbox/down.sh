#!/usr/bin/env bash
# Delete the cluster and stop Colima.
set -uo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH  # Docker Desktop credential helper, if installed
kind delete cluster --name skills-sandbox
colima stop
echo "Sandbox stopped."
