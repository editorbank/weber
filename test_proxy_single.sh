set -xueo pipefail
cd "$(dirname $0)"; source "project.properties"

docker rm -f weber-test

docker run -d \
  --add-host=host.docker.internal:host-gateway \
  -e NGINX_ACCESS_LOG="/dev/stdout" \
  -e NGINX_RUN_DEBUG="1" \
  \
  -e WEBER_FEATURES="proxy single" \
  -e PROXY_UPSTREAM_URL="http://host.docker.internal:8888/" \
  -e AUTH_SINGLE_USER="admin" \
  -e AUTH_SINGLE_PASS="admin" \
  \
  -e SERVICE_PATH="/dbt_docs/ift" \
  -e SERVICE_PORT=81 \
  -e TZ="Europe/Moscow" \
  -p 8081:81 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

for i in $(seq 10) ; do code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:8081/status || true ) ; [ "$code" != "200" ] || break; sleep 1; done
[ "$code" = "200" ] || { echo "Сервер не готов!"; exit 1; }

curl -f http://localhost:8081/status
curl -s -o /dev/null -w "%{http_code}" http://localhost:8081/dbt_docs/ift/ | grep '401'
curl -f -u 'admin:admin' http://localhost:8081/dbt_docs/ift/
echo OK
