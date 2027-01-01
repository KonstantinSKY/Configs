.DEFAULT_GOAL := help
HERE := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
PROJECT ?= $(HOME)/Development/Projects/aixdev
STORE ?= $(HOME)/Development/.rust-code-mcp
export PROJECT STORE
UNIT_DIR := $(or $(XDG_CONFIG_HOME),$(HOME)/.config)/systemd/user
SERVICE := rust-code-mcp-aixdev.service

.PHONY: help install configure project-link project-configs install-service start daemon foreground stop status index
help:
	@printf '%s\n' 'install    Install the SHA-256-verified binary and model (BINARY=… MODELS=…)' \
		'configure  Register the MCP in the Codex and Claude files for PROJECT' \
		'project-link Install the portable launcher under ~/.local/bin' \
		'project-configs Add the MCP to Codex and existing Claude project files' \
		'install-service Install the on-demand systemd user service for AIXDev' \
		'start      Start the project daemon in the background (defaults to AIXDev)' \
		'foreground Start the daemon in the current terminal for debugging' \
		'stop       Send SIGTERM to the isolated daemon' \
		'status     Check the configured socket' \
		'index      Refresh the project search index through MCP'

install:
	@test -n "$(BINARY)" -a -n "$(MODELS)"
	@"$(HERE)/install.sh" "$(BINARY)" "$(MODELS)"
	@$(MAKE) --no-print-directory -f "$(HERE)/Makefile" project-link

configure:
	@python3 -I "$(HERE)/project-config.py" --project "$(PROJECT)"

project-link:
	@mkdir -p "$(HOME)/.local/bin"
	@path="$(HOME)/.local/bin/rust-code-mcp-project"; \
	if [ -e "$$path" ] || [ -L "$$path" ]; then \
		test "$$(readlink "$$path")" = "$(HERE)/run.sh"; \
	else \
		ln -s "$(HERE)/run.sh" "$$path"; \
	fi

project-configs:
	@python3 -I "$(HERE)/project-config.py" --projects-root "$(or $(PROJECTS_ROOT),$(HOME)/Development/Projects)"

install-service:
	@test "$$(id -u)" -ne 0
	@mkdir -p "$(UNIT_DIR)"
	@if [ -e "$(UNIT_DIR)/$(SERVICE)" ] || [ -L "$(UNIT_DIR)/$(SERVICE)" ]; then \
		cmp "$(HERE)/$(SERVICE)" "$(UNIT_DIR)/$(SERVICE)"; \
	else \
		install -m 0644 "$(HERE)/$(SERVICE)" "$(UNIT_DIR)/$(SERVICE)"; \
	fi
	@systemctl --user daemon-reload

daemon: start

start foreground stop status:
	@"$(HERE)/run.sh" $@

index:
	@python3 -I "$(HERE)/call.py" index_codebase
