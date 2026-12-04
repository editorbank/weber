set -xueo pipefail
cd "$(dirname $0)"; source "project.properties"

$docker build . \
  -t $BUILD_IMAGE \
  --build-arg "FROM_IMAGE=${FROM_IMAGE}" \
  --build-arg "SERVICE_PORT=${SERVICE_PORT}" \
  --build-arg "WEBER_VERSION=${WEBER_VERSION}" \
  "$@" 2>&1 | tee build-$(date +%y%m%d-%H%M%S).log
