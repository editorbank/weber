set -xueo pipefail
cd "$(dirname $0)"; source project.properties

set -x

echo $docker push "$BUILD_IMAGE"

echo OK