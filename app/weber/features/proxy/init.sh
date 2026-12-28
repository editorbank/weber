export PROXY_UPSTREAM_URL="${PROXY_UPSTREAM_URL:-"http://127.0.0.1:${SERVICE_PORT}/favicon.ico"}"
export PROXY_USER_HEADER="${PROXY_USER_HEADER:-X-Remote-User}"

case "${PROXY_USER_HEADER}" in
    ''|*[!A-Za-z0-9-]*) log_error "proxy: invalid PROXY_USER_HEADER '${PROXY_USER_HEADER}'" ;;
esac

if weber_feature_enabled auth_request ; then
    export PROXY_USER_HEADER_LINE="proxy_set_header ${PROXY_USER_HEADER} \$auth_user;"
else
    export PROXY_USER_HEADER_LINE=""
fi
