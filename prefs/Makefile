ARCHS = armv7
TARGET = iphone:clang:9.3:6.0
include $(THEOS)/makefiles/common.mk
BUNDLE_NAME = TwintegrationFixPrefs
TwintegrationFixPrefs_FILES = TIPrefs.m
TwintegrationFixPrefs_CFLAGS = -fobjc-arc -fno-modules -Wno-unused-function
TwintegrationFixPrefs_FRAMEWORKS = Foundation UIKit
TwintegrationFixPrefs_PRIVATE_FRAMEWORKS = Preferences
TwintegrationFixPrefs_LDFLAGS = -Wl,-segalign,4000
TwintegrationFixPrefs_INSTALL_PATH = /Library/PreferenceBundles
include $(THEOS_MAKE_PATH)/bundle.mk
