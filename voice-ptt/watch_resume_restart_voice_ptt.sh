#!/usr/bin/env bash
set -euo pipefail

SERVICE_NAME="${1:-voice-ptt.service}"
RESTART_DELAY="${VOICE_PTT_RESUME_RESTART_DELAY:-5}"
APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/voice-ptt"
RESUME_HEADSETS_FILE="$STATE_DIR/resume-headsets"
RECOVER_TIMEOUT="${VOICE_PTT_RECOVER_TIMEOUT:-180}"

# bluetoothctl can block forever (e.g. while the adapter is being reset).
bt() { timeout 5 bluetoothctl "$@" </dev/null; }

echo "Watching logind sleep/resume signals; will restart ${SERVICE_NAME} after resume."

snapshot_connected_audio_devices() {
  mkdir -p "$STATE_DIR"
  local tmp="$RESUME_HEADSETS_FILE.tmp"
  : >"$tmp"

  bt devices Connected | awk '/^Device / { print $2 }' | while IFS= read -r mac; do
    if bt info "$mac" | grep -Eq 'Icon: audio-|UUID: (Headset|Handsfree|Audio Sink|Advanced Audio)'; then
      echo "$mac" >>"$tmp"
    fi
  done
  mv -f "$tmp" "$RESUME_HEADSETS_FILE"

  if [[ -s "$RESUME_HEADSETS_FILE" ]]; then
    echo "Recorded Bluetooth audio devices for resume recovery:"
    while IFS= read -r mac; do
      bt info "$mac" | sed -n '/Name:/p'
    done <"$RESUME_HEADSETS_FILE"
  else
    echo "No connected Bluetooth audio devices recorded before suspend."
  fi
}

recover_recorded_audio_devices() {
  if [[ ! -s "$RESUME_HEADSETS_FILE" ]]; then
    echo "No pre-suspend Bluetooth audio devices to recover."
    return 0
  fi

  while IFS= read -r mac; do
    [[ -n "$mac" ]] || continue
    timeout "$RECOVER_TIMEOUT" bash "$APP_DIR/recover_bluetooth_headset.sh" "$mac" ||
      echo "Recovery of ${mac} failed or timed out."
  done <"$RESUME_HEADSETS_FILE"
}

dbus-monitor --system "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'" |
while IFS= read -r line; do
  case "$line" in
    *"boolean true"*)
      echo "Suspend detected."
      snapshot_connected_audio_devices
      ;;
    *"boolean false"*)
      echo "Resume detected; recovering audio stack and restarting ${SERVICE_NAME} after ${RESTART_DELAY}s."
      sleep "$RESTART_DELAY"
      recover_recorded_audio_devices
      systemctl --user restart "$SERVICE_NAME"
      echo "${SERVICE_NAME} restarted after resume."
      ;;
  esac
done
