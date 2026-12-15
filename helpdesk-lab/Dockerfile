FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY api.py monitor.py ./
COPY web ./web
USER 10001
CMD ["uvicorn", "api:app", "--host", "0.0.0.0", "--no-access-log"]
