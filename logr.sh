#!/usr/bin/env bash

# logr - анализатор логов
# Использование: ./logr.sh <файл> [опции]

set -euo pipefail

# Константы
readonly VERSION="0.1.0"
readonly SCRIPT_NAME="$(basename "$0")"
readonly REPORTS_DIR="$(dirname "$0")/reports"

# Цвета
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly GREEN='\033[0;32m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_config() {
    local config_file="${SCRIPT_DIR}/config.cfg"
    if [[ ! -f "$config_file" ]]; then
        warn "config.cfg не найден - используются значения по умолчанию"
        return 0
    fi

    source "$config_file"
    success "Конфиг загружен: $config_file"
}

# Опции
LOG_FILE=""
FILTER_LEVEL="ALL" # ALL / ERROR / WARN / INFO
REPORT_FORMAT="text" # text
ERROR_THRESHOLD=10

# Утилиты вывода
info()    { printf "${CYAN}[INFO]${NC} %s\n" "$*"; }
success() { printf "${GREEN}[OK]${NC}   %s\n" "$*"; }
warn()    { printf "${YELLOW}[WARN]${NC} %s\n" "$*"; }
error()   { printf "${RED}[ERROR]${NC} %s\n" "$*" >&2; exit 1; }

# Помощь
usage() {
    printf "\n${BOLD}logr v${VERSION}${NC} - анализатор логов\n"
    cat <<EOF

Использование:
  $SCRIPT_NAME <файл.log> [опции]

Опции:
  --level <ALL|ERROR|WARN|INFO> фильтр по уровню
  --report <text> формат отчета
  --threshold <число> порог алерта
  --help справка
  --version версия

Примеры:
  $SCRIPT_NAME app.log
  $SCRIPT_NAME app.log --level ERROR
  $SCRIPT_NAME app.log --level ERROR --report text --threshold 5

EOF
}

# Валидация файла
validate_input() {
    local file="$1"

    [[ -z "$file" ]] && error "Файл лога не указан. Используй: $SCRIPT_NAME <файл> --help"
    [[ ! -f "$file" ]] && error "Файл не найден: $file"
    [[ ! -r "$file" ]] && error "Нет прав на чтение файла: $file"
    [[ ! -s "$file" ]] && error "Файл пустой: $file"

    success "Файл: $file ($(wc -l < "$file" | xargs) строк)"
}

# Разбор аргументов
pars_args() {
    case "${1:-}" in
        --help) usage; exit 0 ;;
        --version) echo "$SCRIPT_NAME v$VERSION"; exit  ;;
        "") usage; exit 1 ;;
        -*) error "Первым аргументом должен быть файл лога, а не флаг" ;;
        *) LOG_FILE="$1"; shift ;;
    esac

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --level)
                FILTER_LEVEL="${2:?'--level требует значение: ALL | ERROR | WARN | INFO'}"
                shift 2
                ;;
            --report)
                REPORT_FORMAT="${2:?'--report требует значение: text'}"
                shift 2
                ;;
            --threshold)
                ERROR_THRESHOLD="${2:?'--threshold требует числовое значение'}"
                shift 2
                ;;
            *)
                error "Неизвестный аргумент: $1. Используй --help"
                ;;
        esac
    done
}
pars_log() {
    local file="$1"
    local level="$2"
    local total errors warns infos
    local top_level

    total=$(wc -l < "$file" | xargs)
    errors=$(grep -c " ERROR " "$file" 2>/dev/null || echo 0)
    warns=$(grep -c " WARN " "$file" 2>/dev/null || echo 0)
    infos=$(grep -c " INFO " "$file" 2>/dev/null || echo 0)

    if [[ "$level" == "ALL" ]]; then
        top_level="ERROR"
    else
        top_level="$level"
    fi

    printf "\n${BOLD}Сводка по файлу: %s${NC}\n" "$file"
    printf "Всего строк: %s\n" "$total"
    printf "${RED}ERRORS${NC}: %s\n" "$errors"
    printf "${YELLOW}WARN${NC}: %s\n" "$warns"
    printf "${GREEN}INFO${NC}: %s\n" "$infos"
    printf "\n"

    printf "${BOLD}Топ источников %s:${NC}\n" "$top_level"
    grep " ${top_level} " "$file" \
        | awk '{print $4}' \
        | sort \
        | uniq -c \
        | sort -rn \
        | head -3 \
        | awk '{printf "%s раз - %s\n", $1, $2}'
    printf "\n"

    if [[ "$level" != "ALL" ]]; then
        printf "${BOLD}Строки с уровнем %s:${NC}\n" "$level"
        grep -n " $level " "$file" || printf " Ничего не найдено\n"
        printf "\n"
    fi

    printf "${BOLD}Последние ошибки:${NC}\n" "$top_level"
    grep " ${top_level} " "$file" \
        | tail -3 \
        | awk '{
            msg = ""
            for (i=5; i<=NF; i++) msg = msg " " $i
            printf "%s %s %-10s -%s\n", $1, $2, $4, msg
        }'
    printf "\n"
}

check_threshold() {
    local errors="$1"
    local threshold="$2"
    local file="$3"

    if [[ "$errors" -gt "$threshold" ]]; then
        printf "${RED}${BOLD}АЛЕРТ:${NC} найдено %s ошибок - превышен порог %s\n" \
        "$errors" "$threshold"

        local alert_file="${REPORTS_DIR}/alerts.log"
        mkdir -p "$REPORTS_DIR"
        printf "[%s] АЛЕРТ: %s ошибок in %s (threshold: %s)\n" \
        "$(date "+%Y-%m-%d %H:%M:%S")" "$errors" "$file" "$threshold" \
        >> "$alert_file"

        success "АЛЕРТ записан в $alert_file"
    else
        success "Ошибок в норме: $errors (порог: $threshold)"
    fi
}

generate_report() {
    local file="$1"
    local errors="$2"
    local warns="$3"
    local infos="$4"
    local total="$5"

    mkdir -p "$REPORTS_DIR"

    local report_file="${REPORTS_DIR}/report_$(date '+%Y-%m-%d_%H-%M-%S').txt"
    cat > "$report_file" << EOF
==========================================
 logr - Отчет по анализу логов
 Файл: $file
 Дата: $(date '+%Y-%m-%d_%H-%M-%S')
==========================================

 Всего строк: $total
 ERROR       : $errors
 WARN       : $warns
 INFO       : $infos

Топ ошибок:
$(grep " ERROR " "$file" \
    | awk '{print $4}' \
    | sort | uniq -c | sort -rn \
    | head -5 \
    | awk '{printf " %s раз - %s\n", $1, $2}')

Последние 5 ошибок:
$(grep " ERROR " "$file" | tail -5 | awk '{
        msg = ""
        for(i=5;i<=NF;i++) msg=msg" "$i
        printf " %s %s %-10s %-s\n", $1,$2,$4,msg
}')
==========================================
EOF

    success "Отчет сохранен: $report_file"
}

cleanup_old_reports() {
    local retention_days="${REPORT_RETENTION_DAYS:-7}"
    local deleted
    deleted=$(find "$REPORTS_DIR" -name "report_*.txt" -mtime "+${retention_days}" -print 2>/dev/null | wc -l | xargs)

    if [[ "$deleted" -gt 0 ]]; then
        find "$REPORTS_DIR" -name "report_*.txt" -mtime "+${retention_days}" -delete
        info "Удалено старых отчетов: $deleted (старше ${retention_days} дней)"
    fi
}

main() {
    load_config
    pars_args "$@"
    validate_input "$LOG_FILE"

    info "Уровень фильтра: $FILTER_LEVEL"
    info "Формат отчета: $REPORT_FORMAT"
    info "Порог алерта: $ERROR_THRESHOLD ошибок"
    printf "\n"

    local errors warns infos total
    total=$(wc -l < "$LOG_FILE" | xargs)
    errors=$(grep -c " ERROR " "$LOG_FILE" 2>/dev/null || echo 0)
    warns=$(grep -c " WARN " "$LOG_FILE" 2>/dev/null || echo 0)
    infos=$(grep -c " INFO " "$LOG_FILE" 2>/dev/null || echo 0)

    pars_log "$LOG_FILE" "$FILTER_LEVEL"
    check_threshold "$errors" "$ERROR_THRESHOLD" "$LOG_FILE"
    printf "\n"
    generate_report "$LOG_FILE" "$errors" "$warns" "$infos" "$total"
    cleanup_old_reports
}

main "$@"
