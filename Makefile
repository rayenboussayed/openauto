DOCKER := docker
BUILD_FLAGS ?=
# BUILD_FLAGS ?= --pull --no-cache

COMPOSE_HEALTH    := -f docker-compose.health.yml
COMPOSE_OPENCODE  := -f docker-compose.opencode.yml
COMPOSE_N8N       := -f docker-compose.n8n.yml
COMPOSE_ANDROID   := $(COMPOSE_OPENCODE) -f docker-compose.android.yml
COMPOSE_IOS       := $(COMPOSE_OPENCODE) -f docker-compose.ios.yml
COMPOSE_ALL       := $(COMPOSE_OPENCODE) $(COMPOSE_N8N) $(COMPOSE_HEALTH)
COMPOSE           ?= $(COMPOSE_ALL)
# Compose profile for the kit sibling services (android-emulator/macos);
# empty by default so plain `make run` never starts them.
PROFILE           ?=

# Optional gitignored local overrides, applied last (win over core); `CUSTOM_COMPOSE=` disables
CUSTOM_COMPOSE := $(wildcard docker-compose.custom.yml)

# Recursive (=) so target-specific COMPOSE/PROFILE values are picked up
DC = $(DOCKER) compose $(PROFILE) $(COMPOSE) $(addprefix -f ,$(CUSTOM_COMPOSE))
UP = @trap : INT TERM; $(DC) up; $(MAKE) --no-print-directory $(1) COMPOSE="$(COMPOSE)" PROFILE="$(PROFILE)" CUSTOM_COMPOSE="$(CUSTOM_COMPOSE)"

.DEFAULT_GOAL := run
.PHONY: run run-clean run-opencode run-opencode-clean run-n8n run-n8n-clean run-android run-android-clean run-ios run-ios-clean build-android build-ios pull build down clean

# Per-stack compose selection (also applies to prerequisites like `pull` and `build`)
run-opencode run-opencode-clean: COMPOSE := $(COMPOSE_OPENCODE) $(COMPOSE_HEALTH)
run-n8n run-n8n-clean:           COMPOSE := $(COMPOSE_N8N) $(COMPOSE_HEALTH)
run-android run-android-clean build-android: COMPOSE := $(COMPOSE_ANDROID) $(COMPOSE_HEALTH)
run-ios run-ios-clean build-ios:             COMPOSE := $(COMPOSE_IOS) $(COMPOSE_HEALTH)
run-android run-android-clean: PROFILE := --profile android
run-ios run-ios-clean:         PROFILE := --profile ios

# Latest source and images, scoped to the selected stack by its target-specific COMPOSE
pull:
	git pull --ff-only
	$(DC) pull

run run-opencode run-n8n run-android run-ios: pull
	$(call UP,down)

run-clean run-opencode-clean run-n8n-clean run-android-clean run-ios-clean: pull build
	$(call UP,clean)

build-android build-ios: build

build:
	$(DC) build $(BUILD_FLAGS)

down:
	$(DC) down --remove-orphans

clean:
	$(DC) down --rmi local --remove-orphans