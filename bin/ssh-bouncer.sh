#!/bin/bash

set -uo pipefail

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
