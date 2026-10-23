#!/bin/bash
# ============================================
# RESTORE-DB.SH - RESTAURATION DE LA BASE
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

print_banner "🔄 RESTAURATION DE LA BASE DE DONNÉES"

if [ -z "${1:-}" ]; then
    echo "Usage: sudo $0 <FICHIER_BACKUP>"
    echo ""
    echo "Backups disponibles:"
    ls -lh "$PROJECT_ROOT/backups/"ctf-db-*.db 2>/dev/null | awk '{print "  " $9 " (" $5 ") - " $6" "$7" "$8}' || echo "  Aucun backup trouvé"
    exit 1
fi

BACKUP_FILE="$1"

if [ ! -f "$BACKUP_FILE" ]; then
    log_error "Fichier introuvable: $BACKUP_FILE"
    exit 1
fi

log_warn "⚠️  ATTENTION: Cette opération va écraser la base de données actuelle!"
if ! confirm "Continuer ?"; then
    log_info "Opération annulée."
    exit 0
fi

# 1. Arrêt du backend
if [ -f "$CTF_PID_DIR/backend.pid" ]; then
    log_step "Arrêt du backend..."
    kill "$(cat "$CTF_PID_DIR/backend.pid")" 2>/dev/null || true
    sleep 2
fi

# 2. Backup de sécurité de l'actuelle
if [ -f "$CTF_DB_FILE" ]; then
    cp "$CTF_DB_FILE" "$CTF_DB_FILE.before-restore"
    log_success "Ancienne BDD sauvegardée: $CTF_DB_FILE.before-restore"
fi

# 3. Restauration
cp "$BACKUP_FILE" "$CTF_DB_FILE"
log_success "Base de données restaurée depuis: $BACKUP_FILE"

# 4. Vérification intégrité
if sqlite3 "$CTF_DB_FILE" "PRAGMA integrity_check;" 2>/dev/null | grep -q "ok"; then
    log_success "Intégrité vérifiée."
else
    log_warn "Intégrité suspecte, mais restauration effectuée."
fi

# 5. Redémarrage du backend
log_step "Redémarrage du backend..."
cd "$BACKEND_DIR"
nohup node --max-old-space-size="$CTF_NODE_MEM" server.js \
    > "$CTF_LOG_DIR/backend.log" 2>&1 &
echo $! > "$CTF_PID_DIR/backend.pid"
cd "$SCRIPT_DIR/.."

if wait_for_service "http://localhost:$CTF_BACKEND_PORT/api/v1/health" 30; then
    log_success "Backend redémarré (PID $(cat "$CTF_PID_DIR/backend.pid"))."
else
    log_error "Le backend ne répond pas après restauration."
    exit 1
fi

print_banner "✅ RESTAURATION TERMINÉE"