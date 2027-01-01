.PHONY: help all install i deps link l verify v status st keyring-info clean remote
.DEFAULT_GOAL := help

THIS_MAKEFILE := $(abspath $(lastword $(MAKEFILE_LIST)))
THIS_DIR := $(patsubst %/,%,$(dir $(THIS_MAKEFILE)))
CONFIGS_DIR := $(abspath $(THIS_DIR)/..)
EOS_MAKEFILE := $(CONFIGS_DIR)/eos/Makefile

ifeq ($(filter $(CONFIGS_DIR)/make/help.mk,$(MAKEFILE_LIST)),)
include $(CONFIGS_DIR)/make/help.mk
endif
ifeq ($(filter $(CONFIGS_DIR)/make/link.mk,$(MAKEFILE_LIST)),)
include $(CONFIGS_DIR)/make/link.mk
endif

SEPARATOR := ---------------------------------------------------------------------

# - zed: the editor
# - gnome-keyring + libsecret: persistent credential storage so Zed's auth
#   token survives restarts (without these, Zed prompts for login every launch
#   because libsecret has no Secret Service backend).
ZED_DEPS := zed gnome-keyring libsecret

ZED_TARGET_DIR := $(HOME)/.config/zed
ZED_SETTINGS_NAME := settings.json
ZED_SOURCE_SETTINGS := $(THIS_DIR)/$(ZED_SETTINGS_NAME)
ZED_TARGET_SETTINGS := $(ZED_TARGET_DIR)/$(ZED_SETTINGS_NAME)

REMOTE_VERSION := 1.33.0
REMOTE_SHA256 := 6faf1458d6b77315b9db8d1e5d2ce8d38bf0b0ed31b70d546abc040760da3eba
REMOTE_APP := $(HOME)/.local/opt/zed-remote
REMOTE_DATA := $(HOME)/.local/share/zed-remote

all: install

install i: ## Install Zed and dependencies via yay, then link settings.json
	@echo "📥 Installing Zed and credential / spell-check deps via yay..."
	@$(MAKE) -s -f "$(EOS_MAKEFILE)" install PKGS="$(ZED_DEPS)"
	@$(MAKE) -s -f "$(THIS_MAKEFILE)" link
	@$(MAKE) -s -f "$(THIS_MAKEFILE)" verify
	@$(MAKE) -s -f "$(THIS_MAKEFILE)" keyring-info
	@echo "✅ Zed installed and configured."

deps: ## Install dependencies only (no link)
	@$(MAKE) -s -f "$(EOS_MAKEFILE)" install PKGS="$(ZED_DEPS)"

remote: ## Install the pinned Linux x86_64 Zed for SSH projects without sudo
	@set -eu; \
	test "$$(uname -sm)" = "Linux x86_64"; \
	if [ ! -e "$(REMOTE_APP)" ]; then \
		mkdir -p "$(dir $(REMOTE_APP))"; \
		tmp=$$(mktemp -d "$(dir $(REMOTE_APP)).zed-remote.XXXXXXXX"); \
		trap 'rm -rf -- "$$tmp"' EXIT; \
		curl -fsSL --retry 2 -o "$$tmp/zed.tar.gz" \
			"https://github.com/zed-industries/zed/releases/download/v$(REMOTE_VERSION)/zed-linux-x86_64.tar.gz"; \
		printf '%s  %s\n' "$(REMOTE_SHA256)" "$$tmp/zed.tar.gz" | sha256sum -c -; \
		tar -xzf "$$tmp/zed.tar.gz" -C "$$tmp"; \
		mv -Tn "$$tmp/zed.app" "$(REMOTE_APP)"; \
	fi; \
	"$(REMOTE_APP)/bin/zed" --version | grep -F "Zed $(REMOTE_VERSION) "; \
	mkdir -p "$(REMOTE_DATA)/config"; \
	$(call link,$(ZED_SOURCE_SETTINGS),$(REMOTE_DATA)/config/$(ZED_SETTINGS_NAME))

link l: ## Symlink settings.json into ~/.config/zed (leaves the dir for Zed)
	@mkdir -p "$(ZED_TARGET_DIR)"
	@$(call link,$(ZED_SOURCE_SETTINGS),$(ZED_TARGET_SETTINGS))

verify v: ## Verify the settings.json symlink resolves correctly
	@if [ ! -r "$(ZED_SOURCE_SETTINGS)" ]; then \
		echo "❌ Source settings.json not found: $(ZED_SOURCE_SETTINGS)"; \
		exit 1; \
	fi
	@if [ -L "$(ZED_TARGET_SETTINGS)" ]; then \
		echo "✅ $(ZED_TARGET_SETTINGS) -> $$(readlink -f "$(ZED_TARGET_SETTINGS)")"; \
	elif [ -e "$(ZED_TARGET_SETTINGS)" ]; then \
		echo "⚠️  $(ZED_TARGET_SETTINGS) exists but is not a symlink"; \
		exit 1; \
	else \
		echo "❌ Symlink missing: $(ZED_TARGET_SETTINGS)"; \
		exit 1; \
	fi

status st: ## Show Zed install state and config link
	@echo "Zed status"
	@echo "$(SEPARATOR)"
	@if command -v zeditor >/dev/null 2>&1; then \
		echo "✅ zed installed: $$(zeditor --version 2>/dev/null | head -1 || echo unknown)"; \
	else \
		echo "❌ zed not installed"; \
	fi
	@echo "$(SEPARATOR)"
	@if [ -L "$(ZED_TARGET_SETTINGS)" ]; then \
		echo "✅ settings linked: $(ZED_TARGET_SETTINGS) -> $$(readlink -f "$(ZED_TARGET_SETTINGS)")"; \
	elif [ -e "$(ZED_TARGET_SETTINGS)" ]; then \
		echo "⚠️  settings exists but is not a symlink"; \
	else \
		echo "❌ settings not linked"; \
	fi
	@echo "$(SEPARATOR)"
	@if pgrep -x gnome-keyring-d >/dev/null 2>&1 || \
	   dbus-send --session --dest=org.freedesktop.DBus --type=method_call --print-reply \
	             /org/freedesktop/DBus org.freedesktop.DBus.ListNames 2>/dev/null \
	     | grep -q org.freedesktop.secrets; then \
		echo "✅ Secret Service available — Zed login will persist."; \
	else \
		echo "⚠️  No Secret Service running — see 'make keyring-info'"; \
	fi

keyring-info: ## Print one-time setup notes for gnome-keyring autostart in i3
	@echo "$(SEPARATOR)"
	@echo "Secret Service / login persistence"
	@echo "$(SEPARATOR)"
	@echo "Zed stores its auth token via libsecret. For it to survive across"
	@echo "launches you need a Secret Service running in the i3 session."
	@echo ""
	@echo "1. The i3 config in ~/Work/Configs/i3/config already autostarts"
	@echo "   gnome-keyring-daemon. After installing the package, reload i3"
	@echo "   with Super+Shift+r."
	@echo ""
	@echo "2. On first launch Zed will prompt to create a keyring password."
	@echo "   Use the same as your login password if you want pam_gnome_keyring"
	@echo "   to auto-unlock it on login (already shipped with the package)."

clean: ## No-op (Zed manages its own runtime state in ~/.local/share/zed)
	@echo "Nothing to clean — Zed runtime data lives in ~/.local/share/zed/"
