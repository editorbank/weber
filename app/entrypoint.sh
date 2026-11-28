#!/bin/sh
set -eu -o pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

log_info "$0 Start ..."

UPDATE_SCRIPT="${UPDATE_SCRIPT:-"s3update.sh"}"
UPDATE_INTERVAL_MINUTES="${UPDATE_INTERVAL_MINUTES:-60}"

$APP_DIR/interval_run.sh "$UPDATE_INTERVAL_MINUTES" "$APP_DIR/$UPDATE_SCRIPT"

exec $APP_DIR/nginx_run.sh
