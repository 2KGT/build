ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:14.0

THEOS_PACKAGE_SCHEME ?= rootless
INSTALL_TARGET_PROCESSES = YouTube

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AutoAC

# Upstream_*.x / Upstream_*.xm do build_engine.py tự đồng bộ (YouTube X...) mỗi lần build.
# Mã nguồn chia theo nhóm trong Sources/ (Core/Content/Player/UI/Distribution). BuildInfo.h và
# Upstream_* (do build_engine.py tạo) vẫn ở thư mục gốc.
AutoAC_FILES = $(wildcard Sources/*/*.x Sources/*/*.mm) $(wildcard Upstream_*.x Upstream_*.xm)
AutoAC_CFLAGS = -fobjc-arc -Wno-error -Wno-deprecated-declarations -I. -ISources/Core
AutoAC_FRAMEWORKS = UIKit Foundation AVFoundation AVKit MediaPlayer CoreMedia Photos Security SystemConfiguration

include $(THEOS_MAKE_PATH)/tweak.mk

# Nguồn của bundle ngôn ngữ nằm trong layout/ — Theos tự chép layout/... vào gói lúc stage,
# nên ở đây không tự chép nữa, chỉ dọn các bản đã stage (và chép lại cho sideload ở after-all).
AUTOAC_BUNDLE_SRC = layout/Library/Application Support/AutoAC.bundle

# THEOS_PACKAGE_INSTALL_PREFIX là /var/jb với rootless và rỗng với rootfull / roothide, nên đường dẫn đúng cho cả ba kiểu.
# Tệp .strings rỗng hoặc sai cú pháp bị bỏ khỏi gói (nếu không, bước đóng gói báo "Cannot parse a NULL or zero-length data").
after-stage::
	@DEST="$(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/Application Support/AutoAC.bundle"; \
	if [ -d "$$DEST" ]; then \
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
	@if [ -d "$(AUTOAC_BUNDLE_SRC)" ]; then rm -rf packages/sideload/AutoAC.bundle; cp -R "$(AUTOAC_BUNDLE_SRC)" packages/sideload/; fi
