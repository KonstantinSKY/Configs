SHELL := /bin/bash

.PHONY: help status mount setup upgrade dependencies ai voice-ptt verify check check-work user-update \
	detect restore-status restore-core restore-packages restore-workspace \
	restore-user restore-desktop restore-verify \
	dev dev-status dev-verify \
	cloudflared cloudflared-install cloudflared-verify \
	packages-status packages-install-base packages-install-tailscale \
	packages-install-workstation-core packages-install-desktop packages-install-fonts \
	packages-install-profile packages-verify packages-verify-workstation-core \
	packages-verify-desktop packages-verify-fonts packages-verify-profile
.DEFAULT_GOAL := help

THIS_MAKEFILE := $(abspath $(lastword $(MAKEFILE_LIST)))
CONFIGS_DIR := $(patsubst %/,%,$(dir $(THIS_MAKEFILE)))
WORK_DIR ?= $(HOME)/Work
CANONICAL_CONFIGS := $(WORK_DIR)/Configs

LINUX_MAKEFILE := $(CONFIGS_DIR)/linux/Makefile
PACKAGES_MAKEFILE := $(CONFIGS_DIR)/packages/Makefile
AI_MAKEFILE := $(CONFIGS_DIR)/ai/Makefile
CLOUDFLARED_MAKEFILE := $(CONFIGS_DIR)/cloudflared/Makefile
DEV_MAKEFILE := $(CONFIGS_DIR)/dev/Makefile
TMUX_MAKEFILE := $(CONFIGS_DIR)/tmux/Makefile
VOICE_PTT_MAKEFILE := $(CONFIGS_DIR)/voice-ptt/Makefile
EOS_MAKEFILE := $(CONFIGS_DIR)/eos/Makefile
VOICE_PTT_ENV := $(CONFIGS_DIR)/voice-ptt/.env
VOICE_PTT_SYSTEMD_USER_DIR := $(HOME)/.config/systemd/user
VOICE_PTT_SERVICE_DST := $(VOICE_PTT_SYSTEMD_USER_DIR)/voice-ptt.service
VOICE_PTT_RESUME_WATCHER_DST := $(VOICE_PTT_SYSTEMD_USER_DIR)/voice-ptt-resume-watcher.service
VOICE_PTT_AUDIO_WATCHER_DST := $(VOICE_PTT_SYSTEMD_USER_DIR)/voice-ptt-audio-watcher.service
VOICE_PTT_AUTOSTART_DST := $(HOME)/.config/autostart/voice-ptt.desktop
SETUP_STATE_DIR := $(HOME)/.local/state/configs
SETUP_MARKER := $(SETUP_STATE_DIR)/setup-v1
RESTORE_STATE_DIR := $(SETUP_STATE_DIR)/restore-core-v1

# Modules updated by `make user-update` and the update timer, in order.
# Each listed module's `update` target must run without sudo or prompts.
# Do not add eos, fonts, or flatpak: their update targets use sudo.
USER_UPDATE_MODULES := ai

SYSTEM_DEPENDENCIES := \
	base-devel \
	git \
	make \
	curl \
	yay \
	libx11 \
	alsa-lib \
	openssl \
	xdotool \
	xsel

help: ## Show the first-run and assistant setup commands
	@echo "Safe first command:"
	@echo "  make status      Detect the current state and recommend the next action"
	@echo ""
	@echo "First run from a temporary clone:"
	@echo "  make mount       Mount the Work filesystem at $(WORK_DIR)"
	@echo ""
	@echo "Then continue from the mounted repository:"
	@echo "  cd $(CANONICAL_CONFIGS)"
	@echo "  make setup       Configure mirrors, upgrade, then install AI and Voice PTT"
	@echo ""
	@echo "Individual targets:"
	@echo "  make upgrade     Rank EndeavourOS/Arch mirrors, then fully upgrade"
	@echo "  make dependencies Install system and Voice PTT dependencies"
	@echo "  make ai          Install and configure AI CLI tools"
	@echo "  make check       Check RTK hook rewrites for Codex and Claude Code"
	@echo "  make voice-ptt   Install, autostart, and start Voice PTT"
	@echo "  make cloudflared Install Cloudflare Tunnel client"
	@echo "  make verify      Verify the mounted workspace and Voice PTT"
	@echo "  make user-update Update user-level tools without sudo: $(USER_UPDATE_MODULES)"
	@echo "  make dev-status Inspect dev restore progress (without AIX)"
	@echo "  make dev        Restore dev profile (without AIX)"
	@echo "  make dev-verify Verify dev profile (without AIX)"
	@echo ""
	@echo "Public package bootstrap:"
	@echo "  make packages-status            Detect distro package family"
	@echo "  make packages-install-base      Install git/make/SSH base packages"
	@echo "  make packages-install-tailscale Install and enable Tailscale"
	@echo "  make packages-install-workstation-core Install shell/editor/workstation tools"
	@echo "  make packages-install-desktop   Install i3 desktop packages"
	@echo "  make packages-install-fonts     Install workstation fonts"
	@echo "  make packages-install-profile   Install selected package profile"
	@echo "  make packages-verify            Verify base packages and Tailscale"
	@echo "  make packages-verify-workstation-core Verify shell/editor/workstation tools"
	@echo "  make packages-verify-desktop    Verify i3 desktop packages"
	@echo "  make packages-verify-fonts      Verify workstation fonts"
	@echo "  make packages-verify-profile    Verify selected package profile"
	@echo ""
	@echo "After AI and Voice PTT are ready:"
	@echo "  make restore-status Inspect full workstation restore progress (read-only)"
	@echo "  make restore-core   Restore the core i3 workstation in resumable stages"
	@echo "  make detect         Show detected OS, distro, session, and host profile"

check: ## Check RTK hook rewrites for Codex and Claude Code
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/ai/rtk/Makefile" check

status: ## Inspect setup state without sudo or filesystem changes
	@set -u; \
	echo "Configs root : $(CONFIGS_DIR)"; \
	echo "Work path   : $(WORK_DIR)"; \
	if ! mountpoint -q "$(WORK_DIR)"; then \
		echo "STATE: WORK_NOT_MOUNTED"; \
		echo "NEXT: make mount"; \
		echo "NOTE: mount modifies /etc/fstab and requires sudo."; \
		exit 0; \
	fi; \
	echo "OK: $(WORK_DIR) is mounted"; \
	if [[ ! -d "$(CANONICAL_CONFIGS)/.git" ]]; then \
		echo "STATE: CONFIGS_NOT_FOUND"; \
		echo "NEXT: inspect $(CANONICAL_CONFIGS) before cloning or copying anything"; \
		exit 0; \
	fi; \
	if [[ "$$(realpath -m "$(CONFIGS_DIR)")" != "$$(realpath -m "$(CANONICAL_CONFIGS)")" ]]; then \
		echo "STATE: TEMPORARY_CLONE"; \
		echo "NEXT: cd $(CANONICAL_CONFIGS)"; \
		exit 0; \
	fi; \
	os_id="$$(. /etc/os-release 2>/dev/null && echo "$${ID:-unknown}")"; \
	if [[ "$$os_id" != endeavouros ]]; then \
		echo "OS: $$(. /etc/os-release 2>/dev/null && echo "$${PRETTY_NAME:-$$os_id}")"; \
		echo "PACKAGE_PROFILE: $$($(MAKE) --no-print-directory -s -f "$(PACKAGES_MAKEFILE)" profile)"; \
		echo "STATE: NOT_EOS_WORKSTATION"; \
		echo "NEXT: make packages-verify-profile"; \
		echo "NOTE: make setup is the EndeavourOS first-run layer; do not run it on this host."; \
		exit 0; \
	fi; \
	missing=""; \
	for command in yay xdotool xsel; do \
		command -v "$$command" >/dev/null 2>&1 || missing="$$missing $$command"; \
	done; \
	for agent in claude codex; do \
		[[ -x "$$HOME/.local/bin/$$agent" ]] || missing="$$missing $$agent"; \
	done; \
	if [[ -n "$$missing" ]]; then \
		echo "MISSING:$$missing"; \
		echo "STATE: SETUP_REQUIRED"; \
		echo "NEXT: make setup"; \
		echo "NOTE: setup upgrades the system and installs packages using sudo."; \
		exit 0; \
	fi; \
	if [[ ! -s "$(VOICE_PTT_ENV)" ]]; then \
		echo "STATE: VOICE_PTT_ENV_REQUIRED"; \
		echo "NEXT: create $(VOICE_PTT_ENV), then run make voice-ptt"; \
		exit 0; \
	fi; \
	if [[ ! -f "$(VOICE_PTT_SERVICE_DST)" && ! -L "$(VOICE_PTT_AUTOSTART_DST)" ]]; then \
		echo "STATE: VOICE_PTT_NOT_INSTALLED"; \
		echo "NEXT: make voice-ptt"; \
		exit 0; \
	fi; \
	voice_state="$$(systemctl --user show -p ActiveState --value voice-ptt.service 2>/dev/null || true)"; \
	if [[ "$$voice_state" == "active" ]]; then \
		echo "OK: Voice PTT service is active"; \
	elif pgrep -x voice-ptt >/dev/null 2>&1; then \
		echo "OK: Voice PTT process is visible"; \
	else \
		echo "NOTE: Voice PTT process is not visible in this process namespace."; \
	fi; \
	if [[ -f "$(SETUP_MARKER)" ]]; then \
		echo "OK: setup marker $(SETUP_MARKER)"; \
	else \
		echo "NOTE: setup marker is absent, but all runtime checks passed."; \
	fi; \
	echo "STATE: READY"; \
	echo "NEXT: none"

detect: ## Detect OS, distro family, session type, and host profile without changes
	@set -u; \
	os="$$(uname -s)"; \
	id="unknown"; like=""; \
	if [[ "$$os" == Linux && -r /etc/os-release ]]; then \
		. /etc/os-release; \
		id="$${ID:-unknown}"; like="$${ID_LIKE:-}"; \
	fi; \
	profile=desktop; \
	if command -v systemd-detect-virt >/dev/null 2>&1 && systemd-detect-virt --vm --quiet; then \
		profile=vm; \
	elif find /sys/class/power_supply -maxdepth 1 -name 'BAT*' -print -quit 2>/dev/null | grep -q .; then \
		profile=laptop; \
	fi; \
	echo "OS: $$os"; \
	echo "DISTRO: $$id"; \
	echo "DISTRO_LIKE: $${like:-none}"; \
	echo "SESSION: $${XDG_SESSION_TYPE:-unknown}"; \
	echo "HOST_PROFILE: $$profile"

restore-status: check-work ## Inspect full workstation restore progress without changes
	@$(MAKE) --no-print-directory detect
	@$(MAKE) --no-print-directory packages-status
	@echo "Restore checkpoints: $(RESTORE_STATE_DIR)"
	@set -u; \
	profile="$$($(MAKE) --no-print-directory -s -f "$(PACKAGES_MAKEFILE)" profile)"; \
	case "$$profile" in \
		arch-desktop) \
			if [[ -e /usr/share/xsessions/i3.desktop ]]; then \
				commands="zsh alacritty nvim zeditor i3 rofi picom"; restore_supported=1; \
			else \
				commands="zsh alacritty nvim zeditor"; restore_supported=0; \
			fi ;; \
		arch-server|debian-desktop|debian-server) commands="zsh tmux nvim"; restore_supported=0 ;; \
		*) commands=""; restore_supported=0 ;; \
	esac; \
	next=""; \
	for stage in packages workspace user desktop verify; do \
		if [[ -f "$(RESTORE_STATE_DIR)/$$stage" ]]; then \
			echo "DONE: $$stage"; \
		else \
			echo "PENDING: $$stage"; \
			[[ -n "$$next" ]] || next="$$stage"; \
		fi; \
	done; \
	missing=""; \
	for command in $$commands; do \
		command -v "$$command" >/dev/null 2>&1 || missing="$$missing $$command"; \
	done; \
	[[ -z "$$missing" ]] || echo "MISSING_COMMANDS:$$missing"; \
	if [[ "$$restore_supported" != 1 ]]; then \
		echo "RESTORE_STATE: PROFILE_NOT_SUPPORTED"; \
		echo "NEXT: make packages-verify-profile"; \
		echo "ALT: make packages-install-profile"; \
	elif [[ -n "$$next" ]]; then \
		echo "RESTORE_STATE: INCOMPLETE"; \
		echo "NEXT_STAGE: $$next"; \
		echo "NEXT: make restore-core"; \
	else \
		echo "RESTORE_STATE: READY"; \
		echo "NEXT: none"; \
	fi

mount: ## Mount Work; this target may be run from a temporary clone
	@$(MAKE) --no-print-directory -f "$(LINUX_MAKEFILE)" mount
	@echo ""
	@echo "Continue from the repository stored on the Work filesystem:"
	@echo "  cd $(CANONICAL_CONFIGS)"
	@echo "  make setup"

packages-status: ## Detect public package bootstrap family
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" status

cloudflared cloudflared-install: ## Install Cloudflare Tunnel client
	@$(MAKE) --no-print-directory -f "$(CLOUDFLARED_MAKEFILE)" install

cloudflared-verify: ## Verify Cloudflare Tunnel client
	@$(MAKE) --no-print-directory -f "$(CLOUDFLARED_MAKEFILE)" verify

dev-status: ## Inspect dev restore progress without AIX
	@$(MAKE) --no-print-directory -f "$(DEV_MAKEFILE)" status

dev: ## Restore dev profile without AIX
	@$(MAKE) --no-print-directory -f "$(DEV_MAKEFILE)" restore

dev-verify: ## Verify dev profile without AIX
	@$(MAKE) --no-print-directory -f "$(DEV_MAKEFILE)" verify

packages-install-base: ## Install public base packages for this distro family
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" install-base

packages-install-tailscale: ## Install Tailscale for this distro family
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" install-tailscale

packages-install-workstation-core: ## Install workstation shell/editor packages for this distro family
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" install-workstation-core

packages-install-desktop: ## Install desktop packages for this distro family
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" install-desktop

packages-install-fonts: ## Install workstation fonts for this distro family
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" install-fonts

packages-install-profile: ## Install the selected package profile
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" install-profile

packages-verify: ## Verify public base packages and Tailscale
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" verify-base
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" verify-tailscale

packages-verify-workstation-core: ## Verify workstation shell/editor packages
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" verify-workstation-core

packages-verify-desktop: ## Verify desktop packages
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" verify-desktop

packages-verify-fonts: ## Verify workstation fonts
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" verify-fonts

packages-verify-profile: ## Verify the selected package profile
	@$(MAKE) --no-print-directory -f "$(PACKAGES_MAKEFILE)" verify-profile

check-work: ## Refuse setup unless this is the repository on the mounted Work filesystem
	@if ! mountpoint -q "$(WORK_DIR)"; then \
		echo "ERROR: $(WORK_DIR) is not a mount point."; \
		echo "Run 'make mount' from the temporary clone first."; \
		exit 1; \
	fi
	@if [[ "$$(realpath -m "$(CONFIGS_DIR)")" != "$$(realpath -m "$(CANONICAL_CONFIGS)")" ]]; then \
		echo "ERROR: setup must run from $(CANONICAL_CONFIGS)."; \
		echo "Current repository: $(CONFIGS_DIR)"; \
		exit 1; \
	fi
	@if [[ ! -d "$(CONFIGS_DIR)/.git" ]]; then \
		echo "ERROR: Git repository not found at $(CONFIGS_DIR)."; \
		exit 1; \
	fi


setup: check-work ## Upgrade, install dependencies, AI tools, Voice PTT, and verify
	@$(MAKE) --no-print-directory upgrade
	@$(MAKE) --no-print-directory dependencies
	@$(MAKE) --no-print-directory ai
	@$(MAKE) --no-print-directory voice-ptt
	@$(MAKE) --no-print-directory verify
	@mkdir -p "$(SETUP_STATE_DIR)"
	@printf '%s\n' 'setup-v1' > "$(SETUP_MARKER)"
	@echo "Assistant setup complete. Hold Right Control to speak."

restore-core: check-work ## Restore the core i3 workstation; safe to resume after interruption
	@$(MAKE) --no-print-directory status | grep -q '^STATE: READY$$' || { \
		echo "ERROR: the AI and Voice PTT first-run layer is not ready."; \
		echo "Run 'make status' and complete its NEXT action first."; \
		exit 1; \
	}
	@$(MAKE) --no-print-directory restore-packages
	@$(MAKE) --no-print-directory restore-workspace
	@$(MAKE) --no-print-directory restore-user
	@$(MAKE) --no-print-directory restore-desktop
	@$(MAKE) --no-print-directory restore-verify
	@echo "Core workstation restore complete. Re-login to apply shell and session changes."

restore-packages: check-work ## Install core workstation packages without another full upgrade
	@if [[ -f "$(RESTORE_STATE_DIR)/packages" ]]; then \
		echo "SKIP: packages checkpoint already completed"; \
	else \
		set -eu; \
		. /etc/os-release; \
		case " $${ID:-} $${ID_LIKE:-} " in \
			*' endeavouros '*|*' arch '*) ;; \
			*) echo "ERROR: restore-packages currently supports EndeavourOS/Arch only."; exit 1 ;; \
		esac; \
		echo "Installing core workstation packages (no system upgrade)..."; \
		$(MAKE) --no-print-directory packages-install-profile; \
		mkdir -p "$(RESTORE_STATE_DIR)"; \
		printf '%s\n' packages > "$(RESTORE_STATE_DIR)/packages"; \
	fi

restore-workspace: check-work ## Restore Work directories and XDG home symlinks
	@if [[ -f "$(RESTORE_STATE_DIR)/workspace" ]]; then \
		echo "SKIP: workspace checkpoint already completed"; \
	else \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/workspace/Makefile" symlinks; \
		mkdir -p "$(RESTORE_STATE_DIR)"; \
		printf '%s\n' workspace > "$(RESTORE_STATE_DIR)/workspace"; \
	fi

restore-user: check-work ## Restore Git, zsh, and X11 session environment
	@$(MAKE) --no-print-directory -f "$(TMUX_MAKEFILE)" install
	@if [[ -f "$(RESTORE_STATE_DIR)/user" ]]; then \
		echo "SKIP: user checkpoint already completed"; \
	else \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/git/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/zsh/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/zsh/Makefile" chsh; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/xprofile/Makefile" install; \
		mkdir -p "$(RESTORE_STATE_DIR)"; \
		printf '%s\n' user > "$(RESTORE_STATE_DIR)/user"; \
	fi

restore-desktop: check-work ## Restore fonts, themes, terminal, editors, rofi, picom, and i3
	@if [[ -f "$(RESTORE_STATE_DIR)/desktop" ]]; then \
		echo "SKIP: desktop checkpoint already completed"; \
	else \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/fonts/Makefile" refresh; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/gtk/Makefile" install; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/qt/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/alacritty/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/nvim/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/nvim/Makefile" sync; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/nvim/Makefile" parsers; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/zed/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/dunst/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/rofi/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/picom/Makefile" link; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/i3/Makefile" setup; \
		mkdir -p "$(RESTORE_STATE_DIR)"; \
		printf '%s\n' desktop > "$(RESTORE_STATE_DIR)/desktop"; \
	fi

restore-verify: check-work ## Verify core packages and managed configuration links
	@$(MAKE) --no-print-directory packages-verify-profile
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/git/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/zsh/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/xprofile/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/gtk/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/qt/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/alacritty/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/nvim/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/zed/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/dunst/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/rofi/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/picom/Makefile" verify
	@$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/i3/Makefile" check
	@mkdir -p "$(RESTORE_STATE_DIR)"
	@printf '%s\n' verify > "$(RESTORE_STATE_DIR)/verify"

upgrade: check-work ## Configure mirrors and fully bootstrap EndeavourOS package management
	@$(MAKE) --no-print-directory -f "$(EOS_MAKEFILE)" bootstrap

dependencies: check-work ## Install build, AI installer, and Voice PTT dependencies
	@echo "Installing required system dependencies..."
	@sudo pacman -S --needed --noconfirm $(SYSTEM_DEPENDENCIES)

ai: check-work ## Install AI CLI tools and synchronize their configuration
	@$(MAKE) --no-print-directory -f "$(AI_MAKEFILE)" install-no-update

user-update: check-work ## Update user-level tools without sudo (USER_UPDATE_MODULES)
	@if [[ "$$(id -u)" = 0 ]]; then echo "ERROR: run as the normal user, not root."; exit 1; fi
	@failed=""; \
	for module in $(USER_UPDATE_MODULES); do \
		echo "==> $$module"; \
		$(MAKE) --no-print-directory -f "$(CONFIGS_DIR)/$$module/Makefile" update \
			|| failed="$$failed $$module"; \
	done; \
	if [[ -n "$$failed" ]]; then \
		echo "ERROR: update failed:$$failed"; \
		exit 1; \
	fi; \
	echo "OK: updated $(USER_UPDATE_MODULES)"

voice-ptt: check-work ## Install Voice PTT autostart entry and start it
	@if [[ ! -s "$(VOICE_PTT_ENV)" ]]; then \
		echo "ERROR: Voice PTT environment file is missing or empty: $(VOICE_PTT_ENV)"; \
		exit 1; \
	fi
	@$(MAKE) --no-print-directory -f "$(VOICE_PTT_MAKEFILE)" install

verify: check-work ## Verify required files, commands, autostart, and process state
	@status=0; \
	for command in xdotool xsel; do \
		if command -v "$$command" >/dev/null 2>&1; then \
			echo "OK: $$command"; \
		else \
			echo "ERROR: $$command is not installed"; \
			status=1; \
		fi; \
	done; \
	if [[ -s "$(VOICE_PTT_ENV)" ]]; then \
		echo "OK: voice-ptt/.env exists and is not empty"; \
	else \
		echo "ERROR: voice-ptt/.env is missing or empty"; \
		status=1; \
	fi; \
	if [[ -f "$(VOICE_PTT_SERVICE_DST)" ]]; then \
		echo "OK: Voice PTT systemd service is installed"; \
	elif [[ -L "$(VOICE_PTT_AUTOSTART_DST)" ]]; then \
		echo "OK: Voice PTT legacy autostart is installed"; \
	else \
		echo "ERROR: Voice PTT is not installed"; \
		status=1; \
	fi; \
	if [[ -f "$(VOICE_PTT_RESUME_WATCHER_DST)" ]]; then \
		echo "OK: Voice PTT resume watcher is installed"; \
	elif [[ -f "$(VOICE_PTT_SERVICE_DST)" ]]; then \
		echo "ERROR: Voice PTT resume watcher is not installed"; \
		status=1; \
	else \
		echo "NOTE: Voice PTT resume watcher is not installed for legacy autostart"; \
	fi; \
	if [[ -f "$(VOICE_PTT_AUDIO_WATCHER_DST)" ]]; then \
		echo "OK: Voice PTT audio watcher is installed"; \
	elif [[ -f "$(VOICE_PTT_SERVICE_DST)" ]]; then \
		echo "ERROR: Voice PTT audio watcher is not installed"; \
		status=1; \
	fi; \
	voice_state="$$(systemctl --user show -p ActiveState --value voice-ptt.service 2>/dev/null || true)"; \
	if [[ "$$voice_state" == "active" ]]; then \
		echo "OK: Voice PTT service is active"; \
	elif pgrep -x voice-ptt >/dev/null 2>&1; then \
		echo "OK: Voice PTT is running"; \
	elif [[ -n "$$voice_state" ]]; then \
		echo "ERROR: Voice PTT service state is $$voice_state"; \
		status=1; \
	else \
		echo "NOTE: Voice PTT runtime is not visible from this process namespace"; \
	fi; \
	exit $$status
