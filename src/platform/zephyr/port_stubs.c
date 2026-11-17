/* src/platform/zephyr/port_stubs.c
 * Шаг 3a: слабые стабы для портов, настоящие реализации которых приедут
 * на Шагах 3b (UART, ADC) и 4 (PWM). Слабость гарантирует: как только
 * появится сильная реализация, линкер возьмёт её автоматически.
 * Донор сигнатур: aio-node src/platform/host/platform_host.c
 * (PWM — verbatim-тела) и заголовки каталога include/platform. */

#include "platform/platform.h"
#include "platform/adc_port.h"
#include "platform/pwm_port.h"
#include "platform/uart1.h"
#include <stddef.h>

/* --- PWM: verbatim-состояние из platform_host.c, weak поверх --- */
static pwm_duty_t g_port_pwm_duty = 0u;

__attribute__((weak)) bool pwm_hardware_init(void)
{
    g_port_pwm_duty = 0u;
    return true;
}

__attribute__((weak)) void pwm_hardware_set_duty(pwm_duty_t duty)
{
    g_port_pwm_duty = (duty > 10000u) ? 10000u : duty;
}

__attribute__((weak)) pwm_duty_t pwm_hardware_get_duty(void)
{
    return g_port_pwm_duty;
}

__attribute__((weak)) void pwm_hardware_emergency_disable(void)
{
    g_port_pwm_duty = 0u;
}

/* --- ADC: колбэк сохраняем — его позовёт настоящая реализация на Шаге 3b --- */
static adc_callback_fn g_adc_z_callback = NULL;

__attribute__((weak)) bool adc_hardware_init(adc_callback_fn callback)
{
    g_adc_z_callback = callback;
    return true;
}

__attribute__((weak)) void adc_hardware_stop(void)
{
    g_adc_z_callback = NULL;
}

__attribute__((weak)) void adc_hardware_kick_scan(void)
{
    /* Шаг 3b: запуск скан-конверсии (Zephyr ADC API или собственный DMA-драйвер) */
}

/* --- UART1 (Modbus RTU): транспорт появится на Шаге 3b --- */
__attribute__((weak)) void uart1_init(void)
{
    /* TODO(Шаг 3b): USART1 в режиме RS-485, кольцевой буфер RX */
}

__attribute__((weak)) size_t uart1_rx_read(uint8_t *dst, size_t max_len)
{
    (void)dst;
    (void)max_len;
    return 0u; /* данных нет — modbus-задача просто не получит фреймов */
}

__attribute__((weak)) void uart1_write_raw(const uint8_t *src, size_t len)
{
    (void)src;
    (void)len;
    /* Шаг 3b: ответ в эфир не уйдёт до появления транспорта */
}
