# Python HTTP Server — Веб-сервер без фреймворков (`http.server`)

Минималистичный многопоточный HTTP-сервер на **стандартной библиотеке Python** (`http.server`, `json`, `urllib.parse`, `threading`, `pathlib`, `signal`) без сторонних фреймворков.

## Что происходит «под капотом» HTTP

1. **TCP-сокет и многопоточность:** `ThreadingHTTPServer` открывает слушающий TCP-сокет (`bind` + `listen`) и на каждое входящее соединение выделяет отдельный поток (`Thread`), чтобы медленный клиент не блокировал остальных.
2. **Парсинг запроса:** `BaseHTTPRequestHandler` читает стартовую строку (`GET /api/status HTTP/1.1`), заголовки (`Content-Length`, `Content-Type`, `User-Agent`) и вызывает соответствующий обработчик (`do_GET`, `do_POST`, `do_PUT`, `do_DELETE`).
3. **Маршрутизация и чтение тела:** URL разбирается через `urlparse` / `parse_qs`; при `POST` тело читается строго по байтам `Content-Length` с лимитом `MAX_BODY_BYTES` (защита от DoS).
4. **Безопасность статики:** перед отдачей файла из `static/` путь канонизируется (`Path.resolve()`) и проверяется через `os.path.commonpath`, что полностью блокирует атаки **Path Traversal** (`../../etc/passwd`).
5. **Потокобезопасность и Graceful Shutdown:** доступ к общему списку заметок защищён `threading.Lock()`; сигналы `SIGINT`/`SIGTERM` корректно завершают цикл `serve_forever()` и закрывают сокет.

## Доступные маршруты

| Метод | Путь | Описание |
|---|---|---|
| `GET` | `/` | Статическая страница проверки (`static/index.html`) |
| `GET` | `/api/status` | Статус сервера, версия Python, uptime и число заметок |
| `GET` | `/api/echo?k=v` | Возвращает разобранные query-параметры, IP и User-Agent |
| `POST` | `/api/echo` | Возвращает переданный JSON-объект |
| `GET` | `/api/notes` | Список заметок |
| `POST` | `/api/notes` | Создаёт заметку (`{"author": "...", "text": "..."}`) → `201 Created` |

## Запуск и проверка

```bash
# Запуск сервера на localhost:8088 (зависимости не требуются)
python server.py --host 127.0.0.1 --port 8088
```

Примеры запросов через `curl`:

```bash
curl http://127.0.0.1:8088/api/status
curl "http://127.0.0.1:8088/api/echo?user=admin&test=1"
curl -X POST http://127.0.0.1:8088/api/notes \
  -H "Content-Type: application/json" \
  -d '{"author":"yaroslav","text":"Проверка HTTP без фреймворков"}'
```
