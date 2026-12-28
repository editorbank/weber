export LOGIN_PATH="${LOGIN_PATH:-/login}"
export LOGOUT_PATH="${LOGOUT_PATH:-/logout}"
export LOGIN_AUTHOR_URL="${LOGIN_AUTHOR_URL:-}"
export LOGIN_AUTHOR_PATH="${LOGIN_AUTHOR_PATH:-/basic}"
export LOGIN_FIELD="${LOGIN_FIELD:-user}"
export PASSWORD_FIELD="${PASSWORD_FIELD:-password}"
export SEMA_CREATE_URL="${SEMA_CREATE_URL:-}"
export SEMA_FORGET_URL="${SEMA_FORGET_URL:-}"
export SEMA_API_KEY="${SEMA_API_KEY:-}"
export SEMA_API_KEY_NAME="${SEMA_API_KEY_NAME:-X-Api-Key}"
export SEMA_USER_HEADER="${SEMA_USER_HEADER:-X-User}"

[ -n "${LOGIN_AUTHOR_URL}" ] || log_error "login: LOGIN_AUTHOR_URL is required!"
[ -n "${SEMA_CREATE_URL}" ] || log_error "login: SEMA_CREATE_URL is required!"
[ -n "${SEMA_FORGET_URL}" ] || log_error "login: SEMA_FORGET_URL is required!"
[ -n "${SEMA_API_KEY}" ] || log_error "login: SEMA_API_KEY is required!"

case "${SEMA_USER_HEADER}" in
    ''|*[!A-Za-z0-9-]*) log_error "login: invalid SEMA_USER_HEADER '${SEMA_USER_HEADER}'" ;;
esac

if weber_feature_enabled auth_request ; then
    export LOGIN_SEMA_ENV=""
    export LOGIN_SEMA_JS_DECL=""
else
    export LOGIN_SEMA_ENV="env SEMA_API_KEY;"
    export LOGIN_SEMA_JS_DECL="js_import sema from sema.js;
    js_set \$sema_api_key sema.api_key;"
fi
