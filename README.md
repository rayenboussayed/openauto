# opencode-debian

**OpenCode 2 in one command.** An AI coding agent with real tools — git, GitHub, browsers, docs — running in a box on your computer.

*New here? Read [What is this?](#what-is-this) then [Set it up in 3 steps](#set-it-up-in-3-steps).*
*Want to know why it's built this way? See [Design decisions & rationale](#design-decisions--rationale).*

**Contents**

- [What is this?](#what-is-this)
- [Why you'll love it](#why-youll-love-it) · [What to know first](#what-to-know-first) · [Use cases](#use-cases)
- [Install the tools you need](#install-the-tools-you-need) (Windows · macOS · Linux)
- [Set it up in 3 steps](#set-it-up-in-3-steps) · [Your first 10 minutes](#your-first-10-minutes)
- [Commands](#commands) · [Configuration](#configuration) · [What's inside](#whats-inside)
- [Your projects: how they get in](#your-projects-how-they-get-in) · [Is it safe?](#is-it-safe)
- [Docker in Docker (DinD)](#docker-in-docker-dind)
- [Design decisions & rationale](#design-decisions--rationale)
- [MCP servers](#mcp-servers) · [n8n, PostgreSQL, and SearXNG](#n8n-postgresql-and-searxng)
- [Universal config](#universal-config) · [AGENTS.md](#agentsmd)
- [SSH and commit signing](#ssh-and-commit-signing) · [Every platform](#every-platform)
- [Moving from nimbleflux/opencode-docker](#moving-from-nimblefluxopencode-docker-opencode-1)
- [Troubleshooting](#troubleshooting) · [Known limitations](#known-limitations) · [Learn more](#learn-more)

## What is this?

[OpenCode](https://opencode.ai) is an open-source AI coding agent. You describe what you want in plain language;
the agent reads your code, edits files, runs commands and answers questions. It's used by 22M+ developers every
month, works with 200+ models (including free ones), and runs in your desktop app, your terminal, your phone — or in
your browser, next to your code.

The catch: an agent that can run commands on your machine can also do real damage. This repo boxes OpenCode in a
[Docker](https://www.docker.com/what-docker/) container with its tools and an isolated workspace, so it can work
freely while your system stays yours. See [Is it safe?](#is-it-safe) for the honest limits.

It replaces [nimbleflux/opencode-docker](https://github.com/nimbleflux/opencode-docker) and carries your existing
sessions over — see [Moving from OpenCode 1](#moving-from-nimblefluxopencode-docker-opencode-1).

## Why you'll love it

- **One command.** `make run` starts the whole stack — see [Commands](#commands).
- **Batteries included.** Node.js, Python, FFmpeg, git, GitHub CLI and roughly 260 MCP tools — see [What's inside](#whats-inside) and [MCP servers](#mcp-servers).
- **Your models, your choice.** Free models, OpenCode Console/Go, or your own keys — see [Configuration](#configuration).
- **Yours and private.** Sessions persist in volumes and every published port binds to `127.0.0.1` — see [Your projects](#your-projects-how-they-get-in) and [Is it safe?](#is-it-safe).

Git works out of the box too: SSH keys and signed commits are covered in [SSH and commit signing](#ssh-and-commit-signing).

## What to know first

- **It needs Docker** (a free tool) and about 10 minutes of setup.
- **The first start downloads a few GB** of images. After that, starts are fast.
- **Docker Desktop is free** for personal use, education and small businesses (fewer than 250 employees AND
  under $10M annual revenue). Larger companies pay for Docker Desktop — or use Docker Engine on Linux, which is free.
  [Check the terms](https://www.docker.com/pricing/).
- **It is not a perfect security sandbox.** The container shares the host kernel, can reach the internet and your
  local network, and can use any keys or tokens you pass in. See [Is it safe?](#is-it-safe).
- **It runs on Linux, macOS and Windows** — see [Every platform](#every-platform).
- **Runtime installs disappear on recreate.** Add Debian packages to `PACKAGES`, npm tools to `NPM_PACKAGES` and Python tools to `PIP_PACKAGES` in `.env`, then rebuild.

## Use cases

- **Clear the boring backlog.** "Update all dependencies and fix the fallout", "make the tests pass", "migrate this to ES modules" — review the diff after, approve with confidence.
- **Learn any codebase in minutes.** "Explain how authentication works here", "where would I add rate limiting?", "what does this file do?"
- **Review pull requests.** Point it at a branch; it reads the diff, runs the tests, and summarizes risks.
- **Research without leaving your editor.** AWS, Cloudflare and Microsoft docs, GitHub code search, and npm analysis are one question away.
- **Prototype fast.** "Build me a small tool that…" and iterate with the agent until it's right.
- **Keep CI green.** It can read logs, fix the failure and push the fix.
- **One consistent setup for the team.** Everyone runs the same image with the same tools, signing and instructions.
- **Not a programmer?** Describe the outcome you want; the agent writes the code, runs it and shows you the result.

## Install the tools you need

You need three things: **Git** (to get the code), **Docker** (the box), and optionally **Make** (for `make run` instead of long commands).

### Windows 10/11

1. **Docker Desktop** (recommended: with the WSL2 backend)
   ```powershell
   winget install -e --id Docker.DockerDesktop
   ```
   …or install it from the [Microsoft Store](https://docs.docker.com/desktop/setup/install/windows-install/). The
   installer takes care of WSL2. Then start Docker Desktop once and accept the terms.
   If WSL2 complains, open PowerShell as admin and run `wsl --install`, then reboot.
2. **Git** — download [Git for Windows](https://git-scm.com/downloads) and accept the defaults (it also gives you
   Git Bash, which the `chmod` command below needs). Or try `winget install -e --id Git.Git`.
   Git is optional — you can [download the ZIP](#set-it-up-in-3-steps) instead — but recommended.
3. **Make** (optional) — `winget install -e --id GnuWin32.Make`, then make sure its install folder is on your `PATH`
   (search "environment variables" → Path → add `C:\Program Files (x86)\GnuWin32\bin`).
   **Simplest path on Windows: skip Make and use the compose commands shown below instead.**
4. Open **Git Bash** for every command in this file.

### macOS

1. **Docker Desktop**
   ```bash
   brew install --cask docker-desktop
   ```
   …or download the .dmg from [docker.com](https://docs.docker.com/desktop/setup/install/mac-install/) (Apple Silicon
   or Intel). Start Docker Desktop once and accept the terms. [OrbStack](https://orbstack.dev/) is a lighter alternative.
   Don't have Homebrew? [Install it](https://brew.sh/) first.
2. **Git** and **Make** — both come with the Xcode command line tools:
   ```bash
   xcode-select --install
   ```

### Linux (Debian/Ubuntu)

1. **Docker Engine** (free; Docker Desktop is not required on Linux). Easiest, for a personal machine:
   ```bash
   curl -fsSL https://get.docker.com -o get-docker.sh
   sudo sh get-docker.sh
   ```
   For the more careful apt-repository route, follow
   [Docker's Debian/Ubuntu instructions](https://docs.docker.com/engine/install/debian/) — it boils down to:
   ```bash
   sudo apt install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
   ```
   Then either run make with `sudo` (e.g. `sudo make run`) or let your user run docker without it:
   ```bash
   sudo usermod -aG docker $USER
   ```
   Log out and back in afterwards. Check it works: `sudo systemctl status docker` and `docker run hello-world`.
   On Fedora/RHEL see [Docker's install docs](https://docs.docker.com/engine/install/).
2. **Git** and **Make**:
   ```bash
   sudo apt install git make
   ```

### Verify

```bash
docker --version        # e.g. Docker version 27/28/…
docker compose version  # e.g. Docker Compose version v2.x
git --version
make --version          # optional if you'll use the compose commands
```

Docker Desktop users: make sure Docker Desktop is running before continuing. Give it at least 4 GB of RAM in
Settings (8 GB recommended).

## Set it up in 3 steps

**Step 1 — get the code.** With git:

```bash
git clone https://github.com/rayenboussayed/opendocker.git
cd opendocker
```

No git? On the repo page, click the green **Code** button → **Download ZIP**, unzip it, and open a terminal in the `opendocker` folder.

**Step 2 — configure (one time only).**

```bash
cp .env.example .env              # your settings; set a password and the n8n/SearXNG secrets
cp .env.mcp.example .env.mcp      # optional extras for the MCP tool servers
chmod 600 .env .env.mcp           # keep both private (skip on Windows/unsupported)
```

Open `.env` in any editor. Set `OPENCODE_PASSWORD` to something you'll remember, and fill in `N8N_ENCRYPTION_KEY`,
`N8N_POSTGRES_PASSWORD` and `SEARXNG_SECRET` (each has a generation hint in the template). Leave the rest as-is.

**Step 3 — start.**

```bash
make run
```

Or, without `make` (this is the command `make run` wraps):

```bash
docker compose -f docker-compose.opencode.yml -f docker-compose.n8n.yml -f docker-compose.health.yml up
```

The first run downloads a few GB and can take a few minutes. When you see the server start, open
**http://localhost:4000**.

**What just happened?** Seven containers started:

- **OpenCode** — the agent and its web UI, on http://localhost:4000.
- **The MCP gateway** — starts and manages ~19 catalog tool servers for the agent (roughly 260 tools: browsers, docs, GitHub…).
- **n8n** — the workflow editor, on http://localhost:5678.
- **PostgreSQL** — n8n's database (workflows, credentials, executions). Internal only.
- **SearXNG** — a private web-search backend for n8n. Internal only.
- **Docker daemon (DinD)** — a private Docker daemon for the agent's builds and test containers. Not your host Docker.
- **autoheal** - restarts any container labeled `autoheal=true` whose healthcheck reports `unhealthy` (plain Docker never does). The label scoping matters: gateway-spawned MCP server containers have image healthchecks that can fail by design (e.g. `mcp/n8n` is stdio-only but probes an HTTP port), and restarting them mid-handshake hangs the gateway. Internal only.

Sign in with username `opencode` and your password. If you didn't set one, OpenCode generates a new random password
every start; find it with:

```bash
docker compose -f docker-compose.opencode.yml logs opencode | grep "server password"
```

To stop, press **Ctrl+C** in the terminal where it runs. Your sessions and files are kept.

## Your first 10 minutes

1. **Sign in** at http://localhost:4000 (username `opencode`).
2. **Open the folder you want to work on** — see [Your projects: how they get in](#your-projects-how-they-get-in).
3. **Pick a model** — the page asks, or open `/models`. Free models work out of the box. Bring your own subscription
   or API key if you prefer (see [Configuration](#configuration)).
4. **Type what you want**, in plain language:
   - "Look around and explain this project to me."
   - "Find the bug in `src/auth.js` — the login is flaky."
   - "Add tests for the parser and make them pass."
   - "What changed on this branch versus main, and is it safe to merge?"
5. **Review what it did** — diffs, terminal output, and the plan it followed. Nothing is pushed or merged without you asking (and even then, it asks first when it should).

Sessions are saved automatically. Come back tomorrow, it remembers where you left off.

**Git and GitHub just work:** your SSH keys are used for cloning/pushing, and commits and tags are signed with your
SSH key. See [SSH and commit signing](#ssh-and-commit-signing).

## Your projects: how they get in

The agent works in a folder called `~/workspace` **inside its own volume** — think of it as a folder in the box, not
on your laptop. Three ways to give it your code:

1. **Clone it inside** (no setup): in the web UI's terminal, `git clone git@github.com:you/your-project.git` — it lands
   in `~/workspace` and persists across restarts.
2. **Mount your folder** (work directly on your real files — changes appear instantly on your laptop): open
   `docker-compose.opencode.yml` and add a line under `opencode:`'s `volumes:`:
   ```yaml
   - /path/to/your/project:/home/opencode/workspace
   ```
   then `make run`. The agent will see the folder and edit it in place — review the diffs as you normally would.
3. **Copy files in**: `docker compose -f docker-compose.opencode.yml exec opencode bash` then `mkdir -p ~/workspace/my-project` and copy files with
   `docker cp` from outside, or download them inside the app.

### Publishing container ports to the host

The agent has its own Docker daemon (DinD). A `docker run -p <host>:<container>` publishes on the **DinD container**,
not directly on your machine. Compose forwards the fixed range `31000`–`31099` from `127.0.0.1` on your host to DinD,
so any container published on one of those ports is reachable straight away:

```bash
# the agent, inside the container
docker run -d --name demo -p 31000:80 nginx
# you, on the host: http://localhost:31000
```

`docker run -P` works too: DinD's ephemeral port range is constrained to those same ports, so each `EXPOSE`d port gets
one automatically. Find the chosen host port with `docker port demo` inside the container. An image with no `EXPOSE`
publishes nothing under `-P` — use an explicit `-p`.

To expose a port outside the range, add another loopback mapping under the `docker` service in
`docker-compose.opencode.yml` and recreate:

```yaml
ports:
  - "127.0.0.1:31000-31099:31000-31099"
  - "127.0.0.1:8080:8080"
```

All bindings stay on `127.0.0.1`, so they are not reachable from your LAN. On macOS and Windows, Docker Desktop
forwards published ports into its Linux VM: `localhost` on your machine works, but other machines on the LAN
generally do not (WSL2 NAT). Every published port costs a little startup time on Desktop. A port already in use on the
host prevents startup; edit the range in `docker-compose.opencode.yml` if you hit a clash (and keep the `sysctls` value
in sync). See [Docker in Docker](#docker-in-docker-dind).

## Commands

`make run` is the normal choice: it starts all seven containers. Every `run` target first executes the `pull`
prerequisite: `git pull --ff-only` (latest committed config) followed by `docker compose pull` (latest tagged images).
A dirty working tree or a non-fast-forward pull stops the run instead of starting a stale stack — commit or stash
first. `make run-opencode` and `make run-n8n` scope the compose pull to that stack only. `make run-clean` does the same
pull, then rebuilds the local image.

| Target | Without `make` |
|---|---|
| `make pull` | `git pull --ff-only`, then `docker compose $COMPOSE pull` |
| `make run` | pull, then `docker compose $COMPOSE up` |
| `make run-clean` | pull, build, then `… up` |
| `make run-android` | pull, then `docker compose --profile android -f docker-compose.opencode.yml -f docker-compose.health.yml -f docker-compose.android.yml up` (Android kit + emulator) |
| `make run-ios` | pull, then `docker compose --profile ios -f docker-compose.opencode.yml -f docker-compose.health.yml -f docker-compose.ios.yml up` (experimental macOS-in-Docker) |
| `make build-android` / `make build-ios` | build the opencode image with the respective kit enabled |
| `make build` | `… build --pull --no-cache` |
| `make down` | `… down --remove-orphans` |
| `make clean` | `… down --rmi local --remove-orphans` |

Here `$COMPOSE` is `-f docker-compose.opencode.yml -f docker-compose.n8n.yml -f docker-compose.health.yml`. Data lives in named
volumes, so none of these delete your sessions or workspace. Ctrl+C stops a foreground run, after which the Makefile
runs its cleanup target (even if the run failed). If you aren't in the `docker` group, run make with `sudo` (e.g.
`sudo make run`) — the Makefile itself never adds sudo. Note `make run-clean` runs `clean` on exit, which removes the
image it just built; use `make build` + `make run` if you want to keep it.

## Configuration

Application settings go in `.env`; everything is optional. MCP gateway credentials go in their own file, `.env.mcp`,
which is ignored and is never passed to OpenCode.

| Setting | Purpose |
|---|---|
| `OPENCODE_PASSWORD` | Password for the web UI and API (username `opencode`) |
| `N8N_ENCRYPTION_KEY` | Encrypts n8n credentials in Postgres. Generate once (`openssl rand -hex 32`) and back it up |
| `N8N_TIMEZONE` | Timezone for n8n's Schedule node (default `Europe/Paris`) |
| `N8N_POSTGRES_USER`, `N8N_POSTGRES_PASSWORD`, `N8N_POSTGRES_DB` | n8n's Postgres credentials |
| `SEARXNG_SECRET` | Secret for the private SearXNG instance (`openssl rand -hex 32`) |
| `OPENCODE_API_KEY` | Optional: OpenCode Console pay-as-you-go and OpenCode Go key; models appear as `opencode/<model>` or `opencode-go/<model>` |
| `GIT_USER_NAME`, `GIT_USER_EMAIL` | Git identity; if unset, read from your `~/.gitconfig` |
| `GIT_SIGNING_KEY` | Sign commits and tags: a key in `~/.ssh` (e.g. `id_ed25519.pub`), `agent`, or a public key; if unset, read from your `~/.gitconfig` |
| `SSH_PRIVATE_KEY` | Private key contents; piped into the in-container ssh-agent at start — no private-key file is created |
| `HOST_HOME` | Home directory on the host: source of the `~/.ssh` and `~/.gitconfig` mounts and signing-key paths (default: `HOME`, then `USERPROFILE`) |
| `GH_TOKEN` | `gh` and HTTPS git for github.com |
| `EXA_API_KEY` / `FIRECRAWL_API_KEY` / `PARALLEL_API_KEY` / `TAVILY_API_KEY` / `TINYFISH_API_KEY` | Optional: OpenCode's built-in web search provider |
| `POSTHOG_PERSONAL_API_KEY` | Optional: PostHog MCP server (disabled by default) |
| `MCP_GATEWAY_PORT` | Host port for the MCP gateway (default `8200`; internal port is fixed at `8080`) |
| `DOCKER_CLI_TAG` | Build: Docker CLI version copied from the official `docker:cli` image (default `29-cli`) |
| `NODE_TAG` | Build: base image tag (default `slim`) |
| `SKILLS_REF` | Build: git ref for the baked-in `find-skills` skill (default `main`) |
| `NPM_PACKAGES`, `PIP_PACKAGES` | Build: extra global tools |
| `PACKAGES` | Build: replaces the default Debian package list |
| `FAST_ANYTHING_VERSION` | Build: `fast-anything` npm pin (default `latest`); `FAST_ANYTHING_DISABLE=1` at runtime bypasses any enabled port |
| `WEB_KIT` | Build: `1` (default) installs the Chromium suite + mise; `0` skips Chromium for a smaller/faster image |
| `MISE_VERSION` | Build (any kit): mise release installed from GitHub with `SHASUMS256.txt` verification (default `2026.12.7`) |
| `ANDROID_KIT` | Build: `1` installs SDKMAN (Java/Kotlin/Gradle/Maven), the Android SDK, scrcpy, Maestro and Appium (default `0`) |
| `IOS_KIT` | Build: `1` installs Swiftly + Linux Swift and iOS client helpers (default `0`); never includes Xcode/Simulator — see "Dev kits" below |
| `JAVA_VERSION`, `JAVA17_VERSION` | Build (Android kit): SDKMAN Java identifiers (`sdk list java`); default Temurin 21 + 17 |
| `ANDROID_API`, `ANDROID_BUILD_TOOLS`, `ANDROID_ABI`, `ANDROID_SYSTEM_IMAGE`, `ANDROID_NDK` | Build (Android kit): SDK pins; `ANDROID_NDK` empty = skip the multi-GB NDK |
| `SWIFT_VERSION`, `IOS_WITH_FLUTTER`, `FLUTTER_VERSION` | Build (iOS kit): Swiftly selector (default `latest`) and optional Flutter SDK clone |
| `EMULATOR_IMAGE`, `ANDROID_EMULATOR_DEVICE` | Android overlay (`docker-compose.android.yml`): emulator image/device |
| `MACOS_VERSION`, `MACOS_RAM_SIZE`, `MACOS_CPU_CORES`, `MACOS_DISK_SIZE` | iOS overlay (`docker-compose.ios.yml`): dockurr/macos sizing (experimental) |

After editing `.env`, recreate the containers (`make run`, or `docker compose $COMPOSE down` + `up`) — `.env` is read only at start.

Tagged images are refreshed by `make pull`, which every `run` target executes first; the locally built image picks up
new base versions on `make build` or `make run-clean`.

### Local Compose overrides (`docker-compose.custom.yml`)

Drop a `docker-compose.custom.yml` in the repo root to override any service in the stack — `opencode`,
`mcp-gateway`, `docker`, `n8n`, `postgres`, `searxng`, `autoheal` (`mcp-gateway`/`docker`/`opencode` come from
`docker-compose.opencode.yml`; `autoheal` from `docker-compose.health.yml`; `n8n`/`postgres`/`searxng` from
`docker-compose.n8n.yml`; `make run` starts seven
containers, `make run-opencode`/`run-n8n` start fewer) — without touching the tracked core files. It is **gitignored** and **`.dockerignore`d** (kept out of the
`opencode` build context); nothing in it is committed. Create `docker-compose.custom.yml` yourself (a bare
`services: {}` is a valid no-op starter); when it's absent, nothing changes.

`make` applies it **last**, so it wins over `docker-compose.opencode.yml` + `docker-compose.n8n.yml` + `docker-compose.health.yml`, for `make run`,
`run-opencode`, `run-n8n`, `run-clean`, `run-opencode-clean`, `run-n8n-clean`, `make pull`, `make build`, `make down`,
and `make clean`. Core uses explicit `-f`, which disables
Compose's automatic `docker-compose.override.yml` and `COMPOSE_FILE`; `opendocker`, if it's a wrapper, must go through
`make`. When the file is absent, nothing changes. `make run` starts with `git pull --ff-only`; an **untracked**
ignored file is safe **unless** upstream later publishes a *tracked* `docker-compose.custom.yml` (then `git pull`
overwrites your local file and tracks it; `CUSTOM_COMPOSE`, captured before `pull`, vs recursive re-parse can also
mismatch). Keep local overrides truly local. Recreate after editing (`make down` + `make run`, or `up --force-recreate`) — read-only mounts and
`environment` are bound at container start; plain `docker compose up` already auto-recreates services whose merged
config changes (`make down` + `make run`, or `docker compose … up --force-recreate`, are the explicit forms; the
`--force-recreate` flag isn't threaded through `make run`, which uses bare `up`). If the custom file becomes invalid, `docker compose down` / `make down` /
`make clean` can fail on validation — tear down with `make down CUSTOM_COMPOSE=` (same for `make clean CUSTOM_COMPOSE=`);
`CUSTOM_COMPOSE=` disables the override. The effective `CUSTOM_COMPOSE` is passed to the recursive `make down`/`clean`
so teardown matches `up`. `make -n` is **not** a safe dry-run for `run*`: `UP` contains `$(MAKE)`, so `docker compose
up` can still execute; for safe inspection use `make -n … DOCKER=true` or `DC=true` (command-line, e.g. `make -n run
DOCKER=true`, not `DOCKER=true make` — `DOCKER := docker` overrides the environment).

```yaml
# docker-compose.custom.yml
services:
  opencode:
    mem_limit: 4g
    environment:
      OPENCODE_PASSWORD: ${OPENCODE_PASSWORD:-}   # secrets still via .env, never inline; `:-` avoids empty-shadow
  n8n:
    mem_limit: 1g
```

Merge rules (Compose v2; verified on v5.8.1): scalars override; keyed sections (`environment`, `labels`, `networks`,
`depends_on`, `build.args`, top-level `networks:`/`volumes:`, …) merge by key; **service `volumes` merge by `target`**
(later wins — re-point `/etc/opencode/opencode.jsonc` (add `:ro`!); per-entry flags are **not** inherited: a re-pointed
mount **drops `read_only`/`:ro`** unless you re-add `:ro` or `read_only: true`; same for `:ro` on
`/etc/opencode/opencode.jsonc`, `.ssh-host`, `.gitconfig-host`, `/var/run/docker.sock`, `gateway-config.json`,
`searxng-settings.yml`; `read_only`/`:ro` doesn't apply to `secrets` (`mcp_secrets`, `mcp_config`, added `secrets`);
source
must exist **and be the right type** — `docker compose config --quiet` doesn't check it; Compose auto-creates a missing
path as a root-owned **directory**, which then breaks a **file** bind; top-level `networks:` merge by name vs service
`networks` keyed; top-level `volumes:` named volumes are created); `ports`, `expose`, `cap_add`, `cap_drop`, `dns`,
`tmpfs`, `security_opt`, `external_links`, `secrets`, `configs`, … are **appended**, not replaced. Plain YAML can't
drop inherited entries — `!override` (replace) **or `!reset`** (clear); e.g. a service can't shed a base `networks`
entry without `!override`/`!reset`, `cap_drop: ALL` can't be removed by appending (need `cap_drop: !override []`),
`no-new-privileges` can be `!override`d, `networks: !reset []` sheds `voicebox-net`. Any `networks:`/`volumes:` you
add must be declared at top level in this file (`external: true` networks must already exist on the daemon e.g.
`voicebox-net`, which is **already** declared in core; `config --quiet` doesn't check the daemon, `up` does);
only reference services in the active stack (`make run-opencode`/`run-n8n` select fewer `-f` files; `n8n` in an
opencode-only run is undefined; `mcp-gateway`,`docker`,`opencode` aren't in `docker-compose.n8n.yml`, `n8n`,`postgres`,`searxng` aren't in `docker-compose.opencode.yml`; a custom service
can re-add one); `x-hardening` can't cross files. No inline secrets; prefer `${VAR}` (interpolated from `.env`, read
at start; `make` doesn't set `COMPOSE_ENV_FILES`). `.env.mcp` is **not** a `${VAR}` source — it's passed only as
`mcp_secrets` to `mcp-gateway`, separate from `.env`, never passed to OpenCode; don't reference its secrets. **Because
custom is appended last it can override `environment`, add `env_file`/`secrets`, inject `${VAR}`-interpolated `.env`
secrets (`N8N_ENCRYPTION_KEY`, `SEARXNG_SECRET`, `N8N_POSTGRES_*`, `OPENCODE_*`, `GH_TOKEN`, `SSH_*`, …) into
`opencode`, or weaken hardening (`cap_drop`, `cap_add`, `no-new-privileges`, `privileged`, `:ro`, `networks`,
`mcp-gateway`, `docker`, `mcp_secrets`, `mem_limit`, `pids_limit`, `restart`, `user`, `sysctls`, `docker.sock`, DinD);
core's explicit `opencode` env allowlist + no-`env_file`, `cap_drop: ALL`, `no-new-privileges`, `:ro`, `external`
`voicebox-net`, read-only socket, and AGENTS "n8n/Postgres/SearXNG secrets must never enter the agent container /
`opencode` uses an explicit `environment:` allowlist, never `env_file`, gateway socket `ro`, DinD separate" hold for
core only and are NOT enforced against `docker-compose.custom.yml`.** Validate without printing interpolated
credentials (`config --quiet`, `-q`; plain `config` can print secrets; `config --no-interpolate` shows `${VAR}`;
missing-variable warnings may name variables; `config --quiet` validates the model only, not daemon `external:`
networks or volume source; note `make` appends `-f custom` via `wildcard`, this manual form requires the file to
exist — drop `-f docker-compose.custom.yml` if absent): `docker compose
-f docker-compose.opencode.yml -f docker-compose.n8n.yml -f docker-compose.health.yml -f docker-compose.custom.yml config --quiet`.

### OpenCode Console and OpenCode Go

`.env` is also the supported place for the OpenCode Console API key:

```dotenv
OPENCODE_API_KEY=oc_sk_...
```

Compose injects `.env` values through an explicit `environment:` allowlist — it never uses `env_file: .env`, so n8n
and SearXNG secrets stay out of the agent container. Both built-in integrations read `OPENCODE_API_KEY`. No
`opencode.jsonc`, Dockerfile or MCP credential entry is required, and the key does not belong in `.env.mcp`.

Recreate the container after changing the key, then open `/models` and select:

- `opencode/<model>` for pay-as-you-go Console models;
- `opencode-go/<model>` for the Go subscription ($10/month).

If both `OPENCODE_API_KEY` and a saved `/connect` account exist for the same integration, the saved account takes
precedence. For shared or CI machines, prefer a Console service-account key over a personal key; service-account keys
are created by workspace owners/admins. Keep the key out of `opencode.jsonc`, the Dockerfile, Compose arguments and git.

To use the OpenCode terminal client against the container's server:

```bash
docker compose -f docker-compose.opencode.yml exec -u opencode opencode opencode --server http://127.0.0.1:4000
```

This works when `OPENCODE_PASSWORD` is fixed in `.env`; with the default generated password, pass it explicitly with
`docker compose -f docker-compose.opencode.yml exec -e OPENCODE_PASSWORD=… -u opencode opencode …`.

## What's inside

| | Comes from |
|---|---|
| Node.js + npm (latest) | the base image, `platformatic/node-caged:slim` |
| OpenCode 2 | `npm install -g @opencode/cli@latest` |
| Rust toolchain (stable via rustup: `cargo`, `rustc`, `rustfmt`, `clippy`) | `https://rust-lang.org/tools/install/` (free, MIT/Apache-2.0) |
| `fast-anything` CLI (`@el4cteo/fast-anything`, free MIT/Apache-2.0) | `npm install -g @el4cteo/fast-anything@latest` + `fast-anything doctor` smoke test |
| Docker CLI + `buildx`/`compose` plugins | static binary copied from `docker:cli` at build time |
| Chromium suite + `chromedriver` (web kit, default on) | Debian (`apt`): `chromium`, `chromium-driver`, `chromium-sandbox`, `chromium-shell`, `chromium-headless-shell`, `chromium-l10n`, fonts and Mesa |
| mise version manager (any kit on) | `https://mise.run` → `/usr/local/bin/mise`; activate with `eval "$(mise activate bash)"` |
| Android kit (opt-in): SDKMAN Java/Kotlin/Gradle/Maven, Android SDK, scrcpy, Maestro, Appium | SDKMAN + `sdkmanager` (cmdline-tools 14742923) + apt/npm; emulator runs as sibling service, see below |
| iOS kit (opt-in): Swiftly + Linux Swift, Maestro/Appium clients | swift.org (Ubuntu 24.04 toolchain forced on Debian 13); **no Xcode/Simulator** — see below |
| Python 3 + pip + venv (+ `python3-dev` headers for PyO3 ports) | Debian (`apt`) |
| C/C++ build tools (`build-essential`, `pkg-config`) + `ca-certificates` | Debian (`apt`, hard deps so a `PACKAGES=` override can't drop the compiler) |
| FFmpeg + `ffprobe`/`ffplay` | Debian (`apt`) |
| git, git-lfs, gh, ssh, jq, yq, ripgrep, fd, sqlite3, make, htop, … | Debian (`apt`) |

Exact versions follow the floating base-image tag and Debian release at build time, except `fast-anything` which is pinned via `FAST_ANYTHING_VERSION` (default `latest`). That's the whole install: one
`apt-get install` line (+ compiler hard deps), rustup stable, npm/pip upgraded to latest, and npm installs for OpenCode + fast-anything.

### Dev kits: web, Android, iOS

Kits are **build-time** (`WEB_KIT`/`ANDROID_KIT`/`IOS_KIT` in `.env`, then `make run-clean` or
`make build-android`/`build-ios`). Defaults (`WEB_KIT=1`, others `0`) keep today's fast build:
kit-off layers download nothing. Enabling a later kit reuses the cache of earlier layers.

- **Web kit** (`WEB_KIT=1`, default): the Chromium suite above + mise. `WEB_KIT=0` drops Chromium
  (the agent's own browser automation via Browse/Playwright is unaffected).
- **Android kit** (`ANDROID_KIT=1`): SDKMAN-managed Temurin 21 (default) + 17, Kotlin, Gradle and
  Maven (`sdk install …`, versions pinned by `JAVA_VERSION`/`JAVA17_VERSION`); Android SDK at
  `/opt/android-sdk` (`platform-tools`, `platforms;android-$ANDROID_API`,
  `build-tools;$ANDROID_BUILD_TOOLS`, `emulator`, a google_apis system image, cmake; licenses
  pre-accepted); `scrcpy`, Maestro CLI and Appium (+ UiAutomator2 driver). `JAVA_HOME`,
  `ANDROID_HOME` and all bin dirs are on `PATH` for non-interactive agent shells; Gradle's cache
  lives in the `gradle-cache` volume from the Android overlay.
  `make run-android` adds the `android-emulator` sibling service
  (`budtmo/docker-android`, noVNC/Appium/ADB on loopback-only ports `6080`/`4723`/`5555`),
  gated behind the `android` Compose profile - loading the overlay file alone never starts it.
  It needs **`/dev/kvm` on the Docker host** (`ls -l /dev/kvm`, `kvm-ok`) — from a workspace shell:
  `adb connect android-emulator:5555`. Without host KVM, use build-only mode and tunnel a
  laptop emulator over SSH/Tailscale (`adb` reverse-forward on port 5037) as described in
  architecture notes in `AGENTS.md`.
- **iOS kit** (`IOS_KIT=1`): Swiftly (the swift.org version manager) with a Linux Swift toolchain
  (`swiftly install $SWIFT_VERSION`, `.swift-version` aware), Maestro/Appium clients and
  `libimobiledevice` helpers, plus optional Flutter (`IOS_WITH_FLUTTER=1`). **This cannot build
  or run iOS apps**: Xcode, the iOS SDK and the Simulator are macOS-only, and Apple's licence
  restricts macOS/Xcode to Apple-branded hardware. Swift-on-Linux compiles Linux Swift packages
  only — no UIKit/SwiftUI, no signing.
  `make run-ios` additionally starts an **experimental** `dockurr/macos` VM container (KVM,
  web viewer on loopback `8006`, VNC `5900`, SSH `50922`) as the remote Mac the Linux side
  drives over SSH (`IOS_MAC_HOST=macos`). On non-Apple hardware this is outside Apple's licence,
  recent macOS/Xcode are Apple-silicon-only, and the Simulator needs Metal behaviour QEMU may
  not provide — treat it as a disposable experiment, not a supported build service. For real iOS
  work, point `IOS_MAC_HOST` at a real Mac (or Tart/EC2-Mac fleet) and run
  `scripts/ios-bootstrap.sh` over SSH inside it.

The Maestro, mobile-mcp and Appium MCP servers live in the single `opencode.jsonc`, `disabled: true` by
default (the kit binaries are not in a kits-off image). To use them: remove `"disabled": true`, set
`ANDROID_KIT=1` and/or `IOS_KIT=1` in `.env`, and rebuild (`make build-android`/`build-ios`).

Kit enablement is three independent switches, and `.env` alone controls none of the running containers:
the build flags above decide what is **baked into the image** (rebuild to change); the `android`/`ios`
Compose profiles decide whether the **sibling services** start (`make run-android`/`run-ios` pass them);
the MCP entries above decide whether OpenCode **connects** to the kit tools. Setting `ANDROID_KIT=0` /
`IOS_KIT=0` and rerunning plain `make run` therefore does not stop an emulator/macOS container that is
already up - bring it down with the same profile
(`docker compose --profile android -f docker-compose.opencode.yml -f docker-compose.android.yml down --remove-orphans`)
and rebuild to bake the kit out.

### About node-caged

node-caged is Node.js built with V8 pointer compression, which roughly halves the memory of JavaScript objects.
- **What it helps:** the Node processes the agent starts, such as MCP servers, dev servers and test runners.
- **What it doesn't:** OpenCode itself, which is a native binary.
- **Limits:** each Node process's heap is capped at 4 GB. N-API native addons work; addons built on the older NAN API
  (e.g. `better-sqlite3`) can crash and need rebuilding against the image's Node headers.
- **Harmless warning:** npm prints `Unknown env config "nodedir"`. It comes from the base image, which sets it so
  rebuilt addons use the right headers.

## Every platform

| Platform | Status |
|---|---|
| Linux (Debian/Ubuntu, amd64 + arm64) | Primary. Built and tested on amd64 |
| macOS (Intel & Apple Silicon) with Docker Desktop | Works; all images are multi-arch (arm64 native) |
| Windows with Docker Desktop | Works; WSL2 backend recommended. Use the compose commands or install GNU make (`winget install -e --id GnuWin32.Make`) |

Cross-platform notes:

- **Line endings are pinned to LF** via `.gitattributes` — a CRLF checkout on Windows would break the
  `entrypoint.sh` shebang. If you ever cloned with `core.autocrlf=true`, run `git add --renormalize .`.
- **Home directory detection.** `~/.ssh` and `~/.gitconfig` are mounted using `HOME` on Linux/macOS and
  fall back to `USERPROFILE` on Windows. Set `HOST_HOME` in `.env` to override explicitly.
- **Git paths in `~/.gitconfig`.** Git Bash on Windows uses `~/.ssh/...`, which resolves inside the container.
  A `C:\Users\…\.ssh\….pub` signingkey path can't exist in a Linux container — commits will still work, just
  unsigned (a warning is printed). Use `GIT_SIGNING_KEY=key::ssh-ed25519 AAAA…` to sign with any host layout.
- **Docker Desktop file sharing.** No extra setup needed for your home directory or the project folder (both are
  shared by default). The build context excludes `.env`, `.env.mcp` and `.git` via `.dockerignore`.
- **Default shell.** Use Git Bash or WSL2 on Windows; the examples assume a POSIX shell.
- **DinD port range.** On Linux the worker port range binds to `127.0.0.1`. On macOS/Windows Docker Desktop,
  `localhost` reaches the forwarded ports; other machines on the LAN generally do not. A range that is too large
  slows Desktop startup, and a host port already in use aborts startup — edit the range in
  `docker-compose.opencode.yml` (ports and `sysctls`). Privileged DinD does not work with rootless Docker or Docker
  Desktop Enhanced Container Isolation.

## Is it safe?

Short version: **reasonable precautions, not a fortress.** The agent runs as the unprivileged `opencode` user with no
sudo and no system package manager at runtime. Read the details in
[Design decisions & rationale](#design-decisions--rationale).

- **Minimal kernel privileges.** Capabilities are dropped to the few needed for the root-to-agent transition, and
  `no-new-privileges: true` is set on every Compose service except the privileged [DinD daemon](#docker-in-docker-dind).
  MCP servers spawned by the gateway get only `no-new-privileges` — see [MCP servers](#mcp-servers).
- **No host Docker socket in the agent.** The MCP gateway owns the host socket as its control plane; it is
  unauthenticated and reachable from this machine and from sibling containers, so treat gateway access as host-level
  access. The agent's `docker` commands go to a [separate DinD daemon](#docker-in-docker-dind) instead.
- **SSH keys stay host-owned.** No private key is copied into the container's writable filesystem; the in-container
  agent loads them from a read-only mount. On Linux the mounted keys remain readable by the same UID — use a
  dedicated deploy key if that matters.
- **Loopback only.** Published ports, including the DinD port range, bind to `127.0.0.1`; Postgres and SearXNG have no
  host port.
- **Resource limits.** OpenCode: 4,096 processes and 8 GB of memory; smaller limits on the other services.
- **Minimal secret exposure.** Only agent-specific variables pass into the agent container. Keep `.env` and
  `.env.mcp` at mode `600` — container isolation is only part of the story.
- **Package install scripts are allowed.** npm's script blocking is disabled at build and runtime, and pip runs
  source build backends. Third-party install code executes during the image build (no secrets in the build context)
  and at runtime as the non-root `opencode` user. The automatic skills refresh is a notable case — see below.

What this doesn't cover:

- **Network:** the container can reach the internet, your local network, and host services listening on all interfaces.
  Containers on DinD are only reachable from the host through the forwarded loopback port range.
- **Kernel:** containers share the host kernel, so a kernel bug could allow an escape.
- **Secrets:** the agent can use any keys or tokens you pass in.
- **Supply chain:** the background `npx skills update -g -y` executes third-party code on every start. It runs
  without `GH_TOKEN`, `OPENCODE_API_KEY`, `OPENCODE_PASSWORD` or `POSTHOG_PERSONAL_API_KEY`, but keeps the SSH agent so
  it can sign its local snapshot commit.

For stronger isolation, run Docker rootless or with `"userns-remap": "default"`. Alternatively, add `runtime: runsc`
to use [gVisor](https://gvisor.dev).

If you pass the agent credentials, treat what it can do with them as what you can do — it will generally act only
when you ask, but it can, for example, create branches and PRs on repositories its GitHub token can reach.

## Docker in Docker (DinD)

The agent gets a dedicated Docker daemon rather than the host socket, so `docker build`, test containers and throwaway
services stay off your host Docker. The host socket remains mounted read-only in the MCP gateway only — that gateway is
still host-level access, so this is a separation of concerns, not a new security boundary.

- The `docker` service uses `docker:dind` with TLS disabled on an internal-only network (`docker-net`) that the
  gateway's spawned containers are not attached to by default (host-socket access could join it explicitly). Its
  daemon port `2375` is never published to your host.
- Compose networks pin subnets **outside** Docker's default `172.16.0.0/12` allocation pool (`docker-net`
  `10.200.0.0/16`, default `10.201.0.0/16`). Containers restored inside DinD allocate their own bridges from that
  pool — if a host network lands on the same subnet as an internal one (e.g. `iradable-net` `172.18.0.0/16`),
  DinD's nested dockerd installs anti-spoofing raw drop rules for its bridge that also match host-network IPs
  (`172.18.0.2`), silently blackholing opencode↔DinD traffic while ARP and gateway pings still work.
- The agent's `docker` CLI is a static binary copied from `docker:cli` at build time, with the `buildx` and `compose`
  plugins. `DOCKER_HOST` is set by Compose and stripped from the background skills refresh.
- Images and containers you build live in the `dind-data` volume and survive restarts and `make clean`; only `down -v`
  removes them.
- Ports published inside DinD are host-reachable only in the configured range — see
  [Publishing container ports to the host](#publishing-container-ports-to-the-host). That range also caps DinD's
  outbound source ports, so heavy concurrent pulls/builds can exhaust it; widen it if you see "Cannot assign requested
  address".
- DinD is privileged and effectively host-root-equivalent. It does not run under rootless Docker or Docker Desktop
  Enhanced Container Isolation, and large published ranges slow Desktop startups.
- A healthcheck (`docker info`) gates startup, and the entrypoint re-checks the daemon over `DOCKER_HOST`
  (`GET /_ping`, last probe error logged on failure) before launching OpenCode, so `docker` works on the agent's
  first call even if the daemon restarted in between. The wait defaults to 180 seconds (`DIND_WAIT_SECONDS`).

## Design decisions & rationale

This is where the "why" notes live. The code files are intentionally comment-light; update this section when behavior
changes.

- **Privilege drop.** The entrypoint starts as root only to fix volume ownership, stage public SSH files and seed the
  base skill, then re-execs itself with `setpriv --reuid=1000 --regid=1000`. The restored capabilities exist for that
  `chown`/`setpriv` transition alone; the long-lived agent retains none of them. `no-new-privileges: true` blocks
  setuid escalation. *(Dockerfile, entrypoint.sh, docker-compose.opencode.yml)*

- **SSH keys.** Private keys are read from the read-only `~/.ssh-host` mount straight into an in-container `ssh-agent`
  at a fixed socket. A key supplied via `SSH_PRIVATE_KEY` is piped in on stdin and the variable is unset immediately —
  no private-key file is created. Only public files are staged into writable `~/.ssh`; the filename allowlist is
  deliberate. `$HOST_HOME/.ssh` is linked to `~/.ssh` so a host `signingkey` path resolves verbatim, and the link is
  skipped when `HOST_HOME` is the container home to avoid a self-referential symlink. *(entrypoint.sh, docker-compose.opencode.yml)*

- **Git identity and signing.** Explicit `.env` values win; the host `~/.gitconfig` is only a fallback. `allowed_signers`
  is generated locally so `git verify-commit` works. See [SSH and commit signing](#ssh-and-commit-signing).

- **Environment allowlist.** `opencode` lists every variable explicitly instead of using `env_file: .env`, which would
  hand n8n/Postgres/SearXNG secrets to all processes in the container. `SSH_AUTH_SOCK` is declared in Compose as well
  as exported by the entrypoint because `docker compose exec` reads the container's environment, not the entrypoint's
  exports. *(docker-compose.opencode.yml)*

- **Install scripts.** Recent npm blocks install scripts by default, so the build passes `--dangerously-allow-all-scripts`
  and sets `NPM_CONFIG_DANGEROUSLY_ALLOW_ALL_SCRIPTS=true`; Debian's pip needs `--ignore-installed`. `.dockerignore`
  excludes `.git` and `.env*` so no secrets enter the build context. *(Dockerfile, .dockerignore)*

- **Security scanning baseline.** `safe-anything` is the security quality gate (see
  [Quality-bar skills](#quality-bar-skills-unslop-anything-safe-anything)) and runs in CI via
  `.github/workflows/security.yml`. The committed `.safe-anything-baseline.json` accepts three reviewed categories:
  documentation lines in `AGENTS.md`/`README.md` that describe SSH key hygiene (the scanner reads the words as
  sensitive-file access), the documented `curl | sh` install command for Opencode Browse, and the privileged DinD
  daemon (`docker-compose.opencode.yml`), which is host-root-equivalent by design and the documented boundary of
  this environment. Real supply-chain findings were fixed instead: rustup, mise, SDKMAN and Maestro installs verify
  pinned checksums, and the macOS bootstrap uses Homebrew rather than piping remote scripts. Widen the baseline only
  with explicit consent and a recorded reason. *(Dockerfile, scripts/ios-bootstrap.sh, .safe-anything-baseline.json,
  .github/workflows/security.yml)*

- **MCP gateway.** The gateway and OpenCode live in one Compose file so `opencode` can `depends_on` the gateway —
  without it OpenCode races DNS and logs `ENOTFOUND mcp-gateway`. The gateway owns the Docker socket as its control
  plane, is published on loopback via `MCP_GATEWAY_PORT` (host `8200` → container `8080`), and the agent never sees the
  socket. `opencode.jsonc` takes the gateway URL from `MCP_GATEWAY_URL`: Compose sets the internal hostname, while a
  host-side OpenCode CLI must export `http://127.0.0.1:8200/mcp`. Catalog config values live in `mcp-config.yml`,
  secrets in `.env.mcp`; `gateway-config.json` enables the gateway's `tool-name-prefix` feature so `dockerhub`'s
  `search` tool does not collide with `duckduckgo`'s. `cloudflare-docs` bypasses the catalog because its SSE endpoint
  returns 410. The entrypoint probes `/health` (green only after the configured servers' capabilities are listed)
  before launching OpenCode, because `depends_on` only guarantees container start.
  *(docker-compose.opencode.yml, mcp-config.yml, gateway-config.json, opencode.jsonc, entrypoint.sh)*

- **Voicebox MCP network.** Voicebox runs in its own Compose project, but its published port is bound to host
  `127.0.0.1:17600`, which a sibling container cannot reach through `host.docker.internal` (that name is undefined by
  default on Linux, and host-gateway lands on the host bridge IP where nothing listens on 17600). Both projects join
  voicebox's external `voicebox_voicebox-net` instead (`networks.voicebox-net` key, `name: voicebox_voicebox-net`,
  `external: true`; voicebox project `voicebox` auto-creates `voicebox_voicebox-net` from non-external `voicebox-net`),
  so OpenCode calls `http://voicebox:17493/mcp` directly. The request arrives on a non-loopback address with no
  `Origin`, so Voicebox's Host/Origin guard needs no override and no host port has to be exposed on all interfaces.
  The server is disabled by default (`"disabled": true`); enable it after completing the host-side setup.
  *(docker-compose.opencode.yml, opencode.jsonc, voicebox-compose.shared.yml)*

- **Drizzle MCP.** The `mcp` subcommand exists only in Drizzle Kit's `rc`/beta line; `@latest` (0.31.x) exits with
  "Unknown command: 'mcp'". The global server therefore runs `npx -y drizzle-kit@rc mcp` with no fixed `cwd`, so it
  works from any workspace. Drizzle Kit looks for `drizzle.config.*` in the server's working directory — tell the agent
  the config path when it is not in the workspace root, or add a project-level server with `cwd` and
  `npx --no-install drizzle-kit mcp` to use that package's own kit. *(opencode.jsonc)*

- **Retry plugins are V2-only.** `opencode.jsonc` loads `Xda1Dan/opencode-provider-retry` (not on npm, so it is
  referenced from GitHub; a bare reference stays on the installed version and updates via `opencode plugin update`)
  and `@misakacloud/opencode-auto-retry@0.1.3`.
  provider-retry retries transient provider failures in place with exponential backoff and jitter, honors `Retry-After`
  for rate limits only (a gateway's blanket header on a 5xx must not stretch a 2 s backoff to a minute), fails fast on
  quota/billing/auth/context overflow, and wakes a dead session with a synthetic message once OpenCode's own attempts
  run out. auto-retry only acts on `provider.content-filter` and needs its own rules file; because the plugin is loaded
  system-wide, the rules live in the global `~/.config/opencode/auto-retry.jsonc` instead of one project's `.opencode/`.
  The popular `opencode-sticky-retry` was dropped: it implements the V1 plugin API and V1 plugins do not run in V2.
  Both plugin sources were scanned with safe-anything before being configured. *(opencode.jsonc,
  ~/.config/opencode/auto-retry.jsonc)*

- **Rust + fast-anything (free, optimize-first).** Both are free (`rustup` stable + `@el4cteo/fast-anything`
  MIT/Apache-2.0 prebuilt npm binary, pinned via `FAST_ANYTHING_VERSION`). Rust is needed only to `port`/`verify`,
  not to install or `scan`. The toolchain lives system-wide (`RUSTUP_HOME=/usr/local/rustup`,
  `CARGO_HOME=/usr/local/cargo`, on `PATH`, chowned to `opencode`) because `~/.cargo`/`~/.local` are ephemeral;
  `build-essential`/`pkg-config`/`ca-certificates` are hard `apt` deps (outside `${PACKAGES}`) so a `PACKAGES=`
  override can't drop the compiler. The MCP is local stdio with no secret, disabled by default. Recorded
  fixtures live in `<proj>/.fast/` (gitignored + dockerignored, can hold real inputs — use synthetic workloads
  when sensitive). The agent rule is optimize same-language first; Rust port only as a measured proposal with
  explicit user approval, reversible via `disable`/`FAST_ANYTHING_DISABLE=1`.
  *(Dockerfile, docker-compose.opencode.yml, opencode.jsonc, .gitignore, .dockerignore, AGENTS.md, README.md)*

- **Appllama MCP + skills.** `appllama` is a direct remote MCP at `https://mcp.appllama.io/mcp` (the marketing page
  `appllama.io/mcp` is not the endpoint). It answers 401 with RFC 9728 resource metadata, so OpenCode's OAuth
  auto-detection applies — leave `oauth` unset (`oauth: true` is rejected by the config schema), and authorize via
  `/mcps` with an Appllama Pro account. It is disabled by default (`"disabled": true`) until you have a Pro account.
  The two companion skills are installed user-wide for OpenCode under `~/.agents/skills/`, not in this repo; the
  global lockfile is `~/.agents/.skill-lock.json`. *(opencode.jsonc)*

- **Docker in Docker.** The agent gets a dedicated daemon so its builds and test containers cannot mount or control the
  host directly. The host socket stays in the gateway, which remains host-level access; the DinD daemon is privileged
  and host-root-equivalent too, so this is about keeping the two tool sets separate, not about sandboxing. An internal
  `docker-net` leaves gateway-spawned MCP containers unattached by default, and the daemon is never published to the
  host. The port range and its matching `net.ipv4.ip_local_port_range` sysctl make both `-p` and `-P` host-reachable
  without a static per-port entry. That sysctl also caps outbound source ports from DinD at the range size, so heavy
  concurrent pulls/builds can exhaust it; widen the range if you hit "Cannot assign requested address" (at the cost of
  slower Desktop startup). The entrypoint's `docker info` probe checks the client path into the daemon, which the
  in-container healthcheck cannot do. *(docker-compose.opencode.yml, Dockerfile, entrypoint.sh)*

- **System config readability.** The Dockerfile makes `/etc/opencode` traversable so the `opencode` user can read the
  system config; otherwise OpenCode silently ignores it and reports no MCP servers. *(Dockerfile)*

- **Gateway-spawned servers.** The gateway attaches each MCP container to the Compose network, so `mcp/n8n` can reach
  `http://n8n:5678`. Those containers get `no-new-privileges` but **not** the Compose services' `cap_drop: ALL`, and
  they are additional network peers able to call the unauthenticated gateway. Only enable servers you need.
  *(docker-compose.opencode.yml)*

- **Pinned n8n node.** `n8n-nodes-opencode-v2@0.1.1` is pinned by name, version and npm checksum; the older `ssccio`
  node targets the removed V1 API. The checksum is why no global `N8N_UNVERIFIED_PACKAGES_ENABLED` flag is needed.

- **n8n storage and search.** Postgres stores workflows and credentials; `PGDATA` is pinned because `postgres:18`
  changed its default data directory. The SearXNG settings add the `json` format because the stock image serves only
  HTML. Healthchecks make n8n wait for Postgres and SearXNG. *(docker-compose.n8n.yml, searxng-settings.yml)*

- **Skills refresh.** A pristine `find-skills` skill is baked into the image and seeded only when missing, so local
  edits survive. `npx skills update -g -y` runs in the background so the server starts immediately, logs to
  `skills-update.log`, and commits a signed local snapshot in `~/.agents` as a rollback trail. It never pushes.

- **Persistence.** Named volumes hold sessions, config, workspace, cache and global skills. `claude-memory` is shared
  across projects and survives `make clean`. See [How do I back up my sessions?](#troubleshooting).

- **node-caged.** Pointer compression halves JavaScript object memory; the trade-off is a 4 GB per-process heap cap and
  the NAN addon caveat in [About node-caged](#about-node-caged).

- **Local Compose overrides.** An optional `docker-compose.custom.yml` in the repo root is appended last by `make`
  (`DC` + `$(wildcard …)` → `-f`, only if present), so users override `opencode`/`n8n`/etc. without editing tracked
  core, while `make run`'s `git pull` can't touch an untracked ignored file (unless upstream adds a tracked same-name). It's gitignored and `.dockerignore`d. Core always passes explicit
  `-f`, which disables Compose's automatic `docker-compose.override.yml`/`COMPOSE_FILE`, hence the explicit append
  rather than relying on Compose's native override file. *(Makefile, .gitignore, .dockerignore)*

## MCP servers

The gateway and OpenCode are defined together in `docker-compose.opencode.yml`; `make run` starts both, and
`opencode` has a plain `depends_on: mcp-gateway` so the gateway container is created before OpenCode starts. The
entrypoint then waits for the gateway's `/health` endpoint (HTTP 200) before launching OpenCode, so the MCP endpoint is
ready when OpenCode connects. The wait defaults to 300 seconds (`MCP_WAIT_SECONDS`). The gateway is published on
`127.0.0.1` and reachable by the agent over the compose network:

```bash
# already done for you by `make run`; shown here for reference
docker compose -f docker-compose.opencode.yml -f docker-compose.n8n.yml -f docker-compose.health.yml up
```

**Finding the tools.** OpenCode uses Code Mode by default, so catalog tools are not in the plain tool list. Use
`opencode mcp list` (run it from `~/workspace`, not the home directory) or `/mcps` to see connection status, and inside
the agent `execute` → `search({ namespace: "..." })` to discover and call tools. If you run OpenCode on the **host**
instead of in the container, `MCP_GATEWAY_URL` must be set to `http://127.0.0.1:8200/mcp` **when OpenCode starts** —
the container-only hostname `mcp-gateway` cannot be resolved from the host, and the background service captures its
environment at startup, so restart it after changing the variable. Inside the container Compose sets it automatically.

**Configuration files.** `.env.mcp` holds secrets only; it is ignored, must be chmod 600, is mounted only into the
gateway, and is never passed to OpenCode. `mcp-config.yml` holds non-secret catalog config values and is mounted
read-only. Putting config values in `.env.mcp` silently does nothing.

| `.env.mcp` key | Purpose |
|---|---|
| `github.personal_access_token` | GitHub Official MCP server |
| `context7.api_key` | Optional; raises Context7 rate limits |
| `grafana.api_key` | Optional; Grafana service-account token |
| `dockerhub.pat_token` | Optional; Docker Hub personal access token |
| `n8n.api_key` | Optional; enables live n8n workflow tools |

| `mcp-config.yml` key | Purpose |
|---|---|
| `n8n.api_url` | Local n8n endpoint (`http://n8n:5678`); the spawned container shares the Compose network |
| `dockerhub.username` | Optional; Docker Hub username for authenticated tools (a config value, not a secret) |

Missing optional keys only produce gateway warnings; GitHub Official will not work without a token. The n8n key is
created manually in n8n → **Settings → n8n API** (there is no supported CLI or env var to generate one); without it the
`n8n` server still offers offline node/template tools. Use least-privilege tokens — the agent can call these tools
without further confirmation.

| Entry | Where it runs | Active by default |
|---|---|---|
| Docker MCP Gateway | `http://mcp-gateway:8080/mcp` (container), `http://127.0.0.1:8200/mcp` (host) | yes |
| `gh_grep`, `cloudflare-docs`, `astryx`, `eslint` | direct remote/local | yes |
| `safe-anything` | direct local (`npx -y safe-anything@latest mcp`) | yes |
| Linear, Notion, Atlassian, Sentry, Figma, Supabase, Neon, Vercel, Cloudflare API, Stripe, PostHog, Appllama, Voicebox, `fast-anything` | direct remote/local | no, `"disabled": true` |
| `browse` | direct local | yes, enabled by default |

The gateway runs 19 catalog servers. The original 15 are `sequentialthinking`, `playwright`, `fetch`, `time`,
`duckduckgo`, `markitdown`, `wikipedia-mcp`, `next-devtools-mcp`, `npm-sentinel`, `memory`, `aws-documentation`,
`github-official`, `context7`, `deepwiki`, `microsoft-learn`; four were added:
`grafana` (65 tools), `dockerhub` (13), `mcp-code-interpreter` (1), and `n8n` (42). `memory` was already enabled — it is
not duplicated. That is roughly 260 tools through the gateway; the exact list changes with upstream catalogs.

`cloudflare-docs` is configured directly because Docker's catalog entry points at the retired `/sse` endpoint (HTTP
410). `memory` persists its knowledge graph in the Docker-managed `claude-memory` volume, outside the `opencode-*`
volumes, shared across projects, and **not** removed by `make clean`.

Docker's MCP Gateway pins catalog images to digests and signature-verifies Docker MCP images; the official GitHub image
is GitHub-built from GHCR without an equivalent Docker signature, and the remote documentation servers are proxied.

To enable a disabled server, remove or set `"disabled": false` in `opencode.jsonc`; config changes hot-reload. For OAuth
servers, use `/mcps`. Supabase and Neon are configured read-only; keep those flags when enabling them.

### Voicebox MCP (independent Compose)

`voicebox` is a direct HTTP MCP server in `opencode.jsonc`, running in a **separate Compose project**. The two are joined
by an external bridge network named `voicebox_voicebox-net`, so OpenCode uses Voicebox's container port `17493`
(`http://voicebox:17493/mcp`) rather than the host-published `127.0.0.1:17600`. On Linux `host.docker.internal` is
undefined by default, and even with `extra_hosts: host-gateway` the localhost-only host binding is unreachable from
another container.

**Start voicebox first** (it must create `voicebox_voicebox-net` on the *same Docker daemon* as opendocker; project
`voicebox`, service `voicebox`, `container_name: voicebox`, non-external `voicebox-net` ⇒ `voicebox_voicebox-net`,
`networks.voicebox-net.name` unset; `external: true` only means *opendocker* won't create it; **not universal** —
if voicebox runs with `COMPOSE_PROJECT_NAME`, top-level `name:`, `--project-name`, `--project-directory`, a different
directory, `COMPOSE_FILE`, `include`/`-f` merge, or is renamed, the real network is `<project>_voicebox-net`, not
`voicebox_voicebox-net`; then set `networks.voicebox-net.name`, e.g. in `docker-compose.custom.yml`, or use a stable
shared `name`, and `docker network inspect` to confirm. Compose v2; Windows/macOS/Linux; `COMPOSE_PATH_SEPARATOR`
doesn't affect network names.):

```bash
cd /path/to/voicebox && docker compose -f docker-compose.yml up -d        # simplest; voicebox creates voicebox_voicebox-net
```

**OR** (optional explicit/shared-network overlay `voicebox-compose.shared.yml`, renamed to `voicebox_voicebox-net`;
*not* needed for the simplest case; must not be combined with relying on auto `voicebox_voicebox-net` unless you
create the network; `docker-compose.rocm.yml` can still be layered):

```bash
docker network create voicebox_voicebox-net                              # once, if using external mode
cp voicebox-compose.shared.yml /path/to/voicebox/                         # into the Voicebox checkout
cd /path/to/voicebox && docker compose -f docker-compose.yml -f voicebox-compose.shared.yml up -d
```

Then enable the server (remove `"disabled": true` from `opencode.jsonc`) and recreate this stack (`make run`) so
`opencode` joins `voicebox_voicebox-net`, and verify:

```bash
opencode mcp list                                   # expect: ✓ voicebox  connected
docker network inspect voicebox_voicebox-net        # both "voicebox" and "opencode" attached
docker compose ... exec opencode getent hosts voicebox
```

The `X-Voicebox-Client-Id: opencode` header selects the per-client voice binding in Voicebox → Settings → MCP. No
`VOICEBOX_ALLOWED_HOSTS` change is needed: the request arrives on a non-loopback interface and MCP clients send no
`Origin` header.

`drizzle` is a stdio server running `npx -y drizzle-kit@rc mcp`. The `mcp` command does not exist in stable
`drizzle-kit@latest` (0.31.x). There is no fixed `cwd`: Drizzle Kit looks for `drizzle.config.*` in the working
directory, so pass the config path to the agent when it lives in a project subdirectory. `push`/`pull` tools also need
that project's `.env` with `DATABASE_URL`.

### Appllama MCP (OAuth)

`appllama` is a direct remote MCP at `https://mcp.appllama.io/mcp`; `appllama.io/mcp` is the marketing page, not the
endpoint. It is disabled by default: remove `"disabled": true` from `opencode.jsonc` to enable it (config hot-reloads).
The server requires Appllama Pro and OAuth: run `/mcps` to authorize after enabling. Access is billed per call
(`get_credits` is free). The matching skills are installed **user-wide** for OpenCode, outside this repo:

```
~/.agents/skills/appllama-usage              # MCP research playbooks and tool map
~/.agents/skills/appllama-app-design-skill   # native mobile design/build bar
~/.agents/.skill-lock.json                   # pins the upstream commit
```

Reinstall or update them with `npx skills@latest add appllama/appllama-skills -g -a opencode -y`
(or `npx skills update -g -y`). They are intentionally a pair: `usage` decides what to study, `app-design-skill` decides
how to build. The skills CLI flagged `appllama-usage` as Snyk MEDIUM risk; review the upstream report before relying
on it for sensitive work.

### Fast optimization (`fast-anything`, free, opt-in)

`fast-anything` ports only the slowest pure functions to Rust, proves parity on recorded calls, and swaps them in
reversibly — one function at a time. Installed free in the image (`MIT OR Apache-2.0`, prebuilt npm binary +
rustup stable toolchain); no key or secret needed. Local MCP `fast-anything` (`fast-anything mcp`, 10 `fast_*`
tools) is disabled by default: remove `"disabled": true` from `opencode.jsonc` after `fast-anything doctor` passes.

Optimize-first, user decides (never auto-migrate):

```bash
fast-anything doctor                          # Rust + runtimes + agents must pass
fast-anything scan -- python app.py            # rank by time x portability (>=2% matters)
# same-language optimize first, re-scan/bench, then propose a Rust port with numbers
fast-anything port                             # records real calls -> REVIEW TASK.md (may embed real args)
fast-anything verify                           # release build + replay every recorded call
fast-anything enable | disable                 # reversible; FAST_ANYTHING_DISABLE=1 bypasses
fast-anything bench                            # original vs Rust, with A/A noise control
fast-anything report                           # .fast/report.md + .fast/report.svg for the PR
```

Rules: start from `status`/`doctor`; use synthetic/sanitized workloads for `port` (recorded args in
`.fast/ports/*` can hold private data — never commit `.fast/`, gitignored + dockerignored); approve each step
separately, especially `enable` (it edits source); keep quality gates green with the port enabled and again with
`FAST_ANYTHING_DISABLE=1`; rollback via `disable` / `FAST_ANYTHING_DISABLE=1` / `clean --all`. `check --runs 5
--max-slowdown 3` is the downstream CI gate. Project-local skills (`fast-anything`, `rust-performance`,
`rust-hot-path`, `python-performance-optimization`, `nodejs-performance`, `node-bench`, `pyroscope`,
`writing-for-agents`, `agents-md`) are pinned in `skills-lock.json`.

### Opencode Browse (real browser, free, enabled by default, remote pairing)

`@opencode/browse` (MIT, Node 22+) is a native MCP server + relay that lets the agent drive your **real**
browser — your tabs, logins and extensions — for scraping, form filling, screenshots, recordings and
network capture. Installed free in the image (npm global, native binary downloaded by the package). The
`browse` MCP server is **enabled by default** in `opencode.jsonc` (no `"disabled": true`); pairing
with the host browser is still required before use.

**Agent in container, browser on another computer (the user's laptop):**

By default the container runs `browse install --remote --no-open --no-wait` at startup (in the background), so the
relay listens on every network. Its output — relay address and pairing code — is mirrored into the container log
with a `[browse]` prefix and kept at `~/.local/state/browse/install.log`. No manual `browse install --remote`
step is required.

1. Read the relay address + pairing code from the container log
   (`docker compose -f docker-compose.opencode.yml logs opencode | grep '\[browse\]'`) or
   `~/.local/state/browse/install.log`. Codes expire after 10 minutes; `browse pair` prints a new one.
2. In the user's browser, open the browse setup page, choose **Connect an agent on another computer**, and
   enter `localhost:31100` as the relay address plus the code (or use **Relay address** / **Pairing code** under
   **advanced** on the options page).
3. The `browse` entry in `opencode.jsonc` ships enabled by default (no `"disabled": true`); config
   hot-reloads. Restart OpenCode if it was already running so it loads the MCP server.

The connection is not encrypted by browse itself — use Tailscale/WireGuard, not the open internet. The HTTP
API answers on `127.0.0.1` only; only the extension link is reachable from other computers. Five wrong
codes in a row void every pending one.

The relay listens on `31100` inside the container (`OPENCODE_BROWSER_PORT`); `docker-compose.opencode.yml` publishes
it on the host loopback as `127.0.0.1:31100:31100` (the `31000–31099` range belongs to DinD), so the host browser
pairs against `localhost:31100`. Host and container ports must match: browse binds the pairing proof to the relay
port, so a remapped host port fails with "wrong pairing code".

Useful commands: `browse status` (install/relay/extension/pairing state), `browse pair` (print a code),
`browse pair --list` / `--revoke <browser>`, `browse tools`, `browse <tool> --help`, `browse update`,
`browse uninstall`. `OPENCODE_BROWSER_PORT` pins the relay port (no fallback); `OPENCODE_BROWSER_TOOLS`
selects `plain`/`execute`/`all`. See the upstream docs at https://opencode.ai/product/browse.

Security notes:
- Ports publish on `127.0.0.1` only; the agent talks to `mcp-gateway` on the internal compose network. The host port
  defaults to 8200 (`MCP_GATEWAY_PORT` in `.env`); the internal 8080 is fixed. The gateway has no authentication and
  holds the host Docker socket — any process on this machine or in this compose project can reach it: treat that as
  host-level access. The agent's own Docker commands go to its DinD daemon instead and never see this socket. n8n
  shares the compose network, so an n8n workflow is effectively host-level too; keep n8n access as trusted as the
  gateway.
- The gateway spawns MCP containers on the same Compose network with `no-new-privileges` but without the Compose
  services' `cap_drop: ALL`. `mcp-code-interpreter` runs arbitrary Python as root inside its container with network
  access; `mcp/n8n` with a full API key can create workflows that execute code. Only enable what you use.
- `duckduckgo`, `wikipedia-mcp`, `next-devtools-mcp`, `mcp-code-interpreter` and `mcp/n8n` wrap community-maintained
  upstreams; Docker builds and signs the images. Treat tool output as untrusted input.
- `websearch.provider` is `random`, but random selection does not provide credentials. Set one of `EXA_API_KEY`,
  `FIRECRAWL_API_KEY`, `PARALLEL_API_KEY`, `TAVILY_API_KEY` or `TINYFISH_API_KEY` in `.env`.
- Public documentation/code endpoints enabled by default send your queries there: Grep/grep.app, Cloudflare Docs and,
  through the gateway, Context7, DeepWiki and Microsoft Learn.

Host-side clients can use the loopback gateway URL with no token:

```bash
curl -s http://127.0.0.1:8200/mcp -X POST \
  -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
```

### Chromium Browser (container-local, headless)

The image also ships the full Debian Chromium suite (`chromium`, `chromium-common`, `chromium-driver` /
`chromedriver`, `chromium-sandbox`, `chromium-shell`, `chromium-headless-shell`, `chromium-l10n`,
`fonts-liberation`, `libgl1-mesa-dri`). This is a headless browser inside the container, not Opencode
Browse: it has its own profile and cannot see your real browser.

Use it for local UI smoke tests, screenshots, PDFs, Playwright/Puppeteer/WebDriver automation and CDP
debugging. Because the container drops capabilities and sets `no-new-privileges`, the Chromium sandbox
cannot initialize; run **trusted** automation with `--no-sandbox` and `--disable-dev-shm-usage` (64 MB
`/dev/shm`), never for arbitrary untrusted browsing. Full flag tables and use cases are in `AGENTS.md`
under “Chromium Browser”.

```bash
profile="$(mktemp -d /tmp/opencode/chromium.XXXXXX)"
timeout 45 chromium --headless=new --no-sandbox --disable-dev-shm-usage --disable-gpu \
  --user-data-dir="$profile" --no-first-run --screenshot=/tmp/opencode/page.png https://example.com
rm -rf "$profile"
```

## n8n, PostgreSQL, and SearXNG

`docker-compose.n8n.yml` adds a second, self-contained stack to the same compose project. It is part
of `make run` / `make down` and uses the same internal network as OpenCode. n8n's editor
(`127.0.0.1:5678`) and the DinD port range are the published host ports; Postgres and SearXNG have none. The
`mcp/n8n` catalog server points
at `http://n8n:5678`; some upstream n8n-MCP builds reject private/loopback URLs unless webhook security is set to
`permissive` — that setting is not exposed by the Docker catalog, so live API tools may fail with a private URL.
The offline node/template tools work regardless.

### One-time setup

1. Open **http://localhost:5678** and create the owner account.
2. **Credentials → New → OpenCode V2 API**:
   - **Server URL**: `http://opencode:4000` (internal compose address — long agent replies can be cut
     by a public reverse proxy)
   - **Username**: `opencode` (fixed by OpenCode)
   - **Password**: the `OPENCODE_PASSWORD` value from `.env`
   - **Test** calls `GET /api/info`; it should pass.
3. Try it: **Chat Trigger → OpenCode V2** (Chat / Send Message), leave Working Directory at `/tmp`
   (avoids slow prompt hooks from project plugins), map `{{ $json.chatInput }}` and
   `{{ $json.sessionId }}`, and return `{{ $json.reply }}`. Start with the Read Only permission preset.

The community node is `n8n-nodes-opencode-v2@0.1.1`, pinned by name, version and checksum in the compose file.
See [Design decisions & rationale](#design-decisions--rationale) for why the older `ssccio` node is not used.

### Storage and search

- n8n uses **Postgres** for workflows, credentials and execution history; the `.n8n` volume keeps the
  encryption key. Back up both. `N8N_ENCRYPTION_KEY` must stay the same across rebuilds.
- **SearXNG** listens at `http://searxng:8080`. `searxng-settings.yml` enables the `json` format
  (the stock image only serves HTML, so `format=json` would otherwise return 403). It is the web
  search backend for n8n Assistant, and is available immediately from any workflow:

  ```bash
  docker compose -f docker-compose.opencode.yml -f docker-compose.n8n.yml exec n8n wget -qO- \
    'http://searxng:8080/search?q=opencode&format=json' | jq '.results | length'
  ```

  n8n Assistant itself stays off until you add a sandbox and a model key (see
  [Set up n8n Assistant](https://docs.n8n.io/deploy/host-n8n/configure-n8n/set-up-n8n-assistant.md)).
  The sandbox stack is intentionally not part of this lean setup.

### Going the other direction

To let the OpenCode agent call n8n workflows as tools, create an n8n **MCP Server Trigger** workflow
with Bearer auth, then add a remote MCP entry to `opencode.jsonc`:

```json
{
  "mcp": {
    "n8n": {
      "type": "remote",
      "url": "http://n8n:5678/mcp/<path>",
      "headers": { "authorization": "Bearer <token>" }
    }
  }
}
```

Config changes hot-reload; no restart is needed. This is a separate path from the catalog `n8n` server above: the
trigger exposes *your* workflows as tools, while `mcp/n8n` manages workflows through n8n's public API. Use distinct
names if you enable both.

## Universal config

`opencode.jsonc` in the repo root is mounted read-only over the image's system config, `/etc/opencode/opencode.jsonc`.
OpenCode accepts JSON and JSONC (comments/trailing commas) at that path; the file uses JSONC.
The system config is machine-wide and outranks the global and project configs, so it applies to every project and
can't be loosened by them. It allows every tool action (`action: *`, `effect: allow`) and keeps the `instructions`
entry that loads `AGENTS.md`. The broad rule also overrides the default prompts for `.env` files — keep it. Config
edits hot-reload, and the mount means
no rebuild is needed. The same `opencode.jsonc` is baked into the image as `/etc/opencode/opencode.jsonc`, so the behavior
doesn't depend on the mount. The gateway URL comes from `MCP_GATEWAY_URL` so the same file works inside the container
and on the host CLI.

The same file also loads the retry plugins: `github:Xda1Dan/opencode-provider-retry` retries
transient provider failures in place with backoff and resumes dead sessions with a synthetic message, and
`@misakacloud/opencode-auto-retry` sends one visible continuation when a provider content filter ends a turn. The
latter reads its rules from `auto-retry.jsonc`, not from `opencode.jsonc`; because the plugin is loaded system-wide,
its rules live in the global `~/.config/opencode/auto-retry.jsonc` so they apply to every project:

```jsonc
{
  "enabled": true,
  "rules": [
    {
      "models": ["*/*"],
      "errors": ["Provider blocked the response", "content filter", "content policy"],
      "prompt": "Continue.",
      "maxRetries": 3,
      "delayMs": 2000,
    },
  ],
}
```

`opencode-sticky-retry` is **not** configured: it is a V1-only plugin and V1 plugin implementations do not run in
OpenCode V2.

## Quality-bar skills (unslop-anything, safe-anything, tla)

Three globally installed skills turn "looks fine" into deterministic gates: `unslop-anything` for UI/UX,
`safe-anything` for security and `tla` for TypeScript formal verification. They are installed user-wide for
OpenCode under `~/.agents/skills/` (the persisted skills volume) with the global lockfile
`~/.agents/.skill-lock.json`. The container-start `npx skills update -g -y` keeps them at the latest version, and
`AGENTS.md` makes all three mandatory before delivery (see its "UI quality gate", "Security quality gate" and
"TypeScript formal-verification gate").

The CLIs are also on `PATH` when installed globally (`npm install -g unslop-anything safe-anything tla`); prefer
`npx -y <tool>@latest`, because global npm installs live under `~/.local` and do not survive an environment recreate.

```bash
npx skills list -g                                   # installed skills and versions
npx skills update -g -y                              # update to the latest
npx skills remove -g unslop-anything safe-anything    # uninstall
```

### unslop-anything (UI/UX)

An agent skill plus a deterministic detector for "AI-generated" UI/UX in mobile apps, web apps and websites. The
detector has 57 rules, needs no model, no network and no dependencies, and reads SwiftUI, UIKit, Compose, Android XML,
React Native, Flutter, Ionic, React, Vue, Svelte, Astro, HTML, server templates, CSS and Tailwind.

| Command | What it does | Stops after |
|---|---|---|
| `review [screens]` | Full diagnosis with a score out of 24 | the report |
| `treat [screens]` | Diagnose, agree a direction, fix, verify | verified fixes, before/after |
| `style <name> [screens]` | `treat` in `material-you`, `ios-native`, `monochrome` or `editorial` | verified fixes in the style |
| `scan [path]` | Detector-only, triaged | the triaged list |
| `chart` | Write `.unslop-anything/chart.md` (brand rules, accepted exceptions) | the chart |
| `follow-up [screens]` | Re-review and compare with the last visit | the comparison |

Ask in your own words ("review my app for AI slop") or name a command. Reviews are saved to
`.unslop-anything/visits/`, and `chart.md` is where you record that a gradient or a color is the brand so it stops
being flagged.

The detector also runs on its own:

```bash
npx -y unslop-anything@latest detect src/
npx -y unslop-anything@latest detect --json src/             # agents and CI
npx -y unslop-anything@latest detect --sarif out.sarif src/  # GitHub code scanning
npx -y unslop-anything@latest detect --list-rules            # every rule, severity and fix
npx -y unslop-anything@latest detect --fail-on minor src/    # strictest gate (no rule is critical today)
npx -y unslop-anything@latest record src/                    # snapshot links, fields, handlers, test ids
npx -y unslop-anything@latest record --check                 # list what went missing after a redesign
```

- **Exit codes:** `0` clean, `2` findings, `1` an error **or no supported files**. Exit 1 is "not checked", never
  "clean", so a gate must accept only `0`.
- **Platform:** it reads the nearest `package.json`. Pass `--platform web` for a plain HTML/CSS site (or phone-only
  rules such as hover-only run there), `--platform mobile`, or `--platform universal` for Expo web / React Native Web.
- **Skips:** dependency/build folders, dot folders, test folders and files, `*.min.*`, `*.d.ts`, symlinks, and files
  over 1,000,000 characters. A clean run is not a clean repo.
- **Silencing:** `unslop-anything-ignore <rule-id>` in a comment, or `ignoreRules`/`ignorePaths` in
  `.unslop-anything/config.json`. Both are waivers: only with explicit user consent.
- **Agent hook:** `npx unslop-anything hook` is Claude Code-only. OpenCode has no hook, so the gate here is the
  instruction in `AGENTS.md` plus CI.
- **CI:** the composite action `erkamyaman/unslop-anything` (`path`, `fail-on`, `platform`, `sarif`) and a SARIF
  upload. `scripts/unslop-ci.yml` is the ready-to-copy workflow for a UI project.

### safe-anything (security)

A security scanner written in Rust: CLI, MCP server (`scan`, `list_rules`), agent skill and GitHub Action. It checks
115 rules across code (SQL/command injection, XSS, SSRF, path traversal, unsafe deserialization, weak crypto, eval,
open redirects, debug mode, JWT `none`…), leaked secrets (cloud/AI provider keys, tokens, private keys, committed
`.env` files, secrets behind `NEXT_PUBLIC_`/`VITE_`/`EXPO_PUBLIC_`), mobile and cloud config (Android/iOS settings,
Docker, Docker Compose, Kubernetes, Terraform, nginx, GitHub Actions), locked dependencies against OSV.dev, and the
AI agent setup itself (MCP servers, hooks, skills, permissions for Claude Code, Codex, Cursor, Gemini and OpenCode).
Every finding carries the file, line, severity, CWE, why it matters and a fix.

```bash
npx -y safe-anything@latest .                          # scan the current folder
npx -y safe-anything@latest . --json                   # machine-readable
npx -y safe-anything@latest . --sarif                  # GitHub code scanning
npx -y safe-anything@latest . --sarif-file out --offline
npx -y safe-anything@latest . --severity medium --fail-on low
npx -y safe-anything@latest . --baseline .safe-anything-baseline.json
npx -y safe-anything@latest . --write-baseline .safe-anything-baseline.json
npx -y safe-anything@latest --list-rules
npx -y safe-anything@latest mcp                        # stdio MCP server
```

- **Exit codes:** `0` clean, `1` a finding at or above `--fail-on` (default `high`), `2` the scan did not finish
  (OSV.dev unreachable, unreadable file, oversized lockfile). Exit 2 is never a clean result and `--write-baseline`
  refuses after it.
- **Baseline:** each entry is the rule, the path and a SHA-256 of the whole line (secrets masked before hashing), so
  it can be committed. A finding counts as known when all three match, wherever the line moved; an edit anywhere on
  the line brings it back. Review baseline diffs like code: an added entry hides a finding.
- **Silencing:** `safe-anything:ignore <rule-id>` in a comment on/above the line, or paths in `.safe-anything-ignore`.
- **Skips:** `.git`, `node_modules`, `target`, `vendor`, `dist`, `build`, `.venv`, `Pods`, `.gradle`…, the credential
  folders `.ssh`, `.gnupg`, `.aws`, `.azure`, `.kube`, files over 2 MB, minified/map/log files and binaries.
  `.gitignore` is respected (nested too); a tracked-but-ignored file is still scanned.
- **Privacy:** nothing is uploaded; the only network call is the OSV.dev dependency lookup, which sends package names
  and versions. `--offline` skips it.
- **MCP:** `opencode.jsonc` runs it as a local server (`npx -y safe-anything@latest mcp`), so every session has the
  `scan` and `list_rules` tools in addition to the CLI.
- **CI:** the composite action `erkamyaman/safe-anything` (`path`, `version`, `severity`, `fail-on`, `offline`,
  `include-tests`, `sarif`, `baseline`) and a SARIF upload; `scripts/safe-ci.yml` is the template and
  `.github/workflows/security.yml` is this repo's own workflow.

**This repo's baseline.** `.safe-anything-baseline.json` records the findings that were reviewed and accepted:
the `AGENTS.md`/README documentation lines that mention `~/.ssh` hygiene (flagged as sensitive-file access), the
documented `curl | sh` install commands in the docs, and the privileged DinD daemon in
`docker-compose.opencode.yml` (required for Docker-in-Docker; it is the documented privileged boundary). The real
supply-chain hits in the `Dockerfile` and `scripts/ios-bootstrap.sh` were fixed instead of baselined: every remote
install now downloads to a file and verifies a pinned checksum (rustup, mise, SDKMAN, Maestro) or uses a package
manager (Homebrew). Regenerate the baseline only after a complete scan and with explicit consent.

### tla (TLA-ts, TypeScript formal verification)

[TLA-ts](https://www.tla-ts.com/) formally verifies TypeScript/JavaScript by transpiling it to TLA+ and model
checking it with its own TypeScript port of TLC (no JVM). It is not a linter: you model the behavior (state
variables, actions, invariants) and it explores every reachable state within finite bounds. The `tla` skill is
installed globally (`npx skills add aidenybai/tla-ts --skill tla -y`); its docs index is
[llms.txt](https://www.tla-ts.com/llms.txt) and `AGENTS.md` makes the gate mandatory for TS projects (see its
"TypeScript formal-verification gate").

```bash
npm install -g tla                         # or: npm install tla   (project-local)
npx tla counter.ts                        # transpile and check one file
npx tla "models/*.ts" -noTE                # several files or a quoted glob
npx tla bank.tla.ts                       # a separate model importing the code under test
npx tla Counter.tla -config Counter.cfg    # a TLA+ spec
npx tla tlapm Module.tla                  # prove a TLA+ module with TLAPM
npx tla counter.ts -checkDeadlock -strictThrows -workers auto   # strictest TS check
```

- **The model is the code you write:** an exported boolean function is an invariant (must be true in every
  state); any other exported function is an action, and a check fails if it throws. A pass only proves the rules
  you wrote, inside the bounds you chose.
- **Exit codes:** `0` no violation. Failures: `10` assumption, `11` deadlock, `12` invariant/safety, `13`
  liveness, `14` assert, `75` nothing checkable, `76`/`77` property evaluation failed, `150` parse error, `151`
  config error, `255` other error; `1` is a wrong command line. With several files it keeps going and exits with
  the first failing code.
- **Bounds:** `number` tries -3..3 by default, so put boundary values in the type as literals (`0 | 5 | 100`).
  Every extra value or queue slot multiplies the state count; a model whose state never stops growing is
  rejected or cut off.
- **Skips:** async exports, `any` parameters and huge parameter lists are not called; the run prints why. A file
  with nothing checkable exits `75`, and a file that cannot be modeled exits `255`.
- **Traces:** a failing run writes `Program_TTrace_*` next to the checked file unless you pass `-noTE`.
- **CI:** `scripts/tla-ci.yml` is the ready-to-copy workflow (`tla` pinned in `package.json`, or
  `npx -y tla@latest`).

## AGENTS.md

`AGENTS.md` (repo root) is installed as `/etc/opencode/AGENTS.md` and loaded through OpenCode's system config. It is
a machine-wide guide for the agent — it teaches the agent how to work in its environment, including:

- how SSH keys are provided and used, and which hosts are trusted
- how git identity and commit/tag signing work, and how to verify signatures ("Verified" on GitHub)
- how to use the GitHub CLI (`gh`), and why `gh auth login` doesn't persist
- what persists across rebuilds, which tools exist, and which MCP servers are available
- what to ask you before doing (pushes, force-pushes, deleting things, changing config)
- a design gate to run before coding and after deep investigation, plus project-level `AGENTS.md` / `README.md` /
  `CHANGELOG.md` / `LESSON.md` handoff rules
- a `TODO.md`-first workflow that lists every task and subtask before work starts
- a "Never stop never wait" working policy: long shell commands and subagents run in the background, every wait
  is filled with the next independent step, nothing polls or busy-waits, and background writers stay isolated
- scoped documentation rules: each meaningful subpath gets its own detailed `AGENTS.md` / `README.md` /
  `CHANGELOG.md` / `LESSON.md`, indexed from the root docs
- a skill-routing index and how to discover/call MCP gateway tools in Code Mode
- step-by-step diagnostics for the common failures ("Permission denied", "No principal matched", unsigned commits…)

It's loaded alongside your own `~/.config/opencode/AGENTS.md` and project `AGENTS.md` files. Edit it and rebuild the
image to change it (`make run-clean`).

## SSH and commit signing

SSH keys stay on the host. The entrypoint starts an `ssh-agent` inside the container and loads host keys directly from
the read-only mount; a key supplied via `SSH_PRIVATE_KEY` is piped into the agent on stdin, so no private-key file is
created. Only public keys, `known_hosts`, `allowed_signers` and SSH config remain in the writable `~/.ssh`. On Linux
the mounted host keys are still readable by the same UID, so a compromised agent could read them — use a dedicated
deploy key for sensitive repositories. Git and ssh use `SSH_AUTH_SOCK` automatically; no agent forwarding is needed.

Git identity and signing are inferred from the host: the entrypoint reads `user.name`, `user.email` and
`user.signingkey` from your `~/.gitconfig` (mounted read-only) when the corresponding `.env` values are unset.
Public keys are staged into the container's `~/.ssh`, and `$HOST_HOME/.ssh` is symlinked to it, so the `signingkey`
path in your host config resolves verbatim inside the container — absolute paths and `~` both work. A host with
`gpg.format = ssh` and `signingkey = ~/.ssh/….pub` gets commits signed with the same key through the agent — no
`.env` entries needed. If your host has no `~/.gitconfig`, create one (`touch ~/.gitconfig`) or remove the mount in
`docker-compose.opencode.yml`, otherwise the Docker daemon creates an empty directory at the source path.

GitHub, GitLab and Bitbucket host keys are pre-trusted. With `GIT_SIGNING_KEY` set, commits and tags are signed; add
the same public key to GitHub as a **signing key** to see them marked "Verified".

## Moving from nimbleflux/opencode-docker (OpenCode 1)

The compose project is named `opencode-docker`, like the original's, so it opens the same volumes. If your checkout
folder had a different name, set `COMPOSE_PROJECT_NAME` to it.

Back up first, stop the old stack, start this one:

```bash
docker run --rm -v opencode-docker_opencode-data:/d -v "$PWD":/b debian tar czf /b/opencode-data-backup.tgz -C /d .
(cd ../opencode-docker && docker compose down)
make run
```

OpenCode 1 data is imported on first start. The import isn't reversible, so keep the backup. V2's breaking changes:

- **Server API.** The V1 API is gone; use `/api/info` (answers 401 without the password) instead of `/health`.
- **Server command.** `opencode serve` replaces `opencode web`; `OPENCODE_SERVER_USERNAME` is gone (always `opencode`).
- **Plugins.** V1 plugins don't run in V2.
- **Language servers.** V2 doesn't run them.

See OpenCode's [migration guide](https://opencode.ai/docs/migrate-v1).

## Troubleshooting

**The page won't open / "connection refused".**
Is Docker running? Is the container up? `docker compose -f docker-compose.opencode.yml -f docker-compose.n8n.yml ps` — look for
`opencode`. If the terminal where `make run` runs shows errors, read them; they're usually the missing password or a
port clash.

**"Port 4000 is already in use."**
The web UI port is fixed at 4000; free that port or change the mapping in `docker-compose.opencode.yml`, then recreate
(`make run`).

**A port from a container the agent started isn't reachable from my host.**
Containers on DinD publish on the DinD container first. Ports `31000–31099` are forwarded from `127.0.0.1`
automatically: use `-p 31000:80`, and `docker port <name>` to see which port `-P` chose. For any other port, add a
loopback `ports:` mapping to the `docker` service and recreate — see
[Publishing container ports to the host](#publishing-container-ports-to-the-host).

**`docker` inside the agent doesn't see my host containers.**
Expected: the agent uses a separate DinD daemon. Ask the user before attempting to reach the host socket.

**I forgot my password.**
Unset `OPENCODE_PASSWORD` in `.env`, recreate, and read the new one from the logs:
`docker compose -f docker-compose.opencode.yml logs opencode | grep "server password"`.

**`make: command not found` (Windows).**
Use the compose commands shown in [Set it up](#set-it-up-in-3-steps), or install GNU make with
`winget install -e --id GnuWin32.Make` (and add its `bin` folder to your `PATH`).

**The first start is very slow.**
Normal. It's downloading several GB of images. Subsequent starts take seconds. Go make coffee.

**I edited `.env` and nothing changed.**
`.env` is read only when the containers are created. Stop and start:
`docker compose -f docker-compose.opencode.yml -f docker-compose.n8n.yml down` then `make run`.

**MCP servers show as disconnected / I can't find their tools.**
Check `opencode mcp list` (or `/mcps`). A host-side CLI cannot resolve the container hostname — export
`MCP_GATEWAY_URL=http://127.0.0.1:8200/mcp`, or use the containerized UI where Compose sets it. Start the stack first:
`docker compose -f docker-compose.opencode.yml -f docker-compose.n8n.yml ps` must show `mcp-gateway` running. Tools are
hidden by Code Mode; discover them with `execute` → `search({ namespace: "..." })`. See [MCP servers](#mcp-servers).

**The agent can't see my project.**
By default it lives in its own volume. See [Your projects: how they get in](#your-projects-how-they-get-in).

**`git push` says "Permission denied (publickey)".**
SSH keys are loaded into the container's ssh-agent at start — restart the environment (`make run`) so new keys are
picked up, and use an SSH remote (`git@github.com:you/repo.git`). Inside the container, `ssh-add -l` shows which keys
the agent holds. Still stuck? See AGENTS.md.

**Commits show "Unverified" on GitHub.**
Upload your SSH key to GitHub as a **Signing Key** (not an authentication key): Settings → SSH and GPG keys → New SSH
key → type "Signing Key". The commit email must match an email on your GitHub account.

**How do I back up my sessions and settings?**
```bash
docker run --rm -v opencode-docker_opencode-data:/d -v "$PWD":/b debian tar czf /b/opencode-data-backup.tgz -C /d .
```

**How do I start completely over?**
Sessions and workspace live in Docker volumes and survive `make clean`. To erase everything, recreate the volumes:
`docker compose -f docker-compose.opencode.yml -f docker-compose.n8n.yml down -v` — **warning: this
deletes your sessions and workspace.** Back up first.

**Still stuck?** Open an issue at [github.com/rayenboussayed/opendocker/issues](https://github.com/rayenboussayed/opendocker/issues).

## Known limitations

- Built and tested on amd64; arm64 images exist for the base image and all `mcp/*` servers, so Apple Silicon should
  work but is untested.
- Debian's `gh` is older than upstream; `yq` is the jq-syntax tool (kislyuk/yq), not mikefarah/yq.
- There is no `sudo` or `apt` at runtime; packages you need must be added to `PACKAGES` and the image rebuilt.
- DinD needs a privileged container and is unavailable under rootless Docker or Docker Desktop Enhanced Container
  Isolation. `-P` only forwards ports inside the configured DinD range; use an explicit `-p` for fixed ports outside
  it. A very large forwarded range slows Desktop startup.
- The bundled Chromium suite is large and its sandbox cannot initialize in this container (`no-new-privileges`,
  dropped capabilities). Use `--no-sandbox` only for trusted headless automation; Opencode Browse remains the tool for
  the user's real browser.
- `docker compose exec` opens a root shell; add `-u opencode` to act as the agent.
- The standard key names (`id_ed25519`, `id_rsa`, `id_ecdsa`, `identity`) and any `github_*` key are loaded into the
  agent automatically. For another custom-named key, add it yourself after starting the stack:
  `docker compose -f docker-compose.opencode.yml exec -u opencode opencode ssh-add /home/opencode/.ssh-host/<name>`.

## Learn more

- [OpenCode docs](https://opencode.ai/docs/) — agents, models, MCP, skills, plugins
- [Changelog](CHANGELOG.md) — what changed and when
- [OpenCode Console](https://opencode.ai/console) — pay-as-you-go models and service accounts
- [OpenCode Go](https://opencode.ai/console/go) — $10/month subscription
- [Migration from OpenCode 1](https://opencode.ai/docs/migrate-v1)
- [this repo](https://github.com/rayenboussayed/opendocker) — source, issues, latest changes
- [`platformatic/node-caged`](https://hub.docker.com/r/platformatic/node-caged) — the base image
- [`nimbleflux/opencode-docker`](https://github.com/nimbleflux/opencode-docker) — the OpenCode 1 setup this replaces
