#!/bin/sh
set -eu -o pipefail

APP_DIR="$(dirname $0)"
source $APP_DIR/s3lib.sh

TIMECODE=$(date +%Y%m%d%H%M%S)
WWW_LINK="${WWW_LINK:-/tmp/www}"
new_dir="$WWW_LINK-$TIMECODE"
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

content_path="$(realpath -m "${new_dir}/${SERVICE_PATH}")"
s3exp "${S3_WWW_FILE}" "${content_path}" "${S3_UNPACK_TYPE}"

# Временный симлинк на новую директорию
ln -sfnT "$new_dir" "$temp_link"
# Удаляем $WWW_LINK если это не симлинк, иначе это помешает атомарной замене
[ -L "$WWW_LINK" ] || rm -rf "$WWW_LINK" || true
# Атомарная (одна операция ОС) переименование временного симлинка в целевой
mv -Tf "$temp_link" "$WWW_LINK"
UPDATED=1

printf '%s\n' "$TIMECODE" > "${content_path}/last_update.txt"
# Удаляем каталоги по маске "$WWW_LINK-${TIMECODE}" на которые симлинк уже не ссылается
find "$(dirname "$WWW_LINK")" -maxdepth 1 -type d -name "$(basename "$WWW_LINK")-*" ! -samefile "$WWW_LINK" -exec rm -rf {} +
