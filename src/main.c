/*
 * zephyr-aio-node — Stage 0 baseline.
 * Heartbeat на led0 (PC13) через devicetree. Эталонная точка отсчёта
 * footprint для сравнения с aio-node (bare metal: 5.7 KB flash / 2.2 KB RAM).
 */
#include <zephyr/kernel.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/logging/log.h>

#include "core/filter.h"
#include "core/pid.h"

LOG_MODULE_REGISTER(main, LOG_LEVEL_INF);

static const struct gpio_dt_spec led = GPIO_DT_SPEC_GET(DT_ALIAS(led0), gpios);
/* Шаг 2.1: probe — держим ядро в линке, чтобы замерить его цену во flash.
   Временный код, уходит на Шаге 3 с переносом app-слоя. */
static dsp_channel_t probe_filter;
static pid_controller_t probe_pid;
static volatile adc_raw_t probe_filtered;
static volatile pwm_duty_t probe_duty;

int main(void)
{
	if (!gpio_is_ready_dt(&led)) {
		LOG_ERR("LED device not ready");
		return -EIO;
	}
	gpio_pin_configure_dt(&led, GPIO_OUTPUT_ACTIVE);

	LOG_INF("aio-node Zephyr port, board: %s", CONFIG_BOARD_TARGET);

	filter_cascade_init(&probe_filter, 8192); /* alpha = 0.5 в Q14 */
	pid_init(&probe_pid, 1000, 100, 50);      /* kp/ki/kd в Q10 */

	for (;;) {
		gpio_pin_toggle_dt(&led);
		k_msleep(CONFIG_AIO_HEARTBEAT_PERIOD_MS / 2);
		probe_filtered = filter_cascade_update(&probe_filter, 2048);
		probe_duty = pid_update(&probe_pid, probe_filtered);
	}

	return 0;
}
