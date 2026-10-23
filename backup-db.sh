#!/bin/bash
# ============================================
# BACKUP-DB.SH - SAUVEGARDE DE LA BASE
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

BACKUP_DIR="$PROJECT_ROOT/backups"
mkdir -p "$BACKUP_DIR"

TIMESTAMP=$(date +%Y%m%d-%H%M%S)
BACKUP_FILE="$BACKUP_DIR/ctf-db-$TIMESTAMP.db"

print_banner "💾 SAUVEGARDE DE LA BASE DE DONNÉES"

if [ ! -f "$CTF_DB_FILE" ]; then
    log_error "Base de données introuvable: $CTF_DB_FILE"
    exit 1
fi

# Copie sécurisée via SQLite .backup (évite les corruptions)
if command -v sqlite3 &> /dev/null; then
    sqlite3 "$CTF_DB_FILE" ".backup '$BACKUP_FILE'"
    log_info "Sauvegarde via SQLite .backup"
else
    cp "$CTF_DB_FILE" "$BACKUP_FILE"
    log_info "Sauvegarde via copie directe"
fi

# Test d'intégrité
if sqlite3 "$BACKUP_FILE" "PRAGMA integrity_check;" 2>/dev/null | grep -q "ok"; then
    log_success "Sauvegarde réussie: $BACKUP_FILE"
    log_info "  Taille: $(du -h "$BACKUP_FILE" | cut -f1)"
else
    log_error "Échec de la vérification d'intégrité!"
    rm -f "$BACKUP_FILE"
    exit 1
fi

# Rotation : garder les 10 derniers backups
cd "$BACKUP_DIR"
ls -t ctf-db-*.db 2>/dev/null | tail -n +11 | xargs -r rm --
log_info "Rotation effectuée (10 derniers conservés)."

# Sauvegarde Redis (optionnel)
if command -v redis-cli &> /dev/null && redis-cli ping &> /dev/null; then
    REDIS_BACKUP="$BACKUP_DIR/ctf-redis-$TIMESTAMP.rdb"
    if redis-cli BGSAVE 2>/dev/null; then
        sleep 2
        local redis_dir
        redis_dir=$(redis-cli CONFIG GET dir 2>/dev/null | tail -1)
        if [ -f "$redis_dir/dump.rdb" ]; then
            cp "$redis_dir/dump.rdb" "$REDIS_BACKUP"
            log_success "Redis sauvegardé: $REDIS_BACKUP"
        fi
    fi
fi

print_banner "✅ SAUVEGARDE TERMINÉE"