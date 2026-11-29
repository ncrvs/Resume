#!/usr/bin/env bash
# =============================================================================
# Резервное копирование каталогов Linux с SHA-256 и автоматической ротацией
# Использование:
#   ./backup_rotate.sh /etc /var/www/html
#   BACKUP_DIR=/var/backups/app RETENTION_DAYS=14 ./backup_rotate.sh /srv/data
# =============================================================================

set -euo pipefail

BACKUP_DIR="${BACKUP_DIR:-/var/backups/sysadmin}"
BACKUP_PREFIX="${BACKUP_PREFIX:-server_backup}"
RETENTION_DAYS="${RETENTION_DAYS:-7}"
LOG_FILE="${BACKUP_DIR}/backup_rotate.log"

if [[ $# -lt 1 ]]; then
    echo "Использование: $0 <путь_1> [путь_2 ...]" >&2
    exit 1
fi

mkdir -p "${BACKUP_DIR}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}"
}

TIMESTAMP="$(date '+%Y%m%d_%H%M%S')"
ARCHIVE_PATH="${BACKUP_DIR}/${BACKUP_PREFIX}_${TIMESTAMP}.tar.gz"
SHA_PATH="${ARCHIVE_PATH}.sha256"

# Проверка существования всех переданных путей
VALID_SOURCES=()
for src in "$@"; do
    if [[ -e "${src}" ]]; then
        VALID_SOURCES+=("${src}")
    else
        log "WARN: Путь не найден и пропущен: ${src}"
    fi
done

if [[ ${#VALID_SOURCES[@]} -eq 0 ]]; then
    log "ERROR: Нет доступных каталогов/файлов для резервного копирования."
    exit 1
fi

log "=== Старт бэкапа: ${VALID_SOURCES[*]} ==="

# Архивирование с сохранением прав и проверкой целостности
tar -czf "${ARCHIVE_PATH}" "${VALID_SOURCES[@]}"
tar -tzf "${ARCHIVE_PATH}" > /dev/null

sha256sum "${ARCHIVE_PATH}" > "${SHA_PATH}"
SIZE_HUMAN="$(du -h "${ARCHIVE_PATH}" | awk '{print $1}')"
log "OK: Создан архив ${ARCHIVE_PATH} (${SIZE_HUMAN}), контрольная сумма: ${SHA_PATH}"

# Ротация старых бэкапов и их .sha256 файлов
REMOVED="$(find "${BACKUP_DIR}" -maxdepth 1 -type f \
    \( -name "${BACKUP_PREFIX}_*.tar.gz" -o -name "${BACKUP_PREFIX}_*.sha256" \) \
    -mtime +"${RETENTION_DAYS}" -print -delete | wc -l)"

log "Ротация (> ${RETENTION_DAYS} дн.): удалено файлов — ${REMOVED}."
log "=== Резервное копирование успешно завершено ==="
