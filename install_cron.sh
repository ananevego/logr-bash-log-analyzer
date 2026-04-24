#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOGR="$SCRIPT_DIR/logr.sh"
CRON_LOG="$SCRIPT_DIR/cron.log"
CRON_MARKER="# logr-cron"

# Расписание по умолчанию
CRON_SCHEDULE="0 9 * * *"

usage() {
    cat <<EOF

Использование: $(basename "$0") [опции]

Опции:
  --schedule "<распиание в формате cron>
  --uninstall
  --help

EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --schedule)
                CRON_SCHEDULE="${2:?'--schedule требует значения, например: "0 9 * * *"'}"
		        shift 2
                ;;
            --uninstall) uninstall; exit 0 ;;
            --help) usage; exit 0 ;;
            *) echo "Неизвестный аргумент: $1"; usage; exit 1;;
         esac
     done
}

install() {
    [[ ! -x "$LOGR" ]] && { echo "Ошибка: $LOGR не найден или не исполняемый"; exit 1; }

    if crontab -l 2>/dev/null | grep -q "$CRON_MARKER"; then
        echo "Задача уже установлена. Используй --uninstall сначала."
        exit 0
    fi

    local cron_job="$CRON_SCHEDULE $LOGR >> $CRON_LOG 2>&1 $CRON_MARKER"
    { crontab -l 2>/dev/null; echo "$cron_job"; } | crontab -

    echo "Установлено: $CRON_SCHEDULE"
    echo "Логи: $CRON_LOG"
}

uninstall() {
    if ! crontab -l 2>/dev/null | grep -q "$CRON_MARKER"; then
        echo "Задача не найдена."
        exit 0
    fi
    crontab -l 2>/dev/null | grep -v "$CRON_MARKER" | crontab -
    echo "Задача удалена."
}

parse_args "$@"
install


