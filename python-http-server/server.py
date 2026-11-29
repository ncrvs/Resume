#!/usr/bin/env python3
"""Многопоточный HTTP-сервер на стандартной библиотеке Python (без фреймворков).

Реализует:
- Раздачу статических файлов из каталога static/ с защитой от Path Traversal;
- JSON API:
    GET  /api/status  — статус сервера, uptime, версия Python и число заметок;
    GET  /api/echo    — возвращает переданные query-параметры и заголовки;
    POST /api/echo    — возвращает переданный JSON-пейлоад;
    GET  /api/notes   — список всех заметок в памяти;
    POST /api/notes   — создание новой заметки (потокобезопасно через threading.Lock);
- Корректную обработку кодов 200, 201, 400, 403, 404, 405, 413;
- Graceful shutdown по Ctrl+C (SIGINT) или SIGTERM.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import logging
import mimetypes
import os
from pathlib import Path
import platform
import signal
import sys
import threading
import time
from typing import Any
from urllib.parse import parse_qs, unquote, urlparse

BASE_DIR = Path(__file__).resolve().parent
STATIC_DIR = BASE_DIR / "static"
MAX_BODY_BYTES = 1 * 1024 * 1024  # 1 МБ — защита от переполнения памяти

START_TIME = time.monotonic()

# Потокобезопасное in-memory хранилище заметок
_notes_lock = threading.Lock()
_notes: list[dict[str, Any]] = [
    {
        "id": 1,
        "author": "sysadmin",
        "text": "Сервер запущен на стандартной библиотеке Python (http.server)",
        "created_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
]
_next_note_id = 2

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] [%(threadName)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
logger = logging.getLogger("stdlib_http_server")


class RawHTTPRequestHandler(BaseHTTPRequestHandler):
    """Обработчик HTTP-запросов поверх BaseHTTPRequestHandler."""

    server_version = "StdlibPythonHTTP/1.0"

    # Отключаем стандартный вывод в stderr в пользу структурированного logging
    def log_message(self, format: str, *args: Any) -> None:
        logger.info("%s - %s", self.address_string(), format % args)

    # -------------------------------------------------------------------------
    # Вспомогательные методы отправки ответов и чтения тела запроса
    # -------------------------------------------------------------------------
    def _send_json(self, payload: Any, status: HTTPStatus = HTTPStatus.OK) -> None:
        body = json.dumps(payload, ensure_ascii=False, indent=2).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def _send_error_json(self, status: HTTPStatus, message: str) -> None:
        self._send_json(
            {
                "error": status.phrase,
                "status": status.value,
                "detail": message,
            },
            status=status,
        )

    def _read_json_body(self) -> tuple[dict[str, Any] | None, tuple[HTTPStatus, str] | None]:
        raw_len = self.headers.get("Content-Length")
        if raw_len is None:
            return None, (HTTPStatus.BAD_REQUEST, "Отсутствует заголовок Content-Length")

        try:
            content_length = int(raw_len)
        except ValueError:
            return None, (HTTPStatus.BAD_REQUEST, "Некорректный заголовок Content-Length")

        if content_length < 0:
            return None, (HTTPStatus.BAD_REQUEST, "Content-Length не может быть отрицательным")
        if content_length > MAX_BODY_BYTES:
            return None, (
                HTTPStatus.REQUEST_ENTITY_TOO_LARGE,
                f"Размер тела превышает лимит {MAX_BODY_BYTES} байт",
            )

        raw_body = self.rfile.read(content_length)
        if not raw_body:
            return None, (HTTPStatus.BAD_REQUEST, "Пустое тело JSON-запроса")

        try:
            data = json.loads(raw_body.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            return None, (HTTPStatus.BAD_REQUEST, f"Невалидный JSON: {exc}")

        if not isinstance(data, dict):
            return None, (HTTPStatus.BAD_REQUEST, "Ожидается JSON-объект (ключ-значение)")

        return data, None

    # -------------------------------------------------------------------------
    # Безопасная раздача статики (защита от Path Traversal)
    # -------------------------------------------------------------------------
    def _serve_static(self, raw_path: str) -> None:
        rel_path = unquote(raw_path).lstrip("/")
        if rel_path == "":
            rel_path = "index.html"

        # Проверка на попытку выхода за пределы каталога static/ (../, %2e%2e и т.п.)
        static_root = STATIC_DIR.resolve()
        try:
            candidate = (static_root / rel_path).resolve()
        except OSError:
            self._send_error_json(HTTPStatus.BAD_REQUEST, "Некорректный путь запроса")
            return

        if os.path.commonpath([str(static_root), str(candidate)]) != str(static_root):
            logger.warning("Попытка Path Traversal от %s: %s", self.address_string(), raw_path)
            self._send_error_json(HTTPStatus.FORBIDDEN, "Доступ за пределы каталога static запрещён")
            return

        if not candidate.exists() or not candidate.is_file():
            self._send_error_json(HTTPStatus.NOT_FOUND, f"Ресурс '{raw_path}' не найден")
            return

        content_type, _ = mimetypes.guess_type(str(candidate))
        content_type = content_type or "application/octet-stream"
        if content_type.startswith("text/") or content_type == "application/javascript":
            content_type = f"{content_type}; charset=utf-8"

        data = candidate.read_bytes()
        self.send_response(HTTPStatus.OK)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(data)

    # -------------------------------------------------------------------------
    # Маршрутизация HTTP-методов (GET / POST / прочие -> 405)
    # -------------------------------------------------------------------------
    def do_GET(self) -> None:  # noqa: N802 (имя требуется BaseHTTPRequestHandler)
        parsed = urlparse(self.path)
        path = parsed.path
        query = {k: (v[0] if len(v) == 1 else v) for k, v in parse_qs(parsed.query).items()}

        if path == "/api/status":
            with _notes_lock:
                notes_count = len(_notes)
            self._send_json(
                {
                    "status": "online",
                    "server": self.server_version,
                    "python": platform.python_version(),
                    "uptime_seconds": round(time.monotonic() - START_TIME, 2),
                    "notes_count": notes_count,
                    "utc_time": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                }
            )
            return

        if path == "/api/echo":
            self._send_json(
                {
                    "method": "GET",
                    "path": path,
                    "query": query,
                    "client_ip": self.client_address[0],
                    "user_agent": self.headers.get("User-Agent", ""),
                }
            )
            return

        if path == "/api/notes":
            with _notes_lock:
                snapshot = list(_notes)
            self._send_json({"count": len(snapshot), "items": snapshot})
            return

        if path.startswith("/api/"):
            self._send_error_json(HTTPStatus.NOT_FOUND, f"API-маршрут '{path}' не найден")
            return

        self._serve_static(path)

    def do_POST(self) -> None:  # noqa: N802
        global _next_note_id
        parsed = urlparse(self.path)
        path = parsed.path

        if path == "/api/echo":
            data, err = self._read_json_body()
            if err:
                self._send_error_json(err[0], err[1])
                return
            self._send_json({"method": "POST", "received": data})
            return

        if path == "/api/notes":
            data, err = self._read_json_body()
            if err:
                self._send_error_json(err[0], err[1])
                return

            assert data is not None
            text = str(data.get("text", "")).strip()
            author = str(data.get("author", "anonymous")).strip() or "anonymous"
            if not text:
                self._send_error_json(HTTPStatus.BAD_REQUEST, "Поле 'text' обязательно и не может быть пустым")
                return

            with _notes_lock:
                note = {
                    "id": _next_note_id,
                    "author": author[:64],
                    "text": text[:500],
                    "created_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                }
                _notes.append(note)
                _next_note_id += 1

            self._send_json(note, status=HTTPStatus.CREATED)
            return

        if path in ("/api/status", "/"):
            self._send_error_json(HTTPStatus.METHOD_NOT_ALLOWED, f"Метод POST не поддерживается для '{path}'")
            return

        self._send_error_json(HTTPStatus.NOT_FOUND, f"Маршрут '{path}' не найден")

    def do_PUT(self) -> None:  # noqa: N802
        self._send_error_json(HTTPStatus.METHOD_NOT_ALLOWED, "Метод PUT не поддерживается этим сервером")

    def do_DELETE(self) -> None:  # noqa: N802
        self._send_error_json(HTTPStatus.METHOD_NOT_ALLOWED, "Метод DELETE не поддерживается этим сервером")


def run_server(host: str, port: int) -> None:
    """Запускает многопоточный сервер и настраивает корректное завершение работы."""
    httpd = ThreadingHTTPServer((host, port), RawHTTPRequestHandler)
    httpd.daemon_threads = True

    def _shutdown_handler(signum: int, _frame: Any) -> None:
        sig_name = signal.Signals(signum).name
        logger.info("Получен сигнал %s — выполняется graceful shutdown...", sig_name)
        threading.Thread(target=httpd.shutdown, daemon=True).start()

    signal.signal(signal.SIGINT, _shutdown_handler)
    if hasattr(signal, "SIGTERM"):
        signal.signal(signal.SIGTERM, _shutdown_handler)

    logger.info("Сервер запущен на http://%s:%d (статика: %s)", host, port, STATIC_DIR)
    try:
        httpd.serve_forever()
    finally:
        httpd.server_close()
        logger.info("Сокет закрыт. Сервер остановлен.")


def main() -> int:
    parser = argparse.ArgumentParser(description="Многопоточный HTTP-сервер на стандартной библиотеке Python")
    parser.add_argument("--host", default="127.0.0.1", help="IP-адрес прослушивания (по умолчанию 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8088, help="TCP-порт (по умолчанию 8088)")
    args = parser.parse_args()

    run_server(args.host, args.port)
    return 0


if __name__ == "__main__":
    sys.exit(main())
