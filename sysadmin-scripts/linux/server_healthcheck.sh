#!/usr/bin/env bash
# =============================================================================
# Комплексная проверка состояния Linux-сервера (CPU, RAM, диски, systemd, порты)
# Использование:
#   ./server_healthcheck.sh
#   SERVICES="nginx ssh docker" DISK_WARN_PCT=80 ./server_healthcheck.sh
# =============================================================================

set -euo pipefail

DISK_WARN_PCT="${DISK_WARN_PCT:-80}"
SERVICES="${SERVICES:-ssh nginx cron}"

print_header() {
    printf '\n==================== %s ====================\n' "$1"
}

echo "Хост: $(hostname -f 2>/dev/null || hostname) | Дата: $(date '+%Y-%m-%d %H:%M:%S')"
echo "Ядро: $(uname -srm)"

# 1. Нагрузка CPU и Uptime
print_header "1. CPU & Uptime"
uptime
CORES="$(nproc 2>/dev/null || echo 1)"
LOAD_1M="$(awk '{print $1}' /proc/loadavg)"
echo "Количество ядер CPU: ${CORES} | Load Average (1m): ${LOAD_1M}"

# 2. Оперативная память
print_header "2. Оперативная память (RAM / Swap)"
free -h

# 3. Дисковое пространство с проверкой порога
print_header "3. Дисковое пространство (порог алерта: ${DISK_WARN_PCT}%)"
df -h -x tmpfs -x devtmpfs
echo "--- Проверка переполнения разделов ---"
ALERT_FOUND=0
while read -r fs size used avail pct mount; do
    pct_num="${pct%\%}"
    if [[ "${pct_num}" -ge "${DISK_WARN_PCT}" ]]; then
        echo "[WARNING] Раздел ${mount} (${fs}) заполнен на ${pct} (свободно ${avail})"
        ALERT_FOUND=1
    fi
done < <(df -P -x tmpfs -x devtmpfs | awk 'NR>1 {print $1, $2, $3, $4, $5, $6}')

if [[ "${ALERT_FOUND}" -eq 0 ]]; then
    echo "[OK] Все разделы ниже порога ${DISK_WARN_PCT}%."
fi

# 4. Статус ключевых systemd-сервисов
print_header "4. Статус служб systemd"
if command -v systemctl >/dev/null 2>&1; then
    for svc in ${SERVICES}; do
        state="$(systemctl is-active "${svc}" 2>/dev/null || true)"
        if [[ "${state}" == "active" ]]; then
            printf "  [OK]   %-20s : %s\n" "${svc}" "${state}"
        else
            printf "  [FAIL] %-20s : %s\n" "${svc}" "${state:-not-found}"
        fi
    done
    echo "--- Упавшие юниты (systemctl --failed) ---"
    systemctl --failed --no-pager --no-legend || true
else
    echo "systemctl недоступен в текущей среде."
fi

# 5. Открытые сетевые порты
print_header "5. Слушающие TCP/UDP порты (ss -tulpn)"
if command -v ss >/dev/null 2>&1; then
    ss -tulpn
else
    echo "Утилита ss не найдена."
fi
