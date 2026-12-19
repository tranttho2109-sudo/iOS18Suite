ARCHS = armv7
TARGET = iphone:clang:10.3:6.0
THEOS_PACKAGE_COMPRESS = gzip
_THEOS_PLATFORM_DPKG_DEB_COMPRESSION = gzip

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = LockMusic18
LockMusic18_FILES = Tweak.xm
LockMusic18_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -I.
LockMusic18_FRAMEWORKS = UIKit Foundation CoreGraphics CoreText QuartzCore Accelerate MediaPlayer AVFoundation AudioToolbox

include $(THEOS_MAKE_PATH)/tweak.mk
