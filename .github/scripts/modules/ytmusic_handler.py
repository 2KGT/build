# version: 1.1.0 | 2026-12-30 | tự nối headers/YouTubeMusicHeader vào dự án trước khi build
# .github/scripts/modules/ytmusic_handler.py
import os

IDENTIFIER = "com.google.ios.youtubemusic"
TAG = "YTMUSIC-HANDLER"

# Thư mục do Dump-Unified tạo; hooks.py dùng để kiểm tra hook
HEADER_DIRS = ["YouTubeMusicHeader"]

# File này nằm ở .github/scripts/modules/ nên gốc repo cao hơn 3 cấp
REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))


def setup(proj_dir, config):
    for name in HEADER_DIRS:
        source = os.path.join(REPO_ROOT, "headers", name)
        target = os.path.join(proj_dir, name)

        if not os.path.isdir(source):
            raise FileNotFoundError(f"[{TAG}] Không thấy {source} (workflow đã checkout headers/ chưa?)")

        if os.path.islink(target):
            os.remove(target)  # link cũ từ lần build trước
        elif os.path.exists(target):
            print(f"[{TAG}] {target} đã có sẵn, giữ nguyên")
            continue

        os.symlink(source, target, target_is_directory=True)
        print(f"[{TAG}] {name} -> {source}")
