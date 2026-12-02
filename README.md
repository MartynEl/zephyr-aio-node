# zephyr-aio-node

Zephyr-порт [aio-node](https://github.com/MartynEl/aio-node): асинхронный DAQ и
управление нагрузкой на STM32F103 (Blue Pill) — fixed-point DSP, ПИД-регулятор,
Modbus RTU поверх RS-485.

## Зачем два проекта

* [aio-node](https://github.com/MartynEl/aio-node) — bare-metal реализация
  без HAL: прямая работа с регистрами STM32F103 по RM0008. Здесь решается
  вопрос «как это работает до RTOS»: планировщик, DMA-конвейер, watchdog,
  wear-leveling — всё написано руками и верифицировано на HiL.

* Этот репозиторий (zephyr-aio-node) — миграция того же проекта на
  Zephyr RTOS. Здесь решается вопрос «как это делает промышленный
  стандарт»: потоки вместо кооперативного диспетчера, devicetree вместо
  ручной настройки пинов, готовые драйверы вместо регистровых.
  Ядро (`src/core`) перенесено **verbatim** — без единой правки; меняется
  только платформенный слой и способ оркестрации задач.

Итог обеих линий — честное сравнение: размер, RAM, время загрузки,
джиттер. Таблица ведётся в docs/porting_map.md.
Сравнение будет честным, потому что:
- ядро математики (`src/core`) переносится **verbatim** и проходит одни и те же
  хост-тесты в обоих проектах (уже сделано: 3 сьюта / 12 кейсов);
- CI в обоих проектах получит одинаковые бюджет-гейты (у aio-node есть,
  у zephyr-aio-node — на очереди);
- Modbus обеих прошивок проверяется одними и теми же инструментами
  (опросчик modbus_poll.py + логгер — tools/): bare-metal — на живом
  железе; Zephyr — после Шага 3b, SiL под QEMU.

## Архитектура

Слои сохранены из aio-node: Application → Services → Core → Platform → BSP.
Граница переносимости сместилась: теперь не «ПК ↔ STM32», а «Zephyr API ↔ голые регистры».

## Структура проекта

| Каталог | Назначение |
|---|---|
| src/core | MISRA-зона: фильтры, ПИД — verbatim из aio-node (CRC — в src/service/modbus.c, выделение в core запланировано) |
| src/service | Modbus-регистры, RTU-парсер, wear leveling |
| src/platform/zephyr | Реализации портов на Zephyr API |
| src/platform/raw | То, для чего в Zephyr нет биндинга (PVD на F1) |
| tests/host | Хост-CTest: чистый CMake, БЕЗ Zephyr |
| tests/twister | Ztest-сервисов (этапно) |
| tools | Инструменты верификации: modbus_poll.py, modbus_logger.py (см. tools/README.md) |

## Код-стайл

`.clang-format` действует на новый код (`src/main.c`, `src/app`,
`src/platform/*`). Verbatim-файлы (`src/core`, `src/service`) намеренно
не переформатируются: их байтовое равенство с aio-node подтверждено
`diff -r` — ядро и сервисы перенесены без единой правки.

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

## Ко-симуляция (QEMU)

Прошивки можно запускать и отлаживать в симуляторе, без железа —
для ранних тестов логики (`src/core`, Modbus-парсер) и CI.

*Примечание:* `qemu_cortex_m3` — это не STM32, а плата lm3s6965 (Cortex-M3).
Симулятор эмулирует ядро и базовую периферию (UART, таймеры), но не Blue Pill
и его разводку: реализация периферии проверяется в железе, симулятор — для логики.
QEMU не cycle-accurate: все тайминги (boot, джиттер) измеряются только на железе.

Проверено в отдельном Zephyr-workspace (Zephyr v4.5.0); в этом
репозитории-workspace (west init -l . && west update) команды идентичны.

```bash
# Из корня репозитория (workspace-корень — родительская папка):
# ARM (Cortex-M3): проверено — boot-баннер v4.5.0, плата ti_lm3s6965
west build -p always -b qemu_cortex_m3 ../zephyr/samples/hello_world -d build-qemu-m3
west build -d build-qemu-m3 -t run

# RISC-V (rv32): проверено — плата qemu_virt_riscv32
west build -p always -b qemu_riscv32 ../zephyr/samples/hello_world -d build-qemu-rv32
west build -d build-qemu-rv32 -t run

# Отладка: QEMU держит gdbserver на :1234
west build -d build-qemu-rv32 -t debugserver
# второй терминал:
riscv64-zephyr-elf-gdb build-qemu-rv32/zephyr/zephyr.elf \
  -ex "target remote :1234" -ex "break main" -ex "continue"
```

Выход из QEMU: `Ctrl+a`, `x`. Выход из GDB: `detach`, `quit`.

## Footprint

| Этап | Flash | RAM |
|---|---|---|
| Шаг 1 (каркас: baseline) | 25 232 B | 6 336 B |
| Шаг 2 (ядро verbatim, probe) | 25 576 B | 6 368 B |
| Шаг 3a (приложение живое) | 28 308 B | 8 136 B |
| aio-node (сравнение) | 5740 B | 2192 B |

## Портфолио-сравнение с bare metal

Подробная разбивка: [docs/porting_map.md](docs/porting_map.md) — таблица переноса и метрики.

## Статус порта

| Шаг | Содержание | Статус | Flash | RAM |
|-----|-----------|--------|-------|-----|
| 1   | Каркас: Zephyr-приложение, board stm32_min_dev@blue | done | — | — |
| 2   | core verbatim (filter/pid/platform_stubs); сервисы verbatim (Modbus RTU, wear leveling) | done | — | — |
| 3a  | app-слой verbatim, единый поток, weak-стабы портов, IWDG | done | 28 308 B (43,19%) | 8 136 B (39,73%) |
| 3b  | UART1 (Modbus RTU) + ADC+DMA, реализация портов | next | — | — |
| 4   | PWM (TIM1 PA8) + маппинг reset-cause через hwinfo | pending | — | — |

### Шаг 3a,3b — детали

| Шаг | Содержание | Статус | Flash | RAM |
|-----|-----------|--------|-------|-----|
| 3a | src/app/{app,scheduler}.c | verbatim | — | — |
| 3a | main_mcu.c → src/main.c | adapt | Zephyr main(), k_msleep; порядок тикетов сохранён | — |
| 3a | startup_stm32f1.c | drop | Zephyr ISR-таблица (492 B); баг USART1@55 в History | — |
| 3a | platform_host.c → port_stubs.c | donor | weak; PWM verbatim; ADC-эмулятор — кандидат SiL | — |
| 3b | platform_write/printk | temp | заменить на uart_poll_out (~−1,2 КБ) | — |

Надстройка Zephyr: каркас Шага 2 — 25 576 B Flash → Шаг 3a — 28 308 B
(+2 732 B); весь образ против bare-metal 5740 B — цена ядра + picolibc +
ISR-таблицы (492 B) + драйверов GPIO/UART/watchdog.

Известные временные издержки (устраняются на 3b):
- `platform_write` → посимвольный printk тянет vfprintf (~1,2 КБ) — заменить
  на прямой `uart_poll_out` на console-устройстве;
- `g_stub_flash_sector` (1 КБ RAM) из platform_stubs.c — уйдёт с настоящей
  реализацией flash_port;
- слабые стабы UART1/ADC — транспорт придёт на 3b, поведение прошивки:
  heartbeat PC13 (1 с), Modbus молчит, DSP/PID на нулевых регистрах.

### Таги

Релизные точки порта помечаются `vX.Y.0-<шаг>`: v0.1.0-zephyr-baseline (каркас,
Шаги 1–2), v0.2.0-step-3a (первый живой образ на Zephyr), далее по мере
закрытия шагов. v1.0.0 — функциональный эквивалент bare-metal aio-node.