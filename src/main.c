/*
 * zephyr-aio-node — Stage 0 baseline.
 * Heartbeat на led0 (PC13) через devicetree. Эталонная точка отсчёта
 * footprint для сравнения с aio-node (bare metal: 5.7 KB flash / 2.2 KB RAM).
 */
#include <zephyr/kernel.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/logging/log.h>

LOG_MODULE_REGISTER(main, LOG_LEVEL_INF);

static const struct gpio_dt_spec led = GPIO_DT_SPEC_GET(DT_ALIAS(led0), gpios);

int main(void)
{
	if (!gpio_is_ready_dt(&led)) {
		LOG_ERR("LED device not ready");
		return -EIO;
	}
	gpio_pin_configure_dt(&led, GPIO_OUTPUT_ACTIVE);

	LOG_INF("aio-node Zephyr port, board: %s", CONFIG_BOARD_TARGET);

	for (;;) {
		gpio_pin_toggle_dt(&led);
		k_msleep(CONFIG_AIO_HEARTBEAT_PERIOD_MS / 2);
	}

	return 0;
}
