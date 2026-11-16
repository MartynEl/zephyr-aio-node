# Хост-контур SiL: чистый CMake, БЕЗ Zephyr. Смешивание с ARM/Zephyr-кэшами запрещено.
# Тесты копируются из aio-node verbatim (test_*.c — только исходники, не их CMakeLists).
cmake_minimum_required(VERSION 3.20)
project(aio_core_host_tests C)

set(AIO_ROOT ${CMAKE_CURRENT_SOURCE_DIR}/../..)

# --- Ядро (MISRA-зона): filter, pid, crc ---
set(AIO_CORE_SOURCES "")
# CRC сейчас в modbus.c; при выделении в core — перенести сюда, тест добавить.
foreach(_s filter pid crc platform_stubs)
  if(EXISTS ${AIO_ROOT}/src/core/${_s}.c)
    list(APPEND AIO_CORE_SOURCES ${AIO_ROOT}/src/core/${_s}.c)
  endif()
endforeach()

# --- Хост-стабы платформы: flash как массив байт и пр. ---
set(AIO_HOST_PLATFORM_SOURCES "")
file(GLOB _HOST_STUBS ${AIO_ROOT}/src/platform/host/*.c)
foreach(_s ${_HOST_STUBS})
  list(APPEND AIO_HOST_PLATFORM_SOURCES ${_s})
endforeach()

# --- Сервисный слой: wear_leveling + карта регистров Modbus ---
# modbus.c сознательно НЕ включён: RTU-парсер зависит от UART-порта,
# для его SiL-тестов нужен мок UART (отдельный шаг).
set(AIO_SERVICE_SOURCES "")
foreach(_s wear_leveling modbus_regs)
  if(EXISTS ${AIO_ROOT}/src/service/${_s}.c)
    list(APPEND AIO_SERVICE_SOURCES ${AIO_ROOT}/src/service/${_s}.c)
  endif()
endforeach()

enable_testing()

if(AIO_CORE_SOURCES)
  add_library(aio_core STATIC ${AIO_CORE_SOURCES})
  target_include_directories(aio_core PUBLIC ${AIO_ROOT}/include)

  # --- Тесты, зависящие только от ядра ---
  foreach(_t test_filter test_pid)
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

# --- Платформенные стабы и сервис: добавляем, только если файлы скопированы ---
if(AIO_HOST_PLATFORM_SOURCES)
  add_library(aio_host_platform STATIC ${AIO_HOST_PLATFORM_SOURCES})
  target_include_directories(aio_host_platform PUBLIC ${AIO_ROOT}/include)
endif()

if(AIO_SERVICE_SOURCES)
  add_library(aio_service STATIC ${AIO_SERVICE_SOURCES})
  target_include_directories(aio_service PUBLIC ${AIO_ROOT}/include)
  if(TARGET aio_core)
    target_link_libraries(aio_service PUBLIC aio_core)
  endif()
  if(TARGET aio_host_platform)
    target_link_libraries(aio_service PUBLIC aio_host_platform)
  endif()

  # --- Тест wear leveling: тянет сервис + стабы платформы ---
  if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/test_wear_leveling.c)
    add_executable(test_wear_leveling test_wear_leveling.c)
    target_link_libraries(test_wear_leveling PRIVATE aio_service)
    target_include_directories(test_wear_leveling PRIVATE ${AIO_ROOT}/include)
    add_test(NAME test_wear_leveling COMMAND test_wear_leveling)
  endif()
elseif(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/test_wear_leveling.c)
  message(WARNING "test_wear_leveling есть, но сервисный слой не перенесён: "
    "нужны src/service/{wear_leveling,modbus_regs}.c + src/platform/host/*.c")
endif()
