# Техническое задание: weber v1.2.0

| Поле | Значение |
| --- | --- |
| Наименование | weber — образ nginx для публикации статики из S3 с авторизацией запросов |
| Версия | 1.2.0 (`SERVICE_VERSION` в `project.properties`) |
| Базовый образ | `docker.io/editorbank/nginx-njs:2.1.0` (`FROM_IMAGE`) |
| Собираемый образ | `docker.io/editorbank/weber:1.2.0` (`BUILD_IMAGE`) |
| Порт по умолчанию | `8080` (`SERVICE_PORT`) |
| Контрольная точка кода | коммит `8f844b9` (`2026-12-18 08:15 editorbank`) |
| Тип документа | Техническое задание по реализованному коду (описание фактической реализации) |

## 1. Назначение и область применения

`weber` — контейнерный сервис на базе nginx с модулем njs, предназначенный для публикации статического контента (например, сгенерированной документации dbt) из S3-хранилища.

Функциональное назначение:

1. Загрузка объекта из S3 (архив ZIP/TAR или отдельный файл) и размещение его в новой версионированной директории.
2. Атомарная подмена символической ссылки `/tmp/www` на новую директорию без остановки nginx; периодическое обновление контента в фоне.
3. Раздача статики через nginx с настраиваемым префиксом `SERVICE_PATH`.
4. Аутентификация/авторизация запросов одной или несколькими стратегиями: Basic из S3, встроенная njs-заглушка, внешний сервис `auth_request`, циклическая заглушка `cycle`, либо проксирование на upstream.
5. Периодическое обновление файла пользователей Basic-авторизации из S3 без перезапуска nginx.
6. Работа от непривилегированного пользователя: все pid, логи и временные каталоги nginx размещаются в `/tmp`.

Конфигурация собирается динамически при старте контейнера из фрагментов, выбираемых по списку фич `WEBER_FEATURES`. Пересборка образа для изменения набора фич не требуется.

## 2. Термины и сокращения

| Термин | Определение |
| --- | --- |
| Фича | Именованный каталог `app/weber/features/<имя>/`, содержащий фрагменты конфига nginx и/или скрипт `init.sh`. |
| Фрагмент | Файл `<секция>.conf` или `<секция>-e.conf` внутри каталога фичи; открывающая или закрывающая часть секции nginx-конфига. |
| `envsubst` | Утилита подстановки переменных окружения в шаблон конфига; в проекте вызывается с явным списком переменных. |
| Атомарная подмена | Создание временной символической ссылки и её `mv -Tf` в целевую ссылку одной операцией ОС. |
| njs | Встроенный JavaScript-модуль nginx (`ngx_http_js_module.so`), используемый для заглушек авторизации и отдачи favicon. |
| S3-stub | Локальный HTTP-сервер `tools/s3stub/` для тестирования сценариев загрузки без реального S3. |
| Upstream | Внешний сервис авторизации (`AUTH_REQUEST_URL`) или проксирования (`PROXY_UPSTREAM_URL`). |

## 3. Архитектура

### 3.1 Состав компонентов

| Компонент | Назначение |
| --- | --- |
| `Dockerfile` | Базовый образ, `ARG FROM_IMAGE/SERVICE_PORT/SERVICE_VERSION`, `ENV SERVICE_PORT/SERVICE_VERSION`, `COPY . /`, `chmod 0755 /app/weber/*.sh`, `EXPOSE ${SERVICE_PORT}`, `ENTRYPOINT ["sh", "/app/weber/entrypoint.sh"]`. |
| `project.properties` | Параметры сборки (`SERVICE_VERSION`, `FROM_IMAGE`, `BUILD_IMAGE`, `SERVICE_PORT`, `docker`) и тестов (`test_port`, `test_host`). В контейнер не копируется. |
| `build.sh` | Сборка `$BUILD_IMAGE` через `$docker build` с передачей `FROM_IMAGE`, `SERVICE_PORT`, `SERVICE_VERSION` и дополнительных аргументов `"$@"`; дублирование вывода в `build-<YYMMDD-HHMMSS>.log`. |
| `app/weber/entrypoint.sh` | Точка входа: инициализация фич, формирование `/tmp/nginx/nginx.conf`, отладочный вывод, `nginx -t`, запуск nginx в foreground. |
| `app/weber/weber.sh` | Сборщик конфига и исполнитель `init.sh` фич; команды `conf_print`, `init_exec`, `init_print`. |
| `app/weber/interval_run.sh` | Фоновый циклический запуск скрипта обновления с интервалом в минутах. |
| `app/weber/loglib.sh` | `log_info` (ISO-8601 дата в stdout) и `log_error` (префикс `[ERROR]` в stderr + `exit 1`). |
| `app/weber/s3lib.sh` | S3-запросы с подписью AWS Signature V2, функции загрузки/выгрузки и распаковки. |
| `app/weber/s3www.sh` | Скачивание, распаковка и атомарная подмена `/tmp/www`, запись `last_update.txt`, удаление старых версий. |
| `app/weber/s3htpasswd.sh` | Скачивание и атомарная подмена файла пользователей `AUTH_BASIC_USER_FILE`. |
| `app/weber/features/*/` | Фрагменты конфига и `init.sh` для фич `nginx`, `www`, `basic`, `auth_request`, `single`, `cycle`, `proxy`. |
| `app/weber/njs/*.js` | Модули `single.js`, `cycle.js`, `favicon.js`. |
| `tools/s3stub/` | Локальный S3-stub: `run.sh` (`python3 -B -m http.server 8888`), `index.html`, `bucket1/dbt_docs.zip`, `bucket1/htpasswd.txt`. |
| `tools/htpasswd.html` | Локальная страница генерации bcrypt-хэша для htpasswd; в образ не попадает. |
| `test_*.sh` | Интеграционные сценарии проверки (11 скриптов). |

Сборка в образ попадает только каталог `app` (`.dockerignore`: `*` / `!app` / `app/**/*.bak`). Скрипты сборки, тесты, `tools/`, документация и `doc/` в образ не копируются.

### 3.2 Схема работы

```mermaid
flowchart TD
    A["Docker ENTRYPOINT: sh /app/weber/entrypoint.sh"] --> B["weber.sh init_exec WEBER_FEATURES"]
    B --> B1["init.sh фич: значения по умолчанию, /tmp-каталоги, welcome.html, /tmp/www"]
    B1 --> B2["Первое обновление из S3 + interval_run.sh (если заданы интервалы)"]
    B --> C["weber.sh conf_print | envsubst > /tmp/nginx/nginx.conf"]
    C --> D{"NGINX_RUN_DEBUG?"}
    D -- да --> E["Печать init.sh, envsubst_vars, nginx.conf, всех env"]
    D -- нет --> F["nginx -e /dev/stdout -t -c /tmp/nginx/nginx.conf"]
    E --> F
    F -- ошибка --> G["Печать конфига, sleep 3600, exit 1"]
    F -- успех --> H["exec nginx -g 'daemon off;'"]
    H --> I["location SERVICE_PATH: статика / auth / proxy"]
    B2 -. каждые N минут .-> J["s3www.sh / s3htpasswd.sh -> атомарная подмена ссылки"]
    J -. symlink .-> I
```

### 3.3 Файловая модель контейнера

| Путь | Содержимое |
| --- | --- |
| `/app/weber/` | Все исполняемые скрипты, `features/`, `njs/`. |
| `/app/nginx/conf/mime.types` | MIME-типы базового образа. |
| `/app/weber/njs/` | `js_path` для njs-модулей. |
| `modules/ngx_http_js_module.so` | Загружаемый в `main` модуль njs (`load_module` в `features/nginx/main.conf`). |
| `/tmp/nginx/nginx.conf` | Сгенерированный конфиг nginx. |
| `/tmp/nginx/nginx.pid` | PID-файл nginx. |
| `/tmp/nginx/{client_body,proxy,fastcgi,uwsgi,scgi}` | Временные каталоги nginx. |
| `/tmp/nginx/www/welcome.html` | Стартовая страница `weber/${SERVICE_VERSION}`. |
| `/tmp/www` | Символическая ссылка на текущую версию контента: `/tmp/nginx/www` по умолчанию или `/tmp/www-<TIMECODE>` после обновления из S3. |
| `/tmp/www-<TIMECODE>` | Версионированная директория контента; внутри по `SERVICE_PATH` размещаются файлы и `last_update.txt`. |
| `/tmp/nginx/.htpasswd` | Символическая ссылка на текущий `AUTH_BASIC_USER_FILE-<TIMECODE>` (по умолчанию). |

## 4. Требования к сборке и окружению

1. `project.properties` задаёт:
   - `SERVICE_VERSION="1.2.0"`;
   - `FROM_IMAGE="docker.io/editorbank/nginx-njs:2.1.0"`;
   - `BUILD_IMAGE="docker.io/editorbank/weber:$SERVICE_VERSION"`;
   - `SERVICE_PORT=8080`;
   - `docker=podman` (менеджер контейнеров; может быть заменён на `docker`);
   - `test_port="8000"`, `test_host="$(hostname -I | grep -oE '192\.168\.[0-9]{1,3}\.[0-9]{1,3}' | head -n 1)"`.
2. `./build.sh` выполняет `$docker build . -t $BUILD_IMAGE --build-arg FROM_IMAGE=... --build-arg SERVICE_PORT=... --build-arg SERVICE_VERSION=... "$@"`, дублируя вывод в `build-<дата>-<время>.log`. Дополнительные `--build-arg` передаются последними и имеют приоритет.
3. Базовый образ должен содержать: nginx с `ngx_http_js_module.so`, `envsubst`, `curl`, `unzip`, `tar`, `openssl`, `base64`, `find`, `realpath`, `date`, а также `/bin/sh` с поддержкой bash-расширений (`source`, массивы, `pipefail`, `((...))` в `weber.sh`). Установка `curl`, `unzip`, `ca-certificates` в `Dockerfile` закомментирована и возложена на базовый образ.
4. Контейнер рассчитан на запуск от непривилегированного пользователя (`-u 11111` в тестах): все записи идут в `/tmp`.
5. `TZ` задаёт часовой пояс; используется в `date -Iseconds` (логи), `date -R` (подпись S3), `date +%Y%m%d%H%M%S` (версии каталогов/файлов).

## 5. Функциональные требования

### 5.1 Запуск и инициализация (`entrypoint.sh`)

Последовательность:

1. `set -eu -o pipefail`; подключение `loglib.sh`; `NGINX_RUN_DEBUG=${NGINX_RUN_DEBUG:-}`, `WEBER_FEATURES=${WEBER_FEATURES:-"www"}`; лог `Start ...`.
2. `weber.sh init_exec "$WEBER_FEATURES"` — подключение `init.sh` всех выбранных фич в порядке их следования (фича `nginx` первой).
3. Извлечение списка переменных из шаблона: `weber.sh conf_print "$WEBER_FEATURES" | grep -oE '\$\{?[A-Z_0-9]+\}?' | sort -u | tr '\n' ' '`.
4. Формирование `/tmp/nginx/nginx.conf`: `weber.sh conf_print "$WEBER_FEATURES" | envsubst "$envsubst_vars" > /tmp/nginx/nginx.conf`. Подстановке подвергаются только переменные, обнаруженные в шаблоне.
5. При непустом `NGINX_RUN_DEBUG` выводятся: все `init.sh` с префиксом `[DEBUG] init.sh:`, список `envsubst_vars`, собранный `/tmp/nginx/nginx.conf` с нумерацией строк и **все** переменные окружения (`env | sort`).
6. Проверка `nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -t`. При ошибке: печать нумерованного конфига, сообщение `[ERROR] ... Invalid Nginx-config!`, `sleep 3600`, `exit 1` (окно для чтения логов).
7. `exec nginx -e "/dev/stdout" -c "/tmp/nginx/nginx.conf" -g 'daemon off;' "$@"` — nginx в foreground; дополнительные аргументы передаются nginx.

### 5.2 Сборка конфига (`weber.sh`)

Команды: `conf_print`, `init_exec`, `init_print`, при неизвестной команде `log_error` с подсказкой по синтаксису и `exit 1`.

Разбор фич (`parse_features`):

- Список фич формируется как `(nginx $*)`, т.е. базовая фича `nginx` всегда добавляется первой.
- Если имя не содержит `/`, оно преобразуется в `$APP_DIR/features/<имя>`; если содержит — используется как полный путь к каталогу с `*.conf`.
- Отсутствие любого каталога фичи считается фатальной ошибкой (`log_error`, `exit 1`).

Порядок вывода фрагментов (`conf_print`):

1. Открывающие секции в порядке `main`, `http`, `server`, `location`; внутри каждой секции — в порядке следования фич: `<фича>/<секция>.conf`.
2. Закрывающие секции в обратном порядке секций (`location`, `server`, `http`, `main`) и обратном порядке фич: `<фича>/<секция>-e.conf`.

Отсутствующие файлы пропускаются. `print_file` в режиме `NGINX_RUN_DEBUG` печатает маркер `#----- <путь>` и добавляет перевод строки, если в файле его нет.

Инициализация (`init_exec` / `init_print`): для каждой фичи по порядку ищется `<фича>/init.sh`; при `execute` файл подключается через `source` в процессе `weber.sh`, вызываемом из `entrypoint.sh` (поэтому `export` в `init.sh` влияет на окружение `entrypoint.sh` и дочерние процессы; неэкспортированные присваивания действуют только до конца выполнения `init.sh`). При `print` содержимое выводится в stdout.

### 5.3 Периодическое обновление (`interval_run.sh`)

Интерфейс: `interval_run.sh <интервал_в_минутах> <исполняемый_скрипт>`.

- Интервал проверяется на целое число: пустое значение или наличие нецифровых символов → `log_error "run_interval must be a positive integer"`; `0` → та же ошибка.
- Проверяется исполняемость скрипта (`[ -x ... ]`).
- В фоновой подоболочке `(...) &` выполняется бесконечный цикл: `sleep $((interval * 60))`, лог запуска, вызов скрипта; при ненулевом коде возврата в лог пишется `<скрипт> - failed`, цикл продолжается (работа nginx не прерывается).
- Первое выполнение скрипта делается **не** здесь, а синхронно в `init.sh` соответствующей фичи до генерации конфига и старта nginx.

### 5.4 Взаимодействие с S3 (`s3lib.sh`)

При подключении проверяется `S3_HOST` (пустое значение → `log_error` и `exit 1`).

Подпись запроса (`s3_req`):

- `resource="/${1}"`, при непустом `S3_BUCKET` — `"/${S3_BUCKET}${resource}"`; `method` по умолчанию `GET`.
- `date_time=$(date -R)`; подписываемая строка: `"$method\n\n${S3_CONTENT_TYPE}\n$date_time\n$resource"`.
- `signature = base64(openssl sha1 -hmac "${S3_SECRET_KEY}" -binary)` над подписываемой строкой.
- Заголовки: `Date`, `Content-Type: ${S3_CONTENT_TYPE}`, `Authorization: AWS ${S3_ACCESS_KEY}:$signature`.
- Вызов: `curl -k -s --connect-timeout "${S3_CONNECT_TIMEOUT}" --max-time "${S3_MAX_TIME}" -X "$method" "$url" ... "$@"`. Проверка TLS отключена (`-k`); `-f` передаётся вызывающими функциями.

Функции:

| Функция | Действие |
| --- | --- |
| `s3get <объект> [локальный_путь]` | Скачивание в файл (по умолчанию имя объекта), создаёт родительский каталог. |
| `s3unzip <объект> <каталог>` | Скачивание во временный файл `$каталог/$RANDOM$RANDOM.tmp`, `unzip -q -o` в каталог, удаление временного файла. |
| `s3untar <объект> <каталог>` | Потоковая передача `s3_req ... -f` в `tar -xz -C <каталог> -f -`. |
| `s3put <объект> <локальный_файл>` | Загрузка файла в S3 методом PUT (`--data-binary`). |
| `s3exp <объект> <каталог> [тип]` | Выбор способа обработки по `S3_WWW_UNPACK_TYPE` (по умолчанию `auto`). |

Логика `s3exp`:

- `auto`: `.zip` → `zip`; `.tar` / `.tar.gz` → `tar`; иначе → пустой тип (скачать файл как есть). Расширение `.tgz` в `auto` не распознаётся и должно задаваться явно.
- `""` → `s3get`; `zip` → `s3unzip`; `tar` / `tgz` / `tar.gz` → `s3untar`; любое другое значение → `log_error` (`invalid S3 unpack type`).

Все сообщения о назначении объекта и результате (`... - OK` / `... - ERROR!`) пишутся в лог.

### 5.5 Обновление статики (`s3www.sh`)

Переменные: `SERVICE_PATH` (по умолчанию `/`), `S3_WWW_UNPACK_TYPE` (по умолчанию `auto`), `S3_WWW_FILE` (обязательна для успешного обновления), `TIMECODE=$(date +%Y%m%d%H%M%S)`.

Алгоритм:

1. `target_link="/tmp/www"`, `new_dir="/tmp/www-$TIMECODE"`, `temp_link="$new_dir.link.tmp"`, `UPDATED=0`.
2. Регистрация `trap`: `EXIT` → `cleanup`, `HUP` → `exit 129`, `INT` → `exit 130`, `TERM` → `exit 143`. `cleanup` удаляет `temp_link`, а при `UPDATED=0` — и `new_dir`.
3. `content_path="$(realpath -m "${new_dir}${SERVICE_PATH}")"`; вызов `s3exp "${S3_WWW_FILE}" "${content_path}" "${S3_WWW_UNPACK_TYPE}"`.
4. `ln -sfnT "$new_dir" "$temp_link"`; если `/tmp/www` не является символической ссылкой — удаление (`rm -rf`); атомарная подмена: `mv -Tf "$temp_link" "$target_link"`; `UPDATED=1`.
5. Запись `TIMECODE` в `${content_path}/last_update.txt`.
6. Удаление устаревших версий: `find /tmp -maxdepth 1 -name 'www-*' ! -path "$(readlink /tmp/www)" -exec rm -rf {} +`.

При ошибке загрузки/распаковки скрипт завершается с ошибкой до подмены ссылки; старая версия контента остаётся доступной.

### 5.6 Обновление htpasswd (`s3htpasswd.sh`)

Переменные: `S3_HTPASSWD_FILE` (по умолчанию `htpasswd.txt`), `AUTH_BASIC_USER_FILE` (по умолчанию `/tmp/nginx/.htpasswd`).

Алгоритм аналогичен `s3www.sh`: `new_file="$target_link-$(date +%Y%m%d%H%M%S)"`, `s3get` скачивает объект в `new_file`, создаётся `temp_link="$new_file.link.tmp"`, при необходимости не-симлинковый `target_link` удаляется, выполняется `mv -Tf "$temp_link" "$target_link"`, затем удаляются устаревшие файлы по маске `<basename(target_link)>-*`, на которые не указывает ссылка. Трепы `EXIT/HUP/INT/TERM` и флаг `UPDATED` обеспечивают очистку при сбое.

Формат файла: строки `user:хэш-пароля` (формат `htpasswd`, поддерживаемый nginx; для генерации bcrypt-хэша предусмотрен `tools/htpasswd.html`).

### 5.7 Логирование (`loglib.sh`)

- `log_info <сообщение>`: `$(date -Iseconds) <сообщение>` в stdout.
- `log_error <сообщение>`: `$(date -Iseconds) [ERROR] <сообщение>` в stderr и `exit 1`.

## 6. Спецификация фич nginx

### 6.1 Общие правила

- `WEBER_FEATURES` — список имён фич через пробел; по умолчанию `www`. Фича `nginx` добавляется автоматически первой, указывать её необязательно.
- Каждая фича может определять: `init.sh`, `main.conf`, `http.conf`, `server.conf`, `location.conf`, а также закрывающие `*-e.conf`.
- Открывающие фрагменты всех фич одной секции собираются вместе, поэтому директивы внутри `location ${SERVICE_PATH}` складываются в порядке фич, а закрывающие (например, `location-e.conf` с `proxy_pass`) — в обратном порядке.

### 6.2 Фича `nginx` (базовая, всегда включена)

`init.sh`:

- Экспортирует `SERVICE_PATH` (`/`), `SERVICE_PORT` (`8080`), `NGINX_ERROR_LOG` (`/dev/stdout warn`), `NGINX_ACCESS_LOG` (`off`); `SERVICE_VERSION` по умолчанию `?.?.?`.
- Создаёт `/tmp/nginx/{client_body,proxy,fastcgi,uwsgi,scgi}` и `/tmp/nginx/www`.
- Генерирует `/tmp/nginx/www/welcome.html` с текстом `weber/${SERVICE_VERSION}`.
- Создаёт `/tmp/www` → `/tmp/nginx/www`.

Конфиг:

- `main.conf`: `load_module modules/ngx_http_js_module.so;`.
- `http.conf`: `pid /tmp/nginx/nginx.pid`, `error_log ${NGINX_ERROR_LOG}`, `worker_processes auto`, `events { worker_connections 1024; }`, `http {`, `js_path "/app/weber/njs/"`, `js_import favicon.js`, `include /app/nginx/conf/mime.types`, `default_type application/octet-stream`, `access_log ${NGINX_ACCESS_LOG}`, временные пути в `/tmp/nginx`, `sendfile on`, `tcp_nopush on`, `keepalive_timeout 65`, `server_tokens off`.
- `server.conf`: `listen ${SERVICE_PORT} default_server`, `location /errors/ { internal; }`, `/health`, `/status`, `= /favicon.ico`.
- `location.conf` / `location-e.conf`: открытие и закрытие `location ${SERVICE_PATH}`.
- `http-e.conf`, `server-e.conf`: закрытие `http` и `server`.
- `icon`: эталонный набор байт ICO-иконки (используется как источник для `njs/favicon.js`, в конфиг не включается).

### 6.3 Фича `www` (раздача статики)

`init.sh`: `S3_WWW_UPDATE_SCRIPT` по умолчанию `s3www.sh` (скрипт ищется в `$APP_DIR`), `S3_WWW_UPDATE_INTERVAL_MINUTES` по умолчанию пусто. При непустом интервале: синхронный запуск `"$APP_DIR/$S3_WWW_UPDATE_SCRIPT"`, затем фоновая задача `interval_run.sh`. При пустом интервале `/tmp/www` остаётся ссылкой на `welcome.html`. Замена `S3_WWW_UPDATE_SCRIPT` позволяет смонтировать собственный скрипт обновления.

Конфиг:

- `server.conf`: `root /tmp/www;`, `index index.html index.htm welcome.html;`.
- `location-e.conf`: заголовок `Content-Security-Policy` (`always`), `autoindex on`, `autoindex_exact_size off`, `autoindex_format html`, `absolute_redirect off`, `try_files $uri $uri/ =404`.

### 6.4 Фича `basic` (Basic-авторизация из S3)

`init.sh`: экспортирует `AUTH_BASIC_REALM_NAME` (`Restricted`), `AUTH_BASIC_USER_FILE` (`/tmp/nginx/.htpasswd`); `S3_HTPASSWD_FILE` (`htpasswd.txt`), `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES` (пусто). При непустом интервале: синхронный `$APP_DIR/s3htpasswd.sh` и фоновая задача `interval_run.sh`.

Конфиг (`location.conf`): `auth_basic "${AUTH_BASIC_REALM_NAME}"; auth_basic_user_file ${AUTH_BASIC_USER_FILE};`.

### 6.5 Фича `auth_request` (внешний сервис авторизации)

`init.sh` экспортирует:

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `AUTH_REQUEST_URL` | пусто | URL сервиса авторизации. |
| `AUTH_REQUEST_REALM_NAME` | `Restricted` | Realm в `WWW-Authenticate` для режима `basic`. |
| `AUTH_REQUEST_ERROR_MODE` | `skip` | Реакция на ошибки upstream: `skip`, `mask`, `basic`. |
| `AUTH_REQUEST_HEADER_URI` | `X-Original-URI` | Заголовок исходного URI. |
| `AUTH_REQUEST_HEADER_METHOD` | `X-Original-Method` | Заголовок исходного HTTP-метода. |
| `AUTH_REQUEST_HEADER_SESSION` | `X-Original-Session` | Заголовок значения cookie `SESSION`. |

Формирование `AUTH_REQUEST_ERROR_PAGE`:

| Режим | Значение | Поведение |
| --- | --- | --- |
| `skip` | `""` | Коды ошибок upstream отдаются клиенту как есть (например, 403/500). |
| `mask` | `error_page 400 403 404 500 502 503 504 = @return_401;` | Ошибки маскируются в `401` без `WWW-Authenticate`. |
| `basic` | `error_page 400 403 404 500 502 503 504 = @auth_basic_realm;` | Ошибки маскируются в `401` с `WWW-Authenticate: Basic realm="${AUTH_REQUEST_REALM_NAME}"`. |

Конфиг:

- `location.conf`: сохраняет `set $origin_uri $uri; set $origin_method $request_method; set $origin_session $cookie_session;`, вызывает `auth_request /auth_request_location;`, включает `proxy_intercept_errors on;` и подставляет `${AUTH_REQUEST_ERROR_PAGE}`.
- `server.conf`:
  - `location = /auth_request_location` (`internal`, `proxy_pass_request_body off`, `proxy_set_header Content-Length ''`), передаёт три настраиваемых заголовка и `proxy_pass ${AUTH_REQUEST_URL};`, `proxy_intercept_errors on;`.
  - `location @return_401 { return 401; }`.
  - `location @auth_basic_realm { add_header WWW-Authenticate 'Basic realm="${AUTH_REQUEST_REALM_NAME}"' always; return 401; }`.

Успешный ответ upstream (2xx) разрешает доступ к `location ${SERVICE_PATH}`.

### 6.6 Фича `single` (встроенная Basic-заглушка)

`init.sh` экспортирует `AUTH_SINGLE_USER` и `AUTH_SINGLE_PASS` (по умолчанию пусто).

Конфиг:

- `main.conf`: `env AUTH_SINGLE_USER; env AUTH_SINGLE_PASS;` (переменные окружения доступны njs).
- `http.conf`: `js_import single from single.js;`.
- `location.conf`: `auth_request /single_location;`.
- `server.conf`: `location /single_location { internal; js_content single.single_only; }`.

`njs/single.js`: при загрузке модуля читает `AUTH_SINGLE_USER` (`.trim().toLowerCase()`) и `AUTH_SINGLE_PASS`; из заголовка `Authorization` извлекает `Basic <base64>`, декодирует `atob`, разбивает по первому `:`; при отсутствии заголовка/префикса выставляет `WWW-Authenticate: Basic realm="Restricted Area"` и возвращает `401 Unauthorized\n`; доступ разрешён (`200 OK\n`), если логин (trim + lowercase) совпадает с `SINGLE_USER`, пароль совпадает с `SINGLE_PASS` и `SINGLE_PASS` непуст; иначе `401`.

### 6.7 Фича `cycle` (тестовая заглушка 200/401)

`init.sh` экспортирует `CYCLE_PHASE_SECONDS` (по умолчанию `30`).

Конфиг:

- `main.conf`: `env CYCLE_PHASE_SECONDS;`.
- `http.conf`: `js_import cycle from cycle.js;`, `js_set $cycle_status cycle.cycle_status;`, `log_format cycle` с полями `[$time_iso8601]`, `$status`, `"$request"`, `$body_bytes_sent`, `"$http_referer"`, `"$http_x_forwarded_for"`, `cycle=$cycle_status`, `$remote_user@$remote_addr`, `"$http_authorization"`.
- `location.conf`: `auth_request /cycle;`.
- `server.conf`: `location /cycle { js_content cycle.cycle; }`.

`njs/cycle.js`: `PHASE = Number(process.env.CYCLE_PHASE_SECONDS || 0)`; `cycle_status` вычисляет `(Math.floor(Date.now()/1000 + PHASE) % 120) < 60 ? 200 : 401`, т.е. чередование 200/401 каждые 60 секунд с периодом 120 секунд. Формат лога `cycle` используется при `NGINX_ACCESS_LOG="/dev/stdout cycle"` и требует включения фичи `cycle`, иначе `nginx -t` завершится ошибкой.

### 6.8 Фича `proxy` (проксирование)

`init.sh` экспортирует `PROXY_UPSTREAM_URL` (по умолчанию `http://127.0.0.1:${SERVICE_PORT}/favicon.ico`; `SERVICE_PORT` уже задан `init.sh` фичи `nginx`).

`location-e.conf`: `proxy_pass ${PROXY_UPSTREAM_URL};`, `proxy_http_version 1.1;`, `proxy_set_header Host $host;`, `proxy_set_header X-Real-IP $remote_addr;`, `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;`, `proxy_set_header X-Forwarded-Proto $scheme;`. При включении `proxy` в `location ${SERVICE_PATH}` запросы проксируются вместо раздачи статики (директивы `www` могут присутствовать, но `proxy_pass` в закрывающем фрагменте определяет обработку запроса).

### 6.9 njs-модули

| Файл | Экспорт | Описание |
| --- | --- | --- |
| `favicon.js` | `favicon` | Отдаёт встроенную ICO-иконку (`Content-Type: image/x-icon`, `Cache-Control: public, max-age=31536000`, код 200). Декларируется `js_import favicon.js;` в базовой фиче. |
| `single.js` | `single_only` | Проверка Basic-учётных данных из env (см. 6.6). |
| `cycle.js` | `cycle_status`, `cycle` | Чередование 200/401 и расчёт состояния для `$cycle_status` (см. 6.7). |

## 7. Эндпоинты и правила доступа

| Эндпоинт | Источник | Поведение |
| --- | --- | --- |
| `GET /health` | `features/nginx/server.conf` | `200 'OK'`, `default_type plain/text`, `expires 0`, `access_log off` — проверка готовности контейнера. |
| `/status` | `features/nginx/server.conf` | `stub_status on`; `allow 127.0.0.1;`, подставляется `${NGINX_STATUS_ALLOW}`, `deny all;`. |
| `= /favicon.ico` | `features/nginx/server.conf` | `js_content favicon.favicon`, `access_log off`. |
| `/errors/` | `features/nginx/server.conf` | `internal` (внутренний location). |
| `location ${SERVICE_PATH}` | `features/nginx/location.conf` | Основной контент/прокси; auth-директивы и `try_files`/`proxy_pass` добавляются фичами. |
| `= /auth_request_location` | `features/auth_request/server.conf` | `internal`, subrequest к `AUTH_REQUEST_URL`. |
| `@return_401`, `@auth_basic_realm` | `features/auth_request/server.conf` | Внутренние именованные location для режимов `mask` и `basic`. |
| `/single_location` | `features/single/server.conf` | `internal`, subrequest к `single.single_only`. |
| `/cycle` | `features/cycle/server.conf` | `js_content cycle.cycle`, subrequest для фичи `cycle`. |

## 8. Переменные окружения

Значения «по умолчанию» приведены по фактическому коду (при подключении соответствующих `init.sh` / скриптов).

| Переменная | По умолчанию | Описание |
| --- | --- | --- |
| `WEBER_FEATURES` | `www` | Список фич через пробел; `nginx` добавляется всегда первой. |
| `SERVICE_VERSION` | `?.?.?` | Версия образа из `Dockerfile`, выводится в `welcome.html`. |
| `S3_PROTOCOL` | `https` | Протокол S3 (`http`/`https`). |
| `S3_HOST` | — | Хост S3; обязательна при использовании S3-скриптов. |
| `S3_PORT` | `443` | Порт S3. |
| `S3_BUCKET` | пусто | Имя бакета; добавляется в начало resource при непустом значении. |
| `S3_WWW_FILE` | — | Имя объекта контента в S3. |
| `S3_ACCESS_KEY` | пусто | Access key для подписи V2. |
| `S3_SECRET_KEY` | пусто | Secret key для HMAC-SHA1 подписи V2. |
| `S3_CONTENT_TYPE` | `application/octet-stream` | Заголовок `Content-Type` и часть подписи. |
| `S3_CONNECT_TIMEOUT` | `30` | Таймаут соединения curl, сек. |
| `S3_MAX_TIME` | `300` | Максимальное время запроса curl, сек. |
| `S3_WWW_UNPACK_TYPE` | `auto` | `auto`, `zip`, `tar`, `tgz`, `tar.gz` или `""` (без распаковки). |
| `S3_WWW_UPDATE_SCRIPT` | `s3www.sh` | Имя скрипта обновления в `/app/weber` (фича `www`). |
| `S3_WWW_UPDATE_INTERVAL_MINUTES` | пусто | Интервал обновления контента, мин (целое > 0); пустое значение отключает обновление. |
| `S3_HTPASSWD_FILE` | `htpasswd.txt` | Объект S3 с файлом Basic-пользователей. |
| `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES` | пусто | Интервал обновления htpasswd, мин (целое > 0); пустое значение отключает обновление. |
| `SERVICE_PATH` | `/` | Префикс `location` и путь внутри `/tmp/www-<TIMECODE>`; должен начинаться с `/`. |
| `SERVICE_PORT` | `8080` | Порт `listen` nginx (также `ARG`/`ENV` из сборки). |
| `AUTH_BASIC_REALM_NAME` | `Restricted` | Realm для фичи `basic`. |
| `AUTH_BASIC_USER_FILE` | `/tmp/nginx/.htpasswd` | Путь к файлу пользователей (фича `basic` / `s3htpasswd.sh`). |
| `AUTH_REQUEST_URL` | пусто | URL внешнего сервиса авторизации (фича `auth_request`). |
| `AUTH_REQUEST_REALM_NAME` | `Restricted` | Realm в `WWW-Authenticate` при `AUTH_REQUEST_ERROR_MODE=basic`. |
| `AUTH_REQUEST_ERROR_MODE` | `skip` | Обработка ошибок upstream: `skip`, `mask`, `basic`. |
| `AUTH_REQUEST_HEADER_URI` | `X-Original-URI` | Заголовок исходного URI. |
| `AUTH_REQUEST_HEADER_METHOD` | `X-Original-Method` | Заголовок исходного метода. |
| `AUTH_REQUEST_HEADER_SESSION` | `X-Original-Session` | Заголовок cookie `SESSION`. |
| `AUTH_SINGLE_USER` | пусто | Логин заглушки `single` (сравнение без учёта регистра). |
| `AUTH_SINGLE_PASS` | пусто | Пароль заглушки `single` (должен быть непустым). |
| `CYCLE_PHASE_SECONDS` | `30` | Сдвиг фазы заглушки `cycle`, сек. |
| `PROXY_UPSTREAM_URL` | `http://127.0.0.1:${SERVICE_PORT}/favicon.ico` | URL upstream для фичи `proxy`. |
| `NGINX_ACCESS_LOG` | `off` | Директива `access_log` (например, `/dev/stdout` или `/dev/stdout cycle`). |
| `NGINX_ERROR_LOG` | `/dev/stdout warn` | Директива `error_log`. |
| `NGINX_STATUS_ALLOW` | пусто | Дополнительные `allow`-директивы для `/status`. |
| `NGINX_RUN_DEBUG` | пусто | Любое непустое значение включает отладочный вывод всех `init.sh`, `envsubst_vars`, конфига и всех env. |
| `TZ` | — | Часовой пояс для дат логов, подписи S3 и имён версий. |

Переменные `docker`, `test_port`, `test_host` из `project.properties` используются только при сборке/тестировании и в контейнер не передаются.

## 9. Требования к безопасности

1. `server_tokens off` — скрытие версии nginx (`features/nginx/http.conf`).
2. `Content-Security-Policy` в фиче `www` с `always`: `default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'`.
3. `/status` (`stub_status`) доступен только с `127.0.0.1` и сетей из `NGINX_STATUS_ALLOW`; `/errors/`, `/auth_request_location`, `/single_location` объявлены `internal`.
4. `/health` и `/favicon.ico` не пишутся в access-лог (`access_log off`).
5. Запуск от непривилегированного пользователя; запись только в `/tmp`.
6. `curl -k` отключает проверку TLS-сертификата S3 — для продакшена требуется доверенный сертификат либо явное принятие риска.
7. `NGINX_RUN_DEBUG=1` печатает **все** переменные окружения, включая `S3_ACCESS_KEY` и `S3_SECRET_KEY`; использовать только в отладочных средах.
8. Авторизация реализуется одной из фич (`basic`, `auth_request`, `single`, `cycle`); при комбинировании нескольких auth-фич их директивы складываются в одном `location`, и порядок зависит от порядка фич в `WEBER_FEATURES`.
9. Атомарная подмена ссылок и `trap cleanup` гарантируют, что при сбое загрузки новая (неполная) версия не станет активной.

## 10. Сценарии верификации

Все сценарии запускают контейнер `$BUILD_IMAGE` на `$test_port` (из `project.properties`), ожидают `200` от `/health` до 10 секунд и проверяют ответы `curl`. Для сценариев с S3 предварительно запускается `./tools/s3stub/run.sh` (`http://$test_host:8888/bucket1/...`).

| Скрипт | Фичи и проверка |
| --- | --- |
| `test_www_default.sh` | Фичи по умолчанию (`www`), `-u 11111`: без S3 и интервалов отдаётся `Welcome`. |
| `test_www_simple.sh` | `www`, `S3_WWW_UPDATE_INTERVAL_MINUTES=5`, `S3_WWW_FILE=dbt_docs.zip`, `-u 0`: раздача скачанной статики. |
| `test_www_update.sh` | Аналогично `test_www_simple.sh` с проверкой обновления по интервалу. |
| `test_www_with_s3_update.sh` | `SERVICE_PATH=/dbt_docs/ift`, `SERVICE_PORT=8181`, `-u 11111`: доступность `/health` и `/dbt_docs/ift/`. |
| `test_www_basic.sh` | `www basic`, `S3_HTPASSWD_FILE=htpasswd.txt`, `S3_HTPASSWD_UPDATE_INTERVAL_MINUTES=3`: `401` без учётных данных, `200` для `admin:admin` и `user2:user2`. |
| `test_www_single.sh` | `www single`, `AUTH_SINGLE_USER=admin`, `AUTH_SINGLE_PASS=admin`: `401` без авторизации, `200` с `-u admin:admin`. |
| `test_www_auth_request.sh` | `www auth_request` с рабочим `AUTH_REQUEST_URL=http://host.docker.internal:8888/`: `403` вне `SERVICE_PATH`, `200` внутри. |
| `test_www_auth_request_fail_skip.sh` | `AUTH_REQUEST_URL` на несуществующий путь, режим `skip` (по умолчанию): ошибка upstream передаётся как есть (`500` для `/dbt_docs/ift/`, `403` для `/dbt_docs/`). |
| `test_www_auth_request_fail_mask.sh` | То же, `AUTH_REQUEST_ERROR_MODE=mask`: `401` для `/dbt_docs/ift/`, `403` для `/dbt_docs/`. |
| `test_www_auth_request_fail_basic.sh` | То же, `AUTH_REQUEST_ERROR_MODE=basic`: `401` с заголовком `WWW-Authenticate` для `/dbt_docs/ift/`, `403` для `/dbt_docs/`. |
| `test_proxy_single.sh` | `proxy single`, `PROXY_UPSTREAM_URL=http://host.docker.internal:8888/`, `SERVICE_PATH=/dbt_docs/ift`: `401` без авторизации, `200` с `-u admin:admin`. |

Критерии приёмки: сборка `./build.sh` без ошибок; для каждого сценария `/health` возвращает `200`; проверки `curl` завершаются с `OK`; при невалидном конфиге контейнер печатает конфиг и завершается с кодом 1 не ранее чем через час; при сбое S3-обновления предыдущая версия контента продолжает раздаваться.

## 11. Ограничения и особенности реализации

1. `S3_WWW_UNPACK_TYPE=auto` определяет `.zip`, `.tar`, `.tar.gz`; `.tgz` требует явного указания `tgz`.
2. `cycle.js`: функция `cycle(r)` вызывает `status(r)`, тогда как объявлена `cycle_status(r)`; для расчёта состояния используется `cycle_status` через `js_set $cycle_status`. При обращении к `location /cycle` (в том числе через `auth_request /cycle`) текущая реализация приведёт к ошибке njs — для полной работоспособности фичи требуется исправить вызов на `cycle_status(r)`.
3. `error_page` в `auth_request` перехватывает коды `400 403 404 500 502 503 504`; код `401` от upstream-сервиса авторизации в этом списке отсутствует и обрабатывается стандартным механизмом `auth_request` (как отказ в доступе).
4. `NGINX_RUN_DEBUG` выводит секреты в логи; в `README.md` и `CHANGELOG.md` встречаются устаревшие примеры с версией `1.1.1` — актуальная версия определена в `project.properties` как `1.2.0`. Описание `auth_request` в `README.md` не отражает режимы `AUTH_REQUEST_ERROR_MODE` (`skip`/`mask`/`basic`) и `AUTH_REQUEST_REALM_NAME`, реализованные в коде.
5. Скрипты используют bash-расширения при `#!/bin/sh` и запуске через `sh`; базовый образ должен обеспечивать совместимый интерпретатор.
6. В `s3www.sh` и `s3htpasswd.sh` имя версии основано на секундах (`%Y%m%d%H%M%S`): повторное обновление в течение одной секунды приведёт к совпадению имён каталога/файла.
7. Файл `last_update.txt` записывается в `${content_path}` (т.е. в подкаталог `SERVICE_PATH` внутри `/tmp/www-<TIMECODE>`), а не в корень `/tmp/www`, если `SERVICE_PATH` не `/`.
