# feature auth_request
export AUTH_REQUEST_URL="${AUTH_REQUEST_URL:-}"
export AUTH_REQUEST_REALM_NAME="${AUTH_REQUEST_REALM_NAME:-"Restricted"}"
export AUTH_REQUEST_ERROR_MODE="${AUTH_REQUEST_ERROR_MODE:-"skip"}" # skip,mask,basic

case $AUTH_REQUEST_ERROR_MODE in
    basic)
        export AUTH_REQUEST_ERROR_PAGE="error_page 400 403 404 500 502 503 504 = @auth_basic_realm;"
        ;;
    mask)
        export AUTH_REQUEST_ERROR_PAGE="error_page 400 403 404 500 502 503 504 = @return_401;"
        ;;
    skip)
        export AUTH_REQUEST_ERROR_PAGE=""
        ;;
esac

export AUTH_REQUEST_HEADER_URI="${AUTH_REQUEST_HEADER_URI:-"X-Original-URI"}"
export AUTH_REQUEST_HEADER_METHOD="${AUTH_REQUEST_HEADER_METHOD:-"X-Original-Method"}"
export AUTH_REQUEST_HEADER_SESSION="${AUTH_REQUEST_HEADER_SESSION:-"X-Original-Session"}"

