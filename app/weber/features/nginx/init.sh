
export SERVICE_PATH="${SERVICE_PATH:-"/"}"
export SERVICE_PORT="${SERVICE_PORT:-8080}"
export NGINX_ERROR_LOG="${NGINX_ERROR_LOG:-"/dev/stdout warn"}"
export NGINX_ACCESS_LOG="${NGINX_ACCESS_LOG:-off}"
SERVICE_VERSION=${SERVICE_VERSION:-"?.?.?"}

# Создание временных директорий для запуска Nginx от не привилегированного пользователя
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
<hr><center>weber/${SERVICE_VERSION}</center>
</body>
</html>
EOF
ln -sfnT /tmp/nginx/www /tmp/www
