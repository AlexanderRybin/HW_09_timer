PWD := $(shell pwd)
KERNEL_DIR ?= /lib/modules/$(shell uname -r)/build

DRV_NAME := timer_hw

SRC_DIR := $(PWD)/src
BUILD_DIR := $(PWD)/build
BUILD_FILES := $(PWD)/*.ko
MODULE_FILES := $(BUILD_DIR)/$(DRV_NAME).ko

CLANG_FORMAT_VERS ?= 19
CLANG_FORMAT := clang-format-$(CLANG_FORMAT_VERS)
CLANG_FORMAT_FLAGS += -i
FORMAT_FILES := $(SRC_DIR)/*.c


$(shell mkdir -p $(BUILD_DIR))

all:
	$(MAKE) -C $(KERNEL_DIR) M=$(PWD) modules
	mv $(BUILD_FILES) $(BUILD_DIR)/.

load:
	insmod $(MODULE_FILES)

unload:
	rmmod $(MODULE_FILES)

clean: 
	$(MAKE) -C $(KERNEL_DIR) M=$(PWD) clean
	
format:
	$(CLANG_FORMAT) $(CLANG_FORMAT_FLAGS) $(FORMAT_FILES)

check:
	sudo ./tests/check.sh

.PHONY: build run remove install uninstall clean format check