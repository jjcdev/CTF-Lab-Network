#!/bin/bash
# ============================================
# RESET-ALL.SH - RÉINITIALISATION COMPLÈTE
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

print_banner "⚠️  RÉINITIALISATION COMPLÈTE DU CTF LAB"

log_warn "Cette opération va :"
log_warn "  - Arrêter tous les services"
log_warn "  - Supprimer tous les conteneurs CTF"
log_warn "  - Supprimer tous les réseaux CTF"
log_warn "  - Vider la base de données"
log_warn "  - Vider le cache Redis"
log_warn "  - Supprimer les uploads"
log_warn "  - Conserver les logs et backups"
echo ""

if ! confirm "Êtes-vous sûr ? Cette action est IRRÉVERSIBLE"; then
    log_info "Opération annulée."
    exit 0
fi

# 1. Arrêt des services
log_step "Arrêt des services..."
"$SCRIPT_DIR/stop.sh" || true

# 2. Suppression de la BDD
if [ -f "$CTF_DB_FILE" ]; then
    rm -f "$CTF_DB_FILE"
    rm -f "${CTF_DB_FILE}-wal" "${CTF_DB_FILE}-shm"
    log_success "Base de données supprimée."
fi

# 3. Flush Redis
if redis-cli ping &> /dev/null; then
    redis-cli FLUSHALL > /dev/null
    log_success "Redis vidé."
fi

# 4. Suppression des uploads
if [ -d "$CTF_UPLOADS_DIR" ]; then
    rm -rf "$CTF_UPLOADS_DIR"/*
    log_success "Uploads supprimés."
fi

# 5. Suppression des PID files
rm -rf "$CTF_PID_DIR"/*
log_success "PID files supprimés."

# 6. Nettoyage Docker
docker system prune -af --filter "label=ctf-lab=true" > /dev/null
log_success "Docker nettoyé."

print_banner "✅ CTF LAB COMPLÈTEMENT RÉINITIALISÉ"
log_info "Vous pouvez maintenant relancer: sudo ./scripts/deploy.sh"