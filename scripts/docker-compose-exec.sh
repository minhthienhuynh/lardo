#!/usr/bin/env bash
# Docker Compose Exec Helper for Linux/macOS

# Color codes
R='\033[0m'
B='\033[1m'
RED='\033[31m'
GREEN='\033[32m'
YELLOW='\033[33m'
BLUE='\033[34m'
MAGENTA='\033[35m'
CYAN='\033[36m'

log() {
    local type=$1
    local msg=$2
    case $type in
        error)   echo -e "${RED}❌ ${msg}${R}" ;;
        info)    echo -e "${CYAN}ℹ️  ${msg}${R}" ;;
        warning) echo -e "${YELLOW}⚠️  ${msg}${R}" ;;
        cmd)     echo -e "${MAGENTA}🚀 ${msg}${R}" ;;
    esac
}

show_usage() {
    echo -e "${B}${BLUE}🐳 Docker Compose Exec Helper${R}\n"
    log "error" "Invalid syntax"
    echo -e "${B}Usage:${R} ${CYAN}$0 [OPTIONS] <SERVICE> <COMMAND> [ARGS...]${R}\n"
    echo -e "${B}Examples:${R}"
    echo -e "  ${GREEN}$0 laravel bash${R}"
    echo -e "  ${GREEN}$0 -u sail laravel php artisan migrate${R}"
    echo -e "  ${GREEN}$0 -it laravel php -v${R}"
    exit 1
}

# Check minimum arguments
if [ $# -lt 2 ]; then
    show_usage
fi

# Parse options
declare -a options
declare -a no_val_flags=("-d" "--detach" "-it" "-i" "--interactive" "-t" "--tty" "-T" "--no-tty" "--privileged")
declare -a has_val_flags=("-e" "--env" "-u" "--user" "-w" "--workdir" "--index")

while [[ $# -gt 0 && "$1" == -* ]]; do
    current="$1"
    
    # Check if flag doesn't require value
    if [[ " ${no_val_flags[@]} " =~ " ${current} " ]]; then
        options+=("$current")
        shift
    # Check if flag requires value
    elif [[ " ${has_val_flags[@]} " =~ " ${current} " ]]; then
        if [[ -z "$2" || "$2" == -* ]]; then
            log "error" "$current requires a value"
            exit 1
        fi
        options+=("$current" "$2")
        shift 2
    else
        log "error" "Unknown flag: $current"
        exit 1
    fi
done

# Get service and command
service="$1"
shift

if [[ -z "$service" || $# -eq 0 ]]; then
    log "error" "Missing SERVICE or COMMAND"
    exit 1
fi

# Build the docker command
docker_cmd="docker compose -f compose.${service}.yml exec"
if [ ${#options[@]} -gt 0 ]; then
    docker_cmd="${docker_cmd} ${options[*]}"
fi
docker_cmd="${docker_cmd} ${service} $*"

# Display info
echo -e "\n${B}═══════════════════════════════════════${R}"
if [ ${#options[@]} -gt 0 ]; then
    log "info" "Options: ${B}${options[*]}${R}"
fi
log "info" "Service: ${B}${service}${R}"
log "info" "Command: ${B}$*${R}"
log "cmd" "$docker_cmd"
echo -e "${B}═══════════════════════════════════════${R}\n"

# Execute
if eval "$docker_cmd"; then
    echo -e "\n${GREEN}✨ Success!${R}"
else
    exit_code=$?
    echo -e "\n${RED}💥 Failed: ${exit_code}${R}"
    exit $exit_code
fi

