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
