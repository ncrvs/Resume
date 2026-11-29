#!/usr/bin/env bash
# =============================================================================
# Скрипт резервного копирования MySQL 8 (Linux / Bash)
# Возможности:
#   - Консистентный онлайн-дамп InnoDB (--single-transaction --routines --triggers)
#   - Сжатие gzip + генерация контрольной суммы SHA-256
#   - Автоматическая ротация бэкапов старше RETENTION_DAYS (по умолчанию 7 дней)
#   - Необязательная проверка восстановления во временную БД (--verify-restore)
# =============================================================================

set -euo pipefail

# Конфигурация (переопределяется через переменные окружения)
DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-3306}"
DB_NAME="${DB_NAME:-project_org_db}"
DB_USER="${DB_USER:-mysql_backup}"
# Пароль лучше хранить в ~/.my.cnf с правами chmod 600 вместо передачи в CLI
BACKUP_DIR="${BACKUP_DIR:-/var/backups/mysql}"
RETENTION_DAYS="${RETENTION_DAYS:-7}"
VERIFY_RESTORE="${1:-}"

TIMESTAMP="$(date '+%Y%m%d_%H%M%S')"
BACKUP_FILE="${BACKUP_DIR}/${DB_NAME}_${TIMESTAMP}.sql.gz"
SHA_FILE="${BACKUP_FILE}.sha256"
LOG_FILE="${BACKUP_DIR}/backup.log"

mkdir -p "${BACKUP_DIR}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}"
}

log "=== Старт резервного копирования БД '${DB_NAME}' ==="

# 1. Создание логического бэкапа без блокировки рабочих таблиц InnoDB
mysqldump \
    --host="${DB_HOST}" \
    --port="${DB_PORT}" \
    --user="${DB_USER}" \
    --single-transaction \
    --quick \
    --routines \
    --triggers \
    --events \
    --set-gtid-purged=OFF \
    --databases "${DB_NAME}" | gzip -9 > "${BACKUP_FILE}"

# 2. Проверка ненулевого размера и расчёт SHA-256
if [[ ! -s "${BACKUP_FILE}" ]]; then
    log "ERROR: Файл бэкапа пустой: ${BACKUP_FILE}"
    exit 1
fi

sha256sum "${BACKUP_FILE}" > "${SHA_FILE}"
gzip -t "${BACKUP_FILE}"
FILE_SIZE="$(du -h "${BACKUP_FILE}" | awk '{print $1}')"
log "OK: Бэкап создан (${FILE_SIZE}): ${BACKUP_FILE}"

# 3. Опциональная проверка восстановления (DR-тест) во временную БД
if [[ "${VERIFY_RESTORE}" == "--verify-restore" ]]; then
    VERIFY_DB="${DB_NAME}_verify_${TIMESTAMP}"
    log "Запуск тестового восстановления в '${VERIFY_DB}'..."
    mysql --host="${DB_HOST}" --port="${DB_PORT}" --user="${DB_USER}" \
        -e "CREATE DATABASE \`${VERIFY_DB}\`;"
    # Подменяем имя БД в дампе на временную и прогоняем восстановление
    gunzip -c "${BACKUP_FILE}" \
        | sed -E "s/CREATE DATABASE (IF NOT EXISTS )?\`${DB_NAME}\`/CREATE DATABASE IF NOT EXISTS \`${VERIFY_DB}\`/g; s/USE \`${DB_NAME}\`;/USE \`${VERIFY_DB}\`;/g" \
        | mysql --host="${DB_HOST}" --port="${DB_PORT}" --user="${DB_USER}"
    TABLE_CNT="$(mysql --host="${DB_HOST}" --port="${DB_PORT}" --user="${DB_USER}" -Nse \
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${VERIFY_DB}';")"
    mysql --host="${DB_HOST}" --port="${DB_PORT}" --user="${DB_USER}" \
        -e "DROP DATABASE \`${VERIFY_DB}\`;"
    log "OK: Тестовое восстановление успешно (проверено таблиц/представлений: ${TABLE_CNT})."
fi

# 4. Ротация старых архивов и контрольных сумм
DELETED_COUNT="$(find "${BACKUP_DIR}" -maxdepth 1 -type f \( -name "${DB_NAME}_*.sql.gz" -o -name "${DB_NAME}_*.sha256" \) -mtime +"${RETENTION_DAYS}" -print -delete | wc -l)"
log "Ротация завершена: удалено устаревших файлов (> ${RETENTION_DAYS} дн.) — ${DELETED_COUNT}."
log "=== Резервное копирование завершено успешно ==="
