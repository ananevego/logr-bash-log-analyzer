# logr — Bash Log Analyzer

CLI-утилита для анализа логов с алертами и отчётами.

## Возможности
- Подсчет ERROR / WARN / INFO
- Топ источников ошибок
- Алерты при превышении порога
- Генерация отчётов
- Интеграция с cron

##  Установка

```bash
chmod +x logr.sh install_cron.sh

## Использование

```bash
./logr.sh sample-logs/app.log

## Примеры

```bash
./logr.sh app.log --level ERROR
./logr.sh app.log --threshold 5


