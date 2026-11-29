"""Слой работы с базой данных SQLite для HelpDesk API."""

from contextlib import contextmanager
from datetime import datetime, timezone
import os
import sqlite3
from typing import Iterator

DEFAULT_DB_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "helpdesk.db")


def get_db_path() -> str:
    """Возвращает путь к файлу SQLite из переменной окружения HELPDESK_DB_PATH."""
    return os.getenv("HELPDESK_DB_PATH", DEFAULT_DB_PATH)


def utc_now_iso() -> str:
    """Текущая метка времени в ISO 8601 (UTC)."""
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


@contextmanager
def get_connection() -> Iterator[sqlite3.Connection]:
    """Контекстный менеджер подключения к SQLite с автоматическим commit/rollback."""
    db_path = get_db_path()
    db_dir = os.path.dirname(db_path)
    if db_dir:
        os.makedirs(db_dir, exist_ok=True)

    conn = sqlite3.connect(db_path, check_same_thread=False)
    # Возвращаем строки как словарь (доступ по имени колонки: row["status"])
    conn.row_factory = sqlite3.Row
    # Включаем поддержку внешних ключей (в SQLite по умолчанию выключена)
    conn.execute("PRAGMA foreign_keys = ON;")
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def init_db() -> None:
    """Создаёт таблицы tickets и ticket_audit_log, если они ещё не существуют."""
    with get_connection() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS tickets (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_name TEXT NOT NULL,
                pc_name TEXT NOT NULL,
                department TEXT NOT NULL DEFAULT 'Общий',
                issue TEXT NOT NULL,
                priority TEXT NOT NULL DEFAULT 'medium'
                    CHECK (priority IN ('low', 'medium', 'high', 'critical')),
                status TEXT NOT NULL DEFAULT 'open'
                    CHECK (status IN ('open', 'in_progress', 'resolved', 'closed')),
                assignee TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );
            """
        )

        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS ticket_audit_log (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                ticket_id INTEGER NOT NULL,
                action TEXT NOT NULL,
                old_status TEXT,
                new_status TEXT,
                changed_at TEXT NOT NULL,
                FOREIGN KEY (ticket_id) REFERENCES tickets(id) ON DELETE CASCADE
            );
            """
        )

        # Индексы для ускорения фильтрации и выборки истории
        conn.execute("CREATE INDEX IF NOT EXISTS idx_tickets_status ON tickets(status);")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_tickets_priority ON tickets(priority);")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_audit_ticket_id ON ticket_audit_log(ticket_id);")


def add_audit_entry(
    conn: sqlite3.Connection,
    ticket_id: int,
    action: str,
    old_status: str | None,
    new_status: str | None,
) -> None:
    """Добавляет запись об изменении заявки в таблицу аудита."""
    conn.execute(
        """
        INSERT INTO ticket_audit_log (ticket_id, action, old_status, new_status, changed_at)
        VALUES (?, ?, ?, ?, ?)
        """,
        (ticket_id, action, old_status, new_status, utc_now_iso()),
    )
