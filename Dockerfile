ARG BASE_IMAGE=registry.astralinux.ru/library/astra/ubi18:latest
FROM ${BASE_IMAGE}
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        nginx \
        unzip \
    && rm -rf /var/lib/apt/lists/*

ARG SERVICE_PORT="8080"
ENV SERVICE_PORT="${SERVICE_PORT}" \
    UPDATE_INTERVAL_MINUTES=60

COPY . /
RUN chmod 0755 /app/*.sh

EXPOSE ${SERVICE_PORT}
ENTRYPOINT ["/app/entrypoint.sh"]
