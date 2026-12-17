#!/usr/bin/env python3
# version: 1.3.0 | 2026-12-15 | DÙNG CHUNG — file GIỐNG HỆT ở repo build và repo kho; thêm chức năng 3 (RUN_CLEAN_PAGES): xoá lịch sử Pages (runs 'pages build and deployment' + Deployments github-pages cũ, giữ bản đang chạy) | trước đó 1.2.0 (import notify, đổi tên từ tgbot) | 1.1.0 (2026-12-13): báo cáo có số liệu (commit/run/cache), đếm xoá THẬT (không đếm lỗi), phân trang cache, bắt mọi lỗi → báo thất bại đúng
# .github/scripts/clean.py
"""
clean.py — Dọn dẹp repo, được gọi từ Auto-sync-feather-sileo.yml Phase 2.

Chức năng 1 (--theos):  Xóa ghost submodule theos khỏi Git index
Chức năng 2 (--logs):   Reset lịch sử commit + xóa workflow runs + xóa cache Actions
Chức năng 3 (--pages):  Xóa lịch sử GitHub Pages: các run "pages build and deployment" (pages-build-deployment)
                        + các Deployment cũ của môi trường github-pages (GIỮ bản mới nhất = trang đang chạy)

File này dùng chung cho repo build và repo kho — workflow chỉ cần bật biến RUN_CLEAN_THEOS / RUN_CLEAN_LOGS / RUN_CLEAN_PAGES.
Thứ tự chạy: theos → pages → logs. Token cần quyền: actions: write, contents: write, deployments: write.

Biến môi trường:
  GITHUB_TOKEN / GH_TOKEN   — GitHub token (bắt buộc cho --logs)
  GITHUB_REPOSITORY         — Tên repo dạng "owner/repo"
  GITHUB_RUN_ID             — Run ID hiện tại (để bỏ qua khi xóa workflow runs)
  RUN_CLEAN_THEOS / RUN_CLEAN_LOGS / RUN_CLEAN_PAGES — "true" để bật từng chức năng
  TELEGRAM_TOKEN            — (tuỳ chọn) Telegram bot token
  TELEGRAM_TO               — (tuỳ chọn) Telegram chat ID
"""

import json
import os
import subprocess
import sys
import time
import urllib.request
import urllib.error

# Thêm SCRIPTS_DIR vào path để import notify
_SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if _SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, _SCRIPTS_DIR)

try:
    import notify as _notify  # notify_clean() nằm chung trong notify.py
except ImportError:
    class _notify:  # fallback khi chưa có notify.py
        @staticmethod
        def notify_clean(*args, **kwargs):
            print("ℹ️  Không tìm thấy notify.py — bỏ qua thông báo Telegram.")

STATS = {}   # số liệu gửi lên Telegram (notify_clean)


def _fmt_bytes(n):
    n = float(n or 0)
    for unit in ('B', 'KB', 'MB', 'GB'):
        if n < 1024 or unit == 'GB':
            return f'{n:.0f} {unit}' if unit == 'B' else f'{n:.1f} {unit}'
        n /= 1024


# ── Helpers ───────────────────────────────────────────────────────────────────

def run(cmd: list[str], check: bool = True, capture: bool = False) -> subprocess.CompletedProcess:
    """Chạy lệnh, in ra stdout trực tiếp hoặc capture tuỳ nhu cầu."""
    print(f"\n$ {' '.join(cmd)}")
    result = subprocess.run(
        cmd,
        check=False,
        capture_output=capture,
        text=True,
    )
    if check and result.returncode != 0:
        print(f"❌ Thất bại (exit {result.returncode}): {' '.join(cmd)}")
        if capture:
            print(result.stderr)
        sys.exit(result.returncode)
    return result


def gh_api(path: str, method: str = "GET", token: str = "", body: dict | None = None) -> dict | list | None:
    """
    Gọi GitHub REST API, trả về JSON hoặc None nếu lỗi.
    ✅ OPTIMIZED: Ngắn timeout thành 10s (default 15s), không rate-limit delay
    """
    url = f"https://api.github.com{path}"
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode("utf-8") if body is not None else None)
    if body is not None:
        req.add_header("Content-Type", "application/json")
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("X-GitHub-Api-Version", "2022-11-28")
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            body = resp.read()
            return json.loads(body) if body else {}
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        print(f"⚠️ GitHub API {method} {path} → HTTP {e.code}")
        return None
    except Exception as e:
        print(f"⚠️ GitHub API lỗi: {e}")
        return None


# ── Chức năng 1: Xóa ghost submodule theos ───────────────────────────────────

def clean_theos():
    print("\n" + "=" * 55)
    print("🧹 CHỨC NĂNG 1: Xóa ghost submodule theos")
    print("=" * 55)

    run(["git", "config", "--global", "user.name",  "github-actions[bot]"])
    run(["git", "config", "--global", "user.email", "github-actions[bot]@users.noreply.github.com"])

    # Xóa khỏi index (không fail nếu không tồn tại)
    result = run(["git", "rm", "-rf", "--cached", "theos"], check=False)
    if result.returncode != 0:
        print("ℹ️  theos không có trong index, bỏ qua git rm.")

    # Xóa thư mục vật lý nếu còn
    run(["rm", "-rf", "theos"], check=False)

    # Commit nếu có thay đổi
    result = run(["git", "diff", "--cached", "--quiet"], check=False)
    if result.returncode != 0:
        run(["git", "commit", "-m", "Fix: Remove ghost submodule theos [skip ci]"])
        run(["git", "push", "origin", "main"])
        print("✅ Đã xóa ghost submodule theos và push lên main!")
        STATS["theos_removed"] = True
    else:
        print("✅ Không có thay đổi — theos đã sạch từ trước.")
        STATS["theos_removed"] = False

    return True


# ── Chức năng 2: Reset commit history + xóa workflow runs + xóa cache ────────

def _is_pages_run(r):
    """Run của workflow tự động của GitHub Pages ('pages build and deployment')."""
    hay = f"{r.get('path', '')} {r.get('name', '')} {r.get('display_title', '')}".lower()
    return "pages-build-deployment" in hay or "pages build and deployment" in hay


def clean_pages():
    print("\n" + "=" * 55)
    print("🌐 CHỨC NĂNG 3: Xóa lịch sử GitHub Pages (pages-build-deployment)")
    print("=" * 55)

    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN", "")
    repo  = os.environ.get("GITHUB_REPOSITORY", "")
    current_run_id = os.environ.get("GITHUB_RUN_ID", "")
    if not token or not repo:
        print("❌ Thiếu GH_TOKEN hoặc GITHUB_REPOSITORY")
        sys.exit(1)

    # ── Bước 1: xoá các run 'pages build and deployment' ───────────────────
    print("\n🗑️  Bước 1: Xóa các run pages-build-deployment...")
    pages_runs, page = [], 1
    while page <= 10:
        data = gh_api(f"/repos/{repo}/actions/runs?status=completed&per_page=100&page={page}", token=token)
        chunk = (data or {}).get("workflow_runs", []) or []
        pages_runs.extend(r for r in chunk if _is_pages_run(r))
        if len(chunk) < 100:
            break
        page += 1
    ok = bad = 0
    for r in pages_runs:
        rid = str(r.get("id", ""))
        if rid == current_run_id:
            continue
        if gh_api(f"/repos/{repo}/actions/runs/{rid}", method="DELETE", token=token) is None:
            bad += 1
        else:
            ok += 1
    STATS.update(pages_runs=ok, pages_runs_failed=bad)
    print(f"✅ Đã xóa {ok} run Pages" + (f", lỗi {bad}" if bad else "") + ".")

    # ── Bước 2: xoá Deployment cũ của github-pages (giữ bản mới nhất = trang đang chạy) ──
    print("\n🚀 Bước 2: Xóa Deployment cũ của github-pages...")
    deps, page = [], 1
    while page <= 5:
        chunk = gh_api(f"/repos/{repo}/deployments?environment=github-pages&per_page=100&page={page}", token=token)
        if not isinstance(chunk, list) or not chunk:
            break
        deps.extend(chunk)
        if len(chunk) < 100:
            break
        page += 1
    deps.sort(key=lambda d: d.get("created_at", ""), reverse=True)
    old = deps[1:]                       # deps[0] = lần triển khai mới nhất, đang phục vụ trang → GIỮ
    ok = bad = 0
    for d in old:
        did = d.get("id")
        # Deployment phải ở trạng thái 'inactive' mới xoá được
        gh_api(f"/repos/{repo}/deployments/{did}/statuses", method="POST", token=token, body={"state": "inactive"})
        if gh_api(f"/repos/{repo}/deployments/{did}", method="DELETE", token=token) is None:
            bad += 1
        else:
            ok += 1
    STATS.update(pages_deploys=ok, pages_deploys_failed=bad)
    print(f"✅ Đã xóa {ok}/{len(old)} deployment cũ" + (f", lỗi {bad} (thường do thiếu quyền deployments: write)" if bad else "") + ".")
    return True


def clean_logs():
    print("\n" + "=" * 55)
    print("🗑️  CHỨC NĂNG 2: Reset commit history + xóa workflow runs + cache")
    print("=" * 55)

    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN", "")
    repo  = os.environ.get("GITHUB_REPOSITORY", "")
    current_run_id = os.environ.get("GITHUB_RUN_ID", "")

    if not token or not repo:
        print("❌ Thiếu GH_TOKEN hoặc GITHUB_REPOSITORY")
        sys.exit(1)

    # ── BƯỚC 1: Reset lịch sử commit về 1 commit sạch ──────────────────────
    print("\n🧽 Bước 1: Reset lịch sử commit...")

    run(["git", "config", "--global", "user.name",  "github-actions[bot]"])
    run(["git", "config", "--global", "user.email", "github-actions[bot]@users.noreply.github.com"])

    cnt = run(["git", "rev-list", "--count", "HEAD"], check=False, capture=True)
    if cnt.returncode == 0 and cnt.stdout.strip().isdigit():
        STATS["commits_before"] = int(cnt.stdout.strip())

    run(["git", "checkout", "--orphan", "temp_clean_branch"])
    # Chỉ stage file đã được Git theo dõi. Dùng "add -A" sẽ nuốt luôn theos_engine/,
    # output/, public_repo_target/ (thư mục sinh ra khi build) vào lịch sử mới.
    run(["git", "add", "-u"])
    run(["git", "commit", "-m", "🚀 Initial Clean Repository Base [skip ci]"])
    run(["git", "branch", "-D", "main"])
    run(["git", "branch", "-m", "main"])
    run(["git", "push", "origin", "main", "--force"])
    print("✅ Đã reset lịch sử commit!")

    # ── BƯỚC 2: Xóa workflow runs cũ (OPTIMIZED: batch delete) ─────────────
    print("\n🗑️  Bước 2: Xóa workflow runs cũ...")

    # ✅ Fetch tất cả pages một lần thay vì loop
    all_runs = []
    page = 1
    while page <= 10:  # max 10 pages = 1000 runs
        data = gh_api(
            f"/repos/{repo}/actions/runs?status=completed&per_page=100&page={page}",
            token=token,
        )
        if not data or not data.get("workflow_runs"):
            break
        all_runs.extend(data.get("workflow_runs", []))
        if len(data.get("workflow_runs", [])) < 100:
            break
        page += 1

    deleted = failed = skipped = 0
    for r in all_runs:
        run_id = str(r.get("id", ""))
        if run_id == current_run_id:
            skipped += 1
            continue
        if gh_api(f"/repos/{repo}/actions/runs/{run_id}", method="DELETE", token=token) is None:
            failed += 1          # lỗi quyền / đã bị xoá → không tính là đã xoá
        else:
            deleted += 1

    STATS.update(runs_deleted=deleted, runs_failed=failed, runs_total=deleted + failed)
    print(f"✅ Đã xóa {deleted} workflow runs" + (f", lỗi {failed}" if failed else "") + f" (bỏ qua {skipped} run hiện tại).")

    # ── BƯỚC 3: Xóa cache Actions ──────────────────────────────────────────
    print("\n🗄️  Bước 3: Xóa cache Actions...")

    caches, page = [], 1
    while page <= 10:
        cache_data = gh_api(f"/repos/{repo}/actions/caches?per_page=100&page={page}", token=token)
        chunk = cache_data.get("actions_caches", []) if cache_data else []
        caches.extend(chunk)
        if len(chunk) < 100:
            break
        page += 1

    if not caches:
        print("ℹ️  Không có cache nào cần xóa.")
        STATS.update(caches_deleted=0, cache_bytes=0)
    else:
        ok = freed = 0
        for c in caches:
            cache_id = c.get("id")
            if cache_id and gh_api(f"/repos/{repo}/actions/caches/{cache_id}", method="DELETE", token=token) is not None:
                ok += 1
                freed += c.get("size_in_bytes", 0) or 0
        STATS.update(caches_deleted=ok, cache_bytes=freed)
        print(f"✅ Đã xóa {ok}/{len(caches)} cache Actions ({_fmt_bytes(freed)}).")

    return True


# ── Entry point ───────────────────────────────────────────────────────────────

def print_summary(success, error=""):
    box = "═" * 46
    print(f"\n{box}\n{'🧹 KẾT QUẢ DỌN DẸP' if success else '❌ DỌN DẸP THẤT BẠI'}\n{box}")
    rows = []
    if "theos_removed" in STATS:
        rows.append(("Theos ghost", "đã gỡ" if STATS["theos_removed"] else "đã sạch từ trước"))
    if "pages_runs" in STATS:
        rows.append(("Pages runs", f"xoá {STATS['pages_runs']}" + (f" (lỗi {STATS['pages_runs_failed']})" if STATS.get("pages_runs_failed") else "")))
    if "pages_deploys" in STATS:
        rows.append(("Pages deploy", f"xoá {STATS['pages_deploys']}" + (f" (lỗi {STATS['pages_deploys_failed']})" if STATS.get("pages_deploys_failed") else "")))
    if "commits_before" in STATS:
        rows.append(("Lịch sử commit", f"{STATS['commits_before']} → 1"))
    if "runs_deleted" in STATS:
        rows.append(("Workflow runs", f"xoá {STATS['runs_deleted']}/{STATS['runs_total']}"
                     + (f" (lỗi {STATS['runs_failed']})" if STATS.get("runs_failed") else "")))
    if "caches_deleted" in STATS:
        rows.append(("Cache Actions", f"xoá {STATS['caches_deleted']} · {_fmt_bytes(STATS.get('cache_bytes', 0))}"))
    rows.append(("Thời gian", f"{STATS.get('elapsed', 0):.0f} giây"))
    for k, v in rows:
        print(f"  {k:<16}: {v}")
    if error:
        print(f"  {'Lỗi':<16}: {error}")
    print(box)


def main():
    run_theos = os.environ.get("RUN_CLEAN_THEOS", "false").lower() == "true"
    run_logs  = os.environ.get("RUN_CLEAN_LOGS",  "false").lower() == "true"
    run_pages = os.environ.get("RUN_CLEAN_PAGES", "false").lower() == "true"

    if not run_theos and not run_logs and not run_pages:
        print("ℹ️  Không có chức năng nào được tick — clean.py kết thúc sớm.")
        sys.exit(0)

    success, error, t0 = True, "", time.time()
    try:
        if run_theos:
            clean_theos()
        if run_pages:                    # trước --logs: --logs reset lịch sử rồi xoá mọi run
            clean_pages()
        if run_logs:
            clean_logs()
    except BaseException as e:           # SystemExit (sys.exit(1)) lẫn mọi exception khác → đều là THẤT BẠI
        success = False
        error = f"mã thoát {e.code}" if isinstance(e, SystemExit) and e.code not in (None, 0) else \
                (str(e) or type(e).__name__)
        raise
    finally:
        STATS["elapsed"] = time.time() - t0
        print_summary(success, error)
        try:
            _notify.notify_clean(run_theos, run_logs, success, STATS, error, run_pages=run_pages)
        except TypeError:                # notify.py bản cũ chưa nhận số liệu
            try:
                _notify.notify_clean(run_theos, run_logs, success)
            except Exception as e:
                print(f"⚠️ Gửi thông báo Telegram lỗi: {e}")
        except Exception as e:
            print(f"⚠️ Gửi thông báo Telegram lỗi: {e}")


if __name__ == "__main__":
    main()
