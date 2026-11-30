# Changelog

Все значимые изменения проекта. Формат в духе Keep a Changelog, версии следуют `WEBER_VERSION` в `project.properties`.

## [1.1.0] — текущая рабочая копия

### Добавлено

- Сборка nginx-конфига из фрагментов по фичам: `app/weber/nxcfg.sh` и каталоги `app/weber/nxcfg/<фича>/` с файлами `main.conf`, `http.conf`, `server.conf`, `location.conf` и закрывающими `*-e.conf`.
- Переменная `WEBER_FEATURES` с фичами `nginx` (добавляется всегда), `www`, `basic`, `auth_request`, `single`, `cycle`, `proxy`.
- Basic-авторизация из файла htpasswd, который периодически обновляется из S3: `app/weber/s3htpasswd.sh`, переменные `S3_HTPASSWD_FILE`, `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES`, `AUTH_BASIC_REALM_NAME`, `AUTH_BASIC_USER_FILE`.
- Настраиваемые имена заголовков для `auth_request`: `AUTH_REQUEST_HEADER_URI`, `AUTH_REQUEST_HEADER_METHOD`, `AUTH_REQUEST_HEADER_SESSION`; по умолчанию `X-Original-URI`, `X-Original-Method`, `X-Original-Session`.
- Переменная `PROXY_UPSTREAM_URL` и фича `proxy` для проксирования запросов вместо раздачи статики; по умолчанию upstream — собственный `/favicon.ico`.
- Встроенные njs-скрипты `app/weber/njs/single.js` и `app/weber/njs/cycle.js` вместо единого `app/njs.js`; формат лога `cycle` с состоянием цикла, пользователем и заголовком `Authorization`.
- Эндпоинты `/status` (`stub_status`) и `/favicon.ico` (204) в базовой фиче `nginx`; значение по умолчанию `WEBER_FEATURES=www` в `nginx_run.sh`.
- Стартовая страница `/tmp/nginx/www/welcome.html` с версией образа (`WEBER_VERSION`) и символическая ссылка `/tmp/www` на неё; `test_clean_default.sh` с примером запуска без S3.
- Набор тестовых сценариев: `test_clean.sh`, `test_www.sh`, `test_www_with_s3_update.sh`, `test_www_basic.sh`, `test_www_single.sh`, `test_www_auth_request.sh`, `test_www_auth_request_fail.sh`, `test_proxy_single.sh`; `tools/htpasswd.html` для генерации хэша пароля в формате htpasswd.

### Изменено

- Все рабочие скрипты перенесены в `/app/weber`: точка входа Dockerfile и пути внутри скриптов обновлены. `.dockerignore` ограничивает контекст сборки каталогом `app`.
- Переменная сборки `BASE_IMAGE` переименована в `FROM_IMAGE`; `build.sh` собирает тег `weber:${WEBER_VERSION}`.
- Скрипт обновления `update.sh` переименован в `s3www.sh`, переменная `UPDATE_VERSION` заменена на `S3_WWW_UPDATE_SCRIPT` (исполняемый скрипт ищется в `/app/weber`).
- S3-объект задаётся переменной `S3_WWW_FILE` вместо `S3_WWW_ZIP`; интервал обновления — `S3_WWW_UPDATE_INTERVAL_MINUTES` вместо `UPDATE_INTERVAL_MINUTES`, значение по умолчанию из Dockerfile удалено.
- Логирование и работа с S3 вынесены в `app/weber/loglib.sh` и `app/weber/s3lib.sh`; таймаут подключения к S3 увеличен до 30 секунд.
- Логика `entrypoint.sh` вынесена в `interval_run.sh` и `nginx_run.sh`; обновление выполняется сразу при старте, затем с интервалом.
- Монолитный `app/nginx.conf.template` заменён на набор фрагментов `nxcfg`; конфиг собирается через `envsubst` и проверяется `nginx -t` перед запуском, при ошибке выводится содержимое конфига.
- Ошибки nginx выводятся в `/dev/stdout` через `nginx -e`; nginx запускается в foreground с явным конфигом `/tmp/nginx/nginx.conf`.
- Переменные переименованы: `AUTH_ADMIN_USER` / `AUTH_ADMIN_PASS` → `AUTH_SINGLE_USER` / `AUTH_SINGLE_PASS`, `DEBUG` → `NGINX_RUN_DEBUG`, `AUTH_URL` → `AUTH_REQUEST_URL`.
- Сообщения `log_error` выводятся в формате `[ERROR]`.
- Формат лога `compact` заменён на `cycle`, который определяется только одноимённой фичей.
- `test.sh` использует новые имена переменных; `README.md` и `CHANGELOG.md` приведены к новой структуре скриптов и переменных.
- Проверка интервалов в `entrypoint.sh` исправлена: пустой интервал отключает соответствующую фоновую задачу вместо ошибки запуска.
- Переменная `S3_UNPACK_TYPE` переименована в `S3_WWW_UNPACK_TYPE`; `WWW_LINK` удалена, текущая версия контента всегда доступна по символической ссылке `/tmp/www`.
- `SERVICE_PATH` по умолчанию `/` и используется в `location` nginx и как путь внутри каталога новой версии контента.
- `NGINX_RUN_DEBUG=1` печатает переменные для `envsubst`, собранный конфиг с нумерацией строк и все переменные окружения.
- `include mime.types` перенесён из `nxcfg/www/http.conf` в базовую фичу `nginx`; в `index` фичи `www` добавлены `index.htm` и `welcome.html`.
- `build.sh` передаёт в сборку `FROM_IMAGE`, `SERVICE_PORT` и `WEBER_VERSION` из `project.properties`; переменные `OS_VERSION`, `NGINX_VERSION` и `NJS_VERSION` удалены. `FROM_IMAGE` теперь по умолчанию `nginx-njs:2`.
- `S3_HTPASSWD_INTERVAL_MINUTES` переименована в `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES`.
- Внутренний location `auth_request` стал точным (`= /auth_request_internal`) и `internal`, включён `proxy_intercept_errors`; добавлена заготовка `@auth_fail` с ответом 403.
- Заглушка `single` переименована в `single_only`, логин сравнивается без учёта регистра; из location `/single` убраны неиспользуемые заголовки `iv-*`.
- `cycle.js` больше не содержит `admin_only`; заглушка `single` вынесена только в `single.js`.

### Удалено

- Встроенные заглушки `fake-authorized`, `fake-unauthorized`, `fake-cycles`; вместо них используются фичи `auth_request`, `basic`, `single`, `cycle`.
- Старые скрипты `app/entrypoint.sh`, `app/interval_run.sh`, `app/loglib.sh`, `app/nginx.conf.template`, `app/njs.js`, `app/s3lib.sh`, `app/s3update.sh` (заменены файлами в `app/weber`).
- `run.sh` (заменён `test.sh`).

## [1.0.0] — 2026-11-26

### Добавлено

- Первая версия образа: `Dockerfile`, `entrypoint.sh`, `nginx.conf.template`, `update.sh`, `build.sh`, `run.sh`.
- Периодическое обновление статики из S3 с атомарной подменой символической ссылки `/tmp/www` и файлом `last_update.txt`.
- Подпись S3-запросов (AWS Signature V2, HMAC-SHA1), распаковка ZIP-архива, раздача контента через nginx с `autoindex`.
- `README.md` с описанием сборки, запуска и переменных окружения.
