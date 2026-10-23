#!/bin/bash
# ============================================
# CLIENTS.SH - LISTE DES CLIENTS CONNECTÉS
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

print_banner "👥 CLIENTS CONNECTÉS AU CTF LAB"

# 1. Baux DHCP actifs
echo -e "${COLOR_BOLD}📋 BAUX DHCP ACTIFS${COLOR_RESET}"
echo "--------------------------------------------"
if [ -f /var/lib/misc/dnsmasq.leases ]; then
    printf "%-20s %-20s %-20s %s\n" "TIMESTAMP" "MAC" "IP" "HOSTNAME"
    echo "--------------------------------------------"
    while read -r timestamp mac ip hostname _; do
        date_str=$(date -d "@$timestamp" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "$timestamp")
        printf "%-20s %-20s %-20s %s\n" "$date_str" "$mac" "$ip" "$hostname"
    done < /var/lib/misc/dnsmasq.leases
else
    log_warn "Fichier de leases introuvable."
fi
echo ""

# 2. Table ARP
echo -e "${COLOR_BOLD}🌐 TABLE ARP (Layer 2)${COLOR_RESET}"
echo "--------------------------------------------"
printf "%-20s %-20s %-10s %s\n" "IP" "MAC" "STATE" "INTERFACE"
echo "--------------------------------------------"
ip neighbor show dev "$CTF_NET_INTERFACE" 2>/dev/null | while read -r ip _ mac _ dev state _; do
    if [ -n "$ip" ] && [ "$ip" != "dev" ]; then
        printf "%-20s %-20s %-10s %s\n" "$ip" "${mac:-INCOMPLET}" "${state:-UNKNOWN}" "$dev"
    fi
done
echo ""

# 3. Comptage
total_clients=$(ip neighbor show dev "$CTF_NET_INTERFACE" 2>/dev/null | grep -cE "REACHABLE|STALE" || echo 0)
echo -e "${COLOR_BOLD}📊 TOTAL: $total_clients client(s) actif(s)${COLOR_RESET}"