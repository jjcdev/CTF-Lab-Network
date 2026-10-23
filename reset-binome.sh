#!/bin/bash
# ============================================
# RESET-BINOME.SH - RÉINITIALISATION UNITAIRE
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

if [ -z "${1:-}" ]; then
    echo "Usage: sudo $0 <NUMERO_BINOME> [--reset-db]"
    echo "Exemples:"
    echo "  sudo $0 1              # Reset conteneurs uniquement"
    echo "  sudo $0 01 --reset-db  # Reset conteneurs + progression BDD"
    exit 1
fi

BINOME_NUM=$(printf "%d" "$1" 2>/dev/null || { log_error "Numéro invalide"; exit 1; })
BINOME_ID=$(format_binome_id "$BINOME_NUM")
RESET_DB="${2:-}"

if [ "$BINOME_NUM" -lt 1 ] || [ "$BINOME_NUM" -gt "$CTF_MAX_BINOMES" ]; then
    log_error "Numéro de binôme hors limites (1-$CTF_MAX_BINOMES)"
    exit 1
fi

TEAM_ID="$CTF_BINOME_PREFIX-$BINOME_ID"

print_banner "🔄 RÉINITIALISATION DU BINÔME $BINOME_ID"

# 1. Redémarrage des conteneurs
for role in term target; do
    local container="ctf-$role-$BINOME_ID"
    if container_exists "$container"; then
        docker restart "$container" > /dev/null
        log_success "Conteneur $container redémarré."
    else
        log_warn "Conteneur $container introuvable."
    fi
done

# 2. Nettoyage des fichiers uploadés du binôme
if [ -d "$CTF_UPLOADS_DIR" ]; then
    find "$CTF_UPLOADS_DIR" -name "*$TEAM_ID*" -type f -delete 2>/dev/null || true
    log_info "Fichiers uploadés du binôme nettoyés."
fi

# 3. Reset de la progression en BDD (optionnel)
if [ "$RESET_DB" = "--reset-db" ]; then
    if [ -f "$CTF_DB_FILE" ] && command -v sqlite3 &> /dev/null; then
        sqlite3 "$CTF_DB_FILE" "DELETE FROM submissions WHERE team_id='$TEAM_ID';"
        sqlite3 "$CTF_DB_FILE" "DELETE FROM hint_unlocks WHERE team_id='$TEAM_ID';"
        sqlite3 "$CTF_DB_FILE" "DELETE FROM challenge_starts WHERE team_id='$TEAM_ID';"
        sqlite3 "$CTF_DB_FILE" "DELETE FROM osint_proof_submissions WHERE team_id='$TEAM_ID';"
        log_success "Progression BDD effacée pour $TEAM_ID."

        # Invalider le cache Redis
        if redis-cli ping &> /dev/null; then
            redis-cli DEL "scoreboard:mountain" "scoreboard:leaderboard" > /dev/null
            log_info "Cache scoreboard invalidé."
        fi
    fi
fi

# 4. Invalider les tokens WS du binôme
if redis-cli ping &> /dev/null; then
    redis-cli DEL "ws:token:team-$BINOME_ID" > /dev/null 2>&1 || true
fi

print_banner "✅ BINÔME $BINOME_ID RÉINITIALISÉ"