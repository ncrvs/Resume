"""HelpDesk Tickets REST API на FastAPI + SQLite."""

from contextlib import asynccontextmanager
from typing import List, Optional

from fastapi import FastAPI, HTTPException, Query, Response, status

from database import add_audit_entry, get_connection, init_db, utc_now_iso
from models import (
    AuditLogResponse,
    PriorityType,
    StatusType,
    TicketCreate,
    TicketResponse,
    TicketStats,
    TicketUpdate,
)


@asynccontextmanager
async def lifespan(_: FastAPI):
    """Инициализация схемы БД при запуске приложения."""
    init_db()
    yield


app = FastAPI(
    title="HelpDesk Tickets API",
    description="REST API для приема, обработки и аудита заявок технической поддержки",
    version="2.0.0",
    lifespan=lifespan,
)


@app.get("/health", summary="Проверка работоспособности сервиса")
def health_check():
    """Проверяет доступность API и подключение к SQLite."""
    with get_connection() as conn:
        conn.execute("SELECT 1").fetchone()
    return {"status": "ok", "service": "helpdesk-api", "timestamp": utc_now_iso()}


@app.get("/tickets", response_model=List[TicketResponse], summary="Список заявок с фильтрами и пагинацией")
def list_tickets(
    ticket_status: Optional[StatusType] = Query(default=None, alias="status", description="Фильтр по статусу"),
    priority: Optional[PriorityType] = Query(default=None, description="Фильтр по приоритету"),
    search: Optional[str] = Query(default=None, min_length=1, description="Поиск по пользователю, ПК, отделу или описанию"),
    limit: int = Query(default=20, ge=1, le=100, description="Количество записей на странице"),
    offset: int = Query(default=0, ge=0, description="Смещение для пагинации"),
):
    """Возвращает список заявок с поддержкой фильтрации и постраничного вывода."""
    conditions = []
    params: list = []

    if ticket_status is not None:
        conditions.append("status = ?")
        params.append(ticket_status)

    if priority is not None:
        conditions.append("priority = ?")
        params.append(priority)

    if search:
        pattern = f"%{search}%"
        conditions.append("(user_name LIKE ? OR pc_name LIKE ? OR department LIKE ? OR issue LIKE ?)")
        params.extend([pattern, pattern, pattern, pattern])

    where_clause = f"WHERE {' AND '.join(conditions)}" if conditions else ""
    query = f"""
        SELECT id, user_name, pc_name, department, issue, priority, status, assignee, created_at, updated_at
        FROM tickets
        {where_clause}
        ORDER BY id DESC
        LIMIT ? OFFSET ?
    """
    params.extend([limit, offset])

    with get_connection() as conn:
        rows = conn.execute(query, params).fetchall()
    return [dict(row) for row in rows]


@app.get("/tickets/{ticket_id}", response_model=TicketResponse, summary="Получить заявку по ID")
def get_ticket(ticket_id: int):
    """Возвращает подробную информацию о конкретной заявке."""
    with get_connection() as conn:
        row = conn.execute(
            """
            SELECT id, user_name, pc_name, department, issue, priority, status, assignee, created_at, updated_at
            FROM tickets
            WHERE id = ?
            """,
            (ticket_id,),
        ).fetchone()

    if row is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Заявка #{ticket_id} не найдена")
    return dict(row)


@app.post(
    "/tickets",
    response_model=TicketResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Создать новую заявку",
)
def create_ticket(payload: TicketCreate):
    """Создаёт заявку в БД и фиксирует событие создания в журнале аудита."""
    now = utc_now_iso()
    with get_connection() as conn:
        cursor = conn.execute(
            """
            INSERT INTO tickets (
                user_name, pc_name, department, issue, priority, status, assignee, created_at, updated_at
            )
            VALUES (?, ?, ?, ?, ?, 'open', ?, ?, ?)
            """,
            (
                payload.user_name,
                payload.pc_name,
                payload.department,
                payload.issue,
                payload.priority,
                payload.assignee,
                now,
                now,
            ),
        )
        ticket_id = cursor.lastrowid
        assert ticket_id is not None

        add_audit_entry(conn, ticket_id=ticket_id, action="created", old_status=None, new_status="open")

        row = conn.execute("SELECT * FROM tickets WHERE id = ?", (ticket_id,)).fetchone()
    return dict(row)


@app.patch("/tickets/{ticket_id}", response_model=TicketResponse, summary="Частично обновить заявку")
def update_ticket(ticket_id: int, payload: TicketUpdate):
    """Обновляет переданные поля заявки и записывает факт изменения в ticket_audit_log."""
    updates = payload.model_dump(exclude_unset=True)
    if not updates:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Не передано ни одного поля для обновления",
        )

    with get_connection() as conn:
        existing = conn.execute("SELECT * FROM tickets WHERE id = ?", (ticket_id,)).fetchone()
        if existing is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Заявка #{ticket_id} не найдена")

        old_status = existing["status"]
        new_status = updates.get("status", old_status)

        # Разрешённый белый список колонок для защиты от SQL-инъекций
        allowed_fields = {"department", "issue", "priority", "status", "assignee"}
        set_parts = []
        values: list = []
        for field, value in updates.items():
            if field in allowed_fields:
                set_parts.append(f"{field} = ?")
                values.append(value)

        set_parts.append("updated_at = ?")
        values.append(utc_now_iso())
        values.append(ticket_id)

        conn.execute(f"UPDATE tickets SET {', '.join(set_parts)} WHERE id = ?", values)

        changed_fields = ", ".join(sorted(updates.keys()))
        action = f"updated ({changed_fields})"
        add_audit_entry(conn, ticket_id=ticket_id, action=action, old_status=old_status, new_status=new_status)

        row = conn.execute("SELECT * FROM tickets WHERE id = ?", (ticket_id,)).fetchone()
    return dict(row)


@app.put("/tickets/{ticket_id}/close", response_model=TicketResponse, summary="Быстро закрыть заявку")
def close_ticket(ticket_id: int):
    """Переводит заявку в статус closed и добавляет запись в аудит."""
    with get_connection() as conn:
        existing = conn.execute("SELECT * FROM tickets WHERE id = ?", (ticket_id,)).fetchone()
        if existing is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Заявка #{ticket_id} не найдена")

        old_status = existing["status"]
        now = utc_now_iso()
        conn.execute(
            "UPDATE tickets SET status = 'closed', updated_at = ? WHERE id = ?",
            (now, ticket_id),
        )
        add_audit_entry(conn, ticket_id=ticket_id, action="closed", old_status=old_status, new_status="closed")

        row = conn.execute("SELECT * FROM tickets WHERE id = ?", (ticket_id,)).fetchone()
    return dict(row)


@app.get(
    "/tickets/{ticket_id}/history",
    response_model=List[AuditLogResponse],
    summary="История изменений заявки",
)
def get_ticket_history(ticket_id: int):
    """Возвращает хронологическую историю изменений заявки из ticket_audit_log."""
    with get_connection() as conn:
        exists = conn.execute("SELECT 1 FROM tickets WHERE id = ?", (ticket_id,)).fetchone()
        if exists is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Заявка #{ticket_id} не найдена")

        rows = conn.execute(
            """
            SELECT id, ticket_id, action, old_status, new_status, changed_at
            FROM ticket_audit_log
            WHERE ticket_id = ?
            ORDER BY id ASC
            """,
            (ticket_id,),
        ).fetchall()
    return [dict(row) for row in rows]


@app.delete("/tickets/{ticket_id}", status_code=status.HTTP_204_NO_CONTENT, summary="Удалить заявку")
def delete_ticket(ticket_id: int):
    """Удаляет заявку и связанную историю аудита (ON DELETE CASCADE)."""
    with get_connection() as conn:
        cursor = conn.execute("DELETE FROM tickets WHERE id = ?", (ticket_id,))
        if cursor.rowcount == 0:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Заявка #{ticket_id} не найдена")
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@app.get("/stats", response_model=TicketStats, summary="Статистика заявок по статусам и приоритетам")
def get_stats():
    """Вычисляет агрегированную статистику с помощью SQL GROUP BY."""
    with get_connection() as conn:
        total_row = conn.execute("SELECT COUNT(*) AS cnt FROM tickets").fetchone()
        status_rows = conn.execute("SELECT status, COUNT(*) AS cnt FROM tickets GROUP BY status").fetchall()
        priority_rows = conn.execute("SELECT priority, COUNT(*) AS cnt FROM tickets GROUP BY priority").fetchall()

    return TicketStats(
        total=total_row["cnt"] if total_row else 0,
        by_status={row["status"]: row["cnt"] for row in status_rows},
        by_priority={row["priority"]: row["cnt"] for row in priority_rows},
    )
