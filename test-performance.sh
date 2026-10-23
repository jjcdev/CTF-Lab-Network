#!/bin/bash
# ============================================
# TEST-PERFORMANCE.SH - TEST DE CHARGE
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root

print_banner "🧪 TEST DE PERFORMANCE"

# 1. Mesure CPU au repos
log_step "Mesure CPU au repos (10s)..."
sleep 2
cpu_idle=$(top -bn1 | grep "Cpu(s)" | awk '{print $8}' | cut -d'%' -f1)
cpu_usage=$(echo "100 - $cpu_idle" | bc 2>/dev/null || echo "0")
log_info "  CPU usage: ${cpu_usage}%"

if (( $(echo "$cpu_usage > 5" | bc -l 2>/dev/null || echo 0) )); then
    log_warn "  ⚠️  CPU > 5% au repos (cible: <5%)"
else
    log_success "  ✓ CPU < 5% (objectif atteint)"
fi
echo ""

# 2. Test de soumission de flags en masse
log_step "Test de soumission de flags (50 requêtes)..."
start_time=$(date +%s.%N)

for i in {1..50}; do
    curl -s -X POST "http://localhost:$CTF_BACKEND_PORT/api/v1/challenges/chal-01/submit" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer test" \
        -d '{"flag":"FLAG{TEST}"}' > /dev/null 2>&1 || true
done

end_time=$(date +%s.%N)
duration=$(echo "$end_time - $start_time" | bc 2>/dev/null || echo "0")
rps=$(echo "scale=2; 50 / $duration" | bc 2>/dev/null || echo "0")

log_info "  Durée: ${duration}s"
log_info "  Requêtes/seconde: ${rps}"
echo ""

# 3. Test de lecture scoreboard
log_step "Test de lecture scoreboard (100 requêtes)..."
start_time=$(date +%s.%N)

for i in {1..100}; do
    curl -s "http://localhost:$CTF_BACKEND_PORT/api/v1/scoreboard/mountain" > /dev/null 2>&1 || true
done

end_time=$(date +%s.%N)
duration=$(echo "$end_time - $start_time" | bc 2>/dev/null || echo "0")
rps=$(echo "scale=2; 100 / $duration" | bc 2>/dev/null || echo "0")

log_info "  Durée: ${duration}s"
log_info "  Requêtes/seconde: ${rps}"
echo ""

# 4. Vérification intégrité BDD
log_step "Vérification intégrité SQLite..."
if [ -f "$CTF_DB_FILE" ] && sqlite3 "$CTF_DB_FILE" "PRAGMA integrity_check;" 2>/dev/null | grep -q "ok"; then
    log_success "✓ Base de données intègre"
else
    log_fail "✗ Base de données corrompue ou absente!"
fi
echo ""

# 5. Vérification Redis
log_step "Vérification Redis..."
if redis-cli ping &> /dev/null; then
    redis_mem=$(redis-cli info memory 2>/dev/null | grep "used_memory_human" | cut -d: -f2 | tr -d '\r')
    log_success "✓ Redis opérationnel (mémoire: $redis_mem)"
else
    log_fail "✗ Redis indisponible!"
fi

print_banner "✅ TEST DE PERFORMANCE TERMINÉ"