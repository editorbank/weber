set -xueo pipefail
cd "$(dirname "$0")"; source "project.properties"

$docker rm -f weber-test || true

$docker run -d \
  --add-host=host.docker.internal:$test_host \
  -e NGINX_RUN_DEBUG="1" \
  -e WEBER_FEATURES="www auth_request login" \
  -e SEMA_VERIFY_URL="http://host.docker.internal:8898/verify" \
  -e SEMA_CREATE_URL="http://host.docker.internal:8898/create" \
  -e SEMA_FORGET_URL="http://host.docker.internal:8898/forget" \
  -e SEMA_API_KEY="super-secret-key-value-12345" \
  -e LOGIN_AUTHOR_URL="http://host.docker.internal:8899" \
  -e TZ="Europe/Moscow" \
  -p $test_port:8080 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

for i in $(seq 10) ; do code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:$test_port/health || true ) ; [ "$code" != "200" ] || break; sleep 1; done
[ "$code" = "200" ] || { echo "Сервер не готов!"; exit 1; }

! $docker exec weber-test cat /tmp/nginx/nginx.conf | grep -q 'super-secret-key-value-12345'
! $docker logs weber-test 2>&1 | grep '\[DEBUG\] nginx.conf:' | grep -q 'super-secret-key-value-12345'
echo OK
