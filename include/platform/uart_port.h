/*
 * Контракт UART-порта (новый в zephyr-версии; в aio-node UART жил внутри
 * platform слоя). Реализации: src/platform/zephyr/uart_port.c — async API
 * или прерывание + ring_buf; DE-управление на PA11 из колбэка TX.
 */
#ifndef AIO_UART_PORT_H
#define AIO_UART_PORT_H
#include <stdint.h>
#include <stddef.h>

typedef struct uart_port uart_port_t;

/* TODO: контракт по образцу adc_port.h из aio-node */
#endif /* AIO_UART_PORT_H */
