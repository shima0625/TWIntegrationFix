ARCHS = armv7 arm64
TARGET = iphone:clang:9.3
TARGET_OS_DEPLOYMENT_VERSION_armv7 = 5.0
TARGET_OS_DEPLOYMENT_VERSION_arm64 = 7.0
include $(THEOS)/makefiles/common.mk
BUNDLE_NAME = TWIntegrationFixPrefs
TWIntegrationFixPrefs_FILES = TIPrefs.m
TWIntegrationFixPrefs_CFLAGS = -fobjc-arc -fno-modules -Wno-unused-function
TWIntegrationFixPrefs_FRAMEWORKS = Foundation UIKit
TWIntegrationFixPrefs_PRIVATE_FRAMEWORKS = Preferences
TWIntegrationFixPrefs_LDFLAGS = -Wl,-segalign,4000
TWIntegrationFixPrefs_INSTALL_PATH = /Library/PreferenceBundles
include $(THEOS_MAKE_PATH)/bundle.mk
