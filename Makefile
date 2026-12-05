TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = WeChat
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AFNLite
AFNLite_FILES = AFNBoot.m AFNConfig.m AFNHookKit.m \
	Hooks/AFNHookBatch1.m Hooks/AFNHookBatch2.m \
	Hooks/AFNHookBatch3.m Hooks/AFNHookBatch4.m
AFNLite_CFLAGS = -fobjc-arc -I$(THEOS_PROJECT_DIR) -I$(THEOS_PROJECT_DIR)/Hooks
AFNLite_FRAMEWORKS = UIKit Foundation AVFoundation UserNotifications
AFNLite_PRIVATE_FRAMEWORKS = Preferences
AFNLite_LIBRARIES = substrate
AFNLite_CFLAGS += -I$(THEOS_PROJECT_DIR)/include

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk
