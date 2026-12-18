SHELL := /bin/sh
.SHELLFLAGS := -eu -c
.ONESHELL:
.DEFAULT_GOAL := verify

THIS_MAKEFILE := $(abspath $(lastword $(MAKEFILE_LIST)))
THIS_DIR := $(dir $(THIS_MAKEFILE))
RTK_VERSION := 1.4.0
BINDIR ?= $(HOME)/.local/bin
CLAUDE ?= $(HOME)/.local/bin/claude

.PHONY: install install-bin link verify hooks check claude-plugin

install: install-bin
	@$(MAKE) --no-print-directory -f "$(THIS_MAKEFILE)" link
	if [ -x "$(CLAUDE)" ]; then
		$(MAKE) --no-print-directory -f "$(THIS_MAKEFILE)" claude-plugin
	fi

install-bin:
	@binary="$(BINDIR)/rtk"
	if [ -e "$$binary" ] || [ -L "$$binary" ]; then
		if [ -x "$$binary" ] && [ "$$("$$binary" --version)" = "rtk $(RTK_VERSION)" ] && "$$binary" gain --help >/dev/null; then
			printf 'RTK %s is already installed at %s\n' "$(RTK_VERSION)" "$$binary"
			exit 0
		fi
		printf 'An existing file occupies %s\n' "$$binary" >&2
		exit 1
	fi
	case "$$(uname -s):$$(uname -m)" in
		Linux:x86_64) arch=x86_64; checksum=73a40ba6c7a1c4d2dc92f59976dfb043203e52d714d20efc906297a254a7a838 ;;
		Linux:aarch64) arch=aarch64; checksum=0e36be83aaffe3e7d035547b5c7bd496c27c9b1d0956353ed47fcae39f9f3f08 ;;
		*) printf 'RTK installation requires Linux x86_64 or aarch64\n' >&2; exit 1 ;;
	esac
	asset="rtk-oss-$$arch-unknown-linux-musl.tar.gz"
	mkdir -p -- "$(BINDIR)"
	staging=$$(mktemp -d "$(BINDIR)/.rtk-install.XXXXXX")
	trap 'rm -f -- "$$staging/rtk" "$$staging/$$asset"; rmdir -- "$$staging"' EXIT
	trap 'exit 1' HUP INT TERM
	curl --fail --silent --show-error --location \
		"https://github.com/rtk-ai/rtk/releases/download/v$(RTK_VERSION)/$$asset" \
		--output "$$staging/$$asset"
	printf '%s  %s\n' "$$checksum" "$$staging/$$asset" | sha256sum --check
	tar -xOzf "$$staging/$$asset" rtk > "$$staging/rtk"
	chmod 0755 "$$staging/rtk"
	test "$$("$$staging/rtk" --version)" = "rtk $(RTK_VERSION)"
	"$$staging/rtk" gain --help >/dev/null
	ln -T -- "$$staging/rtk" "$$binary"
	printf 'Installed RTK %s at %s\n' "$(RTK_VERSION)" "$$binary"

verify:
	@"$(BINDIR)/rtk" --version
	"$(BINDIR)/rtk" gain --help >/dev/null
	python3 "$(THIS_DIR)config-links.py" verify "$(HOME)"

link:
	@"$(BINDIR)/rtk" gain --help >/dev/null
	python3 "$(THIS_DIR)config-links.py" link "$(HOME)"

hooks: link

claude-plugin:
	@python3 "$(THIS_DIR)config-links.py" claude-plugin "$(HOME)" "$(CLAUDE)"

check: verify
	@python3 "$(THIS_DIR)hook-check.py" "$(BINDIR)/rtk"
