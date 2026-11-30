# weber

Docker-образ для публикации статического контента (например, сгенерированной документации dbt) из S3 через nginx с авторизацией запросов.

Архив или файл скачивается из S3, распаковывается в новую директорию, после чего атомарно подменяется символическая ссылка `/tmp/www`. nginx раздаёт этот каталог, а фоновый процесс периодически обновляет контент без остановки сервиса.

История изменений — в [CHANGELOG.md](CHANGELOG.md).

## Как это работает

1. Точка входа `/app/weber/entrypoint.sh` запускает фоновые задачи обновления и передаёт управление `nginx_run.sh`:
   - `S3_WWW_UPDATE_INTERVAL_MINUTES` — обновление статики скриптом `/app/weber/$S3_WWW_UPDATE_SCRIPT` (по умолчанию `s3www.sh`);
   - `S3_HTPASSWD_INTERVAL_MINUTES` — обновление файла пользователей Basic-авторизации скриптом `/app/weber/s3htpasswd.sh` (интервал должен быть задан; см. примечание ниже).
2. `interval_run.sh` запускает скрипт обновления сразу, затем повторяет его в фоне с заданным интервалом. Интервал — целое число, большее нуля; при ошибке в лог пишется сообщение, но nginx продолжает работать.
3. `s3www.sh` через `s3lib.sh` подписывает S3-запрос (AWS Signature V2, HMAC-SHA1), скачивает объект `S3_WWW_FILE` и распаковывает его в `/tmp/www-<таймкод>/<SERVICE_PATH>` (или просто сохраняет файл, если распаковка не нужна). Затем меняется символическая ссылка `/tmp/www`, старые версии удаляются, а в каталог контента пишется `last_update.txt`.
4. `s3htpasswd.sh` скачивает объект `S3_HTPASSWD_FILE` и атомарно подменяет символическую ссылку на файл `AUTH_BASIC_USER_FILE`, удаляя устаревшие версии.
5. `nginx_run.sh` задаёт переменные по умолчанию, создаёт временные каталоги nginx, собирает `/tmp/nginx/nginx.conf` из фрагментов с помощью `nxcfg.sh`, подставляет переменные окружения через `envsubst`, проверяет конфиг через `nginx -t` и запускает nginx в foreground. Ошибки nginx пишутся в `/dev/stdout`; при невалидном конфиге в лог выводится его содержимое и запуск прекращается.
6. `nxcfg.sh` собирает конфиг из каталогов `app/weber/nxcfg/<фича>/`: сначала файлы `main.conf`, `http.conf`, `server.conf`, `location.conf` в порядке перечисления фич, затем закрывающие `location-e.conf`, `server-e.conf`, `http-e.conf` в обратном порядке. Фича `nginx` добавляется всегда, остальные задаются переменной `WEBER_FEATURES`.

### Фичи nginx

Набор фич задаётся переменной `WEBER_FEATURES`, например `WEBER_FEATURES="nginx www basic"`. Фичи перечисляются через пробел; `nginx` добавляется `nxcfg.sh` автоматически и указывать её необязательно. Набор фич стоит задавать явно: сборка конфига использует именно `WEBER_FEATURES`, а задаваемое в `nginx_run.sh` значение `NGINX_CONF_FEATURES` (`www`, если `WEBER_FEATURES` не задана) в сборку не передаётся. При пустой `WEBER_FEATURES` конфиг состоит только из базовой фичи `nginx`.

| Фича | Что добавляет |
| --- | --- |
| `nginx` | Загрузку модуля njs, базовый `http`/`server`/`location`, слушающий `SERVICE_PORT`, временные пути в `/tmp/nginx`, логи и `mime.types`. Добавляется всегда. |
| `www` | Раздачу статики из `/tmp/www`: `index index.html`, `autoindex on`, `try_files`, `absolute_redirect off`. |
| `basic` | Basic-авторизацию: `auth_basic` с realm `AUTH_BASIC_REALM_NAME` и файлом `AUTH_BASIC_USER_FILE`. |
| `auth_request` | Внутренний location `/auth_request_internal`, который проксирует запрос на `AUTH_REQUEST_URL` и передаёт заголовки с URI, методом и cookie `SESSION`. Успешный ответ (2xx) разрешает запрос. |
| `single` | Встроенную njs-заглушку Basic-авторизации на `AUTH_SINGLE_USER` / `AUTH_SINGLE_PASS` и internal location `/single`. Заглушка поднимается на `127.0.0.1:8004` под именем `single-only`. |
| `cycle` | Встроенную njs-заглушку, которая чередует 200/401 каждые 60 секунд со сдвигом `CYCLE_PHASE_SECONDS`, и формат лога `cycle` с состоянием цикла, пользователем и заголовком `Authorization`. |
| `proxy` | Проксирование запросов на `PROXY_UPSTREAM_URL` вместо раздачи статики. |

Фичи можно комбинировать, например `WEBER_FEATURES="nginx www single"` для раздачи статики с встроенной Basic-авторизацией или `WEBER_FEATURES="nginx www auth_request"` для проверки прав через внешний сервис. Путь к каталогу фич можно задать и вручную: `nxcfg.sh` принимает не только имена фич, но и пути к каталогам с файлами `*.conf`.

## Сборка

Версия образа и базовый образ задаются в `project.properties`:

```sh
./build.sh
```

Эквивалент: `docker build . -t weber:1.1.0` (тег берётся из `WEBER_VERSION`); `build.sh` передаёт дополнительные аргументы в `docker build`.

Базовый образ можно переопределить (по умолчанию `nginx-njs:2` из `ARG FROM_IMAGE` в Dockerfile; `FROM_IMAGE` из `project.properties` в сборку не передаётся):

```sh
./build.sh --build-arg FROM_IMAGE=<another-image>
```

Порт по умолчанию — `8080` (`ARG SERVICE_PORT` в Dockerfile); переопределить его можно при сборке, например `--build-arg SERVICE_PORT=8081`.

В образ попадает только каталог `app`; скрипты сборки и тестов в него не копируются.

## Запуск

Пример запуска — в `test.sh`:

```sh
./test.sh
```

В `test.sh` не заданы `WEBER_FEATURES` и `S3_HTPASSWD_INTERVAL_MINUTES`; из-за проверки интервалов в `entrypoint.sh` контейнер с таким набором переменных завершится ошибкой. Для проверки встроенной заглушки `single-only` добавьте `-e WEBER_FEATURES="nginx www single" -e S3_HTPASSWD_INTERVAL_MINUTES=5` и объект `S3_HTPASSWD_FILE` в S3.

Минимальный запуск:

```sh
docker run -d --name weber \
  -e WEBER_FEATURES="nginx www basic" \
  -e S3_PROTOCOL=http \
  -e S3_HOST=s3.example.local \
  -e S3_PORT=8888 \
  -e S3_BUCKET=docs \
  -e S3_WWW_FILE=dbt_docs.zip \
  -e S3_ACCESS_KEY=... \
  -e S3_SECRET_KEY=... \
  -e S3_HTPASSWD_FILE=htpasswd.txt \
  -e S3_HTPASSWD_INTERVAL_MINUTES=5 \
  -e SERVICE_PATH=/dbt_docs/ift \
  -e SERVICE_PORT=81 \
  -e S3_WWW_UPDATE_INTERVAL_MINUTES=5 \
  -e NGINX_ACCESS_LOG=/dev/stdout \
  -p 8080:81 \
  -u 11111 \
  weber:1.1.0
```

После запуска документация доступна на `http://localhost:8080/dbt_docs/ift/`. Файл `htpasswd.txt` в бакете должен содержать строки в формате `user:хэш-пароля` (как для `htpasswd`).

### Варианты авторизации

| Способ | Настройка |
| --- | --- |
| Basic из S3 | Фича `basic`; объект задаётся `S3_HTPASSWD_FILE`, путь к файлу — `AUTH_BASIC_USER_FILE`, заголовок — `AUTH_BASIC_REALM_NAME`. |
| Встроенная njs-заглушка | Фича `single`; логин и пароль задаются `AUTH_SINGLE_USER` / `AUTH_SINGLE_PASS`, либо `AUTH_REQUEST_URL=http://single-only` при фиче `auth_request`. |
| Внешний сервис | Фича `auth_request`; `AUTH_REQUEST_URL`, например `http://auther:8080/check`. Имена передаваемых заголовков настраиваются. |
| Чередование 200/401 | Фича `cycle`; сдвиг фазы задаётся `CYCLE_PHASE_SECONDS`. Используется для тестов. |

## Переменные окружения

| Переменная | По умолчанию | Описание |
| --- | --- | --- |
| `WEBER_FEATURES` | пусто | Список фич nginx через пробел; `nginx` добавляется всегда. Пример: `nginx www basic`. При пустом значении собирается только базовая фича `nginx`. |
| `S3_PROTOCOL` | `https` | Протокол подключения к S3 (`http` / `https`). |
| `S3_HOST` | — | Хост S3. Обязательна. |
| `S3_PORT` | `443` | Порт S3. |
| `S3_BUCKET` | пусто | Имя бакета; можно не задавать, если объект доступен по полному пути. |
| `S3_WWW_FILE` | — | Имя объекта в бакете. Обязательна. |
| `S3_ACCESS_KEY` | пусто | Ключ доступа S3. |
| `S3_SECRET_KEY` | пусто | Секретный ключ S3 (используется для подписи V2). |
| `S3_UNPACK_TYPE` | `auto` | `zip`, `tar` (`tgz`, `tar.gz`), пусто — сохранить файл как есть. `auto` определяет формат по расширению `S3_WWW_FILE` (`.zip`, `.tar`, `.tar.gz`; `.tgz` нужно указать явно). |
| `S3_CONTENT_TYPE` | `application/octet-stream` | Заголовок `Content-Type` и часть подписи S3-запроса. |
| `S3_CONNECT_TIMEOUT` | `30` | Таймаут подключения к S3, сек. |
| `S3_MAX_TIME` | `300` | Максимальное время S3-запроса, сек. |
| `S3_WWW_UPDATE_SCRIPT` | `s3www.sh` | Имя исполняемого скрипта обновления в `/app/weber`; можно смонтировать свой. |
| `S3_WWW_UPDATE_INTERVAL_MINUTES` | — | Интервал обновления контента, минуты (целое число > 0); первое обновление выполняется сразу. Должен быть задан. |
| `WWW_LINK` | `/tmp/www` | Символическая ссылка на текущую версию контента. Корень в конфиге nginx фиксирован: `/tmp/www`. |
| `S3_HTPASSWD_FILE` | `htpasswd.txt` | Объект S3 с файлом пользователей для Basic-авторизации. |
| `S3_HTPASSWD_INTERVAL_MINUTES` | — | Интервал обновления htpasswd, минуты (целое число > 0); должен быть задан, см. примечание о проверке интервалов. |
| `SERVICE_PORT` | `8080` | Порт, на котором слушает nginx (также аргумент сборки). |
| `SERVICE_PATH` | пусто | Путь внутри `/tmp/www`, куда распаковывается объект; он же префикс URL. |
| `AUTH_REQUEST_URL` | пусто | URL сервиса авторизации для фичи `auth_request`. |
| `AUTH_REQUEST_HEADER_URI` | `iv-uri` | Заголовок с исходным URI. |
| `AUTH_REQUEST_HEADER_METHOD` | `iv-method` | Заголовок с исходным HTTP-методом. |
| `AUTH_REQUEST_HEADER_SESSION` | `iv-session` | Заголовок со значением cookie `SESSION`. |
| `AUTH_BASIC_REALM_NAME` | `Restricted` | Realm для фичи `basic`. |
| `AUTH_BASIC_USER_FILE` | `/tmp/nginx/.htpasswd` | Файл пользователей для фичи `basic`. |
| `AUTH_SINGLE_USER` | пусто | Логин для встроенной заглушки `single`. |
| `AUTH_SINGLE_PASS` | пусто | Пароль для встроенной заглушки `single`. |
| `CYCLE_PHASE_SECONDS` | `30` | Сдвиг фазы заглушки `cycle`, сек. |
| `PROXY_UPSTREAM_URL` | пусто | URL upstream для фичи `proxy`. |
| `NGINX_ACCESS_LOG` | `off` | Директива `access_log` (например, `/dev/stdout cycle`). Формат `cycle` определён только при фиче `cycle`; старый формат `compact` удалён. |
| `NGINX_ERROR_LOG` | `/dev/stdout warn` | Директива `error_log` в конфиге nginx. |
| `NGINX_CONF_FEATURES` | `www` | Внутренняя переменная в `nginx_run.sh`; в сборку конфига не передаётся, используйте `WEBER_FEATURES`. |
| `NGINX_RUN_DEBUG` | пусто | Любое непустое значение: печатать собранный конфиг, строки с `#envsubst` и **все** переменные окружения. |
| `TZ` | — | Часовой пояс (используется в логах и подписи S3-запросов). |

## Структура

- `project.properties` — версия образа (`WEBER_VERSION`), версии nginx/njs, базовый образ (`FROM_IMAGE`) и имя сборки (`BUILD_IMAGE`).
- `Dockerfile` — образ на базе `nginx-njs` с модулем njs, curl, unzip и ca-certificates; точка входа `/app/weber/entrypoint.sh`.
- `build.sh` — сборка образа `weber:<WEBER_VERSION>`.
- `test.sh` — пример запуска контейнера.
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
- `S3_UNPACK_TYPE=auto` выбирает распаковку по расширению имени объекта; для нестандартных имён укажите тип явно.
- `NGINX_RUN_DEBUG=1` выводит в логи **все** переменные окружения, включая S3-ключи. Используйте только для отладки.
- `curl -k` отключает проверку TLS-сертификата S3; для продакшена используйте доверенный сертификат.
- В текущей реализации `entrypoint.sh` проверяет интервалы без подстановки `$`, поэтому оба интервала — `S3_WWW_UPDATE_INTERVAL_MINUTES` и `S3_HTPASSWD_INTERVAL_MINUTES` — должны быть заданы целыми числами > 0; пустое значение приведёт к отказу запуска.
- Формат лога `cycle` объявлен в фиче `cycle`: если использовать `NGINX_ACCESS_LOG=/dev/stdout cycle`, фичу нужно включить в `WEBER_FEATURES`, иначе проверка конфига завершится ошибкой.
