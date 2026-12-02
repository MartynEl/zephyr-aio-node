#!/bin/bash
# ============================================================================
# Скрипт развертывания структуры проекта zephyr-aio-node
# Схема C: репозиторий проекта = самостоятельный west-workspace.
# Zephyr и модули подтягиваются в репозиторий как зависимости (west.yml)
# и не попадают в git (см. .gitignore). Версия Zephyr — запинненная.
#
# Запуск:
#   mkdir -p ~/Projects/STM32/zephyr-aio-node
#   cd ~/Projects/STM32/zephyr-aio-node
#   bash init_zephyr_project.sh
#
# ⚠️ Разовый scaffolding-скрипт. В существующем клоне запускать НЕЛЬЗЯ — перезапишет файлы.
#
# После скрипта (см. финальные подсказки):
#   git init && west init -l . && west update && west build -b stm32_min_dev@blue/stm32f103x8 .
# ============================================================================
set -e
echo "🚀 Создание структуры каталогов проекта zephyr-aio-node (схема C)..."

# ---------------------------------------------------------------- 1. Каталоги
mkdir -p .github/workflows
mkdir -p boards
mkdir -p cmake
mkdir -p docs
mkdir -p include/core
mkdir -p include/service
mkdir -p include/platform
mkdir -p src/core
mkdir -p src/service
mkdir -p src/platform/zephyr
mkdir -p src/platform/raw
mkdir -p src/app
mkdir -p tests/host
mkdir -p tests/twister
mkdir -p tools

# Служебные .gitkeep — чтобы пустые каталоги попали в git
touch src/platform/zephyr/.gitkeep
touch src/platform/raw/.gitkeep
touch src/app/.gitkeep
touch tests/twister/.gitkeep
touch tools/.gitkeep

# ------------------------------------------------------------- 2. Манифест west
cat > west.yml <<'EOF'
# Манифест workspace (схема C): репозиторий проекта — manifest-репозиторий.
# Zephyr и модули — зависимости, хранятся вне git.
# При недостающих модулях в сборке добавить имя в name-allowlist.
manifest:
  defaults:
    remote: upstream
    revision: v4.5.0

  remotes:
    - name: upstream
      url-base: https://github.com/zephyrproject-rtos

  projects:
    - name: zephyr
      import:
        name-allowlist:
          - hal_stm32
          - cmsis_6
          - cmsis

  self:
    path: .
EOF

# ---------------------------------------------------------------- 3. .gitignore
cat > .gitignore <<'EOF'
# West-workspace: зависимости, не код
.west/
zephyr/
modules/

# Артефакты сборки
build*/
twister-out/
.cache/
compile_commands.json
*.elf
*.hex
*.bin
*.map

# Прочее
.vscode/
cppcheck-report.txt
cppcheck-misra-report.txt
size-report.txt
EOF

# ------------------------------------------------------------- 4. CMakeLists (Zephyr app)
cat > CMakeLists.txt <<'EOF'
# Zephyr-сборка приложения. Хост-контур (CTest) — отдельно: cmake -S tests/host -B build-host.
cmake_minimum_required(VERSION 3.20.0)

find_package(Zephyr REQUIRED HINTS $ENV{ZEPHYR_BASE})
project(aio_node_zephyr LANGUAGES C)

# ---------------------------------------------------------------------------
# Слои, переехавшие из aio-node verbatim (src/core — MISRA-зона).
# Источник отсутствующих файлов пока не скопирован — список толерантен:
# добавляем только то, что физически лежит на диске (этапный перенос).
# ---------------------------------------------------------------------------
set(AIO_PORTABLE_SOURCES "")
foreach(_src core/filter core/pid core/crc
             service/modbus_regs service/modbus service/wear_leveling)
  if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/src/${_src}.c)
    list(APPEND AIO_PORTABLE_SOURCES src/${_src}.c)
  endif()
endforeach()

if(AIO_PORTABLE_SOURCES)
  message(STATUS "aio: portable layers included: ${AIO_PORTABLE_SOURCES}")
endif()

target_sources(app PRIVATE
  ${AIO_PORTABLE_SOURCES}
  src/main.c
)
target_include_directories(app PRIVATE
  include
)
EOF

# ---------------------------------------------------------------- 5. Kconfig
cat > Kconfig <<'EOF'
mainmenu "AIO Node — Zephyr port"

menu "AIO Node options"

config AIO_HEARTBEAT_PERIOD_MS
	int "Heartbeat LED toggle period, ms"
	default 500
	range 50 10000
	help
	  Период переключения heartbeat-светодиода (Stage 0 baseline).

endmenu

source "Kconfig.zephyr"
EOF

# ---------------------------------------------------------------- 6. prj.conf
cat > prj.conf <<'EOF'
# ============================================================================
# zephyr-aio-node — конфигурация Stage 0 (baseline)
# Принцип: включаем только то, что нужно текущему этапу; каждый следующий
# этап (UART/ADC/Modbus) добавляет свой блок опций отдельным коммитом.
# ============================================================================
CONFIG_GPIO=y
CONFIG_PRINTK=y
CONFIG_LOG=y
CONFIG_LOG_DEFAULT_LEVEL=3

# Стеки потоков фиксируем явно — это управляемая часть RAM-бюджета
# (см. docs/porting_map.md, строка RAM-gate)
CONFIG_MAIN_STACK_SIZE=1024
CONFIG_SYSTEM_WORKQUEUE_STACK_SIZE=1024

# Следующие этапы (включать вместе с кодом этапа):
# CONFIG_PWM=y          # Stage 2: TIM1 CH1, PA8
# CONFIG_ADC=y          # Stage 3: ADC1 + DMA
# CONFIG_FLASH=y        # Stage 4: wear leveling на реальном Flash
# Если бюджет начнёт давить — CONFIG_LOG_MODE_MINIMAL=y или printk-only
EOF

# ---------------------------------------------------------------- 7. Оверлей платы
cat > boards/stm32_min_dev_blue.overlay <<'EOF'
/*
 * Оверлей для stm32_min_dev (revision blue).
 * led0 → PC13 уже определён в board DTS — не переопределяем.
 * Заполняется по этапам: Stage 2 — PWM (PA8), Stage 3 — ADC (PA0) и RS-485 DE (PA11).
 */

/ {
	/* Направление RS-485: PA11 управляет DE и /RE одновременно (MAX3485) */
	zephyr,user {
		rs485-de-gpios = <&gpioa 11 GPIO_ACTIVE_HIGH>;
	};
};

/* Раскомментировать на соответствующем этапе:
&pwm1 {
	status = "okay";
};

&adc1 {
	status = "okay";
};
*/
EOF

# ---------------------------------------------------------------- 8. Точка входа
cat > src/main.c <<'EOF'
/*
 * zephyr-aio-node — Stage 0 baseline.
 * Heartbeat на led0 (PC13) через devicetree. Эталонная точка отсчёта
 * footprint для сравнения с aio-node (bare metal: 5.7 KB flash / 2.2 KB RAM).
 */
#include <zephyr/kernel.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/logging/log.h>

LOG_MODULE_REGISTER(main, LOG_LEVEL_INF);

static const struct gpio_dt_spec led = GPIO_DT_SPEC_GET(DT_ALIAS(led0));

int main(void)
{
	if (!gpio_is_ready_dt(&led)) {
		LOG_ERR("LED device not ready");
		return -EIO;
	}
	gpio_pin_configure_dt(&led, GPIO_OUTPUT_ACTIVE);

	LOG_INF("aio-node Zephyr port, board: %s", CONFIG_BOARD_TARGET);

	for (;;) {
		gpio_pin_toggle_dt(&led);
		k_msleep(CONFIG_AIO_HEARTBEAT_PERIOD_MS / 2);
	}

	return 0;
}
EOF

# ------------------------------------------------- 9. Контракты портов (новые)
cat > include/platform/uart_port.h <<'EOF'
/*
 * Контракт UART-порта (новый в zephyr-версии; в aio-node UART жил внутри
 * platform слоя). Реализации: src/platform/zephyr/uart_port.c — async API
 * или прерывание + ring_buf; DE-управление на PA11 из колбэка TX.
 */
#ifndef AIO_UART_PORT_H
#define AIO_UART_PORT_H
#include <stdint.h>
#include <stddef.h>

typedef struct uart_port uart_port_t;

/* TODO: контракт по образцу adc_port.h из aio-node */
#endif /* AIO_UART_PORT_H */
EOF

cat > include/platform/flash_port.h <<'EOF'
/*
 * Контракт Flash-порта (новый в zephyr-версии): erase/write/read поверх
 * Zephyr flash API. Алгоритм wear leveling (src/service/wear_leveling.c)
 * переезжает verbatim и вызывает только эти три операции.
 */
#ifndef AIO_FLASH_PORT_H
#define AIO_FLASH_PORT_H
#include <stdint.h>
#include <stddef.h>

typedef struct flash_port flash_port_t;

/* TODO: контракт по образцу adc_port.h из aio-node */
#endif /* AIO_FLASH_PORT_H */
EOF

cat > include/platform/wdg_port.h <<'EOF'
/*
 * Контракт watchdog-порта (новый в zephyr-версии). Паттерн тикетов
 * (IWDG кормится только при здоровых DSP/PID/Modbus) сохраняется;
 * меняется только транспорт: Zephyr wdt API вместо регистров IWDG.
 */
#ifndef AIO_WDG_PORT_H
#define AIO_WDG_PORT_H
#include <stdint.h>

typedef struct wdg_port wdg_port_t;

/* TODO: контракт по образцу adc_port.h из aio-node */
#endif /* AIO_WDG_PORT_H */
EOF

# ------------------------------------------------------------- 10. Тесты (хост)
cat > tests/host/CMakeLists.txt <<'EOF'
# Хост-контур SiL: чистый CMake, БЕЗ Zephyr. Смешивание с ARM/Zephyr-кэшами запрещено.
# Тесты копируются из aio-node verbatim (test_*.c — только исходники, не их CMakeLists).
cmake_minimum_required(VERSION 3.20)
project(aio_core_host_tests C)

set(AIO_ROOT ${CMAKE_CURRENT_SOURCE_DIR}/../..)

set(AIO_CORE_SOURCES "")
foreach(_s filter pid crc)
  if(EXISTS ${AIO_ROOT}/src/core/${_s}.c)
    list(APPEND AIO_CORE_SOURCES ${AIO_ROOT}/src/core/${_s}.c)
  endif()
endforeach()

enable_testing()

if(AIO_CORE_SOURCES)
  add_library(aio_core STATIC ${AIO_CORE_SOURCES})
  target_include_directories(aio_core PUBLIC ${AIO_ROOT}/include)

  foreach(_t test_filter test_pid test_wear_leveling)
    if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/${_t}.c)
      add_executable(${_t} ${_t}.c)
      target_link_libraries(${_t} PRIVATE aio_core)
      target_include_directories(${_t} PRIVATE ${AIO_ROOT}/include)
      add_test(NAME ${_t} COMMAND ${_t})
    endif()
  endforeach()
else()
  message(WARNING "src/core пуст — скопируйте ядро из aio-node verbatim (см. README)")
endif()
EOF

# ------------------------------------------------------------- 11. Документация
cat > docs/porting_map.md <<'EOF'
# Карта переноса aio-node → zephyr-aio-node

Статусы: `verbatim` (копируется без правок), `adapt` (адаптация), `drop` (не нужен), `raw` (голые регистры).

| Компонент aio-node | Куда в zephyr-aio-node | Способ | Статус |
|---|---|---|---|
| src/core (filter, pid, crc, types) | src/core | verbatim + старые CTest | pending |
| modbus_regs, RTU-парсер (zero-copy) | src/service | verbatim логики; транспорт через порт | pending |
| Wear leveling (слоты, sequence, CRC32) | src/service | verbatim алгоритма; erase/write через flash_port | pending |
| scheduler.c (кооперативный, t += period) | — | drop → потоки Zephyr + k_timer/k_work; альтернатива — сохранить диспетчер как один поток (джиттер) | pending |
| ADC + DMA (HT/TC, TRGO, SWSTART-фикс) | src/platform/zephyr | Zephyr ADC API / adc_stream, при отсутствии — собственный DMA-драйвер в platform | pending |
| TIM1 PWM (PA8, ARR=10000) | src/platform/zephyr | Zephyr PWM API (pinctrl в overlay) | pending |
| USART1 RX IRQ + ring logger | src/platform/zephyr | Zephyr UART; лог — CONFIG_LOG (квантование 32Б не переносится) | pending |
| RS-485 DE на PA11 (TXD-тайминг) | src/platform/zephyr | GPIO в колбэке TX через devicetree | pending |
| Ticket-IWDG (bounded-wait guards) | src/platform/zephyr | Zephyr wdt + тот же паттерн тикетов | pending |
| PVD 2.9 V (изоляция реле) | src/platform/raw/pvd_f1.c | raw — в стандартных биндингах F1 PVD нет | pending |
| WFI-сон | drop | k_msleep/idle Zephyr | pending |
| startup.c, linker script, hal_stubs | — | drop — Zephyr делает сам | drop |
| __attribute__((weak)) SiL/HiL | — | drop → core компилируется на ПК напрямую; ztest для сервисов на Twister | drop |
| modbus_logger.py, pymodbus-мастер | tools/ | verbatim — мастер не знает, что внутри прошивки | pending |

## Метрики сравнения (заполняется по ходу)

| Метрика | aio-node (bare metal) | zephyr-aio-node |
|---|---|---|
| Flash, text+data | 5740 B (History, Шаг 14+) | TBD |
| RAM, data+bss | 2192 B | TBD |
| Boot → первый тик | TBD | TBD |
| Джиттер 1-мс кванта | TBD (t += period) | TBD |
| Ответ Modbus-запроса | TBD | TBD |
EOF

cat > docs/modbus_regs.md <<'EOF'
# Карта регистров Modbus (spec-first)

Скопировать из aio-node verbatim: ~/Projects/STM32/aio-node/docs/modbus_regs.md → сюда.
Спека «на берегу» не меняется — обе прошивки обязаны отвечать одинаково.
EOF

cat > tools/README.md <<'EOF'
# Инструменты
modbus_logger.py и pymodbus-мастер переезжают из aio-node без изменений:
они работают с прошивкой через RS-485 и не знают, что внутри (RTOS или bare metal).
EOF

# ------------------------------------------------------------- 12. README
cat > README.md <<'EOF'
# zephyr-aio-node

Zephyr-порт [aio-node](https://github.com/MartynEl/aio-node): асинхронный DAQ и
управление нагрузкой на STM32F103 (Blue Pill) — fixed-point DSP, ПИД-регулятор,
Modbus RTU поверх RS-485.

## Зачем два проекта

aio-node — bare metal без HAL: 5.7 KB flash / 2.2 KB RAM (замеры History, Шаг 14+).
zephyr-aio-node — тот же функционал поверх Zephyr RTOS. Это управляемый эксперимент:
сколько стоят планировщик, драйверы и подсистемы Zephyr, и что они дают взамен.

Сравнение честное, потому что:
- ядро математики (`src/core`) переносится **verbatim** и проверяется одними и теми же
  хост-тестами в обоих проектах;
- CI в обоих проектах держит одинаковые бюджет-гейты;
- верификация Modbus — одним и тем же pymodbus-мастером против обеих прошивок.

## Архитектура

Слои сохранены из aio-node: Application → Services → Core → Platform → BSP.
Граница переносимости сместилась: теперь не «ПК ↔ STM32», а «Zephyr API ↔ голые регистры».

## Структура проекта

| Каталог | Назначение |
|---|---|
| src/core | MISRA-зона: фильтры, ПИД, CRC — verbatim из aio-node |
| src/service | Modbus-регистры, RTU-парсер, wear leveling |
| src/platform/zephyr | Реализации портов на Zephyr API |
| src/platform/raw | То, для чего в Zephyr нет биндинга (PVD на F1) |
| tests/host | Хост-CTest: чистый CMake, БЕЗ Zephyr |
| tests/twister | Ztest-сервисов (этапно) |

## Bootstrap

```bash
west init -l .          # этот репозиторий становится manifest-репозиторием
west update             # подтянуть Zephyr v4.5.0 + hal_stm32 по запинненным коммитам
west build -b stm32_min_dev@blue/stm32f103x8 .
west flash
```

Хост-тесты (SiL, без Zephyr):

```bash
cmake -S tests/host -B build-host
cmake --build build-host -j
ctest --test-dir build-host --output-on-failure
```

## Footprint

| Этап | Flash | RAM |
|---|---|---|
| Stage 0 (baseline: heartbeat) | TBD | TBD |
| aio-node (сравнение) | 5740 B | 2192 B |

## Портфолио-сравнение с bare metal

См. [docs/porting_map.md](docs/porting_map.md) — таблица переноса и метрики.
EOF

# ------------------------------------------------------------- 13. CI (два контура)
cat > .github/workflows/ci.yml <<'EOF'
name: CI

on:
  push:
    branches:
      - main
      - master
    tags:
      - "v*"
  pull_request:
  workflow_dispatch:

permissions:
  contents: write

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

env:
  # Бюджеты для Zephyr-версии. Минимальный Zephyr-образ ~12-20 KB,
  # с CONFIG_LOG — около 30 KB. Корректировать по мере этапов.
  MAX_FW_BYTES: 65536
  MAX_RAM_BYTES: 16384

jobs:
  host-tests:
    name: Host tests and SiL verification
    runs-on: ubuntu-latest

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Install host build dependencies
        run: |
          sudo apt-get update
          sudo apt-get install -y cmake ninja-build build-essential

      - name: Configure host test build (no Zephyr involved)
        run: |
          cmake -S tests/host -B build-host -DCMAKE_BUILD_TYPE=Testing

      - name: Build host tests
        run: |
          cmake --build build-host --parallel "$(nproc)"

      - name: Run CTest suites
        run: |
          ctest --test-dir build-host --output-on-failure

  static-analysis:
    name: Static analysis
    runs-on: ubuntu-latest

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Install cppcheck
        run: |
          sudo apt-get update
          sudo apt-get install -y cppcheck

      - name: Run portable Cppcheck analysis
        continue-on-error: true
        run: |
          cppcheck \
            --enable=warning,performance,portability \
            --inline-suppr \
            --suppress=missingIncludeSystem \
            --unified=yes \
            -I include \
            src/ \
            2> cppcheck-report.txt || true

          if [ -s cppcheck-report.txt ]; then
            echo "Cppcheck findings:"
            cat cppcheck-report.txt
          else
            echo "Cppcheck produced no findings."
          fi

      - name: Run MISRA-oriented Cppcheck addon on portable core layer
        continue-on-error: true
        run: |
          if [ -f misra.json ]; then
            echo "Running MISRA addon on src/core only."
            cppcheck \
              --addon=misra.json \
              --inline-suppr \
              --suppress=missingIncludeSystem \
              --unified=yes \
              -I include \
              src/core/ \
              2> cppcheck-misra-report.txt || true

            if [ -s cppcheck-misra-report.txt ]; then
              echo "MISRA addon findings:"
              cat cppcheck-misra-report.txt
            else
              echo "MISRA addon produced no findings."
            fi
          else
            echo "misra.json not found. Copy it from aio-node. Skipping MISRA addon."
          fi

      - name: Upload static analysis reports
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: static-analysis-reports
          retention-days: 7
          path: |
            cppcheck-report.txt
            cppcheck-misra-report.txt

  zephyr-build:
    name: Zephyr firmware build (pinned manifest) and release artifacts
    runs-on: ubuntu-latest

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Install west
        run: |
          pip install --user west
          echo "$HOME/.local/bin" >> $GITHUB_PATH

      - name: Cache Zephyr SDK
        id: sdk-cache
        uses: actions/cache@v4
        with:
          path: ~/zephyr-sdk
          key: zephyr-sdk-0.17.0-linux-x86_64-arm

      - name: Download Zephyr SDK
        if: steps.sdk-cache.outputs.cache-hit != 'true'
        run: |
          wget -q https://github.com/zephyrproject-rtos/sdk-ng/releases/download/v0.17.0/zephyr-sdk-0.17.0_linux-x86_64.tar.xz
          mkdir -p ~/zephyr-sdk
          tar xf zephyr-sdk-0.17.0_linux-x86_64.tar.xz -C ~/zephyr-sdk --strip-components=1

      - name: Register Zephyr SDK (arm toolchain only)
        run: |
          ~/zephyr-sdk/setup.sh -c -t arm-zephyr-eabi
          echo "ZEPHYR_SDK_INSTALL_DIR=$HOME/zephyr-sdk" >> $GITHUB_ENV

      - name: West init and update (pinned Zephyr from west.yml)
        run: |
          west init -l .
          west update

      - name: Build firmware
        run: |
          west build -b stm32_min_dev@blue/stm32f103x8 .

      - name: Footprint report and budget gate
        run: |
          west build -t size 2>&1 | tee size-report.txt

          FLASH=$(grep -oE 'FLASH:[[:space:]]+[0-9]+' size-report.txt | grep -oE '[0-9]+' | head -1)
          RAM=$(grep -oE 'RAM:[[:space:]]+[0-9]+' size-report.txt | grep -oE '[0-9]+' | head -1)

          echo "Flash used: ${FLASH} B / budget ${MAX_FW_BYTES} B"
          echo "RAM used:   ${RAM} B / budget ${MAX_RAM_BYTES} B"

          if [ -z "${FLASH}" ] || [ -z "${RAM}" ]; then
            echo "ERROR: could not parse size report"
            exit 1
          fi

          if [ "${FLASH}" -gt "${MAX_FW_BYTES}" ]; then
            echo "ERROR: firmware size ${FLASH} exceeds budget ${MAX_FW_BYTES}"
            exit 1
          fi

          if [ "${RAM}" -gt "${MAX_RAM_BYTES}" ]; then
            echo "ERROR: RAM usage ${RAM} exceeds budget ${MAX_RAM_BYTES}"
            exit 1
          fi

      - name: Upload firmware build artifact
        if: success()
        uses: actions/upload-artifact@v4
        with:
          name: aio-fw-zephyr-${{ github.sha }}
          retention-days: 14
          path: |
            build/zephyr/zephyr.elf
            build/zephyr/zephyr.hex
            build/zephyr/zephyr.bin
            build/zephyr/zephyr.map
            size-report.txt

      - name: Create GitHub Release with firmware artifacts
        if: startsWith(github.ref, 'refs/tags/')
        uses: softprops/action-gh-release@v2
        with:
          files: |
            build/zephyr/zephyr.hex
            build/zephyr/zephyr.bin

# Задача Twister (ztest-сервисов) включается на этапе переноса services:
# west twister -T tests/twister --platform stm32_min_dev@blue/stm32f103x8
EOF

# ------------------------------------------------------------- 14. Прочее
touch .clang-format   # скопировать из aio-node verbatim
touch misra.json      # скопировать из aio-node verbatim — путь src/core совпадает

# ------------------------------------------------------------- 15. Итог
echo "✅ Все каталоги и файлы успешно созданы!"
echo ""
echo "Следующие шаги:"
echo "  1) Перенос ядра verbatim из aio-node:"
echo "       cp ~/Projects/STM32/aio-node/src/core/*.c  src/core/"
echo "       cp ~/Projects/STM32/aio-node/include/core/* include/core/"
echo "       cp ~/Projects/STM32/aio-node/tests/test_*.c tests/host/"
echo "       cp ~/Projects/STM32/aio-node/.clang-format .clang-format"
echo "       cp ~/Projects/STM32/aio-node/misra.json    misra.json"
echo "  2) git init && git add -A && git commit -m 'Scaffold: zephyr-aio-node workspace (Scheme C)'"
echo "  3) west init -l . && west update"
echo "  4) west build -b stm32_min_dev@blue/stm32f103x8 . && west flash"
