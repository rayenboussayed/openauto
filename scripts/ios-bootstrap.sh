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

# Homebrew: installed by the user (https://brew.sh), never by piping a remote
# script into a shell. It also needs Xcode Command Line Tools.
if ! command -v brew >/dev/null 2>&1; then
  log "WARNING: Homebrew is missing. Install it from https://brew.sh (needs Xcode CLT: xcode-select --install), then re-run."
fi
if [ -x /opt/homebrew/bin/brew ]; then eval "$(/opt/homebrew/bin/brew shellenv)"; fi

if xcodebuild -version >/dev/null 2>&1; then
  log "xcodebuild: $(xcodebuild -version | head -1)"
else
  log "WARNING: xcodebuild unavailable — Simulator/Xcode builds will not work on this VM"
fi

# mise from Homebrew (a package manager, not a remote script).
if ! command -v mise >/dev/null 2>&1 && command -v brew >/dev/null 2>&1; then
  log "installing mise with Homebrew..."
  brew install mise || log "WARNING: brew install mise failed"
fi
export PATH="$HOME/.local/bin:$PATH"
if command -v mise >/dev/null 2>&1; then
  mise use -g node@lts || log "WARNING: mise node setup failed"
else
  log "WARNING: mise setup skipped"
fi

# Maestro: verify the installer against a pinned checksum before running it.
# Refresh the pin with: curl -fsSL https://get.maestro.mobile.dev | shasum -a 256
MAESTRO_INSTALL_SHA256=40115b628eb491f29d02275bc7e3db5334024ba4fdff7210a334fd3cf4a8f306
if ! command -v maestro >/dev/null 2>&1; then
  log "installing Maestro CLI..."
  maestro_tmp="$(mktemp)"
  if curl -fsSL "https://get.maestro.mobile.dev" -o "$maestro_tmp" \
       && echo "${MAESTRO_INSTALL_SHA256}  ${maestro_tmp}" | shasum -a 256 -c - \
       && bash "$maestro_tmp"; then
    :
  else
    log "WARNING: Maestro install failed (checksum mismatch or download error)"
  fi
  rm -f "$maestro_tmp"
fi

log "done. Enable Remote Login for SSH; from opencode use IOS_MAC_HOST=macos."
log "Metro tunnel (inside VM): ssh -L 8081:localhost:8081 user@macos  # run from opencode container"
