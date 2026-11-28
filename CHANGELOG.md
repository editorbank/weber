# Changelog

Все значимые изменения проекта. Формат в духе Keep a Changelog, версии следуют `WEBER_VERSION` в `project.properties`.

## [1.1.0] — текущая рабочая копия

### Добавлено

- Авторизация запросов через `auth_request /auth`: сервису передаются `iv-uri`, `iv-method`, `iv-session`; для тестов встроены заглушки `fake-authorized`, `fake-unauthorized`, `fake-cycles`, `admin-only`.
- njs-скрипт `app/njs.js` для заглушек `admin_only` и `cycle`, переменные `AUTH_URL`, `AUTH_ADMIN_USER`, `AUTH_ADMIN_PASS`, `CYCLE_PHASE_SECONDS`.
- Эндпоинт `/status` (`stub_status`) и формат лога `compact` с информацией о цикле авторизации, пользователе и заголовке `Authorization`.
- `project.properties` с версией образа и версиями nginx/njs; `test.sh` с примером запуска; `CHANGELOG.md`.

### Изменено

- Базовый образ: `nginx-njs` вместо Astra Linux UBI18 с системным nginx; nginx и его временные каталоги теперь в `/tmp`, модуль njs загружается из образа.
- Переменная сборки `BASE_IMAGE` переименована в `FROM_IMAGE`; `build.sh` собирает тег `weber:${WEBER_VERSION}`.
- Скрипт обновления `update.sh` переименован в `s3update.sh`, переменная `UPDATE_VERSION` заменена на `UPDATE_SCRIPT`.
- S3-объект задаётся переменной `S3_FILE` вместо `S3_WWW_ZIP`; добавлен `S3_UNPACK_TYPE` (`auto`, `zip`, `tar`/`tgz`/`tar.gz`, пусто).
- Логирование и работа с S3 вынесены в `app/loglib.sh` и `app/s3lib.sh`; таймаут подключения к S3 увеличен до 30 секунд.
- `DEBUG` печатает строки шаблона с `#envsubst`; nginx запускается с явным `-e /tmp/nginx/error.log`.
- Удалён `run.sh` (заменён `test.sh`).

## [1.0.0] — 2026-11-26

### Добавлено

- Первая версия образа: `Dockerfile`, `entrypoint.sh`, `nginx.conf.template`, `update.sh`, `build.sh`, `run.sh`.
- Периодическое обновление статики из S3 с атомарной подменой символической ссылки `/tmp/www` и файлом `last_update.txt`.
- Подпись S3-запросов (AWS Signature V2, HMAC-SHA1), распаковка ZIP-архива, раздача контента через nginx с `autoindex`.
- `README.md` с описанием сборки, запуска и переменных окружения.
