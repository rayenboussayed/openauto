# Lessons

Record durable, transferable lessons: mistakes, surprises, environment quirks, root causes, fixes and
rules that prevent repeats. One entry per lesson with date, context, symptom, root cause, fix/prevention
and evidence link. It is not a changelog (what changed), a decision record (why chosen), or a diary.
Append and supersede stale lessons instead of deleting history; keep secrets out.

> Learner-facing eLearning lessons use the LESSON.md format at https://lesson.md/LESSON.md.
> Engineering lessons use the template in `AGENTS.md` under “Lesson entry template”.

## 2026-12-23 - autoheal on ALL containers fights the MCP gateway

- **When / trigger:** The OpenCode container kept flipping `unhealthy` and being restarted in a loop; the
  MCP gateway's `/health` hung for minutes (`GET /health` timed out even from inside the gateway
  container), and the entrypoint burned its full 300 s `MCP_WAIT_SECONDS` wait on every start.
- **Why it matters:** The loop never converges: the whole stack restarts forever, startup takes 10+
  minutes, and every restart kills in-flight work. It also looks like a "slow machine" problem, hiding
  the real cause.
- **What to solve:** Stop anything from restarting gateway-spawned MCP server containers, and make the
  OpenCode healthcheck budget cover a legitimate cold start.
- **Investigation:**
  1. `docker logs opencode-docker-opencode-1` showed the entrypoint waiting on the MCP gateway; the
     server (`opencode serve`) had not even been exec'd.
  2. `curl http://mcp-gateway:8080/health` timed out from the opencode container; `wget` to
     `127.0.0.1:8080/health` inside the gateway container also timed out. The gateway was alive at 0% CPU,
     blocked.
  3. Its log froze right after initialising the last servers; the gateway process tree showed an
     attached `docker run ... mcp/n8n@sha256:...` still running.
  4. The spawned `mcp/n8n` container's logs showed repeated
     `Received SIGTERM, shutting down gracefully...`, and `docker logs opencode-docker-autoheal-1`
     showed autoheal restarting it every ~70 s.
  5. `docker inspect` on the child: image healthcheck is
     `curl -f http://127.0.0.1:${PORT:-3000}/health`, but the server is a stdio MCP server
     (`node dist/mcp/index.js`); nothing listens on 3000, so the check can never pass. The catalog is
     embedded in the gateway binary and the image is digest-pinned, so the healthcheck cannot be
     overridden from compose.
  6. autoheal runs with `AUTOHEAL_CONTAINER_LABEL: all`, so it also watched those children; each restart
     broke the gateway's stdio handshake.
  7. The OpenCode healthcheck budget was `start-period 120 s + 3 x 60 s retries = 300 s`, exactly the
     MCP wait - so the container was declared unhealthy just as the gateway wait was still legitimately
     running, and autoheal restarted OpenCode too (seen in its log at 15:04:34).
- **Root cause:** autoheal was scoped to *all* containers, including MCP gateway children whose image
  healthchecks are invalid by design (stdio server, HTTP probe), and the healthcheck start budget was
  smaller than the worst-case legitimate startup.
- **Solution:** `AUTOHEAL_CONTAINER_LABEL: autoheal` plus `labels: [autoheal=true]` on every stack
  service; `--start-period=420s` in the image HEALTHCHECK.
- **Verification:** Throwaway autoheal instance with the new label setting next to two unhealthy dummy
  containers: it restarted only the labeled one, while the old `all` instance restarted both. The
  rebuilt image reports `StartPeriod: 420s`.
- **Prevention:** Never point autoheal (or any health-driven supervisor) at containers you did not
  create. Image healthchecks are part of an image's design, not a contract that every runtime mode can
  satisfy; scope by label and check `docker inspect .Config.Healthcheck` before trusting one.
- **Resources:** willfarrell/autoheal README (label semantics), `docker inspect .Config.Healthcheck`,
  `docker-mcp gateway` logs.

## 2026-12-23 - cap_drop ALL breaks tini's signal forwarding across a uid boundary

- **When / trigger:** Every stop of the OpenCode container printed
  `[FATAL tini (1)] Unexpected error when forwarding signal: 'Operation not permitted'`.
- **Why it matters:** tini exits `1` without delivering the signal, so the server is SIGKILLed by the cgroup
  teardown instead of shutting down gracefully (no clean SQLite close/WAL checkpoint, sessions cut mid-write).
  The FATAL line looks cosmetic, but every stop was a hard kill.
- **What to solve:** Give tini the capability it needs to signal the workload, without re-opening the rest of
  the capability set.
- **Investigation:**
  1. tini is PID 1 as root (`ENTRYPOINT ["/usr/bin/tini", "-g", "--", ...]`) while the entrypoint re-execs itself
     via `setpriv` as `opencode` (uid 1000), so every supervised process runs under a different uid.
  2. The service runs with `cap_drop: [ALL]` plus `cap_add: [CHOWN, DAC_OVERRIDE, FOWNER, SETUID, SETGID]`.
  3. tini's `wait_and_forward_signal` calls `kill(-child_pid, sig)`; the kernel's kill check requires a matching
     uid or `CAP_KILL`. Root without `CAP_KILL` has no special rights over uid 1000 → `EPERM` → `PRINT_FATAL`
     and `return 1` from `main`.
  4. Reproduced both ways with throwaway containers of the same image and the same uid split: without `KILL`,
     `docker stop` logs the FATAL; with `--cap-add KILL`, the signal is forwarded cleanly and nothing is logged.
- **Root cause:** Dropping all capabilities also drops `CAP_KILL`, which is what lets root signal processes
  owned by another uid.
- **Solution:** Add `KILL` to the service's `cap_add` while keeping `cap_drop: [ALL]`.
- **Verification:** Two throwaway containers of the same image (`setpriv` child as uid 1000 under tini), differing
  only in `--cap-add KILL`: `docker stop` produced the exact FATAL line in the first and a clean stop in the second.
- **Prevention:** When hardening with `cap_drop: ALL`, check every supervisor that runs as one uid and manages
  children of another (tini, dumb-init, supervisord, runit): signal delivery is a capability, not a right of root.
- **Resources:** https://github.com/krallin/tini/blob/master/src/tini.c (`wait_and_forward_signal`),
  `man 7 capabilities` (`CAP_KILL`).

## 2026-12-18 - TLA-ts is a bounded model checker, not a linter

- **When / trigger:** An objective asked to "check all the files" with TLA-ts in a workspace holding 1,622 TypeScript files across 9 projects.
- **Why it matters:** Running a model checker over every file wastes hours and invites false confidence: a green run proves only the invariants that were written, over the values that were tried. Treating it as a linter would also tempt someone to weaken a property until it passes.
- **What to solve:** Use TLA-ts as a behavior-verification gate on models (direct files or `[name].tla.ts`), with explicit bounds, honest reporting and no weakening of the oracle.
- **Investigation:**
  1. Read https://tla-ts.com/llms.txt and the `invariants`, `types-and-bounds`, `limits` and `separate-models` pages: exported boolean functions are invariants, other exports are checks, and `number` only tries -3..3 by default.
  2. The exit codes separate "violated" (10-14) from "could not check" (75-77, 150-151, 255); with several files it exits with the first failure but keeps checking the rest.
  3. Probed `npx tla` in this environment: `TLC2 Version 0.0.22 (rev: tla-ts)` on Node 26, exit 1 only for the missing input file.
- **Root cause:** "Check my TypeScript" reads like linting, while TLA-ts explores a state graph of a model that the user has to design.
- **Solution:** `AGENTS.md`'s "TypeScript formal-verification gate" states the strict command, the exit-code table, the bound/assumption reporting rules and the no-weakening rule; `scripts/tla-ci.yml` runs it in CI; the `tla` skill carries the modeling workflow.
- **Verification:** `tla` CLI prints `TLC2 Version 0.0.22`; the skill's own source scanned clean with safe-anything; the docs index is linked from the gate.
- **Prevention:** Whenever a tool's name suggests linting, write down what a passing run actually proves, and make the failure and "could not check" codes explicit in the gate.
- **Resources:** https://tla-ts.com/llms.txt, https://tla-ts.com/docs/limits.md, https://tla-ts.com/docs/invariants.md, https://www.npmjs.com/package/tla.
- **Related / supersedes:** the scanner exit-code lesson below.

## 2026-12-17 - A scanner's exit code is the gate, not "not 2"

- **When / trigger:** Wiring `unslop-anything` and `safe-anything` as quality gates.
- **Why it matters:** Both tools use a third exit code for "I could not check": unslop exits `1` when there are no
  supported files or a read error, and safe-anything exits `2` when the scan did not finish (OSV.dev unreachable, an
  unreadable file). A naive gate like `rc != 2` would pass exactly the case where nothing was checked.
- **What to solve:** Make the gate accept only exit `0`, and make the instructions say so.
- **Investigation:**
  1. Ran `unslop-anything detect --list-rules` and read `docs/detector.md`: `0` clean, `2` findings, `1` error or no
     supported files.
  2. Ran `safe-anything --help` and the README: `0` clean, `1` finding at/above `--fail-on`, `2` scan incomplete.
  3. Scanned this repo offline: 32 findings, then 26 after fixes; a path with no supported files returns 1.
- **Root cause:** Both tools reserve a non-zero code for "incomplete", which is easy to mistake for a pass when a
  wrapper only treats one specific code as failure.
- **Solution:** `AGENTS.md` states "only exit 0 is a pass" for each gate and that exit 1 (unslop) / exit 2 (safe) is
  reported as "not checked", never "clean".
- **Verification:** Fixture runs: slop HTML exits 2, clean HTML exits 0, an unsupported path exits 1.
- **Prevention:** Whenever a tool gets a third exit code, write the exact mapping into the quality-gate rule and test
  the "nothing scanned" case, not only the happy and failing ones.
- **Resources:** https://github.com/erkamyaman/unslop-anything/blob/main/docs/detector.md, `safe-anything --help`.
- **Related / supersedes:** none.

## 2026-12-17 - Security scanners flag security documentation

- **When / trigger:** `safe-anything` reported 21 high `agent.sensitive-file-access` and 3 medium
  `agent.prompt-injection` findings in `AGENTS.md` after the first scan.
- **Why it matters:** The flagged lines are the rules that *forbid* reading private keys and the description of how
  public SSH files are staged. Deleting the guidance to get a green scan would make the environment less safe, not
  more.
- **What to solve:** Separate real findings from pattern matches on prose, without weakening the rules.
- **Investigation:**
  1. Read each hit in context: every one is documentation (`~/.ssh` hygiene, "Never cat private keys", the signing
     setup description), not an instruction to read credentials.
  2. Compared with the 6 `config.remote-script` hits: those pointed at real `curl | sh` installs.
  3. Fixed the real ones (pinned checksums / package manager) and saved only the reviewed false positives to
     `.safe-anything-baseline.json`.
- **Root cause:** Pattern scanners match words, not intent, and agent-instruction files are prose about exactly the
  dangerous topics the rules look for.
- **Solution:** Baseline the documentation hits with a recorded reason; keep the rules active for new lines.
- **Verification:** Re-scan after the baseline shows no open findings; the baseline diff contains only those lines.
- **Prevention:** Never edit security guidance to satisfy a scanner. Triage first, baseline with consent, and review
  baseline changes like code.
- **Resources:** `safe-anything` finding output (`Fix:` text), `.safe-anything-baseline.json`.
- **Related / supersedes:** none.

## 2026-12-17 - An agent hook that only exists in another harness

- **When / trigger:** Documenting `unslop-anything hook` as an always-on check.
- **Why it matters:** The hook writes to `~/.claude/settings.json` and only Claude Code runs it; assuming it works in
  OpenCode would leave the UI gate silently unenforced.
- **What to solve:** The strongest enforcement OpenCode actually has.
- **Investigation:**
  1. Read `safe-anything`/`unslop-anything` docs: `hook` is described for Claude Code, `--project` writes
     `.claude/settings.json`.
  2. Checked OpenCode's capabilities: no post-edit hook mechanism; MCP servers and AGENTS.md are the available levers.
- **Root cause:** Harness-specific tooling documented as if it were universal.
- **Solution:** Enforce the gate through `AGENTS.md` instructions, the always-on `safe-anything` MCP tools, and CI;
  document the hook as Claude-only.
- **Verification:** `opencode mcp list` shows the safe-anything server; the CI workflow runs the detector.
- **Prevention:** Before adopting a tool's automation feature, verify the current harness supports it, and record the
  fallback.
- **Resources:** https://github.com/erkamyaman/unslop-anything, https://github.com/erkamyaman/safe-anything.
- **Related / supersedes:** none.

## 2026-12-12 - Probe readiness from the client that will use the service

- **When / trigger:** OpenCode could start before the MCP gateway and DinD were actually usable, and a
  `docker info` from the agent timed out even though the DinD container had its own healthcheck.
- **Why it matters:** tool calls fail intermittently, and a container-local healthcheck can be green while
  the client-side path is broken.
- **What to solve:** verify application readiness and the actual client network path before `exec`.
- **Investigation:**
  1. Read `docker-compose.opencode.yml`: `opencode` depended on `mcp-gateway` with `service_started` and
     on `docker` with `service_healthy`.
  2. Probed the gateway: TCP 8080 connected; `GET /mcp` returned 400 (“GET requires an Mcp-Session-Id
     header”); `GET /health` returned 200.
  3. Read the `docker/mcp-gateway` source: `/health` returns 200 only after `reloadConfiguration()` calls
     `SetHealthy()`, and `/health` is excluded from authentication.
  4. Probed DinD from the OpenCode container: `timeout 5 docker info` timed out; TCP 2375 and 2376 also
     timed out. DNS resolved and the `docker-net` route existed, so the daemon/container side was failing.
  5. Chose `docker info` over `docker run` (no side effects) and `/health` over an MCP `initialize`
     (official readiness signal, no session to clean up).
- **Root cause:** `depends_on` only orders startup. The DinD healthcheck runs inside the DinD container, not
  from the OpenCode container, and the gateway had only a container-start dependency.
- **Solution:** the entrypoint now waits for `docker info` over `DOCKER_HOST` and for the gateway's
  `/health` before launching `opencode`, with bounded timeouts and clear failure logs.
- **Verification:** stub tests covered success, timeout, skipped checks and health-URL derivation; the live
  gateway check passed; `shellcheck` and `bash -n` passed. Commit `e1ae7cf`.
- **Prevention:** prefer a service's real readiness signal, and probe from the same namespace and identity
  that will use it.
- **Resources:** https://docs.docker.com/compose/how-tos/startup-order/,
  https://github.com/docker/mcp-gateway (the `examples/health` example and `pkg/gateway/{transport,reload}.go`),
  the `docker-compose-patterns` skill, `docker-compose.opencode.yml`, `entrypoint.sh`.
- **Related / supersedes:** none.

## 2026-12-12 - Verify the skill inventory before writing a routing table

- **Context:** documenting every installed skill in `AGENTS.md`.
- **When / trigger:** the routing table was about to claim it listed all available skills.
- **Why it matters:** a stale or incomplete list sends agents to the wrong skill or makes them think a
  capability is missing.
- **What to solve:** build a complete, accurate inventory from the actual sources, not memory.
- **Investigation:**
  1. Ran `npx skills list -g --json` and extracted the names.
  2. Compared that set with the session's advertised skills.
  3. Found a difference (`mypy` was installed but not in the short session list) and added the session
     built-ins (`opencode`, `report`).
  4. Diffed both directions until there were no missing or extra entries: 49 routed, 49 available.
- **Root cause:** skills come from several sources, and the session advertisement can be partial.
- **Solution:** build the routing table from the CLI inventory plus the session's built-in skills, then add
  short per-section pointers.
- **Verification:** `comm -23` and `comm -13` both returned empty; no duplicate entries.
- **Prevention:** re-run the inventory diff whenever skills are added or removed; never write a “complete”
  list from memory.
- **Resources:** `npx skills list -g --json`, https://www.skills.sh/docs/cli, the session skill list.
- **Related / supersedes:** the MCP tool-path lesson below.

## 2026-12-12 - MCP tool paths are runtime data

- **Context:** documenting how to call Docker MCP gateway tools from Code Mode.
- **When / trigger:** the same namespace printed some tools as `tools["docker-gateway"].name` and others
  as `tools["docker-gateway"]["server__tool"]`.
- **Why it matters:** a normalized or guessed path fails with “tool not found”, wasting a round trip and
  hiding whether the tool exists at all.
- **What to solve:** teach agents to discover and copy the exact path instead of constructing it.
- **Investigation:**
  1. Called `search({ namespace: "docker-gateway" })` and inspected the returned `path` values.
  2. Saw both dot and bracket notation in the same namespace.
  3. Compared the paths with the tool names: the `__` separator and hyphens are part of the runtime name.
  4. Confirmed the corresponding signatures and descriptions before documenting an example.
- **Root cause:** the property chain depends on the characters in the tool name; the catalog is runtime
  data, not a fixed naming convention an agent can reconstruct.
- **Solution:** document “search, read the signature, copy the exact path”, with real dot and bracket
  examples and an explicit rule never to normalize `__`, hyphens or notation.
- **Verification:** both documented example paths came directly from live `search` results.
- **Prevention:** re-search after gateway or catalog updates; treat tool names like external identifiers.
- **Resources:** the live `search` tool, the MCP gateway section of `AGENTS.md`, the `mcp-builder` and
  `opencode` skills.
- **Related / supersedes:** the skill-inventory lesson above.

## 2026-12-12 - Browse and Chromium are different tools

- **Context:** documenting browser capabilities in an agent environment.
- **When / trigger:** both tools are called “browser”, but one drives the user's real browser and the other
  runs headless inside the container.
- **Why it matters:** choosing wrong either loses the user's session or touches their real browser when a
  disposable one was enough.
- **What to solve:** give the agent an explicit choice based on session and profile, not the word “browser”.
- **Investigation:**
  1. Ran `browse status`: the relay was running and the user's Brave browser was paired.
  2. Ran `browse tools` and read the tool descriptions.
  3. Read the official Browse product page and README.
  4. Checked the Debian Chromium package metadata for the container-local alternative.
- **Root cause:** both tools render pages, but they have different profiles, trust boundaries and purposes.
- **Solution:** Browse is for the user's real browser, logins, tabs and handoffs; Chromium is for local
  headless screenshots, PDFs, Playwright/Puppeteer/WebDriver and CDP debugging.
- **Verification:** `browse status` showed an attached extension/browser; the Chromium suite installed and passed
  its version smoke test in a throwaway image.
- **Prevention:** name the browser and profile before choosing a tool; keep the two sections cross-linked.
- **Resources:** https://opencode.ai/product/browse, https://github.com/anomalyco/browse, `browse tools`,
  Debian trixie package metadata, the “Opencode Browse” and “Chromium Browser” sections of `AGENTS.md`.
- **Related / supersedes:** the Chromium-sandbox lesson below.

## 2026-12-12 - A container can make Chromium's sandbox unusable

- **Context:** installing Chromium in an image that runs with `cap_drop: ALL`,
  `no-new-privileges: true`, a seccomp filter and a 64 MB `/dev/shm`.
- **When / trigger:** attempting to launch Chromium in the same container as the agent.
- **Why it matters:** the naive fix is `--no-sandbox` for everything, which turns browsing untrusted pages
  into a serious risk.
- **What to solve:** make trusted headless automation work while keeping untrusted content out of the
  unsandboxed browser.
- **Investigation:**
  1. Read `/proc/self/status`: `CapEff: 0`, `NoNewPrivs: 1`, `Seccomp: 2`.
  2. Checked `/dev/shm`: 64 MB.
  3. Read Debian's Chromium package metadata: `chromium-sandbox` is only a recommendation, and the setuid
     helper needs privilege the container removes.
  4. Read Playwright's Docker guidance: running the Chromium sandbox in a container needs a seccomp profile
     with user-namespace permissions (and often `--ipc=host`); `--no-sandbox` is the common container fallback.
  5. Decided to use `--no-sandbox` only for trusted automation, with `--disable-dev-shm-usage`, a fresh
     `--user-data-dir` and an external `timeout`.
- **Root cause:** Chromium's sandbox needs either a setuid helper or unprivileged user namespaces plus seccomp
  permissions that this container deliberately does not grant.
- **Solution:** document the safe/unsafe split and the dangerous flags; recommend Browse or a separate hardened
  browser container for untrusted pages.
- **Verification:** the full Chromium suite installed in a throwaway image; `chromium --version` and
  `chromedriver --version` both succeeded (`156.0.8078.149`).
- **Prevention:** test browsers in the runtime security context, not only at build time, and document the
  sandbox trade-off next to the install command.
- **Resources:** https://playwright.dev/docs/docker, Chromium's security FAQ
  (https://chromium.googlesource.com/chromium/src/+/main/docs/security/faq.md), Debian package metadata,
  `/proc/self/status`, `df -h /dev/shm`, the “Chromium Browser” section of `AGENTS.md`.
- **Related / supersedes:** the Browse-vs-Chromium lesson above.

## 2026-12-12 - Validate heavy image changes with a representative slice

- **Context:** adding the full Debian Chromium suite to a large multi-purpose image.
- **When / trigger:** the every-layer image rebuild was slow and would hide whether the new packages
  themselves were sound.
- **Why it matters:** waiting for the Rust toolchain and npm layers to rebuild before discovering an apt
  error wastes a long feedback loop.
- **What to solve:** validate the changed slice first, then build the full image once.
- **Investigation:**
  1. Queried the Debian trixie package index to confirm every requested Chromium package exists.
  2. Wrote a throwaway Dockerfile from the same base with only the Chromium apt install and the version smoke
     tests.
  3. Ran `docker build --check` on the real Dockerfile for syntax/build-check warnings.
  4. Let the slice build complete once; it took about 21 minutes in this environment.
- **Root cause:** expensive unrelated layers dominate the feedback loop in a monolithic image.
- **Solution:** validate a representative slice in isolation, then run the full build.
- **Verification:** the slice exited 0 with Chromium and ChromeDriver `156.0.8078.149`; `docker build --check`
  reported no warnings; the full change is commit `90d1c6a`.
- **Prevention:** one heavy build at a time; do not start parallel copies; validate the changed layer first.
- **Resources:** Debian trixie `Packages.xz`, `docker build --check`, a throwaway Dockerfile under
  `/tmp/opencode`, the `docker-compose-patterns` skill for service context.
- **Related / supersedes:** the Chromium-sandbox lesson above.

## 2026-12-12 - Make lint false positives explicit instead of suppressing them

- **Context:** ShellCheck reported `SC2088` for a deliberately quoted literal `~/` prefix.
- **When / trigger:** running `shellcheck entrypoint.sh` after the browser/entrypoint changes.
- **Why it matters:** a suppression hides the intent; a refactor keeps the gate honest and the code clearer.
- **What to solve:** remove the warning without weakening the check or adding an allow comment.
- **Investigation:**
  1. Reproduced the warning in a small snippet.
  2. Confirmed the quoted `~/` was intentional: the code matches a literal prefix before replacing it.
  3. Tried a variable-bound literal (`tilde='~'`) with `"$tilde/"` and re-ran ShellCheck.
- **Root cause:** ShellCheck correctly notes that a quoted tilde does not expand, but the code wanted a literal
  match, not expansion.
- **Solution:** bind the literal to a variable and use `"$tilde/"`, making the intent explicit.
- **Verification:** `shellcheck entrypoint.sh` exited 0 and `bash -n entrypoint.sh` passed.
- **Prevention:** when a linter flags intent rather than a bug, express the intent more clearly before reaching
  for a suppression.
- **Resources:** https://www.shellcheck.net/wiki/SC2088, `npx shellcheck`, `entrypoint.sh`, commit `90d1c6a`.
- **Related / supersedes:** none.

## 2026-12-12 - Sibling containers cannot reach host loopback

- **When / trigger:** the Voicebox MCP server was configured as `http://host.docker.internal:17600/mcp`,
  but Voicebox published its port as `127.0.0.1:17600:17493` on the host.
- **Why it matters:** a port bound to host loopback is invisible from another container, so a healthy MCP
  server looks down and the agent wastes time debugging the wrong layer.
- **What to solve:** reach the sibling service over a shared Docker network, using its service/container
  name and container port.
- **Investigation:**
  1. Read the Compose files: Voicebox ran in a separate Compose project and published only to host loopback.
  2. Tried `host.docker.internal`; on Linux it is undefined by default, and `host-gateway` points at an
     address where `17600` is not listening.
  3. Attached the OpenCode container to Voicebox's network and changed the URL to
     `http://voicebox:17493/mcp`.
  4. Later discovered that Compose project-prefixes network names (`voicebox_voicebox-net`); verified the
     real name with `docker network inspect` instead of assuming it.
- **Root cause:** host loopback and container networks are different namespaces; Compose network names are
  project-scoped.
- **Solution:** share the network, use service DNS and the container port, and keep the
  `X-Voicebox-Client-Id` header for per-client state.
- **Verification:** `opencode mcp list` showed Voicebox connected, and `docker network inspect` showed both
  containers attached.
- **Prevention:** for sibling services, prefer an internal network and service name over a host-published
  port; verify network names from the daemon.
- **Resources:** the `docker-compose-patterns` skill, Docker networking docs, `voicebox-compose.shared.yml`,
  commits `60fbce7` and `31ea774`.
- **Related / supersedes:** none.

## 2026-12-12 - Do not remap a port when the protocol binds identity to it

- **When / trigger:** the Browse relay listened on `31000` but was published as `31100`; the extension
  paired against `localhost:31100` and every code failed with “wrong pairing code”.
- **Why it matters:** remapping looked harmless, but the pairing proof is bound to the relay port, so the
  two sides were talking about different origins.
- **What to solve:** make the relay listen on the same port the host publishes, with one source of truth.
- **Investigation:**
  1. Read `docker-compose.opencode.yml` and `entrypoint.sh`: `OPENCODE_BROWSER_PORT=31000` and
     `OPENCODE_BROWSER_HOST_PORT=31100` were both in play.
  2. Confirmed the extension dialed the published port while the relay used the internal one.
  3. Removed the host-port variable and published `31100:31100`.
- **Root cause:** two variables described one endpoint, and the protocol treated the port as part of its
  identity.
- **Solution:** one `OPENCODE_BROWSER_PORT` for the relay, the Compose mapping and the docs.
- **Verification:** Browse paired successfully; commit `bd0c2e0`.
- **Prevention:** for protocols with origin/port binding (OAuth redirects, cookies, WebSocket pairing),
  keep internal and external ports identical unless you have verified the protocol tolerates remapping.
- **Resources:** the Browse README, the `docker-compose-patterns` skill, `docker-compose.opencode.yml`,
  `entrypoint.sh`, commit `bd0c2e0`.
- **Related / supersedes:** none.

## 2026-12-12 - A config rename is a cross-cutting contract change

- **When / trigger:** renaming `opencode.json` to `opencode.jsonc`.
- **Why it matters:** a missed mount can make the container silently use the wrong (or baked-in) config,
  which looks like an MCP or agent bug rather than a file-rename bug.
- **What to solve:** update every consumer of the filename: Dockerfile `COPY` and `test`, Compose source
  and target, entrypoint fallbacks, docs and examples.
- **Investigation:**
  1. Commit `fb2d1ce` renamed the file and updated the Dockerfile and the documented mount.
  2. A later Compose run still mounted `./opencode.json`; commit `e8f127d` fixed it.
  3. Confirmed the effective mount with `docker compose config` and checked the container path.
- **Root cause:** the filename appeared in several layers with no single source of truth.
- **Solution:** rename all references and treat the path assertion in the Dockerfile as a build-time guard.
- **Verification:** `docker compose config` showed the new source/target; the server loaded the mounted config.
- **Prevention:** after any rename, run `rg -n '<old-name>'` across tracked files and exercise the real
  container path, not just the build.
- **Resources:** `rg`, `docker compose config`, commit `fb2d1ce`, fix commit `e8f127d`.
- **Related / supersedes:** none.

## 2026-12-12 - Documentation claims need the same verification as code

- **When / trigger:** an adversarial review of the DinD documentation found five stale claims.
- **Why it matters:** agents follow documentation literally; a wrong claim about sockets, networks or privileges can lead to unsafe actions.
- **What to solve:** verify every factual claim against the Compose files and the running environment before publishing it.
- **Investigation:**
  1. Compared `README.md` and `AGENTS.md` with `docker-compose.opencode.yml`.
  2. Checked `no-new-privileges`, network attachment, socket ownership, `/tmp` ownership and the DinD port-range side effect.
  3. Corrected each claim and kept the rationale in the README design-decisions section.
- **Root cause:** rapid refactors changed behavior while the prose stayed behind.
- **Solution:** fact-check docs as part of the change and review high-risk docs adversarially.
- **Verification:** commit `e8e4785` records the five corrections.
- **Prevention:** update docs with behavior in the same commit; treat “docs only” as code review.
- **Resources:** the `code-review` skill, `git show e8e4785`, `docker-compose.opencode.yml`, `README.md`.
- **Related / supersedes:** none.

## 2026-12-12 - Compose validation is not runtime validation

- **When / trigger:** adding an optional `docker-compose.custom.yml` override.
- **Why it matters:** `docker compose config --quiet` can pass while a bind-mount source is missing or the wrong type, or while an `external` network does not exist on the daemon.
- **What to solve:** validate both the Compose model and the runtime preconditions without printing secrets.
- **Investigation:**
  1. Read the Compose merge rules and tested the override.
  2. Noted that `config --quiet` does not check bind-source existence/type or daemon state.
  3. Observed that a missing bind source is auto-created as a root-owned directory, which breaks a file mount.
  4. Noted that plain `config` can print interpolated credentials; used `--quiet` by default.
- **Root cause:** static model validation and runtime state are different checks.
- **Solution:** use `config --quiet`, verify source paths/types, and `docker network inspect` external networks before `up`.
- **Verification:** documented and exercised in commit `7c75b11`.
- **Prevention:** two-stage validation: model first, runtime second, never dump secrets to validate.
- **Resources:** the `docker-compose-patterns` skill, Compose docs, commit `7c75b11`.
- **Related / supersedes:** the config-rename lesson above.

## 2026-12-12 - Resolve host paths inside the container instead of mirroring host mounts

- **When / trigger:** a host `~/.gitconfig` signing-key path had to resolve inside the container, but mounting `~/.ssh` at the same absolute path required matching host UIDs.
- **Why it matters:** signing silently fails when a path or UID assumption breaks.
- **What to solve:** make the host path resolve to the container's staged copy without uid-dependent mounts.
- **Investigation:**
  1. Read the entrypoint's host-config fallback and the Compose mounts.
  2. Saw that same-path mounts only worked when the host user was UID 1000 or permissions were relaxed.
  3. Replaced it with a symlink from `$HOST_HOME/.ssh` to the in-container `~/.ssh`, and expanded a leading `~/` from the host config.
- **Root cause:** host filesystem identity was assumed inside a different namespace and UID.
- **Solution:** stage the keys in the container, then expose them at the path the host config expects via a symlink.
- **Verification:** git signing worked with host-derived keys; commit `bef4b5c`.
- **Prevention:** inspect paths as the runtime user; avoid mounts whose correctness depends on host UID.
- **Resources:** `git config --list --show-origin`, `ssh-keygen`, OpenSSH docs, commit `bef4b5c`.
- **Related / supersedes:** the key-enumeration lesson below.

## 2026-12-12 - Enumerate the real naming convention when loading keys

- **When / trigger:** keys named `github_ed25519` / `github_signing` were present but never loaded into `ssh-agent`; commit signing failed with “No private key found for public key”.
- **Why it matters:** a silent omission produces a capability gap that only appears later, at signing time.
- **What to solve:** load the standard names and the project's custom `github_*` convention, skipping `.pub` files.
- **Investigation:**
  1. Read `start_ssh_agent`: it looped only over `SSH_HOST_KEYS`.
  2. Listed `~/.ssh-host` and saw the `github_*` private keys.
  3. Added the glob, skipped `*.pub`, checked `-f`, and logged successful loads.
- **Root cause:** an allowlist assumption about key names.
- **Solution:** enumerate both the standard array and `github_*`, with explicit file checks.
- **Verification:** `ssh-add -l` showed the keys; commit `3207a34`.
- **Prevention:** inspect the actual directory before writing a loader; log what was loaded and skipped.
- **Resources:** `ssh-add -l`, OpenSSH docs, commit `3207a34`.
- **Related / supersedes:** the host-path lesson above.

## 2026-12-12 - Do not expose a knob you are not prepared to support

- **When / trigger:** `DIND_PORT_START` / `DIND_PORT_END` existed as environment knobs but had to stay in sync with the DinD sysctl and the forwarded port range.
- **Why it matters:** every knob multiplies config, documentation, validation and compatibility surface; a mismatched pair breaks port publishing.
- **What to solve:** remove unsupported knobs and hardcode the invariant in one place.
- **Investigation:**
  1. Checked `.env.example`, Compose, README and AGENTS references.
  2. Saw the pair was repeated in the port mapping and `net.ipv4.ip_local_port_range`.
  3. Removed the variables and used `31000–31099` consistently.
- **Root cause:** configurability without a concrete use case or validation.
- **Solution:** fixed range in Compose and updated all docs.
- **Verification:** `docker compose config`; live port publishing worked; commit `2696e6a`.
- **Prevention:** add a knob only with an owner, default, validation and documented use case.
- **Resources:** Compose docs, `.env.example`, commit `2696e6a`.
- **Related / supersedes:** none.

## 2026-12-12 - Development stacks should fail visibly

- **When / trigger:** Compose services moved from `restart: unless-stopped` to `restart: no`.
- **Why it matters:** automatic restarts hide crash loops and make the agent chase a moving target instead of reading the first failure.
- **What to solve:** choose a restart policy that matches the environment's intent.
- **Investigation:**
  1. Reviewed the Makefile and Compose services.
  2. Confirmed the stack is normally run in the foreground with `make run`; a failed service should stay failed and visible.
  3. Kept `unless-stopped` as the pattern for production-style deployments, not this dev stack.
- **Root cause:** a production default was copied into a local development stack.
- **Solution:** `restart: no` for the local services.
- **Verification:** `docker compose config`; commit `c875eaa`.
- **Prevention:** state the environment intent in the Compose file and docs.
- **Resources:** Docker restart-policy docs, `docker-compose.opencode.yml`, commit `c875eaa`.
- **Related / supersedes:** none.

**Addendum 2026-12-21 - reversed to `restart: unless-stopped` at the user's request.** Every service in every
Compose stack self-heals again instead of leaving the stack dead. The original concern (hiding crash loops) is
covered by reading the first failure in the logs while the policy retries; note that healthcheck failures still
never trigger a restart in plain Docker - see the I/O-starvation lesson.

## 2026-12-12 - Example configuration is part of the interface

- **When / trigger:** `.env.example` disappeared in a Makefile refactor.
- **Why it matters:** new users and agents lose the only list of expected variables, and the next setup drifts.
- **What to solve:** keep the example file current with every environment change.
- **Investigation:**
  1. `git diff` showed the deletion in the refactor.
  2. Recovered the file from history and compared it with the Compose environment.
- **Root cause:** the refactor focused on the Makefile and missed a documentation artifact.
- **Solution:** restore `.env.example` and treat it as a tracked interface.
- **Verification:** the restored file matches the Compose variables; commit `fe69e48`.
- **Prevention:** during env changes, diff Compose variables against the example file.
- **Resources:** `git log -- .env.example`, `docker compose config`, commit `fe69e48`.
- **Related / supersedes:** the config-rename lesson above.

## 2026-12-12 - Writable temp directories must belong to the runtime user

- **When / trigger:** OpenCode file uploads returned 500 because `/tmp/opencode` was root-owned.
- **Why it matters:** the agent runs as UID 1000 but could not write its own temp files; the symptom looked like an upload bug.
- **What to solve:** create and repair runtime-writable directories for the runtime user.
- **Investigation:**
  1. Checked the directory ownership and the running UID.
  2. Traced OpenCode's temp path to `/tmp/opencode`.
  3. Added `mkdir` + `chown` in the image and an entrypoint repair for existing volumes.
- **Root cause:** the image build created the directory as root.
- **Solution:** own the directory as `opencode` at build and startup.
- **Verification:** the upload probe returned 200; commit `ca18d58`.
- **Prevention:** test writes as the runtime user, not as root.
- **Resources:** `stat -c '%u:%g %n' /tmp/opencode`, the OpenCode upload path, commit `ca18d58`.
- **Related / supersedes:** none.

## 2026-12-12 - Scope documentation by durable boundaries, not by folder count

- **Context:** deciding how to apply “one AGENTS/README/CHANGELOG/LESSON set per subpath” without creating dozens of empty or duplicate documents.
- **When / trigger:** the repository is a single flat scope, but the rule must work for future monorepos and nested services.
- **Why it matters:** docs in every folder become noise and drift; docs only at the root become too large and hide local contracts.
- **What to solve:** define a scope as a durable boundary with distinct behavior, API, data, operations or ownership, and make the root an index.
- **Investigation:**
  1. Read the official AGENTS.md guidance: nested files are for subprojects, and the nearest file wins.
  2. Read the TO DO.md conventions: GFM task lists with nested subtasks are portable and machine-readable.
  3. Compared “every directory” with “meaningful scopes only”; the former duplicates generated/vendor/asset folders and violates the minimal-docs rule.
  4. Chose root index + per-scope detail, with a child index in every parent and a no-weakening rule for safety/security.
- **Root cause:** “each subpath” is a scope rule, not a filesystem rule; conflating the two creates doc sprawl.
- **Solution:** require the four-document set only for meaningful scopes, keep one canonical lesson filename, and record the policy in `AGENTS.md`.
- **Verification:** this repository’s inventory is flat (`find` shows only the root docs), so no nested set is created; the policy is documented and `git diff --check` passes.
- **Prevention:** before creating a scope doc, state the boundary it owns and link it from its parent index; delete it if the boundary disappears.
- **Resources:** https://agents.md/, https://github.com/todomd/todo.md, https://todo.md.org.ai/, the `find-skills` and `docker-compose-patterns` skills, `AGENTS.md`.
- **Related / supersedes:** the documentation-claims lesson above.

## 2026-12-14 - iOS cannot be containerised on Linux; split the kit from the platform

- **When / trigger:** adding an `IOS_KIT` + `docker-compose.ios.yml` for a “full iOS dev environment in the container” on an x86_64 Linux host.
- **Why it matters:** a kit that silently installs Swift-on-Linux while users expect Xcode/Simulator builds wastes days and produces unusable images.
- **What to solve:** be explicit about which half runs where: Linux client tooling in the image, macOS only in a (separate, experimental) VM or on a real Mac.
- **Investigation:**
  1. Read the cloud-environments report: Android fits Docker (+`/dev/kvm`); iOS needs Apple hardware — Xcode/Simulator are macOS-only and the licence allows macOS only on Apple-branded computers (max 2 VMs per Mac).
  2. Verified with swift.org: Swiftly auto-detection fails on Debian 13 (“Unsupported Linux platform”); forcing `--platform ubuntu24.04` downloads a working 6.4.3 toolchain, but `swift` then needs `gpg` + ncurses/curl/xml/sqlite dev libraries present.
  3. Verified SDKMAN identifiers by installing: Temurin pins include the build suffix (`21.0.13.1+2-tem`, `17.0.21.1+2-tem`); the short `21.0.13-tem` does not exist.
  4. Verified dockurr/macos env surface from its `docs/environment.md`: there is no `USERNAME`/`PASSWORD` env (that is dockur/windows); the account is created interactively in the web viewer.
- **Root cause:** “iOS dev kit” conflates cross-platform client tooling (works on Linux) with the Apple toolchain (macOS-only by licence and by binary format).
- **Solution:** `IOS_KIT` installs Swiftly/Linux Swift + Maestro/Appium clients only; `docker-compose.ios.yml` adds an experimental, loopback-only dockurr/macos VM wired as a remote executor (`IOS_MAC_HOST`), with the licence warning in README/AGENTS/compose headers.
- **Verification:** Swiftly forced-platform install downloaded 6.4.3 in a test home; SDKMAN Temurin 21 installed and ran; compose overlays pass `docker compose config --quiet`.
- **Prevention:** any platform kit must state its hard host constraint (KVM, Apple hardware) in the first screen of docs; never let a “full kit” name imply a toolchain the host OS cannot run.
- **Resources:** the provided cloud Docker environments report, https://www.swift.org/install/linux/, https://github.com/dockur/macos/blob/master/docs/environment.md, Apple SLA/Xcode licence, SDKMAN (`sdk list java`).
- **Related / supersedes:** the sibling-container networking lesson above.

## 2026-12-14 - `.env` kit flags do not gate Compose services; profiles do

- **When / trigger:** setting `ANDROID_KIT=0` / `IOS_KIT=0` in `.env` and rerunning the default stack, yet the `android-emulator` and `macos` containers kept running.
- **Why it matters:** users believe disabling a kit in `.env` stops heavyweight sibling services (emulator VM, macOS VM); it does not, and the confusion recurs whenever a build flag shares a name with an opt-in service.
- **What to solve:** make the three switches distinct and self-explanatory — build flags (image contents), Compose profiles (service startup), MCP `disabled` (OpenCode connections).
- **Investigation:**
  1. `.env` already had `ANDROID_KIT=0`/`IOS_KIT=0`; those variables are Dockerfile **build args** only — with no rebuild, and regardless of service definitions, nothing stops.
  2. The overlays hardcoded `ANDROID_KIT=1`/`IOS_KIT=1` in the `opencode` service environment and defined the siblings with no `profiles:`, so loading the overlay always started them.
  3. OpenCode config cannot help: `{env:...}` substitutes only inside strings (not the boolean `disabled`), and `/etc/opencode` system config outranks global/project overrides, so a merged `disabled: true` cannot be flipped per-kit.
  4. Verified with `docker compose config --services`: with `profiles: ["android"]`/`["ios"]` the siblings are absent without `--profile` even when the overlay files are loaded, and present with it.
- **Root cause:** one `.env` name was doing triple duty in people's mental model (build, service, MCP) while Compose only reads it for build/interpolation.
- **Solution:** siblings gated behind `android`/`ios` profiles; Makefile `run-android`/`run-ios` pass `--profile` (including to the Ctrl-C trap-down, via `PROFILE`); hardcoded `*_KIT=1` env removed from overlays; the three kit MCPs merged into the single `opencode.jsonc` as `disabled: true`; the duplicate `opencode.android.jsonc`/`opencode.ios.jsonc` deleted.
- **Verification:** `docker compose config --services`/`--quiet` pass for base/profile/no-profile combos; `make -n run|run-android|run-ios` shows the profile only where intended; merged JSONC parses with all three servers present and disabled.
- **Prevention:** never name a build arg after a service toggle. Optional sibling services get a Compose **profile**, and the stop command must repeat the same profile (`docker compose --profile android … down --remove-orphans`) — a profile-less `down` leaves them orphaned.
- **Resources:** https://docs.docker.com/compose/profiles/, https://opencode.ai/docs/config (variables, precedence), https://opencode.ai/docs/mcp-servers (`disabled`).
- **Related / supersedes:** the iOS kit lesson above.

## 2026-12-14 - A persistent DinD volume makes cold start unbounded; size readiness windows for restore, not for start

- **When / trigger:** default `make run-clean` after the kit/profile fixes — build and `up` succeeded, but `opencode` never started: `dependency docker failed to start … unhealthy`, then the Makefile trap tore the stack (and image) down.
- **Why it matters:** `dind-data` persists every test/project container ever started in DinD, so daemon cold start restores them all (here: madrasati stack + stale-shim cleanup, ~2 min). A healthcheck sized for an empty daemon (`start_period 30s`, `10×10s`) fails deterministically once the volume is populated.
- **What to solve:** readiness gates must cover worst-case restore of the persisted volume, and the entrypoint's internal wait must not be shorter than the Compose gate behind it.
- **Investigation:**
  1. Build log proved kits off and no sibling services created — the failure was purely DinD health: restore of ~12 persisted containers, 3× "error unmounting container", shim-cleanup `DeadlineExceeded`.
  2. The three unmount failures self-healed: on next start those containers (madrasati db/proxy/api) came up healthy; `docker ps -a` inside DinD showed **zero** `dead` containers, so pruning had nothing to do.
  3. Widened `docker` healthcheck to `start_period 90s` / `retries 30` and entrypoint `DIND_WAIT_SECONDS` 60 → 180; cold start then went Healthy and `opencode` started.
  4. Side finding: `N8N_ENCRYPTION_KEY`/`SEARXNG_SECRET` warnings meant both were absent from `.env`; n8n had been running on the generated key persisted in its `n8n-data` volume config. Pinned that exact value (no rotation) and generated a fresh SearXNG secret.
- **Root cause:** treating DinD like a stateless service while its state volume accumulates containers; readiness budgets were set for first-ever boot.
- **Solution:** size healthcheck/start-period and in-entrypoint waits for full-volume restore; keep live project stacks in DinD (restore cost accepted), prune only `dead` containers.
- **Verification:** cold `up -d` reached DinD Healthy, opencode Healthy, entrypoint logged DinD+gateway ready and `ANDROID_KIT=0 IOS_KIT=0`; `opencode mcp list` showed the three mobile MCPs disabled.
- **Prevention:** when a daemon's data volume persists, budget readiness for restore-all, and audit `docker ps -a` in DinD periodically; never rotate `N8N_ENCRYPTION_KEY` casually — pin the volume's existing key into `.env` instead.
- **Resources:** `docker-compose.opencode.yml` (`docker` healthcheck), `entrypoint.sh` (`DIND_WAIT_SECONDS`, `wait_for_dependencies`), `docker-compose.n8n.yml` (`n8n-data` volume).
- **Related / supersedes:** the `.env` kit-flags lesson above.

**Addendum 2026-12-15 — the recurrence was a subnet collision, not the probe.** The next cold start passed the (widened) Compose healthcheck — DinD Healthy — yet the entrypoint's `docker info` probe timed out for 180s, and a warm restart failed identically, ruling out load. Root cause: host `docker-net` had been reallocated `172.18.0.0/16`, identical to DinD-internal `iradable-net`. Inside DinD's netns, the nested dockerd's raw-table anti-spoof rule `ip daddr 172.18.0.2 iifname != "br-54edf612986b" drop` (557 packets) matched the host-assigned DinD IP, blackholing all TCP to `:2375` while ARP and gateway pings still worked. Diagnosis path: host bridge/FDB correct → host nft FORWARD counters 0 for the bridge → read DinD's own nft ruleset via privileged `nsenter -t <dind-pid> -n nft list ruleset`. Fix: pin both Compose networks outside the `172.16.0.0/12` default pool (`10.200.0.0/16`, `10.201.0.0/16`); entrypoint probe switched to cheap `GET /_ping` with the last error logged (probe output had been discarded, slowing diagnosis). Verified over two cold down/up cycles. Prevention: treat address pools as a shared namespace across the DinD boundary — pin host subnets outside the nested default pool, and when container↔container traffic dies while ARP/gateway work, suspect same-subnet raw drops in the *receiving* netns before blaming probes or load.

## 2026-12-21 - A plugin name is not a plugin: check the runtime's API generation and the package's existence

- **When / trigger:** `opencode.jsonc` listed `opencode-sticky-retry` and `opencode-auto-retry`. On this OpenCode v2.6.5 runtime the first cannot load and the second does not exist as a bare npm package.
- **Why it matters:** A configured-but-unloadable plugin is silent until the log shows it, and a non-existent package fails install in the background. Either way the resilience the config promises is missing while the config looks correct.
- **What to solve:** Before configuring a plugin, verify that the package exists under that exact name and that its implementation targets the installed OpenCode generation.
- **Investigation:**
  1. `opencode --version` → v2.6.5; the V2 plugin API is `@opencode/plugin` with `Plugin.define`, while V1 used `@opencode-ai/plugin` and a function-style default export.
  2. Registry lookup: `opencode-sticky-retry@0.3.0` exists but its peer dep is `@opencode-ai/plugin` and its default export is a bare `async (ctx, options) => {}`; `opencode-auto-retry` is a 404, only `@misakacloud/opencode-auto-retry` exists.
  3. The official migration doc states it explicitly: "V1 plugin implementations do not run in V2."
  4. Alternatives were checked the same way: `opencode-retry-forever` and `opencode-auto-fallback` are also `@opencode-ai/plugin` (V1), while `Xda1Dan/opencode-provider-retry`, `E-Neo/opencode-auto-retry` and `@max10240/opencode-plugin-retry` depend on `@opencode/plugin` (V2).
- **Root cause:** Plugin names were taken at face value: "opencode-retry" sounds generation-neutral, and an unqualified name was assumed to be an npm package.
- **Solution:** Replaced sticky-retry with the V2 `opencode-provider-retry` (pinned commit), pinned `@misakacloud/opencode-auto-retry@0.1.3`, and put its rules in the global `auto-retry.jsonc`. Both sources scanned clean with safe-anything before configuration.
- **Verification:** Package tarballs inspected for export shape and peer deps; `opencode debug config` parses the edited config; safe-anything exit 0 on both plugin sources.
- **Prevention:** For any plugin config entry, check `npm view <name>` (does it exist?) and the peer dependency (`@opencode/plugin` = V2, `@opencode-ai/plugin` = V1) before writing it.
- **Resources:** https://opencode.ai/docs/build/plugins/migrate-v1, https://opencode.ai/docs/plugins, npm registry metadata for the named packages.
- **Related / supersedes:** the TLA-ts skill-source scan lesson (third-party agent content is scanned before install).

## 2026-12-21 - A plugin name is not a plugin: check the runtime's API generation and the package's existence

- **When / trigger:** `opencode.jsonc` listed `opencode-sticky-retry` and `opencode-auto-retry`. On this OpenCode v2.6.5 runtime the first cannot load and the second does not exist as a bare npm package.
- **Why it matters:** A configured-but-unloadable plugin is silent until the log shows it, and a non-existent package fails install in the background. Either way the resilience the config promises is missing while the config looks correct.
- **What to solve:** Before configuring a plugin, verify that the package exists under that exact name and that its implementation targets the installed OpenCode generation.
- **Investigation:**
  1. `opencode --version` → v2.6.5; the V2 plugin API is `@opencode/plugin` with `Plugin.define`, while V1 used `@opencode-ai/plugin` and a function-style default export.
  2. Registry lookup: `opencode-sticky-retry@0.3.0` exists but its peer dep is `@opencode-ai/plugin` and its default export is a bare `async (ctx, options) => {}`; `opencode-auto-retry` is a 404, only `@misakacloud/opencode-auto-retry` exists.
  3. The official migration doc states it explicitly: "V1 plugin implementations do not run in V2."
  4. Alternatives were checked the same way: `opencode-retry-forever` and `opencode-auto-fallback` are also `@opencode-ai/plugin` (V1), while `Xda1Dan/opencode-provider-retry`, `E-Neo/opencode-auto-retry` and `@max10240/opencode-plugin-retry` depend on `@opencode/plugin` (V2).
- **Root cause:** Plugin names were taken at face value: "opencode-retry" sounds generation-neutral, and an unqualified name was assumed to be an npm package.
- **Solution:** Replaced sticky-retry with the V2 `opencode-provider-retry` (pinned commit), pinned `@misakacloud/opencode-auto-retry@0.1.3`, and put its rules in the global `auto-retry.jsonc`. Both sources scanned clean with safe-anything before configuration.
- **Verification:** Package tarballs inspected for export shape and peer deps; `opencode debug config` parses the edited config; safe-anything exit 0 on both plugin sources.
- **Prevention:** For any plugin config entry, check `npm view <name>` (does it exist?) and the peer dependency (`@opencode/plugin` = V2, `@opencode-ai/plugin` = V1) before writing it.
- **Resources:** https://opencode.ai/docs/build/plugins/migrate-v1, https://opencode.ai/docs/plugins, npm registry metadata for the named packages.
- **Related / supersedes:** the TLA-ts skill-source scan lesson (third-party agent content is scanned before install).

## 2026-12-21 - An unhealthy container is not a failed container: check I/O starvation first

- **When / trigger:** `opencode-docker-opencode-1` stayed `Up` but `unhealthy` (`FailingStreak=9`, health log `Health check exceeded timeout (5s)`), and `/api/info` was unreachable from the host and from a manual `docker exec` curl that hung for over 30s.
- **Why it matters:** It reads as "the server failed many times and never restarts", but a restart would not help: the server process was alive, only starved. Restart loops would hide the real cause and add load.
- **What to solve:** Distinguish a dead process from a live but starved one before touching restart policy or the app.
- **Investigation:**
  1. `docker inspect` -> `RestartCount=0`, `OOMKilled=false`, no die events for 3h; the only events were healthcheck execs timing out every ~35s.
  2. `docker top` -> the `opencode` process was in state `D` with wchan `balance_dirty_pages` (the kernel throttling dirty-page writeback).
  3. `cat /proc/pressure/io` -> `full avg10=98` (the whole host was I/O-starved); btrfs flush kworkers and `btrfs-transaction` were in `D` too.
  4. Top writers: baloo_file 10.6GB, a video render, `cargo test`/rustc, the opencode-pty daemon, MCP npm children, plus the container itself. Docker's data-root and all volumes live on `/mnt/hdd` = a spinning WD10EZEX HDD (btrfs, `ROTA=1`).
  5. Later the same exec returned `http=401` / `root=200`: the server had been correct all along.
- **Root cause:** Host-wide disk I/O saturation from many concurrent heavy writers on an HDD-backed Docker data-root; the server was blocked in dirty-page throttling, not crashed.
- **Solution:** Healthcheck relaxed to `--interval=60s --timeout=30s --start-period=120s`; `restart: unless-stopped` for crash recovery (health failures still never restart); baloo indexing suspended; disk-heavy jobs must not run concurrently.
- **Verification:** `docker inspect` shows the new healthcheck and restart policy; `docker compose config -q` passes; the server answers 401/200 once scheduled.
- **Prevention:** Before blaming an app for "unhealthy", read the process state (`D` vs `S`) and `/proc/pressure/io`; treat disk-heavy jobs as a shared lease like CPU-heavy benchmarks; keep Docker's data-root off the HDD.
- **Resources:** `/proc/pressure/io`, `/proc/<pid>/wchan`, `docker inspect` health log, `docker top`, `lsblk -d -o NAME,ROTA`.
- **Related / supersedes:** supersedes the restart-policy part of the 2026-12-12 lesson (addendum there).
