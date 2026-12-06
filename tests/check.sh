#!/bin/bash
#
# Скрипт автоматической проверки модуля HW_09_timer
# Использование: sudo ./check.sh (из папки tests/)
#

# НЕ используем set -e, так как многие команды могут возвращать ненулевой код
# (например, grep когда ничего не найдено)

# === Определяем пути относительно расположения скрипта ===
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="${PROJECT_ROOT}/build"
KO_PATH="${BUILD_DIR}/timer_hw.ko"
SYSFS_PATH="/sys/kernel/hw09_timer/interval_ms"
MODULE_NAME="timer_hw"
TOTAL_DURATION=300  # 5 минут в секундах

# === Цвета для красивого вывода ===
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# === Счетчики тестов ===
TESTS_PASSED=0
TESTS_FAILED=0

# === Вспомогательные функции ===
log() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

pass() {
    echo -e "${GREEN}[PASS]${NC} $1"
    ((TESTS_PASSED++))
}

fail() {
    echo -e "${RED}[FAIL]${NC} $1"
    ((TESTS_FAILED++))
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

# Проверка условия и вывод PASS/FAIL
check() {
    local description="$1"
    local condition="$2"
    
    if eval "$condition" 2>/dev/null; then
        pass "$description"
    else
        fail "$description"
    fi
}

# Очистка при прерывании (Ctrl+C)
cleanup() {
    log "Прерывание теста. Выгружаю модуль..."
    if lsmod | grep -q "^${MODULE_NAME}" 2>/dev/null; then
        rmmod "$MODULE_NAME" 2>/dev/null || true
    fi
    exit 1
}
trap cleanup SIGINT SIGTERM

# === Начало тестирования ===
echo "========================================"
echo "  Проверка модуля HW_09_timer"
echo "  $(date)"
echo "========================================"
echo ""
log "Скрипт: ${SCRIPT_DIR}"
log "Проект: ${PROJECT_ROOT}"
log "Модуль: ${KO_PATH}"
echo ""

# Проверяем, что скрипт запущен с root
if [ "$EUID" -ne 0 ]; then
    fail "Скрипт должен быть запущен с правами root (sudo)"
    exit 1
fi

# Проверяем, что .ko файл существует
if [ ! -f "$KO_PATH" ]; then
    fail "Файл модуля не найден: ${KO_PATH}"
    log "Сначала выполните 'make' в корневой папке проекта"
    exit 1
fi

# === ЭТАП 1: Подготовка ===
log "Очищаю dmesg от старых сообщений..."
dmesg -C 2>/dev/null || true
sleep 1

# === ЭТАП 2: Загрузка модуля ===
log "Загружаю модуль ${MODULE_NAME}..."
if insmod "$KO_PATH" 2>/dev/null; then
    pass "Модуль успешно загружен"
else
    fail "Не удалось загрузить модуль"
    exit 1
fi

sleep 2

# === ЭТАП 3: Проверка загрузки ===
check "Модуль присутствует в lsmod" \
    "lsmod | grep -q '^${MODULE_NAME}'"

check "Файл sysfs создан" \
    "[ -f ${SYSFS_PATH} ]"

# === ЭТАП 4: Проверка первого срабатывания ===
log "Ожидаю первое срабатывание таймера (35 секунд)..."
sleep 35

check "В dmesg есть сообщение 'min=1: Hello, timer!'" \
    "dmesg | grep -q 'min=1: Hello, timer!'"

# === ЭТАП 5: Смена интервала через sysfs ===
log "Меняю интервал на 5 секунд (5000 мс)..."
echo 5000 > "$SYSFS_PATH" 2>/dev/null || true

CURRENT_INTERVAL=$(cat "$SYSFS_PATH" 2>/dev/null || echo "0")
check "Интервал в sysfs изменен на 5000" \
    "[ $CURRENT_INTERVAL -eq 5000 ]"

# === ЭТАП 6: Проверка работы с новым интервалом ===
log "Ожидаю 12 секунд, чтобы увидеть срабатывания с новым интервалом..."
sleep 12

# Считаем все сообщения Hello, timer!
NEW_MESSAGES=$(dmesg | grep -c 'Hello, timer!' 2>/dev/null || echo "0")
check "Появились новые сообщения после смены интервала" \
    "[ $NEW_MESSAGES -ge 3 ]"

# === ЭТАП 7: Ожидание окончания 5 минут ===
# Вычисляем, сколько времени уже прошло
ELAPSED=$((35 + 2 + 12))  # Примерное время, прошедшее с загрузки
REMAINING=$((TOTAL_DURATION - ELAPSED))

if [ $REMAINING -gt 0 ]; then
    log "Ожидаю окончания 5 минут (осталось ~${REMAINING} секунд)..."
    log "Это может занять несколько минут, пожалуйста, подождите..."
    
    # Прогресс-бар ожидания
    for i in $(seq 1 $REMAINING); do
        sleep 1
        # Каждые 30 секунд выводим статус
        if [ $((i % 30)) -eq 0 ]; then
            REMAINING_PRINT=$((REMAINING - i))
            log "Осталось ~${REMAINING_PRINT} секунд..."
        fi
    done
fi

# === ЭТАП 8: Проверка остановки таймера ===
log "Проверяю, что таймер остановился..."
sleep 5  # Даем время, чтобы убедиться, что новых сообщений нет

# Считаем сообщения ДО и ПОСЛЕ ожидания
MESSAGES_BEFORE=$(dmesg | grep -c 'Hello, timer!' 2>/dev/null || echo "0")
sleep 10
MESSAGES_AFTER=$(dmesg | grep -c 'Hello, timer!' 2>/dev/null || echo "0")

check "Таймер остановился (нет новых сообщений)" \
    "[ $MESSAGES_BEFORE -eq $MESSAGES_AFTER ]"

# === ЭТАП 9: Выгрузка модуля ===
log "Выгружаю модуль..."
rmmod "$MODULE_NAME" 2>/dev/null || true

check "Модуль успешно выгружен" \
    "! lsmod | grep -q '^${MODULE_NAME}'"

check "В dmesg есть сообщение о выгрузке" \
    "dmesg | grep -q 'timer_hw:HW_09 Timer module unloaded'"

# === Итоговый отчет ===
echo ""
echo "========================================"
echo "  ИТОГОВЫЙ ОТЧЕТ"
echo "========================================"
echo -e "Пройдено тестов: ${GREEN}${TESTS_PASSED}${NC}"
echo -e "Провалено тестов: ${RED}${TESTS_FAILED}${NC}"
echo ""

if [ $TESTS_FAILED -eq 0 ]; then
    echo -e "${GREEN}✓ ВСЕ ТЕСТЫ ПРОЙДЕНЫ УСПЕШНО!${NC}"
    echo "Модуль работает корректно."
    exit 0
else
    echo -e "${RED}✗ ЕСТЬ ПРОВАЛЕННЫЕ ТЕСТЫ${NC}"
    echo "Проверьте логи выше для деталей."
    exit 1
fi