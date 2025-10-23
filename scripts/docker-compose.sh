#!/usr/bin/env bash

# Docker Compose Helper Script
# Usage: ./docker-compose.sh <command> <SERVICE...> [OPTIONS]
# Examples:
#   ./docker-compose.sh up caddy laravel -d
#   ./docker-compose.sh down laravel
#   ./docker-compose.sh logs laravel --tail 100

set -euo pipefail

# Colors and formatting
declare -A c=(
    [r]='\033[0m'
    [b]='\033[1m'
    [red]='\033[31m'
    [green]='\033[32m'
    [yellow]='\033[33m'
    [blue]='\033[34m'
    [magenta]='\033[35m'
    [cyan]='\033[36m'
)

# Logging function
log() {
    local type="$1"
    local msg="$2"
    
    case "$type" in
        error)   echo -e "${c[red]}❌ $msg${c[r]}" ;;
        info)    echo -e "${c[cyan]}ℹ️  $msg${c[r]}" ;;
        warning) echo -e "${c[yellow]}⚠️  $msg${c[r]}" ;;
        cmd)     echo -e "${c[magenta]}🚀 $msg${c[r]}" ;;
    esac
}

# Show usage
show_usage() {
    echo -e "${c[b]}${c[blue]}🐳 Docker Compose Helper${c[r]}\n"
    log "error" "Invalid syntax"
    echo -e "${c[b]}Usage:${c[r]} ${c[cyan]}./docker-compose.sh <command> <SERVICE...> [OPTIONS]${c[r]}\n"
    echo -e "${c[b]}Examples:${c[r]}"
    echo -e "  ${c[green]}./docker-compose.sh up caddy laravel -d${c[r]}"
    echo -e "  ${c[green]}./docker-compose.sh down laravel${c[r]}"
    echo -e "  ${c[green]}./docker-compose.sh logs laravel --tail 100${c[r]}"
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
echo -e "\n${c[b]}═══════════════════════════════════════${c[r]}"
if [ ${#options[@]} -gt 0 ]; then
    log "info" "Options: ${c[b]}${options[*]}${c[r]}"
fi
log "info" "Services: ${c[b]}${services[*]}${c[r]}"
log "cmd" "${docker_cmd[*]}"
echo -e "${c[b]}═══════════════════════════════════════${c[r]}\n"

# Execute the command
if "${docker_cmd[@]}"; then
    echo -e "\n${c[green]}✨ Success!${c[r]}"
else
    exit_code=$?
    echo -e "\n${c[red]}💥 Failed: $exit_code${c[r]}"
    exit $exit_code
fi
