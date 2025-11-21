# Docker Compose Management

import "./justfile.dist"

set allow-duplicate-recipes

# === Service Management ===

# Start specific services with optional docker compose flags
up *args:
    @just dc up {{args}} -d

# Stop all services in proxy network with optional docker options
stop-all *args:
    @just manage-containers proxy stop

# Restart all services in proxy network with optional docker options
restart-all *args:
    @just manage-containers proxy restart

manage-containers network="proxy" action="" *args="":
    #!/usr/bin/env bash
    source scripts/log.sh

    containers=$(docker ps -f "network=$network" --format '{{ "{{" }}.Names{{ "}}" }}' | tr '\n' ' ')

    if [ -z "$containers" ]; then
        log info "No containers found in $network network."
        exit 0
    fi

    cmd="docker {{action}} $containers {{args}}";
    containers=${containers// /, }; containers=${containers%, }
    echo -e "\n═══════════════════════════════════════"
    log info "Containers: ${B}$containers${R}"
    log cmd "$cmd"
    echo -e "═══════════════════════════════════════\n"

    if eval "$cmd"; then
        echo -e "\n${GREEN}✨ Success!${R}"
    else
        echo -e "\n${RED}💥 Failed!${R}"
        exit 1
    fi

# === Building ===

# Build and start specific services
build-up *services:
    @just up {{services}} --build

# === Monitoring ===

# Show status of services (if none specified, show all)
status *services:
    #!/usr/bin/env bash
    project_name=$(basename "$PWD")
    if [ -n "{{services}}" ]; then
        for service in {{services}}; do
            echo "Running: docker compose -p \"$project_name\" ps $service"
            docker compose -p "$project_name" ps $service
        done
    else
        # Show all services for current project
        echo "Running: docker compose -p \"$project_name\" ps"
        docker compose -p "$project_name" ps
    fi

# View logs for specific services
logs *args:
    @just dc logs {{args}} -f

# Show services in proxy network
network:
    #!/usr/bin/env bash
    echo "=== Network details ==="
    docker network ls | grep proxy
    echo
    echo "=== Containers in proxy network ==="
    docker ps --filter "network=proxy" --format "{{{{.Names}}}} - {{{{.Status}}}}" | sed 's/}}$//' | sed 's/}} -/ -/'

# === Container Access ===

# Execute command in container (using cross-platform exec script)
exec-sail *args:
    @just exec -u sail {{args}}

# Run a snippet of PHP code
exec-php service *args:
    @just exec-sail {{service}} php {{args}}

# Run an Artisan command
exec-artisan service *args:
    @just exec-php {{service}} artisan {{args}}

# Run a Composer command
exec-composer service *args:
    @just exec-sail {{service}} composer {{args}}

# Run a Node command
exec-node service *args:
    @just exec-sail {{service}} node {{args}}

# Run a npm command
exec-npm service *args:
    @just exec-sail {{service}} npm {{args}}

exec-permission service:
    @just exec {{service}} chown -R sail:sail ./ && su sail && chmod -R 777 bootstrap/cache storage

# Execute shell in container
exec-shell *args:
    @just exec-sail {{args}} zsh 2>/dev/null \
        || just exec-sail {{args}} bash 2>/dev/null \
        || just exec-sail {{args}} sh 2>/dev/null \
        || just exec {{args}} zsh 2>/dev/null \
        || just exec {{args}} bash \
        || just exec {{args}} sh

# === Cleanup ===

# Clean up unused containers and images
clean:
    docker system prune -f
    docker image prune -f

# Remove containers and volumes for specific services
reset *services:
    #!/usr/bin/env bash
    if [ -z "{{services}}" ]; then
        echo "No services specified"
        exit 1
    fi
    just down {{services}} -v
    just clean
    just up {{services}}

# === Hosts Management ===

# Add domain to hosts file
add-host domain service="":
    bash scripts/add-to-hosts.sh {{domain}} {{service}}

# Remove domain from hosts file
remove-host domain service="":
    bash scripts/remove-from-hosts.sh {{domain}} {{service}}

# === Generators ===

# Generate Laravel service with different configurations
# Usage: just add-laravel <service> <php_version> <mode> <server> [domain]
# Modes: cli (Artisan CLI), fpm (PHP-FPM with web server)
# Servers: caddy, traefik
# Examples:
#   just add-laravel blog 8.3 cli caddy blog.test
#   just add-laravel api 8.2 fpm traefik api.example.com
add-laravel service="laravel" php_version="8.3" mode="cli" server="caddy" domain="":
    #!/usr/bin/env bash
    domain="{{domain}}"
    [ -z "$domain" ] && domain=$(grep '^WILDCARD_DOMAIN=' .env | cut -d'=' -f2 | sed 's/\*/{{service}}/')
    
    if [ "{{server}}" = "traefik" ]; then
        bash scripts/gen-laravel-traefik-service.sh {{service}} {{php_version}} {{mode}} "$domain"
    else
        bash scripts/gen-laravel-caddy-service.sh {{service}} {{php_version}} {{mode}} "$domain"
    fi

add-laravel-traefik service="laravel" php_version="8.3" domain="":
    just add-laravel {{service}} {{php_version}} cli traefik {{domain}}

add-laravel-caddy service="laravel" php_version="8.3" mode="cli" domain="":
    just add-laravel {{service}} {{php_version}} {{mode}} caddy {{domain}}

add-laravel-caddy-cli service="laravel" php_version="8.3" domain="":
    just add-laravel-caddy {{service}} {{php_version}} cli {{domain}}

add-laravel-caddy-fpm service="laravel" php_version="8.3" domain="":
    just add-laravel-caddy {{service}} {{php_version}} fpm {{domain}}
