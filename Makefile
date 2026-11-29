export TARGET := iphone:clang:latest:15.0
export ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = WeChat

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WeChatGlass
WeChatGlass_FILES = Tweak.xm
WeChatGlass_FRAMEWORKS = UIKit Foundation QuartzCore
WeChatGlass_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function

include $(THEOS_MAKE_PATH)/tweak.mk
