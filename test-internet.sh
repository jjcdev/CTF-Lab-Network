#!/bin/bash
# ============================================
# TEST-INTERNET.SH - TEST ISOLATION INTERNET
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root
require_docker

print_banner "🧪 TEST D'ISOLATION INTERNET"

test_container="ctf-term-01"

if ! container_exists "$test_container"; then
    log_error "Conteneur $test_container introuvable. Lancez deploy.sh d'abord."
    exit 1
fi

targets=("8.8.8.8" "1.1.1.1" "9.9.9.9")
failed=0
tested=0

for target in "${targets[@]}"; do
    log_info "Test: $test_container → $target"
    tested=$((tested + 1))

    if docker exec "$test_container" ping -c 1 -W 3 "$target" &>/dev/null; then
        log_fail "  ✗ ÉCHEC: Accès Internet détecté vers $target!"
        failed=$((failed + 1))
    else
        log_success "  ✓ OK: Pas d'accès Internet."
    fi
done

# Test DNS
log_info "Test: $test_container → google.com (DNS)"
tested=$((tested + 1))
if docker exec "$test_container" nslookup google.com &>/dev/null; then
    log_fail "  ✗ ÉCHEC: Résolution DNS externe possible!"
    failed=$((failed + 1))
else
    log_success "  ✓ OK: DNS externe bloqué."
fi

echo ""
if [ "$failed" -eq 0 ]; then
    print_banner "✅ ISOLATION INTERNET CONFIRMÉE ($tested tests)"
else
    print_banner "❌ ACCÈS INTERNET DÉTECTÉ ($failed test(s) échoué(s) sur $tested)"
    exit 1
fi