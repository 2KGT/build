#!/usr/bin/env python3
# version: 1.4.0 | 2027-01-01 | tự gán thêm dòng '# <đường dẫn thật của file>' ngay dưới dòng version (thay version_stamp.py); thêm --paths điền một lần cho mọi file; theo dõi cả .github/ISSUE_TEMPLATE | trước đó 1.3.0 | 2026-12-31 | --stamp tự dọn dòng version: chỉ giữ bản hiện tại + 1 bản gần nhất
# .github/scripts/versions.py
"""
TỰ ĐỘNG HOÁ VERSIONS.md

  python3 .github/scripts/versions.py                 dựng lại docs/VERSIONS.md
  python3 .github/scripts/versions.py --check A B     cảnh báo file đã sửa (A..B) mà chưa tăng số version
  python3 .github/scripts/versions.py --stamp A B     TỰ GÁN version + ngày cho file đã sửa (A..B):
                                                      chưa có dòng version → 1.0.0 · sửa mà số không đổi → patch+1 ·
                                                      bạn tự tăng số → giữ nguyên · luôn đặt ngày = hôm nay (giờ VN)
                                                      + luôn đảm bảo dòng '# <đường dẫn thật>' nằm ngay dưới dòng version
  python3 .github/scripts/versions.py --paths         điền/sửa dòng '# <đường dẫn thật>' cho MỌI file hệ thống (không đổi số version)

Nguồn dữ liệu (không ghi tay gì vào VERSIONS.md):
  • Bảng hiện tại : dòng đầu mỗi file hệ thống
        YAML / Python : # version: 2.1.0 | 2026-11-06 | mô tả ngắn
        Markdown      : <!-- version: 2.1.0 | 2026-11-06 | mô tả ngắn -->
        JSON          : "_version": "2.1.0 | 2026-11-06 | mô tả ngắn"
  • Lịch sử       : git log của từng file — mỗi lần số version đổi là một dòng (theo cả đổi tên file)
Chạy từ thư mục gốc của repo.
"""
import glob
import json
import os
import re
import subprocess
import sys

__version__ = "1.4.0"

OUTPUT = os.path.join("docs", "VERSIONS.md")
PATTERNS = [".github/workflows/*.yml", ".github/workflows/*.yaml", ".github/scripts/*.py",
            ".github/scripts/modules/*.py", ".github/scripts/core/*.py", ".github/*.json", ".github/ISSUE_TEMPLATE/*.yml"]
RE_LINE = re.compile(r"^(?:#|<!--)\s*version:\s*(\d+\.\d+\.\d+)\s*(?:\|\s*(\d{4}-\d{2}-\d{2}))?\s*(?:\|\s*(.*?))?\s*(?:-->)?\s*$")
RE_JSON = re.compile(r'"_version"\s*:\s*"([^"]+)"')
RE_VERSION = re.compile(r"^(\d+\.\d+\.\d+)\s*(?:\|\s*(\d{4}-\d{2}-\d{2}))?\s*(?:\|\s*(.*))?$")
MAX_HISTORY = 100
KEEP_ENTRIES = 2                     # dòng version hiện tại + 1 bản gần nhất; bản cũ hơn bị dọn ở lần ghi kế tiếp
SEP = " | trước đó "


def trim_note(note, keep=KEEP_ENTRIES):
    """Ghi chú dạng 'mô tả | trước đó V | ngày | mô tả | trước đó ...': chỉ giữ `keep` mục đầu."""
    return SEP.join(note.split(SEP)[:keep])


def current_note(note):
    """Chỉ phần mô tả của bản hiện tại (bỏ chuỗi 'trước đó ...') để bảng VERSIONS.md không phình."""
    return note.split(SEP)[0]


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, text=True, encoding="utf-8", errors="replace")
    return r.stdout if r.returncode == 0 else ""


def parse(text):
    """Trả về {'version','date','note'} hoặc None nếu file chưa đánh số."""
    for line in text.splitlines()[:8]:
        m = RE_LINE.match(line.strip())
        if m:
            return {"version": m.group(1), "date": m.group(2) or "", "note": (m.group(3) or "").strip()}
    m = RE_JSON.search(text[:2000])
    if m:
        v = RE_VERSION.match(m.group(1).strip())
        if v:
            return {"version": v.group(1), "date": v.group(2) or "", "note": (v.group(3) or "").strip()}
    return None


def managed_files():
    files = set()
    for pattern in PATTERNS:
        files.update(glob.glob(pattern))
    return sorted(f.replace(os.sep, "/") for f in files if os.path.basename(f) != "__init__.py")


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def history(path):
    """Các lần đổi số version của một file, cũ → mới (đi theo cả khi file bị đổi tên)."""
    out = git("log", "--follow", "--name-only", "--format=%x00%H %as", "--", path)
    commits = []
    for chunk in out.split("\x00")[1:]:
        lines = [l for l in chunk.splitlines() if l.strip()]
        if len(lines) >= 2:
            sha, date = lines[0].split(" ", 1)
            commits.append((sha, date, lines[1].strip()))
    rows, prev = [], None
    for sha, date, p in reversed(commits):
        info = parse(git("show", f"{sha}:{p}"))
        if info and info["version"] != prev:
            rows.append({"date": date, "file": path, "version": info["version"], "note": info["note"], "first": prev is None, "sha": sha[:7]})
            prev = info["version"]
    return rows


def cell(text):
    """Ghi chú có ký tự | sẽ làm vỡ bảng markdown nên escape."""
    return (text or "—").replace("|", "\\|")


def short(path):
    return path[len(".github/"):] if path.startswith(".github/") else path


def build():
    files = managed_files()
    table, hist = [], []
    for f in files:
        info = parse(read(f))
        table.append((f, info))
        hist += history(f)
    hist.sort(key=lambda r: (r["date"], r["file"]), reverse=True)

    L = ["<!-- TỰ ĐỘNG TẠO bởi scripts/versions.py — đừng sửa tay. Muốn đổi số: sửa dòng `version:` đầu từng file. -->",
         "# Phiên bản hệ thống build", "",
         "## Hiện tại", "", "| File | Phiên bản | Ngày | Mô tả |", "|------|-----------|------|-------|"]
    for f, info in table:
        if info:
            L.append(f"| `{short(f)}` | **{info['version']}** | {info['date'] or '—'} | {cell(current_note(info['note']))} |")
        else:
            L.append(f"| `{short(f)}` | _chưa đánh số_ | — | — |")
    L += ["", "File _chưa đánh số_ sẽ được ghi số ở lần sửa tiếp theo của chính file đó.", "",
          "## Lịch sử đổi phiên bản", ""]
    if hist:
        L += ["| Ngày | File | Phiên bản | Ghi chú | Commit |", "|------|------|-----------|---------|--------|"]
        for r in hist[:MAX_HISTORY]:
            note = cell(current_note(r["note"]))
            L.append(f"| {r['date']} | `{short(r['file'])}` | {r['version']}{' (lần đầu)' if r['first'] else ''} | {note} | `{r['sha']}` |")
    else:
        L.append("_Chưa có lịch sử git cho các file đã đánh số (sẽ xuất hiện sau commit đầu tiên chứa dòng `version:`)._")
    L += ["", "## Quy ước", "",
          "- `MAJOR`: đổi ô nhập hoặc cách file nối với file khác. `MINOR`: thêm tính năng tương thích. `PATCH`: sửa lỗi.",
          "- Chỉ file được sửa mới tăng số. Workflow cảnh báo nếu file bị sửa mà số không đổi.",
          "- Workflow ghi rõ engine tối thiểu (`REQUIRES_ENGINE`) và dừng sớm ở bước `plan` nếu thiếu.",
          "- Push sửa file trong `.github/` → workflow tự gán version (patch+1) và ngày cho file đó; muốn nâng MINOR/MAJOR thì tự sửa dòng `version:`.",
          "- File workflow (`.github/workflows/`) chỉ tự gán được khi repo có secret `WORKFLOW_PAT`; không có thì chỉ cảnh báo."]
    return "\n".join(L) + "\n"


def cmd_generate():
    content = build()
    old = read(OUTPUT)
    if content == old:
        print("VERSIONS.md đã mới, không đổi gì.")
        return
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    with open(OUTPUT, "w", encoding="utf-8") as fh:
        fh.write(content)
    print(f"Đã cập nhật {OUTPUT}")


def cmd_check(before, sha):
    zero = "0" * 40
    ok_before = bool(before) and before != zero and bool(git("cat-file", "-t", before).strip())
    names = (git("diff", "--name-only", "--diff-filter=AM", before, sha) if ok_before
             else git("diff-tree", "--no-commit-id", "--name-only", "-r", "--diff-filter=AM", sha)).split()
    managed = set(managed_files())
    warned = 0
    for path in names:
        if path not in managed:
            continue
        new = parse(git("show", f"{sha}:{path}"))
        old = parse(git("show", f"{before}:{path}")) if ok_before else None
        if new is None:
            print(f"::notice file={path}::File hệ thống chưa có dòng version — nên thêm ở lần sửa này.")
        elif old and old["version"] == new["version"]:
            print(f"::warning file={path}::Đã sửa nội dung nhưng version vẫn là {new['version']} — hãy tăng số.")
            warned += 1
    print(f"Kiểm tra version: {warned} file có thể quên tăng số.")

def _today():
    import datetime
    return datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=7))).strftime("%Y-%m-%d")


RE_PATH = re.compile(r"^(?:#|<!--)\s*\.github/\S+\s*(?:-->)?$")


def _ensure_path(lines, idx, path, prefix):
    """Dòng ngay dưới 'version:' là đường dẫn thật của file (sai/thiếu thì sửa). Trả True nếu có đổi."""
    want = f"<!-- {path} -->" if prefix else f"# {path}"
    nxt = idx + 1
    if nxt < len(lines) and RE_PATH.match(lines[nxt].strip()):
        if lines[nxt] == want:
            return False
        lines[nxt] = want
        return True
    lines.insert(nxt, want)
    return True


def _stamp_text(text, old, today, path=None):
    """Trả (text mới, mô tả) hoặc (None, None) nếu không cần đổi."""
    lines = text.split("\n")
    idx = next((i for i, l in enumerate(lines[:8]) if RE_LINE.match(l.strip())), None)
    if idx is None:
        # chưa có dòng version → thêm 1.0.0 (sau shebang / coding nếu có)
        at = 0
        while at < len(lines[:2]) and (lines[at].startswith("#!") or "coding" in lines[at][:20]):
            at += 1
        lines.insert(at, f"# version: 1.0.0 | {today} | tự gán lần đầu")
        if path:
            _ensure_path(lines, at, path, False)
        return "\n".join(lines), "1.0.0 (mới)"
    m = RE_LINE.match(lines[idx].strip())
    ver, date, note = m.group(1), m.group(2) or "", (m.group(3) or "").strip()
    new_ver = ver
    if old and old["version"] == ver:
        a, b, c = ver.split(".")
        new_ver = f"{a}.{b}.{int(c) + 1}"
    parts = note.split(SEP)
    if new_ver != ver:                # tự tăng số: dòng cũ trở thành 'trước đó' (rồi bị cắt theo KEEP_ENTRIES)
        note = SEP.join(["sửa nội dung (tự gán)", f"{ver} | {date or today} | {parts[0] or '—'}"] + parts[1:])
    trimmed = trim_note(note)
    prefix = lines[idx].lstrip()[:4] == "<!--"
    path_changed = _ensure_path(lines, idx, path, prefix) if path else False
    if new_ver == ver and date == today and trimmed == note and not path_changed:
        return None, None
    note = trimmed
    body = f"version: {new_ver} | {today}" + (f" | {note}" if note else "")
    lines[idx] = f"<!-- {body} -->" if prefix else f"# {body}"
    return "\n".join(lines), new_ver


def cmd_stamp(before, sha):
    """Tự gán version + ngày cho file hệ thống vừa sửa trong lần push (A..B)."""
    zero = "0" * 40
    ok_before = bool(before) and before != zero and bool(git("cat-file", "-t", before).strip())
    names = (git("diff", "--name-only", "--diff-filter=AM", before, sha) if ok_before
             else git("diff-tree", "--no-commit-id", "--name-only", "-r", "--diff-filter=AM", sha)).split()
    allow_wf = os.environ.get("STAMP_WORKFLOWS") == "1"
    managed, today, done = set(managed_files()), _today(), 0
    for path in names:
        if path not in managed or not path.endswith((".py", ".yml", ".yaml")) or path.endswith("VERSIONS.md"):
            continue
        if path.startswith(".github/workflows/") and not allow_wf:
            print(f"::notice file={path}::Bỏ qua tự gán (workflow cần secret WORKFLOW_PAT).")
            continue
        old = parse(git("show", f"{before}:{path}")) if ok_before else None
        text = read(path)
        new_text, label = _stamp_text(text, old, today, path)
        if new_text is None:
            continue
        with open(path, "w", encoding="utf-8", newline="") as fh:
            fh.write(new_text)
        print(f"🔢 {path}: {label} · {today}")
        done += 1
    print(f"Tự gán version: {done} file.")


def cmd_paths():
    """Điền/sửa dòng '# <đường dẫn thật>' cho mọi file hệ thống đã có dòng version (không đụng số version/ngày)."""
    done = 0
    for path in managed_files():
        if not path.endswith((".py", ".yml", ".yaml")):
            continue
        lines = read(path).split("\n")
        idx = next((i for i, l in enumerate(lines[:8]) if RE_LINE.match(l.strip())), None)
        if idx is None or not _ensure_path(lines, idx, path, False):
            continue
        with open(path, "w", encoding="utf-8", newline="") as fh:
            fh.write("\n".join(lines))
        print(f"📍 {path}")
        done += 1
    print(f"Đã sửa dòng đường dẫn: {done} file.")


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["--check"] and len(args) == 3:
        cmd_check(args[1], args[2])
    elif args[:1] == ["--stamp"] and len(args) == 3:
        cmd_stamp(args[1], args[2])
    elif args == ["--paths"]:
        cmd_paths()
    elif not args:
        cmd_generate()
    elif args == ["--version"]:
        print(__version__)
    else:
        sys.exit("Dùng: versions.py | versions.py --check TRƯỚC SAU | versions.py --stamp TRƯỚC SAU | versions.py --paths | versions.py --version")