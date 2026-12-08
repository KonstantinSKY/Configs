.PHONY: \
	help \
	bluetooth-setup setup \
	install-bluetooth \
	enable-bluetooth \
	configure-bluetooth \
	bluetooth-open open \
	bluetooth-close close \
	bluetooth-status status s \
	bluetooth-logs logs \
	bluetooth-sco-log \
	bluetooth-sco-since \
	bluetooth-devices devices d \
	bluetooth-info info \
	bluetooth-pair pair \
	bluetooth-trust trust \
	bluetooth-connect connect c \
	bluetooth-disconnect disconnect dc \
	bluetooth-a2dp a2dp \
	bluetooth-headset headset hfp \
	bluetooth-audio-status audio \
	bluetooth-headset-config headset-config \
	bluetooth-headset-denoise headset-denoise \
	bluetooth-headset-pair headset-pair \
	bluetooth-headset-verify headset-verify \
	bluetooth-headset-install headset-install
.DEFAULT_GOAL := help

THIS_MAKEFILE := $(abspath $(lastword $(MAKEFILE_LIST)))
THIS_DIR := $(patsubst %/,%,$(dir $(THIS_MAKEFILE)))
CONFIGS_ROOT := $(abspath $(THIS_DIR)/..)
HELP_MAKEFILE := $(CONFIGS_ROOT)/make/help.mk

ifeq ($(filter $(HELP_MAKEFILE),$(MAKEFILE_LIST)),)
include $(HELP_MAKEFILE)
endif

BLUETOOTH_PACKAGES = \
	bluez \
	bluez-utils \
	blueman \
	noise-suppression-for-voice

BLUETOOTH_SERVICE := bluetooth.service
BLUETOOTH_MAIN_CONF := /etc/bluetooth/main.conf
BT_DEVICE ?=
# Sony WH-XB910N. Must match device.name in wireplumber/51-bt-headset-mic.conf.
BT_HEADSET ?= 90:7A:58:EB:79:4D
BT_HEADSET_CARD := bluez_card.$(subst :,_,$(BT_HEADSET))
BT_SCAN_SECONDS ?= 30
BT_CARD ?= $(if $(strip $(BT_DEVICE)),bluez_card.$(subst :,_,$(BT_DEVICE)),)
BT_A2DP_PROFILE ?= a2dp-sink
# mSBC (wideband HFP). Works in the EndeavourOS VM since the whole USB
# controller is passed through via VFIO; with QEMU usb-host passthrough SCO
# broke and only headset-head-unit-cvsd worked. See wireplumber/51-bt-headset-mic.conf.
BT_HEADSET_PROFILE ?= headset-head-unit
WIREPLUMBER_CONF_NAME := 51-bt-headset-mic.conf
WIREPLUMBER_CONF_SRC := $(THIS_DIR)/wireplumber/$(WIREPLUMBER_CONF_NAME)
WIREPLUMBER_CONF_DIR := $(HOME)/.config/wireplumber/wireplumber.conf.d
WIREPLUMBER_CONF_DST := $(WIREPLUMBER_CONF_DIR)/$(WIREPLUMBER_CONF_NAME)
WIREPLUMBER_STATE_DIR := $(HOME)/.local/state/wireplumber
# RNNoise on the M98 mic (CVSD 8 kHz only: AT+BRSF=63, no codec negotiation, so no mSBC).
# Runs in filter-chain.service; voice-ptt watcher prefers denoise.bluez_input.<MAC>.
DENOISE_CONF_NAME := 60-m98-denoise.conf
DENOISE_CONF_SRC := $(THIS_DIR)/pipewire/$(DENOISE_CONF_NAME)
DENOISE_CONF_DIR := $(HOME)/.config/pipewire/filter-chain.conf.d
DENOISE_CONF_DST := $(DENOISE_CONF_DIR)/$(DENOISE_CONF_NAME)
BT_LOG_LINES ?= 80
SINCE ?= 10 minutes ago

require_bt_device = \
	if [ -z "$(strip $(BT_DEVICE))" ]; then \
		echo '❌ BT_DEVICE is required. Usage: make bluetooth-info BT_DEVICE=AA:BB:CC:DD:EE:FF'; \
		exit 1; \
	fi

require_bt_card = \
	if [ -z "$(strip $(BT_CARD))" ]; then \
		echo '❌ BT_CARD is required. Set BT_DEVICE=AA:BB:CC:DD:EE:FF or BT_CARD=bluez_card.AA_BB_CC_DD_EE_FF'; \
		exit 1; \
	fi

bluetooth-setup setup: ## Install Bluetooth packages, enable the service, and set basic defaults
	@$(MAKE) -s -f $(THIS_MAKEFILE) install-bluetooth
	@$(MAKE) -s -f $(THIS_MAKEFILE) enable-bluetooth
	@$(MAKE) -s -f $(THIS_MAKEFILE) configure-bluetooth

install-bluetooth: ## Install the managed Bluetooth package set
	@echo "📦 Installing Bluetooth packages..."
	@sudo pacman -S --needed --noconfirm $(BLUETOOTH_PACKAGES)
	@echo "✅ Bluetooth packages are installed."
	@echo "-------------------------------------------------------------------------------"

enable-bluetooth: ## Enable and start bluetooth.service
	@echo "🔵 Enabling Bluetooth service..."
	@sudo systemctl enable --now $(BLUETOOTH_SERVICE)
	@sudo systemctl is-active $(BLUETOOTH_SERVICE)
	@echo "-------------------------------------------------------------------------------"

configure-bluetooth: ## Set AutoEnable=true and FastConnectable=true in /etc/bluetooth/main.conf and restart Bluetooth
	@if [ ! -e "$(BLUETOOTH_MAIN_CONF)" ]; then \
		echo "❌ Bluetooth main.conf not found: $(BLUETOOTH_MAIN_CONF)"; \
		exit 1; \
	fi
	@echo "⚙️  Configuring Bluetooth defaults in $(BLUETOOTH_MAIN_CONF)..."
	@tmp="$$(mktemp)"; \
	awk '\
		BEGIN { seen_policy=0; in_policy=0; done=0 } \
		/^\[Policy\]$$/ { seen_policy=1; in_policy=1; print; next } \
		/^\[.*\]$$/ { \
			if (in_policy && !done) { print "AutoEnable=true"; done=1 } \
			in_policy=0; \
			print; \
			next \
		} \
		in_policy && /^[#[:space:]]*AutoEnable[[:space:]]*=/ { \
			print "AutoEnable=true"; \
			done=1; \
			next \
		} \
		{ print } \
		END { \
			if (seen_policy && in_policy && !done) { \
				print "AutoEnable=true"; \
			} else if (!seen_policy) { \
				print ""; \
				print "[Policy]"; \
				print "AutoEnable=true"; \
			} \
		}' "$(BLUETOOTH_MAIN_CONF)" > "$$tmp"; \
	tmp2="$$(mktemp)"; \
	awk '\
		BEGIN { in_general=0; done=0 } \
		/^\[General\]$$/ { in_general=1; print; next } \
		/^\[.*\]$$/ { \
			if (in_general && !done) { print "FastConnectable = true"; print ""; done=1 } \
			in_general=0; \
			print; \
			next \
		} \
		in_general && !done && /^[#[:space:]]*FastConnectable[[:space:]]*=/ { \
			print "FastConnectable = true"; \
			done=1; \
			next \
		} \
		{ print }' "$$tmp" > "$$tmp2"; \
	sudo install -m 644 "$$tmp2" "$(BLUETOOTH_MAIN_CONF)"; \
	rm -f "$$tmp" "$$tmp2"
	@sudo systemctl restart $(BLUETOOTH_SERVICE)
	@echo "✅ AutoEnable=true and FastConnectable=true are configured."
	@echo "-------------------------------------------------------------------------------"

bluetooth-open open: ## Power on Bluetooth and make the controller pairable/discoverable for pairing
	@echo "🔓 Opening Bluetooth controller for pairing..."
	@bluetoothctl power on
	@bluetoothctl pairable on
	@bluetoothctl discoverable on
	@printf 'agent on\ndefault-agent\nquit\n' | bluetoothctl
	@bluetoothctl show

bluetooth-close close: ## Disable discoverable/pairable mode after pairing
	@echo "🔒 Closing Bluetooth controller pairing mode..."
	@bluetoothctl discoverable off
	@bluetoothctl pairable off
	@bluetoothctl show

bluetooth-status status s: ## Print a concise Bluetooth service/controller summary
	@echo "🔎 Bluetooth service:"
	@systemctl is-enabled $(BLUETOOTH_SERVICE) || true
	@systemctl is-active $(BLUETOOTH_SERVICE) || true
	@echo ""
	@echo "🎛️  Controller:"
	@bluetoothctl show
	@echo ""
	@echo "📱 Known devices:"
	@bluetoothctl devices || true

bluetooth-logs logs: ## Show recent bluetooth.service logs for the current boot
	@journalctl -u $(BLUETOOTH_SERVICE) -b --no-pager -n $(BT_LOG_LINES)

bluetooth-sco-log: ## Show recent SCO-related kernel Bluetooth errors for the current boot
	@journalctl -k -b --no-pager | grep 'Bluetooth: hci0: corrupted SCO packet' | tail -n $(BT_LOG_LINES)

bluetooth-sco-since: ## Show SCO-related kernel Bluetooth errors since a timestamp, e.g. SINCE="2026-04-02 18:24:37"
	@journalctl -k -b --since '$(SINCE)' --no-pager | grep 'Bluetooth: hci0: corrupted SCO packet' || true

bluetooth-devices devices d: ## List Bluetooth devices known to the controller
	@bluetoothctl devices

bluetooth-info info: ## Show Bluetooth details for one device. Usage: make info BT_DEVICE=AA:BB:CC:DD:EE:FF
	@$(require_bt_device)
	@bluetoothctl info $(BT_DEVICE)

bluetooth-pair pair: ## Pair a Bluetooth device. Usage: make pair BT_DEVICE=AA:BB:CC:DD:EE:FF
	@$(require_bt_device)
	@bluetoothctl pair $(BT_DEVICE)

bluetooth-trust trust: ## Trust a Bluetooth device. Usage: make trust BT_DEVICE=AA:BB:CC:DD:EE:FF
	@$(require_bt_device)
	@bluetoothctl trust $(BT_DEVICE)

bluetooth-connect connect c: ## Connect a Bluetooth device. Usage: make connect BT_DEVICE=AA:BB:CC:DD:EE:FF
	@$(require_bt_device)
	@bluetoothctl connect $(BT_DEVICE)

bluetooth-disconnect disconnect dc: ## Disconnect a Bluetooth device. Usage: make disconnect BT_DEVICE=AA:BB:CC:DD:EE:FF
	@$(require_bt_device)
	@bluetoothctl disconnect $(BT_DEVICE)

bluetooth-a2dp a2dp: ## Switch the Bluetooth audio card to A2DP. Usage: make a2dp BT_DEVICE=AA:BB:CC:DD:EE:FF
	@$(require_bt_card)
	@pactl set-card-profile "$(BT_CARD)" "$(BT_A2DP_PROFILE)"
	@echo "✅ $(BT_CARD) -> $(BT_A2DP_PROFILE)"

bluetooth-headset headset hfp: ## Switch the Bluetooth audio card to HFP/HSP. Usage: make headset BT_DEVICE=AA:BB:CC:DD:EE:FF
	@$(require_bt_card)
	@pactl set-card-profile "$(BT_CARD)" "$(BT_HEADSET_PROFILE)"
	@echo "✅ $(BT_CARD) -> $(BT_HEADSET_PROFILE)"

bluetooth-audio-status audio: ## Show current PipeWire/Pulse audio card state for Bluetooth devices
	@pactl list cards short | grep -E 'bluez_card|alsa_card' || true
	@echo ""
	@wpctl status

bluetooth-headset-config headset-config: ## Link the WirePlumber headset rule (HFP mSBC with mic, no autoswitch) and apply it; no sudo
	@mkdir -p "$(WIREPLUMBER_CONF_DIR)"
	@if [ -e "$(WIREPLUMBER_CONF_DST)" ] && [ ! -L "$(WIREPLUMBER_CONF_DST)" ]; then \
		mv "$(WIREPLUMBER_CONF_DST)" "$(WIREPLUMBER_CONF_DST).bak.$$(date +%Y%m%d%H%M%S)"; \
		echo "Backed up existing $(WIREPLUMBER_CONF_DST)"; \
	fi
	@ln -sfn "$(WIREPLUMBER_CONF_SRC)" "$(WIREPLUMBER_CONF_DST)"
	@echo "Linked $(WIREPLUMBER_CONF_DST) -> $(WIREPLUMBER_CONF_SRC)"
	@# WirePlumber restores the last manually chosen profile over the rule's
	@# priorities; drop the remembered one so the rule (mSBC) decides.
	@systemctl --user stop wireplumber.service
	@sed -i '/^$(BT_HEADSET_CARD)=/d' "$(WIREPLUMBER_STATE_DIR)/default-profile" 2>/dev/null || true
	@systemctl --user start wireplumber.service
	@echo "✅ WirePlumber restarted; reconnect the headset if its profile did not change."

bluetooth-headset-denoise headset-denoise: ## Link the RNNoise mic filter (M98) and enable filter-chain.service; no sudo
	@mkdir -p "$(DENOISE_CONF_DIR)"
	@if [ -e "$(DENOISE_CONF_DST)" ] && [ ! -L "$(DENOISE_CONF_DST)" ]; then \
		mv "$(DENOISE_CONF_DST)" "$(DENOISE_CONF_DST).bak.$$(date +%Y%m%d%H%M%S)"; \
		echo "Backed up existing $(DENOISE_CONF_DST)"; \
	fi
	@ln -sfn "$(DENOISE_CONF_SRC)" "$(DENOISE_CONF_DST)"
	@echo "Linked $(DENOISE_CONF_DST) -> $(DENOISE_CONF_SRC)"
	@systemctl --user enable filter-chain.service >/dev/null 2>&1
	@systemctl --user restart filter-chain.service
	@echo "✅ filter-chain.service restarted; reconnect the headset so voice-ptt switches to the denoised mic."

bluetooth-headset-pair headset-pair: ## Pair, trust, and connect BT_HEADSET (put the headset in pairing mode first); skips pairing if already paired
	@bluetoothctl power on >/dev/null
	@if bluetoothctl info $(BT_HEADSET) 2>/dev/null | grep -q 'Paired: yes'; then \
		echo "✅ $(BT_HEADSET) is already paired"; \
	else \
		echo "🎧 Put the headset in pairing mode now (Sony WH-XB910N: hold power ~7 s until the LED flashes blue twice repeatedly)."; \
		echo "🔍 Scanning for $(BT_HEADSET) for up to $(BT_SCAN_SECONDS) s..."; \
		bluetoothctl --timeout $(BT_SCAN_SECONDS) scan on >/dev/null 2>&1 & scan_pid=$$!; \
		found=0; i=0; \
		while [ $$i -lt $(BT_SCAN_SECONDS) ]; do \
			if bluetoothctl devices | grep -q '$(BT_HEADSET)'; then found=1; break; fi; \
			sleep 1; i=$$((i + 1)); \
		done; \
		kill $$scan_pid 2>/dev/null; wait $$scan_pid 2>/dev/null; \
		if [ $$found -ne 1 ]; then echo "❌ $(BT_HEADSET) not found. Is it in pairing mode? Rerun: make headset-pair"; exit 1; fi; \
		bluetoothctl --agent NoInputNoOutput --timeout 30 pair $(BT_HEADSET) || exit 1; \
	fi
	@bluetoothctl trust $(BT_HEADSET) >/dev/null && echo "✅ $(BT_HEADSET) trusted (auto-reconnect)"
	@if bluetoothctl info $(BT_HEADSET) | grep -q 'Connected: yes'; then \
		echo "✅ $(BT_HEADSET) connected"; \
	else \
		bluetoothctl --timeout 20 connect $(BT_HEADSET) || { \
			echo "⚠️  Connect failed. Power-cycle the headset; it reconnects by itself once trusted."; exit 1; }; \
	fi

bluetooth-headset-verify headset-verify: ## Read-only check of the headset setup (packages, service, rule, pairing, codec, voice-ptt)
	@status=0; \
	ok() { echo "OK: $$*"; }; bad() { echo "ERROR: $$*"; status=1; }; warn() { echo "WARN: $$*"; }; \
	for pkg in $(BLUETOOTH_PACKAGES) pipewire pipewire-pulse wireplumber; do \
		pacman -Q $$pkg >/dev/null 2>&1 && ok "package $$pkg" || bad "package $$pkg is not installed (make setup)"; \
	done; \
	[ "$$(systemctl is-enabled $(BLUETOOTH_SERVICE) 2>/dev/null)" = enabled ] && ok "$(BLUETOOTH_SERVICE) enabled" || bad "$(BLUETOOTH_SERVICE) not enabled (make setup)"; \
	[ "$$(systemctl is-active $(BLUETOOTH_SERVICE) 2>/dev/null)" = active ] && ok "$(BLUETOOTH_SERVICE) active" || bad "$(BLUETOOTH_SERVICE) not active"; \
	grep -q '^AutoEnable=true' $(BLUETOOTH_MAIN_CONF) 2>/dev/null && ok "AutoEnable=true" || bad "AutoEnable=true missing in $(BLUETOOTH_MAIN_CONF) (make configure-bluetooth)"; \
	grep -Eq '^FastConnectable[[:space:]]*=[[:space:]]*true' $(BLUETOOTH_MAIN_CONF) 2>/dev/null && ok "FastConnectable=true" || warn "FastConnectable=true missing in $(BLUETOOTH_MAIN_CONF) (make configure-bluetooth)"; \
	[ "$$(readlink -f $(WIREPLUMBER_CONF_DST) 2>/dev/null)" = "$$(readlink -f $(WIREPLUMBER_CONF_SRC))" ] && ok "WirePlumber rule linked" || bad "WirePlumber rule not linked (make headset-config)"; \
	btif="$$(ls -d /sys/bus/usb/drivers/btusb/*:1.0 2>/dev/null | head -n 1)"; \
	if [ -z "$$btif" ]; then \
		bad "no btusb Bluetooth adapter found"; \
	else \
		pci="$$(readlink -f "$$btif" | grep -oE '[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-9]' | tail -n 1)"; \
		if [ "$$(cat /sys/bus/pci/devices/$$pci/vendor 2>/dev/null):$$(cat /sys/bus/pci/devices/$$pci/device 2>/dev/null)" = "0x1b36:0x000d" ]; then \
			warn "adapter is behind the emulated QEMU XHCI (usb-host passthrough): mSBC gives silent headphones."; \
			warn "pass the whole USB controller via VFIO on Proxmox, or put headset-head-unit-cvsd first in $(WIREPLUMBER_CONF_SRC)"; \
		else \
			ok "adapter on real USB controller $$pci (SCO/mSBC OK)"; \
		fi; \
	fi; \
	info="$$(bluetoothctl info $(BT_HEADSET) 2>/dev/null)"; \
	echo "$$info" | grep -q 'Paired: yes' && ok "headset $(BT_HEADSET) paired" || bad "headset $(BT_HEADSET) not paired (make headset-pair)"; \
	echo "$$info" | grep -q 'Trusted: yes' && ok "headset trusted" || bad "headset not trusted (make headset-pair)"; \
	if echo "$$info" | grep -q 'Connected: yes'; then \
		profile="$$(pactl list cards 2>/dev/null | awk -v c='$(BT_HEADSET_CARD)' '$$2==c{f=1} f&&/Active Profile:/{print $$3; exit}')"; \
		[ "$$profile" = "$(BT_HEADSET_PROFILE)" ] && ok "headset profile $$profile" || bad "headset profile is '$$profile', expected $(BT_HEADSET_PROFILE)"; \
		case "$$(pactl get-default-source 2>/dev/null)" in bluez_input.*|denoise.bluez_input.*) ok "default mic is the headset";; *) bad "default mic is not the headset";; esac; \
	else \
		warn "headset not connected; profile and mic not checked"; \
	fi; \
	for unit in voice-ptt.service voice-ptt-audio-watcher.service; do \
		[ "$$(systemctl --user is-active $$unit 2>/dev/null)" = active ] && ok "$$unit active" || warn "$$unit not active (make voice-ptt)"; \
	done; \
	exit $$status

bluetooth-headset-install headset-install: ## Full headset restore: packages+service (sudo), WirePlumber rule, pair, verify
	@$(MAKE) -s -f $(THIS_MAKEFILE) bluetooth-setup
	@$(MAKE) -s -f $(THIS_MAKEFILE) headset-config
	@$(MAKE) -s -f $(THIS_MAKEFILE) headset-denoise
	@$(MAKE) -s -f $(THIS_MAKEFILE) headset-pair
	@sleep 3
	@$(MAKE) -s -f $(THIS_MAKEFILE) headset-verify
