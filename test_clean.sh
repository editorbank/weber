set -e -x
cd "$(dirname $0)"; source "project.properties"

docker rm -f weber-test

#  -e WEBER_FEATURES=www \

docker run -d \
  \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -e S3_WWW_FILE="dbt_docs.zip" \
  \
  -e S3_PROTOCOL="http" \
  -e S3_HOST="host.docker.internal" \
  -e S3_PORT="8888" \
  -e S3_BUCKET="bucket1" \
  -e S3_ACCESS_KEY="S3_ACCESS_KEY" \
  -e S3_SECRET_KEY="S3_SECRET_KEY" \
  \
  -e TZ="Europe/Moscow" \
  -p 8080:8080 \
  -u 11111 \
  --name weber-test \
  $BUILD_IMAGE

sleep 2

curl http://localhost:8080/