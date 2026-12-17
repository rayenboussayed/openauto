ARG NODE_TAG=slim
ARG DOCKER_CLI_TAG=29-cli
FROM docker:${DOCKER_CLI_TAG} AS docker-cli

FROM platformatic/node-caged:${NODE_TAG}

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ARG DEBIAN_FRONTEND=noninteractive
ARG PACKAGES="bash-completion less nano vim-tiny jq yq ripgrep fd-find tree file zip unzip bzip2 ffmpeg \
  procps htop lsof iputils-ping bind9-dnsutils netcat-openbsd sqlite3 make gh"
ARG NPM_PACKAGES= PIP_PACKAGES=
ARG SKILLS_REF=main
# Optional dev kits. Defaults keep the fast base build: web (Chromium) on, mobile kits off.
# Enable with e.g. ANDROID_KIT=1 IOS_KIT=1 in .env (see .env.example).
ARG WEB_KIT=1 ANDROID_KIT=0 IOS_KIT=0
# Pinned installers: every remote install below verifies a checksum instead of
# piping a downloaded script into a shell. Refresh a pin only together with the
# version it belongs to:
#   SDKMAN:     curl -fsSL https://github.com/sdkman/sdkman-cli/releases/download/<ver>/sdkman-cli-<ver>.zip | sha256sum
#   Maestro:    curl -fsSL https://get.maestro.mobile.dev | sha256sum
ARG MISE_VERSION=2026.12.7
ARG SDKMAN_VERSION=5.24.1 \
    SDKMAN_ZIP_SHA256=4f81e288a7fa11708546253a8f551a4612b4444816360e7494831b7d370ac18c \
    MAESTRO_INSTALL_SHA256=40115b628eb491f29d02275bc7e3db5334024ba4fdff7210a334fd3cf4a8f306
ARG JAVA_VERSION=21.0.13.1+2-tem JAVA17_VERSION=17.0.21.1+2-tem ANDROID_API=36 ANDROID_BUILD_TOOLS=36.0.0 \
    ANDROID_ABI=x86_64 ANDROID_SYSTEM_IMAGE=google_apis ANDROID_NDK=
ARG ANDROID_CMDLINE_TOOLS_URL=https://dl.google.com/android/repository/commandlinetools-linux-14742923_latest.zip
ARG SWIFT_VERSION=latest IOS_WITH_FLUTTER=0 FLUTTER_VERSION=stable
ARG SCRCPY_VERSION=v5.1

RUN apt-get update && apt-get install -y --no-install-recommends \
      curl git git-lfs openssh-client socat tini util-linux \
      python3 python3-pip python3-dev python3-venv python-is-python3 ${PACKAGES} \
      ca-certificates pkg-config build-essential \
      yasm nasm ffmpeg libx264-dev libx265-dev libopus-dev libclang-dev clang ninja-build libvpx-dev libasound2-dev \
  && if [ "${WEB_KIT}" = "1" ]; then \
       apt-get install -y --no-install-recommends \
         chromium chromium-common chromium-driver chromium-sandbox chromium-shell chromium-headless-shell chromium-l10n \
         fonts-liberation libgl1-mesa-dri \
       && chromium --version && chromedriver --version; \
     else echo "WEB_KIT=0: skipping Chromium suite"; fi \
  && rm -rf /var/lib/apt/lists/* \
  && git lfs install --system --skip-repo \
  && ln -s /usr/bin/fdfind /usr/local/bin/fd

ENV RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PATH=/usr/local/cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
RUN curl --proto '=https' --tlsv1.2 -fsSL https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu/rustup-init -o /tmp/rustup-init \
  && curl --proto '=https' --tlsv1.2 -fsSL https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu/rustup-init.sha256 -o /tmp/rustup-init.sha256 \
  && cd /tmp && sha256sum -c rustup-init.sha256 \
  && chmod +x rustup-init && ./rustup-init -y --no-modify-path --profile minimal --component rustfmt,clippy \
  && rm -f /tmp/rustup-init /tmp/rustup-init.sha256 \
  && rm -rf "${RUSTUP_HOME}/toolchains/stable-*/share/doc"

RUN cargo install --locked cargo-fframes \
  && command -v cargo-fframes

RUN npm i -g npm@latest \
  && npm install -g --dangerously-allow-all-scripts "@opencode/cli@latest" "@el4cteo/fast-anything@latest" "@opencode/browse@latest" ${NPM_PACKAGES} \
  && rm -rf "$(npm root -g)/@opencode/cli/node_modules" \
  && python3 -m pip install --break-system-packages --no-cache-dir --upgrade --ignore-installed pip \
  && if [ -n "${PIP_PACKAGES}" ]; then pip install --break-system-packages --no-cache-dir ${PIP_PACKAGES}; fi \
  && npm cache clean --force \
  && fast-anything --version \
  && fast-anything doctor \
  && browse --version \
  && command -v cargo-fframes

RUN mkdir -p /opt/opencode-base-skills/find-skills /opt/opencode-base-skills/fframes-video/references \
  && curl -fsSL --retry 3 \
       "https://raw.githubusercontent.com/vercel-labs/skills/${SKILLS_REF}/skills/find-skills/SKILL.md" \
       -o /opt/opencode-base-skills/find-skills/SKILL.md \
  && for f in SKILL.md; do \
       curl -fsSL --retry 3 "https://raw.githubusercontent.com/dmtrKovalenko/fframes/main/skills/fframes-video/$f" -o "/opt/opencode-base-skills/fframes-video/$f"; \
     done \
  && for f in 3d.md api.md audio.md captions.md design.md; do \
       curl -fsSL --retry 3 "https://raw.githubusercontent.com/dmtrKovalenko/fframes/main/skills/fframes-video/references/$f" -o "/opt/opencode-base-skills/fframes-video/references/$f"; \
     done \
  && chmod -R a+rX /opt/opencode-base-skills \
  && useradd -m -u 1000 -U -s /bin/bash opencode \
  && mkdir -p /home/opencode/{.ssh,.config/opencode/skills,.local/share/opencode,.local/bin,.cache,workspace} \
  && chmod 700 /home/opencode/.ssh \
  && mkdir -p /etc/opencode && chmod 755 /etc/opencode \
  && chown -R opencode:opencode /home/opencode "${RUSTUP_HOME}" "${CARGO_HOME}" \
  && mkdir -p /tmp/opencode && chown opencode:opencode /tmp/opencode \
  && for t in cargo rustc rustup rustfmt cargo-fmt cargo-clippy clippy-driver; do ln -sf "${CARGO_HOME}/bin/$t" /usr/local/bin/$t; done

# --- Optional dev kits -------------------------------------------------------
# KIT=default-off layers are single guarded RUNs: with the kit off they cost one
# echo and no downloads. Order (web/mise -> android -> ios) keeps the cache of
# earlier layers when a later kit is enabled. Per-user managers (SDKMAN,
# Swiftly, Maestro) install into the opencode home; the final ENV PATH points
# at their bin dirs so non-interactive agent shells find the tools.

# mise: polyglot version manager, present whenever any kit is on. No tools are
# pre-pinned; activate per shell with `eval "$(mise activate bash)"` (wired
# into .bashrc below) and pin versions per project with `mise use`.
RUN if [ "${WEB_KIT}" = "1" ] || [ "${ANDROID_KIT}" = "1" ] || [ "${IOS_KIT}" = "1" ]; then \
      ver="${MISE_VERSION:-2026.12.7}"; \
      curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 "https://github.com/jdx/mise/releases/download/v${ver}/mise-v${ver}-linux-x64.tar.gz" -o "/tmp/mise-v${ver}-linux-x64.tar.gz" \
      && curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 "https://github.com/jdx/mise/releases/download/v${ver}/SHASUMS256.txt" -o /tmp/mise-SHASUMS256.txt \
      && (cd /tmp && grep "mise-v${ver}-linux-x64.tar.gz$" mise-SHASUMS256.txt | sha256sum -c -) \
      && tar -xzf "/tmp/mise-v${ver}-linux-x64.tar.gz" -C /tmp \
      && install -m 0755 /tmp/mise/bin/mise /usr/local/bin/mise \
      && rm -rf /tmp/mise "/tmp/mise-v${ver}-linux-x64.tar.gz" /tmp/mise-SHASUMS256.txt \
      && mise --version \
      && { grep -qxF 'eval "$(mise activate bash)"' /home/opencode/.bashrc 2>/dev/null \
           || echo 'eval "$(mise activate bash)"' >> /home/opencode/.bashrc; }; \
    else echo "all kits off: skipping mise"; fi

# ANDROID_KIT: SDKMAN (Java/Kotlin/Gradle/Maven) + Android SDK + scrcpy/Maestro/Appium.
# The emulator itself runs as a sibling service (docker-compose.android.yml);
# this layer is the build toolchain only. ANDROID_NDK=<version> (e.g. 27.0.12077973)
# additionally installs that NDK; empty (default) skips the multi-GB download.
RUN if [ "${ANDROID_KIT}" != "1" ]; then echo "ANDROID_KIT=0: skipping Android kit"; \
    else \
      curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 \
        "https://github.com/Genymobile/scrcpy/releases/download/${SCRCPY_VERSION}/scrcpy-linux-x86_64-${SCRCPY_VERSION}.tar.gz" \
        -o /tmp/scrcpy.tar.gz \
      && mkdir -p /opt/scrcpy && tar -xzf /tmp/scrcpy.tar.gz -C /opt/scrcpy --strip-components=1 \
      && ln -sf /opt/scrcpy/scrcpy /usr/local/bin/scrcpy \
      && (scrcpy --version || echo "WARNING: scrcpy runtime libs unavailable in this image; adb/noVNC still work") \
      && rm -f /tmp/scrcpy.tar.gz \
      && runuser -u opencode -- env HOME=/home/opencode JAVA_VERSION="${JAVA_VERSION}" JAVA17_VERSION="${JAVA17_VERSION}" \
           SDKMAN_VERSION="${SDKMAN_VERSION}" SDKMAN_ZIP_SHA256="${SDKMAN_ZIP_SHA256}" bash -c ' \
           set -e \
           && mkdir -p "$HOME/.sdkman"/{var,tmp,etc,archives,candidates,ext} \
           && echo "linuxx64" > "$HOME/.sdkman/var/platform" \
           && touch "$HOME/.sdkman/var/candidates" "$HOME/.sdkman/var/delay_upgrade" \
           && curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 \
                "https://github.com/sdkman/sdkman-cli/releases/download/${SDKMAN_VERSION}/sdkman-cli-${SDKMAN_VERSION}.zip" \
                -o /tmp/sdkman.zip \
           && echo "${SDKMAN_ZIP_SHA256}  /tmp/sdkman.zip" | sha256sum -c - \
           && unzip -qo /tmp/sdkman.zip -d /tmp/sdkman-extract \
           && cp -r /tmp/sdkman-extract/sdkman-*/. "$HOME/.sdkman/" \
           && rm -rf /tmp/sdkman.zip /tmp/sdkman-extract \
           && { source "$HOME/.sdkman/bin/sdkman-init.sh" || true; } \
           && sdk update \
           && source "$HOME/.sdkman/bin/sdkman-init.sh" \
           && sdk install java "$JAVA_VERSION" && sdk default java "$JAVA_VERSION" \
           && sdk install java "$JAVA17_VERSION" \
           && sdk install kotlin && sdk install gradle && sdk install maven'; \
    fi

RUN if [ "${ANDROID_KIT}" != "1" ]; then echo "ANDROID_KIT=0: skipping Android SDK"; \
    else \
      env JAVA_HOME=/home/opencode/.sdkman/candidates/java/current \
              ANDROID_API="${ANDROID_API}" ANDROID_BUILD_TOOLS="${ANDROID_BUILD_TOOLS}" \
              ANDROID_ABI="${ANDROID_ABI}" ANDROID_SYSTEM_IMAGE="${ANDROID_SYSTEM_IMAGE}" \
              ANDROID_NDK="${ANDROID_NDK}" ANDROID_CMDLINE_TOOLS_URL="${ANDROID_CMDLINE_TOOLS_URL}" \
         bash -c ' \
           set -e \
           && mkdir -p /opt/android-sdk/cmdline-tools/latest /opt/android-sdk/licenses \
           && curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 "$ANDROID_CMDLINE_TOOLS_URL" -o /tmp/cmdtools.zip \
           && unzip -qo /tmp/cmdtools.zip -d /tmp/cmdtools-extract \
           && cp -r /tmp/cmdtools-extract/cmdline-tools/* /opt/android-sdk/cmdline-tools/latest/ \
           ; yes | /opt/android-sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root=/opt/android-sdk --licenses >/dev/null 2>&1 || true; \
           /opt/android-sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root=/opt/android-sdk \
             "platform-tools" "platforms;android-${ANDROID_API}" "build-tools;${ANDROID_BUILD_TOOLS}" \
             "emulator" "system-images;android-${ANDROID_API};${ANDROID_SYSTEM_IMAGE};${ANDROID_ABI}" \
             "cmdline-tools;latest" "cmake;3.22.1" \
           && if [ -n "${ANDROID_NDK}" ]; then /opt/android-sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root=/opt/android-sdk "ndk;${ANDROID_NDK}"; fi \
           && rm -rf /tmp/cmdtools.zip /tmp/cmdtools-extract' \
      && chown -R opencode:opencode /opt/android-sdk; \
    fi

RUN if [ "${ANDROID_KIT}" != "1" ]; then echo "ANDROID_KIT=0: skipping Maestro/Appium"; \
    else \
      runuser -u opencode -- env HOME=/home/opencode JAVA_VERSION="${JAVA_VERSION}" bash -c ' \
           set -e && source "$HOME/.sdkman/bin/sdkman-init.sh" && sdk default java "$JAVA_VERSION"' \
      && runuser -u opencode -- env HOME=/home/opencode PATH="/home/opencode/.sdkman/candidates/java/current/bin:${PATH}" \
           MAESTRO_INSTALL_SHA256="${MAESTRO_INSTALL_SHA256}" bash -c ' \
           set -e \
           && curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 "https://get.maestro.mobile.dev" -o /tmp/maestro-install.sh \
           && echo "${MAESTRO_INSTALL_SHA256}  /tmp/maestro-install.sh" | sha256sum -c - \
           && bash /tmp/maestro-install.sh \
           && rm -f /tmp/maestro-install.sh' \
      && runuser -u opencode -- env HOME=/home/opencode NPM_CONFIG_PREFIX=/home/opencode/.local PATH="/home/opencode/.local/bin:${PATH}" bash -c ' \
           set -e && npm install -g appium && appium driver install uiautomator2' \
      && runuser -u opencode -- env HOME=/home/opencode JAVA_HOME=/home/opencode/.sdkman/candidates/java/current \
           PATH="/home/opencode/.sdkman/candidates/java/current/bin:/home/opencode/.sdkman/candidates/kotlin/current/bin:/home/opencode/.sdkman/candidates/gradle/current/bin:/opt/android-sdk/platform-tools:/opt/android-sdk/cmdline-tools/latest/bin:/home/opencode/.maestro/bin:/home/opencode/.local/bin:${PATH}" \
         bash -c 'set -e; java -version; gradle --version | head -3; adb version; sdkmanager --version; maestro --version; appium --version'; \
    fi

# IOS_KIT: Swiftly (Swift version manager) + Linux Swift toolchain + iOS client
# helpers. This is the remote-executor half only: swift.org toolchains build
# Linux Swift packages, NOT iOS apps (no UIKit/Simulator/signing without macOS;
# see docker-compose.ios.yml, experimental). Swiftly has no Debian platform, so
# the Ubuntu 24.04 toolchain is forced; its glibc floor is below Debian 13's.
RUN if [ "${IOS_KIT}" != "1" ]; then echo "IOS_KIT=0: skipping iOS kit"; \
    else \
      apt-get update && apt-get install -y --no-install-recommends \
        gnupg libncurses-dev libcurl4-openssl-dev libxml2-dev libsqlite3-dev uuid-dev \
        libz-dev libedit-dev rsync libimobiledevice-utils \
      && rm -rf /var/lib/apt/lists/* \
      && curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 "https://download.swift.org/swiftly/linux/swiftly-1.1.2-$(uname -m).tar.gz" -o /tmp/swiftly.tar.gz \
      && tar -xzf /tmp/swiftly.tar.gz -C /tmp \
      && runuser -u opencode -- env HOME=/home/opencode SWIFT_VERSION="${SWIFT_VERSION}" bash -c ' \
           set -e \
           && /tmp/swiftly init --platform ubuntu24.04 --assume-yes --quiet-shell-followup \
           && source "$HOME/.local/share/swiftly/env.sh" \
           && swiftly install "$SWIFT_VERSION" && swiftly list' \
      && { grep -qxF '. "$HOME/.local/share/swiftly/env.sh"' /home/opencode/.bashrc 2>/dev/null \
           || echo '. "$HOME/.local/share/swiftly/env.sh"' >> /home/opencode/.bashrc; } \
      && rm -f /tmp/swiftly.tar.gz /tmp/swiftly /tmp/LICENSE.txt \
      && if [ "${IOS_WITH_FLUTTER}" = "1" ]; then \
           git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git /opt/flutter \
           && chown -R opencode:opencode /opt/flutter && /opt/flutter/bin/flutter --version; \
         else echo "IOS_WITH_FLUTTER=0: skipping Flutter SDK"; fi \
      && runuser -u opencode -- env HOME=/home/opencode bash -c 'source "$HOME/.local/share/swiftly/env.sh"; swift --version'; \
    fi

COPY --chmod=0644 ssh_known_hosts /etc/ssh/ssh_known_hosts
COPY --chmod=0644 ssh_config /etc/ssh/ssh_config.d/50-opencode.conf
COPY --chmod=0644 AGENTS.md opencode.jsonc /etc/opencode/
RUN test -s /etc/opencode/AGENTS.md && test -s /etc/opencode/opencode.jsonc
COPY --chmod=0755 entrypoint.sh /usr/local/bin/opencode-entrypoint.sh
COPY --from=docker-cli --chmod=0755 /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker-cli --chmod=0755 /usr/local/libexec/docker/cli-plugins/ /usr/local/libexec/docker/cli-plugins/

ENV LANG=C.UTF-8 \
    OPENCODE_DISABLE_AUTOUPDATE=1 \
    NPM_CONFIG_PREFIX=/home/opencode/.local \
    NPM_CONFIG_DANGEROUSLY_ALLOW_ALL_SCRIPTS=true \
    PIP_BREAK_SYSTEM_PACKAGES=1 \
    JAVA_HOME=/home/opencode/.sdkman/candidates/java/current \
    ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    GRADLE_USER_HOME=/home/opencode/.gradle \
    PATH=/usr/local/cargo/bin:/home/opencode/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/home/opencode/.sdkman/candidates/java/current/bin:/home/opencode/.sdkman/candidates/kotlin/current/bin:/home/opencode/.sdkman/candidates/gradle/current/bin:/home/opencode/.sdkman/candidates/maven/current/bin:/opt/android-sdk/platform-tools:/opt/android-sdk/cmdline-tools/latest/bin:/home/opencode/.maestro/bin:/home/opencode/.local/share/swiftly/bin:/opt/flutter/bin

WORKDIR /home/opencode/workspace
EXPOSE 4000
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s \
  CMD curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:4000/api/info | grep -qE "^(200|401)$"
ENTRYPOINT ["/usr/bin/tini", "-g", "--", "/usr/local/bin/opencode-entrypoint.sh"]
CMD ["opencode", "serve", "--hostname", "0.0.0.0", "--port", "4000"]
