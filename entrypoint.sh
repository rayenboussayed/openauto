#!/usr/bin/env bash
set -euo pipefail

H=/home/opencode
CFG="$H/.config/git/config"
UID_N="$(id -u opencode)"
GID_N="$(id -g opencode)"
SSH_HOST_KEYS=(id_ed25519 id_rsa id_ecdsa identity)
DIND_WAIT_SECONDS="${DIND_WAIT_SECONDS:-180}"
MCP_WAIT_SECONDS="${MCP_WAIT_SECONDS:-300}"

log() { printf '[entrypoint] %s\n' "$*" >&2; }
gcfg() { git config --file "$CFG" "$@"; }

stage_public_ssh_files() {
  local dir="$H/.ssh" f n
  mkdir -p "$dir" && chmod 700 "$dir"
  [ -d "$H/.ssh-host" ] || return 0
  for f in "$H/.ssh-host"/* "$H/.ssh-host"/.[!.]*; do
    [ -f "$f" ] || continue
    n="$(basename "$f")"
    case "$n" in
      authorized_keys|environment) continue ;;
      *.pub|known_hosts*|allowed_signers|config) ;;
      *) continue ;;
    esac
    cp -fL "$f" "$dir/$n"
    chmod 644 "$dir/$n"
  done
  log "staged public SSH files"
}

load_env_key() {
  local key="${SSH_PRIVATE_KEY:-}" pub name=id_ed25519
  unset SSH_PRIVATE_KEY
  [ -n "$key" ] || return 0
  key="$(printf '%s\n' "$key" | tr -d '\r')"
  pub="$(printf '%s\n' "$key" | ssh-keygen -y -f /dev/stdin 2>/dev/null || true)"
  [ -n "$pub" ] || { log "WARNING: SSH_PRIVATE_KEY could not be parsed"; return 0; }
  case "$pub" in ssh-rsa*) name=id_rsa ;; ecdsa-*) name=id_ecdsa ;; esac
  printf '%s\n' "$pub" > "$H/.ssh/$name.pub"
  chmod 644 "$H/.ssh/$name.pub"
  if printf '%s\n' "$key" | ssh-add - >/dev/null 2>&1; then
    log "loaded SSH_PRIVATE_KEY into ssh-agent"
  else
    log "WARNING: SSH_PRIVATE_KEY could not be loaded into ssh-agent"
  fi
}

start_ssh_agent() {
  local sockdir="$H/.ssh/agent"
  local sock="$sockdir/agent.sock"
  local key
  mkdir -p "$sockdir" && chmod 700 "$sockdir"
  rm -f "$sock"
  if ! eval "$(ssh-agent -s -a "$sock")" >/dev/null 2>&1 || [ ! -S "$sock" ]; then
    log "WARNING: could not start ssh-agent at $sock"
    return 0
  fi
  export SSH_AUTH_SOCK="$sock"
  for key in "${SSH_HOST_KEYS[@]/#/$H/.ssh-host/}" "$H/.ssh-host"/github_*; do
    case "$key" in *.pub) continue ;; esac
    [ -f "$key" ] || continue
    if ssh-add "$key" >/dev/null 2>&1; then log "loaded $(basename "$key") into ssh-agent"; fi
  done
  load_env_key
  rm -f "${SSH_HOST_KEYS[@]/#/$H/.ssh/}" "$H/.ssh/.key" "$H/.ssh/.agent-key"
  if ! ssh-add -l >/dev/null 2>&1; then
    log "WARNING: ssh-agent has no keys - git push/signing may fail"
  fi
}

seed_base_skill() {
  local src=/opt/opencode-base-skills/find-skills/SKILL.md
  local dir="$H/.config/opencode/skills/find-skills"
  [ -f "$src" ] || return 0
  [ -f "$dir/SKILL.md" ] && return 0
  mkdir -p "$dir"
  cp -f "$src" "$dir/SKILL.md"
  chown -R "$UID_N:$GID_N" "$dir"
  log "seeded find-skills"
}

seed_fframes_skill() {
  local src=/opt/opencode-base-skills/fframes-video
  local dir="$H/.config/opencode/skills/fframes-video"
  [ -d "$src" ] || return 0
  [ -f "$dir/SKILL.md" ] && return 0
  mkdir -p "$dir"
  cp -a "$src/." "$dir/"
  chown -R "$UID_N:$GID_N" "$dir"
  log "seeded fframes-video skill"
}

seed_agents_md() {
  local src=/etc/opencode/AGENTS.md
  local dir="$H/.config/opencode"
  local dst="$dir/AGENTS.md"
  [ -s "$src" ] || { log "WARNING: $src missing or empty - agents will not receive AGENTS.md"; return 0; }
  [ -s "$dst" ] && return 0
  mkdir -p "$dir"
  cp -f "$src" "$dst"
  chown "$UID_N:$GID_N" "$dst"
  chmod 0644 "$dst"
  log "seeded AGENTS.md into $dst"
}

configure_signing() {
  local k="$GIT_SIGNING_KEY" signing="" pub="" agent_keys="" p email
  [ -n "${SSH_AUTH_SOCK:-}" ] && agent_keys="$(ssh-add -L 2>/dev/null | grep -v '^The agent' || true)"
  case "$k" in
    agent) pub="$(head -n1 <<<"$agent_keys")"; [ -n "$pub" ] && signing="key::$pub" ;;
    key::*) pub="${k#key::}"; signing="$k" ;;
    ssh-*|ecdsa-*|sk-*) pub="$k"; signing="key::$k" ;;
    *)
      p="${k/#\~/$H}"
      [ "${p:0:1}" = / ] || p="$H/.ssh/$p"
      if [ "${p%.pub}" != "$p" ]; then
        pub="$(cat "$p" 2>/dev/null || true)"
        signing="$p"
        if [ -n "$pub" ] && ! grep -qF "$(awk '{print $2}' <<<"$pub")" <<<"$agent_keys" && [ -f "${p%.pub}" ]; then
          signing="${p%.pub}"
        fi
      elif [ -f "$p" ]; then
        signing="$p"
        pub="$(cat "$p.pub" 2>/dev/null || ssh-keygen -y -P '' -f "$p" 2>/dev/null || true)"
      fi ;;
  esac
  if [ -z "$signing" ] || [ -z "$pub" ]; then
    log "WARNING: GIT_SIGNING_KEY could not be resolved - commits will not be signed"
    return 0
  fi
  gcfg gpg.format ssh
  gcfg user.signingkey "$signing"
  gcfg commit.gpgsign true
  gcfg tag.gpgsign true
  email="$(git config --get user.email || echo '*')"
  printf '%s namespaces="git" %s\n' "$email" "$(awk '{print $1" "$2}' <<<"$pub")" > "$H/.config/git/allowed_signers"
  gcfg gpg.ssh.allowedSignersFile "$H/.config/git/allowed_signers"
  log "commit signing enabled ($(awk '{print $1}' <<<"$pub") key)"
}

configure_git() {
  local hostcfg="$H/.gitconfig-host" from_host="" tilde='~'
  mkdir -p "$(dirname "$CFG")"
  gcfg init.defaultBranch main
  gcfg safe.directory '*'
  if [ -f "$hostcfg" ]; then
    if [ -z "${GIT_USER_NAME:-}" ]; then GIT_USER_NAME="$(git config --file "$hostcfg" user.name 2>/dev/null || true)"; from_host=1; fi
    if [ -z "${GIT_USER_EMAIL:-}" ]; then GIT_USER_EMAIL="$(git config --file "$hostcfg" user.email 2>/dev/null || true)"; from_host=1; fi
    if [ -z "${GIT_SIGNING_KEY:-}" ]; then GIT_SIGNING_KEY="$(git config --file "$hostcfg" user.signingkey 2>/dev/null || true)"; from_host=1; fi
    case "${GIT_SIGNING_KEY:-}" in
      "$tilde/"*) [ -n "${HOST_HOME:-}" ] && GIT_SIGNING_KEY="${HOST_HOME}${GIT_SIGNING_KEY#"$tilde"}" ;;
    esac
  fi
  if [ -n "${GIT_USER_NAME:-}" ]; then gcfg user.name "$GIT_USER_NAME"; fi
  if [ -n "${GIT_USER_EMAIL:-}" ]; then gcfg user.email "$GIT_USER_EMAIL"; fi
  if [ -n "$from_host" ]; then log "git identity read from host ~/.gitconfig"; fi
  if [ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]; then
    gcfg credential.https://github.com.helper '!gh auth git-credential'
  fi
  if [ -n "${GIT_SIGNING_KEY:-}" ]; then configure_signing; fi
}

activate_kits() {
  # Kit tooling is baked at build time (WEB_KIT/ANDROID_KIT/IOS_KIT build args);
  # the runtime env mirrors them for reporting. Missing binaries warn, never fail.
  log "kits: WEB_KIT=${WEB_KIT:-1} ANDROID_KIT=${ANDROID_KIT:-0} IOS_KIT=${IOS_KIT:-0}"
  if [ "${ANDROID_KIT:-0}" = "1" ]; then
    if command -v adb >/dev/null 2>&1 && command -v sdkmanager >/dev/null 2>&1; then
      log "android kit ready (adb $(adb --version 2>/dev/null | head -1 | awk '{print $NF}'))"
    else
      log "WARNING: ANDROID_KIT=1 but adb/sdkmanager not found - rebuild with ANDROID_KIT=1"
    fi
    [ -e /dev/kvm ] || log "hint: no /dev/kvm in this container (expected); the android-emulator sibling service needs /dev/kvm on the Docker HOST"
  fi
  if [ "${IOS_KIT:-0}" = "1" ]; then
    if [ -x "$HOME/.local/share/swiftly/bin/swiftly" ]; then
      log "ios kit ready (swiftly; macos host: ${IOS_MAC_HOST:-unset})"
    else
      log "WARNING: IOS_KIT=1 but swiftly not found - rebuild with IOS_KIT=1"
    fi
  fi
}

mcp_health_url() {
  local url="${MCP_GATEWAY_URL:-}"
  [ -n "$url" ] || return 1
  url="${url%/}"
  url="${url%/mcp}"
  printf '%s/health\n' "$url"
}

wait_for_service() {
  local label="$1" limit="$2" start=$SECONDS
  shift 2
  log "waiting for $label (up to ${limit}s)"
  until "$@" >/dev/null 2>&1; do
    if (( SECONDS - start >= limit )); then
      log "ERROR: $label not ready after ${limit}s"
      return 1
    fi
    sleep 1
  done
  log "$label ready"
}

# Cheap DinD probe: GET /_ping instead of `docker info` (which enumerates all
# containers/images and can exceed a short timeout while DinD is restoring
# persisted containers). Remembers the last error for the failure hint.
DIND_PROBE_ERR=""
dind_ready() {
  local hp="${DOCKER_HOST#tcp://}" err
  [ "$hp" != "$DOCKER_HOST" ] && [ -n "$hp" ] || return 1
  if err=$(curl -fsS --noproxy '*' --connect-timeout 3 --max-time 15 "http://${hp}/_ping" 2>&1 >/dev/null); then
    DIND_PROBE_ERR=""
    return 0
  fi
  DIND_PROBE_ERR="$err"
  return 1
}

wait_for_dependencies() {
  local health_url
  if [ -n "${DOCKER_HOST:-}" ]; then
    if ! wait_for_service "DinD at $DOCKER_HOST" "$DIND_WAIT_SECONDS" dind_ready; then
      log "hint: check the docker service logs and DOCKER_HOST=$DOCKER_HOST (last probe error: ${DIND_PROBE_ERR:-none})"
      return 1
    fi
  else
    log "DOCKER_HOST is unset - skipping DinD readiness check"
  fi
  if health_url="$(mcp_health_url)"; then
    if ! wait_for_service "MCP gateway at $health_url" "$MCP_WAIT_SECONDS" \
      curl --noproxy '*' -fsS --connect-timeout 3 --max-time 15 -o /dev/null "$health_url"; then
      log "hint: check the mcp-gateway service logs and $health_url"
      return 1
    fi
  else
    log "MCP_GATEWAY_URL is unset - skipping MCP gateway readiness check"
  fi
}

start_browse_relay() {
  local dir="$H/.local/state/browse"
  command -v browse >/dev/null 2>&1 || { log "WARNING: browse is not installed - relay not started"; return 0; }
  mkdir -p "$dir/logs"
  : > "$dir/install.log"
  # Mirror the install output into the container log: it carries the relay address and pairing code.
  (
    if browse install --remote --no-open --no-wait 2>&1 | while IFS= read -r line; do
         printf '[browse] %s\n' "$line" >&2
         printf '%s\n' "$line" >> "$dir/install.log"
       done; then
      printf '[browse] Host relay address: localhost:%s\n' "$OPENCODE_BROWSER_PORT" >&2
    else
      log "WARNING: browse install failed - see $dir/install.log"
    fi
  ) &
  log "browse relay install started - relay address and pairing code follow ($dir/install.log)"
}

refresh_skills_snapshot() {
  local repo="$H/.agents" msg
  env -u GH_TOKEN -u GITHUB_TOKEN -u OPENCODE_API_KEY -u OPENCODE_PASSWORD \
    -u POSTHOG_PERSONAL_API_KEY -u DOCKER_HOST npx -y skills update -g -y \
    || { log "WARNING: skills update failed - keeping the previous snapshot"; return 0; }
  mkdir -p "$repo" || { log "WARNING: cannot create $repo"; return 0; }
  [ -d "$repo/.git" ] || git -C "$repo" init -q || { log "WARNING: could not init skills git repo"; return 0; }
  git -C "$repo" add -A || { log "WARNING: could not stage skills changes"; return 0; }
  git -C "$repo" diff --cached --quiet && return 0
  msg="skills: auto-update $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if git -C "$repo" commit -q -m "$msg"; then
    log "committed skills snapshot: $msg"
  else
    log "WARNING: skills snapshot commit failed"
  fi
}

if [ "$(id -u)" = 0 ]; then
  for d in .agents .config .config/opencode .config/opencode/skills .local .local/share .local/share/opencode .local/state .cache workspace; do
    [ -d "$H/$d" ] || continue
    [ "$(stat -c %u "$H/$d")" = "$UID_N" ] || chown -R "$UID_N:$GID_N" "$H/$d"
  done
  stage_public_ssh_files
  chown -R "$UID_N:$GID_N" "$H/.ssh"
  seed_base_skill
  seed_fframes_skill
  seed_agents_md
  case "${HOST_HOME:-}" in
    ""|/|"$H") ;;
    /*)
      if mkdir -p "$HOST_HOME" && ln -sfn "$H/.ssh" "$HOST_HOME/.ssh"; then
        log "linked $HOST_HOME/.ssh -> $H/.ssh"
      else
        log "WARNING: could not link $HOST_HOME/.ssh - host signingKey paths will not resolve"
      fi ;;
    *) log "WARNING: HOST_HOME=$HOST_HOME is not an absolute path - ignoring" ;;
  esac
  export HOME="$H" USER=opencode LOGNAME=opencode SHELL=/bin/bash
  exec setpriv --reuid="$UID_N" --regid="$GID_N" --init-groups "$0" "$@"
fi

export HOME="$H"
start_ssh_agent
configure_git
activate_kits
# Fallback: ensure AGENTS.md is injected even if the root branch didn't seed it.
if [ ! -s "$H/.config/opencode/AGENTS.md" ] && [ -s /etc/opencode/AGENTS.md ]; then
  mkdir -p "$H/.config/opencode"
  cp -f /etc/opencode/AGENTS.md "$H/.config/opencode/AGENTS.md"
  chown "$(id -u):$(id -g)" "$H/.config/opencode/AGENTS.md"
  chmod 0644 "$H/.config/opencode/AGENTS.md"
  log "seeded AGENTS.md into $H/.config/opencode/AGENTS.md (fallback)"
fi
export OPENCODE_BROWSER_PORT="${OPENCODE_BROWSER_PORT:-31000}"
( refresh_skills_snapshot ) > "$H/.local/share/opencode/skills-update.log" 2>&1 &
log "skills refresh started in background (~/.local/share/opencode/skills-update.log)"
start_browse_relay
case "${1:-}" in
  opencode) wait_for_dependencies ;;
esac
exec "$@"
