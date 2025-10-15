ARG COMPOSER_VERSION=2
ARG NODE_VERSION=22
ARG PHP_VERSION=8.3

FROM composer:${COMPOSER_VERSION} AS composer

FROM mlocati/php-extension-installer:latest AS extension_installer

FROM node:${NODE_VERSION}-alpine AS node

FROM php:${PHP_VERSION}-fpm-alpine

ARG WWWGROUP
ARG TARGET_PATH=/var/www/html
ARG INSTALL_GD=false
ARG INSTALL_PCNTL=false
ARG INSTALL_PDO_MYSQL=false
ARG INSTALL_REDIS=false
ARG INSTALL_SWOOLE=false
ARG INSTALL_XDEBUG=false
ARG INSTALL_ZIP=false

WORKDIR ${TARGET_PATH}

ENV SUPERVISOR_PHP_COMMAND="/usr/local/sbin/php-fpm"
ENV SUPERVISOR_PHP_USER="root"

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
    [ "$INSTALL_SWOOLE" = "true" ] && extensions="$extensions swoole"; \
    [ "$INSTALL_XDEBUG" = "true" ] && extensions="$extensions xdebug"; \
    [ "$INSTALL_ZIP" = "true" ] && extensions="$extensions zip"; \
    [ -n "$extensions" ] && install-php-extensions $extensions || true

RUN apk add --no-cache \
    fish \
    git \
    shadow \
    su-exec \
    supervisor;

RUN addgroup -g ${WWWGROUP} sail
RUN adduser -D -s /bin/sh -G sail -u 1337 sail
RUN git config --global --add safe.directory ${TARGET_PATH}

COPY start-container /usr/local/bin/start-container
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY php.ini /usr/local/etc/php/conf.d/99-sail.ini
RUN chmod +x /usr/local/bin/start-container

EXPOSE 9000/tcp

ENTRYPOINT ["start-container"]
