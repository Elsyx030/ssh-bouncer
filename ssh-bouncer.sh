#!/bin/bash

set -uo pipefail

# Pfade relativ zum Projekt-Root bestimmen (egal von wo das Skript gestartet wird)
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname -- "$SCRIPT_DIR")"
WHITELIST_FILE="$PROJECT_ROOT/config/whitelist.txt"
LOG_DIR="$PROJECT_ROOT/logs"

LIMIT=20
SHOW_WHITELISTED=false

trennlinie() {
	echo "=========================================="
}

usage() {
	cat <<EOF
Verwendung: $(basename "$0") [Optionen]

Optionen:
  -n ZAHL     Anzahl der Top-IPs anzeigen (Standard: $LIMIT)
  -a          Auch Whitelist-IPs im Ranking anzeigen
  -h          Diese Hilfe anzeigen
EOF
}

parse_args() {
	while getopts ":n:ah" opt; do
		case "$opt" in
			n)
				if [[ "$OPTARG" =~ ^[0-9]+$ ]] && [[ "$OPTARG" -gt 0 ]]; then
					LIMIT="$OPTARG"
				else
					echo "Fehler: -n erwartet eine Zahl größer 0." >&2
					exit 1
				fi
				;;
			a)
				SHOW_WHITELISTED=true
				;;
			h)
				usage
				exit 0
				;;
			:)
				echo "Fehler: Option -$OPTARG benötigt ein Argument." >&2
				usage >&2
				exit 1
				;;
			\?)
				echo "Fehler: Unbekannte Option -$OPTARG." >&2
				usage >&2
				exit 1
				;;
		esac
	done
}

# Log-Quelle automatisch erkennen (journalctl oder auth.log)
read_auth_logs() {
	if command -v journalctl >/dev/null 2>&1; then
		if journalctl -u ssh --no-pager -n 1 >/dev/null 2>&1 && [[ -n "$(journalctl -u ssh --no-pager -n 1 2>/dev/null)" ]]; then
			journalctl -u ssh --no-pager --output=short-iso 2>/dev/null
			return 0
		elif journalctl -u sshd --no-pager -n 1 >/dev/null 2>&1; then
			journalctl -u sshd --no-pager --output=short-iso 2>/dev/null
			return 0
		fi
	fi

	if [[ -r /var/log/auth.log ]]; then
		cat /var/log/auth.log
		return 0
	elif [[ -r /var/log/secure ]]; then
		cat /var/log/secure
		return 0
	fi

	echo "Fehler: Keine lesbare SSH-Logquelle gefunden (journalctl oder auth.log/secure)." >&2
	return 1
}

is_whitelisted() {
	local ip="$1"

	[[ -f "$WHITELIST_FILE" ]] || return 1

	while IFS= read -r entry || [[ -n "$entry" ]]; do
		# Kommentare und Leerzeilen ignorieren
		entry="${entry%%#*}"
		entry="$(echo "$entry" | xargs)"
		[[ -z "$entry" ]] && continue

		if [[ "$ip" == "$entry" ]]; then
			return 0
		fi
	done < "$WHITELIST_FILE"

	return 1
}

analyze_failed_logins() {
	local raw_logs
	raw_logs="$(read_auth_logs)" || return 1

	# Typische fehlgeschlagene SSH-Versuche filtern und IPv4-Adressen extrahieren
	local ips
	ips="$(printf '%s\n' "$raw_logs" \
		| grep -E "Failed password|Invalid user|authentication failure|Connection closed by authenticating user|maximum authentication attempts exceeded" \
		| grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' || true)"

	if [[ -z "$ips" ]]; then
		echo "Keine fehlgeschlagenen SSH-Login-Versuche gefunden."
		return 0
	fi

	trennlinie
	echo "Top $LIMIT fehlgeschlagene SSH-IPs"
	trennlinie
	printf "%-8s %-18s %s\n" "VERSUCHE" "IP-ADRESSE" "STATUS"
	trennlinie

	local shown=0
	while read -r count ip; do
		[[ -z "$ip" ]] && continue

		local status="FREMD"
		if is_whitelisted "$ip"; then
			status="WHITELIST"
			if [[ "$SHOW_WHITELISTED" != true ]]; then
				continue
			fi
		fi

		printf "%-8s %-18s %s\n" "$count" "$ip" "$status"
		shown=$((shown + 1))

		if [[ "$shown" -ge "$LIMIT" ]]; then
			break
		fi
	done < <(printf '%s\n' "$ips" | sort | uniq -c | sort -nr)

	trennlinie
}

main() {
	parse_args "$@"
	analyze_failed_logins
}

main "$@"
