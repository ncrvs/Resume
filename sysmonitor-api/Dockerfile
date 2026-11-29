FROM python:3.11-slim

WORKDIR /app

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    SYSMONITOR_DB_PATH=/app/data/metrics.db \
    CPU_ALERT_THRESHOLD=85 \
    RAM_ALERT_THRESHOLD=90 \
    DISK_ALERT_THRESHOLD=90

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY main.py ./

RUN mkdir -p /app/data

EXPOSE 8001

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8001"]
