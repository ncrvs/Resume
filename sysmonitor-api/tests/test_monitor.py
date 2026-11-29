"""Тесты для SysAdmin Monitor API (health, metrics, alerts, processes, SQLite history, Prometheus)."""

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

PROJECT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if PROJECT_DIR not in sys.path:
    sys.path.insert(0, PROJECT_DIR)

import main as monitor_main  # noqa: E402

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
    def __init__(self, status_code: int, body: bytes, content_type: str):
        self.status_code = status_code
        self._body = body
        self.headers = {"content-type": content_type}

    @property
    def text(self) -> str:
        return self._body.decode("utf-8")

    def json(self):
        return json.loads(self.text)


class _UrllibClient:
    def __init__(self, base_url: str):
        self.base_url = base_url.rstrip("/")

    def request(self, method: str, path: str, params=None) -> _UrllibResponse:
        url = f"{self.base_url}{path}"
        if params:
            url = f"{url}?{urllib_parse.urlencode(params)}"
        req = urllib_request.Request(url, method=method)
        try:
            with urllib_request.urlopen(req, timeout=10) as resp:
                return _UrllibResponse(resp.status, resp.read(), resp.headers.get("Content-Type", ""))
        except urllib_error.HTTPError as exc:
            return _UrllibResponse(exc.code, exc.read(), exc.headers.get("Content-Type", ""))

    def get(self, path: str, params=None):
        return self.request("GET", path, params=params)

    def post(self, path: str):
        return self.request("POST", path)


class SysMonitorApiTestCase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._tmpdir = tempfile.TemporaryDirectory()
        cls.db_path = os.path.join(cls._tmpdir.name, "test_metrics.db")
        os.environ["SYSMONITOR_DB_PATH"] = cls.db_path
        monitor_main.init_db()

        cls._server = None
        cls._thread = None

        if HAS_TESTCLIENT:
            cls.client = TestClient(monitor_main.app)
        else:
            port = _find_free_port()
            config = uvicorn.Config(monitor_main.app, host="127.0.0.1", port=port, log_level="error")
            cls._server = uvicorn.Server(config)
            cls._thread = threading.Thread(target=cls._server.run, daemon=True)
            cls._thread.start()

            cls.client = _UrllibClient(f"http://127.0.0.1:{port}")
            for _ in range(50):
                try:
                    if cls.client.get("/health").status_code == 200:
                        break
                except Exception:
                    time.sleep(0.05)

    @classmethod
    def tearDownClass(cls):
        if cls._server is not None:
            cls._server.should_exit = True
        if cls._thread is not None:
            cls._thread.join(timeout=3)
        os.environ.pop("SYSMONITOR_DB_PATH", None)
        cls._tmpdir.cleanup()

    def test_health(self):
        resp = self.client.get("/health")
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertEqual(data["status"], "online")
        self.assertIn("hostname", data)
        self.assertIn("os", data)
        self.assertIsInstance(data["uptime_seconds"], int)
        self.assertGreaterEqual(data["uptime_seconds"], 0)

    def test_metrics_and_configurable_alerts(self):
        # Проверяем с низким порогом CPU=0 — алерт должен сработать гарантированно
        old_cpu_thr = os.environ.get("CPU_ALERT_THRESHOLD")
        os.environ["CPU_ALERT_THRESHOLD"] = "0"
        try:
            resp = self.client.get("/metrics")
            self.assertEqual(resp.status_code, 200)
            data = resp.json()
            self.assertIn("cpu", data)
            self.assertIn("per_core", data["cpu"])
            self.assertIn("ram", data)
            self.assertIn("swap", data)
            self.assertIn("disk", data)
            self.assertIn("partitions", data["disk"])
            self.assertIn("network", data)
            self.assertEqual(data["status"], "WARNING")
            self.assertTrue(any(a["metric"] == "cpu" for a in data["alerts"]))
        finally:
            if old_cpu_thr is None:
                os.environ.pop("CPU_ALERT_THRESHOLD", None)
            else:
                os.environ["CPU_ALERT_THRESHOLD"] = old_cpu_thr

    def test_top_processes(self):
        resp = self.client.get("/processes", params={"limit": 5, "sort_by": "ram"})
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertEqual(data["sort_by"], "ram")
        self.assertLessEqual(len(data["processes"]), 5)
        self.assertGreater(len(data["processes"]), 0)

    def test_snapshot_and_history(self):
        snap_resp = self.client.post("/metrics/snapshot")
        self.assertEqual(snap_resp.status_code, 201)
        snap = snap_resp.json()
        self.assertIn("id", snap)
        self.assertIn("cpu_percent", snap)

        hist_resp = self.client.get("/metrics/history", params={"limit": 10})
        self.assertEqual(hist_resp.status_code, 200)
        hist = hist_resp.json()
        self.assertGreaterEqual(hist["count"], 1)
        self.assertEqual(hist["items"][0]["id"], snap["id"])

    def test_prometheus_format(self):
        resp = self.client.get("/metrics/prometheus")
        self.assertEqual(resp.status_code, 200)
        body = resp.text
        self.assertIn("sysmonitor_cpu_percent", body)
        self.assertIn("sysmonitor_ram_percent", body)
        self.assertIn("sysmonitor_disk_percent", body)
        self.assertIn("# TYPE sysmonitor_cpu_percent gauge", body)


if __name__ == "__main__":
    unittest.main()
