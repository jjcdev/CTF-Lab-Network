#!/bin/bash
# ============================================
# BIBLIOTHÈQUE COMMUNE - FONCTIONS UTILITAIRES
# ============================================
# Usage: source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Couleurs ANSI
readonly COLOR_RESET='\033[0m'
readonly COLOR_RED='\033[0;31m'
readonly COLOR_GREEN='\033[0;32m'
readonly COLOR_YELLOW='\033[0;33m'
readonly COLOR_BLUE='\033[0;34m'
readonly COLOR_CYAN='\033[0;36m'
readonly COLOR_MAGENTA='\033[0;35m'
readonly COLOR_BOLD='\033[1m'

# Niveaux de log
readonly LOG_DEBUG=0
readonly LOG_INFO=1
readonly LOG_WARN=2
readonly LOG_ERROR=3

# Charger la config globale
SCRIPT_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(dirname "$SCRIPT_LIB_DIR")"
PROJECT_ROOT="$(dirname "$SCRIPTS_DIR")"
BACKEND_DIR="$PROJECT_ROOT/backend"

# Charger .env s'il existe
if [ -f "$BACKEND_DIR/.env" ]; then
    set -a
    # shellcheck disable=SC1091
    source "$BACKEND_DIR/.env"
    set +a
fi

# Variables par défaut (surchargeables via .env)
export CTF_SERVER_IP="${CTF_SERVER_IP:-192.168.1.100}"
export CTF_NET_INTERFACE="${CTF_NET_INTERFACE:-wlan0}"
export CTF_DHCP_RANGE_START="${CTF_DHCP_RANGE_START:-192.168.1.10}"
export CTF_DHCP_RANGE_END="${CTF_DHCP_RANGE_END:-192.168.1.200}"
export CTF_NETMASK="${CTF_NETMASK:-255.255.255.0}"
export CTF_DOMAIN="${CTF_DOMAIN:-ctf.local}"
export CTF_MAX_BINOMES="${CTF_MAX_BINOMES:-15}"
export CTF_BINOME_PREFIX="${CTF_BINOME_PREFIX:-binome}"
export CTF_BACKEND_PORT="${CTF_BACKEND_PORT:-3000}"
export CTF_TTYD_BASE_PORT="${CTF_TTYD_BASE_PORT:-7680}"
export CTF_DOCKER_SUBNET_PREFIX="${CTF_DOCKER_SUBNET_PREFIX:-10.0}"
export CTF_DOCKER_SUBNET_MASK="${CTF_DOCKER_SUBNET_MASK:-28}"
export CTF_TTYD_MEM="${CTF_TTYD_MEM:-64m}"
export CTF_TTYD_CPU="${CTF_TTYD_CPU:-0.2}"
export CTF_TARGET_MEM="${CTF_TARGET_MEM:-15m}"
export CTF_TARGET_CPU="${CTF_TARGET_CPU:-0.1}"
export CTF_NODE_MEM="${CTF_NODE_MEM:-200}"
export CTF_CADDY_MEM="${CTF_CADDY_MEM:-64m}"
export CTF_DATA_DIR="${CTF_DATA_DIR:-$BACKEND_DIR/data}"
export CTF_DB_FILE="${CTF_DB_FILE:-$CTF_DATA_DIR/ctf.db}"
export CTF_LOG_DIR="${CTF_LOG_DIR:-$BACKEND_DIR/logs}"
export CTF_PID_DIR="${CTF_PID_DIR:-$BACKEND_DIR/run}"
export CTF_UPLOADS_DIR="${CTF_UPLOADS_DIR:-$BACKEND_DIR/uploads}"
export LOG_LEVEL="${LOG_LEVEL:-INFO}"

# ============================================
# FONCTIONS DE LOG
# ============================================
log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')

    local level_num=$LOG_INFO
    local color="$COLOR_RESET"
    local prefix="INFO "

    case "$level" in
        DEBUG) level_num=$LOG_DEBUG; color="$COLOR_CYAN";    prefix="DEBUG" ;;
        INFO)  level_num=$LOG_INFO;  color="$COLOR_GREEN";   prefix="INFO " ;;
        WARN)  level_num=$LOG_WARN;  color="$COLOR_YELLOW";  prefix="WARN " ;;
        ERROR) level_num=$LOG_ERROR; color="$COLOR_RED";     prefix="ERROR" ;;
    esac

    local current_level=$LOG_INFO
    case "${LOG_LEVEL:-INFO}" in
        DEBUG) current_level=$LOG_DEBUG ;;
        INFO)  current_level=$LOG_INFO ;;
        WARN)  current_level=$LOG_WARN ;;
        ERROR) current_level=$LOG_ERROR ;;
    esac

    if [ "$level_num" -ge "$current_level" ]; then
        echo -e "${color}[$timestamp] [$prefix]${COLOR_RESET} $message" >&2
    fi

    if [ -n "${CTF_LOG_FILE:-}" ]; then
        echo "[$timestamp] [$prefix] $message" >> "$CTF_LOG_FILE"
    fi
}

log_debug() { log DEBUG "$@"; }
log_info()  { log INFO "$@"; }
log_warn()  { log WARN "$@"; }
log_error() { log ERROR "$@"; }

log_success() { echo -e "${COLOR_GREEN}${COLOR_BOLD}✓ $*${COLOR_RESET}" >&2; }
log_fail()    { echo -e "${COLOR_RED}${COLOR_BOLD}✗ $*${COLOR_RESET}" >&2; }
log_step()    { echo -e "${COLOR_BLUE}${COLOR_BOLD}▶ $*${COLOR_RESET}" >&2; }

# ============================================
# VÉRIFICATIONS
# ============================================
require_root() {
    if [ "$EUID" -ne 0 ]; then
        log_error "Ce script doit être exécuté en tant que root (sudo)."
        exit 1
    fi
}

require_command() {
    local cmd="$1"
    if ! command -v "$cmd" &> /dev/null; then
        log_error "La commande '$cmd' est introuvable. Installez-la avant de continuer."
        exit 1
    fi
}

require_file() {
    local file="$1"
    if [ ! -f "$file" ]; then
        log_error "Fichier introuvable: $file"
        exit 1
    fi
}

require_dir() {
    local dir="$1"
    if [ ! -d "$dir" ]; then
        log_error "Dossier introuvable: $dir"
        exit 1
    fi
}

require_docker() {
    require_command docker
    if ! docker info &> /dev/null; then
        log_error "Le démon Docker n'est pas accessible."
        exit 1
    fi
}

require_node() {
    require_command node
    local version
    version=$(node -v | sed 's/v//' | cut -d. -f1)
    if [ "$version" -lt 18 ]; then
        log_error "Node.js 18+ requis (version actuelle: $(node -v))"
        exit 1
    fi
}

# ============================================
# HELPERS DOCKER
# ============================================
container_exists() {
    docker ps -a --format '{{.Names}}' 2>/dev/null | grep -q "^$1$"
}

container_running() {
    docker ps --format '{{.Names}}' 2>/dev/null | grep -q "^$1$"
}

network_exists() {
    docker network ls --format '{{.Name}}' 2>/dev/null | grep -q "^$1$"
}

# ============================================
# HELPERS DIVERS
# ============================================
format_binome_id() {
    printf "%02d" "$1"
}

wait_for_service() {
    local url="$1"
    local max_attempts="${2:-30}"
    local attempt=1

    log_info "Attente du service sur $url (max $max_attempts tentatives)..."
    while [ $attempt -le $max_attempts ]; do
        if curl -s -f -o /dev/null "$url" 2>/dev/null; then
            log_success "Service disponible après $attempt tentatives."
            return 0
        fi
        sleep 1
        attempt=$((attempt + 1))
    done

    log_error "Service indisponible après $max_attempts tentatives."
    return 1
}

cleanup_on_error() {
    local exit_code=$?
    if [ $exit_code -ne 0 ]; then
        log_error "Script terminé avec le code $exit_code."
    fi
}

print_banner() {
    local title="$1"
    echo ""
    echo -e "${COLOR_CYAN}${COLOR_BOLD}═══════════════════════════════════════════════════════════${COLOR_RESET}"
    echo -e "${COLOR_CYAN}${COLOR_BOLD}  $title${COLOR_RESET}"
    echo -e "${COLOR_CYAN}${COLOR_BOLD}═══════════════════════════════════════════════════════════${COLOR_RESET}"
    echo ""
}

confirm() {
    local message="${1:-Continuer ?}"
    local default="${2:-n}"

    if [ "$default" = "y" ]; then
        read -r -p "$message [Y/n] " response
        response=${response:-y}
    else
        read -r -p "$message [y/N] " response
        response=${response:-n}
    fi

    [[ "$response" =~ ^[Yy]$ ]]
}