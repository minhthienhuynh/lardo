ARG COMPOSER_VERSION=2
ARG NODE_VERSION=22
ARG PHP_TAG=8.3-cli

FROM composer:${COMPOSER_VERSION} AS composer

FROM mlocati/php-extension-installer:2 AS extension_installer

FROM node:${NODE_VERSION}-alpine AS node

FROM php:${PHP_TAG}-alpine

ARG PHP_TAG
ARG WWWGROUP
ARG WORKDIR=/var/www/html
ARG PHP_EXTENSIONS=""
ARG XDEBUG_MODE=off

WORKDIR ${WORKDIR}

ENV WORKDIR=${WORKDIR}
ENV SUPERVISOR_PHP_COMMAND="/usr/local/bin/php -d variables_order=EGPCS ${WORKDIR}/artisan serve --host=0.0.0.0"
ENV SUPERVISOR_PHP_USER="sail"
ENV PLAYWRIGHT_BROWSERS_PATH=0
ENV TZ=UTC
ENV LANG=C.UTF-8

COPY --from=composer /usr/bin/composer /usr/bin/composer
COPY --from=extension_installer /usr/bin/install-php-extensions /usr/local/bin/
COPY --from=node /usr/lib /usr/lib
COPY --from=node /usr/local/share /usr/local/share
COPY --from=node /usr/local/lib /usr/local/lib
COPY --from=node /usr/local/include /usr/local/include
COPY --from=node /usr/local/bin /usr/local/bin/
COPY --from=node /opt /opt

RUN extensions="$PHP_EXTENSIONS"; \
    if [ -n "$XDEBUG_MODE" ] && [ "$XDEBUG_MODE" != "off" ]; then \
        extensions="xdebug $extensions"; \
    fi; \
    if [ -n "$extensions" ]; then install-php-extensions $extensions; fi

RUN apk add --no-cache \
    git \
    shadow \
    su-exec \
    supervisor \
    tzdata;

RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

RUN if php -r 'exit(PHP_VERSION_ID >= 80200 ? 0 : 1);'; then \
        if php -r 'exit(PHP_VERSION_ID >= 80300 ? 0 : 1);'; then \
            cpx_constraint='cpx/cpx:^2.0'; \
        else \
            cpx_constraint='cpx/cpx:^1.0'; \
        fi; \
        COMPOSER_HOME=/usr/local/share/composer composer global require --no-interaction --no-progress "$cpx_constraint"; \
        ln -sf /usr/local/share/composer/vendor/bin/cpx /usr/local/bin/cpx; \
        chmod -R a+rwX /usr/local/share/composer; \
    else \
        echo 'Skipping cpx: requires PHP 8.2 or higher'; \
    fi

RUN groupadd -f -g ${WWWGROUP} sail
RUN adduser -D -s /bin/sh -G sail -u 1337 sail
RUN git config --system --add safe.directory ${WORKDIR}

# FPM workers must run as sail to match the mounted app owner.
COPY zz-sail.conf /tmp/zz-sail.conf
RUN case "$PHP_TAG" in \
        *-fpm) cp /tmp/zz-sail.conf /usr/local/etc/php-fpm.d/zz-sail.conf ;; \
    esac; \
    rm -f /tmp/zz-sail.conf

COPY start-container /usr/local/bin/start-container
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY php.ini /usr/local/etc/php/conf.d/99-sail.ini
COPY xdebug2.ini xdebug3.ini /tmp/
RUN if php -r 'exit(PHP_VERSION_ID < 70200 ? 0 : 1);'; then \
        mv /tmp/xdebug2.ini /usr/local/etc/php/conf.d/zz-xdebug.ini; \
    else \
        mv /tmp/xdebug3.ini /usr/local/etc/php/conf.d/zz-xdebug.ini; \
    fi; \
    rm -f /tmp/xdebug2.ini /tmp/xdebug3.ini
RUN chmod +x /usr/local/bin/start-container

ENTRYPOINT ["start-container"]
