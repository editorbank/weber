set -xueo pipefail
cd "$(dirname $0)"; source "project.properties"

docker rm -f weber-test

docker run -d \
  --add-host=host.docker.internal:host-gateway \
  -e NGINX_ACCESS_LOG="/dev/stdout" \
  -e NGINX_RUN_DEBUG="1" \
  \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -e S3_PROTOCOL="http" \
  -e S3_HOST="host.docker.internal" \
  -e S3_PORT="8888" \
  -e S3_BUCKET="bucket1" \
  -e S3_WWW_FILE="dbt_docs.zip" \
  -e S3_ACCESS_KEY="S3_ACCESS_KEY" \
  -e S3_SECRET_KEY="S3_SECRET_KEY" \
  \
  -e SERVICE_PATH="/dbt_docs/ift" \
  -e SERVICE_PORT=81 \
  -e TZ="Europe/Moscow" \
  -p 8081:81 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

sleep 2

curl -f http://localhost:8081/status
curl -f http://localhost:8081/dbt_docs/ift/
echo OK
