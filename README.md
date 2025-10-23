# Laravel Docker Environment

<p align="center">
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Laravel-Ready-green.svg" alt="Laravel Ready"></a>
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Docker-Compose-blue.svg" alt="Docker Compose"></a>
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Traefik-v3-orange.svg" alt="Traefik v3"></a>
</p>

## Introduction

A full PHP development environment for Docker. It supports a variety of common services, all pre-configured to provide a wonderful PHP development environment.

**Features:**
- 🚀 **Multi-Application Support** - Run multiple Laravel applications simultaneously
- 🔄 **Reverse Proxy** - Traefik v3 with automatic service discovery
- 📦 **Service Templates** - Pre-configured stubs for rapid deployment
- 🛠️ **Cross-Platform** - Works on Windows, macOS, and Linux
- ⚡ **Just Commands** - Simple task runner for common operations

## Table of Contents

- [Installation](#installation)
- [Getting Started](#getting-started)
- [Configuration](#configuration)
- [Services](#services)
- [Laravel Applications](#laravel-applications)
- [Reverse Proxy](#reverse-proxy)
- [Commands](#commands)
- [Troubleshooting](#troubleshooting)

## Installation

### Prerequisites

Before you begin, ensure you have the following installed:

- [Docker](https://docs.docker.com/get-docker/) (20.10+)
- [Docker Compose](https://docs.docker.com/compose/install/) (v2.0+)
- [Just](https://github.com/casey/just) command runner

### Quick Start

1. **Clone the repository:**
   ```bash
   git clone https://gitlab.com/hmt-packages/laradock.git
   cd laradock
   ```

2. **Copy environment file:**
   ```bash
   cp .env.example .env
   ```

3. **Create and start Laravel service with Caddy:**
   ```bash
   just add-laravel-caddy blog 8.3 cli blog.test
   just up caddy blog
   ```

   **Or with Traefik:**
   ```bash
   just add-laravel-traefik blog 8.3 blog.test
   just up traefik blog
   ```

4. **Access your application:**
   - Add to hosts file: `127.0.0.1 blog.test`
   - Open: http://blog.test

## Getting Started

### Project Structure

```
docker-env/             # Docker environment
├── caddy/              # Caddy web server configurations
├── nginx/              # Nginx configurations  
├── php/                # PHP configurations and Dockerfiles
├── sail/               # Laravel Sail integration
├── scripts/            # Automation scripts
├── stubs/              # Service templates
├── traefik/            # Traefik reverse proxy configurations
├── .env                # Environment variables
├── justfile            # Task runner commands
└── compose.*.yml       # Docker Compose service definitions

www/                    # Your Laravel applications (same level as docker-env)
├── blog/               # Laravel application
├── api/                # Another Laravel application
└── shop/               # Yet another Laravel application
```

### Environment Configuration

The `.env` file contains all the configuration options:

```bash
# Proxy Ports
HTTP_PORT=80
HTTPS_PORT=443
DASHBOARD_PORT=8080

# Traefik Dashboard Authentication
DASHBOARD_AUTH_HASH=admin:$2y$10$...

# Database Credentials
MYSQL_ROOT_PASSWORD=root
MYSQL_DATABASE=default
MYSQL_USER=default
MYSQL_PASSWORD=secret

# Application Paths (relative to docker environment directory)
APP_CODE_PATH_HOST=../www
DATA_PATH_HOST=./data
```

## Services

### Available Services

This environment provides a comprehensive set of services through Docker Compose:

#### Web Servers
- **Caddy** - Modern web server with automatic HTTPS
- **Nginx** - High-performance web server
- **Traefik** - Cloud-native reverse proxy

#### PHP Runtimes
- **PHP-FPM** - FastCGI Process Manager (7.4, 8.0, 8.1, 8.2, 8.3)
- **PHP-CLI** - Command Line Interface

#### Databases
- **MySQL** - Popular relational database
- **PostgreSQL** - Advanced relational database
- **MariaDB** - MySQL-compatible database
- **MongoDB** - Document database

#### Caching & Queues
- **Redis** - In-memory data structure store
- **Valkey** - Redis-compatible cache
- **Memcached** - Distributed memory caching
- **RabbitMQ** - Message broker

#### Search & Analytics
- **Meilisearch** - Lightning-fast search engine
- **Typesense** - Open-source search engine

#### Development Tools
- **Mailpit** - Email testing tool
- **MinIO** - S3-compatible object storage
- **Soketi** - WebSocket server

### Service Management

Start services:
```bash
just up [SERVICE...]
```

Stop services:
```bash
just down [SERVICE...]
```

View service status:
```bash
just status
```

View logs:
```bash
just logs [SERVICE]
```

## Laravel Applications

### Creating Applications

#### Method 1: Using Caddy (Recommended)

Create a new Laravel application with Caddy web server:

```bash
# CLI mode (Artisan serve)
just add-laravel-cli-caddy myapp 8.3 myapp.test

# FPM mode (PHP-FPM + Caddy)
just add-laravel-fpm-caddy myapp 8.3 myapp.test
```

#### Method 2: Using Traefik

Create a Laravel application with Traefik labels:

```bash
just add-laravel-traefik myapp 8.3 myapp.test
```

#### Method 3: Manual Configuration

1. **Generate service file:**
   ```bash
   just add-laravel myapp 8.3 cli caddy myapp.test
   ```

2. **Customize the generated `compose.myapp.yml`:**
   ```yaml
   services:
     myapp:
       build:
         context: ./php
         dockerfile: Dockerfile-8.3
       volumes:
         - ./www/myapp:/var/www/html
       networks:
         - proxy
       labels:
         - "traefik.enable=true"
         - "traefik.http.routers.myapp.rule=Host(`myapp.test`)"
   ```

### Application Structure

When you create a Laravel application, the following structure is created:

```
www/
└── myapp/                  # Your Laravel application
    ├── app/
    ├── bootstrap/
    ├── config/
    ├── database/
    ├── public/
    ├── resources/
    ├── routes/
    ├── storage/
    ├── tests/
    ├── vendor/
    ├── .env
    ├── artisan
    ├── composer.json
    └── composer.lock
```

### Working with Applications

#### Accessing Application Shell

```bash
# Access application container
just shell myapp

# Run as sail user
just exec-sail myapp bash

# Execute Artisan commands
just exec-sail myapp php artisan migrate
just exec-sail myapp php artisan make:controller UserController
```

#### Common Laravel Commands

```bash
# Install dependencies
just exec-sail myapp composer install

# Run migrations
just exec-sail myapp php artisan migrate

# Generate application key
just exec-sail myapp php artisan key:generate

# Clear caches
just exec-sail myapp php artisan cache:clear
just exec-sail myapp php artisan config:clear
just exec-sail myapp php artisan view:clear

# Run tests
just exec-sail myapp php artisan test
```

## Reverse Proxy

### Traefik Configuration

Traefik automatically discovers services through Docker labels and routes traffic accordingly.

#### Dashboard Access

- **URL:** http://traefik.test:8080
- **Authentication:** Basic Auth (configured via `DASHBOARD_AUTH_HASH`)

#### Service Labels

Add these labels to your services for automatic discovery:

```yaml
labels:
  - "traefik.enable=true"
  - "traefik.http.routers.myapp.rule=Host(`myapp.test`)"
  - "traefik.http.routers.myapp.entrypoints=web"
  - "traefik.http.services.myapp.loadbalancer.server.port=80"
```

#### Dynamic Configuration

Create dynamic routing rules in `traefik/dynamic/`:

```yaml
# traefik/dynamic/myapp.yml
http:
  routers:
    myapp:
      rule: "Host(`myapp.test`)"
      service: "myapp"
  services:
    myapp:
      loadBalancer:
        servers:
          - url: "http://myapp:80"
```

### Caddy Configuration

Caddy provides automatic HTTPS and simpler configuration:

```caddyfile
# caddy/sites/myapp.conf
myapp.test {
    reverse_proxy myapp:80
}
```

## Commands

### Service Management

| Command | Description |
|---------|-------------|
| `just up <services>` | Start services |
| `just down <services>` | Stop services |
| `just restart <services>` | Restart services |
| `just status [services]` | Show service status |
| `just logs <services>` | View service logs |
| `just build <services>` | Build service images |
| `just build-up <services>` | Build and start services |

### Application Management

| Command | Description |
|---------|-------------|
| `just add-laravel <name> <php> <mode> <server> [domain]` | Create Laravel app |
| `just add-laravel-caddy <name> <php> <mode> [domain]` | Create with Caddy |
| `just add-laravel-traefik <name> <php> [domain]` | Create with Traefik |
| `just shell <service>` | Access container shell |
| `just exec <service> <command>` | Execute command |
| `just exec-sail <service> <command>` | Execute as sail user |

### Network & Cleanup

| Command | Description |
|---------|-------------|
| `just network` | Show proxy network info |
| `just clean` | Clean unused containers/images |
| `just reset <services>` | Reset services (remove volumes) |
| `just stop-all` | Stop all proxy network services |
| `just restart-all` | Restart all proxy network services |

### Examples

#### Using Caddy (Recommended)
```bash
# Create and start Laravel service with Caddy
just add-laravel-caddy blog 8.3 cli blog.test
just up caddy blog mysql redis

# Access application
# Add to hosts: 127.0.0.1 blog.test
# Open: http://blog.test
```

#### Using Traefik
```bash
# Create and start Laravel service with Traefik
just add-laravel-traefik api 8.3 api.test
just up traefik api mysql redis

# Access Traefik dashboard: http://traefik.test:8080
# Access application: http://api.test
```

#### Working with Applications
```bash
# View logs
just logs blog

# Access shell
just shell blog

# Run Laravel commands
just exec-sail blog php artisan migrate
just exec-sail blog composer install

# Clean up
just down blog
just clean
```

## Troubleshooting

### Common Issues

#### Port Conflicts

**Problem:** Port already in use
```
Error: bind: address already in use
```

**Solution:** Change ports in `.env`:
```bash
HTTP_PORT=8080
HTTPS_PORT=8443
DASHBOARD_PORT=8081
```

#### DNS Resolution

**Problem:** Domain not resolving
```
This site can't be reached
```

**Solution 1:** Add to your hosts file (requires admin rights):

Using the built-in command:
```bash
just add-host myapp.test
just add-host traefik.test
```

Or manually edit hosts file:
```bash
# /etc/hosts (Linux/macOS) or C:\Windows\System32\drivers\etc\hosts (Windows)
127.0.0.1 myapp.test traefik.test
```

**Solution 2:** Use Chrome host resolver rules (no admin rights required):

If you don't have admin rights to modify the hosts file, you can use Chrome's host resolver rules:

```bash
# Windows
"C:\Program Files\Google\Chrome\Application\chrome.exe" --host-resolver-rules="MAP *.test 127.0.0.1"

# macOS
/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome --host-resolver-rules="MAP *.test 127.0.0.1"

# Linux
google-chrome --host-resolver-rules="MAP *.test 127.0.0.1"
```

This maps all domains matching your `WILDCARD_DOMAIN` pattern to localhost. Replace `*.test` with your actual `WILDCARD_DOMAIN` value from `.env`.

**Alternative:** Create a Chrome shortcut with the host resolver rules:
1. Right-click Chrome shortcut → Properties
2. Add to Target: `--host-resolver-rules="MAP *.test 127.0.0.1"`
3. Save and use this shortcut to launch Chrome

#### Service Not Accessible

**Problem:** 404 from Traefik

**Solution:** Check service labels:
```yaml
labels:
  - "traefik.enable=true"
  - "traefik.http.routers.myapp.rule=Host(`myapp.test`)"
  - "traefik.http.routers.myapp.entrypoints=web"
  - "traefik.http.services.myapp.loadbalancer.server.port=80"
```

#### Permission Issues

**Problem:** Permission denied in containers

**Solution:** Use sail user:
```bash
just exec-sail myapp composer install
```

### Debug Commands

```bash
# Check service status
just status

# View service logs
just logs traefik
just logs myapp

# Inspect network
just network
docker network inspect proxy

# Check container processes
docker ps --filter "network=proxy"

# Test connectivity
just exec myapp curl -I http://traefik.test:8080
```

### Getting Help

- Review service logs: `just logs <service>`
- Inspect network configuration: `just network`
- Check the project repository: https://gitlab.com/hmt-packages/laradock

---

## License

This project is open-sourced software licensed under the [MIT license](https://opensource.org/licenses/MIT).