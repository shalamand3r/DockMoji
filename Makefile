export THEOS ?= $(HOME)/theos
export THEOS_PACKAGE_SCHEME = rootless
export TARGET = iphone:16.5:15.0
export ARCHS = arm64 arm64e

FINALPACKAGE = 1
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DockMoji
BUNDLE_NAME = DockMojiPrefs

DockMoji_FILES = Tweak.x DockMojiBar.m DockMojiEmoji.m DockMojiPlate.m DockMojiSettings.m DockMojiTones.m
DockMoji_FRAMEWORKS = UIKit QuartzCore CoreGraphics
DockMoji_CFLAGS = -fobjc-arc -Wall -Wextra -Wno-unused-parameter

# The preview borrows the bar from the tweak, which is in Settings too.
DockMojiPrefs_FILES = DockMojiPrefs/DockMojiRootListController.m DockMojiPrefs/DockMojiPreview.m
DockMojiPrefs_INSTALL_PATH = /Library/PreferenceBundles
DockMojiPrefs_FRAMEWORKS = UIKit QuartzCore CoreGraphics
DockMojiPrefs_PRIVATE_FRAMEWORKS = Preferences
DockMojiPrefs_CFLAGS = -fobjc-arc -Wall -Wextra -Wno-unused-parameter
DockMojiPrefs_RESOURCE_DIRS = DockMojiPrefs/Resources

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp DockMojiPrefs/entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/DockMojiPrefs.plist$(ECHO_END)
	$(ECHO_NOTHING)chmod -R a+rX $(THEOS_STAGING_DIR)$(ECHO_END) # Apps and Settings run as mobile.
