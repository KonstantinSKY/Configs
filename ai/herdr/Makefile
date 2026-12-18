SHELL := /bin/sh
.SHELLFLAGS := -eu -c
.ONESHELL:
.DEFAULT_GOAL := verify

THIS_MAKEFILE := $(abspath $(lastword $(MAKEFILE_LIST)))
THIS_DIR := $(dir $(THIS_MAKEFILE))
HERDR_VERSION := 0.9.5
BINDIR ?= $(HOME)/.local/bin
XDG_CONFIG_HOME ?= $(HOME)/.config
CONFIG_SOURCE := $(THIS_DIR)config.toml
CONFIG_TARGET := $(or $(XDG_CONFIG_HOME),$(HOME)/.config)/herdr/config.toml

.PHONY: install install-bin link verify

install: install-bin
	@$(MAKE) --no-print-directory -f "$(THIS_MAKEFILE)" link

install-bin:
	@binary="$(BINDIR)/herdr"
	if [ -e "$$binary" ] || [ -L "$$binary" ]; then
		if [ -x "$$binary" ] && [ "$$("$$binary" --version)" = "herdr $(HERDR_VERSION)" ]; then
			printf 'Herdr %s is already installed at %s\n' "$(HERDR_VERSION)" "$$binary"
			exit 0
		fi
		printf 'An existing file occupies %s\n' "$$binary" >&2
		exit 1
	fi
	case "$$(uname -s):$$(uname -m)" in
		Linux:x86_64) arch=x86_64; checksum=14d9e8bc8b4a9e0118d77c32266f76d461f09b40342eb23752960bd89f59929d ;;
		Linux:aarch64) arch=aarch64; checksum=17d7536f2da50859523680ef279dffcac8e4a235f4e46fe8da6c2ec44141897c ;;
		*) printf 'Herdr installation requires Linux x86_64 or aarch64\n' >&2; exit 1 ;;
	esac
	mkdir -p -- "$(BINDIR)"
	staging=$$(mktemp -d "$(BINDIR)/.herdr-install.XXXXXX")
	trap 'rm -f -- "$$staging/herdr"; rmdir -- "$$staging"' EXIT
	trap 'exit 1' HUP INT TERM
	curl --fail --silent --show-error --location \
		"https://github.com/herdrdev/herdr/releases/download/v$(HERDR_VERSION)/herdr-linux-$$arch" \
		--output "$$staging/herdr"
	printf '%s  %s\n' "$$checksum" "$$staging/herdr" | sha256sum --check
	chmod 0755 "$$staging/herdr"
	test "$$("$$staging/herdr" --version)" = "herdr $(HERDR_VERSION)"
	ln -T -- "$$staging/herdr" "$$binary"
	printf 'Installed Herdr %s at %s\n' "$(HERDR_VERSION)" "$$binary"

link:
	@source="$(CONFIG_SOURCE)"
	target="$(CONFIG_TARGET)"
	test -f "$$source"
	if [ -L "$$target" ] && [ "$$target" -ef "$$source" ]; then
		printf 'Already linked %s to %s\n' "$$target" "$$source"
		exit 0
	fi
	if [ -e "$$target" ] || [ -L "$$target" ]; then
		if [ ! -f "$$target" ] || ! cmp -s -- "$$target" "$$source"; then
			printf 'Local Herdr settings differ from Configs at %s\n' "$$target" >&2
			exit 1
		fi
		ln -sT --backup=numbered -- "$$source" "$$target"
	else
		mkdir -p -- "$$(dirname -- "$$target")"
		ln -sT -- "$$source" "$$target"
	fi
	printf 'Linked %s to %s\n' "$$target" "$$source"

verify:
	@version=$$("$(BINDIR)/herdr" --version)
	printf '%s\n' "$$version"
	if [ "$$version" != "herdr $(HERDR_VERSION)" ]; then
		printf 'Expected Herdr %s\n' "$(HERDR_VERSION)" >&2
		exit 1
	fi
	target="$(CONFIG_TARGET)"
	if [ ! -L "$$target" ] || [ ! "$$target" -ef "$(CONFIG_SOURCE)" ]; then
		printf 'Expected %s to link to %s\n' "$$target" "$(CONFIG_SOURCE)" >&2
		exit 1
	fi
	printf 'Linked %s to %s\n' "$$target" "$(CONFIG_SOURCE)"
