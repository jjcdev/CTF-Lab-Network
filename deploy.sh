#!/bin/bash
# ============================================
# DEPLOY.SH - ORCHESTRATEUR PRINCIPAL
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

# Initialisation des logs
mkdir -p "$CTF_LOG_DIR" "$CTF_PID_DIR" "$CTF_DATA_DIR" "$CTF_UPLOADS_DIR"
export CTF_LOG_FILE="$CTF_LOG_DIR/deploy-$(date +%Y%m%d-%H%M%S).log"

trap cleanup_on_error EXIT

# ============================================
# FONCTIONS
# ============================================

check_prerequisites() {
    log_step "Vérification des prérequis..."
    require_root
    require_command docker
    require_command node
    require_command caddy
    require_command dnsmasq
    require_command redis-cli
    require_command curl
    require_command sqlite3
    require_docker
    require_node

    if ! ip link show "$CTF_NET_INTERFACE" &> /dev/null; then
        log_warn "Interface $CTF_NET_INTERFACE introuvable. Interfaces disponibles :"
        ip -br link show
        log_error "Adaptez CTF_NET_INTERFACE dans $BACKEND_DIR/.env"
        exit 1
    fi

    log_success "Tous les prérequis sont satisfaits."
}

configure_dnsmasq() {
    log_step "Configuration de Dnsmasq..."

    local config_file="/etc/dnsmasq.d/ctf.conf"
    cat > "$config_file" <<EOF
# ============================================
# Configuration CTF Lab - Générée automatiquement
# $(date)
# ============================================

interface=$CTF_NET_INTERFACE
bind-interfaces
no-resolv

# Résolution wildcard *.ctf.local -> IP serveur
address=/$CTF_DOMAIN/$CTF_SERVER_IP
local=/$CTF_DOMAIN/

# Résolution des domaines des sites fictifs (*.lab)
address=/.lab/$CTF_SERVER_IP
local=/.lab/

# Configuration DHCP
dhcp-range=$CTF_DHCP_RANGE_START,$CTF_DHCP_RANGE_END,$CTF_NETMASK,12h
dhcp-option=option:router,$CTF_SERVER_IP
dhcp-option=option:dns-server,$CTF_SERVER_IP

# Journalisation
log-queries
log-dhcp
log-facility=$CTF_LOG_DIR/dnsmasq.log
EOF

    if systemctl is-active --quiet dnsmasq; then
        systemctl restart dnsmasq
        log_success "Dnsmasq redémarré."
    else
        systemctl start dnsmasq
        log_success "Dnsmasq démarré."
    fi
}

ensure_redis() {
    log_step "Vérification de Redis..."
    if ! systemctl is-active --quiet redis-server; then
        systemctl start redis-server
        log_success "Redis démarré."
    else
        log_info "Redis déjà actif."
    fi
}

install_backend_deps() {
    log_step "Installation des dépendances backend..."
    cd "$BACKEND_DIR"
    if [ ! -d "node_modules" ]; then
        npm install --production --silent
        log_success "Dépendances npm installées."
    else
        log_info "node_modules déjà présent."
    fi
    cd "$SCRIPT_DIR/.."
}

start_backend() {
    log_step "Démarrage du backend Node.js..."

    if [ -f "$CTF_PID_DIR/backend.pid" ]; then
        local old_pid
        old_pid=$(cat "$CTF_PID_DIR/backend.pid")
        if kill -0 "$old_pid" 2>/dev/null; then
            log_warn "Backend déjà actif (PID $old_pid). Arrêt préalable..."
            kill "$old_pid" 2>/dev/null || true
            sleep 2
        fi
        rm -f "$CTF_PID_DIR/backend.pid"
    fi

    cd "$BACKEND_DIR"
    nohup node --max-old-space-size="$CTF_NODE_MEM" server.js \
        > "$CTF_LOG_DIR/backend.log" 2>&1 &
    local pid=$!
    echo "$pid" > "$CTF_PID_DIR/backend.pid"
    cd "$SCRIPT_DIR/.."

    log_success "Backend démarré (PID $pid)."

    if ! wait_for_service "http://localhost:$CTF_BACKEND_PORT/api/v1/health" 30; then
        log_error "Le backend ne répond pas. Vérifiez $CTF_LOG_DIR/backend.log"
        exit 1
    fi
}

create_binome_environment() {
    local binome_num="$1"
    local binome_id
    binome_id=$(format_binome_id "$binome_num")
    local net_name="net-$CTF_BINOME_PREFIX-$binome_id"
    local subnet="$CTF_DOCKER_SUBNET_PREFIX.$binome_num.0/$CTF_DOCKER_SUBNET_MASK"
    local term_ip="$CTF_DOCKER_SUBNET_PREFIX.$binome_num.2"
    local target_ip="$CTF_DOCKER_SUBNET_PREFIX.$binome_num.3"
    local term_port=$((CTF_TTYD_BASE_PORT + binome_num))

    log_debug "Création environnement binôme $binome_id (subnet $subnet)..."

    if ! network_exists "$net_name"; then
        docker network create \
            --driver bridge \
            --internal \
            --subnet "$subnet" \
            --label ctf-lab=true \
            --label binome="$binome_id" \
            "$net_name" > /dev/null
        log_debug "  ✓ Réseau $net_name créé."
    else
        log_debug "  → Réseau $net_name existe déjà."
    fi

    local term_name="ctf-term-$binome_id"
    if ! container_exists "$term_name"; then
        docker run -d \
            --name "$term_name" \
            --network "$net_name" \
            --ip "$term_ip" \
            --memory="$CTF_TTYD_MEM" \
            --cpus="$CTF_TTYD_CPU" \
            --restart unless-stopped \
            --label ctf-lab=true \
            --label binome="$binome_id" \
            --label role=terminal \
            -p "127.0.0.1:$term_port:7681" \
            tsl0922/ttyd:alpine \
            ttyd -p 7681 -W bash -c "PS1='$CTF_BINOME_PREFIX-$binome_id@ctf-lab:\w\$ ' exec bash" > /dev/null
        log_debug "  ✓ Terminal $term_name démarré (port $term_port)."
    else
        log_debug "  → Terminal $term_name existe déjà."
    fi

    local target_name="ctf-target-$binome_id"
    if ! container_exists "$target_name"; then
        docker run -d \
            --name "$target_name" \
            --network "$net_name" \
            --ip "$target_ip" \
            --memory="$CTF_TARGET_MEM" \
            --cpus="$CTF_TARGET_CPU" \
            --restart unless-stopped \
            --label ctf-lab=true \
            --label binome="$binome_id" \
            --label role=target \
            nginx:alpine > /dev/null
        log_debug "  ✓ Cible $target_name démarrée."
    else
        log_debug "  → Cible $target_name existe déjà."
    fi

    echo "term-$binome_id.$CTF_DOMAIN {
    reverse_proxy localhost:$term_port
}"
}

configure_caddy() {
    log_step "Génération de la configuration Caddy..."

    local caddyfile="$BACKEND_DIR/Caddyfile"
    local caddyfile_tmp="${caddyfile}.tmp"

    cat > "$caddyfile_tmp" <<EOF
# ============================================
# Caddyfile - Généré automatiquement par deploy.sh
# $(date)
# ============================================
{
    admin off
    auto_https off
}

$CTF_DOMAIN {
    reverse_proxy localhost:$CTF_BACKEND_PORT
}

# ============================================
# Routes des terminaux par binôme
# ============================================
EOF

    for i in $(seq 1 "$CTF_MAX_BINOMES"); do
        create_binome_environment "$i" >> "$caddyfile_tmp"
        echo "" >> "$caddyfile_tmp"
    done

    mv "$caddyfile_tmp" "$caddyfile"
    log_success "Caddyfile généré ($CTF_MAX_BINOMES binômes configurés)."

    if ! caddy validate --config "$caddyfile" &> /dev/null; then
        log_error "Configuration Caddy invalide !"
        caddy validate --config "$caddyfile"
        exit 1
    fi

    if pgrep -f "caddy run" > /dev/null; then
        caddy reload --config "$caddyfile" --address localhost:2019 2>/dev/null || true
        log_success "Caddy rechargé."
    else
        nohup caddy run --config "$caddyfile" \
            > "$CTF_LOG_DIR/caddy.log" 2>&1 &
        echo $! > "$CTF_PID_DIR/caddy.pid"
        log_success "Caddy démarré."
    fi
}

print_summary() {
    print_banner "🎉 DÉPLOIEMENT TERMINÉ AVEC SUCCÈS"
    log_info "URL principale  : http://$CTF_DOMAIN"
    log_info "Backend         : http://localhost:$CTF_BACKEND_PORT"
    log_info "Binômes créés   : $CTF_MAX_BINOMES"
    log_info "Logs            : $CTF_LOG_DIR/"
    log_info ""
    log_info "Commandes utiles :"
    log_info "  ./scripts/status.sh   # État du lab"
    log_info "  ./scripts/stop.sh     # Arrêt propre"
    log_info "  ./scripts/ban.sh MAC  # Bannir un client"
}

# ============================================
# EXÉCUTION PRINCIPALE
# ============================================
main() {
    print_banner "🚀 DÉMARRAGE DU DÉPLOIEMENT CTF LAB"

    check_prerequisites
    configure_dnsmasq
    ensure_redis
    install_backend_deps
    start_backend
    configure_caddy
    print_summary
}

main "$@"