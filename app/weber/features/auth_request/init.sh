export SEMA_VERIFY_URL="${SEMA_VERIFY_URL:-}"
export SEMA_API_KEY="${SEMA_API_KEY:-}"
export SEMA_API_KEY_NAME="${SEMA_API_KEY_NAME:-X-Api-Key}"
export SEMA_COOKIE_NAME="${SEMA_COOKIE_NAME:-X-Session}"
export SEMA_USER_HEADER="${SEMA_USER_HEADER:-X-User}"
export AUTH_REQUEST_REALM_NAME="${AUTH_REQUEST_REALM_NAME:-Restricted}"
export AUTH_REQUEST_ERROR_MODE="${AUTH_REQUEST_ERROR_MODE:-redirect}"
export AUTH_REQUEST_HEADER_AUTH="${AUTH_REQUEST_HEADER_AUTH:-}"
export LOGIN_PATH="${LOGIN_PATH:-/login}"

[ -n "${SEMA_VERIFY_URL}" ] || log_error "auth_request: SEMA_VERIFY_URL is required!"
[ -n "${SEMA_API_KEY}" ] || log_error "auth_request: SEMA_API_KEY is required!"

case "${SEMA_USER_HEADER}" in
    ''|*[!A-Za-z0-9-]*) log_error "auth_request: invalid SEMA_USER_HEADER '${SEMA_USER_HEADER}'" ;;
esac
export SEMA_USER_VAR="$(printf '%s' "${SEMA_USER_HEADER}" | tr '[:upper:]' '[:lower:]' | tr '-' '_')"

case "${AUTH_REQUEST_HEADER_AUTH}" in
    '') export AUTH_REQUEST_AUTH_HEADER_LINE="" ;;
    *[!A-Za-z0-9-]*) log_error "auth_request: invalid AUTH_REQUEST_HEADER_AUTH '${AUTH_REQUEST_HEADER_AUTH}'" ;;
    *) export AUTH_REQUEST_AUTH_HEADER_LINE="proxy_set_header ${AUTH_REQUEST_HEADER_AUTH} \$http_authorization;" ;;
esac

case "${AUTH_REQUEST_ERROR_MODE}" in
    redirect)
        weber_feature_enabled login || log_error "auth_request: AUTH_REQUEST_ERROR_MODE=redirect requires login feature!"
        export AUTH_REQUEST_ERROR_PAGE="error_page 400 403 404 500 502 503 504 = @redirect_login;"
        ;;
    basic)
        export AUTH_REQUEST_ERROR_PAGE="error_page 400 403 404 500 502 503 504 = @auth_basic_realm;"
        ;;
    mask)
        export AUTH_REQUEST_ERROR_PAGE="error_page 400 403 404 500 502 503 504 = @return_401;"
        ;;
    skip)
        export AUTH_REQUEST_ERROR_PAGE=""
        ;;
    *)
        log_error "auth_request: unknown AUTH_REQUEST_ERROR_MODE '${AUTH_REQUEST_ERROR_MODE}'"
        ;;
esac
