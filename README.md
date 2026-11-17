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
- Modbus обеих прошивок верифицируется одним и тем же pymodbus-мастером
  (bare-metal: сделано; Zephyr: Шаг 4).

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
| Шаг 1 (каркас: baseline) | 25 232 B | 6 336 B |
| Шаг 2 (ядро verbatim, probe) | 25 576 B | 6 368 B |
| aio-node (сравнение) | 5740 B | 2192 B |

## Портфолио-сравнение с bare metal

Подробная разбивка: [docs/porting_map.md](docs/porting_map.md) — таблица переноса и метрики.

## Статус порта

| Шаг | Содержание | Статус | Flash | RAM |
|-----|-----------|--------|-------|-----|
| 1   | Каркас: Zephyr-приложение, board stm32_min_dev@blue | done | — | — |
| 2   | core verbatim (filter/pid/CRC/scheduler-заглушки) | done | — | — |
| 3a  | app-слой verbatim, единый поток, weak-стабы портов, IWDG | done | 28 308 B (43,19%) | 8 136 B (39,73%) |
| 3b  | UART1 (Modbus RTU) + ADC+DMA, реализация портов | next | — | — |
| 4   | PWM (TIM1 PA8) + маппинг reset-cause через hwinfo | pending | — | — |

### Шаг 3a,3b — детали

| Шаг | Содержание | Статус | Flash | RAM |
|-----|-----------|--------|-------|-----|
| 3a | src/app/{app,scheduler}.c | verbatim | — |
| 3a | main_mcu.c → src/main.c | adapt | Zephyr main(), k_msleep; порядок тикетов сохранён |
| 3a | startup_stm32f1.c | drop | Zephyr ISR-таблица (492 B); баг USART1@55 в History |
| 3a | platform_host.c → port_stubs.c | donor | weak; PWM verbatim; ADC-эмулятор — кандидат SiL |
| 3b | platform_write/printk | temp | заменить на uart_poll_out (~−1,2 КБ) |

Bare-metal: 25 576 B Flash → Zephyr: 28 308 B (**+2 724 B, +10,7%**).
Цена ядра + picolibc + ISR-таблица (492 B) + драйверы GPIO/UART/watchdog.

Известные временные издержки (устраняются на 3b):
- `platform_write` → посимвольный printk тянет vfprintf (~1,2 КБ) — заменить
  на прямой `uart_poll_out` на console-устройстве;
- `g_stub_flash_sector` (1 КБ RAM) из platform_stubs.c — уйдёт с настоящей
  реализацией flash_port;
- слабые стабы UART1/ADC — транспорт придёт на 3b, поведение прошивки:
  heartbeat PC13 (1 с), Modbus молчит, DSP/PID на нулевых регистрах.
