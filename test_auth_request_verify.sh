set -xueo pipefail
cd "$(dirname "$0")"; source "project.properties"

$docker rm -f weber-test || true

$docker run -d \
  --add-host=host.docker.internal:$test_host \
  -e WEBER_FEATURES="www auth_request login" \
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

curl -s -o /dev/null -w "%{http_code}" -H 'Cookie: X-Session=renew' http://localhost:$test_port/ | grep '200'

curl -s -o /dev/null -w "%{http_code}" http://localhost:$test_port/ | grep '302'
curl -s -D- -o /dev/null http://localhost:$test_port/docs/ | grep -i '^Location: /login?return=/docs/'

curl -s -o /dev/null -w "%{http_code}" -H 'Cookie: X-Session=bad' http://localhost:$test_port/ | grep '302'
curl -s http://127.0.0.1:8898/_log | grep '"cookie": "X-Session=bad"'
curl -s http://127.0.0.1:8898/_log | grep '"api_key": "sema-api-key"'
echo OK
