
ARG FROM_IMAGE=nginx-njs:?
ARG SERVICE_NAME="service"
ARG SERVICE_VERSION="?.?.?"
ARG SERVICE_PORT=8080

FROM ${FROM_IMAGE}

#------application-----#

ARG SERVICE_NAME \
    SERVICE_VERSION \
    SERVICE_PORT
ENV SERVICE_PORT="${SERVICE_PORT}" \
    SERVICE_VERSION=${SERVICE_VERSION} \
    SERVICE_NAME=${SERVICE_NAME}

COPY . /
#RUN chmod 0755 /app/${SERVICE_NAME}/*.sh

EXPOSE ${SERVICE_PORT}
# "-c" не убирать, иначе не резольвится переменная SERVICE_NAME!
ENTRYPOINT ["sh", "-c", "/app/${SERVICE_NAME}/entrypoint.sh"]
