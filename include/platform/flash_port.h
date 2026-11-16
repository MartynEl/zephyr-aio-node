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
