ARCHS = armv7
TARGET = iphone:clang:10.3:6.0
THEOS_PACKAGE_COMPRESS = gzip
_THEOS_PLATFORM_DPKG_DEB_COMPRESSION = gzip

include $(THEOS)/makefiles/common.mk

SUBPROJECTS += LockMusic18
SUBPROJECTS += HomeWidgets18
SUBPROJECTS += Switcher6
SUBPROJECTS += LiquidGlassFolders6
SUBPROJECTS += LiquidGlassDock6
SUBPROJECTS += Volume18
SUBPROJECTS += iOS18SuitePrefs

include $(THEOS_MAKE_PATH)/aggregate.mk
