ARCHS = armv7
TARGET = iphone:clang:10.3:6.0

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = iOS18SuitePrefs
iOS18SuitePrefs_FILES = iOS18SuiteRootListController.m LM18RootListController.m HW18RootListController.m HW18TodayPrefsController.m HW18PhotoCropController.m
iOS18SuitePrefs_INSTALL_PATH = /Library/PreferenceBundles
iOS18SuitePrefs_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore
iOS18SuitePrefs_PRIVATE_FRAMEWORKS = Preferences
iOS18SuitePrefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/bundle.mk
