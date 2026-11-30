set -xueo pipefail
cd "$(dirname $0)"; source "project.properties"

docker rm -f weber-test

docker run -d \
  -e TZ="Europe/Moscow" \
  -p 8080:8080 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

sleep 1

curl -f http://localhost:8080/ | grep 'Welcome'
echo OK
