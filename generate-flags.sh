#!/bin/bash
# ============================================
# GENERATE-FLAGS.SH - GÉNÉRATION DE FLAGS
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

print_banner "🔑 GÉNÉRATION DES FLAGS"

if [ ! -f "$CTF_DB_FILE" ]; then
    log_error "Base de données introuvable. Lancez d'abord deploy.sh"
    exit 1
fi

# Vérifier que la table challenges existe
if ! sqlite3 "$CTF_DB_FILE" "SELECT name FROM sqlite_master WHERE type='table' AND name='challenges';" | grep -q "challenges"; then
    log_error "Table 'challenges' inexistante. Démarrez d'abord le backend."
    exit 1
fi

# Créer la table si elle n'existe pas
sqlite3 "$CTF_DB_FILE" <<EOF
CREATE TABLE IF NOT EXISTS challenges (
    id TEXT PRIMARY KEY,
    level INTEGER NOT NULL UNIQUE,
    flag TEXT NOT NULL,
    description TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);
EOF

# Génération de 10 flags aléatoires
log_step "Génération de 10 flags aléatoires..."

for level in {1..10}; do
    random_part=$(openssl rand -hex 8)
    flag="FLAG{L${level}_${random_part}}"

    sqlite3 "$CTF_DB_FILE" "INSERT OR REPLACE INTO challenges (level, flag, description) VALUES ($level, '$flag', 'Challenge niveau $level');"

    log_info "  Niveau $level: $flag"
done

log_success "Flags générés avec succès."
log_info ""
log_info "Pour les afficher :"
log_info "  sudo ./scripts/show-flags.sh"