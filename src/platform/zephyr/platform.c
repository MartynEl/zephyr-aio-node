#include <zephyr/kernel.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/drivers/watchdog.h>
#include "platform/platform.h"

uint32_t platform_millis(void) { return k_uptime_get_32(); }

/* LED heartbeat через devicetree (Blue Pill: PC13) */
static const struct gpio_dt_spec led = GPIO_DT_SPEC_GET(DT_ALIAS(led0), gpios);
void platform_led_toggle(void) { gpio_pin_toggle_dt(&led); }
void platform_led_init(void)   { gpio_pin_configure_dt(&led, GPIO_OUTPUT_ACTIVE); }

/* IWDG: Zephyr watchdog API (wdt0 в overlay для F103 активируем) */
static const struct device *const wdt = DEVICE_DT_GET(DT_ALIAS(watchdog0));
static int wdt_channel = -1;

void platform_wdg_init(uint32_t timeout_ms)
{
    struct wdt_timeout_cfg cfg = {
        .window.min = 0u,
        .window.max = timeout_ms,
        .callback = NULL,               /* прерывание перед сбросом не используем — как в aio-node */
        .flags = WDT_FLAG_RESET_SOC,    /* полный сброс чипа, эквивалент IWDG */
    };

    wdt_channel = wdt_install_timeout(wdt, &cfg);
    if (wdt_channel < 0) {
        return; /* IWDG недоступен — кормить нечего, soft-трекинг тикетов продолжает работать */
    }
    (void)wdt_setup(wdt, 0u);
}

void platform_wdg_feed(void)
{
    if (wdt_channel >= 0) {
        (void)wdt_feed(wdt, wdt_channel);
    }
}

/* --- Логирование и опрос платформы --- */

void platform_poll(void)
{
    /* Zephyr: pollable-событий нет на 3a; UART RX-кольцо — Шаг 3b */
}

void platform_write(const char *data, size_t len)
{
    while (len > 0u) {
        printk("%c", (int)(*data));
        data++;
        len--;
    }
}
