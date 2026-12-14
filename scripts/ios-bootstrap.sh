#!/usr/bin/env bash
# Run INSIDE the macOS VM (over SSH from the opencode container) after first
# boot and account creation via the web viewer. EXPERIMENTAL: this targets the
# dockurr/macos VM from docker-compose.ios.yml. Steps fail soft — on a VM
# without working Xcode/Simulator support, later steps report and continue.
#
# Usage (from the opencode container):
#   ssh -p 50922 user@macos 'bash -s' < scripts/ios-bootstrap.sh
#   # inside the Compose network the ssh host is `macos`, port 10022.
set -uo pipefail

log() { printf '[ios-bootstrap] %s\n' "$*"; }

log "host: $(sw_vers -productVersion 2>/dev/null || uname -a)"
log "arch: $(uname -m)"

# Homebrew (skip if Xcode CLT is missing and brew cannot bootstrap)
if ! command -v brew >/dev/null 2>&1; then
  log "installing Homebrew..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || \
    log "WARNING: Homebrew install failed (needs Xcode Command Line Tools: xcode-select --install)"
fi
if [ -x /opt/homebrew/bin/brew ]; then eval "$(/opt/homebrew/bin/brew shellenv)"; fi

if xcodebuild -version >/dev/null 2>&1; then
  log "xcodebuild: $(xcodebuild -version | head -1)"
else
  log "WARNING: xcodebuild unavailable — Simulator/Xcode builds will not work on this VM"
fi

command -v mise >/dev/null 2>&1 || { log "installing mise..."; curl -fsSL https://mise.run | sh; }
export PATH="$HOME/.local/bin:$PATH"
if command -v mise >/dev/null 2>&1; then
  mise use -g node@lts || log "WARNING: mise node setup failed"
else
  log "WARNING: mise setup skipped"
fi

command -v maestro >/dev/null 2>&1 || log "installing Maestro CLI..."
command -v maestro >/dev/null 2>&1 || curl -fsSL "https://get.maestro.mobile.dev" | bash || log "WARNING: Maestro install failed"

log "done. Enable Remote Login for SSH; from opencode use IOS_MAC_HOST=macos."
log "Metro tunnel (inside VM): ssh -L 8081:localhost:8081 user@macos  # run from opencode container"
