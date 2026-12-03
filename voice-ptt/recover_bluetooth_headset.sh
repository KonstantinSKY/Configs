#!/usr/bin/env bash
# Reconnect a Bluetooth headset after resume.
#
# After suspend the Realtek USB adapter is reset and re-registered, so we
# first wait for the controller to come back, then connect over BR/EDR
# (classic audio profile) instead of letting bluez pick LE on dual-mode
# headsets such as the B450-XT II. Every bluetoothctl call is bounded by
# `timeout`: without it bluetoothctl can block forever and hang recovery.
set -uo pipefail

HEADSET_MAC="${1:-${VOICE_PTT_HEADSET_MAC:-3C:68:16:4D:BE:89}}"
TRIES="${VOICE_PTT_HEADSET_CONNECT_TRIES:-6}"
DELAY="${VOICE_PTT_HEADSET_CONNECT_DELAY:-3}"
ADAPTER_WAIT="${VOICE_PTT_ADAPTER_WAIT:-30}"
CMD_TIMEOUT="${VOICE_PTT_BT_CMD_TIMEOUT:-10}"
CONNECT_TIMEOUT="${VOICE_PTT_BT_CONNECT_TIMEOUT:-20}"
# A2DP Audio Sink: connecting a classic profile forces the BR/EDR bearer.
A2DP_SINK_UUID="0000110b-0000-1000-8000-00805f9b34fb"
CARD="bluez_card.${HEADSET_MAC//:/_}"

bt() { timeout "$CMD_TIMEOUT" bluetoothctl "$@" </dev/null; }

audio_connected() {
  # Connected over classic BT and PipeWire has created the audio card.
  bt info "$HEADSET_MAC" 2>/dev/null | grep -Eq '^\s*(BREDR\.)?Connected: yes' &&
    ! bt info "$HEADSET_MAC" 2>/dev/null | grep -q 'BREDR.Connected: no' &&
    timeout 5 pactl list cards short 2>/dev/null | grep -q "$CARD"
}

print_state() {
  bt info "$HEADSET_MAC" 2>/dev/null | sed -n '/Name:/p;/Connected:/p;/Battery Percentage:/p' || true
}

echo "Recovering Bluetooth headset ${HEADSET_MAC}."

# 1. Wait for the controller to reappear and be powered.
for ((i = 0; i < ADAPTER_WAIT; i++)); do
  if bt show 2>/dev/null | grep -q 'Powered: yes'; then
    break
  fi
  bt power on >/dev/null 2>&1 || true
  sleep 1
done
if ! bt show 2>/dev/null | grep -q 'Powered: yes'; then
  echo "Bluetooth controller is not powered after ${ADAPTER_WAIT}s; giving up." >&2
  exit 1
fi

# 2. The headset often reconnects by itself; do not tear that down.
sleep 2
if audio_connected; then
  echo "Bluetooth headset ${HEADSET_MAC} is already connected."
  print_state
  exit 0
fi

# 3. WirePlumber may hold a stale handle to the old adapter; restart it
#    now that the new adapter exists.
timeout 15 systemctl --user restart wireplumber.service || true
sleep 2

bt trust "$HEADSET_MAC" >/dev/null 2>&1 || true

for attempt in $(seq 1 "$TRIES"); do
  if audio_connected; then
    echo "Bluetooth headset ${HEADSET_MAC} connected."
    print_state
    exit 0
  fi

  # A half-open link (LE only, or no PipeWire card) blocks a clean connect.
  if bt info "$HEADSET_MAC" 2>/dev/null | grep -Eq '^\s*(LE\.)?Connected: yes'; then
    echo "Dropping half-open link before reconnecting."
    bt disconnect "$HEADSET_MAC" >/dev/null 2>&1 || true
    sleep 2
  fi

  echo "Connecting ${HEADSET_MAC} (BR/EDR), attempt ${attempt}/${TRIES}."
  timeout "$CONNECT_TIMEOUT" bluetoothctl connect "$HEADSET_MAC" "$A2DP_SINK_UUID" </dev/null ||
    timeout "$CONNECT_TIMEOUT" bluetoothctl connect "$HEADSET_MAC" </dev/null || true

  # Give PipeWire a moment to create the card.
  for _ in 1 2 3 4 5; do
    audio_connected && break
    sleep 1
  done
  audio_connected && continue
  sleep "$DELAY"
done

if audio_connected; then
  echo "Bluetooth headset ${HEADSET_MAC} connected."
  print_state
  exit 0
fi

echo "Bluetooth headset ${HEADSET_MAC} did not reconnect after ${TRIES} attempts (is it on and in range?)." >&2
bt info "$HEADSET_MAC" 2>/dev/null | sed -n '/Name:/p;/Connected:/p;/Blocked:/p;/Trusted:/p' || true
exit 1
