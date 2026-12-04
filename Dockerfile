# syntax=docker/dockerfile:1

ARG FROM_IMAGE=nginx-njs:2
ARG SERVICE_PORT=8080
ARG WEBER_VERSION="?.?.?"

FROM ${FROM_IMAGE}

#--------system--------#

#ENV DEBIAN_FRONTEND=noninteractive
#RUN apt-get update \
#    && apt-get install -y --no-install-recommends \
#        ca-certificates \
#        curl \
#        unzip \
#    && rm -rf /var/lib/apt/lists/*

#------application-----#

ARG SERVICE_PORT
ARG WEBER_VERSION
ENV SERVICE_PORT="${SERVICE_PORT}" \
    WEBER_VERSION=${WEBER_VERSION}

COPY . /
RUN chmod 0755 /app/weber/*.sh

EXPOSE ${SERVICE_PORT}
ENTRYPOINT ["sh", "/app/weber/entrypoint.sh"]
