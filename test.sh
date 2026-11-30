set -e -x
cd "$(dirname $0)"; source "project.properties"

docker rm -f weber-test

#AUTH_REQUEST_URL="http://host.docker.internal:8888/dbt_docs/"  # на локал хост машины на которой запущен докер образ
#AUTH_REQUEST_URL="http://localhost:81/status" # на этот же сервис страница статуса Nginx
AUTH_REQUEST_URL="http://single-only" # на заглушку только для пользователя c логином и паролем из переменных AUTH_SINGLE_USER и AUTH_SINGLE_PASS
#AUTH_REQUEST_URL="http://fake-authorized" # на тестовую заглушку которая всегда отвечает со статусом 200
#AUTH_REQUEST_URL="http://fake-unauthorized" # на тестовую заглушку которая всегда отвечает со статусом 401
#AUTH_REQUEST_URL="http://fake-cycles" # на тестовую заглушку которая меняет статус 200/401 с длительностью фазы в переменной CYCLE_PHASE_SECONDS


docker run -d \
  --add-host=host.docker.internal:host-gateway \
  -e AUTH_REQUEST_URL="$AUTH_REQUEST_URL" \
  -e AUTH_SINGLE_USER="admin" \
  -e AUTH_SINGLE_PASS="admin" \
  -e CYCLE_PHASE_SECONDS=30 \
  -e TZ="Europe/Moscow" \
  -e NGINX_ACCESS_LOG="/dev/stdout compact" \
  -e S3_PROTOCOL="http" \
  -e S3_HOST="host.docker.internal" \
  -e S3_PORT="8888" \
  -e S3_BUCKET="bucket1" \
  -e S3_WWW_FILE="dbt_docs.zip" \
  -e S3_ACCESS_KEY="S3_ACCESS_KEY" \
  -e S3_SECRET_KEY="S3_SECRET_KEY" \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -e SERVICE_PATH="/dbt_docs/ift" \
  -e SERVICE_PORT=81 \
  -p 8080:81 \
  -u 11111 \
  --name weber-test \
  -e NGINX_RUN_DEBUG="1" \
  $BUILD_IMAGE
