set -xueo pipefail
cd "$(dirname $0)"; source "project.properties"

$docker rm -f weber-test || true

$docker run -d \
  -e TZ="Europe/Moscow" \
  -p $test_port:8080 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

for i in $(seq 10) ; do code=$( curl -s -o /dev/null --max-time 5 -w "%{http_code}" http://localhost:$test_port/health || true ) ; [ "$code" != "200" ] || break; sleep 1; done
[ "$code" = "200" ] || { echo "Сервер не готов!"; exit 1; }

curl -v http://localhost:$test_port/ 2>&1 | grep 'Welcome'

echo OK
