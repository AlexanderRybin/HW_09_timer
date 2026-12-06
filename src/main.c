#define pr_fmt(fmt) KBUILD_MODNAME ":" fmt

// SPDX-License-Identifier: GPL-2.0
#include <linux/jiffies.h>
#include <linux/kobject.h>
#include <linux/module.h>
#include <linux/sysfs.h>
#include <linux/timer.h>

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Your Name");
MODULE_DESCRIPTION("HW_09: Timer list module with time-based limit");

static struct timer_list my_timer;
static unsigned int interval_ms = 30000;
static unsigned long end_jiffies;
static unsigned long start_jiffies;

static void timer_callback(struct timer_list *t) {
  unsigned long elapsed_ms = jiffies_to_msecs(jiffies - start_jiffies);
  unsigned int current_minute = (elapsed_ms / 60000) + 1;

  if (!time_after_eq(jiffies, end_jiffies)) {
    pr_info("min=%u: Hello, timer!\n", current_minute);
  }

  mod_timer(&my_timer, jiffies + msecs_to_jiffies(interval_ms));
}

static ssize_t interval_show(struct kobject *kobj, struct kobj_attribute *attr,
                             char *buf) {
  return sprintf(buf, "%u\n", interval_ms);
}

static ssize_t interval_store(struct kobject *kobj, struct kobj_attribute *attr,
                              const char *buf, size_t count) {
  unsigned int new_val;
  int ret;

  ret = kstrtouint(buf, 10, &new_val);
  if (ret)
    return ret;

  // Защита от неадекватных значений
  if (new_val < 100 || new_val > 60000)
    return -EINVAL;

  interval_ms = new_val;

  // Если таймер еще активен, применяем новый интервал для следующего
  // срабатывания
  if (timer_pending(&my_timer)) {
    mod_timer(&my_timer, jiffies + msecs_to_jiffies(interval_ms));
  }

  return count;
}

static struct kobj_attribute interval_attribute =
    __ATTR(interval_ms, 0644, interval_show, interval_store);

static struct kobject *hw09_kobj;

// --- Инициализация модуля ---
static int __init timer_hw_init(void) {
  pr_info("HW_09 Timer module loaded\n");

  hw09_kobj = kobject_create_and_add("hw09_timer", kernel_kobj);
  if (!hw09_kobj)
    return -ENOMEM;

  if (sysfs_create_file(hw09_kobj, &interval_attribute.attr)) {
    pr_err("Ошибка создания файла в sysfs\n");
    kobject_put(hw09_kobj);
    return -ENOMEM;
  }

  start_jiffies = jiffies;
  end_jiffies = jiffies + msecs_to_jiffies(5 * 60 * 1000);

  timer_setup(&my_timer, timer_callback, 0);
  mod_timer(&my_timer, jiffies + msecs_to_jiffies(interval_ms));

  return 0;
}

// --- Выгрузка модуля ---
static void __exit timer_hw_exit(void) {
  timer_shutdown_sync(&my_timer);

  sysfs_remove_file(hw09_kobj, &interval_attribute.attr);
  kobject_put(hw09_kobj);

  pr_info("HW_09 Timer module unloaded\n");
}

module_init(timer_hw_init);
module_exit(timer_hw_exit);