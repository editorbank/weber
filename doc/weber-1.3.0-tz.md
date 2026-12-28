# Техническое задание: weber v1.3.0 (доработка фичи `auth_request` для интеграции с SeMa и Author)

| Поле | Значение |
| --- | --- |
| Наименование | weber — образ nginx для публикации статики из S3 с авторизацией запросов |
| Текущая версия | 1.2.0 (контрольная точка `8f844b9`) |
| Целевая версия | 1.3.0 (`SERVICE_VERSION` в `project.properties`) |
| Базовый образ | `docker.io/editorbank/nginx-njs:2.1.0` — без изменений |
| Тип документа | ТЗ на доработку (изменения относительно v1.2.0) |

## 1. Предпосылки

Фича `auth_request` в v1.2.0 в реальных сценариях не использовалась: подзапрос не получал учётных данных клиента, имя куки зашито (`$cookie_session`), `Set-Cookie` и заголовки ответа auth-сервиса терялись. Фича изначально предназначалась для связки с SeMa (ТЗ 1.0) и Author (ТЗ 1.16), поэтому **обратная совместимость её настроек не требуется** — дефолты и контракты фичи переопределяются под связку.

Принятые архитектурные решения (снижают объём доработок внешних сервисов до нуля):

1. **verify, create и forget вызываются из weber напрямую в SeMa** — с её значениями по умолчанию: кука `X-Session`, заголовки `X-User`, `X-Meta`, API-ключ `X-Api-Key`, путь `/verify`. В SeMa меняется только конфигурация (`SEMA_API_KEY`), кода — никаких.
2. **Проверка учётных данных выполняется существующим эндпоинтом Author `/basic`** (bind в AD + проверка групп) без изменений в Author. Проверка полномочий происходит на входе (при логине); на каждый запрос контролируется только валидность сессии. Если позже потребуется по-запросная авторизация через Author, `SEMA_VERIFY_URL` можно направить на будущий эндпоинт Author — контракт фичи это допускает.
3. **Оркестрацию логина/логаута выполняет weber** (njs-модуль): без этого create вызывать некому, а расширение Author — единственная альтернатива, которая исключается требованиями документа.

```mermaid
flowchart TD
    B["Браузер"] -->|"GET /docs/ без куки"| W["weber"]
    W -->|"redirect"| L["GET /login: форма (weber)"]
    L -->|"POST user+password"| W
    W -->|"subrequest Basic"| AU["Author /basic: AD bind"]
    W -->|"GET /create: X-User, X-Api-Key"| S["SeMa"]
    S -->|"Set-Cookie X-Session"| W
    W -->|"302 + Set-Cookie"| B
    B -->|"GET /docs/, cookie X-Session"| W
    W -->|"GET /verify: Cookie, X-Api-Key"| S
    S -->|"200: Set-Cookie (продление), X-User"| W
    W -->|"200 + Set-Cookie + X-Remote-User upstream"| B
```

## 2. Перечень изменений

| № | Изменение | Приоритет | Раздел |
| --- | --- | --- | --- |
| 1 | Переработка фичи `auth_request`: прямое обращение к SeMa verify, relay `Set-Cookie`, захват `X-User` | P1 | 4.1 |
| 2 | Новая фича `login`: форма входа, оркестрация Author → SeMa create, logout | P1 | 4.2 |
| 3 | Проброс subject в upstream фичи `proxy` (`X-Remote-User`) | P1 | 4.3 |
| 4 | njs-модуль `sema.js`: API-ключ через `js_set` (вне файла конфига) | P1 | 4.4 |
| 5 | Исправление `njs/cycle.js`: вызов несуществующей функции `cycle(r)` | P2 | 4.5 |
| 6 | Актуализация `README.md`, `CHANGELOG.md`, `project.properties` | P2 | 4.6 |

За рамками v1.3.0: кодирование `return`-параметра при redirect, фича `sema` для проксирования API SeMa рядом со статикой, кэширование вердикта в weber (решается конфигурацией SeMa или будущим Author /session).

## 3. Переменные окружения

Фича `auth_request` включается в `WEBER_FEATURES`; при её включении переменные `SEMA_VERIFY_URL` и `SEMA_API_KEY` обязательны: пустое значение — `log_error` и завершение контейнера.

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `SEMA_VERIFY_URL` | пусто (обязательна) | URL эндпоинта verify SeMa, например `http://sema:8080/verify` |
| `SEMA_CREATE_URL` | пусто (обязательна при фиче `login`) | URL `/create` SeMa |
| `SEMA_FORGET_URL` | пусто (обязательна при фиче `login`) | URL `/forget` SeMa |
| `SEMA_API_KEY` | пусто (обязательна) | Значение API-ключа SeMa; в конфигурационный файл не попадает (п. 4.4) |
| `SEMA_API_KEY_NAME` | `X-Api-Key` | Имя заголовка ключа — совпадает с `SEMA_API_KEY_NAME` SeMa |
| `SEMA_COOKIE_NAME` | `X-Session` | Имя куки сессии — совпадает с `SEMA_SID_NAME` SeMa |
| `SEMA_USER_HEADER` | `X-User` | Имя заголовка subject в ответе verify/create — совпадает с `SEMA_SUBJECT_NAME` SeMa |
| `AUTH_REQUEST_ERROR_MODE` | `redirect` | `redirect`, `basic`, `mask`, `skip` |
| `LOGIN_PATH` | `/login` | Путь формы входа (фича `login`); при `redirect` обязана быть включена |
| `LOGOUT_PATH` | `/logout` | Путь выхода (фича `login`) |
| `LOGIN_AUTHOR_URL` | пусто (обязательна при фиче `login`) | Базовый URL Author, например `http://author:8080` |
| `LOGIN_AUTHOR_PATH` | `/basic` | Путь Basic-эндпоинта Author |
| `LOGIN_FIELD` | `user` | Имя поля формы логина |
| `PASSWORD_FIELD` | `password` | Имя поля формы пароля |
| `PROXY_USER_HEADER` | `X-Remote-User` | Заголовок upstream со значением subject |

Удалены из фичи v1.2.0 как неактуальные для связки: `AUTH_REQUEST_REALM_NAME` (сохраняется только для режима `basic`, см. 4.1), `AUTH_REQUEST_HEADER_URI`/`_METHOD`/`_SESSION`, `AUTH_REQUEST_HEADER_AUTH` по умолчанию пуст. Переменные не-ASCII значений заголовков повторяют ограничение SeMa (раздел 11 её ТЗ): ответственность за допустимость на инициаторе.

## 4. Спецификация изменений

### 4.1 Фича `auth_request` (переработка)

**Подзапрос verify.** В `server.conf` новый внутренний location:

```nginx
location = /sema_verify {
    internal;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Cookie $http_cookie;
    proxy_set_header ${SEMA_API_KEY_NAME} $sema_api_key;
    proxy_pass ${SEMA_VERIFY_URL};
}
```

Пересылка всего заголовка `Cookie` позволяет SeMa работать со своими значениями по умолчанию (`SEMA_VERIFY_INPUT=cookie`, `SEMA_SID_NAME=X-Session`): разбор куки остаётся на стороне SeMa, в weber не требуется ни `set $origin_session`, ни парсинга. В основном location вместо директив v1.2.0:

```nginx
auth_request /sema_verify;
auth_request_set $sema_renew_cookie $upstream_http_set_cookie;
auth_request_set $auth_user $upstream_http_${SEMA_USER_HEADER};
add_header Set-Cookie $sema_renew_cookie always;
```

Имя переменной `$upstream_http_${SEMA_USER_HEADER}` формируется в `init.sh` преобразованием значения: нижний регистр, `-` → `_` (например, `X-User` → `x_user`). Значения с иными символами — `log_error` при инициализации. `add_header` с пустым значением переменной заголовок не выводит — relay происходит только когда SeMa обновила или сбросила куку, в том числе на ответе `401` по сессии (сброс куки SeMa доходит до браузера).

**Режимы ошибок.** Значение `AUTH_REQUEST_ERROR_MODE` по умолчанию `redirect`; обработка `401` от SeMa, как и в v1.2.0 (п. 11.3 её ТЗ), выполняется штатным механизмом `auth_request` — режимы применяются к кодам `400 403 404 500 502 503 504`:

- `redirect` — `error_page ... = @redirect_login;` и `location @redirect_login { return 302 "${LOGIN_PATH}?return=$request_uri"; }`. Требует фичу `login`; её отсутствие при этом режиме — `log_error` при инициализации.
- `basic` — `@auth_basic_realm` с `WWW-Authenticate: Basic realm="${AUTH_REQUEST_REALM_NAME}"` (переменная сохраняется, по умолчанию `Restricted`).
- `mask` — `@return_401` без заголовка.
- `skip` — коды отдаются клиенту как есть.

**Удаление заголовков `X-Original-*`.** Директивы `set $origin_*` и их передача в подзапрос удаляются: при работе с SeMa напрямую они не нужны. Для не-SeMa сценария адресатов (`SEMA_VERIFY_URL` на будущий Author /session) достаточно пересылаемого `Cookie` и опционального `AUTH_REQUEST_HEADER_AUTH` (см. ниже).

**Опциональный проброс `Authorization`.** Переменная `AUTH_REQUEST_HEADER_AUTH` сохраняется с пустым значением по умолчанию: непустое — в `/sema_verify` добавляется `proxy_set_header ${AUTH_REQUEST_HEADER_AUTH} $http_authorization;` (для сценария, когда verify выполняет сервис, проверяющий учётные данные по каждому запросу).

### 4.2 Новая фича `login`

Реализация — njs-модуль `njs/login.js` + фрагменты конфига; оркестрация выполняется подзапросами `r.subrequest` к внутренним проксирующим location.

**Конфиг** (`server.conf` фичи `login`):

```nginx
location = /auth_author {
    internal;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Authorization $auth_authorization;
    proxy_pass ${LOGIN_AUTHOR_URL}${LOGIN_AUTHOR_PATH};
}
location = /sema_create {
    internal;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Cookie $http_cookie;
    proxy_set_header ${SEMA_API_KEY_NAME} $sema_api_key;
    proxy_pass ${SEMA_CREATE_URL};
}
location = /sema_forget {
    internal;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Cookie $http_cookie;
    proxy_set_header ${SEMA_API_KEY_NAME} $sema_api_key;
    proxy_pass ${SEMA_FORGET_URL};
}
location = ${LOGIN_PATH} { js_content login.login; }
location = ${LOGOUT_PATH} { js_content login.logout; }
```

`http.conf` фичи: `js_import login from login.js;`, `js_set $sema_api_key sema.api_key;` (п. 4.4), `js_set $auth_authorization login.auth_authorization;` — переменная для значения `Authorization`, формируемого njs из полей формы.

**Обработчик `login.login`:**

- `GET` — отдаёт HTML-форму (код `200`): поля `LOGIN_FIELD`/`PASSWORD_FIELD`, скрытое поле `return` из query-параметра; стили инлайн (совместимо с CSP фичи `www`: `style-src 'unsafe-inline'`). Значение `return` не валидируется как URL: форма отправляет его как значение поля, njs проверяет, что значение начинается с `/` (защита от open redirect), иначе — `/`.
- `POST` — тело `application/x-www-form-urlencoded`; извлекаются поля; пустые → повтор формы с кодом `401`. Далее:
  1. `r.subrequest('/auth_author', { method: 'GET', headers: { Authorization: 'Basic ' + base64(login + ':' + password) } })`. Пароль нигде не логируется и не сохраняется.
  2. Код `200` → `r.subrequest('/sema_create', { method: 'GET', headers: { [SEMA_USER_HEADER]: login } })`. Логин передаётся как введён (нормализация `CORP\vasya`/`@domain` выполняется на стороне Author по его ТЗ, п. 5).
  3. Код `200` → `r.headersOut['Set-Cookie']` заполняется значением из ответа create (`resp.headersOut['Set-Cookie']`); ответ `302` с `Location: <return|/>`. Код create, отличный от `200` (например, `500` SeMa) → `503` без куки.
  4. Код Author, отличный от `200` → повтор формы с кодом `401` (без указания причины — неверные данные или блокировка).

**Обработчик `login.logout`:** подзапрос `/sema_forget` (`GET`, SeMa по умолчанию `SEMA_FORGET_INPUT=cookie` разбирает куку из пересланного `Cookie`); ответ `302` на `${LOGIN_PATH}` с relay `Set-Cookie` из ответа forget (сброс куки SeMa — формат с `Max-Age=0`). forget идемпотентен (`204` в том числе без куки) — выход работает всегда.

Взаимодействие с фичей `www`: `location /login`, `/logout`, `/auth_author`, `/sema_create`, `/sema_forget` — точные (`location =`), приоритетнее префиксного `location ${SERVICE_PATH}` фичи `nginx`. Включение `login` совместно с `auth_request` — рекомендуемая конфигурация; `login` без `auth_request` допустим (страница доступна, сессия не проверяется).

### 4.3 Фича `proxy`

В `location-e.conf` добавляется `proxy_set_header ${PROXY_USER_HEADER} $auth_user;` — значение `$auth_user` заполняется `auth_request_set` из заголовка `${SEMA_USER_HEADER}` ответа verify. При пустом значении заголовок не добавляется. При выключенной фиче `auth_request` директива не выводится (пустое `$auth_user` в такой конфигурации привело бы к удалению заголовка из upstream-запроса — поведение безвредно, но конструктивно чище не выводить).

### 4.4 njs-модуль `sema.js`

Функция `api_key(r)` возвращает `process.env.SEMA_API_KEY || ''`. Модуль объявляется `js_import sema from sema.js;` и `js_set $sema_api_key sema.api_key;` в `http.conf`. Цель — значение ключа живёт в переменной окружения процесса nginx, а не в сгенерированном `/tmp/nginx/nginx.conf`: файл конфига не содержит секрета и не попадает в отладочный вывод `NGINX_RUN_DEBUG` и в печать конфига при ошибке `nginx -t`. Проверка непустого `SEMA_API_KEY` — в `init.sh` (fail fast, до старта).

### 4.5 Фича `cycle` (исправление)

В `njs/cycle.js` вызов несуществующей `status(r)` заменён на `cycle_status(r)`. Дефект устраняет ошибку njs при обращении к `location /cycle`. Остальное без изменений.

### 4.6 Документация

`README.md`: новые переменные (раздел 3), схема связки (раздел 1), минимальная конфигурация SeMa (`SEMA_API_KEY`; остальное — дефолты) и Author (без изменений). `CHANGELOG.md`: запись 1.3.0; удалить примеры с версией `1.1.1`. `project.properties`: `SERVICE_VERSION="1.3.0"`.

## 5. Совместимость

Фича `auth_request` ранее не эксплуатировалась; несовместимые изменения её контракта допустимы и фиксируются в `CHANGELOG.md`. Остальные фичи (`www`, `basic`, `single`, `cycle`, `proxy`) без изменений поведения, кроме п. 4.3. Базовая механика (сборка конфига, атомарная подмена, S3-скрипты) не меняется.

## 6. Сценарии верификации

Все сценарии запускают контейнер `$BUILD_IMAGE:1.3.0` на `$test_port`, ожидают `200` от `/health` до 10 секунд. Для сценариев с SeMa и Author запускаются заглушки: `./tools/authstub/run.sh` на `test_host:8899` (имитация `/basic` Author: `200` при верных учётных данных из `AUTHSTUB_USER`/`AUTHSTUB_PASS`, иначе `401`) и `./tools/semastub/run.sh` на `test_host:8898` (имитация verify/create/forget SeMa: та же кука и форматы `Set-Cookie`/`X-User`).

| Скрипт | Фичи и проверка |
| --- | --- |
| `test_auth_request_verify.sh` | `www auth_request`: кука `X-Session` → `200`; без куки → `302` на `/login?return=...`; недействительная кука → `302`, у заглушки зафиксирован заголовок `Cookie` и `X-Api-Key` |
| `test_auth_request_renew.sh` | Логика relay `Set-Cookie`: ответ статики содержит `Set-Cookie` от verify (продление), ответ `401`/`302` при протухшей сессии содержит сброс куки |
| `test_auth_request_user.sh` | `auth_request proxy` (в этом порядке): upstream-заглушка получила заголовок `X-Remote-User` со значением из `X-User` ответа verify |
| `test_login_flow.sh` | `www login auth_request`: `GET /login` → форма; `POST` верных данных → `302` + `Set-Cookie` (create заглушки); `POST` неверных → `401`; `return` со значением вне `/` → `302` на `/` |
| `test_logout.sh` | `GET /logout` → `302` на `/login`, сброс куки, forget заглушки вызван |
| `test_sema_api_key_not_in_config.sh` | `NGINX_RUN_DEBUG=1`: вывод не содержит значения `SEMA_API_KEY`; конфиг не содержит ключа |
| `test_cycle.sh` | `www cycle`, `NGINX_ACCESS_LOG="/dev/stdout cycle"`: `200`/`401` чередуются с периодом 120 с; в error_log нет ошибок njs |
| Регресс | Все 11 сценариев v1.2.0 повторяются без изменений (кроме затронутых `auth_request`) |

Критерии приёмки: сборка `./build.sh` без ошибок; все сценарии — `OK`; пустые `SEMA_VERIFY_URL`/`SEMA_API_KEY` при включённой `auth_request`, пустой `SEMA_CREATE_URL` при включённой `login`, режим `redirect` без фичи `login`, недопустимый символ в `SEMA_USER_HEADER` — контейнер печатает сообщение и завершается с кодом 1 не ранее чем через час.

## 7. Безопасность

1. API-ключ SeMa не попадает в файлы конфигурации и отладочный вывод (п. 4.4); значение в переменной окружения процесса — риск из п. 9.7 ТЗ v1.2.0 (вывод `env` при `NGINX_RUN_DEBUG`) сохраняется, ограничение использования — отладочные среды.
2. Пароль пользователя обрабатывается только в памяти обработчика njs, не логируется, не сохраняется, не передаётся в SeMa.
3. Учётные данные клиента передаются в Author только по кластерной сети; `LOGIN_AUTHOR_URL` не должен указывать на внешние адреса.
4. Open redirect при `return` предотвращается проверкой префикса `/` (п. 4.2).
5. Кука сессии `X-Session` — host-only (SeMa не задаёт `Domain`), `HttpOnly`; при публикации weber за TLS-прокси на стороне SeMa задаётся `SEMA_COOKIE_SECURE=true`.
6. Требования v1.2.0 (п. 9), кроме переписанных в настоящем документе, сохраняются.

## 8. Ограничения и отступления

1. Nginx объединяет несколько заголовков `Set-Cookie` upstream в одну переменную через `, `; relay корректен, пока auth-сервис отдаёт не более одной куки на ответ. Для SeMa это соблюдено (одна кука), требование фиксируется в её документации.
2. Проверка полномочий выполняется при логине (группы AD на эндпоинте `/basic` Author); между запросами контролируется только валидность сессии. Изменение членства в группах действует со следующего входа.
3. Порядок подзапросов в фиче `login` образует на каждый логин две сетевые транзакции (Author, SeMa) — при пиках входов учитывать нагрузку; verify остаётся горячим путём.
4. Значение `return` при redirect передаётся без URL-кодирования (унаследовано из проекта; экранирование — кандидат в 1.4.0).
5. `SEMA_USER_HEADER` с символами вне `[A-Za-z0-9-]` не поддерживается (ограничение имён переменных nginx).
6. Сценарий с `SEMA_VERIFY_INPUT=query_string` (sid в URL) не поддерживается и не рекомендуется по ТЗ SeMa (раздел 11, п. 1).

## 9. Минимальная конфигурация связки (справочно)

weber:

```sh
WEBER_FEATURES="www auth_request login"
SERVICE_PATH=/docs
SEMA_VERIFY_URL=http://sema:8080/verify
SEMA_CREATE_URL=http://sema:8080/create
SEMA_FORGET_URL=http://sema:8080/forget
SEMA_API_KEY=<ключ из SEMA_API_KEY SeMa>
LOGIN_AUTHOR_URL=http://author:8080
# остальное — значения по умолчанию: X-Session, X-User, X-Api-Key, redirect
```

SeMa: задать только `SEMA_API_KEY` (и `SEMA_COOKIE_SECURE=true` за TLS) — дефолты уже согласованы с weber. Author: без изменений кода и конфигурации.

*Конец документа.*
