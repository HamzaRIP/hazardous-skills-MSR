#!/usr/bin/env bash
# One-time install of the free sandbox tools (Homebrew). Safe to re-run.
set -euo pipefail
export PATH=/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:$PATH  # Docker Desktop credential helper, if installed
brew install colima docker kind kubectl shellcheck
echo "Installed: $(colima version | head -1) | $(docker --version) | $(kind version) | $(kubectl version --client | head -1)"
