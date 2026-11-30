# weber

Docker-образ для публикации статического контента (например, сгенерированной документации dbt) из S3 через nginx с авторизацией запросов.

Архив или файл скачивается из S3, распаковывается в новую директорию, после чего атомарно подменяется символическая ссылка `/tmp/www`. nginx раздаёт этот каталог, а фоновый процесс периодически обновляет контент без остановки сервиса.

История изменений — в [CHANGELOG.md](CHANGELOG.md).

## Как это работает

1. Точка входа `/app/weber/entrypoint.sh` запускает фоновые задачи обновления (для заданных интервалов) и передаёт управление `nginx_run.sh`:
   - `S3_WWW_UPDATE_INTERVAL_MINUTES` — обновление статики скриптом `/app/weber/$S3_WWW_UPDATE_SCRIPT` (по умолчанию `s3www.sh`);
   - `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES` — обновление файла пользователей Basic-авторизации скриптом `/app/weber/s3htpasswd.sh` (если интервал не задан, задача не запускается).
2. `interval_run.sh` запускает скрипт обновления сразу, затем повторяет его в фоне с заданным интервалом. Интервал — целое число, большее нуля; при ошибке в лог пишется сообщение, но nginx продолжает работать.
3. `s3www.sh` через `s3lib.sh` подписывает S3-запрос (AWS Signature V2, HMAC-SHA1), скачивает объект `S3_WWW_FILE` и распаковывает его в `/tmp/www-<таймкод>$SERVICE_PATH` (по умолчанию `SERVICE_PATH=/`, то есть в корень новой версии; если распаковка не нужна, файл сохраняется как есть). Затем меняется символическая ссылка `/tmp/www`, старые версии удаляются, а в каталог контента пишется `last_update.txt`.
4. `s3htpasswd.sh` скачивает объект `S3_HTPASSWD_FILE` и атомарно подменяет символическую ссылку на файл `AUTH_BASIC_USER_FILE`, удаляя устаревшие версии.
5. `nginx_run.sh` задаёт переменные по умолчанию, создаёт временные каталоги nginx, а также `/tmp/nginx/www/welcome.html` с версией образа (`weber/${WEBER_VERSION}`) и символическую ссылку `/tmp/www` на этот каталог. Затем он собирает `/tmp/nginx/nginx.conf` из фрагментов с помощью `nxcfg.sh`, подставляет переменные окружения через `envsubst`, проверяет конфиг через `nginx -t` и запускает nginx в foreground. Ошибки nginx пишутся в `/dev/stdout`; при невалидном конфиге в лог выводится его содержимое и запуск прекращается.
6. `nxcfg.sh` собирает конфиг из каталогов `app/weber/nxcfg/<фича>/`: сначала файлы `main.conf`, `http.conf`, `server.conf`, `location.conf` в порядке перечисления фич, затем закрывающие `location-e.conf`, `server-e.conf`, `http-e.conf` в обратном порядке. Фича `nginx` добавляется всегда, остальные задаются переменной `WEBER_FEATURES`.

### Фичи nginx

Набор фич задаётся переменной `WEBER_FEATURES`, например `WEBER_FEATURES="nginx www basic"`. Фичи перечисляются через пробел; `nginx` добавляется `nxcfg.sh` автоматически и указывать её необязательно. Если `WEBER_FEATURES` не задана, `nginx_run.sh` использует `www`: конфиг собирается из базовой фичи `nginx` и раздачи статики, без авторизации.

| Фича | Что добавляет |
| --- | --- |
| `nginx` | Загрузку модуля njs, базовый `http`/`server`/`location ${SERVICE_PATH}`, слушающий `SERVICE_PORT`, эндпоинты `/status` (`stub_status`) и `/favicon.ico` (204), временные пути в `/tmp/nginx`, логи и `mime.types`. Добавляется всегда. |
| `www` | Раздачу статики из `/tmp/www`: `index index.html index.htm welcome.html`, `autoindex on`, `try_files`, `absolute_redirect off`. |
| `basic` | Basic-авторизацию: `auth_basic` с realm `AUTH_BASIC_REALM_NAME` и файлом `AUTH_BASIC_USER_FILE`. |
| `auth_request` | Внутренний location `= /auth_request_internal` (internal), который проксирует запрос на `AUTH_REQUEST_URL` и передаёт заголовки с URI, методом и cookie `SESSION` (`X-Original-URI`, `X-Original-Method`, `X-Original-Session` по умолчанию). Успешный ответ (2xx) разрешает запрос; для ошибок upstream есть заготовка `@auth_fail` с ответом 403 (пока не подключена через `error_page`). |
| `single` | Встроенную njs-заглушку Basic-авторизации на `AUTH_SINGLE_USER` / `AUTH_SINGLE_PASS` (логин сравнивается без учёта регистра) и internal location `/single`. Заглушка поднимается на `127.0.0.1:8004` под именем `single-only`. |
| `cycle` | Встроенную njs-заглушку, которая чередует 200/401 каждые 60 секунд со сдвигом `CYCLE_PHASE_SECONDS`, и формат лога `cycle` с состоянием цикла, пользователем и заголовком `Authorization`. |
| `proxy` | Проксирование запросов на `PROXY_UPSTREAM_URL` вместо раздачи статики; по умолчанию — на собственный `/favicon.ico`. |

Фичи можно комбинировать, например `WEBER_FEATURES="nginx www single"` для раздачи статики с встроенной Basic-авторизацией или `WEBER_FEATURES="nginx www auth_request"` для проверки прав через внешний сервис. Путь к каталогу фич можно задать и вручную: `nxcfg.sh` принимает не только имена фич, но и пути к каталогам с файлами `*.conf`.

## Сборка

Версия образа, базовый образ и порт задаются в `project.properties`:

```sh
./build.sh
```

`build.sh` передаёт в `docker build` значения `FROM_IMAGE`, `SERVICE_PORT` и `WEBER_VERSION` из `project.properties` и собирает тег `weber:<WEBER_VERSION>` (сейчас `weber:1.1.0`). Эквивалент:

```sh
docker build . -t weber:1.1.0 \
  --build-arg FROM_IMAGE=nginx-njs:2 \
  --build-arg SERVICE_PORT=8080 \
  --build-arg WEBER_VERSION=1.1.0
```

Базовый образ можно переопределить, передав аргумент после значений из `project.properties` (последнее значение имеет приоритет):

```sh
./build.sh --build-arg FROM_IMAGE=<another-image>
```

Порт по умолчанию — `8080` (`SERVICE_PORT` в `project.properties` и `ARG SERVICE_PORT` в Dockerfile); переопределить его можно при сборке, например `--build-arg SERVICE_PORT=8081`.

В образ попадает только каталог `app`; скрипты сборки и тестов в него не копируются.

## Запуск

Пример запуска — в `test.sh`:

```sh
./test.sh
```

В `test.sh` не задан `WEBER_FEATURES`, поэтому запускается конфиг по умолчанию `nginx www` без авторизации; указанный там `AUTH_REQUEST_URL=http://single-only` не используется. Для проверки встроенной заглушки добавьте `-e WEBER_FEATURES="nginx www single"`; для Basic из S3 — `-e WEBER_FEATURES="nginx www basic" -e S3_HTPASSWD_UPDATE_INTERVAL_MINUTES=5` и объект `S3_HTPASSWD_FILE`.

Готовые сценарии:

| Скрипт | Что проверяет |
| --- | --- |
| `test_clean_default.sh` | Стартовая страница `welcome.html` без S3 и интервалов. |
| `test_clean.sh` | Раздача сайта из корня (`SERVICE_PATH=/`) с обновлением из S3. |
| `test_www.sh` | Раздача статики с `SERVICE_PATH`, проверка `/status`. |
| `test_www_with_s3_update.sh` | Раздача статики с обновлением из S3. |
| `test_www_basic.sh` | Basic-авторизация из `htpasswd.txt` в S3. |
| `test_www_single.sh` | Встроенная заглушка `single`. |
| `test_www_auth_request.sh` | `auth_request` с внешним сервисом (успешная авторизация). |
| `test_www_auth_request_fail.sh` | `auth_request` при ошибке внешнего сервиса. |
| `test_proxy_single.sh` | Проксирование (`proxy`) вместе с `single`. |

Минимальный запуск:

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
  -e SERVICE_PORT=81 \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -p 8080:81 \
  -u 11111 \
  weber:1.1.0
```

После запуска документация доступна на `http://localhost:8080/dbt_docs/ift/`. Файл `htpasswd.txt` в бакете должен содержать строки в формате `user:хэш-пароля` (как для `htpasswd`).

### Варианты авторизации

| Способ | Настройка |
| --- | --- |
| Basic из S3 | Фича `basic`; объект задаётся `S3_HTPASSWD_FILE`, путь к файлу — `AUTH_BASIC_USER_FILE`, realm — `AUTH_BASIC_REALM_NAME`. |
| Встроенная njs-заглушка | Фича `single`; логин и пароль задаются `AUTH_SINGLE_USER` / `AUTH_SINGLE_PASS`. Логин сравнивается без учёта регистра. |
| Внешний сервис | Фича `auth_request`; `AUTH_REQUEST_URL`, например `http://auther:8080/check`. Имена передаваемых заголовков настраиваются. |
| Чередование 200/401 | Фича `cycle`; сдвиг фазы задаётся `CYCLE_PHASE_SECONDS`. Используется для тестов. |

## Переменные окружения

| Переменная | По умолчанию | Описание |
| --- | --- | --- |
| `WEBER_FEATURES` | `www` | Список фич nginx через пробел; `nginx` добавляется всегда. Пример: `nginx www basic`. |
| `WEBER_VERSION` | `?.?.?` | Версия образа, передаётся при сборке из `project.properties`; выводится на стартовой странице `welcome.html`. |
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
| `S3_WWW_UPDATE_SCRIPT` | `s3www.sh` | Имя исполняемого скрипта обновления в `/app/weber`; можно смонтировать свой. |
| `S3_WWW_UPDATE_INTERVAL_MINUTES` | пусто | Интервал обновления контента, минуты (целое число > 0); первое обновление выполняется сразу. Если не задан, `/tmp/www` остаётся ссылкой на стартовую страницу `welcome.html`. |
| `S3_HTPASSWD_FILE` | `htpasswd.txt` | Объект S3 с файлом пользователей для Basic-авторизации. |
| `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES` | пусто | Интервал обновления htpasswd, минуты (целое число > 0). Если не задан, обновление не запускается. |
| `SERVICE_PORT` | `8080` | Порт, на котором слушает nginx (также аргумент сборки). |
| `SERVICE_PATH` | `/` | Путь внутри `/tmp/www-<таймкод>`, куда распаковывается объект; он же префикс в `location`. Значение должно начинаться с `/`. |
| `AUTH_REQUEST_URL` | пусто | URL сервиса авторизации для фичи `auth_request`. |
| `AUTH_REQUEST_HEADER_URI` | `X-Original-URI` | Заголовок с исходным URI. |
| `AUTH_REQUEST_HEADER_METHOD` | `X-Original-Method` | Заголовок с исходным HTTP-методом. |
| `AUTH_REQUEST_HEADER_SESSION` | `X-Original-Session` | Заголовок со значением cookie `SESSION`. |
| `AUTH_BASIC_REALM_NAME` | `Restricted` | Realm для фичи `basic`. |
| `AUTH_BASIC_USER_FILE` | `/tmp/nginx/.htpasswd` | Файл пользователей для фичи `basic`. |
| `AUTH_SINGLE_USER` | пусто | Логин для встроенной заглушки `single`. |
| `AUTH_SINGLE_PASS` | пусто | Пароль для встроенной заглушки `single`. |
| `CYCLE_PHASE_SECONDS` | `30` | Сдвиг фазы заглушки `cycle`, сек. |
| `PROXY_UPSTREAM_URL` | `http://127.0.0.1:${SERVICE_PORT}/favicon.ico` | URL upstream для фичи `proxy`. |
| `NGINX_ACCESS_LOG` | `off` | Директива `access_log` (например, `/dev/stdout cycle`). Формат `cycle` определён только при фиче `cycle`; старый формат `compact` удалён. |
| `NGINX_ERROR_LOG` | `/dev/stdout warn` | Директива `error_log` в конфиге nginx. |
| `NGINX_RUN_DEBUG` | пусто | Любое непустое значение: печатать список подставляемых переменных, собранный конфиг с нумерацией строк и **все** переменные окружения. |
| `TZ` | — | Часовой пояс (используется в логах и подписи S3-запросов). |

## Структура

- `project.properties` — версия образа (`WEBER_VERSION`), базовый образ (`FROM_IMAGE`), имя сборки (`BUILD_IMAGE`) и порт (`SERVICE_PORT`); значения передаются в сборку через `build.sh`.
- `Dockerfile` — образ на базе `nginx-njs` с модулем njs, curl, unzip и ca-certificates; точка входа `/app/weber/entrypoint.sh`.
- `build.sh` — сборка образа `weber:<WEBER_VERSION>`.
- `test.sh` — пример запуска контейнера с переменными авторизации.
- `test_clean_default.sh`, `test_clean.sh`, `test_www.sh`, `test_www_with_s3_update.sh` — примеры раздачи статики/стартовой страницы без авторизации.
- `test_www_basic.sh`, `test_www_single.sh`, `test_www_auth_request.sh`, `test_www_auth_request_fail.sh`, `test_proxy_single.sh` — примеры с Basic-авторизацией, заглушкой `single`, `auth_request` и `proxy`.
- `tools/htpasswd.html` — локальная страница для генерации bcrypt-хэша пароля в формате htpasswd (в образ не попадает).
- `app/weber/entrypoint.sh` — точка входа: запускает задачи обновления и затем `nginx_run.sh`.
- `app/weber/interval_run.sh` — немедленный запуск скрипта обновления и его периодический повтор в фоне.
- `app/weber/nginx_run.sh` — переменные nginx, сборка конфига из фич, проверка и запуск nginx в foreground.
- `app/weber/nxcfg.sh` — сборщик `nginx.conf` из каталогов фич.
- `app/weber/nxcfg/<фича>/*.conf` — фрагменты конфига nginx для фич `nginx`, `www`, `basic`, `auth_request`, `single`, `cycle`, `proxy`.
- `app/weber/njs/*.js` — njs-скрипты для заглушек `single` и `cycle`.
- `app/weber/s3www.sh` — скачивание и атомарная подмена контента из S3.
- `app/weber/s3htpasswd.sh` — скачивание и атомарная подмена htpasswd из S3.
- `app/weber/s3lib.sh` — S3-запросы, распаковка zip/tar, выбор способа обработки объекта.
- `app/weber/loglib.sh` — функции логирования.
- Старые скрипты `app/entrypoint.sh`, `app/interval_run.sh`, `app/loglib.sh`, `app/nginx.conf.template`, `app/njs.js`, `app/s3lib.sh`, `app/s3update.sh` удалены.

## Примечания

- Контейнер рассчитан на запуск от непривилегированного пользователя (в примере `-u 11111`): pid, логи и временные файлы nginx находятся в `/tmp`.
- Архив должен содержать содержимое сайта в корне (например, `index.html`).
- До первого успешного обновления из S3 (и без него, если интервал не задан) раздаётся стартовая страница `/tmp/nginx/www/welcome.html` с версией образа; `index` в фиче `www` перебирает `index.html`, `index.htm`, `welcome.html`.
- `S3_WWW_UNPACK_TYPE=auto` выбирает распаковку по расширению имени объекта; для нестандартных имён укажите тип явно.
- `NGINX_RUN_DEBUG=1` выводит в логи **все** переменные окружения, включая S3-ключи, а также список переменных для `envsubst` и собранный конфиг. Используйте только для отладки.
- `curl -k` отключает проверку TLS-сертификата S3; для продакшена используйте доверенный сертификат.
- Если интервал обновления не задан, соответствующая фоновая задача не запускается; заданные интервалы должны быть целыми числами > 0.
- Формат лога `cycle` объявлен в фиче `cycle`: если использовать `NGINX_ACCESS_LOG=/dev/stdout cycle`, фичу нужно включить в `WEBER_FEATURES`, иначе проверка конфига завершится ошибкой.
