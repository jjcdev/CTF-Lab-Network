#!/bin/bash
# ============================================
# STOP.SH - ARRÊT PROPRE
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

print_banner "🛑 ARRÊT DU CTF LAB"

# 1. Arrêt de Caddy
if [ -f "$CTF_PID_DIR/caddy.pid" ]; then
    if kill -0 "$(cat "$CTF_PID_DIR/caddy.pid")" 2>/dev/null; then
        kill "$(cat "$CTF_PID_DIR/caddy.pid")" 2>/dev/null || true
        log_success "Caddy arrêté."
    fi
    rm -f "$CTF_PID_DIR/caddy.pid"
else
    log_info "Caddy non actif."
fi

# 2. Arrêt du backend
if [ -f "$CTF_PID_DIR/backend.pid" ]; then
    if kill -0 "$(cat "$CTF_PID_DIR/backend.pid")" 2>/dev/null; then
        kill "$(cat "$CTF_PID_DIR/backend.pid")" 2>/dev/null || true
        log_success "Backend arrêté."
    fi
    rm -f "$CTF_PID_DIR/backend.pid"
else
    log_info "Backend non actif."
fi

# 3. Suppression des conteneurs CTF
log_step "Arrêt des conteneurs Docker..."
container_count=$(docker ps -a --filter "label=ctf-lab=true" -q | wc -l)
if [ "$container_count" -gt 0 ]; then
    docker ps -a --filter "label=ctf-lab=true" -q | xargs -r docker rm -f > /dev/null
    log_success "$container_count conteneur(s) supprimé(s)."
else
    log_info "Aucun conteneur CTF actif."
fi

# 4. Suppression des réseaux CTF
log_step "Suppression des réseaux Docker..."
network_count=$(docker network ls --filter "label=ctf-lab=true" -q | wc -l)
if [ "$network_count" -gt 0 ]; then
    docker network ls --filter "label=ctf-lab=true" -q | xargs -r docker network rm > /dev/null
    log_success "$network_count réseau(x) supprimé(s)."
else
    log_info "Aucun réseau CTF actif."
fi

# 5. Option : arrêt de dnsmasq
if systemctl is-active --quiet dnsmasq && [ -f /etc/dnsmasq.d/ctf.conf ]; then
    if confirm "Arrêter également dnsmasq et supprimer sa config ?"; then
        systemctl stop dnsmasq
        rm -f /etc/dnsmasq.d/ctf.conf
        log_success "Dnsmasq arrêté et config supprimée."
    else
        log_info "Dnsmasq conservé."
    fi
fi

# 6. Option : arrêt de Redis
if systemctl is-active --quiet redis-server; then
    if confirm "Arrêter également Redis ?"; then
        systemctl stop redis-server
        log_success "Redis arrêté."
    else
        log_info "Redis conservé."
    fi
fi

print_banner "✅ CTF LAB ARRÊTÉ PROPREMENT"