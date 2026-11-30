# Changelog

Все значимые изменения проекта. Формат в духе Keep a Changelog, версии следуют `WEBER_VERSION` в `project.properties`.

## [1.1.0] — текущая рабочая копия

### Добавлено

- Сборка nginx-конфига из фрагментов по фичам: `app/weber/nxcfg.sh` и каталоги `app/weber/nxcfg/<фича>/` с файлами `main.conf`, `http.conf`, `server.conf`, `location.conf` и закрывающими `*-e.conf`.
- Переменная `WEBER_FEATURES` с фичами `nginx` (добавляется всегда), `www`, `basic`, `auth_request`, `single`, `cycle`, `proxy`.
- Basic-авторизация из файла htpasswd, который периодически обновляется из S3: `app/weber/s3htpasswd.sh`, переменные `S3_HTPASSWD_FILE`, `S3_HTPASSWD_INTERVAL_MINUTES`, `AUTH_BASIC_REALM_NAME`, `AUTH_BASIC_USER_FILE`.
- Настраиваемые имена заголовков для `auth_request`: `AUTH_REQUEST_HEADER_URI`, `AUTH_REQUEST_HEADER_METHOD`, `AUTH_REQUEST_HEADER_SESSION`.
- Переменная `PROXY_UPSTREAM_URL` и фича `proxy` для проксирования запросов вместо раздачи статики.
- Встроенные njs-скрипты `app/weber/njs/single.js` и `app/weber/njs/cycle.js` вместо единого `app/njs.js`; формат лога `cycle` с состоянием цикла, пользователем и заголовком `Authorization`.
- Переменная `WWW_LINK` для символической ссылки на текущую версию контента; внутренняя переменная `NGINX_CONF_FEATURES` в `nginx_run.sh` (в сборку конфига не передаётся).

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

### Удалено

- Встроенные заглушки `fake-authorized`, `fake-unauthorized`, `fake-cycles` и эндпоинт `/status` (`stub_status`); вместо них используются фичи `auth_request`, `basic`, `single`, `cycle`.
- Старые скрипты `app/entrypoint.sh`, `app/interval_run.sh`, `app/loglib.sh`, `app/nginx.conf.template`, `app/njs.js`, `app/s3lib.sh`, `app/s3update.sh` (заменены файлами в `app/weber`).
- `run.sh` (заменён `test.sh`).

## [1.0.0] — 2026-11-26

### Добавлено

- Первая версия образа: `Dockerfile`, `entrypoint.sh`, `nginx.conf.template`, `update.sh`, `build.sh`, `run.sh`.
- Периодическое обновление статики из S3 с атомарной подменой символической ссылки `/tmp/www` и файлом `last_update.txt`.
- Подпись S3-запросов (AWS Signature V2, HMAC-SHA1), распаковка ZIP-архива, раздача контента через nginx с `autoindex`.
- `README.md` с описанием сборки, запуска и переменных окружения.
