set -e -x
cd "$(dirname $0)"; source "project.properties"

docker build . -t $BUILD_IMAGE "$@"
