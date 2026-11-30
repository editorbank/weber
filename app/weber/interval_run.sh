#!/bin/sh
set -eu -o pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

log_info "$0 Start with args: $* ..."

run_interval="$1"
script_for_run="$2"

case "$run_interval" in
    ''|*[!0-9]*) log_error "$0 run_interval must be a positive integer" ;;
esac
if [ "$run_interval" -eq 0 ]; then
    log_error "$0 run_interval must be a positive integer"
fi

[ -x "${script_for_run}" ] || log_error "$0 \"${script_for_run}\" not found or not executable! pwd:$(pwd)"

if [ "$run_interval" -ne 0 ]; then
    (
        while :; do
            log_info "$0 Run ${script_for_run} ..."
            if ! ${script_for_run}; then
                log_info "$0 ${script_for_run} - failed"
            fi
            sleep "$((run_interval * 60))"
        done
    ) &
fi
