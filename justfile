# Docker Compose Management

# === Service Management ===

# Start specific services
start *services:
    #!/usr/bin/env bash
    for service in {{services}}; do
        docker compose -f compose.$service.yml up -d
    done

# Stop specific services (or all if none specified)
stop *services:
    #!/usr/bin/env bash
    if [ -z "{{services}}" ]; then
        just stop-all
    else
        for service in {{services}}; do
            docker compose -f compose.$service.yml down
        done
    fi

# Stop all services in proxy network
stop-all:
    #!/usr/bin/env bash
    echo "Stopping all services in proxy network..."
    # Get containers in proxy network and stop them directly
    containers=$(docker network inspect proxy --format '{{ "{{" }}range .Containers{{ "}}" }}{{ "{{" }}.Name{{ "}}" }} {{ "{{" }}end{{ "}}" }}')
    for container in $containers; do
        if [ -n "$container" ]; then
            echo "Stopping $container..."
            docker stop $container
        fi
    done

# Restart specific services (or all if none specified)
restart *services:
    #!/usr/bin/env bash
    if [ -z "{{services}}" ]; then
        just restart-all
    else
        for service in {{services}}; do
            docker compose -f compose.$service.yml restart
        done
    fi

# Restart all services in proxy network
restart-all:
    #!/usr/bin/env bash
    echo "Restarting all services in proxy network..."
    # Get containers in proxy network and restart them directly
    containers=$(docker network inspect proxy --format '{{ "{{" }}range .Containers{{ "}}" }}{{ "{{" }}.Name{{ "}}" }} {{ "{{" }}end{{ "}}" }}')
    for container in $containers; do
        if [ -n "$container" ]; then
            echo "Restarting $container..."
            docker restart $container
        fi
    done

# === Building ===

# Build specific services (without starting)
build *services:
    #!/usr/bin/env bash
    for service in {{services}}; do
        docker compose -f compose.$service.yml build
    done

# Build specific services without cache
build-fresh *services:
    #!/usr/bin/env bash
    for service in {{services}}; do
        docker compose -f compose.$service.yml build --no-cache
    done

# Build and start specific services
start-build *services:
    #!/usr/bin/env bash
    for service in {{services}}; do
        docker compose -f compose.$service.yml up -d --build
    done

# === Monitoring ===

# Show status of services (if none specified, show all)
status *services:
    #!/usr/bin/env bash
    project_name=$(basename "$PWD")
    if [ -n "{{services}}" ]; then
        for service in {{services}}; do
            docker compose -p "$project_name" ps $service
        done
    else
        # Show all services for current project
        docker compose -p "$project_name" ps
    fi

# View logs for specific services
logs *services:
    #!/usr/bin/env bash
    files=""
    for service in {{services}}; do
        files="$files -f compose.$service.yml"
    done
    docker compose $files logs -f

# Show services in proxy network
network:
    #!/usr/bin/env bash
    echo "=== Network details ==="
    docker network ls | grep proxy
    echo
    echo "=== Containers in proxy network ==="
    docker ps --filter "network=proxy" --format "{{{{.Names}}}} - {{{{.Status}}}}" | sed 's/}}$//' | sed 's/}} -/ -/'

# === Container Access ===

# Execute command in container
exec service *command:
    #!/usr/bin/env bash
    if docker compose -f compose.{{service}}.yml exec -u sail {{service}} id -u >/dev/null 2>&1; then
        docker compose -f compose.{{service}}.yml exec -u sail {{service}} {{command}}
    else
        docker compose -f compose.{{service}}.yml exec {{service}} {{command}}
    fi

# Execute shell in container (fish or bash)
shell service:
    #!/usr/bin/env bash
    if docker compose -f compose.{{service}}.yml exec -u sail {{service}} id -u >/dev/null 2>&1; then
        if docker compose -f compose.{{service}}.yml exec -u sail {{service}} which fish >/dev/null 2>&1; then
            docker compose -f compose.{{service}}.yml exec -u sail {{service}} fish
        else
            docker compose -f compose.{{service}}.yml exec -u sail {{service}} bash
        fi
    else
        if docker compose -f compose.{{service}}.yml exec {{service}} which fish >/dev/null 2>&1; then
            docker compose -f compose.{{service}}.yml exec {{service}} fish
        else
            docker compose -f compose.{{service}}.yml exec {{service}} bash
        fi
    fi

# Execute command in running container by name
run container *command:
    #!/usr/bin/env bash
    if docker exec -u sail {{container}} id -u >/dev/null 2>&1; then
        docker exec -u sail -it {{container}} {{command}}
    else
        docker exec -it {{container}} {{command}}
    fi

# Execute shell in running container by name (fish or bash)
bash container:
    #!/usr/bin/env bash
    if docker exec -u sail {{container}} id -u >/dev/null 2>&1; then
        if docker exec -u sail {{container}} which fish >/dev/null 2>&1; then
            docker exec -u sail -it {{container}} fish
        else
            docker exec -u sail -it {{container}} bash
        fi
    else
        if docker exec {{container}} which fish >/dev/null 2>&1; then
            docker exec -it {{container}} fish
        else
            docker exec -it {{container}} bash
        fi
    fi

# === Cleanup ===

# Clean up unused containers and images
clean:
    docker system prune -f
    docker image prune -f

# Remove containers and volumes for specific services
reset *services:
    #!/usr/bin/env bash
    for service in {{services}}; do
        docker compose -f compose.$service.yml down -v
    done
    docker system prune -af

# === Generators ===

# Generate a new compose file from stubs/laravel.cli.stub wrapped by stubs/compose.stub
# Usage: just gen-laravel-cli <service> <php_version> <path>
# Example: just gen-laravel-cli blog 8.x ../blog
gen-laravel-cli service php_version path:
    #!/usr/bin/env bash
    set -euo pipefail
    src="stubs/laravel.cli.stub"
    wrapper="stubs/compose.stub"
    dst="compose.{{service}}.yml"
    if [ ! -f "$src" ]; then
        echo "Stub not found: $src" >&2
        exit 1
    fi
    if [ ! -f "$wrapper" ]; then
        echo "Wrapper stub not found: $wrapper" >&2
        exit 1
    fi
    if [ -f "$dst" ]; then
        echo "Error: $dst already exists. Remove it or choose a different service name." >&2
        exit 1
    fi
    # Build literal braces to avoid Just interpolation
    open={{"{{"}}
    close={{"}}"}}
    # Create a temp file for the substituted service block
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    # Substitute placeholders in the inner stub
    sed -e "s/${open}SERVICE${close}/{{service}}/g" \
        -e "s/${open}PHP_VERSION${close}/{{php_version}}/g" \
        -e "s#${open}PATH${close}#{{path}}#g" "$src" > "$tmp"
    # Token to replace inside wrapper
    token="${open}SERVICE${close}"
    # Generate final compose file by injecting the indented service block and remove comments
    awk -v indent="    " -v file="$tmp" -v token="$token" '
      {
        if (index($0, token)) {
          while ((getline line < file) > 0) print indent line;
          close(file);
        } else {
          print;
        }
      }
    ' "$wrapper" | sed '/^[[:space:]]*#/d' > "$dst"
    echo "Created $dst from $wrapper using $src"
