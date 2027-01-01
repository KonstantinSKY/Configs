.PHONY: help h new n
.DEFAULT_GOAL := help

MAKEFLAGS += --no-print-directory
SHELL := /bin/bash

THIS_MAKEFILE := $(realpath $(lastword $(MAKEFILE_LIST)))
THIS_DIR := $(patsubst %/,%,$(dir $(THIS_MAKEFILE)))
CONFIGS_DIR := $(abspath $(THIS_DIR)/..)

ifeq ($(filter $(CONFIGS_DIR)/make/help.mk,$(MAKEFILE_LIST)),)
include $(CONFIGS_DIR)/make/help.mk
endif

ARG_GOALS := new n
EXTRA_GOALS := $(wordlist 2,$(words $(MAKECMDGOALS)),$(MAKECMDGOALS))

# Project name: second word after the target (e.g. `make new myapp`)
export PROJECT := $(word 2,$(MAKECMDGOALS))

new n: ## Create and clone a private GitHub repo with README.md and an empty .gitignore (make new <name>)
	@set -e; \
	project="$$PROJECT"; \
	if [ -z "$${project//[[:space:]]/}" ]; then \
		read -p "📛 Enter project name: " project; \
	fi; \
	if [ -z "$${project//[[:space:]]/}" ]; then \
		echo "❌ Project name is required."; exit 1; \
	fi; \
	if [ -e "$$project" ] || [ -L "$$project" ]; then \
		echo "❌ Path already exists: $$project"; exit 1; \
	fi; \
	echo "🛰  Creating private GitHub repo and cloning: $$project"; \
	gh repo create "$$project" --private --clone; \
	printf '# %s\n' "$$project" > "$$project/README.md"; \
	: > "$$project/.gitignore"; \
	echo "✅ Cloned $$project with origin and created README.md and an empty .gitignore."

ifneq ($(filter $(firstword $(MAKECMDGOALS)),$(ARG_GOALS)),)
.PHONY: $(EXTRA_GOALS)
$(EXTRA_GOALS):
	@:
endif
