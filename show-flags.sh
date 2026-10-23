#!/bin/bash
# ============================================
# SHOW-FLAGS.SH - AFFICHAGE DES FLAGS
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

if [ ! -f "$CTF_DB_FILE" ]; then
    log_error "Base de données introuvable."
    exit 1
fi

print_banner "🔑 FLAGS DES CHALLENGES"

sqlite3 -header -column "$CTF_DB_FILE" <<EOF
.mode column
.headers on
.width 8 50 30
SELECT level AS "Niveau", flag AS "Flag", description AS "Description"
FROM challenges
ORDER BY level;
EOF