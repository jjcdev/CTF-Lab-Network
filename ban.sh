#!/bin/bash
# ============================================
# BAN.SH - BANNISSEMENT PAR ADRESSE MAC
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

if [ -z "${1:-}" ]; then
    echo "Usage: sudo $0 <ADRESSE_MAC> [raison]"
    echo "Exemple: sudo $0 aa:bb:cc:dd:ee:ff 'Tentative de triche'"
    exit 1
fi

MAC="${1,,}"
REASON="${2:-Non spécifiée}"

# Validation du format MAC
if ! [[ "$MAC" =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]]; then
    log_error "Format MAC invalide. Attendu: xx:xx:xx:xx:xx:xx"
    exit 1
fi

# Vérification si déjà banni
if iptables -C INPUT -m mac --mac-source "$MAC" -j DROP 2>/dev/null; then
    log_warn "$MAC est déjà banni."
    exit 0
fi

print_banner "🚫 BANNISSEMENT"
log_info "Adresse MAC : $MAC"
log_info "Raison      : $REASON"

iptables -A INPUT -m mac --mac-source "$MAC" -j DROP
iptables -A FORWARD -m mac --mac-source "$MAC" -j DROP

# Journalisation
mkdir -p "$CTF_LOG_DIR"
echo "$(date '+%Y-%m-%d %H:%M:%S') | BAN | $MAC | $REASON" >> "$CTF_LOG_DIR/bans.log"

log_success "$MAC est maintenant bloqué."