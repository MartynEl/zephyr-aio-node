# Карта переноса aio-node → zephyr-aio-node

Статусы: `verbatim` (копируется без правок), `adapt` (адаптация), `drop` (не нужен), `raw` (голые регистры).

| Компонент aio-node | Куда в zephyr-aio-node | Способ | Статус |
|---|---|---|---|
| src/core (filter, pid, crc, types) | src/core | verbatim; CRC сейчас живёт в modbus.c — при выделении в core перенести и добавить тест | done (Шаг 2): verbatim, хост-CTest 3/3, footprint 270 B flash / 32 B RAM (rom/ram_report) |
| modbus_regs, RTU-парсер (zero-copy) | src/service | verbatim логики; транспорт через порт | done (Шаг 2): verbatim, хост-CTest |
| Wear leveling (слоты, sequence, CRC32) | src/service | verbatim алгоритма; erase/write через flash_port | done (Шаг 2): verbatim, хост-CTest |
| scheduler.c (кооперативный, t += period) | — | адаптация: сохранён как один поток (verbatim app-слой), альтернатива «потоки + k_timer/k_work» — не принята | done как adapt (Шаг 3a) |
| ADC + DMA (HT/TC, TRGO, SWSTART-фикс) | src/platform/zephyr | Zephyr ADC API / adc_stream, при отсутствии — собственный DMA-драйвер в platform | pending (Шаг 3b) |
| TIM1 PWM (PA8, ARR=10000) | src/platform/zephyr | Zephyr PWM API (pinctrl в overlay) | pending (Шаг 4) |
| USART1 RX IRQ + ring logger | src/platform/zephyr | Zephyr UART; лог — CONFIG_LOG (квантование 32Б не переносится) | pending (Шаг 3b) |
| RS-485 DE на PA11 (TXD-тайминг) | src/platform/zephyr | GPIO в колбэке TX через devicetree | pending (Шаг 3b) |
| Ticket-IWDG (bounded-wait guards) | src/platform/zephyr | Zephyr wdt + тот же паттерн тикетов | done (Шаг 3a): devicetree watchdog0 |
| PVD 2.9 V (изоляция реле) | src/platform/raw/pvd_f1.c | raw — в стандартных биндингах F1 PVD нет | pending (Шаг 4) |
| WFI-сон | — | drop → k_msleep/idle Zephyr | done (Шаг 3a): k_msleep |
| startup.c, linker script, hal_stubs | — | drop — Zephyr делает сам | drop |
| __attribute__((weak)) SiL/HiL | — | drop → core компилируется на ПК напрямую; ztest для сервисов на Twister | drop |
| modbus_logger.py, pymodbus-мастер | tools/ | verbatim — мастер не знает, что внутри прошивки | pending (Шаг 3b); сейчас в aio-node/tools |

## Метрики сравнения (заполняется по ходу)

| Метрика | aio-node (bare metal) | zephyr-aio-node |
|---|---|---|
| Flash, text+data | 5740 B (History, Шаг 14+) | 28 308 B — весь образ с Zephyr (Шаг 3a); из них src/core — 270 B |
| RAM, data+bss | 2192 B | 8 136 B (Шаг 3a); на Шаге 2 было 6 368 B, из них стеки Zephyr ~3 328 B, src/core — 32 B |
| Boot → первый тик | TBD | TBD — только HiL |
| Джиттер 1-мс кванта | TBD (t += period) | TBD — только HiL |
| Ответ Modbus-запроса | TBD | TBD — SiL после Шага 3b |

> Сравнение без нормализаций: в цифру Zephyr входит RTOS, драйверы и таблица
> прерываний (~25,3 КБ). Доля перенесённого ядра выделена отдельно —
> именно она сопоставима с 5,7 КБ aio-node, где RTOS-надстройки отсутствуют
> по определению. Честный вопрос миграции: чего стоит сама надстройка.

> QEMU не cycle-accurate: Boot → первый тик и джиттер измеряются только на
> железе (HiL). Ответ Modbus-запроса — SiL под QEMU после Шага 3b (функционально),
> финальный замер — HiL.