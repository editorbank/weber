#!/bin/sh
set -ueo pipefail

APP_DIR="$(dirname $0)"
source $APP_DIR/s3lib.sh

S3_HTPASSWD_FILE="${S3_HTPASSWD_FILE:-"htpasswd.txt"}"
target_link="${AUTH_BASIC_USER_FILE:-"/tmp/nginx/.htpasswd"}"
new_file="$target_link-$(date +%Y%m%d%H%M%S)"
temp_link="$new_file.link.tmp"
UPDATED=0

cleanup() {
    rm -f "$temp_link"
    if [ "$UPDATED" -eq 0 ]; then
        rm -rf "$new_file"
    fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

content_path="$(realpath -m "${new_file}")"
s3get "${S3_HTPASSWD_FILE}" "${content_path}"

# Временный симлинк на новую цель
ln -sfnT "$new_file" "$temp_link"
# Удаляем $target_link если это не симлинк, иначе это помешает атомарной замене
[ -L "$target_link" ] || rm -rf "$target_link" || true
# Атомарная (одна операция ОС) переименование временного симлинка в целевой
mv -Tf "$temp_link" "$target_link"
UPDATED=1

# Удаляем объекты по маске "$target_link-*" на которые симлинк уже не ссылается
find "$(dirname "$target_link")" -maxdepth 1 -name "$(basename "$target_link")-*" ! -path "$(readlink "$target_link")" -exec rm -rf {} +
