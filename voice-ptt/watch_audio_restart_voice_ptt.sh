#!/usr/bin/env bash
# Перезапускает voice-ptt, когда меняется микрофон по умолчанию
# (например, Bluetooth-наушники включили/выключили): voice-ptt сам не
# переподключается к новому устройству и зависает в ошибках ALSA.
set -uo pipefail

SERVICE_NAME="${1:-voice-ptt.service}"
SETTLE="${VOICE_PTT_AUDIO_SETTLE_DELAY:-2}"
# MAC-адреса наушников, чей микрофон приоритетнее, через пробел, по убыванию
# приоритета. Пока такие наушники подключены, микрофоном остаются они, даже если
# подключили другие (звук при этом всё равно переходит на новые).
PREFERRED_MICS="${VOICE_PTT_PREFERRED_MICS:-}"

# Имя + номер узла: номер меняется, даже если устройство пересоздано с тем же
# именем (смена Bluetooth-кодека/профиля, перезапуск WirePlumber).
current_source() {
  local name
  name="$(pactl get-default-source 2>/dev/null)" || return 0
  printf '%s#%s' "$name" "$(pactl list short sources | awk -v n="$name" '$2==n {print $1; exit}')"
}

# MAC-адреса Bluetooth-наушников, у которых сейчас есть микрофон.
bt_macs() {
  pactl list short sources 2>/dev/null | awk '$2 ~ /^bluez_input\./ { sub(/^bluez_input\./, "", $2); print $2 }' | sort -u
}

# Первый подключённый микрофон из PREFERRED_MICS, иначе пусто.
preferred_mac() {
  local mac
  for mac in $PREFERRED_MICS; do
    grep -qixF "$mac" <<<"$1" && { printf '%s' "$mac"; return; }
  done
}

# Фильтры шумоподавления RNNoise: denoise.<источник> из
# ~/.config/pipewire/filter-chain.conf.d/*-denoise.conf (filter-chain.service).
DENOISE_CONF_DIR="${HOME}/.config/pipewire/filter-chain.conf.d"

source_exists() {
  pactl list short sources | awk -v n="$1" '$2==n {f=1} END {exit !f}'
}

# Источник для микрофона: его фильтр denoise.<источник>, если он есть, иначе сам источник.
mic_source() {
  if source_exists "denoise.$1"; then printf '%s' "denoise.$1"; else printf '%s' "$1"; fi
}

# Фильтр удаляет себя, когда его микрофон пропадает (так устроен
# module-filter-chain), поэтому для вернувшихся наушников его пересоздаём
# перезапуском filter-chain.service, если для них есть конфиг.
ensure_denoise() {
  local i
  source_exists "denoise.$1" && return 0
  grep -qsF "\"denoise.$1\"" "$DENOISE_CONF_DIR"/*-denoise.conf || return 0
  echo "Recreating noise filter for $1."
  systemctl --user restart filter-chain.service
  for i in 1 2 3 4 5 6 7 8 9 10; do source_exists "denoise.$1" && return 0; sleep 0.5; done
}

# Если у микрофона по умолчанию есть фильтр, микрофоном становится фильтр
# (например, WirePlumber после отключения наушников вернул встроенный микрофон).
prefer_denoise() {
  local default
  default="$(pactl get-default-source 2>/dev/null)" || return 0
  [[ -n "$default" && "$default" != denoise.* ]] || return 0
  source_exists "denoise.$default" || return 0
  echo "Using noise filter denoise.${default} as the default mic."
  pactl set-default-source "denoise.$default"
}

# Последние подключённые наушники становятся звуком и микрофоном по умолчанию,
# чтобы при смене наушников не переключать устройства вручную; микрофон из
# PREFERRED_MICS, если подключён, важнее. Если появилось сразу несколько
# (перезапуск WirePlumber), выбор не меняется.
follow_new_headset() {
  local now_macs new mac mic sink
  now_macs="$(bt_macs)"
  new="$(comm -13 <(printf '%s\n' "$bt_known") <(printf '%s\n' "$now_macs") | sed '/^$/d')"
  bt_known="$now_macs"
  [[ -n "$new" && "$(wc -l <<<"$new")" -eq 1 ]] || return 0
  mac="$new"
  mic="$(preferred_mac "$now_macs")"
  mic="${mic:-$mac}"
  sink="$(pactl list short sinks | awk -v p="bluez_output.${mac//:/_}" 'index($2, p) == 1 { print $2; exit }')"
  if [[ "$mic" == "$mac" ]]; then
    echo "Headset ${mac} connected; making it the default mic${sink:+ and output}."
  else
    echo "Headset ${mac} connected; keeping preferred mic ${mic}${sink:+, switching output}."
  fi
  ensure_denoise "bluez_input.$mic"
  pactl set-default-source "$(mic_source "bluez_input.$mic")"
  [[ -n "$sink" ]] && pactl set-default-sink "$sink"
}

bt_known="$(bt_macs)"
# При запуске (например, загрузка без наушников) тоже берём фильтр, если он уже
# есть: событий о новых источниках может больше не быть.
start="$(current_source)"
prefer_denoise
last="$(current_source)"
if [[ "$last" != "$start" ]]; then
  echo "Default source changed at start: ${start:-none} -> ${last}; restarting ${SERVICE_NAME}."
  systemctl --user restart "$SERVICE_NAME"
fi
echo "Watching default audio source (now: ${last:-none}); will restart ${SERVICE_NAME} on change."

pactl subscribe | while IFS= read -r line; do
  case "$line" in
    *"on server"*|*"'remove' on source"*|*"'new' on source"*) ;;
    *) continue ;;
  esac
  sleep "$SETTLE"
  follow_new_headset
  prefer_denoise
  now="$(current_source)"
  if [[ -n "$now" && "$now" != *"#" && "$now" != "$last" ]]; then
    echo "Default source changed: ${last:-none} -> ${now}; restarting ${SERVICE_NAME}."
    last="$now"
    systemctl --user restart "$SERVICE_NAME"
  fi
done
