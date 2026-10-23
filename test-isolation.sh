#!/bin/bash
# ============================================
# TEST-ISOLATION.SH - TEST D'ÉTANCHÉITÉ
# ============================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root
require_docker

print_banner "🧪 TEST D'ISOLATION MULTI-LOCATAIRE"

failed=0
tested=0

for src_binome in 1 2 3; do
    src_id=$(format_binome_id "$src_binome")
    src_container="ctf-term-$src_id"

    if ! container_exists "$src_container"; then
        log_warn "Conteneur $src_container introuvable, skip."
        continue
    fi

    for dst_binome in 1 2 3; do
        if [ "$src_binome" -eq "$dst_binome" ]; then
            continue
        fi

        dst_id=$(format_binome_id "$dst_binome")
        dst_ip="$CTF_DOCKER_SUBNET_PREFIX.$dst_binome.3"

        log_info "Test: Binôme $src_id → Binôme $dst_id ($dst_ip)"
        tested=$((tested + 1))

        if docker exec "$src_container" ping -c 1 -W 2 "$dst_ip" &>/dev/null; then
            log_fail "  ✗ ÉCHEC: Le binôme $src_id peut atteindre $dst_id!"
            failed=$((failed + 1))
        else
            log_success "  ✓ OK: Isolation respectée."
        fi
    done
done

echo ""
if [ "$failed" -eq 0 ]; then
    print_banner "✅ TOUS LES TESTS D'ISOLATION RÉUSSIS ($tested tests)"
else
    print_banner "❌ $failed TEST(S) ÉCHOUÉ(S) sur $tested"
    exit 1
fi