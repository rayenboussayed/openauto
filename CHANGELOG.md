# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

**No versioned release has been tagged yet.** Everything is listed under Unreleased. When you cut the first
release, rename that section to `[x.y.z] - YYYY-MM-DD`, tag the commit, and add the version links at the bottom.

## [Unreleased]

### Added

- **Autoheal sidecar.** `willfarrell/autoheal` runs from the shared `docker-compose.health.yml`, which the
  Makefile appends to every stack (`AUTOHEAL_CONTAINER_LABEL: all`), and restarts any container whose healthcheck
  turns `unhealthy` - the gap plain Docker leaves, since a restart policy only acts on process exit. It mounts
  the host Docker socket (trusted, like the gateway's control-plane access), drops all capabilities, and carries
  `restart: unless-stopped` itself. *(docker-compose.health.yml, Makefile, README.md)*

- **Quality-bar skills: `unslop-anything` and `safe-anything`.** Both are installed user-wide for
  OpenCode under `~/.agents/skills/` (persisted, kept current by the container-start skills update)
  and enforced by `AGENTS.md`: UI work must go through the unslop skill flow and the detector must
  exit 0 at `--fail-on minor`; every project must pass `safe-anything --fail-on low` (exit 2 is
  "not checked", never clean). `safe-anything` is also an always-on local MCP server in
  `opencode.jsonc` (`scan`, `list_rules`). Deep usage docs in the README; CI in
  `.github/workflows/security.yml` plus the `scripts/unslop-ci.yml` / `scripts/safe-ci.yml`
  templates. *(opencode.jsonc, AGENTS.md, README.md, scripts/)*
- **Security gate for this repository.** `.github/workflows/security.yml` runs `safe-anything` on
  every push, PR and weekly, uploading SARIF to the Security tab, with a committed
  `.safe-anything-baseline.json` for the reviewed exceptions (documentation false positives and the
  privileged DinD daemon). *(github/workflows/security.yml, .safe-anything-baseline.json)*
- **TLA-ts formal-verification gate for TypeScript projects.** The official `tla` skill
  (`aidenybai/tla-ts`, vetted with safe-anything before install) and the `tla` CLI are available, and
  `AGENTS.md` makes the gate mandatory: model the behavior, then
  `npx tla "<models/*.ts>" -checkDeadlock -strictThrows -noTE -workers auto` must exit 0. Only `0` is a
  pass, every documented failure code is listed, invariants/bounds/constraints/fairness may never be
  weakened to pass, and a pass covers only the explored model within its bounds. `scripts/tla-ci.yml`
  is the ready-to-copy workflow. *(AGENTS.md, README.md, scripts/tla-ci.yml)*
- **"Never stop never wait" working policy.** `AGENTS.md` now requires non-blocking operation: long
  shell commands run in the background and subagents are always dispatched in the background, with
  every wait filled by the next independent step; no polling, sleeping or rerunning a running
  command; independent calls are batched; long bounded work is delegated with a contract and
  background writers get an isolated worktree; every wait is capped and non-interactive; and the
  agent stays resourceful (exhausts the environment before asking) and optimistic (closes every loop
  before declaring done). *(AGENTS.md)*
- **Retry plugins for provider failures.** `opencode.jsonc` now loads `Xda1Dan/opencode-provider-retry`
  (pinned commit `ad168dd`) and `@misakacloud/opencode-auto-retry@0.1.3`, both V2 plugins scanned clean
  with safe-anything. provider-retry replaces `opencode-sticky-retry`, which is V1-only and cannot run
  in OpenCode V2: it retries transient provider failures in place with backoff and jitter, honors
  rate-limit `Retry-After`, fails fast on quota/billing/auth/context overflow, and auto-resumes dead
  sessions with a synthetic message. auto-retry continues content-filter stops using rules in the
  global `~/.config/opencode/auto-retry.jsonc`. *(opencode.jsonc, README.md)*

### Changed

- **Autoheal is label-scoped instead of daemon-wide.** `AUTOHEAL_CONTAINER_LABEL` changed from `all` to
  `autoheal`, and every stack service carries `labels: [autoheal=true]`. With `all`, autoheal also
  restarted gateway-spawned MCP server containers: `mcp/n8n` is a stdio-only server whose image
  healthcheck probes `http://127.0.0.1:3000/health`, which can never pass, so it was restarted every
  ~70 s. Each restart broke the gateway's stdio handshake, left `/health` hanging, and the OpenCode
  entrypoint then burned its whole 300 s MCP wait before the container healthcheck expired and autoheal
  restarted it too - a self-sustaining loop. *(docker-compose.health.yml, docker-compose.opencode.yml,
  docker-compose.n8n.yml, docker-compose.android.yml, docker-compose.ios.yml)*
- **Healthcheck start budget widened.** `--start-period` went from 120 s to 420 s: the server cannot
  listen before the MCP gateway is ready, and the entrypoint waits up to `MCP_WAIT_SECONDS=300` for it,
  so the old 120 s + 3x60 s retries budget could expire before a cold start finished and autoheal would
  restart a container that was merely still starting. *(Dockerfile)*
- **`CAP_KILL` for the OpenCode container.** `cap_drop: [ALL]` stays, but `cap_add` now includes `KILL` so tini
  (PID 1, running as root) can forward SIGTERM/SIGINT to the server's process group (running as `opencode`).
  Without it every stop printed `[FATAL tini (1)] Unexpected error when forwarding signal: 'Operation not
  permitted'` and the server was killed by the cgroup teardown instead of shutting down gracefully.
  *(docker-compose.opencode.yml, LESSON.md)*
- **Default log level for the OpenCode server.** The image CMD no longer passes `--log-level all`, so the
  server runs at OpenCode's default level instead of writing every log record to the session volume (the
  verbose log reached 32 MB). Pass `--log-level` in a compose `command:` override when debugging.
  *(Dockerfile)*
- **Remote installers verify checksums.** The Dockerfile now installs rustup from the official
  `rustup-init` binary with its published SHA-256, mise from the pinned GitHub release tarball with
  `SHASUMS256.txt`, SDKMAN from the pinned CLI release zip with a pinned SHA-256, and Maestro with a
  pinned installer checksum. `scripts/ios-bootstrap.sh` no longer pipes remote scripts: it uses
  Homebrew for mise and a checksum-verified Maestro installer, and tells you to install Homebrew from
  https://brew.sh when it is missing. *(Dockerfile, scripts/ios-bootstrap.sh)*

- **fframes programmatic video toolchain (`@dmtrKovalenko/fframes`).** `cargo-fframes` CLI installed
  by default in the image (`cargo install --locked cargo-fframes`) with its system deps (yasm, nasm,
  ffmpeg, libx264/x265/opus/vpx dev, libclang-dev, clang, ninja-build, libasound2-dev). The
  `fframes-video` skill (SKILL.md + references/design.md, api.md, audio.md, 3d.md, captions.md)
  is seeded by default into `~/.config/opencode/skills/fframes-video/` via the entrypoint.
  *(Dockerfile, entrypoint.sh, AGENTS.md)*
- **Startup readiness checks for DinD and the MCP gateway.** Before launching `opencode`, the entrypoint waits for
  `docker info` over `DOCKER_HOST` and for the gateway's `/health` endpoint to return HTTP 200. Defaults are 60s and
  300s (`DIND_WAIT_SECONDS`, `MCP_WAIT_SECONDS`); a timeout exits with an actionable log instead of starting
  OpenCode with broken tools. *(entrypoint.sh, README.md)*
- **Chromium browser suite.** The image now installs `chromium`, `chromium-common`, `chromium-driver`
  (`chromedriver`), `chromium-sandbox`, `chromium-shell`, `chromium-headless-shell`, `chromium-l10n`,
  `fonts-liberation` and `libgl1-mesa-dri` for container-local headless automation. The sandbox cannot initialize
  under the container's `no-new-privileges`/capability-drop settings, so trusted automation uses `--no-sandbox`; the
  distinction from Opencode Browse and the full flag guidance are in `AGENTS.md`. *(Dockerfile, AGENTS.md, README.md)*
- **`LESSON.md` project memory.** Added the repository's first `LESSON.md` and a global rule that every project keeps
  one for durable, transferable lessons (not a changelog or diary). The rule links the LESSON.md format at
  https://lesson.md/LESSON.md for learner-facing eLearning content and defines a plain-Markdown engineering log for
  code projects. *(AGENTS.md, LESSON.md, README.md)*
- **`TODO.md` working plan.** Added a global rule that agents create a titled, described task/subtask list before
  non-trivial work, keep its statuses current, and delete it when no open or blocked items remain. *(AGENTS.md)*
- **Optional native mobile dev kits.** `WEB_KIT` (default 1, Chromium + mise), `ANDROID_KIT` (SDKMAN
  Java/Kotlin/Gradle/Maven, Android SDK, scrcpy, Maestro, Appium) and `IOS_KIT` (Swiftly + Linux Swift,
  iOS client helpers, optional Flutter) are build-time layers in the Dockerfile, selected in `.env`.
  New `docker-compose.android.yml` (budtmo emulator sibling service behind the `android` Compose profile,
  `/dev/kvm`, loopback ports) and experimental `docker-compose.ios.yml` (dockurr/macos VM behind the `ios`
  profile + remote-executor wiring), the Maestro/mobile-mcp/Appium MCP servers in `opencode.jsonc`
  (`disabled: true` by default), `make run-android`/`run-ios`/`build-android`/`build-ios`
  targets, and `scripts/ios-bootstrap.sh`. Kit-off layers download nothing, so the default build stays fast.
  *(Dockerfile, docker-compose.opencode.yml, docker-compose.android.yml, docker-compose.ios.yml,
  opencode.jsonc, Makefile, entrypoint.sh, AGENTS.md, README.md)*

### Changed

- **Restart policy: services self-heal instead of staying dead.** Every service in every Compose stack -
  `mcp-gateway`, `docker` and `opencode` in `docker-compose.opencode.yml`, the `postgres`/`n8n`/`searxng`
  hardening anchor in `docker-compose.n8n.yml`, the Android emulator and the macOS VM - now uses
  `restart: unless-stopped` instead of `restart: no`. This reverses the
  2026-12-12 "fail visibly" decision at the user's request: a crashed service comes back on its own, while the
  first failure is still readable in the logs. Healthcheck failures still never trigger a restart in plain Docker
  (only process exit does). *(docker-compose.opencode.yml, docker-compose.n8n.yml, docker-compose.android.yml,
  docker-compose.ios.yml, LESSON.md)*

- **Scoped documentation hierarchy.** `AGENTS.md` now requires each meaningful subpath/scope/namespace to carry its
  own `AGENTS.md`, `README.md`, `CHANGELOG.md` and `LESSON.md`, with the root documents acting as the index and the
  nearest scope owning local details. It also reconciles `LESSON.md` as the canonical lesson filename. This repository
  is currently flat, so no nested scope documents exist yet. *(AGENTS.md, README.md)*
- **Agent guidance now covers design quality and project decision records.** `AGENTS.md` gained a design gate to run
  before coding and after deep investigation, references for design patterns/SOLID/system design/design systems, a
  project-level decision-log template, and rules to keep each project's `AGENTS.md`, `README.md`, `CHANGELOG.md` and
  `LESSON.md` current, then commit and push them with the change. The Browse guidance was expanded and renamed
  "Opencode Browse", and a "Chromium Browser" section documents the container-local browser.
  *(AGENTS.md, README.md)*
- **Expanded MCP gateway and skill-routing guidance.** `AGENTS.md` now explains how to discover, inspect
  and call gateway tools in Code Mode, lists the 19 catalog servers and the gateway's security boundaries,
  and adds a domain index of the installed skills with per-section pointers. *(AGENTS.md, README.md)*
- **Config file renamed to `opencode.jsonc`.** `opencode.json` → `opencode.jsonc` with unchanged content
  (valid JSON, which is also valid JSONC — OpenCode accepts `opencode.json(c)` in `/etc/opencode`). The Dockerfile
  COPY/test and the read-only Compose mount use the new name; docs updated. Earlier entries keep the old name as
  history. *(opencode.jsonc, Dockerfile, docker-compose.opencode.yml, AGENTS.md, README.md)*
- **`browse` relay output reaches the container log and the relay is published on the host.** The entrypoint runs
  the image's `browse install --remote --no-open --no-wait` in the background at startup (no per-start `npx`
  download) and mirrors its output — relay address and one-time pairing code — into the container log with a
  `[browse]` prefix, next to `~/.local/state/browse/install.log`. The `opencode` service publishes the relay on
  host loopback as `127.0.0.1:31100:31100` (`OPENCODE_BROWSER_PORT`; the `31000–31099` range belongs to DinD), so
  the host browser pairs against `localhost:31100`. The host and container ports must match: browse binds the
  pairing proof to the relay port, so a remapped host port fails with "wrong pairing code". Only browser pairing
  remains. *(entrypoint.sh, docker-compose.opencode.yml, AGENTS.md, README.md)*
- **`github_*` SSH keys are loaded into the agent.** The entrypoint now loads every private key named `github_*` from
  the host `~/.ssh` mount in addition to the standard names (`id_ed25519`, `id_rsa`, `id_ecdsa`, `identity`), so
  custom-named GitHub auth and signing keys work without a manual `ssh-add`. *(entrypoint.sh, AGENTS.md, README.md)*
  from the pinned `1.6.0` to `latest` (`@el4cteo/fast-anything@latest`); the npm install line uses
  `${FAST_ANYTHING_VERSION:-latest}` so an empty/unset build arg still resolves to the latest release. The
  `FAST_ANYTHING_VERSION` build arg remains overridable. *(Dockerfile, README.md)*
- **OpenCode Browser (`browse`) enabled by default.** Removed `"disabled": true` from the `browse` entry in
  `opencode.json` so the MCP server ships enabled; pairing with the host browser is still required before use.
  *(opencode.json, AGENTS.md, README.md)*
- **Voicebox MCP network renamed `voicebox-net` → `voicebox_voicebox-net`.** `docker-compose.opencode.yml`
  `networks.voicebox-net` keeps the `voicebox-net` key but `name: voicebox_voicebox-net`, `external: true`. OpenCode
  reuses voicebox's own project-prefixed network (`voicebox` project + `voicebox-net` ⇒ `voicebox_voicebox-net`;
  `networks.voicebox-net` `name` unset in `../voicebox`) instead of a separate `voicebox-net`. No
  `docker network create voicebox-net` and no `voicebox-compose.shared.yml` needed for the simplest path: **start
  voicebox first** on the same daemon, then recreate opendocker; verify `docker network inspect voicebox_voicebox-net`.
  `http://voicebox:17493/mcp`, `X-Voicebox-Client-Id`, `container_name`, `0.0.0.0`, `17493`, `127.0.0.1:17600`,
  non-loopback/no-`Origin`, `VOICEBOX_ALLOWED_HOSTS`, DinD-outer-daemon, `make`, `opendocker` unchanged. **NOT
  universal:** name is `<voicebox-project>_voicebox-net`; breaks under `COMPOSE_PROJECT_NAME`, `name:`,
  `--project-name`, `--project-directory`, different dir, `COMPOSE_FILE`, `include`/`-f`, rename; then set
  `networks.voicebox-net.name` (e.g. `docker-compose.custom.yml`) or a stable shared `name`. `voicebox-compose.shared.yml`
  updated to `name: voicebox_voicebox-net` (optional `external` + `docker network create voicebox_voicebox-net`).
  *(docker-compose.opencode.yml, voicebox-compose.shared.yml, README.md)*

### Fixed

- **Opencode healthcheck too strict under disk load.** The `opencode` healthcheck (`curl :4000/api/info`) had a
  5s timeout, so a live server stuck in `D` state (`balance_dirty_pages`) under host-wide I/O saturation was
  marked unhealthy over and over. It now runs every 60s with a 30s timeout and a 120s start period.
  *(Dockerfile)*
- **DinD cold-start healthcheck window too short for a populated `dind-data` volume.** A default
  `make run-clean` built fine (kits off, no sibling services created) but DinD was declared unhealthy
  while restoring persisted containers (~2 min), so `opencode` never started and the trap tore the stack
  down. Widened the `docker` healthcheck (`start_period 90s`, `retries 30`) and the entrypoint DinD wait
  (`DIND_WAIT_SECONDS` default 60 → 180). Also pinned the previously unset `N8N_ENCRYPTION_KEY` (value
  taken unchanged from the `n8n-data` volume config — no rotation) and generated a stable
  `SEARXNG_SECRET` in `.env`, silencing the interpolation warnings. No dead DinD containers existed to
  prune; the unmount failures in the log were the now-restored `madrasati-*` containers.
  *(docker-compose.opencode.yml, entrypoint.sh, .env)*
- **DinD subnet collision blackholed opencode↔DinD traffic (root cause of the Dec 15 cold-start failure).**
  The widened healthcheck passed and DinD reported Healthy, but the entrypoint's `docker info` probe over TCP
  timed out for a full 180s — warm restarts failed too. Cause: host `docker-net` had been reallocated
  `172.18.0.0/16`, identical to the DinD-internal `iradable-net`; DinD's nested dockerd installs raw-table
  anti-spoof drops (`ip daddr 172.18.0.2 iifname != "br-…" drop`, 557 packets) that matched the host-assigned
  DinD IP, so ARP and gateway pings worked while TCP to `:2375` vanished. Fixes: pin both Compose networks
  outside the default `172.16.0.0/12` pool (`docker-net` `10.200.0.0/16`, default `10.201.0.0/16`) so nested
  allocations can never collide; entrypoint DinD probe now uses cheap `GET /_ping` (15s cap) and logs the last
  probe error instead of discarding it. Verified with two cold down/up cycles: DinD Healthy, entrypoint ready,
  opencode Healthy, peer TCP `docker info` instant, mobile MCPs still disabled.
  *(docker-compose.opencode.yml, entrypoint.sh, README.md)*

### Added

- **Rust toolchain + fast-anything perf loop (free, opt-in, optimize-first).** `Dockerfile` installs rustup
  stable (`cargo`, `rustc`, `rustfmt`, `clippy` from `https://rust-lang.org/tools/install/`, free) system-wide
  (`RUSTUP_HOME=/usr/local/rustup`, `CARGO_HOME=/usr/local/cargo`, on `PATH`, chowned to `opencode`) plus hard
  `apt` deps `ca-certificates`/`pkg-config`/`build-essential`/`python3-dev`, and prebuilt
  `@el4cteo/fast-anything@latest` (MIT/Apache-2.0, `FAST_ANYTHING_VERSION` pin + `fast-anything doctor` smoke test).
  Local MCP `fast-anything` (`fast-anything mcp`) added disabled by default; no new secret. Recorded fixtures live
  in `<proj>/.fast/` (gitignored + dockerignored; use synthetic workloads when sensitive). Agent rule: optimize
  same-language first, propose Rust port only with measured gap, user decides, `verify`+`check` before `enable`,
  reversible via `disable`/`FAST_ANYTHING_DISABLE=1`. Project-local perf skills pinned in `skills-lock.json`
  (`fast-anything`, `rust-performance`, `rust-hot-path`, `python-performance-optimization`, `nodejs-performance`,
  `node-bench`, `pyroscope`, `writing-for-agents`, `agents-md`).
  *(Dockerfile, docker-compose.opencode.yml, opencode.json, .gitignore, .dockerignore, AGENTS.md, README.md)*
- **OpenCode Browse (`@opencode/browse`, free, opt-in, remote-pairing).** `@opencode/browse@latest` (MIT, Node 22+)
  added to the npm install line in `Dockerfile` (native binary downloaded by the package). `browse` MCP server
  (`browse mcp`) added disabled by default to `opencode.json`. Lets the agent drive the user's real browser
  (tabs, logins, extensions) over a Tailscale/WireGuard network: run `browse install --remote` in the container,
  enter the printed address + one-time code in the Chrome extension on the user's machine. The relay port
  is pinned to `31000` via `OPENCODE_BROWSER_PORT` (already in the forwarded DinD range `31000–31099`, no extra
  port mapping). Everything runs locally — no cloud relay, no external service. Connection is unencrypted by
  browse itself — use a private network (Tailscale/WireGuard), not the open internet.
  *(Dockerfile, docker-compose.opencode.yml, opencode.json, AGENTS.md, README.md)*
  auto-detection, disabled by default until you have a Pro account and authorize with `/mcps`; `voicebox` is also
  disabled by default. Two user-wide OpenCode skills (`appllama-usage`, `appllama-app-design-skill`) installed under
  `~/.agents/skills/` and pinned in `~/.agents/.skill-lock.json`, outside the repo. *(opencode.json, README.md)*
- Optional gitignored local Compose override `docker-compose.custom.yml`: appended last by `make` (`DC` +
  `$(wildcard …)` → `-f`, only if present; `CUSTOM_COMPOSE=` disables; effective value passed to recursive
  `down`/`clean`), so users override `opencode`/`n8n`/etc. without editing tracked core; `.dockerignore`d; documented
  Compose v5.8.1 merge rules + caveats in `README.md`. *(Makefile, .gitignore, .dockerignore, README.md)*
- Rewritten `README.md` for non-technical users: plain-language explanation, per-platform install guides
  (Windows, macOS, Linux), pros and cons, use cases and a troubleshooting section [1504b5e].
- Rewritten `AGENTS.md` as a machine-wide guide for the agent: SSH/git/GitHub workflows, commit and tag signing,
  signature verification, `gh` usage and a FAQ [1504b5e].
- `CHANGELOG.md` (this file).
- OpenCode Console and OpenCode Go documentation: `opencode/<model>` and `opencode-go/<model>` prefixes,
  `OPENCODE_API_KEY` passing through the explicit `environment:` allowlist, saved `/connect` account precedence [0e74b9e].
- Expanded MCP stack: local servers `sequentialthinking`, `playwright`, `fetch`, `time`, `duckduckgo`,
  `markitdown`, `wikipedia-mcp`, `next-devtools-mcp`, `npm-sentinel`, `memory`, `aws-documentation`,
  `github-official`; remote servers proxied by the gateway `context7`, `deepwiki`, `microsoft-learn`;
  roughly 137 gateway tools, about 140 including the direct remotes [0e74b9e] [cddb0a1].
- `gh_grep` (public GitHub code search) and `cloudflare-docs` (direct remote) enabled by default;
  `cloudflare-docs` points at `https://docs.mcp.cloudflare.com/mcp` [0e74b9e].
- `memory` MCP server; its knowledge graph persists in the Docker-managed `claude-memory` volume, shared
  across projects [0e74b9e].
- OAuth-based MCP servers preconfigured but disabled by default (`"disabled": true`): `linear`, `notion`,
  `atlassian`, `sentry`, `figma`, `supabase` (read-only), `neon` (read-only), `vercel`, `cloudflare`, `stripe`,
  `posthog`, `eslint`, `astryx` [0e74b9e].
- Initial `docker-compose.mcp.yml` with the Docker MCP Gateway, wired into the agent via `opencode.json` [91bd0de].
- Universal config `opencode.json` mounted read-only at `/etc/opencode/opencode.json`: machine-wide, outranks
  global and project configs, allows every tool action and loads `AGENTS.md` [2fe292c].
- Docker image built from `platformatic/node-caged:slim` with OpenCode 2 installed from npm;
  Python, FFmpeg, git, git-lfs, GitHub CLI, `jq`, `yq`, ripgrep, `fd`, `sqlite3` and more [2fe292c].
- Host-based git setup: `~/.ssh` and `~/.gitconfig` mounted read-only, public keys staged and private keys loaded
  into an in-container agent, pre-trusted host keys for GitHub/GitLab/Bitbucket, `ssh_config` and
  `ssh_known_hosts` baked into the image [2fe292c].
- Resolve host `~/.gitconfig` signing paths inside the container via a symlinked `$HOST_HOME/.ssh` → `~/.ssh` [bef4b5c].
- Named volumes for sessions, config, workspace and cache; port published on `127.0.0.1` only; resource limits
  (4,096 processes, 8 GB memory) [2fe292c].
- `Makefile` targets: `run`, `run-clean`, `run-opencode-clean`, `run-n8n-clean`, `build`, `down`, `clean` [2fe292c].
- MCP stack included in the default flow: `make run` starts it alongside OpenCode; `make down` and
  `make clean` handle both stacks [98c6ff9].
- Four catalog MCP servers: `grafana`, `dockerhub`, `mcp-code-interpreter` and `n8n`. `memory` was already enabled, so
  the gateway now runs 19 servers and roughly 264 tools.
- `mcp-config.yml` holds non-secret catalog config (`n8n.api_url`), mounted read-only into the gateway.
  `.env.mcp.example` documents the optional Grafana, Docker Hub and n8n secret keys.
- A dedicated DinD daemon (`docker:dind`) for the agent's builds and test containers, with a Docker CLI and
  `buildx`/`compose` plugins copied from `docker:cli`. Ports `31000–31099` are forwarded from `127.0.0.1`; the
  daemon's ephemeral range is constrained to the same ports so `docker run -P` is host-reachable too. A `DinD`
  section in README and AGENTS.md documents port publishing.
- `DOCKER_CLI_TAG` build setting in `.env.example`.

### Changed

- `.env` no longer holds MCP credentials: the gateway now mounts `./.env.mcp` directly, which is never passed
  to the OpenCode container; `.env.mcp.example` is the tracked template; `.env.example` restored to the minimal
  application settings [946ab2d].
- MCP stack is mandatory in compose operations (`make run`/`build`/`down`/`clean` and plain compose invocations),
  instead of an opt-in addition [98c6ff9].
- Default web UI port changed from 4001 to 4000; MCP gateway memory limit raised to 4 GB [273ee8c].
- Cross-platform support (Linux, macOS, Windows): LF line endings via `.gitattributes`, `HOME`/`USERPROFILE`
  interpolation with `HOST_HOME` override, Docker Desktop/WSL2 guidance in the docs [9ace648].
- `Makefile` `.PHONY` trimmed to the real targets (`run`, `run-clean`, `run-opencode-clean`, `run-n8n-clean`, `build`,
  `down`, `clean`) [946ab2d].
- `websearch.provider` set to `random` (no credentials; see the `EXA_API_KEY` family of variables) [0e74b9e].
- Deep refactor: the Dockerfile, entrypoint, three compose files, Makefile and `opencode.json` were simplified and
  stripped of inline comments; rationale now lives in the README's "Design decisions & rationale" section. The
  entrypoint gained named functions, the n8n stack uses a YAML anchor for shared hardening, disabled MCP servers are
  one-line stubs and `.dockerignore` uses an `.env*` glob. Healthchecks were added for n8n and wired for SearXNG.
- `docker-compose.yml` and `docker-compose.mcp.yml` were merged into `docker-compose.opencode.yml`; `opencode` gained
  `depends_on: mcp-gateway` so the gateway container exists before OpenCode connects. The gateway URL comes from
  `MCP_GATEWAY_URL` (Compose sets the internal URL; a host CLI exports the loopback URL). Catalog config values come
  from `mcp-config.yml` via `--config`; `.env.mcp` stays secrets-only.
- `astryx` and `eslint` no longer carry the redundant `enable: true` field — they are enabled by default in V2.
- Deep refactor: `entrypoint.sh` gained a `gcfg` helper (10 call sites) and a shared `SSH_HOST_KEYS` array for the four
  host key names; the unreachable `HOST_HOME != "$H"` guard was dropped. `Dockerfile` folds the `/etc/opencode` chmod
  into the existing RUN instead of adding a layer. `Makefile` drops the dead `docker info`/`$(SUDO)` probe.
  `opencode.json` drops the redundant `skill` permission rule. Comment-only lines were removed from `.env.example`,
  `.env.mcp.example` and `mcp-config.yml`; rationale stays in README.
- README: corrected the stale server count (~15 → ~19 servers / 264 tools), removed false "Makefile uses sudo" claims,
  qualified floating version numbers, dropped the redundant skill-rule text, merged the duplicated pinned-n8n-node
  paragraph, and documented the n8n↔gateway trust equivalence and the custom SSH key limitation.
- AGENTS.md: corrected the pip install-path claim, added `POSTHOG_PERSONAL_API_KEY` to the skills-refresh env-unset
  list, and clarified who runs `opencode mcp list` and the startup-log command.

### Removed

- `prepare-mcp-secrets.sh` and the Makefile secrets target; the gateway reads `./.env.mcp` directly [946ab2d].
- MCP bearer token on the gateway (loopback-only, not reachable from the LAN) [ed5290f].
- Chrome DevTools MCP server (Playwright kept as the browser automation path) [51bd358].
- Stale `make test` / `make docker` commands and the nonexistent `tests/` section from the docs [1504b5e].
- `Makefile` targets `run-opencode-clean` and `run-n8n-clean`, plus the service-list variables and the `$(2)` macro
  parameter they alone used. `run-clean` is now the only clean target.

### Fixed

- `.env.example` restored after being dropped by accident in the Makefile change [fe69e48].
- `ssh_known_hosts` regenerated (github/gitlab/bitbucket) [273ee8c].
- `SSH_PRIVATE_KEY` is piped into ssh-agent instead of being staged as a file, and is unset immediately after loading;
  a self-referential `$HOST_HOME/.ssh` symlink is avoided; an empty public key no longer defeats the signing fallback.
- `.env.example` now explains that `N8N_POSTGRES_PASSWORD` must be set; README's `env_file`, service-scope,
  plain-compose and "everything else can stay as-is" claims were corrected, and the nonexistent `rebuild-nan-addons`
  helper was removed from the docs.
- AGENTS.md's stale claims about published ports, the SSH key install path and the unauthenticated gateway were fixed;
  its duplicated FAQ entries and skills tables were consolidated.
- The host OpenCode CLI could not resolve `http://mcp-gateway:8080/mcp` (a Compose-internal hostname); the URL is now
  driven by `MCP_GATEWAY_URL`, and the docs explain how to inspect MCP status and find Code Mode tools.
- `/etc/opencode` was mode 644, so the `opencode` user could not read the system config and OpenCode reported no MCP
  servers; the Dockerfile now chmods it to 755. `gateway-config.json` enables `tool-name-prefix` to resolve the
  `dockerhub`/`duckduckgo` `search` tool collision; all 19 servers and 264 tools now load.
- Stale README claims about `${VAR:?}` guards, config requiring a restart, and tool counts were corrected; bare
  `docker compose` commands in the docs now carry both `-f` flags.
- `HOST_HOME` drift: the `~/.ssh` and `~/.gitconfig` bind mounts now use the same `HOST_HOME`/`HOME`/`USERPROFILE`
  fallback as the container env, so an explicit override resolves host keys from the intended directory.
- File uploads in the web UI returned HTTP 500 because OpenCode writes temp files to `/tmp/opencode`, which the image
  build created as root-owned during the OpenCode CLI install; the Dockerfile now creates it as `opencode:opencode`.
  `~/.config/opencode/skills` is chowned at build and at startup so skill installs are writable by the agent.

### Security

- OpenCode has no sudo or system package manager at runtime; `no-new-privileges: true` is set on every service except
  the privileged DinD daemon, and its capability set is limited to what the startup drop to the agent user requires
  [6b3bc43].
- Private SSH keys are loaded from the read-only host mount straight into an in-container `ssh-agent`; a key supplied
  via `SSH_PRIVATE_KEY` is piped in on stdin, so no private-key file is created. Git transport and SSH signing work
  through the agent [6b3bc43].
- OpenCode receives an explicit allowlist of environment variables instead of the whole `.env`, so n8n/Postgres/SearXNG
  secrets never enter the agent container [6b3bc43].
- The automatic skills refresh runs without `GH_TOKEN`, `OPENCODE_API_KEY`, `OPENCODE_PASSWORD` or the PostHog key;
  it keeps the SSH agent only to sign its local snapshot commit. The docs now state plainly that mounted host keys
  remain readable by the same UID and that the unauthenticated MCP gateway holds the host Docker socket.
- The gateway runs with `cap_drop: [ALL]`, a 4 GB memory limit and publishes on `127.0.0.1` only; the Docker
  socket is mounted into the gateway (its control plane) and never into the OpenCode container [91bd0de]
  [0e74b9e] [946ab2d].
- The new MCPs are documented with their real capability surface and least-privilege token guidance. Gateway-spawned
  MCP containers get `no-new-privileges` but not the Compose services' `cap_drop: ALL`; `mcp-code-interpreter` runs
  arbitrary Python and `mcp/n8n` can manage workflows. n8n has no supported CLI/env way to generate a default API key,
  so the key remains an explicit, optional user action.
- Gateway catalog servers are pinned to digests and signature-verified by the gateway; the agent container drops all
  capabilities except the five needed for `chown` and the `setpriv` drop to the agent user [2fe292c] [91bd0de].
- Documented two pre-existing trust boundaries surfaced during the adversarial audit: n8n shares the compose network
  with the unauthenticated, Docker-socket-backed gateway (n8n access is effectively host-level), and only the four
  standard SSH key names are auto-loaded into the agent — custom-named keys need an explicit `ssh-add`. Neither
  behavior changed in this refactor.
- `.env.mcp` is gitignored and Docker-ignored, must remain chmod 600, and is never passed to OpenCode [946ab2d].
- DinD is privileged and host-root-equivalent: it lives on an internal `docker-net` that gateway-spawned MCP
  containers are not attached to by default (a process with host-socket access could join it explicitly), its
  unauthenticated `2375` port is never published to the host, and its forwarded port range is loopback-bound.
  `DOCKER_HOST` is stripped from the background skills refresh.
- MCP endpoints are unauthenticated but bind to loopback only; direct remote endpoints enabled by default send
  queries to Grep/grep.app, Cloudflare Docs, Context7, DeepWiki and Microsoft Learn [ed5290f] [0e74b9e].

[unreleased]: https://github.com/rayenboussayed/opendocker/compare/2fe292c...HEAD
[1504b5e]: https://github.com/rayenboussayed/opendocker/commit/1504b5edc5c234d833a9c5cd3de246ee7555c463
[946ab2d]: https://github.com/rayenboussayed/opendocker/commit/946ab2d4043d69b9b1d9510c48d4b207ea921a97
[0e74b9e]: https://github.com/rayenboussayed/opendocker/commit/0e74b9e40fb6b4e06b6e0d5afa8fe9bb7fc5ab48
[273ee8c]: https://github.com/rayenboussayed/opendocker/commit/273ee8c3c5d3319e4d6febaad9a3519c8dfb03e1
[cddb0a1]: https://github.com/rayenboussayed/opendocker/commit/cddb0a188d1eb8a9b4c482b14cf36cb1019296da
[9ace648]: https://github.com/rayenboussayed/opendocker/commit/9ace648f1e3728629b96f1abc6220a8250f582cd
[fe69e48]: https://github.com/rayenboussayed/opendocker/commit/fe69e489cdb0d787a743930784d9322c35441ede
[98c6ff9]: https://github.com/rayenboussayed/opendocker/commit/98c6ff946b4239a4a3fea74caee568bcfd5af73d
[51bd358]: https://github.com/rayenboussayed/opendocker/commit/51bd3581ab80e05eb19fc8db7fd3d73cd1b5ced8
[ed5290f]: https://github.com/rayenboussayed/opendocker/commit/ed5290f67eec200b76a7eee50e5600b4d0ca9dda
[91bd0de]: https://github.com/rayenboussayed/opendocker/commit/91bd0de49aa42fff7fe1a2e90d5b1b25f6a48ee6
[bef4b5c]: https://github.com/rayenboussayed/opendocker/commit/bef4b5c9f7777b961eb786b48b7890974387c0a1
[2fe292c]: https://github.com/rayenboussayed/opendocker/commit/2fe292c6543298a3aa7923f480bbdc897f23b055
[6b3bc43]: https://github.com/rayenboussayed/opendocker/commit/6b3bc4304986168a7ade0cbdb1f971cdcfd372e6
