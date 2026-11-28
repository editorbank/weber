# syntax=docker/dockerfile:1

ARG FROM_IMAGE=nginx-njs:2
ARG SERVICE_PORT=8080

FROM ${FROM_IMAGE}

ARG SERVICE_PORT

#--------system--------#

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        unzip \
    && rm -rf /var/lib/apt/lists/*

#------application-----#

ENV SERVICE_PORT="${SERVICE_PORT}" \
    UPDATE_INTERVAL_MINUTES=60

COPY . /
RUN chmod 0755 /app/*.sh

EXPOSE ${SERVICE_PORT}
ENTRYPOINT ["sh", "/app/entrypoint.sh"]
