"""Pydantic v2 схемы для валидации запросов и ответов HelpDesk API."""

from typing import Dict, Literal, Optional
from pydantic import BaseModel, ConfigDict, Field

# Допустимые значения приоритета и статуса заявки
PriorityType = Literal["low", "medium", "high", "critical"]
StatusType = Literal["open", "in_progress", "resolved", "closed"]


class TicketCreate(BaseModel):
    """Схема создания новой заявки (POST /tickets)."""

    user_name: str = Field(..., min_length=2, max_length=100, description="ФИО или логин сотрудника")
    pc_name: str = Field(..., min_length=2, max_length=64, description="Имя компьютера / инвентарный номер")
    department: str = Field(default="Общий", min_length=2, max_length=100, description="Отдел сотрудника")
    issue: str = Field(..., min_length=5, max_length=2000, description="Подробное описание проблемы")
    priority: PriorityType = Field(default="medium", description="Приоритет: low, medium, high, critical")
    assignee: Optional[str] = Field(default=None, max_length=100, description="Назначенный специалист поддержки")

    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "user_name": "Анна Смирнова",
                "pc_name": "WS-ACC-01",
                "department": "Бухгалтерия",
                "issue": "Не подключается корпоративный VPN (ошибка 809)",
                "priority": "high",
                "assignee": "Иван Петров",
            }
        }
    )


class TicketUpdate(BaseModel):
    """Схема частичного обновления заявки (PATCH /tickets/{ticket_id})."""

    department: Optional[str] = Field(default=None, min_length=2, max_length=100)
    issue: Optional[str] = Field(default=None, min_length=5, max_length=2000)
    priority: Optional[PriorityType] = None
    status: Optional[StatusType] = None
    assignee: Optional[str] = Field(default=None, max_length=100)


class TicketResponse(BaseModel):
    """Схема ответа с полными данными заявки."""

    id: int
    user_name: str
    pc_name: str
    department: str
    issue: str
    priority: PriorityType
    status: StatusType
    assignee: Optional[str] = None
    created_at: str
    updated_at: str

    model_config = ConfigDict(from_attributes=True)


class AuditLogResponse(BaseModel):
    """Запись из журнала аудита изменений заявки."""

    id: int
    ticket_id: int
    action: str
    old_status: Optional[str] = None
    new_status: Optional[str] = None
    changed_at: str


class TicketStats(BaseModel):
    """Сводная статистика заявок по статусам и приоритетам."""

    total: int
    by_status: Dict[str, int]
    by_priority: Dict[str, int]
