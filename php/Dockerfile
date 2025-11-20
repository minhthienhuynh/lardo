ARG COMPOSER_VERSION=2
ARG NODE_VERSION=22
ARG PHP_TAG=8.3-cli

FROM composer:${COMPOSER_VERSION} AS composer

FROM mlocati/php-extension-installer:latest AS extension_installer

FROM node:${NODE_VERSION}-alpine AS node

FROM php:${PHP_TAG}-alpine

ARG WWWGROUP
ARG WORKDIR=/var/www/html
ARG INSTALL_GD=false
ARG INSTALL_PCNTL=false
ARG INSTALL_PDO_MYSQL=false
ARG INSTALL_REDIS=false
ARG INSTALL_SWOOLE=false
ARG INSTALL_SOCKETS=false
ARG INSTALL_XDEBUG=false
ARG INSTALL_ZIP=false

WORKDIR ${WORKDIR}

ENV WORKDIR=${WORKDIR}
ENV SUPERVISOR_PHP_COMMAND="/usr/local/bin/php -d variables_order=EGPCS ${WORKDIR}/artisan serve --host=0.0.0.0"
ENV SUPERVISOR_PHP_USER="sail"

COPY --from=composer /usr/bin/composer /usr/bin/composer
COPY --from=extension_installer /usr/bin/install-php-extensions /usr/local/bin/
COPY --from=node /usr/lib /usr/lib
COPY --from=node /usr/local/share /usr/local/share
COPY --from=node /usr/local/lib /usr/local/lib
COPY --from=node /usr/local/include /usr/local/include
COPY --from=node /usr/local/bin /usr/local/bin/

RUN set -eux; \
    extensions=""; \
    [ "$INSTALL_GD" = "true" ] && extensions="$extensions gd"; \
    [ "$INSTALL_PCNTL" = "true" ] && extensions="$extensions pcntl"; \
    [ "$INSTALL_PDO_MYSQL" = "true" ] && extensions="$extensions pdo_mysql"; \
    [ "$INSTALL_REDIS" = "true" ] && extensions="$extensions redis"; \
    [ "$INSTALL_SOCKETS" = "true" ] && extensions="$extensions sockets"; \
    [ "$INSTALL_SWOOLE" = "true" ] && extensions="$extensions swoole"; \
    [ "$INSTALL_XDEBUG" = "true" ] && extensions="$extensions xdebug"; \
    [ "$INSTALL_ZIP" = "true" ] && extensions="$extensions zip"; \
    [ -n "$extensions" ] && install-php-extensions $extensions || true

RUN apk add --no-cache \
    zsh \
    curl \
    git \
    shadow \
    su-exec \
    supervisor;

RUN addgroup -S -g ${WWWGROUP} sail
RUN adduser -D -S -s /bin/sh -G sail -u 1337 sail
RUN git config --global --add safe.directory ${WORKDIR}

# Install oh-my-zsh and zsh-autosuggestions for sail user
RUN su-exec sail sh -c "$(curl -fsSL https://raw.github.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
RUN su-exec sail git clone https://github.com/zsh-users/zsh-autosuggestions /home/sail/.oh-my-zsh/custom/plugins/zsh-autosuggestions
RUN su-exec sail sed -i 's/plugins=(git)/plugins=(git zsh-autosuggestions)/' /home/sail/.zshrc

COPY start-container /usr/local/bin/start-container
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY php.ini /usr/local/etc/php/conf.d/99-sail.ini
RUN chmod +x /usr/local/bin/start-container

ENTRYPOINT ["start-container"]
