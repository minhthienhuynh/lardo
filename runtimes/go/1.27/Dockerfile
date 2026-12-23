ARG GO_VERSION=1.27
ARG NODE_VERSION=24

FROM node:${NODE_VERSION}-alpine AS node

FROM golang:${GO_VERSION}-alpine

ARG WWWGROUP=1000
ARG WORKDIR=/var/www/html

WORKDIR ${WORKDIR}

ENV WORKDIR=${WORKDIR}
ENV HOME=/home/sail
ENV GOPATH=/home/sail/go
ENV PATH=/home/sail/go/bin:${PATH}
ENV GOCACHE=/home/sail/.cache/go-build
ENV SUPERVISOR_GO_COMMAND="npm run dev:server"
ENV SUPERVISOR_GO_USER="sail"
ENV TZ=UTC
ENV LANG=C.UTF-8

COPY --from=node /usr/local/share /usr/local/share
COPY --from=node /usr/local/lib /usr/local/lib
COPY --from=node /usr/local/include /usr/local/include
COPY --from=node /usr/local/bin /usr/local/bin/
COPY --from=node /opt /opt

RUN apk add --no-cache ca-certificates git gosu supervisor shadow bash tzdata \
    && ln -snf /usr/share/zoneinfo/$TZ /etc/localtime \
    && echo $TZ > /etc/timezone

RUN groupadd --force --non-unique -g "${WWWGROUP}" sail \
    && useradd -ms /bin/bash --no-user-group -g sail -u 1337 sail \
    && mkdir -p "${GOPATH}" "${GOCACHE}" \
    && chown -R sail:sail /home/sail \
    && git config --system --add safe.directory "${WORKDIR}"

COPY start-container /usr/local/bin/start-container
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
RUN chmod +x /usr/local/bin/start-container

EXPOSE 8000/tcp
ENTRYPOINT ["start-container"]
