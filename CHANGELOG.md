# Changelog

Все значимые изменения проекта. Формат в духе Keep a Changelog, версии следуют `SERVICE_VERSION` в `project.properties`.

## [1.3.3] — текущая рабочая копия

- CONTENT_SECURITY_POLICY
- windows(mingw)/linux, podman/docker - инденпатентно

## [1.3.0]

### Добавлено

- Новая фича `login`: HTML-форма входа, оркестрация Author `/basic` → SeMa `/create` через njs `login.js`, выход через SeMa `/forget` (`LOGIN_PATH`, `LOGOUT_PATH`, `LOGIN_AUTHOR_URL`, `LOGIN_AUTHOR_PATH`, `LOGIN_FIELD`, `PASSWORD_FIELD`, `SEMA_CREATE_URL`, `SEMA_FORGET_URL`).
- njs-модуль `app/weber/njs/sema.js`: `api_key` возвращает `SEMA_API_KEY` из переменной окружения процесса nginx без попадания ключа в `/tmp/nginx/nginx.conf`.
- Проброс subject в upstream фичи `proxy` заголовком `PROXY_USER_HEADER` (`X-Remote-User` по умолчанию) из `$auth_user`.
- Переменные `SEMA_VERIFY_URL`, `SEMA_CREATE_URL`, `SEMA_FORGET_URL`, `SEMA_API_KEY`, `SEMA_API_KEY_NAME`, `SEMA_COOKIE_NAME`, `SEMA_USER_HEADER`, `AUTH_REQUEST_HEADER_AUTH`, `PROXY_USER_HEADER`.
- Заглушки `tools/authstub/` и `tools/semastub/` и сценарии `test_auth_request_verify.sh`, `test_auth_request_renew.sh`, `test_auth_request_user.sh`, `test_login_flow.sh`, `test_logout.sh`, `test_sema_api_key_not_in_config.sh`, `test_cycle.sh`.

### Изменено

- Фича `auth_request` переработана под прямую интеграцию с SeMa: подзапрос `/sema_verify` пересылает `Cookie` и `${SEMA_API_KEY_NAME}`, `auth_request_set` захватывает `Set-Cookie` (`relay`) и `${SEMA_USER_HEADER}` в `$auth_user`; заголовки `X-Original-*` удалены, `AUTH_REQUEST_URL` заменён на `SEMA_VERIFY_URL`.
- `AUTH_REQUEST_ERROR_MODE` по умолчанию `redirect` (`@redirect_login` с `302` на `LOGIN_PATH?return=$request_uri`); сохранены режимы `basic`, `mask`, `skip` для кодов `400 403 404 500 502 503 504`.
- Исправлен вызов несуществующей функции `status(r)` → `cycle_status(r)` в `njs/cycle.js`.
- `project.properties`: `SERVICE_VERSION="1.3.0"`.
- `README.md` приведён к новой конфигурации SeMa/Author; удалены примеры с версией `1.1.1`.

### Удалено

- Из фичи `auth_request` удалены `AUTH_REQUEST_URL`, `AUTH_REQUEST_HEADER_URI`, `AUTH_REQUEST_HEADER_METHOD`, `AUTH_REQUEST_HEADER_SESSION` (контракт v1.2.0 несовместим и не эксплуатировался).

## [1.2.0]

### Добавлено

- Механизм инициализации фич: `app/weber/features/<фича>/init.sh` задаёт значения по умолчанию, создаёт каталоги и запускает фоновые обновления; `init.sh` подключается до сборки конфига.
- Эндпоинт `/health` (200 `OK`) и переменная `NGINX_STATUS_ALLOW` для расширения доступа к `/status` (по умолчанию только `127.0.0.1`).
- njs-скрипт `app/weber/njs/favicon.js`, отдающий `/favicon.ico`; `app/weber/njs/` теперь содержит `single.js`, `cycle.js` и `favicon.js`.
- Заголовок `Content-Security-Policy` в фиче `www`.
- Локальный S3-stub `tools/s3stub/` (`run.sh`, `index.html`, `bucket1/` с `dbt_docs.zip` и `htpasswd.txt`) для тестов.
- Тестовые сценарии `test_www_default.sh`, `test_www_simple.sh`, `test_www_update.sh`, `test_www_with_s3_update.sh`, `test_www_auth_request_fail.sh`, `test_proxy_single.sh`.

### Изменено

- `app/weber/nxcfg.sh` переименован в `app/weber/weber.sh`; добавлены команды `conf_print`, `init_exec` и `init_print`, каталог `app/weber/nxcfg/` переименован в `app/weber/features/`, в каждой фиче появился `init.sh`.
- Логика `app/weber/nginx_run.sh` перенесена в `app/weber/entrypoint.sh`: инициализация фич, сборка конфига, `envsubst`, отладочный вывод, проверка `nginx -t` и запуск nginx в foreground. При ошибке конфига контейнер остаётся жив час для чтения логов.
- Фоновые обновления контента и htpasswd перенесены в `init.sh` фич `www` и `basic`; `interval_run.sh` теперь спит перед повтором, так как первый запуск выполняет инициализация.
- `auth_request` возвращает 401 с заголовком `WWW-Authenticate` через `@auth_required`, маскирует ошибки upstream (401/404/5xx) и использует location `= /auth_request_location`; заготовка `@auth_fail` с 403 заменена на `@return_401` и `@auth_required`.
- Заглушка `single` работает через внутренний location `/single_location` и `js_content single.single_only` без отдельного сервера `single-only`; `cycle` использует `auth_request /cycle` и `location /cycle`.
- Конфигурация `proxy_pass` и сопутствующих заголовков перенесена в `features/proxy/location-e.conf`.
- `s3lib.sh` перенаправляет вывод `curl`/`unzip`/`tar` и пишет в лог назначение объекта.
- `Dockerfile` копирует контекст в `/` (`COPY . /`), делает исполняемыми `/app/weber/*.sh`; установка `curl`, `unzip` и `ca-certificates` закомментирована — они предполагаются в базовом образе.
- `.dockerignore` ограничивает контекст каталогом `app`; `.gitignore` игнорирует `*.log`.
- `build.sh` использует менеджер контейнеров из `project.properties` (`$docker`, по умолчанию `podman`) и дублирует вывод в `build-*.log`.
- `project.properties`: `SERVICE_VERSION` = `1.1.1`, `FROM_IMAGE` = `docker.io/editorbank/nginx-njs:2.1.0`, `BUILD_IMAGE` = `docker.io/editorbank/weber:$SERVICE_VERSION`; добавлены `docker`, `test_port` и `test_host`.
- `README.md` и `CHANGELOG.md` приведены к новой структуре `weber.sh` / `features` и актуальному набору тестов.

### Удалено

- `app/weber/nginx_run.sh`, `app/weber/nxcfg.sh` и каталог `app/weber/nxcfg/` (заменены `entrypoint.sh`, `weber.sh` и `features/`).
- `test.sh`, `test_clean.sh`, `test_clean_default.sh`, `test_www.sh` (заменены новым набором `test_www_*.sh` и `test_proxy_single.sh`).

## [1.1.0]

### Добавлено

- Сборка nginx-конфига из фрагментов по фичам: `app/weber/nxcfg.sh` и каталоги `app/weber/nxcfg/<фича>/` с файлами `main.conf`, `http.conf`, `server.conf`, `location.conf` и закрывающими `*-e.conf`.
- Переменная `WEBER_FEATURES` с фичами `nginx` (добавляется всегда), `www`, `basic`, `auth_request`, `single`, `cycle`, `proxy`.
- Basic-авторизация из файла htpasswd, который периодически обновляется из S3: `app/weber/s3htpasswd.sh`, переменные `S3_HTPASSWD_FILE`, `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES`, `AUTH_BASIC_REALM_NAME`, `AUTH_BASIC_USER_FILE`.
- Настраиваемые имена заголовков для `auth_request`: `AUTH_REQUEST_HEADER_URI`, `AUTH_REQUEST_HEADER_METHOD`, `AUTH_REQUEST_HEADER_SESSION`; по умолчанию `X-Original-URI`, `X-Original-Method`, `X-Original-Session`.
- Переменная `PROXY_UPSTREAM_URL` и фича `proxy` для проксирования запросов вместо раздачи статики; по умолчанию upstream — собственный `/favicon.ico`.
- Встроенные njs-скрипты `app/weber/njs/single.js` и `app/weber/njs/cycle.js` вместо единого `app/njs.js`; формат лога `cycle` с состоянием цикла, пользователем и заголовком `Authorization`.
- Эндпоинты `/status` (`stub_status`) и `/favicon.ico` (204) в базовой фиче `nginx`; значение по умолчанию `WEBER_FEATURES=www` в `nginx_run.sh`.
- Стартовая страница `/tmp/nginx/www/welcome.html` с версией образа (`SERVICE_VERSION`) и символическая ссылка `/tmp/www` на неё; `test_clean_default.sh` с примером запуска без S3.
- Набор тестовых сценариев: `test_clean.sh`, `test_www.sh`, `test_www_with_s3_update.sh`, `test_www_basic.sh`, `test_www_single.sh`, `test_www_auth_request.sh`, `test_www_auth_request_fail.sh`, `test_proxy_single.sh`; `tools/htpasswd.html` для генерации хэша пароля в формате htpasswd.

### Изменено

- Все рабочие скрипты перенесены в `/app/weber`: точка входа Dockerfile и пути внутри скриптов обновлены. `.dockerignore` ограничивает контекст сборки каталогом `app`.
- Переменная сборки `BASE_IMAGE` переименована в `FROM_IMAGE`; `build.sh` собирает тег `weber:${SERVICE_VERSION}`.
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
- `build.sh` передаёт в сборку `FROM_IMAGE`, `SERVICE_PORT` и `SERVICE_VERSION` из `project.properties`; переменные `OS_VERSION`, `NGINX_VERSION` и `NJS_VERSION` удалены. `FROM_IMAGE` теперь по умолчанию `nginx-njs:2`.
- `S3_HTPASSWD_INTERVAL_MINUTES` переименована в `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES`.
- Внутренний location `auth_request` стал точным (`= /auth_request_location`) и `internal`, включён `proxy_intercept_errors`; добавлена заготовка `@auth_fail` с ответом 403.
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
