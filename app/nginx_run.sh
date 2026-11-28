#!/bin/sh
set -eu -o pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

log_info "$0 Start ..."

NGINX_RUN_DEBUG=${NGINX_RUN_DEBUG:-}
export SERVICE_PATH="${SERVICE_PATH:-}"
export SERVICE_PORT="${SERVICE_PORT:-8080}"
export NGINX_ERROR_LOG="${NGINX_ERROR_LOG:-/dev/stdout warn}"
export NGINX_ACCESS_LOG="${NGINX_ACCESS_LOG:-off}"

export AUTH_URL="${AUTH_URL:-http://fake-authorized}"
export AUTH_SINGLE_USER="${AUTH_SINGLE_USER:-}"
export AUTH_SINGLE_PASS="${AUTH_SINGLE_PASS:-}"
export AUTH_HEADER_URI='iv-uri'
export AUTH_HEADER_METHOD='iv-method'
export AUTH_HEADER_SESSION='iv-session'
export CYCLE_PHASE_SECONDS="${CYCLE_PHASE_SECONDS:-30}"

log_info "$0 Prepare Nginx environment and configs ..."

mkdir -p /tmp/nginx/client_body \
         /tmp/nginx/proxy \
         /tmp/nginx/fastcgi \
         /tmp/nginx/uwsgi \
         /tmp/nginx/scgi
envsubst '$SERVICE_PATH $SERVICE_PORT $NGINX_ERROR_LOG $NGINX_ACCESS_LOG $AUTH_URL' < "/app/nginx.conf.template" > "/tmp/nginx/nginx.conf" 

if [ -n "$NGINX_RUN_DEBUG" ] ; then
    log_info "$0 Debug: Parts from nginx.conf: "
    cat "/tmp/nginx/nginx.conf" | grep -E '#envsubst'
    log_info "$0 Debug: Environments:"
    env|sort
fi

log_info "$0 Run nginx ..."
nginx -t -c "/tmp/nginx/nginx.conf" -e "/tmp/nginx/error.log" \
    || { cat "/tmp/nginx/nginx.conf" ; log_error "$0 Invalid Nginx-config!" ; }
exec nginx -g 'daemon off;' -c "/tmp/nginx/nginx.conf" -e "/tmp/nginx/error.log" "$@"
