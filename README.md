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
