#!/usr/bin/env bash

# Docker Compose Helper Script
# Usage: ./scripts/docker-compose.sh <command> <SERVICE...> [OPTIONS]
# Examples:
#   ./scripts/docker-compose.sh up caddy laravel -d
#   ./scripts/docker-compose.sh down laravel
#   ./scripts/docker-compose.sh logs laravel --tail 100

set -euo pipefail

source scripts/lib/log.sh

show_usage() {
    echo -e "${B}${BLUE}🐳 Docker Compose Helper${R}\n"
    log "error" "Invalid syntax"
    echo -e "${B}Usage:${R} ${CYAN}$0 <command> <SERVICE...> [OPTIONS]${R}\n"
    echo -e "${B}Examples:${R}"
    echo -e "  ${GREEN}$0 up caddy laravel -d${R}"
    echo -e "  ${GREEN}$0 down laravel${R}"
    echo -e "  ${GREEN}$0 logs laravel --tail 100${R}"
}

# Check arguments
if [ $# -lt 2 ]; then
    show_usage
    exit 1
fi

command="$1"
shift

# Handle exec command separately
if [ "$command" = "exec" ]; then
    exec_script="$(dirname "$0")/docker-compose-exec.sh"
    exec bash "$exec_script" "$@"
fi

# Parse arguments into services and options
services=()
options=()
parsing_services=true

for arg in "$@"; do
    if [[ "$arg" == -* ]]; then
        parsing_services=false
        options+=("$arg")
    elif $parsing_services; then
        services+=("$arg")
    else
        # This is a value for the previous option
        options+=("$arg")
    fi
done

# Validate we have at least one service
if [ ${#services[@]} -eq 0 ]; then
    log "error" "At least 1 service required"
    log "warning" "Order: <command> <SERVICE...> [OPTIONS]"
    exit 1
fi

# Build file arguments
file_args=()
for service in "${services[@]}"; do
    file_args+=("-f" "compose.${service}.yml")
done

# Build the docker compose command
docker_cmd=("docker" "compose" "${file_args[@]}" "$command")

# Add options if any
if [ ${#options[@]} -gt 0 ]; then
    docker_cmd+=("${options[@]}")
fi

# Add services at the end for commands that need them
case "$command" in
    up|down|start|stop|restart|build|pull|push)
        docker_cmd+=("${services[@]}")
        ;;
esac

# Display information
echo -e "\n═══════════════════════════════════════"
if [ ${#options[@]} -gt 0 ]; then
    log "info" "Options: ${B}${options[*]}${R}"
fi
log "info" "Services: ${B}${services[*]}${R}"
log "cmd" "${docker_cmd[*]}"
echo -e "═══════════════════════════════════════\n"

# Execute the command
if "${docker_cmd[@]}"; then
    echo -e "\n${GREEN}✨ Success!${R}"
else
    exit_code=$?
    echo -e "\n${RED}💥 Failed: $exit_code${R}"
    exit $exit_code
fi
