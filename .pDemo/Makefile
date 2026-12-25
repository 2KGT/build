ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = TWEAK_NAME
AutoAC_FILES = Tweak.x
AutoAC_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk

# Lệnh tùy chỉnh để build tự động cả 3 bản
buildall:
	$(MAKE) clean package
	cp .theos/obj/debug/TWEAK_NAME.dylib ./packages/TWEAK_NAME.dylib
	$(MAKE) clean package THEOS_PACKAGE_SCHEME=rootless
	$(MAKE) clean package THEOS_PACKAGE_SCHEME=roothide