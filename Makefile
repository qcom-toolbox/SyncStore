# iPod touch 5th gen = 32-bit armv7, iOS 9.3.5
TARGET := iphone:clang:9.3:8.0
ARCHS = armv7
INSTALL_TARGET_PROCESSES = SyncStore

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = SyncStore
SyncStore_FILES = $(wildcard *.m)
SyncStore_FRAMEWORKS = UIKit Foundation CoreGraphics
# Old SDK + modern clang: disable modules (iOS 9.3 SDK ships deprecated module.map files)
# -marm: the modern linker drops the Thumb bit from entry points and function pointers on armv7,
# so Thumb code crashes on launch on iOS 9. Compiling in ARM mode avoids Thumb entirely.
SyncStore_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -fno-modules -Wno-deprecated-module-dot-map -marm
SyncStore_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
