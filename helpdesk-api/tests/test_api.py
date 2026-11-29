"""Интеграционные тесты для HelpDesk API.

Поддерживают два режима запуска:
- Через fastapi.testclient.TestClient (если установлен httpx / pytest)
- Через встроенный сервер uvicorn + urllib.request (если используются только базовые зависимости)
"""

import json
import os
import socket
import sys
import tempfile
import threading
import time
import unittest
from urllib import error as urllib_error
from urllib import parse as urllib_parse
from urllib import request as urllib_request

import uvicorn

# Добавляем корень проекта в sys.path для корректного импорта при запуске из любой директории
PROJECT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if PROJECT_DIR not in sys.path:
    sys.path.insert(0, PROJECT_DIR)

import database  # noqa: E402
from main import app  # noqa: E402

try:
    from fastapi.testclient import TestClient  # noqa: E402

    HAS_TESTCLIENT = True
except RuntimeError:
    HAS_TESTCLIENT = False


def _find_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class _UrllibResponse:
    """Минимальная обёртка над ответом urllib, совместимая по интерфейсу с TestClient."""

    def __init__(self, status_code: int, body: bytes):
        self.status_code = status_code
        self._body = body

    def json(self):
        return json.loads(self._body.decode("utf-8"))


class _UrllibClient:
    """HTTP-клиент на стандартной библиотеке, работающий против локального uvicorn."""

    def __init__(self, base_url: str):
        self.base_url = base_url.rstrip("/")

    def request(self, method: str, path: str, json_body=None, params=None) -> _UrllibResponse:
        url = f"{self.base_url}{path}"
        if params:
            url = f"{url}?{urllib_parse.urlencode(params)}"

        data = None
        headers = {}
        if json_body is not None:
            data = json.dumps(json_body).encode("utf-8")
            headers["Content-Type"] = "application/json"

        req = urllib_request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib_request.urlopen(req, timeout=5) as resp:
                return _UrllibResponse(resp.status, resp.read())
        except urllib_error.HTTPError as exc:
            return _UrllibResponse(exc.code, exc.read())

    def get(self, path: str, params=None):
        return self.request("GET", path, params=params)

    def post(self, path: str, json=None):
        return self.request("POST", path, json_body=json)

    def patch(self, path: str, json=None):
        return self.request("PATCH", path, json_body=json)

    def put(self, path: str, json=None):
        return self.request("PUT", path, json_body=json)

    def delete(self, path: str):
        return self.request("DELETE", path)


class HelpDeskApiTestCase(unittest.TestCase):
    """Полный набор тестов CRUD, фильтрации, аудита и статистики."""

    @classmethod
    def setUpClass(cls):
        cls._tmpdir = tempfile.TemporaryDirectory()
        cls.db_path = os.path.join(cls._tmpdir.name, "test_helpdesk.db")
        os.environ["HELPDESK_DB_PATH"] = cls.db_path
        database.init_db()

        cls._server = None
        cls._thread = None

        if HAS_TESTCLIENT:
            cls.client = TestClient(app)
        else:
            port = _find_free_port()
            config = uvicorn.Config(app, host="127.0.0.1", port=port, log_level="error")
            cls._server = uvicorn.Server(config)
            cls._thread = threading.Thread(target=cls._server.run, daemon=True)
            cls._thread.start()

            base_url = f"http://127.0.0.1:{port}"
            cls.client = _UrllibClient(base_url)

            # Ждём готовности сервера
            for _ in range(50):
                try:
                    resp = cls.client.get("/health")
                    if resp.status_code == 200:
                        break
                except Exception:
                    time.sleep(0.05)

    @classmethod
    def tearDownClass(cls):
        if cls._server is not None:
            cls._server.should_exit = True
        if cls._thread is not None:
            cls._thread.join(timeout=3)
        os.environ.pop("HELPDESK_DB_PATH", None)
        cls._tmpdir.cleanup()

    def setUp(self):
        # Очищаем таблицы перед каждым тестом для полной изоляции
        with database.get_connection() as conn:
            conn.execute("DELETE FROM ticket_audit_log")
            conn.execute("DELETE FROM tickets")

    def test_health_endpoint(self):
        resp = self.client.get("/health")
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertEqual(data["status"], "ok")
        self.assertEqual(data["service"], "helpdesk-api")

    def test_create_get_and_audit_history(self):
        payload = {
            "user_name": "Анна Смирнова",
            "pc_name": "WS-ACC-01",
            "department": "Бухгалтерия",
            "issue": "Не подключается корпоративный VPN",
            "priority": "high",
        }
        create_resp = self.client.post("/tickets", json=payload)
        self.assertEqual(create_resp.status_code, 201)
        ticket = create_resp.json()
        self.assertEqual(ticket["status"], "open")
        self.assertEqual(ticket["priority"], "high")
        ticket_id = ticket["id"]

        # Получение по ID
        get_resp = self.client.get(f"/tickets/{ticket_id}")
        self.assertEqual(get_resp.status_code, 200)
        self.assertEqual(get_resp.json()["user_name"], "Анна Смирнова")

        # Обновление статуса и исполнителя
        patch_resp = self.client.patch(
            f"/tickets/{ticket_id}",
            json={"status": "in_progress", "assignee": "Иван Петров", "priority": "critical"},
        )
        self.assertEqual(patch_resp.status_code, 200)
        updated = patch_resp.json()
        self.assertEqual(updated["status"], "in_progress")
        self.assertEqual(updated["assignee"], "Иван Петров")
        self.assertEqual(updated["priority"], "critical")

        # Быстрое закрытие
        close_resp = self.client.put(f"/tickets/{ticket_id}/close")
        self.assertEqual(close_resp.status_code, 200)
        self.assertEqual(close_resp.json()["status"], "closed")

        # Проверка журнала аудита
        history_resp = self.client.get(f"/tickets/{ticket_id}/history")
        self.assertEqual(history_resp.status_code, 200)
        history = history_resp.json()
        self.assertEqual(len(history), 3)
        self.assertEqual(history[0]["action"], "created")
        self.assertEqual(history[0]["new_status"], "open")
        self.assertEqual(history[1]["old_status"], "open")
        self.assertEqual(history[1]["new_status"], "in_progress")
        self.assertEqual(history[2]["action"], "closed")
        self.assertEqual(history[2]["old_status"], "in_progress")
        self.assertEqual(history[2]["new_status"], "closed")

    def test_filters_search_pagination_and_stats(self):
        tickets = [
            {
                "user_name": "Олег Иванов",
                "pc_name": "WS-DEV-10",
                "department": "Разработка",
                "issue": "Медленно работает Docker Desktop",
                "priority": "medium",
            },
            {
                "user_name": "Мария Кузнецова",
                "pc_name": "WS-HR-02",
                "department": "HR",
                "issue": "Не печатает сетевой принтер HP",
                "priority": "low",
            },
            {
                "user_name": "Дмитрий Соколов",
                "pc_name": "SRV-DB-01",
                "department": "ИТ",
                "issue": "Критическая ошибка диска на сервере БД",
                "priority": "critical",
            },
        ]
        created_ids = []
        for item in tickets:
            r = self.client.post("/tickets", json=item)
            self.assertEqual(r.status_code, 201)
            created_ids.append(r.json()["id"])

        # Закрываем вторую заявку
        self.client.put(f"/tickets/{created_ids[1]}/close")

        # Фильтр по статусу
        open_resp = self.client.get("/tickets", params={"status": "open"})
        self.assertEqual(open_resp.status_code, 200)
        self.assertEqual(len(open_resp.json()), 2)

        # Фильтр по приоритету
        crit_resp = self.client.get("/tickets", params={"priority": "critical"})
        self.assertEqual(len(crit_resp.json()), 1)
        self.assertEqual(crit_resp.json()[0]["pc_name"], "SRV-DB-01")

        # Поиск по тексту
        search_resp = self.client.get("/tickets", params={"search": "принтер"})
        self.assertEqual(len(search_resp.json()), 1)
        self.assertEqual(search_resp.json()[0]["user_name"], "Мария Кузнецова")

        # Пагинация
        page_resp = self.client.get("/tickets", params={"limit": 2, "offset": 1})
        self.assertEqual(len(page_resp.json()), 2)

        # Статистика GROUP BY
        stats_resp = self.client.get("/stats")
        self.assertEqual(stats_resp.status_code, 200)
        stats = stats_resp.json()
        self.assertEqual(stats["total"], 3)
        self.assertEqual(stats["by_status"]["open"], 2)
        self.assertEqual(stats["by_status"]["closed"], 1)
        self.assertEqual(stats["by_priority"]["critical"], 1)

    def test_delete_and_not_found(self):
        r = self.client.post(
            "/tickets",
            json={
                "user_name": "Тест Юзер",
                "pc_name": "PC-TEST-1",
                "issue": "Тестовая проблема для удаления",
            },
        )
        ticket_id = r.json()["id"]

        del_resp = self.client.delete(f"/tickets/{ticket_id}")
        self.assertEqual(del_resp.status_code, 204)

        # Повторное обращение возвращает 404
        self.assertEqual(self.client.get(f"/tickets/{ticket_id}").status_code, 404)
        self.assertEqual(self.client.get(f"/tickets/{ticket_id}/history").status_code, 404)
        self.assertEqual(self.client.delete(f"/tickets/{ticket_id}").status_code, 404)

    def test_validation_error(self):
        bad_resp = self.client.post(
            "/tickets",
            json={
                "user_name": "А",  # слишком короткое имя
                "pc_name": "PC-1",
                "issue": "Коротко",
                "priority": "urgent",  # недопустимый приоритет
            },
        )
        self.assertEqual(bad_resp.status_code, 422)


if __name__ == "__main__":
    unittest.main()
