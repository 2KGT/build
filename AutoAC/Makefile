ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:14.0

# Kiểu gói: rootless (mặc định) | roothide | rootfull (để trống).
#   make package                              → rootless
#   make package THEOS_PACKAGE_SCHEME=roothide
#   make package THEOS_PACKAGE_SCHEME=        → rootfull
THEOS_PACKAGE_SCHEME ?= rootless
INSTALL_TARGET_PROCESSES = YouTube

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AutoAC

# Upstream_*.x / Upstream_*.xm do build_engine.py tự đồng bộ (YouTube X...) mỗi lần build
AutoAC_FILES = Tweak.x Sideloading.x $(wildcard Upstream_*.x Upstream_*.xm)
AutoAC_CFLAGS = -fobjc-arc -Wno-error -Wno-deprecated-declarations
AutoAC_FRAMEWORKS = UIKit Foundation AVFoundation AVKit MediaPlayer CoreMedia Photos Security

include $(THEOS_MAKE_PATH)/tweak.mk

# Gói ngôn ngữ AutoAC.bundle → <tiền tố>/Library/Application Support/AutoAC.bundle.
# THEOS_PACKAGE_INSTALL_PREFIX là /var/jb với rootless và rỗng với rootfull / roothide, nên đường dẫn đúng cho cả ba kiểu.
# Tệp .strings rỗng hoặc sai cú pháp bị bỏ khỏi gói (nếu không, bước đóng gói báo "Cannot parse a NULL or zero-length data").
after-stage::
	@if [ -d AutoAC.bundle ]; then \
		BASE="$(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/Application Support"; \
		DEST="$$BASE/AutoAC.bundle"; \
		mkdir -p "$$BASE"; \
		rm -rf "$$DEST"; \
		cp -R AutoAC.bundle "$$DEST"; \
		find "$$DEST" -name '*.strings' | while read -r f; do \
			if [ ! -s "$$f" ]; then \
				echo "[AutoAC] bo qua tep rong: $$f"; rm -f "$$f"; \
			elif command -v plutil >/dev/null 2>&1 && ! plutil -lint "$$f" >/dev/null 2>&1; then \
				echo "[AutoAC] bo qua tep loi cu phap: $$f"; rm -f "$$f"; \
			fi; \
		done; \
		find "$$DEST" -type d -empty -delete 2>/dev/null || true; \
	fi

# Bản dylib để chèn vào IPA (Sideloadly / cyan / TrollStore): sau mỗi lần build, chép dylib + bundle vào packages/sideload/
after-all::
	@mkdir -p packages/sideload
	@cp -f "$(THEOS_OBJ_DIR)/$(TWEAK_NAME).dylib" packages/sideload/ 2>/dev/null || true
	@if [ -d AutoAC.bundle ]; then rm -rf packages/sideload/AutoAC.bundle; cp -R AutoAC.bundle packages/sideload/; fi
