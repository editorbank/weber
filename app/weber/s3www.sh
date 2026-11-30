#!/bin/sh
set -eu -o pipefail

APP_DIR="$(dirname $0)"
source $APP_DIR/s3lib.sh

SERVICE_PATH="${SERVICE_PATH:-"/"}"
S3_WWW_UNPACK_TYPE="${S3_WWW_UNPACK_TYPE:-auto}"
TIMECODE=$(date +%Y%m%d%H%M%S)
target_link="/tmp/www"
new_dir="$target_link-$TIMECODE"
temp_link="$new_dir.link.tmp"
UPDATED=0

cleanup() {
    rm -f "$temp_link"
    if [ "$UPDATED" -eq 0 ]; then
        rm -rf "$new_dir"
    fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

content_path="$(realpath -m "${new_dir}${SERVICE_PATH}")"
s3exp "${S3_WWW_FILE}" "${content_path}" "${S3_WWW_UNPACK_TYPE}"

# Временный симлинк на новую директорию
ln -sfnT "$new_dir" "$temp_link"
# Удаляем $target_link если это не симлинк, иначе это помешает атомарной замене
[ -L "$target_link" ] || rm -rf "$target_link" || true
# Атомарная (одна операция ОС) переименование временного симлинка в целевой
mv -Tf "$temp_link" "$target_link"
UPDATED=1

printf '%s\n' "$TIMECODE" > "${content_path}/last_update.txt"
# Удаляем объекты по маске "$target_link-*" на которые симлинк уже не ссылается
find "$(dirname "$target_link")" -maxdepth 1 -name "$(basename "$target_link")-*" ! -path "$(readlink "$target_link")" -exec rm -rf {} +
