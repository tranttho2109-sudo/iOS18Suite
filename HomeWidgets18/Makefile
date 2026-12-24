ARCHS = armv7
TARGET = iphone:clang:10.3:6.0
THEOS_PACKAGE_COMPRESS = gzip
_THEOS_PLATFORM_DPKG_DEB_COMPRESSION = gzip

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = HomeWidgets18
HomeWidgets18_FILES = Tweak.xm
HomeWidgets18_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -I.
HomeWidgets18_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore MediaPlayer Accelerate

include $(THEOS_MAKE_PATH)/tweak.mk
