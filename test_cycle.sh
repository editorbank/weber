set -xueo pipefail
cd "$(dirname "$0")"; source "project.properties"

$docker rm -f weber-test || true

PHASE=$(( (55 - ($(date -u +%s) % 120) + 120) % 120 ))

$docker run -d \
  -e WEBER_FEATURES="www cycle" \
  -e CYCLE_PHASE_SECONDS="$PHASE" \
  -e NGINX_ACCESS_LOG="/dev/stdout cycle" \
  -e TZ="Europe/Moscow" \
  -p $test_port:8080 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

for i in $(seq 10) ; do code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:$test_port/health || true ) ; [ "$code" != "200" ] || break; sleep 1; done
[ "$code" = "200" ] || { echo "Сервер не готов!"; exit 1; }

code=""
for i in $(seq 10) ; do
    code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:$test_port/ || true )
    [ "$code" = "200" ] && break
    sleep 1
done
[ "$code" = "200" ] || { echo "Нет ответа 200 от цикла!"; exit 1; }

code=""
for i in $(seq 10) ; do
    code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:$test_port/ || true )
    [ "$code" = "401" ] && break
    sleep 1
done
[ "$code" = "401" ] || { echo "Нет ответа 401 от цикла!"; exit 1; }

logs=""
for i in $(seq 5) ; do
    logs=$( $docker logs weber-test 2>&1 )
    echo "$logs" | grep -q 'cycle=200' && echo "$logs" | grep -q 'cycle=401' && break
    sleep 1
done
! echo "$logs" | grep -q 'js exception'
echo "$logs" | grep -q 'cycle=200'
echo "$logs" | grep -q 'cycle=401'
echo OK
