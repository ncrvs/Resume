# HelpDesk API

Простой API для заявок техподдержки на Python и FastAPI. Заявки хранятся в SQLite. Их можно создавать, искать по статусу и приоритету, обновлять и смотреть историю изменений.

## Запуск

```text
python -m pip install -r requirements.txt
python -m uvicorn main:app --port 8000
```

Открой http://127.0.0.1:8000/docs, чтобы попробовать запросы из браузера.

Тесты можно запустить командой `python -m unittest discover -s tests -v`.
