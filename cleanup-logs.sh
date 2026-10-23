#!/bin/bash
# ============================================
# CLEANUP-LOGS.SH - NETTOYAGE DES LOGS
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

RETENTION_DAYS="${1:-7}"

print_banner "🧹 NETTOYAGE DES LOGS"

log_info "Rétention : $RETENTION_DAYS jours"

# 1. Logs de déploiement
count=$(find "$CTF_LOG_DIR" -name "deploy-*.log" -type f -mtime +"$RETENTION_DAYS" 2>/dev/null | wc -l)
find "$CTF_LOG_DIR" -name "deploy-*.log" -type f -mtime +"$RETENTION_DAYS" -delete 2>/dev/null || true
log_success "$count ancien(s) log(s) de déploiement supprimé(s)."

# 2. Logs de bannissement (plus long : 30 jours)
find "$CTF_LOG_DIR" -name "bans.log.*" -type f -mtime +30 -delete 2>/dev/null || true

# 3. Rotation des logs actifs
for logfile in backend.log caddy.log dnsmasq.log combined.log error.log security.log; do
    if [ -f "$CTF_LOG_DIR/$logfile" ]; then
        size=$(du -m "$CTF_LOG_DIR/$logfile" 2>/dev/null | cut -f1)
        if [ "${size:-0}" -gt 10 ]; then
            mv "$CTF_LOG_DIR/$logfile" "$CTF_LOG_DIR/$logfile.$(date +%Y%m%d-%H%M%S)"
            touch "$CTF_LOG_DIR/$logfile"
            log_success "Rotation de $logfile (ancienne taille: ${size}MB)"
        fi
    fi
done

# 4. Nettoyage des anciens fichiers temporaires
if [ -d "$BACKEND_DIR/.tmp" ]; then
    find "$BACKEND_DIR/.tmp" -type d -mtime +1 -exec rm -rf {} + 2>/dev/null || true
    log_info "Fichiers temporaires nettoyés."
fi

print_banner "✅ NETTOYAGE TERMINÉ"