# Стенд на Docker Compose

Стенд запускает HelpDesk API и SysMonitor API. Nginx принимает запросы и передаёт их сервисам. Папки обоих API должны остаться рядом с папкой стенда.

Из этой папки выполни:

```text
docker compose up --build -d
docker compose ps
```

Главная страница доступна на http://localhost:8080/. Документация API находится по путям `/helpdesk/docs` и `/monitor/docs`.

Для остановки выполни `docker compose down`.
