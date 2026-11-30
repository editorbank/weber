#!/bin/sh
set -eu -o pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

log_info "$0 Start ..."

NGINX_RUN_DEBUG=${NGINX_RUN_DEBUG:-}

export SERVICE_PATH="${SERVICE_PATH:-}"
export SERVICE_PORT="${SERVICE_PORT:-8080}"
export NGINX_ERROR_LOG="${NGINX_ERROR_LOG:-/dev/stdout warn}"
export NGINX_ACCESS_LOG="${NGINX_ACCESS_LOG:-off}"

NGINX_CONF_FEATURES=${WEBER_FEATURES:-"www"}
# feature auth_request
export AUTH_REQUEST_URL="${AUTH_REQUEST_URL:-}"
export AUTH_REQUEST_HEADER_URI="${AUTH_REQUEST_HEADER_URI:-"iv-uri"}"
export AUTH_REQUEST_HEADER_METHOD="${AUTH_REQUEST_HEADER_METHOD:-"iv-method"}"
export AUTH_REQUEST_HEADER_SESSION="${AUTH_REQUEST_HEADER_SESSION:-"iv-session"}"
# feature basic
export AUTH_BASIC_REALM_NAME="${AUTH_BASIC_REALM_NAME:-"Restricted"}"
export AUTH_BASIC_USER_FILE="${AUTH_BASIC_USER_FILE:-"/tmp/nginx/.htpasswd"}"
# feature single
export AUTH_SINGLE_USER="${AUTH_SINGLE_USER:-}"
export AUTH_SINGLE_PASS="${AUTH_SINGLE_PASS:-}"
# feature cycle
export CYCLE_PHASE_SECONDS="${CYCLE_PHASE_SECONDS:-30}"
# feature proxy
export PROXY_UPSTREAM_URL="${PROXY_UPSTREAM_URL:-}"


# Создание временных директорий для запуска Nginx от не привилегированного пользователя
log_info "$0 Prepare Nginx environment and configs ..."
mkdir -p /tmp/nginx/client_body \
         /tmp/nginx/proxy \
         /tmp/nginx/fastcgi \
         /tmp/nginx/uwsgi \
         /tmp/nginx/scgi
# Создание файла конфигурации Nginx из частей по указанным фичам 
envsubst_vars=$(env | awk -F'=' '{printf "%s$%s", sep, $1; sep=" "}')
envsubst "$envsubst_vars" < $($APP_DIR/nxcfg.sh "$WEBER_FEATURES") > "/tmp/nginx/nginx.conf" 
# Печать результирующего файла конфигурации в режиме отладки
if [ -n "$NGINX_RUN_DEBUG" ] ; then
    log_info "$0 [DEBUG] nginx.conf: "
    cat "/tmp/nginx/nginx.conf" | grep -E '#envsubst'
    log_info "$0 [DEBUG] Environments:"
    env|sort
fi

log_info "$0 Run nginx ..."
nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -t \
    || { cat "/tmp/nginx/nginx.conf" ; log_error "$0 Invalid Nginx-config!" ; }
exec nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -g 'daemon off;' "$@"
