# Zephyr-сборка приложения. Хост-контур (CTest) — отдельно: cmake -S tests/host -B build-host.
cmake_minimum_required(VERSION 3.20.0)

find_package(Zephyr REQUIRED HINTS $ENV{ZEPHYR_BASE})
project(zephyr-aio-node LANGUAGES C)

target_include_directories(app PRIVATE include)

target_sources(app PRIVATE
    # entry point (адаптация main.c + main_mcu.c) + app-слой verbatim
    src/main.c
    src/app/app.c
    src/app/scheduler.c

    # services verbatim
    src/service/logger.c
    src/service/modbus.c
    src/service/modbus_regs.c
    src/service/wear_leveling.c

    # core verbatim (MISRA-зона)
    src/core/filter.c
    src/core/pid.c
    src/core/platform_stubs.c

    # platform: Zephyr-реализации портов
    src/platform/zephyr/platform.c
    src/platform/zephyr/port_stubs.c
)
