#!/bin/bash
# ============================================
# MONITOR-RESOURCES.SH - SURVEILLANCE TEMPS RÉEL
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

INTERVAL="${1:-5}"

print_banner "📊 MONITORING DES RESSOURCES (Ctrl+C pour arrêter)"
log_info "Intervalle : ${INTERVAL}s"

while true; do
    clear
    echo -e "${COLOR_CYAN}${COLOR_BOLD}═══════════════════════════════════════════════════════════${COLOR_RESET}"
    echo -e "${COLOR_CYAN}${COLOR_BOLD}  📊 MONITORING CTF LAB - $(date '+%H:%M:%S')${COLOR_RESET}"
    echo -e "${COLOR_CYAN}${COLOR_BOLD}═══════════════════════════════════════════════════════════${COLOR_RESET}"
    echo ""

    # CPU global
    cpu_usage=$(top -bn1 | grep "Cpu(s)" | awk '{print $2}' | cut -d'%' -f1)
    echo -e "${COLOR_BOLD}💻 CPU GLOBAL: ${cpu_usage}%${COLOR_RESET}"
    echo ""

    # RAM globale
    free -m | awk 'NR==2{printf "💾 RAM: %s/%sMB (%.1f%%)\n", $3,$2,$3*100/$2}'
    echo ""

    # Température (si disponible)
    if command -v sensors &> /dev/null; then
        echo -e "${COLOR_BOLD}🌡️ TEMPÉRATURE:${COLOR_RESET}"
        sensors 2>/dev/null | grep -E "Core|Package" | head -4
        echo ""
    fi

    # Top 5 conteneurs par CPU
    echo -e "${COLOR_BOLD}🐳 TOP 5 CONTENEURS (CPU)${COLOR_RESET}"
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}" 2>/dev/null | head -6
    echo ""

    # Top 5 conteneurs par RAM
    echo -e "${COLOR_BOLD}🐳 TOP 5 CONTENEURS (RAM)${COLOR_RESET}"
    docker stats --no-stream --format "table {{.Name}}\t{{.MemUsage}}\t{{.MemPerc}}" 2>/dev/null | \
        tail -n +2 | sort -k3 -hr | head -5 | awk 'BEGIN{print "NAME\t\tMEM USAGE\tMEM %"}{print}'
    echo ""

    # Connexions
    echo -e "${COLOR_BOLD}🔌 CONNEXIONS${COLOR_RESET}"
    leases_count=0
    if [ -f /var/lib/misc/dnsmasq.leases ]; then
        leases_count=$(wc -l < /var/lib/misc/dnsmasq.leases)
    fi
    echo "  DHCP leases : $leases_count"
    tcp_count=$(ss -t 2>/dev/null | wc -l)
    echo "  Connexions TCP : $tcp_count"
    echo ""

    # Redis
    if redis-cli ping &> /dev/null; then
        redis_mem=$(redis-cli info memory 2>/dev/null | grep "used_memory_human" | cut -d: -f2 | tr -d '\r')
        redis_keys=$(redis-cli dbsize 2>/dev/null)
        echo -e "${COLOR_BOLD}🔴 REDIS${COLOR_RESET}"
        echo "  Mémoire utilisée : $redis_mem"
        echo "  Clés en base     : $redis_keys"
        echo ""
    fi

    # Alertes
    if (( $(echo "$cpu_usage > 80" | bc -l 2>/dev/null || echo 0) )); then
        echo -e "${COLOR_RED}${COLOR_BOLD}⚠️  ALERTE: CPU élevé (>80%)${COLOR_RESET}"
    fi

    sleep "$INTERVAL"
done