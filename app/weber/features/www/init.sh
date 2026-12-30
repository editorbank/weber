S3_WWW_UPDATE_SCRIPT="${S3_WWW_UPDATE_SCRIPT:-"s3www.sh"}"
S3_WWW_UPDATE_INTERVAL_MINUTES="${S3_WWW_UPDATE_INTERVAL_MINUTES:-}"
if [ -n "$S3_WWW_UPDATE_INTERVAL_MINUTES" ] ; then
  "$APP_DIR/$S3_WWW_UPDATE_SCRIPT"
  $APP_DIR/interval_run.sh "$S3_WWW_UPDATE_INTERVAL_MINUTES" "$APP_DIR/$S3_WWW_UPDATE_SCRIPT"
fi

export CONTENT_SECURITY_POLICY="${CONTENT_SECURITY_POLICY:-"default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'"}" # DAST ZAP 10038
