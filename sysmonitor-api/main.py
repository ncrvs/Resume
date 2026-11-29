"""SysAdmin Monitor API — удалённый мониторинг ресурсов сервера (FastAPI + psutil + SQLite + Prometheus)."""

from contextlib import asynccontextmanager, contextmanager
from datetime import datetime, timezone
import os
import platform
import socket
import sqlite3
import time
from typing import Dict, Iterator, List, Literal

from fastapi import FastAPI, Query, Response, status
import psutil

DEFAULT_DB_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "metrics.db")


def get_db_path() -> str:
    """Путь к файлу SQLite для истории снимков метрик (переопределяется через SYSMONITOR_DB_PATH)."""
    return os.getenv("SYSMONITOR_DB_PATH", DEFAULT_DB_PATH)


def get_thresholds() -> Dict[str, float]:
    """Читает пороги алертов из переменных окружения с безопасными значениями по умолчанию."""
    return {
        "cpu": float(os.getenv("CPU_ALERT_THRESHOLD", "85")),
        "ram": float(os.getenv("RAM_ALERT_THRESHOLD", "90")),
        "disk": float(os.getenv("DISK_ALERT_THRESHOLD", "90")),
    }


def get_system_disk_path() -> str:
    """Кроссплатформенный путь к системному разделу (C:\\ на Windows, / на Linux/macOS)."""
    return os.path.abspath(os.sep)


def utc_now_iso() -> str:
    """Текущая метка времени в формате ISO 8601 (UTC)."""
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


@contextmanager
def get_connection() -> Iterator[sqlite3.Connection]:
    """Контекстный менеджер подключения к SQLite."""
    db_path = get_db_path()
    db_dir = os.path.dirname(db_path)
    if db_dir:
        os.makedirs(db_dir, exist_ok=True)

    conn = sqlite3.connect(db_path, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def init_db() -> None:
    """Создаёт таблицу metrics_snapshots для хранения истории нагрузки."""
    with get_connection() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS metrics_snapshots (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                timestamp TEXT NOT NULL,
                hostname TEXT NOT NULL,
                cpu_percent REAL NOT NULL,
                ram_percent REAL NOT NULL,
                swap_percent REAL NOT NULL,
                disk_percent REAL NOT NULL,
                net_bytes_sent INTEGER NOT NULL,
                net_bytes_recv INTEGER NOT NULL,
                alerts_count INTEGER NOT NULL DEFAULT 0
            );
            """
        )
        conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_snapshots_timestamp ON metrics_snapshots(timestamp DESC);"
        )


def collect_disk_partitions() -> List[Dict]:
    """Собирает статистику по доступным смонтированным разделам диска."""
    partitions_info: List[Dict] = []
    seen_mountpoints = set()

    for part in psutil.disk_partitions(all=False):
        if part.mountpoint in seen_mountpoints:
            continue
        # Пропускаем недоступные или виртуальные диски (например, пустые CD-ROM на Windows)
        try:
            usage = psutil.disk_usage(part.mountpoint)
        except (PermissionError, OSError):
            continue

        seen_mountpoints.add(part.mountpoint)
        partitions_info.append(
            {
                "device": part.device,
                "mountpoint": part.mountpoint,
                "fstype": part.fstype,
                "total_gb": round(usage.total / (1024**3), 2),
                "used_gb": round(usage.used / (1024**3), 2),
                "free_gb": round(usage.free / (1024**3), 2),
                "percent": usage.percent,
            }
        )
    return partitions_info


def collect_metrics(cpu_interval: float = 0.2) -> Dict:
    """Собирает полный срез системных метрик и формирует список активных алертов."""
    thresholds = get_thresholds()

    # Получаем загрузку по ядрам за один интервал и вычисляем среднюю загрузку CPU
    per_core = psutil.cpu_percent(interval=cpu_interval, percpu=True)
    cpu_total = round(sum(per_core) / len(per_core), 1) if per_core else 0.0

    ram = psutil.virtual_memory()
    swap = psutil.swap_memory()

    system_disk_path = get_system_disk_path()
    system_disk = psutil.disk_usage(system_disk_path)
    partitions = collect_disk_partitions()

    net = psutil.net_io_counters()

    alerts: List[Dict] = []
    if cpu_total >= thresholds["cpu"]:
        alerts.append(
            {
                "metric": "cpu",
                "severity": "warning",
                "current": cpu_total,
                "threshold": thresholds["cpu"],
                "message": f"Высокая загрузка CPU: {cpu_total}% (порог {thresholds['cpu']}%)",
            }
        )
    if ram.percent >= thresholds["ram"]:
        alerts.append(
            {
                "metric": "ram",
                "severity": "warning",
                "current": ram.percent,
                "threshold": thresholds["ram"],
                "message": f"Высокое потребление RAM: {ram.percent}% (порог {thresholds['ram']}%)",
            }
        )
    if system_disk.percent >= thresholds["disk"]:
        alerts.append(
            {
                "metric": "disk",
                "severity": "warning",
                "current": system_disk.percent,
                "threshold": thresholds["disk"],
                "message": f"Мало места на диске {system_disk_path}: {system_disk.percent}% (порог {thresholds['disk']}%)",
            }
        )

    return {
        "timestamp": utc_now_iso(),
        "hostname": socket.gethostname(),
        "cpu": {
            "percent": cpu_total,
            "per_core": per_core,
            "cores_logical": psutil.cpu_count(logical=True),
            "cores_physical": psutil.cpu_count(logical=False),
        },
        "ram": {
            "total_gb": round(ram.total / (1024**3), 2),
            "used_gb": round(ram.used / (1024**3), 2),
            "available_gb": round(ram.available / (1024**3), 2),
            "percent": ram.percent,
        },
        "swap": {
            "total_gb": round(swap.total / (1024**3), 2),
            "used_gb": round(swap.used / (1024**3), 2),
            "percent": swap.percent,
        },
        "disk": {
            "system_path": system_disk_path,
            "total_gb": round(system_disk.total / (1024**3), 2),
            "used_gb": round(system_disk.used / (1024**3), 2),
            "free_gb": round(system_disk.free / (1024**3), 2),
            "percent": system_disk.percent,
            "partitions": partitions,
        },
        "network": {
            "bytes_sent": net.bytes_sent if net else 0,
            "bytes_recv": net.bytes_recv if net else 0,
            "packets_sent": net.packets_sent if net else 0,
            "packets_recv": net.packets_recv if net else 0,
        },
        "thresholds": thresholds,
        "alerts": alerts,
        "status": "WARNING" if alerts else "OK",
    }


@asynccontextmanager
async def lifespan(_: FastAPI):
    """Инициализирует SQLite при старте сервера."""
    init_db()
    yield


app = FastAPI(
    title="SysAdmin Monitor API",
    description="API для мониторинга ресурсов сервера, истории метрик и экспорта в Prometheus",
    version="2.0.0",
    lifespan=lifespan,
)


@app.get("/health", summary="Проверка доступности и базовой информации о хосте")
def health_check():
    """Возвращает статус сервера, имя хоста, ОС и uptime в секундах."""
    uptime_seconds = int(max(0, time.time() - psutil.boot_time()))
    return {
        "status": "online",
        "timestamp": utc_now_iso(),
        "hostname": socket.gethostname(),
        "os": f"{platform.system()} {platform.release()} ({platform.machine()})",
        "uptime_seconds": uptime_seconds,
    }


@app.get("/metrics", summary="Получить текущие метрики CPU, RAM, Swap, Disk, Network и алерты")
def get_system_metrics():
    """Возвращает актуальный срез системных ресурсов и активные предупреждения."""
    return collect_metrics(cpu_interval=0.2)


@app.get("/processes", summary="Топ процессов по потреблению CPU или RAM")
def get_top_processes(
    limit: int = Query(default=10, ge=1, le=100, description="Сколько процессов вернуть"),
    sort_by: Literal["cpu", "ram"] = Query(default="cpu", description="Сортировка: cpu или ram"),
):
    """Возвращает топ самых ресурсоёмких процессов на хосте."""
    processes: List[Dict] = []

    for proc in psutil.process_iter(attrs=["pid", "name", "username", "cpu_percent", "memory_percent", "status"]):
        try:
            info = proc.info
            cpu_pct = info.get("cpu_percent") or 0.0
            mem_pct = info.get("memory_percent") or 0.0
            processes.append(
                {
                    "pid": info.get("pid"),
                    "name": info.get("name") or "unknown",
                    "username": info.get("username"),
                    "status": info.get("status"),
                    "cpu_percent": round(float(cpu_pct), 2),
                    "ram_percent": round(float(mem_pct), 2),
                }
            )
        except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
            continue

    sort_key = "cpu_percent" if sort_by == "cpu" else "ram_percent"
    processes.sort(key=lambda item: item[sort_key], reverse=True)

    return {
        "timestamp": utc_now_iso(),
        "sort_by": sort_by,
        "count": min(limit, len(processes)),
        "processes": processes[:limit],
    }


@app.post(
    "/metrics/snapshot",
    status_code=status.HTTP_201_CREATED,
    summary="Сохранить снимок текущих метрик в SQLite",
)
def create_metrics_snapshot():
    """Собирает метрики и сохраняет агрегированный снимок в таблицу metrics_snapshots."""
    data = collect_metrics(cpu_interval=0.1)
    with get_connection() as conn:
        cursor = conn.execute(
            """
            INSERT INTO metrics_snapshots (
                timestamp, hostname, cpu_percent, ram_percent, swap_percent,
                disk_percent, net_bytes_sent, net_bytes_recv, alerts_count
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                data["timestamp"],
                data["hostname"],
                data["cpu"]["percent"],
                data["ram"]["percent"],
                data["swap"]["percent"],
                data["disk"]["percent"],
                data["network"]["bytes_sent"],
                data["network"]["bytes_recv"],
                len(data["alerts"]),
            ),
        )
        snapshot_id = cursor.lastrowid
        row = conn.execute("SELECT * FROM metrics_snapshots WHERE id = ?", (snapshot_id,)).fetchone()
    return dict(row)


@app.get("/metrics/history", summary="Получить историю сохранённых снимков метрик")
def get_metrics_history(
    limit: int = Query(default=50, ge=1, le=500, description="Максимальное число записей истории"),
):
    """Возвращает последние сохранённые снимки метрик из SQLite."""
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT id, timestamp, hostname, cpu_percent, ram_percent, swap_percent,
                   disk_percent, net_bytes_sent, net_bytes_recv, alerts_count
            FROM metrics_snapshots
            ORDER BY id DESC
            LIMIT ?
            """,
            (limit,),
        ).fetchall()
    return {"count": len(rows), "items": [dict(row) for row in rows]}


@app.get("/metrics/prometheus", summary="Экспорт метрик в формате Prometheus")
def get_prometheus_metrics():
    """Отдаёт ключевые метрики сервера в plain-text формате Prometheus."""
    data = collect_metrics(cpu_interval=0.1)
    uptime_seconds = int(max(0, time.time() - psutil.boot_time()))

    lines = [
        "# HELP sysmonitor_cpu_percent Общая загрузка CPU в процентах",
        "# TYPE sysmonitor_cpu_percent gauge",
        f"sysmonitor_cpu_percent {data['cpu']['percent']}",
        "# HELP sysmonitor_ram_percent Использование оперативной памяти в процентах",
        "# TYPE sysmonitor_ram_percent gauge",
        f"sysmonitor_ram_percent {data['ram']['percent']}",
        "# HELP sysmonitor_swap_percent Использование файла подкачки (Swap) в процентах",
        "# TYPE sysmonitor_swap_percent gauge",
        f"sysmonitor_swap_percent {data['swap']['percent']}",
        "# HELP sysmonitor_disk_percent Заполненность системного диска в процентах",
        "# TYPE sysmonitor_disk_percent gauge",
        f"sysmonitor_disk_percent {data['disk']['percent']}",
        "# HELP sysmonitor_network_bytes_sent_total Отправлено байт по сети",
        "# TYPE sysmonitor_network_bytes_sent_total counter",
        f"sysmonitor_network_bytes_sent_total {data['network']['bytes_sent']}",
        "# HELP sysmonitor_network_bytes_recv_total Получено байт по сети",
        "# TYPE sysmonitor_network_bytes_recv_total counter",
        f"sysmonitor_network_bytes_recv_total {data['network']['bytes_recv']}",
        "# HELP sysmonitor_uptime_seconds Время работы системы с момента загрузки (сек)",
        "# TYPE sysmonitor_uptime_seconds gauge",
        f"sysmonitor_uptime_seconds {uptime_seconds}",
        "# HELP sysmonitor_active_alerts Количество активных алертов по порогам",
        "# TYPE sysmonitor_active_alerts gauge",
        f"sysmonitor_active_alerts {len(data['alerts'])}",
        "",
    ]
    return Response(
        content="\n".join(lines),
        media_type="text/plain; version=0.0.4; charset=utf-8",
    )
