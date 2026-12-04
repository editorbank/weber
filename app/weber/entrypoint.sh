#!/bin/sh
set -eu -o pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

log_info "$0 Start ..."

NGINX_RUN_DEBUG=${NGINX_RUN_DEBUG:-}
WEBER_FEATURES=${WEBER_FEATURES:-"www"}

# Создание файла конфигурации Nginx из частей по указанным фичам 
source $APP_DIR/weber.sh init_exec "$WEBER_FEATURES"
# Собираем список переменных из шаблона
envsubst_vars="$( $APP_DIR/weber.sh conf_print "$WEBER_FEATURES" | grep -oE '\$\{?[A-Z_0-9]+\}?' | sort -u | tr '\n' ' ')"
# подставляем значения переменных и пишем резултат в конфиг
$APP_DIR/weber.sh conf_print "$WEBER_FEATURES" | envsubst "$envsubst_vars" > "/tmp/nginx/nginx.conf" 
# Печать результирующего файла конфигурации в режиме отладки
[ -z "$NGINX_RUN_DEBUG" ] || {
    log_info "$0 [DEBUG] common init.sh:"
    $APP_DIR/weber.sh init_print "$WEBER_FEATURES" | cat -n | sed 's/^/[DEBUG] init.sh:/'
    log_info "$0 [DEBUG] envsubst_vars: $envsubst_vars"
    log_info "$0 [DEBUG] result nginx.conf: "
    cat -n "/tmp/nginx/nginx.conf" | sed 's/^/[DEBUG] nginx.conf:/'
    log_info "$0 [DEBUG] Environments:"
    env|sort| sed 's/^/[DEBUG] env: /'
}

log_info "$0 Run nginx ..."
# Проверяем собраный файл конфига и зависаем не час если ошибка
nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -t \
    || { cat -n "/tmp/nginx/nginx.conf" ; \
    log_info "[ERROR] $0 Invalid Nginx-config! See above the lines starting with \"nginx: [emerg]\"." ; \
    sleep 3600 ; \
    exit 1; }
exec nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -g 'daemon off;' "$@"
