#!/bin/bash
# ============================================
# STATUS.SH - DIAGNOSTIC COMPLET
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

print_banner "📊 ÉTAT DU CTF LAB"

# ============================================
# 1. SERVICES PRINCIPAUX
# ============================================
echo -e "${COLOR_BOLD}🔧 SERVICES PRINCIPAUX${COLOR_RESET}"
echo "--------------------------------------------"

# Backend
if [ -f "$CTF_PID_DIR/backend.pid" ] && kill -0 "$(cat "$CTF_PID_DIR/backend.pid")" 2>/dev/null; then
    echo -e "  Backend Node.js    : ${COLOR_GREEN}● ACTIF${COLOR_RESET} (PID $(cat "$CTF_PID_DIR/backend.pid"))"
else
    echo -e "  Backend Node.js    : ${COLOR_RED}● INACTIF${COLOR_RESET}"
fi

# Caddy
if pgrep -f "caddy run" > /dev/null; then
    echo -e "  Caddy              : ${COLOR_GREEN}● ACTIF${COLOR_RESET}"
else
    echo -e "  Caddy              : ${COLOR_RED}● INACTIF${COLOR_RESET}"
fi

# Dnsmasq
if systemctl is-active --quiet dnsmasq; then
    echo -e "  Dnsmasq            : ${COLOR_GREEN}● ACTIF${COLOR_RESET}"
else
    echo -e "  Dnsmasq            : ${COLOR_RED}● INACTIF${COLOR_RESET}"
fi

# Redis
if systemctl is-active --quiet redis-server; then
    local redis_info
    redis_info=$(redis-cli info server 2>/dev/null | grep -E "redis_version|uptime_in_days" | head -2 | tr '\n' ' ')
    echo -e "  Redis              : ${COLOR_GREEN}● ACTIF${COLOR_RESET} ($redis_info)"
else
    echo -e "  Redis              : ${COLOR_RED}● INACTIF${COLOR_RESET}"
fi

echo ""

# ============================================
# 2. CONTENEURS DOCKER
# ============================================
echo -e "${COLOR_BOLD}🐳 CONTENEURS DOCKER${COLOR_RESET}"
echo "--------------------------------------------"
total_containers=$(docker ps -a --filter "label=ctf-lab=true" 2>/dev/null | tail -n +2 | wc -l)
running_containers=$(docker ps --filter "label=ctf-lab=true" 2>/dev/null | tail -n +2 | wc -l)
echo "  Total   : $total_containers"
echo "  Actifs  : $running_containers"
echo "  Arrêtés : $((total_containers - running_containers))"
echo ""

# ============================================
# 3. RÉSEAUX DOCKER
# ============================================
echo -e "${COLOR_BOLD}🌐 RÉSEAUX DOCKER ISOLÉS${COLOR_RESET}"
echo "--------------------------------------------"
network_count=$(docker network ls --filter "label=ctf-lab=true" 2>/dev/null | tail -n +2 | wc -l)
echo "  Nombre de réseaux : $network_count / $CTF_MAX_BINOMES"
docker network ls --filter "label=ctf-lab=true" --format "  {{.Name}} ({{.Driver}})" 2>/dev/null | head -20
if [ "$network_count" -gt 20 ]; then
    echo "  ... et $((network_count - 20)) autres"
fi
echo ""

# ============================================
# 4. RESSOURCES SYSTÈME
# ============================================
echo -e "${COLOR_BOLD}💻 RESSOURCES SYSTÈME${COLOR_RESET}"
echo "--------------------------------------------"
cpu_usage=$(top -bn1 | grep "Cpu(s)" | awk '{print $2}' | cut -d'%' -f1)
echo "  CPU   : ${cpu_usage}%"
free -m | awk 'NR==2{printf "  RAM   : %s/%sMB (%.1f%%)\n", $3,$2,$3*100/$2 }'
df -h "$BACKEND_DIR" | awk 'NR==2{printf "  DISQUE: %s/%s (%s utilisé)\n", $3,$2,$5 }'
echo ""

# ============================================
# 5. CONNECTIVITÉ
# ============================================
echo -e "${COLOR_BOLD}🔌 CONNECTIVITÉ${COLOR_RESET}"
echo "--------------------------------------------"
if curl -s -f -o /dev/null "http://localhost:$CTF_BACKEND_PORT/api/v1/health" 2>/dev/null; then
    echo -e "  Backend API        : ${COLOR_GREEN}● ACCESSIBLE${COLOR_RESET}"
    # Afficher l'état des services internes
    curl -s "http://localhost:$CTF_BACKEND_PORT/api/v1/health" 2>/dev/null | \
        grep -oE '"(database|redis|docker|websocket|scoreboard)":"(up|down|degraded)"' | \
        while read -r line; do
            service=$(echo "$line" | cut -d'"' -f2)
            status=$(echo "$line" | cut -d'"' -f4)
            if [ "$status" = "up" ]; then
                echo -e "    - $service : ${COLOR_GREEN}$status${COLOR_RESET}"
            else
                echo -e "    - $service : ${COLOR_RED}$status${COLOR_RESET}"
            fi
        done
else
    echo -e "  Backend API        : ${COLOR_RED}● INACCESSIBLE${COLOR_RESET}"
fi

if curl -s -f -o /dev/null "http://$CTF_DOMAIN" 2>/dev/null; then
    echo -e "  http://$CTF_DOMAIN : ${COLOR_GREEN}● ACCESSIBLE${COLOR_RESET}"
else
    echo -e "  http://$CTF_DOMAIN : ${COLOR_YELLOW}● NON RÉSOLU${COLOR_RESET} (depuis ce poste)"
fi
echo ""

# ============================================
# 6. BASE DE DONNÉES
# ============================================
echo -e "${COLOR_BOLD}🗄️  BASE DE DONNÉES${COLOR_RESET}"
echo "--------------------------------------------"
if [ -f "$CTF_DB_FILE" ]; then
    db_size=$(du -h "$CTF_DB_FILE" | cut -f1)
    echo "  Fichier : $CTF_DB_FILE ($db_size)"
    if command -v sqlite3 &> /dev/null; then
        users=$(sqlite3 "$CTF_DB_FILE" "SELECT COUNT(*) FROM users;" 2>/dev/null || echo "?")
        teams=$(sqlite3 "$CTF_DB_FILE" "SELECT COUNT(*) FROM teams WHERE dissolved_at IS NULL;" 2>/dev/null || echo "?")
        challenges=$(sqlite3 "$CTF_DB_FILE" "SELECT COUNT(*) FROM challenges;" 2>/dev/null || echo "?")
        submissions=$(sqlite3 "$CTF_DB_FILE" "SELECT COUNT(*) FROM submissions;" 2>/dev/null || echo "?")
        echo "  Users       : $users"
        echo "  Teams       : $teams"
        echo "  Challenges  : $challenges"
        echo "  Submissions : $submissions"
    fi
else
    echo -e "  ${COLOR_YELLOW}Base de données non initialisée${COLOR_RESET}"
fi
echo ""

# ============================================
# 7. LOGS RÉCENTS
# ============================================
echo -e "${COLOR_BOLD}📝 LOGS RÉCENTS (10 dernières lignes)${COLOR_RESET}"
echo "--------------------------------------------"
if [ -f "$CTF_LOG_DIR/backend.log" ]; then
    echo "  Backend:"
    tail -n 5 "$CTF_LOG_DIR/backend.log" 2>/dev/null | sed 's/^/    /'
else
    echo "  Aucun log backend."
fi
echo ""

print_banner "✅ DIAGNOSTIC TERMINÉ"