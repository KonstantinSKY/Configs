#!/usr/bin/env bash
# Remove old Codex package releases, keeping the current one, the one before it,
# and any newer one (a downloaded update that may not be active yet).
#
# Codex keeps every downloaded release under
#   <CODEX_HOME>/packages/<package>/releases/<version>-<target>/
# and never deletes old app-server-daemon releases (~0.5 GB each, per account).
# Only binaries live there; sessions, history and auth are elsewhere in CODEX_HOME.
#
# Usage: prune-releases.sh [--dry-run] CODEX_HOME...
# A package is skipped when its `current` link is missing or broken, or when
# another process holds its install.lock. A release is never removed while a
# running process executes from it.
set -euo pipefail

dry_run=0
if [ "${1:-}" = "--dry-run" ]; then dry_run=1; shift; fi

running="$(for exe in /proc/[0-9]*/exe; do readlink "$exe" 2>/dev/null || true; done)"
freed_kb=0

for home in "$@"; do
	[ -d "$home/packages" ] || continue
	for pkg in "$home"/packages/*/; do
		pkg="${pkg%/}"
		releases="$pkg/releases"
		[ -d "$releases" ] || continue
		current="$(readlink "$pkg/current" 2>/dev/null || true)"
		current="$(basename "$current")"
		if [ -z "$current" ] || [ ! -d "$releases/$current" ]; then
			echo "⚠️  skip $pkg: no valid current link"
			continue
		fi
		exec 9>>"$pkg/install.lock"
		if ! flock -n 9; then
			echo "⚠️  skip $pkg: install in progress"
			exec 9>&-
			continue
		fi
		# Versions sorted before the one preceding current. Newer ones may be a
		# downloaded update that is not active yet, so they stay.
		older="$(ls -1 "$releases" | sort -V | awk -v c="$current" '$0 == c { exit } { print }' | head -n -1)"
		for version in $older; do
			dir="$releases/$version"
			if grep -q -F "$dir/" <<<"$running"; then
				echo "⚠️  keep $dir: in use"
				continue
			fi
			kb="$(du -sk "$dir" | cut -f1)"
			if [ "$dry_run" = 1 ]; then
				echo "would remove $dir ($((kb / 1024)) MB)"
			else
				rm -rf -- "$dir"
				echo "🗑️  $dir ($((kb / 1024)) MB)"
			fi
			freed_kb=$((freed_kb + kb))
		done
		exec 9>&-
	done
done

verb="freed"; [ "$dry_run" = 1 ] && verb="would free"
echo "✅ codex releases: $verb $((freed_kb / 1024)) MB"
