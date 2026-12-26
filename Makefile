ARCHS = armv7
TARGET = iphone:clang:9.3:6.0
DEBUG = 0
FINALPACKAGE = 1
PACKAGE_VERSION = $(THEOS_PACKAGE_BASE_VERSION)
TARGET_PRIVATE_FRAMEWORK_INCLUDE_PATH = $(ISYSROOT)/System/Library/Frameworks
TARGET_PRIVATE_FRAMEWORK_PATH = $(SYSROOT)/System/Library/Frameworks
include $(THEOS)/makefiles/common.mk
TWEAK_NAME = TwintegrationFix
TwintegrationFix_FILES = src/TIMain.m src/legacy5/T5Foundation.m
TwintegrationFix_CFLAGS = -fobjc-arc -fno-modules -O0 -g0 -include src/legacy5/T5Prefix.h -Wno-unused-function -Wno-unused-variable -Wno-unguarded-availability -Wno-unguarded-availability-new -DTE_INDEPENDENT_BUILD=1 -DTE_BUILD_VERSION=\"$(PACKAGE_VERSION)\"
TwintegrationFix_FRAMEWORKS = Foundation Security CFNetwork CoreText CoreGraphics
TwintegrationFix_LDFLAGS = -Wl,-flat_namespace
include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk

# The copied MIT and GPL code requires its notices in the package.
internal-stage::
	$(ECHO_NOTHING)mkdir -p "$(THEOS_STAGING_DIR)/Library/Application Support/TwintegrationFix"$(ECHO_END)
	$(ECHO_NOTHING)cp LICENSE THIRD_PARTY_NOTICES.md src/HeaderRuntime/XClientTransaction-LICENSE.txt "$(THEOS_STAGING_DIR)/Library/Application Support/TwintegrationFix/"$(ECHO_END)
