set -xueo pipefail
cd "$(dirname "$0")"; source "project.properties"

$docker rm -f weber-test || true

$docker run -d \
  --add-host=host.docker.internal:$test_host \
  -e WEBER_FEATURES="www login auth_request" \
  -e SEMA_VERIFY_URL="http://host.docker.internal:8898/verify" \
  -e SEMA_CREATE_URL="http://host.docker.internal:8898/create" \
  -e SEMA_FORGET_URL="http://host.docker.internal:8898/forget" \
  -e SEMA_API_KEY="sema-api-key" \
  -e LOGIN_AUTHOR_URL="http://host.docker.internal:8899" \
  -e TZ="Europe/Moscow" \
  -p $test_port:8080 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

for i in $(seq 10) ; do code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:$test_port/health || true ) ; [ "$code" != "200" ] || break; sleep 1; done
[ "$code" = "200" ] || { echo "Сервер не готов!"; exit 1; }

curl -s "http://localhost:$test_port/login?return=/docs/page" | grep 'name="return" value="/docs/page"'
curl -s "http://localhost:$test_port/login?return=/docs/page" | grep 'name="user"'
curl -s -o /dev/null -w "%{http_code}" http://localhost:$test_port/login | grep '200'

curl -s -D- -o /dev/null -d 'user=admin&password=admin&return=/docs/page' http://localhost:$test_port/login | grep -i '^Location: /docs/page'
curl -s -D- -o /dev/null -d 'user=admin&password=admin' http://localhost:$test_port/login | grep -i '^Set-Cookie: X-Session=sess-admin'
curl -s -o /dev/null -w "%{http_code}" -H 'Cookie: X-Session=sess-admin' http://localhost:$test_port/ | grep '200'
curl -s http://127.0.0.1:8899/_log | grep '"path": "/basic"'
curl -s http://127.0.0.1:8898/_log | grep '"path": "/create"'

curl -s -o /dev/null -w "%{http_code}" -d 'user=admin&password=wrong' http://localhost:$test_port/login | grep '401'
curl -s -D- -o /dev/null -d 'user=admin&password=admin&return=//evil.com' http://localhost:$test_port/login | grep -i '^Location: /[[:space:]]*$'
echo OK
