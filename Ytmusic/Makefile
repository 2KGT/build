ifeq ($(ROOTLESS),1)
THEOS_PACKAGE_SCHEME = rootless
else ifeq ($(ROOTHIDE),1)
THEOS_PACKAGE_SCHEME = roothide
endif

ARCHS = arm64
INSTALL_TARGET_PROCESSES = YouTubeMusic
TARGET = iphone:clang:16.5:13.0
PACKAGE_VERSION = 0.0.1

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Ytmusic
SRC_DIRS = Core Ads Download Playback Settings UI
$(TWEAK_NAME)_FILES = $(shell find $(SRC_DIRS) \( -name '*.x' -o -name '*.xm' -o -name '*.m' -o -name '*.mm' \) 2>/dev/null)
$(TWEAK_NAME)_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-error -DTWEAK_VERSION=$(PACKAGE_VERSION) -ICore -ISettings -I$(THEOS_PROJECT_DIR)
$(TWEAK_NAME)_FRAMEWORKS = UIKit Foundation AVFoundation AVKit MediaPlayer CoreMedia Photos Security MediaToolbox AudioToolbox VideoToolbox Metal MetalKit QuartzCore
$(TWEAK_NAME)_LIBRARIES = c++

# Giữ đăng nhập khi sideload IPA (mặc định bật; jailbreak truyền SIDELOADING=0)
ifneq ($(SIDELOADING),0)
$(TWEAK_NAME)_FILES += Sideloading.x
endif

include $(THEOS_MAKE_PATH)/tweak.mk

# Bản chèn vào IPA: chép dylib + bundle vào packages/sideload/ (như AutoAC)
after-all::
	@mkdir -p packages/sideload
	@cp -f "$(THEOS_OBJ_DIR)/$(TWEAK_NAME).dylib" packages/sideload/ 2>/dev/null || true
	@rm -rf packages/sideload/Ytmusic.bundle; cp -R "layout/Library/Application Support/Ytmusic.bundle" packages/sideload/
