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
