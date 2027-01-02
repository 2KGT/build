#!/usr/bin/env python3
# version: 1.0.0 | 2026-12-17 | điều hướng repo build: `main.py docs` = tự gán version + dựng docs/ (VERSIONS.md, info.md, tree.html, CHANGELOG.md) + commit/push; thay ~70 dòng shell trong tweaks.yaml
# .github/scripts/main.py
"""
main.py — điểm vào của repo BUILD (cùng vai trò main.py của repo Sileo: workflow chỉ gọi một lệnh, logic nằm ở đây).

  python3 .github/scripts/main.py docs     tự gán version → dựng docs/ → commit + push (job Docs của tweaks.yaml)

Việc thêm lệnh mới: viết hàm cmd_xxx() rồi đăng ký vào COMMANDS.
Biến môi trường: EVENT_NAME (push|workflow_dispatch)  BEFORE_SHA (mốc trước; trống/0000 → lùi 1 commit)
                 STAMP_WORKFLOWS (1 = cũng gán version cho .github/workflows, cần PAT)  GITHUB_REF_NAME
"""
import os
import subprocess
import sys
import time

SCRIPTS = os.path.dirname(os.path.abspath(__file__))
OLD_VERSIONS = ".github/VERSIONS.md"        # vị trí cũ, đã chuyển sang docs/VERSIONS.md


def git(*args, check=True):
    r = subprocess.run(["git", *args], capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)}: {r.stderr.strip()[:300]}")
    return r


def script(name, *args, check=True):
    r = subprocess.run([sys.executable, os.path.join(SCRIPTS, name), *args])
    if check and r.returncode != 0:
        raise RuntimeError(f"{name} {' '.join(args)} thoát mã {r.returncode}")
    return r.returncode


def pick_base(before):
    """Mốc so sánh: BEFORE_SHA nếu dùng được, không thì commit liền trước."""
    if before and set(before) != {"0"} and git("cat-file", "-e", f"{before}^{{commit}}", check=False).returncode == 0:
        return before
    if git("rev-parse", "-q", "--verify", "HEAD~1", check=False).returncode == 0:
        return "HEAD~1"
    return ""


def commit_and_push(branch):
    git("config", "user.name", "GitHub Action")
    git("config", "user.email", "action@github.com")
    git("rm", "-q", "--ignore-unmatch", OLD_VERSIONS)
    git("add", ".github", "docs")
    if git("diff", "--cached", "--quiet", check=False).returncode == 0:
        print("Không có gì để cập nhật.")
        return
    git("commit", "-m", "🔢 Cập nhật VERSIONS.md + docs [skip ci]")
    # File tự sinh: có commit khác chen vào thì lấy bản mới nhất (ưu tiên bản của mình), KHÔNG gỡ conflict tay.
    for i in range(1, 6):
        git("fetch", "origin", branch)
        if git("rebase", "-X", "theirs", f"origin/{branch}", check=False).returncode != 0:
            print(f"⚠️ Rebase lỗi (lần {i}), huỷ và thử lại...")
            git("rebase", "--abort", check=False)
            time.sleep(3)
            continue
        script("versions.py")                                  # dựng lại VERSIONS.md trên nền mới nhất
        git("add", "docs/VERSIONS.md")
        if git("diff", "--cached", "--quiet", check=False).returncode != 0:
            git("commit", "-m", "🔢 Dựng lại VERSIONS.md [skip ci]")
        if git("push", check=False).returncode == 0:
            print("✅ Đã đẩy docs/.")
            return
        print(f"⚠️ Push lần {i} thất bại, thử lại...")
        time.sleep(3)
    raise RuntimeError("Push docs/ thất bại sau 5 lần.")


def cmd_docs():
    event = os.environ.get("EVENT_NAME", "")
    before = os.environ.get("BEFORE_SHA", "")
    branch = os.environ.get("GITHUB_REF_NAME") or git("rev-parse", "--abbrev-ref", "HEAD").stdout.strip()
    os.makedirs("docs", exist_ok=True)
    tip = git("rev-parse", "HEAD").stdout.strip()

    if event == "push" and before and set(before) != {"0"}:
        script("versions.py", "--check", before, tip, check=False)     # chỉ cảnh báo
        script("versions.py", "--stamp", before, tip)
    script("versions.py")

    # logs.py so "thay đổi chưa commit" với HEAD → lùi HEAD về mốc (tệp giữ nguyên), chạy, rồi trả HEAD về tip.
    os.environ["LOGS_AUTHOR"] = git("log", "-1", "--pretty=format:%an").stdout
    os.environ["LOGS_COMMIT_MSG"] = git("log", "-1", "--pretty=format:%s").stdout
    base = pick_base(before)
    if base:
        git("reset", "-q", base)
    try:
        script("logs.py")
    finally:
        git("reset", "-q", "--mixed", tip)
    commit_and_push(branch)


COMMANDS = {"docs": cmd_docs}


def main(argv):
    if len(argv) < 2 or argv[1] not in COMMANDS:
        print("Dùng: main.py {" + "|".join(COMMANDS) + "}")
        return 2
    try:
        COMMANDS[argv[1]]()
    except RuntimeError as e:
        print(f"::error::{e}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
