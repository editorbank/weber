
ARG FROM_IMAGE=nginx-njs:?
ARG SERVICE_NAME="service"
ARG SERVICE_VERSION="?.?.?"
ARG SERVICE_PORT=8080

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

ARG SERVICE_NAME
ARG SERVICE_VERSION
ARG SERVICE_PORT
ENV SERVICE_PORT="${SERVICE_PORT}" \
    SERVICE_VERSION=${SERVICE_VERSION}

COPY . /
RUN chmod 0755 /app/${SERVICE_NAME}/*.sh

EXPOSE ${SERVICE_PORT}
ENTRYPOINT ["sh", "/app/${SERVICE_NAME}/entrypoint.sh"]
