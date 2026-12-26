ARCHS = armv7 arm64
TARGET = iphone:clang:9.3
TARGET_OS_DEPLOYMENT_VERSION_armv7 = 5.0
TARGET_OS_DEPLOYMENT_VERSION_arm64 = 7.0
DEBUG = 0
FINALPACKAGE = 1
PACKAGE_VERSION = $(THEOS_PACKAGE_BASE_VERSION)
TARGET_PRIVATE_FRAMEWORK_INCLUDE_PATH = $(ISYSROOT)/System/Library/Frameworks
TARGET_PRIVATE_FRAMEWORK_PATH = $(SYSROOT)/System/Library/Frameworks
include $(THEOS)/makefiles/common.mk
TWEAK_NAME = TWIntegrationFix
TWIntegrationFix_FILES = src/TIMain.m src/legacy5/T5Foundation.m
TWIntegrationFix_CFLAGS = -fobjc-arc -fno-modules -O0 -g0 -include src/legacy5/T5Prefix.h -Wno-unused-function -Wno-unused-variable -Wno-unguarded-availability -Wno-unguarded-availability-new -DTE_INDEPENDENT_BUILD=1 -DTE_BUILD_VERSION=\"$(PACKAGE_VERSION)\"
# TweetEnabler+ has classes with the same names, and iOS loads both tweaks into
# Twitter. Two classes of one name break whichever tweak loads second.
TWIntegrationFix_CFLAGS += -DTE5Protocol=TI_TE5Protocol -DTE5URLComponents=TI_TE5URLComponents -DTE5URLQueryItem=TI_TE5URLQueryItem -DTE5Route=TI_TE5Route -DTEStandalonePlan=TI_TEStandalonePlan -DTEStandaloneTimeline=TI_TEStandaloneTimeline
TWIntegrationFix_FRAMEWORKS = Foundation Security CFNetwork CoreText CoreGraphics
# The 9.3 SDK does not list __Unwind_Resume; every iOS has it in libSystem.
TWIntegrationFix_LDFLAGS = -Wl,-flat_namespace -Wl,-U,__Unwind_Resume
include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk

# The copied MIT and GPL code requires its notices in the package.
internal-stage::
	$(ECHO_NOTHING)mkdir -p "$(THEOS_STAGING_DIR)/Library/Application Support/TWIntegrationFix"$(ECHO_END)
	$(ECHO_NOTHING)cp LICENSE THIRD_PARTY_NOTICES.md src/HeaderRuntime/XClientTransaction-LICENSE.txt "$(THEOS_STAGING_DIR)/Library/Application Support/TWIntegrationFix/"$(ECHO_END)
