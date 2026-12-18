ARCHS = armv7 arm64
TARGET := iphone:clang:12.4:7.0

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PadFullDatePrefs

PadFullDatePrefs_FILES = PFDPrefsRootListController.m ../src/PFDPreferences.m ../src/PFDDateFormatter.m
PadFullDatePrefs_FRAMEWORKS = UIKit Foundation CoreFoundation
PadFullDatePrefs_PRIVATE_FRAMEWORKS = Preferences
PadFullDatePrefs_INSTALL_PATH = /Library/PreferenceBundles
PadFullDatePrefs_CFLAGS = -fobjc-arc -I../src

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/PadFullDate.plist$(ECHO_END)
