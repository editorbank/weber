#!/bin/sh
set -eu -o pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

log_info "$0 Start ..."

NGINX_RUN_DEBUG=${NGINX_RUN_DEBUG:-}

export SERVICE_PATH="${SERVICE_PATH:-"/"}"
export SERVICE_PORT="${SERVICE_PORT:-8080}"
export NGINX_ERROR_LOG="${NGINX_ERROR_LOG:-"/dev/stdout warn"}"
export NGINX_ACCESS_LOG="${NGINX_ACCESS_LOG:-off}"

WEBER_FEATURES=${WEBER_FEATURES:-"www"}
# feature auth_request
export AUTH_REQUEST_URL="${AUTH_REQUEST_URL:-}"
export AUTH_REQUEST_HEADER_URI="${AUTH_REQUEST_HEADER_URI:-"X-Original-URI"}"
export AUTH_REQUEST_HEADER_METHOD="${AUTH_REQUEST_HEADER_METHOD:-"X-Original-Method"}"
export AUTH_REQUEST_HEADER_SESSION="${AUTH_REQUEST_HEADER_SESSION:-"X-Original-Session"}"
# feature basic
export AUTH_BASIC_REALM_NAME="${AUTH_BASIC_REALM_NAME:-"Restricted"}"
export AUTH_BASIC_USER_FILE="${AUTH_BASIC_USER_FILE:-"/tmp/nginx/.htpasswd"}"
# feature single
export AUTH_SINGLE_USER="${AUTH_SINGLE_USER:-}"
export AUTH_SINGLE_PASS="${AUTH_SINGLE_PASS:-}"
# feature cycle
export CYCLE_PHASE_SECONDS="${CYCLE_PHASE_SECONDS:-30}"
# feature proxy
export PROXY_UPSTREAM_URL="${PROXY_UPSTREAM_URL:-"http://127.0.0.1:${SERVICE_PORT}/favicon.ico"}"

# Создание временных директорий для запуска Nginx от не привилегированного пользователя
log_info "$0 Prepare Nginx environment and configs ..."
mkdir -p /tmp/nginx/client_body \
         /tmp/nginx/proxy \
         /tmp/nginx/fastcgi \
         /tmp/nginx/uwsgi \
         /tmp/nginx/scgi

#Корневой www каталог и welcome.html по умолчанию
mkdir -p /tmp/nginx/www
cat <<EOF >/tmp/nginx/www/welcome.html
<html>
<head><title>Welcome</title></head>
<body>
<center><h1>Welcome</h1></center>
<hr><center>weber/${WEBER_VERSION}</center>
</body>
</html>
EOF
ln -sfnT /tmp/nginx/www /tmp/www


# Создание файла конфигурации Nginx из частей по указанным фичам 
envsubst_vars=$(env | awk -F'=' '{printf "%s$%s", sep, $1; sep=" "}')
$APP_DIR/nxcfg.sh "$WEBER_FEATURES" | envsubst "$envsubst_vars" > "/tmp/nginx/nginx.conf" 
# Печать результирующего файла конфигурации в режиме отладки
[ -z "$NGINX_RUN_DEBUG" ] || {
    log_info "$0 [DEBUG] envsubst_vars: $envsubst_vars"
    log_info "$0 [DEBUG] result nginx.conf: "
    cat -n "/tmp/nginx/nginx.conf" | sed 's/^/[DEBUG] nginx.conf:/'
    log_info "$0 [DEBUG] Environments:"
    env|sort| sed 's/^/[DEBUG] env: /'
}

log_info "$0 Run nginx ..."
nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -t \
    || { cat -n "/tmp/nginx/nginx.conf" ; log_error "$0 Invalid Nginx-config! See above the lines starting with \"nginx: [emerg]\"." ; }
exec nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -g 'daemon off;' "$@"
