set -xueo pipefail
cd "$(dirname "$0")"; source "project.properties"

$docker rm -f weber-test || true

$docker run -d \
  --add-host=host.docker.internal:$test_host \
  -e NGINX_ACCESS_LOG="/dev/stdout" \
  -e NGINX_RUN_DEBUG="1" \
  \
  -e WEBER_FEATURES="www auth_request login" \
  -e SEMA_VERIFY_URL="http://host.docker.internal:8898/verify" \
  -e SEMA_CREATE_URL="http://host.docker.internal:8898/create" \
  -e SEMA_FORGET_URL="http://host.docker.internal:8898/forget" \
  -e SEMA_API_KEY="sema-api-key" \
  -e LOGIN_AUTHOR_URL="http://host.docker.internal:8899" \
  \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -e S3_PROTOCOL="http" \
  -e S3_HOST="$test_host" \
  -e S3_PORT="8888" \
  -e S3_BUCKET="bucket1" \
  -e S3_WWW_FILE="dbt_docs.zip" \
  -e S3_ACCESS_KEY="S3_ACCESS_KEY" \
  -e S3_SECRET_KEY="S3_SECRET_KEY" \
  \
  -e SERVICE_PATH="/dbt_docs/ift" \
  -e SERVICE_PORT=8181 \
  -e TZ="Europe/Moscow" \
  -p $test_port:8181 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

for i in $(seq 10) ; do code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:$test_port/health || true ) ; [ "$code" != "200" ] || break; sleep 1; done
[ "$code" = "200" ] || { echo "Сервер не готов!"; exit 1; }

curl -s -o /dev/null -w "%{http_code}" http://localhost:$test_port/dbt_docs/ift/ | grep '302'
curl -f -H 'Cookie: X-Session=renew' http://localhost:$test_port/dbt_docs/ift/
echo OK
