set -ueo pipefail
cd "$(dirname $0)"; source project.properties

build_args=()
while IFS= read -r v; do
  build_args+=(--build-arg "$v=${!v}")
done < <(grep -oE '^[A-Z_0-9]+' project.properties)

set -x
$docker build . \
  -t "$BUILD_IMAGE" \
  "${build_args[@]}" \
  "$@" --progress=plain 2>&1 | tee $0.log #-$(date +%y%m%d-%H%M%S).log

echo OK
