#!/bin/bash
# ============================================
# UNBAN.SH - DÉBANNISSEMENT PAR ADRESSE MAC
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

if [ -z "${1:-}" ]; then
    echo "Usage: sudo $0 <ADRESSE_MAC>"
    exit 1
fi

MAC="${1,,}"

if ! [[ "$MAC" =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]]; then
    log_error "Format MAC invalide."
    exit 1
fi

if ! iptables -C INPUT -m mac --mac-source "$MAC" -j DROP 2>/dev/null; then
    log_warn "$MAC n'est pas banni."
    exit 0
fi

iptables -D INPUT -m mac --mac-source "$MAC" -j DROP
iptables -D FORWARD -m mac --mac-source "$MAC" -j DROP

echo "$(date '+%Y-%m-%d %H:%M:%S') | UNBAN | $MAC" >> "$CTF_LOG_DIR/bans.log"

log_success "$MAC est réhabilité."