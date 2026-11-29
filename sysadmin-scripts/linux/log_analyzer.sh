#!/usr/bin/env bash
# =============================================================================
# Анализатор логов Nginx access.log и SSH auth.log (awk / sort / uniq)
# Использование:
#   ./log_analyzer.sh --nginx /var/log/nginx/access.log --auth /var/log/auth.log
# =============================================================================

set -euo pipefail

NGINX_LOG="/var/log/nginx/access.log"
AUTH_LOG="/var/log/auth.log"
TOP_N=10

while [[ $# -gt 0 ]]; do
    case "$1" in
        --nginx) NGINX_LOG="$2"; shift 2 ;;
        --auth)  AUTH_LOG="$2";  shift 2 ;;
        --top)   TOP_N="$2";     shift 2 ;;
        -h|--help)
            echo "Использование: $0 [--nginx <path>] [--auth <path>] [--top N]"
            exit 0
            ;;
        *)
            echo "Неизвестный параметр: $1" >&2
            exit 1
            ;;
    esac
done

echo "================================================================="
echo "  АНАЛИЗ ЖУРНАЛОВ БЕЗОПАСНОСТИ И ВЕБ-ТРАФИКА ($(date '+%Y-%m-%d %H:%M'))"
echo "================================================================="

# -----------------------------------------------------------------------------
# 1. Анализ Nginx access.log (combined формат)
# -----------------------------------------------------------------------------
if [[ -r "${NGINX_LOG}" ]]; then
    echo -e "\n[NGINX] Файл: ${NGINX_LOG}"

    echo -e "\n--- Топ-${TOP_N} IP-адресов по числу запросов ---"
    awk '{print $1}' "${NGINX_LOG}" | sort | uniq -c | sort -rn | head -n "${TOP_N}"

    echo -e "\n--- Распределение HTTP-кодов ответа ---"
    awk '{print $9}' "${NGINX_LOG}" | grep -E '^[0-9]{3}$' | sort | uniq -c | sort -rn

    echo -e "\n--- Топ-${TOP_N} URL с ошибками 4xx / 5xx ---"
    awk '$9 ~ /^[45][0-9][0-9]$/ {print $9, $7}' "${NGINX_LOG}" \
        | sort | uniq -c | sort -rn | head -n "${TOP_N}"

    ERR_5XX="$(awk '$9 ~ /^5[0-9][0-9]$/ {c++} END {print c+0}' "${NGINX_LOG}")"
    echo -e "\nВсего серверных ошибок 5xx: ${ERR_5XX}"
else
    echo -e "\n[NGINX] Файл не найден или недоступен для чтения: ${NGINX_LOG}"
fi

# -----------------------------------------------------------------------------
# 2. Анализ SSH auth.log (поиск попыток brute-force)
# -----------------------------------------------------------------------------
if [[ -r "${AUTH_LOG}" ]]; then
    echo -e "\n[SSH AUTH] Файл: ${AUTH_LOG}"

    echo -e "\n--- Топ-${TOP_N} IP с неудачными попытками входа SSH (Failed password) ---"
    awk '/sshd/ && /Failed password/ {
        for (i = 1; i <= NF; i++) {
            if ($i == "from" && (i + 1) <= NF) {
                print $(i + 1)
            }
        }
    }' "${AUTH_LOG}" | sort | uniq -c | sort -rn | head -n "${TOP_N}"

    echo -e "\n--- Топ-${TOP_N} перебираемых несуществующих логинов (Invalid user) ---"
    awk '/sshd/ && /Invalid user/ {
        for (i = 1; i <= NF; i++) {
            if ($i == "user" && (i + 1) <= NF) {
                print $(i + 1)
            }
        }
    }' "${AUTH_LOG}" | sort | uniq -c | sort -rn | head -n "${TOP_N}"

    echo -e "\n--- Последние 5 успешных SSH-входов ---"
    grep -E "sshd.*Accepted (password|publickey)" "${AUTH_LOG}" | tail -n 5 || true
else
    echo -e "\n[SSH AUTH] Файл не найден или недоступен для чтения: ${AUTH_LOG}"
fi
