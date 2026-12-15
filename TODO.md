# TODO

Active work plan. Keep it current; shipped history goes to `CHANGELOG.md`.

## T-001: Research and verify upstream installs

Verify mise, SDKMAN, Android cmdline-tools, Maestro, Appium, mobile-mcp, Swiftly and dockurr/macos
install methods, URLs and versions; preview candidate skills before installing any.

- [x] Verify mise + SDKMAN install and JVM candidate identifiers
- [x] Verify Android cmdline-tools URL and sdkmanager package names
- [x] Verify Maestro CLI, Appium and mobile MCP package names
- [x] Verify Swiftly install and dockurr/macos compose requirements
- [x] Preview Android/iOS skills; install only vetted ones

## T-002: Add kit build args to Dockerfile and Compose

Add `WEB_KIT` (default 1), `ANDROID_KIT` (default 0) and `IOS_KIT` (default 0) as build args.
Default build must behave exactly like today (Chromium included, nothing else downloaded).

- [x] Guard the Chromium install behind `WEB_KIT`
- [x] Add mise + SDKMAN + Java/Kotlin/Gradle/Maven layer behind `ANDROID_KIT`
- [x] Add Android SDK (cmdline-tools, licenses, platform-tools, platforms, build-tools, emulator) behind `ANDROID_KIT`
- [x] Add scrcpy, Maestro, Appium helpers behind `ANDROID_KIT`
- [x] Add Swiftly + Swift and iOS client helpers behind `IOS_KIT`
- [x] Thread kit args through `docker-compose.opencode.yml` build args and runtime env
- [x] Document kit vars in `.env.example`

## T-003: Add docker-compose.android.yml

Sibling `budtmo/docker-android` emulator service with `/dev/kvm`, loopback-only ports,
healthcheck and `android-emulator:5555` reachability from `opencode`.

- [x] Write the overlay (service, devices, ports, env, volumes, mem limits)
- [x] Gate `android-emulator` behind the `android` Compose profile (never starts from `.env` alone)
- [x] Validate with `docker compose config --quiet`

## T-004: Add docker-compose.ios.yml (experimental macOS-in-Docker)

`dockurr/macos` service plus Linux remote-executor wiring. Labelled experimental:
Apple licence restricts macOS/Xcode to Apple hardware; Simulator may not boot on this host.

- [x] Write the overlay (macos service, KVM/tun devices, loopback ports, volumes)
- [x] Gate `macos` behind the `ios` Compose profile (never starts from `.env` alone)
- [x] Add `scripts/ios-bootstrap.sh` for SSH-side Mac setup
- [x] Validate with `docker compose config --quiet`

## T-005: Wire mobile MCPs into OpenCode

Maestro MCP, mobile-mcp and Appium MCP live in the single `opencode.jsonc`, disabled by default.

- [x] Add kit entries (`disabled: true`) to base `opencode.jsonc`
- [x] Merge the former `opencode.android.jsonc`/`opencode.ios.jsonc` (byte-identical copies) into
  `opencode.jsonc` and delete them; overlays no longer mount a kit config
- [x] Mount nothing kit-specific from the compose overlays (base mount serves the merged config)

## T-006: Makefile targets

`run-android`, `run-ios`, `build-android`, `build-ios` following the existing per-stack
target-specific `COMPOSE` pattern.

## T-007: Entrypoint kit activation

Source mise/SDKMAN/Swiftly init only when the kit binaries exist; export kit env for
non-interactive agent shells; warn (do not fail) when KVM is absent for Android.

## T-008: Documentation sync

- [x] `README.md`: kits, overlays, KVM preflight, iOS licence/capability warnings
- [x] `AGENTS.md`: kit rules, emulator/MCP usage, ios experiment boundaries
- [x] `CHANGELOG.md`: Unreleased entries
- [x] `LESSON.md`: lesson on the iOS-in-Docker constraint

## T-009: Verify builds and runtime

- [x] Baseline build (defaults, kits 0) succeeds with no Android/iOS downloads (verified in build log)
- [ ] `ANDROID_KIT=1` build succeeds; smoke `java/kotlin/gradle/sdkmanager/adb --version`
- [ ] `IOS_KIT=1` build succeeds; smoke `swiftly list`, `swift --version`
- [x] `docker compose config --quiet` passes for base, android and ios combos
- [x] Siblings absent without `--profile`, present with it (`config --services`); `make -n` shows
  profile propagated to `up` and the Ctrl-C trap-down
- [x] `opencode mcp list` in the running stack shows maestro/mobile-mcp/appium-mcp disabled
- [x] DinD cold start healthy with widened healthcheck; zero dead DinD containers to prune (madrasati kept)
- [x] Dec 15 recurrence root-caused (DinD-internal subnet collision blackholing TCP); networks pinned to
  `10.200/10.201`, entrypoint probe switched to `/_ping`; two cold down/up cycles verified
- [ ] `shellcheck entrypoint.sh` and `git diff --check` pass

## T-010: Commit and push per phase

Commit after each phase (Dockerfile kits, android overlay, ios overlay, MCPs/docs) and
push `main` when gates pass.
