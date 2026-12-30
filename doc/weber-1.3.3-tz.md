# Техническое задание: weber v1.3.3 (доработка фичи `www` для интеграции с SeMa и Author)

## 3. Переменные окружения

Фича `www` включается в `WEBER_FEATURES`.

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `CONTENT_SECURITY_POLICY` | `default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'` | DAST ZAP 10038 |


*Конец документа.*
