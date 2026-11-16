/*
 * Контракт watchdog-порта (новый в zephyr-версии). Паттерн тикетов
 * (IWDG кормится только при здоровых DSP/PID/Modbus) сохраняется;
 * меняется только транспорт: Zephyr wdt API вместо регистров IWDG.
 */
#ifndef AIO_WDG_PORT_H
#define AIO_WDG_PORT_H
#include <stdint.h>

typedef struct wdg_port wdg_port_t;

/* TODO: контракт по образцу adc_port.h из aio-node */
#endif /* AIO_WDG_PORT_H */
