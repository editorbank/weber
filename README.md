# weber

Docker-образ для публикации статического контента (например, сгенерированной документации dbt) из S3 через nginx с авторизацией запросов через SeMa и Author.

Архив или файл скачивается из S3, распаковывается в новую директорию, после чего атомарно подменяется символическая ссылка `/tmp/www`. nginx раздаёт этот каталог, а фоновый процесс периодически обновляет контент без остановки сервиса.

История изменений — в [CHANGELOG.md](CHANGELOG.md).

## Как это работает

1. Точка входа `/app/weber/entrypoint.sh` читает `WEBER_FEATURES` (по умолчанию `www`) и вызывает `weber.sh init_exec` — подключает `init.sh` выбранных фич: они задают значения переменных по умолчанию, создают каталоги и запускают фоновые обновления. Затем `entrypoint.sh` собирает список подставляемых переменных, генерирует `/tmp/nginx/nginx.conf` из фрагментов через `weber.sh conf_print` и `envsubst`, проверяет конфиг через `nginx -t` и запускает nginx в foreground. При невалидном конфиге печатается его содержимое, процесс засыпает на час для сохранения логов и завершается с ошибкой.
2. `weber.sh` собирает конфиг из каталогов `app/weber/features/<фича>/`: фича `nginx` добавляется всегда и идёт первой; открывающие секции `main.conf`, `http.conf`, `server.conf`, `location.conf` выводятся в порядке фич, затем закрывающие `location-e.conf`, `server-e.conf`, `http-e.conf` — в обратном порядке. Команды: `conf_print`, `init_exec`, `init_print`. Фича задаётся именем (каталог ищется в `app/weber/features/`) или полным путём к каталогу с `*.conf`.
3. `init.sh` фич: `nginx` задаёт `SERVICE_PATH`, `SERVICE_PORT`, `NGINX_ERROR_LOG`, `NGINX_ACCESS_LOG`, создаёт временные каталоги nginx, стартовую страницу `/tmp/nginx/www/welcome.html` и ссылку `/tmp/www`; `www` задаёт `S3_WWW_UPDATE_SCRIPT`, а при `S3_WWW_UPDATE_INTERVAL_MINUTES` сразу запускает обновление и фоновый `interval_run.sh`; `basic` при `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES` сразу обновляет htpasswd и запускает его фоновое обновление; `auth_request` и `login` проверяют обязательные переменные SeMa/Author и режимы; остальные фичи задают параметры авторизации и проксирования.
4. `interval_run.sh` проверяет, что интервал — целое число больше нуля, и запускает скрипт в фоне: первое выполнение уже сделано при инициализации фичи, далее идут `sleep` и повтор. При ошибке в лог пишется сообщение, но nginx продолжает работать.
5. `s3www.sh` через `s3lib.sh` подписывает S3-запрос (AWS Signature V2, HMAC-SHA1), скачивает объект `S3_WWW_FILE` и распаковывает его в `/tmp/www-<таймкод>$SERVICE_PATH` (по умолчанию `SERVICE_PATH=/`, то есть в корень новой версии; если распаковка не нужна, файл сохраняется как есть). Затем атомарно подменяется символическая ссылка `/tmp/www`, старые версии удаляются, а в каталог контента пишется `last_update.txt`.
6. `s3htpasswd.sh` скачивает объект `S3_HTPASSWD_FILE` и атомарно подменяет символическую ссылку на файл `AUTH_BASIC_USER_FILE`, удаляя устаревшие версии.

### Фичи nginx

Набор фич задаётся переменной `WEBER_FEATURES`, например `WEBER_FEATURES="www basic"`. Фичи перечисляются через пробел; `nginx` добавляется `weber.sh` автоматически и указывать её необязательно. Если `WEBER_FEATURES` не задана, используется `www`: конфиг собирается из базовой фичи `nginx` и раздачи статики без авторизации.

| Фича | Что добавляет |
| --- | --- |
| `nginx` | Загрузку модуля njs, базовый `http`/`server`/`location ${SERVICE_PATH}`, слушающий `SERVICE_PORT`, эндпоинты `/health` (200 `OK`), `/status` (`stub_status`, доступ только с `127.0.0.1` и адресов из `NGINX_STATUS_ALLOW`) и `/favicon.ico` (njs `favicon.js`), временные пути в `/tmp/nginx`, логи, `mime.types`, `server_tokens off`. Добавляется всегда. |
| `www` | Раздачу статики из `/tmp/www`: `index index.html index.htm welcome.html`, `autoindex`, `try_files`, `absolute_redirect off`, заголовок CSP. |
| `basic` | Basic-авторизацию: `auth_basic` с realm `AUTH_BASIC_REALM_NAME` и файлом `AUTH_BASIC_USER_FILE`; при заданном интервале обновляет файл из S3. |
| `auth_request` | Внутренний location `= /sema_verify` (`internal`), который пересылает `Cookie` и `${SEMA_API_KEY_NAME}` на `SEMA_VERIFY_URL`; `auth_request_set` захватывает `Set-Cookie` (relay продления/сброса) и subject из `${SEMA_USER_HEADER}` в `$auth_user`. Успешный ответ (2xx) разрешает запрос; ошибки `400 403 404 500 502 503 504` обрабатываются по `AUTH_REQUEST_ERROR_MODE` (`redirect` по умолчанию, `basic`, `mask`, `skip`). |
| `login` | HTML-форму входа (`LOGIN_PATH`) и выход (`LOGOUT_PATH`) через njs `login.js`: `POST` проверяет учётные данные подзапросом Author `/basic` (`/auth_author`), при `200` создаёт сессию в SeMa `/create` (`/sema_create`) и отдаёт `302` с `Set-Cookie`; `/logout` вызывает SeMa `/forget` (`/sema_forget`). |
| `single` | Встроенную njs-заглушку Basic-авторизации на `AUTH_SINGLE_USER` / `AUTH_SINGLE_PASS` (логин сравнивается без учёта регистра) и внутренний location `/single_location` с `js_content single.single_only`. |
| `cycle` | Встроенную njs-заглушку, которая чередует 200/401 каждые 60 секунд со сдвигом `CYCLE_PHASE_SECONDS`, `auth_request /cycle` и формат лога `cycle` с состоянием цикла, пользователем и заголовком `Authorization`. |
| `proxy` | Проксирование запросов на `PROXY_UPSTREAM_URL` вместо раздачи статики; по умолчанию — на собственный `/favicon.ico`. При включённой фиче `auth_request` добавляет заголовок `PROXY_USER_HEADER` (`X-Remote-User`) со значением `$auth_user`. |

Фичи можно комбинировать, например `WEBER_FEATURES="www single"` для раздачи статики со встроенной Basic-авторизацией или `WEBER_FEATURES="www auth_request login"` для связки с SeMa и Author. При `AUTH_REQUEST_ERROR_MODE=redirect` фича `login` обязательна.

## Сборка

Параметры сборки и тестов задаются в `project.properties`: `SERVICE_VERSION`, `FROM_IMAGE`, `BUILD_IMAGE`, `SERVICE_PORT`, менеджер контейнеров `docker` (`docker` или `podman`, по умолчанию `podman`), а также `test_port` и `test_host` для тестовых скриптов.

```sh
./build.sh
```

`build.sh` вызывает `$docker build` (значение `docker` из `project.properties`) с аргументами `FROM_IMAGE`, `SERVICE_PORT` и `SERVICE_VERSION`, собирает тег `BUILD_IMAGE` (`docker.io/editorbank/weber:<SERVICE_VERSION>`, сейчас `docker.io/editorbank/weber:1.3.0`) и дублирует вывод в `build-<дата>-<время>.log`. Эквивалент:

```sh
docker build . -t docker.io/editorbank/weber:1.3.0 \
  --build-arg FROM_IMAGE=docker.io/editorbank/nginx-njs:2.1.0 \
  --build-arg SERVICE_PORT=8080 \
  --build-arg SERVICE_VERSION=1.3.0
```

Базовый образ можно переопределить, передав аргумент после значений из `project.properties` (последнее значение имеет приоритет):

```sh
./build.sh --build-arg FROM_IMAGE=<another-image>
```

Порт по умолчанию — `8080` (`SERVICE_PORT` в `project.properties` и `ARG SERVICE_PORT` в Dockerfile); переопределить его можно при сборке, например `--build-arg SERVICE_PORT=8081`.

В образ попадает только каталог `app` (см. `.dockerignore`); скрипты сборки и тестов в него не копируются. `Dockerfile` выполняет `COPY . /`, делает исполняемыми `/app/weber/*.sh` и запускает `/app/weber/entrypoint.sh` через `sh`.

## Запуск

Готовые сценарии используют `project.properties` и локальные заглушки: `tools/s3stub/` (`python3 -m http.server 8888`, бакет `bucket1` с `dbt_docs.zip` и `htpasswd.txt`), `tools/authstub/run.sh` (Author `/basic`, порт `8899`), `tools/semastub/run.sh` (SeMa `/verify`, `/create`, `/forget`, порт `8898`). Запустите нужные stub отдельно:

```sh
./tools/s3stub/run.sh
./tools/authstub/run.sh
./tools/semastub/run.sh
```

| Скрипт | Что проверяет |
| --- | --- |
| `test_www_default.sh` | Стартовая страница `welcome.html` без S3 и интервалов (фичи по умолчанию). |
| `test_www_simple.sh` | Раздача статики, скачанной из S3. |
| `test_www_update.sh` | Раздача статики с обновлением из S3 по интервалу. |
| `test_www_with_s3_update.sh` | Раздача статики с `SERVICE_PATH` и обновлением из S3. |
| `test_www_basic.sh` | Basic-авторизация из `htpasswd.txt` в S3. |
| `test_www_single.sh` | Встроенная заглушка `single`. |
| `test_proxy_single.sh` | Проксирование (`proxy`) вместе с `single`. |
| `test_auth_request_verify.sh` | `auth_request`: сессия → `200`, отсутствие/недействительность → `302` на `/login?return=...`, передача `Cookie` и `X-Api-Key`. |
| `test_auth_request_renew.sh` | Relay `Set-Cookie` от verify (продление и сброс куки). |
| `test_auth_request_user.sh` | Проброс `X-Remote-User` в upstream фичи `proxy` из `X-User` ответа verify. |
| `test_login_flow.sh` | Форма `/login`, успешный/неуспешный `POST`, защита `return` от open redirect. |
| `test_logout.sh` | `/logout` → `302` на `/login`, сброс куки, вызов `/forget`. |
| `test_sema_api_key_not_in_config.sh` | `SEMA_API_KEY` не попадает в конфиг и отладочный вывод конфига. |
| `test_cycle.sh` | Чередование `200`/`401` в фиче `cycle` без ошибок njs. |

Минимальный запуск со связкой SeMa/Author:

```sh
docker run -d --name weber \
  -e WEBER_FEATURES="www auth_request login" \
  -e SEMA_VERIFY_URL=http://sema:8080/verify \
  -e SEMA_CREATE_URL=http://sema:8080/create \
  -e SEMA_FORGET_URL=http://sema:8080/forget \
  -e SEMA_API_KEY=<ключ из SEMA_API_KEY SeMa> \
  -e LOGIN_AUTHOR_URL=http://author:8080 \
  -e S3_PROTOCOL=http \
  -e S3_HOST=s3.example.local \
  -e S3_PORT=8888 \
  -e S3_BUCKET=docs \
  -e S3_WWW_FILE=dbt_docs.zip \
  -e S3_ACCESS_KEY=... \
  -e S3_SECRET_KEY=... \
  -e SERVICE_PATH=/docs \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -p 8080:8080 \
  -u 11111 \
  docker.io/editorbank/weber:1.3.0
```

SeMa: достаточно задать `SEMA_API_KEY` (и `SEMA_COOKIE_SECURE=true` за TLS); дефолты `X-Session`, `X-User`, `X-Api-Key`, `/verify` уже согласованы с weber. Author: без изменений. После запуска браузер без куки `X-Session` перенаправляется на `/login?return=...`; успешный логин создаёт сессию в SeMa и возвращает `302` с `Set-Cookie`.

Пример запуска только со статикой и Basic-авторизацией из S3:

```sh
docker run -d --name weber \
  -e WEBER_FEATURES="www basic" \
  -e S3_PROTOCOL=http \
  -e S3_HOST=s3.example.local \
  -e S3_PORT=8888 \
  -e S3_BUCKET=docs \
  -e S3_WWW_FILE=dbt_docs.zip \
  -e S3_ACCESS_KEY=... \
  -e S3_SECRET_KEY=... \
  -e S3_HTPASSWD_FILE=htpasswd.txt \
  -e S3_HTPASSWD_UPDATE_INTERVAL_MINUTES=5 \
  -e SERVICE_PATH=/dbt_docs/ift \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -p 8080:8080 \
  -u 11111 \
  docker.io/editorbank/weber:1.3.0
```

Файл `htpasswd.txt` в бакете должен содержать строки в формате `user:хэш-пароля` (как для `htpasswd`).

### Варианты авторизации

| Способ | Настройка |
| --- | --- |
| SeMa + Author (рекомендуемый) | Фичи `auth_request login`; `SEMA_VERIFY_URL`, `SEMA_CREATE_URL`, `SEMA_FORGET_URL`, `SEMA_API_KEY`, `LOGIN_AUTHOR_URL`. Кука `X-Session`, subject `X-User`. |
| Basic из S3 | Фича `basic`; объект задаётся `S3_HTPASSWD_FILE`, путь к файлу — `AUTH_BASIC_USER_FILE`, realm — `AUTH_BASIC_REALM_NAME`. |
| Встроенная njs-заглушка | Фича `single`; логин и пароль задаются `AUTH_SINGLE_USER` / `AUTH_SINGLE_PASS`. Логин сравнивается без учёта регистра. |
| Чередование 200/401 | Фича `cycle`; сдвиг фазы задаётся `CYCLE_PHASE_SECONDS`. Используется для тестов. |

## Переменные окружения

| Переменная | По умолчанию | Описание |
| --- | --- | --- |
| `WEBER_FEATURES` | `www` | Список фич nginx через пробел; `nginx` добавляется всегда и идёт первой. Пример: `www basic`. |
| `SERVICE_VERSION` | `?.?.?` | Версия образа, передаётся при сборке из `project.properties`; выводится на стартовой странице `welcome.html`. |
| `S3_PROTOCOL` | `https` | Протокол подключения к S3 (`http` / `https`). |
| `S3_HOST` | — | Хост S3. Обязательна. |
| `S3_PORT` | `443` | Порт S3. |
| `S3_BUCKET` | пусто | Имя бакета; можно не задавать, если объект доступен по полному пути. |
| `S3_WWW_FILE` | — | Имя объекта в бакете. Обязательна. |
| `S3_ACCESS_KEY` | пусто | Ключ доступа S3. |
| `S3_SECRET_KEY` | пусто | Секретный ключ S3 (используется для подписи V2). |
| `S3_WWW_UNPACK_TYPE` | `auto` | `zip`, `tar` (`tgz`, `tar.gz`), пусто — сохранить файл как есть. `auto` определяет формат по расширению `S3_WWW_FILE` (`.zip`, `.tar`, `.tar.gz`; `.tgz` нужно указать явно). |
| `S3_CONTENT_TYPE` | `application/octet-stream` | Заголовок `Content-Type` и часть подписи S3-запроса. |
| `S3_CONNECT_TIMEOUT` | `30` | Таймаут подключения к S3, сек. |
| `S3_MAX_TIME` | `300` | Максимальное время S3-запроса, сек. |
| `S3_WWW_UPDATE_SCRIPT` | `s3www.sh` | Имя исполняемого скрипта обновления в `/app/weber`, используется фичей `www`; можно смонтировать свой. |
| `S3_WWW_UPDATE_INTERVAL_MINUTES` | пусто | Интервал обновления контента, минуты (целое число > 0); первое обновление выполняется при старте. Если не задан, `/tmp/www` остаётся ссылкой на стартовую страницу `welcome.html`. |
| `S3_HTPASSWD_FILE` | `htpasswd.txt` | Объект S3 с файлом пользователей для Basic-авторизации. |
| `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES` | пусто | Интервал обновления htpasswd, минуты (целое число > 0); первое обновление выполняется при старте. Если не задан, обновление не запускается. |
| `SERVICE_PORT` | `8080` | Порт, на котором слушает nginx (также аргумент сборки). |
| `SERVICE_PATH` | `/` | Путь внутри `/tmp/www-<таймкод>`, куда распаковывается объект; он же префикс в `location`. Значение должно начинаться с `/`. |
| `SEMA_VERIFY_URL` | пусто (обязательна) | URL `/verify` SeMa для фичи `auth_request`. |
| `SEMA_CREATE_URL` | пусто (обязательна) | URL `/create` SeMa для фичи `login`. |
| `SEMA_FORGET_URL` | пусто (обязательна) | URL `/forget` SeMa для фичи `login`. |
| `SEMA_API_KEY` | пусто (обязательна) | API-ключ SeMa; не попадает в `/tmp/nginx/nginx.conf`. |
| `SEMA_API_KEY_NAME` | `X-Api-Key` | Имя заголовка API-ключа. |
| `SEMA_COOKIE_NAME` | `X-Session` | Имя куки сессии (разбор куки выполняет SeMa). |
| `SEMA_USER_HEADER` | `X-User` | Имя заголовка subject в ответе verify/create; только `[A-Za-z0-9-]`. |
| `AUTH_REQUEST_ERROR_MODE` | `redirect` | Реакция на ошибки `400 403 404 500 502 503 504`: `redirect`, `basic`, `mask`, `skip`. |
| `AUTH_REQUEST_HEADER_AUTH` | пусто | Имя заголовка для проброса `Authorization` в `/sema_verify`. |
| `AUTH_REQUEST_REALM_NAME` | `Restricted` | Realm в `WWW-Authenticate` режима `basic` фичи `auth_request`. |
| `AUTH_BASIC_REALM_NAME` | `Restricted` | Realm для фичи `basic`. |
| `LOGIN_PATH` | `/login` | Путь формы входа. |
| `LOGOUT_PATH` | `/logout` | Путь выхода. |
| `LOGIN_AUTHOR_URL` | пусто (обязательна) | Базовый URL Author для фичи `login`, например `http://author:8080`. |
| `LOGIN_AUTHOR_PATH` | `/basic` | Путь Basic-эндпоинта Author. |
| `LOGIN_FIELD` | `user` | Имя поля логина в форме. |
| `PASSWORD_FIELD` | `password` | Имя поля пароля в форме. |
| `AUTH_BASIC_USER_FILE` | `/tmp/nginx/.htpasswd` | Файл пользователей для фичи `basic`. |
| `AUTH_SINGLE_USER` | пусто | Логин для встроенной заглушки `single`. |
| `AUTH_SINGLE_PASS` | пусто | Пароль для встроенной заглушки `single`. |
| `CYCLE_PHASE_SECONDS` | `30` | Сдвиг фазы заглушки `cycle`, сек. |
| `PROXY_UPSTREAM_URL` | `http://127.0.0.1:${SERVICE_PORT}/favicon.ico` | URL upstream для фичи `proxy`. |
| `PROXY_USER_HEADER` | `X-Remote-User` | Заголовок upstream со значением subject (при включённой фиче `auth_request`). |
| `NGINX_ACCESS_LOG` | `off` | Директива `access_log` (например, `/dev/stdout cycle`). Формат `cycle` определён только при фиче `cycle`; старый формат `compact` удалён. |
| `NGINX_ERROR_LOG` | `/dev/stdout warn` | Директива `error_log` в конфиге nginx. |
| `NGINX_STATUS_ALLOW` | пусто | Дополнительные директивы `allow` для `/status`, например `allow 172.16.0.0/12;`. По умолчанию доступен только с `127.0.0.1`. |
| `NGINX_RUN_DEBUG` | пусто | Любое непустое значение: печатать `init.sh` фич, список подставляемых для `envsubst` переменных, собранный конфиг с нумерацией строк и **все** переменные окружения. |
| `TZ` | — | Часовой пояс (используется в логах и подписи S3-запросов). |

Переменные `docker`, `test_port` и `test_host` в `project.properties` нужны только для сборки и тестов и в контейнер не передаются.

## Структура

- `project.properties` — версия образа (`SERVICE_VERSION`), базовый образ (`FROM_IMAGE`), имя сборки (`BUILD_IMAGE`), порт (`SERVICE_PORT`), менеджер контейнеров (`docker`) и параметры тестов (`test_port`, `test_host`).
- `Dockerfile` — образ на базе `nginx-njs`; копирует `app` в `/`, делает скрипты исполняемыми, точка входа `/app/weber/entrypoint.sh`. `curl`, `unzip` и `openssl` предполагаются в базовом образе.
- `build.sh` — сборка образа `BUILD_IMAGE` через `$docker` с журналом в `build-*.log`.
- `test_www_default.sh`, `test_www_simple.sh`, `test_www_update.sh`, `test_www_with_s3_update.sh` — примеры раздачи статики/стартовой страницы без авторизации.
- `test_www_basic.sh`, `test_www_single.sh`, `test_www_auth_request*.sh`, `test_proxy_single.sh`, `test_auth_request_*.sh`, `test_login_flow.sh`, `test_logout.sh`, `test_sema_api_key_not_in_config.sh`, `test_cycle.sh` — примеры с Basic-авторизацией, заглушкой `single`, SeMa/Author и `proxy`.
- `tools/s3stub/` — локальный S3-stub (`run.sh`, `index.html`, `bucket1/` с `dbt_docs.zip` и `htpasswd.txt`) для тестовых сценариев.
- `tools/authstub/`, `tools/semastub/` — локальные заглушки Author `/basic` и SeMa `/verify`, `/create`, `/forget`.
- `tools/htpasswd.html` — локальная страница для генерации bcrypt-хэша пароля в формате htpasswd (в образ не попадает).
- `app/weber/entrypoint.sh` — точка входа: инициализация фич, сборка и проверка конфига, запуск nginx в foreground.
- `app/weber/interval_run.sh` — периодический запуск скрипта обновления в фоне (первый запуск выполняет `init.sh` фичи).
- `app/weber/weber.sh` — сборщик `nginx.conf` из каталогов фич и исполнитель их `init.sh` (`conf_print`, `init_exec`, `init_print`).
- `app/weber/features/<фича>/*.conf` и `init.sh` — фрагменты конфига nginx и инициализация фич `nginx`, `www`, `basic`, `auth_request`, `login`, `single`, `cycle`, `proxy`.
- `app/weber/njs/*.js` — njs-скрипты: `single.js`, `cycle.js`, `favicon.js`, `sema.js`, `login.js`.
- `app/weber/s3www.sh` — скачивание и атомарная подмена контента из S3.
- `app/weber/s3htpasswd.sh` — скачивание и атомарная подмена htpasswd из S3.
- `app/weber/s3lib.sh` — S3-запросы, распаковка zip/tar, выбор способа обработки объекта.
- `app/weber/loglib.sh` — функции логирования.
- Старые `app/weber/nginx_run.sh`, `app/weber/nxcfg.sh` и каталог `app/weber/nxcfg/` удалены; их логика перенесена в `entrypoint.sh`, `weber.sh` и `features/`. Старые скрипты `app/entrypoint.sh`, `app/interval_run.sh`, `app/loglib.sh`, `app/nginx.conf.template`, `app/njs.js`, `app/s3lib.sh`, `app/s3update.sh` также удалены.

## Примечания

- Контейнер рассчитан на запуск от непривилегированного пользователя (в примере `-u 11111`): pid, логи и временные файлы nginx находятся в `/tmp`.
- Архив должен содержать содержимое сайта в корне (например, `index.html`). При заданном `SERVICE_PATH` файлы размещаются в соответствующем подкаталоге новой версии.
- До первого успешного обновления из S3 (и без него, если интервал не задан) раздаётся стартовая страница `/tmp/nginx/www/welcome.html` с версией образа; `index` в фиче `www` перебирает `index.html`, `index.htm`, `welcome.html`.
- `S3_WWW_UNPACK_TYPE=auto` выбирает распаковку по расширению имени объекта; для нестандартных имён укажите тип явно.
- `NGINX_RUN_DEBUG=1` выводит в логи **все** переменные окружения, включая S3-ключи, а также `init.sh` фич, список переменных для `envsubst` и собранный конфиг. Используйте только для отладки.
- `curl -k` отключает проверку TLS-сертификата S3; для продакшена используйте доверенный сертификат.
- Если интервал обновления не задан, соответствующая фоновая задача не запускается; заданные интервалы должны быть целыми числами > 0.
- При ошибке `nginx -t` конфиг печатается в лог, контейнер остаётся жив ещё час, затем завершается с кодом 1 — это позволяет прочитать логи через `docker logs`.
- `/status` по умолчанию доступен только с `127.0.0.1`; доступ из других сетей открывается через `NGINX_STATUS_ALLOW`.
- Формат лога `cycle` объявлен в фиче `cycle`: если использовать `NGINX_ACCESS_LOG=/dev/stdout cycle`, фичу нужно включить в `WEBER_FEATURES`, иначе проверка конфига завершится ошибкой.
- `SEMA_API_KEY` хранится в переменной окружения процесса nginx и не подставляется в `/tmp/nginx/nginx.conf`; при включённой фиче `auth_request` или `login` пустые обязательные переменные (`SEMA_VERIFY_URL`, `SEMA_API_KEY`, `SEMA_CREATE_URL`, `SEMA_FORGET_URL`, `LOGIN_AUTHOR_URL`), режим `redirect` без фичи `login` и недопустимые символы в `SEMA_USER_HEADER` приводят к завершению контейнера с кодом 1.
- Relay `Set-Cookie` корректен, пока auth-сервис отдаёт не более одной куки на ответ (nginx объединяет несколько `Set-Cookie` через `, `).
- Пароль при логине обрабатывается только в памяти njs-обработчика, не логируется и не передаётся в SeMa; `return` при redirect проверяется на префикс `/` (защита от open redirect).
