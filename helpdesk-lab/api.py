import os
from secrets import compare_digest
from typing import Annotated, Literal

import psycopg
from fastapi import APIRouter, Depends, FastAPI, HTTPException, Path, Query, Security
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from pathlib import Path as FilePath
from fastapi.security import APIKeyHeader
from psycopg.rows import dict_row
from pydantic import BaseModel, ConfigDict, Field

app = FastAPI(title="Office HelpDesk")
header = APIKeyHeader(name="X-API-Key", auto_error=False)
operator = os.environ["OPERATOR_KEY"].encode()
reader = os.environ["READER_KEY"].encode()
if min(len(operator), len(reader)) < 32 or operator == reader:
    raise ValueError("Нужны два разных ключа длиной от 32 байт")
Priority = Literal["low", "medium", "high", "critical"]
Status = Literal["open", "in_progress", "resolved", "closed"]
TicketId = Annotated[int, Path(gt=0, le=2**63 - 1)]


def authorize(key: str = Security(header)):
    token = (key or "").encode()
    if compare_digest(token, operator):
        return "operator"
    if compare_digest(token, reader):
        return "reader"
    raise HTTPException(401, "Требуется ключ")


def write_access(role: str = Depends(authorize)):
    if role != "operator":
        raise HTTPException(403, "Только чтение")


desk = APIRouter(dependencies=[Depends(authorize)])
write = [Depends(write_access)]


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    def model_post_init(self, context):
        if any(isinstance(v, str) and "\x00" in v for v in vars(self).values()):
            raise ValueError("Недопустимый символ")


class Ticket(Input):
    requester: str = Field(min_length=2, max_length=100)
    device: str = Field(min_length=2, max_length=64)
    issue: str = Field(min_length=5, max_length=2000)
    priority: Priority = "medium"


class Change(Input):
    status: Status | None = None
    priority: Priority | None = None
    assignee: str | None = Field(None, min_length=2, max_length=100)


def connect():
    return psycopg.connect(user="desk_app", connect_timeout=3,
                           options="-c statement_timeout=5000", row_factory=dict_row)


@app.exception_handler(psycopg.Error)
async def unavailable(request, error):
    return JSONResponse({"detail": "Ошибка базы данных"}, status_code=503)


@app.get("/health")
def health():
    with connect() as db:
        db.execute("SELECT t.id, h.id FROM tickets t, history h LIMIT 0")
    return {"status": "ok"}


@desk.get("/me")
def identity(role: str = Depends(authorize)):
    return {"role": role}


@desk.post("/tickets", status_code=201, dependencies=write)
def create(ticket: Ticket):
    with connect() as db:
        return db.execute("""
            INSERT INTO tickets(requester, device, issue, priority)
            VALUES (%(requester)s, %(device)s, %(issue)s, %(priority)s)
            RETURNING *
        """, ticket.model_dump()).fetchone()


@desk.get("/tickets")
def queue(status: Status | None = None, priority: Priority | None = None,
          limit: int = Query(25, ge=1, le=100), offset: int = Query(0, ge=0, le=10**9)):
    with connect() as db:
        return db.execute("""
            SELECT * FROM tickets WHERE (%s::text IS NULL OR status = %s)
            AND (%s::text IS NULL OR priority = %s)
            ORDER BY id DESC LIMIT %s OFFSET %s
        """, (status, status, priority, priority, limit, offset)).fetchall()


def required(row):
    if not row:
        raise HTTPException(404, "Заявка не найдена")
    return row


@desk.get("/tickets/{ticket_id}")
def detail(ticket_id: TicketId):
    with connect() as db:
        return required(db.execute("SELECT * FROM tickets WHERE id=%s", (ticket_id,)).fetchone())


@desk.patch("/tickets/{ticket_id}", dependencies=write)
def update(ticket_id: TicketId, change: Change):
    fields = change.model_dump(exclude_unset=True)
    if not fields or any(value is None and key != "assignee" for key, value in fields.items()):
        raise HTTPException(422, "Проверьте поля изменения")
    with connect() as db:
        return required(db.execute("""
            UPDATE tickets SET status=coalesce(%s,status), priority=coalesce(%s,priority),
                assignee=CASE WHEN %s THEN %s ELSE assignee END, updated_at=clock_timestamp()
            WHERE id=%s RETURNING *
        """, (change.status, change.priority, "assignee" in fields,
              change.assignee, ticket_id)).fetchone())


@desk.get("/tickets/{ticket_id}/history")
def history(ticket_id: TicketId):
    with connect() as db:
        return required(db.execute(
            "SELECT * FROM history WHERE ticket_id=%s ORDER BY id", (ticket_id,)
        ).fetchall())


@desk.get("/stats")
def stats():
    with connect() as db:
        return db.execute("""
            SELECT status, priority, count(*) AS total FROM tickets
            GROUP BY status, priority ORDER BY status, priority
        """).fetchall()


app.include_router(desk)
app.mount("/", StaticFiles(directory=FilePath(__file__).parent / "web", html=True))
