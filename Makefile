ARCHS = armv7 arm64
TARGET := iphone:clang:12.4:7.0
THEOS_PLATFORM_DEB_COMPRESSION_TYPE = gzip
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PadFullDate

PadFullDate_FILES = src/Tweak.xm src/PFDPreferences.m src/PFDDateFormatter.m
PadFullDate_CFLAGS = -fobjc-arc -Iheaders -Isrc
PadFullDate_FRAMEWORKS = UIKit Foundation CoreFoundation

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
