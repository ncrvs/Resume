# SysMonitor API

API на Python для просмотра загрузки процессора, памяти, дисков и сети. Показывает список процессов. Снимки состояния можно сохранять в SQLite, а метрики доступны в формате Prometheus.

## Запуск

```text
python -m pip install -r requirements.txt
python -m uvicorn main:app --port 8001
```

Документация доступна на http://127.0.0.1:8001/docs, метрики - на `/metrics`.

Тесты можно запустить командой `python -m unittest discover -s tests -v`.
