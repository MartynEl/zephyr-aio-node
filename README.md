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
