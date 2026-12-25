# version: 2.3.0 | 2026-12-25 | thanh Giãn cách: icon giãn cách ở góc trái, nút − và + hai bên thanh trượt (chạm để tăng/giảm từng nấc) | trước đó 2.2.0 | 2026-12-25 | tree.html: tab Đồ thị/Cây, Vừa khung, Thu gọn thành icon; tiêu đề CẤU TRÚC HỆ THỐNG in hoa | trước đó 2.1.0 | 2026-12-25 | thanh Giãn cách thành khung trượt viên thuốc vừa khít chỗ trống còn lại (bỏ chữ, chỉ còn ký hiệu gần/xa hai đầu, phần đã kéo tô màu) | trước đó 2.0.0 | 2026-12-17 | giao diện tree.html thiết kế lại (header thẻ, tab phân đoạn, nút đều, chip chú thích, thẻ thông tin khi chạm, bán kính nút theo nhãn); info.md gọn | trước đó 1.9.1 | 2026-12-17 | thanh Giãn cách xuống dưới hàng nút (ẩn ở tab Cây); tab Cây: Vừa khung → Mở hết; info.md: cây tóm gọn 1 khối (2 cấp) giống tab Cây | trước đó 1.9.0 | 2026-12-17 | đồ thị: thanh Giãn cách + tự co dãn theo số nút + chống chồng nút + nút Vừa khung + nhãn số lượng/loại tệp; info.md & tab Cây: chỉ thư mục kèm số lượng + loại tệp (SHOW_FILE_NAMES=False), gọn hơn | trước đó 1.8.0 | 2026-12-17 | tree.html có 2 chế độ (Đồ thị + Cây thẳng ├── └── chạm mở/đóng, dùng chung trạng thái mở); tệp chính hiện tên, tệp phụ (thư mục >15 tệp, ảnh/.deb/.ipa/.json) chỉ hiện số lượng, áp dụng cả info.md | trước đó 1.7.1 | 2026-12-17 | info.md: 2 cấp đầu gập/mở, bên trong vẽ lại đường kẻ ├── │ └── nối thư mục với tệp | trước đó 1.7.0 | 2026-12-17 | info.md: cây chữ gập/mở bằng <details> lồng nhau, thư mục >20 tệp chỉ liệt kê 20 tên + số lượng (info.md 10MB → vài trăm KB) | trước đó 1.6.1 | 2026-12-17 | info.md trỏ link GitHub Pages tuyệt đối tới tree.html (link tương đối mở ra mã nguồn trên github.com) | trước đó 1.6.0 | 2026-12-17 | tree.html mở dần: chỉ Root + thư mục chính, chạm thư mục để mở nhánh con (tệp là cuối cùng), chạm Root để thu gọn | trước đó 1.5.1 | 2026-12-17 | nhận LOGS_AUTHOR/LOGS_COMMIT_MSG (cho Logs.yaml) | trước đó 1.5.0 | 2026-12-16 | docs/tree.html: đồ thị tương tác (kéo nút, kéo nền, zoom 2 ngón, chạm nút làm nổi nhánh), bỏ tree.svg tĩnh | trước đó 1.3.0 | icon 🌲/🌿/🍃 | 1.2.0 | bỏ docs/.tree_snapshot.json (mốc so sánh lấy từ git HEAD); GIỮ tổng kết theo năm. Bản dùng chung cho repo build + repo kho
# .github/scripts/logs.py
import os
import re
import json
import subprocess
import datetime

try:
    from zoneinfo import ZoneInfo
    HANOI_TZ = ZoneInfo("Asia/Ho_Chi_Minh")
except Exception:
    HANOI_TZ = datetime.timezone(datetime.timedelta(hours=7))  # fallback nếu thiếu tzdata


def now_hanoi():
    return datetime.datetime.now(HANOI_TZ)


# ==========================================
# PHẦN 0: SO SÁNH CÂY THƯ MỤC (dùng chung cho changelog + info.md)
# ==========================================
# Mốc so sánh = commit HEAD (trạng thái đã lưu ở lần chạy trước, vì mỗi lần chạy đều commit
# kết quả). Không cần lưu file snapshot riêng. Thư mục "có thật" = thư mục chứa ít nhất 1 tệp
# (git không lưu thư mục rỗng nên thư mục rỗng không tính).

EXCLUDE_DIRS = {'.git', 'docs', 'node_modules', '.venv', '__pycache__'}
LEGACY_SNAPSHOT = "docs/.tree_snapshot.json"      # file cũ — tự xoá nếu còn sót


def _build_dir_maps(files):
    """files: danh sách đường dẫn tệp (dùng '/'). Trả (dirs, dir_children) theo đúng bộ lọc cũ."""
    dirs = set()
    dir_children = {}
    for f in files:
        parts = f.split("/")
        if len(parts) < 2:
            continue
        folders, name = parts[:-1], parts[-1]
        if any(d in EXCLUDE_DIRS or d.startswith('.') for d in folders):
            continue
        for i in range(1, len(folders) + 1):
            dirs.add("/".join(folders[:i]))
        dir_children.setdefault("/".join(folders), []).append(name)
    return dirs, {k: sorted(v) for k, v in dir_children.items()}


def scan_directory_tree(root="."):
    """Trạng thái HIỆN TẠI trên đĩa: (dirs, dir_children) — chỉ tính thư mục có tệp."""
    files = []
    for current_root, subdirs, names in os.walk(root):
        subdirs[:] = [d for d in subdirs if d not in EXCLUDE_DIRS and not d.startswith('.')]
        rel_root = os.path.relpath(current_root, root)
        rel_root = "" if rel_root == "." else rel_root.replace(os.sep, "/")
        files += [f"{rel_root}/{n}" if rel_root else n for n in names]
    return _build_dir_maps(files)


def load_previous_snapshot():
    """Trạng thái ở commit HEAD (lần chạy trước). Không có git/HEAD → coi như rỗng."""
    out = subprocess.run("git ls-tree -r --name-only -z HEAD", shell=True,
                         capture_output=True, text=True, encoding="utf-8").stdout
    return _build_dir_maps([p for p in out.split("\0") if p])


def diff_directory_changes(old_dirs, old_children, new_dirs, new_children):
    """
    So sánh 2 ảnh chụp cây thư mục, trả về dict:
    {
      "added": [...],       # thư mục mới hoàn toàn
      "removed": [...],     # thư mục bị xoá hoàn toàn
      "renamed": [(old, new)],  # suy luận đổi tên (nội dung file con khớp nhau)
    }
    Một thư mục "added" có thể được tái phân loại thành "renamed" nếu một
    thư mục "removed" có cùng tập file con trực tiếp (basename) — dấu hiệu
    mạnh cho thấy đây là cùng 1 thư mục bị đổi tên/di chuyển.
    """
    added = sorted(new_dirs - old_dirs)
    removed = sorted(old_dirs - new_dirs)

    renamed = []
    matched_added = set()
    matched_removed = set()

    for r in removed:
        r_children = tuple(old_children.get(r, []))
        if not r_children:
            continue
        for a in added:
            if a in matched_added:
                continue
            if tuple(new_children.get(a, [])) == r_children:
                renamed.append((r, a))
                matched_added.add(a)
                matched_removed.add(r)
                break

    added = [a for a in added if a not in matched_added]
    removed = [r for r in removed if r not in matched_removed]

    return {"added": added, "removed": removed, "renamed": renamed}


# ==========================================
# PHẦN 1: SINH CHANGELOG (bảng dọc 2 cột, gọn cho màn hình điện thoại)
# ==========================================

ACTION_LABELS = {
    "A": "✨ Thêm",
    "M": "✏️ Sửa",
    "D": "🗑️ Xoá",
    "R": "🔀 Đổi tên",
    "?": "✨ Thêm",  # untracked file mới = coi như Thêm
}

ACTION_ORDER = ["A", "M", "D", "R", "?"]

MAX_VISIBLE_ROWS = 12  # số file hiện trực tiếp trước khi gói vào <details> để cuộn

# Suy luận "Nguyên nhân" theo phần mở rộng / thư mục bị động tới
CAUSE_RULES = [
    (("repo/apps/",), "Cập nhật danh sách ứng dụng"),
    (("repo/debs/", ".deb"), "Cập nhật gói .deb"),
    (("repo/data/icons/", ".png", ".jpg", ".jpeg", ".svg"), "Cập nhật hình ảnh / icon"),
    (("repo/data/",), "Cập nhật mô tả ứng dụng (depiction)"),
    ((".py",), "Cập nhật logic script tự động hoá"),
    ((".html",), "Sinh lại trang web (views)"),
    ((".json",), "Cập nhật cấu hình"),
    ((".yml", ".yaml"), "Cập nhật workflow CI/CD"),
]


def run(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True).stdout.strip()


def run_raw(cmd):
    """Như run(), nhưng KHÔNG strip() toàn chuỗi — chỉ bỏ newline cuối.
    Bắt buộc dùng cho `git status --porcelain`, vì status code có thể là
    khoảng trắng (" D", " M"...) và .strip() sẽ ăn mất nó ở dòng đầu tiên."""
    out = subprocess.run(cmd, shell=True, capture_output=True, text=True).stdout
    return out.rstrip("\n")


def collect_working_tree_changes():
    """
    Lấy toàn bộ thay đổi hiện có ở working tree (staged + unstaged + untracked),
    bất kể đã commit hay chưa. Đây là trạng thái thật của lần chạy workflow này,
    vì logs.py chạy trước bước commit.
    """
    raw = run_raw("git status --porcelain -- . ':!docs' ':!.github'")
    if not raw:
        return {}

    grouped = {}
    for line in raw.splitlines():
        if not line:
            continue
        status = line[:2]
        path = line[3:]

        if path.startswith('"') and path.endswith('"'):
            path = path[1:-1]

        if "D" in status:
            code = "D"
        elif "R" in status:
            code = "R"
            if " -> " in path:
                old, new = path.split(" -> ", 1)
                path = f"{old} → {new}"
        elif status == "??":
            code = "?"
        elif "A" in status:
            code = "A"
        else:
            code = "M"

        grouped.setdefault(code, []).append(path)

    return grouped


def guess_cause(all_paths, trigger_event, commit_msg):
    """
    Suy luận nguyên nhân thay đổi, kết hợp 3 nguồn:
    1. Loại sự kiện kích hoạt workflow (push / release / workflow_dispatch)
    2. Loại file/thư mục bị động tới nhiều nhất
    3. Nội dung commit message (nếu đủ rõ nghĩa, ưu tiên hiển thị kèm)
    """
    trigger_map = {
        "push": "Hệ thống tự động kích hoạt khi có push lên nhánh main",
        "release": "Hệ thống tự động kích hoạt khi có release mới (published/created/edited)",
        "workflow_dispatch": "Được kích hoạt thủ công (workflow_dispatch)",
        "schedule": "Hệ thống tự động chạy theo lịch định kỳ",
    }
    trigger_text = trigger_map.get(trigger_event, "Hệ thống tự động đồng bộ theo workflow CI/CD")

    # Đếm match theo CAUSE_RULES để tìm nguyên nhân kỹ thuật nổi bật nhất
    rule_hits = {}
    for path in all_paths:
        low = path.lower()
        for keys, label in CAUSE_RULES:
            if any(k in low for k in keys):
                rule_hits[label] = rule_hits.get(label, 0) + 1
                break  # mỗi file chỉ tính 1 lý do nổi bật nhất

    if rule_hits:
        top_label = max(rule_hits, key=rule_hits.get)
        technical_text = top_label
    else:
        technical_text = "Cập nhật dữ liệu kho lưu trữ"

    parts = [trigger_text, technical_text]
    if commit_msg and commit_msg != "(không có commit message)":
        parts.append(f"Commit: {commit_msg}")

    return " · ".join(parts)


# --- Cấu hình các step CI cần theo dõi trạng thái ---
# Mỗi step: (tên hiển thị, tên biến môi trường trạng thái, tên biến môi trường thời gian [tùy chọn])
CI_STEPS = [
    ("Core Engine", "MAIN_STATUS", "MAIN_DURATION"),
    ("Generate Views", "VIEWS_STATUS", "VIEWS_DURATION"),
    ("Validate Repo", "VALIDATE_STATUS", "VALIDATE_DURATION"),
    ("Deploy Pages", "DEPLOY_STATUS", "DEPLOY_DURATION"),
]


def build_ci_status_table():
    """
    Bảng trạng thái từng step CI, chỉ hiện những step có biến môi trường
    được workflow YAML truyền vào (step không tồn tại trong lần chạy này
    thì không hiện dòng, tránh gây hiểu lầm là 'đã chạy nhưng thành công').
    """
    rows = []
    any_failed = False

    for label, status_var, duration_var in CI_STEPS:
        status_val = os.environ.get(status_var)
        if status_val is None:
            continue  # step này không tồn tại / không báo cáo trong lần chạy

        if status_val == "success":
            icon = "✅"
        elif status_val in ("skipped", "cancelled"):
            icon = "⏭️"
        else:
            icon = "❌"
            any_failed = True

        duration_val = os.environ.get(duration_var, "") if duration_var else ""
        duration_text = f" · {duration_val}" if duration_val else ""

        rows.append(f"{icon} {label}: `{status_val}`{duration_text}")

    return rows, any_failed


def build_change_stats(grouped, dir_diff):
    """
    Thống kê số liệu thay đổi: số file theo từng loại hành động + số thư
    mục thêm/xoá/đổi tên phát hiện được bằng cách so cây thư mục với commit HEAD.
    """
    stats = []
    file_total = sum(len(v) for v in grouped.values())

    # Gộp theo label (A và ? đều là "Thêm") để khớp với cách hiển thị ở
    # change_blocks, tránh thống kê 2 dòng "Thêm" tách rời nhau
    label_counts = {}
    for code in ACTION_ORDER:
        if code in grouped:
            label = ACTION_LABELS[code]
            label_counts[label] = label_counts.get(label, 0) + len(grouped[code])

    file_parts = [f"{label} {count}" for label, count in label_counts.items()]
    if file_parts:
        stats.append(f"📄 File ({file_total}): " + ", ".join(file_parts))

    dir_added = len(dir_diff["added"])
    dir_removed = len(dir_diff["removed"])
    dir_renamed = len(dir_diff["renamed"])
    dir_total = dir_added + dir_removed + dir_renamed

    if dir_total:
        dir_parts = []
        if dir_added:
            dir_parts.append(f"✨ Thêm {dir_added}")
        if dir_removed:
            dir_parts.append(f"🗑️ Xoá {dir_removed}")
        if dir_renamed:
            dir_parts.append(f"🔀 Đổi tên {dir_renamed}")
        stats.append(f"📂 Thư mục ({dir_total}): " + ", ".join(dir_parts))

    return stats


def build_result_cell(grouped, dir_diff):
    """
    Cột "Kết quả": kết hợp bảng trạng thái từng step CI + thống kê số liệu
    thay đổi (file/thư mục). Không tự suy đoán tích cực/tiêu cực về mặt nội
    dung — chỉ phản ánh trạng thái kỹ thuật lấy từ biến môi trường và dữ
    liệu diff thực tế.
    """
    ci_rows, any_failed = build_ci_status_table()
    stats_rows = build_change_stats(grouped, dir_diff)

    parts = []

    if ci_rows:
        parts.append("<br>".join(ci_rows))
    else:
        # Không có biến môi trường nào được truyền vào -> không rõ trạng thái step
        parts.append("✅ Hoàn tất" if not any_failed else "⚠️ Có lỗi")

    if stats_rows:
        parts.append("<br>".join(stats_rows))

    return "<br><br>".join(parts)


def build_directory_change_blocks(dir_diff):
    """
    Sinh các dòng mô tả thay đổi thư mục (thêm/xoá/đổi tên) để chèn vào
    cùng ô '🛠️ Các thay đổi' bên cạnh các dòng thay đổi file.
    """
    blocks = []

    if dir_diff["added"]:
        items = "<br>".join(f"`{d}/`" for d in dir_diff["added"])
        label = f"✨ Thêm thư mục ({len(dir_diff['added'])})"
        if len(dir_diff["added"]) > MAX_VISIBLE_ROWS:
            blocks.append(f"<details><summary>{label}</summary><br>{items}</details>")
        else:
            blocks.append(f"{label}<br>{items}")

    if dir_diff["removed"]:
        items = "<br>".join(f"`{d}/`" for d in dir_diff["removed"])
        label = f"🗑️ Xoá thư mục ({len(dir_diff['removed'])})"
        if len(dir_diff["removed"]) > MAX_VISIBLE_ROWS:
            blocks.append(f"<details><summary>{label}</summary><br>{items}</details>")
        else:
            blocks.append(f"{label}<br>{items}")

    if dir_diff["renamed"]:
        items = "<br>".join(f"`{old}/` → `{new}/`" for old, new in dir_diff["renamed"])
        label = f"🔀 Đổi tên thư mục ({len(dir_diff['renamed'])})"
        blocks.append(f"{label}<br>{items}")

    return blocks


def build_changelog_entry(dir_diff):
    """Xây 1 block changelog (bảng dọc 2 cột, gọn cho điện thoại) cho lần chạy hiện tại."""
    grouped = collect_working_tree_changes()

    has_dir_changes = dir_diff["added"] or dir_diff["removed"] or dir_diff["renamed"]
    if not grouped and not has_dir_changes:
        return None

    # LOGS_AUTHOR / LOGS_COMMIT_MSG: Logs.yaml (repo build) lùi HEAD một commit nên truyền sẵn thông tin commit vừa push
    author = os.environ.get("LOGS_AUTHOR") or run("git log -1 --pretty=format:'%an'") or "GitHub Action"
    msg = (os.environ.get("LOGS_COMMIT_MSG") or run("git log -1 --pretty=format:'%s'")).replace("\n", " ").strip() or "(không có commit message)"
    if len(msg) > 70:
        msg = msg[:67] + "..."

    time_str = now_hanoi().strftime("%d/%m/%Y %H:%M")

    file_total = sum(len(v) for v in grouped.values())
    dir_total = len(dir_diff["added"]) + len(dir_diff["removed"]) + len(dir_diff["renamed"])
    all_paths = [p for files in grouped.values() for p in files]
    trigger_event = os.environ.get("GITHUB_EVENT_NAME", "")

    lines = []
    lines.append("| Tiêu đề | Nội dung |")
    lines.append("|---|---|")
    lines.append(f"| ⏱️ Time | {time_str} |")
    lines.append(f"| 👤 Author | {author} |")
    lines.append(f"| 💬 Commit | {msg} |")
    lines.append(f"| 📊 Overview | {file_total} file · {dir_total} thư mục thay đổi |")

    # Các thay đổi: gộp tất cả nhóm hành động (file) + thay đổi thư mục vào 1 ô
    # ('A' và '?' đều là "Thêm", nên gộp file của 2 mã này lại để không hiện
    # 2 dòng "✨ Thêm" tách rời nhau)
    merged_groups = {}
    for code, files in grouped.items():
        label = ACTION_LABELS[code]
        merged_groups.setdefault(label, []).extend(files)

    change_blocks = []
    for code in ACTION_ORDER:
        label = ACTION_LABELS[code]
        if label not in merged_groups:
            continue
        files = merged_groups.pop(label)  # pop để không xử lý lại nếu trùng label
        file_list_html = "<br>".join(f"`{f}`" for f in files)

        if len(files) > MAX_VISIBLE_ROWS:
            block = (
                f"<details><summary>{label} ({len(files)})</summary><br>{file_list_html}</details>"
            )
        else:
            block = f"{label} ({len(files)})<br>{file_list_html}"
        change_blocks.append(block)

    change_blocks.extend(build_directory_change_blocks(dir_diff))

    if change_blocks:
        lines.append(f"| 🛠️ Các thay đổi | {'<br>'.join(change_blocks)} |")
    else:
        lines.append("| 🛠️ Các thay đổi | (không có) |")

    lines.append(f"| ❓ Nguyên nhân | {guess_cause(all_paths, trigger_event, msg)} |")
    lines.append(f"| 🎯 Kết quả | {build_result_cell(grouped, dir_diff)} |")

    return "\n".join(lines)


ENTRIES_MARK = "<!-- CHANGELOG_ENTRIES -->"
SUMMARY_MARK = "<!-- YEAR_SUMMARIES -->"
CHANGELOG_HEADER = (
    "# 🏛 Core System Changelog\n\n"
    "> *Ghi nhận thay đổi tự động. Mới nhất ở trên cùng. Mỗi sang năm mới, nhật ký được làm mới và "
    "tóm tắt năm cũ ở mục cuối trang.*\n\n"
)
SUMMARY_TITLE = "## 📚 Tổng kết các năm trước"
SUMMARY_COLS = "| Năm | Số lượt | Tổng thay đổi | File (thêm · sửa · xoá) | Nguyên nhân chính | Từ – đến |\n|---|---|---|---|---|---|"
_TIME_RE = re.compile(r"⏱️ Time \| (\d{2})/(\d{2})/(\d{4})")
_OVERVIEW_RE = re.compile(r"Overview \| (\d+) file · (\d+) thư mục")
_CAUSE_RE = re.compile(r"Nguyên nhân \| ([^|\n]+) \|")
_ACTION_RE = {
    "add": re.compile(r"✨ Thêm \((\d+)\)"),
    "mod": re.compile(r"✏️ Sửa \((\d+)\)"),
    "del": re.compile(r"🗑️ Xoá \((\d+)\)"),
}


def _split_changelog(content):
    """Tách file thành (đầu, danh sách block lượt chạy, các dòng tổng kết năm cũ)."""
    head, _, rest = content.partition(ENTRIES_MARK)
    entries_part, _, sums_part = rest.partition(SUMMARY_MARK)
    blocks = [b.strip("\n") for b in entries_part.split("\n---\n") if "| Tiêu đề |" in b]
    rows = {}
    for line in sums_part.splitlines():
        m = re.match(r"^\|\s*(\d{4})\s*\|", line)
        if m:
            rows[int(m.group(1))] = line.rstrip()
    return head, blocks, rows


def _block_year(block):
    m = _TIME_RE.search(block)
    return int(m.group(3)) if m else None


def summarize_year(year, blocks):
    """1 dòng tổng kết ngắn cho 1 năm từ các block của năm đó."""
    files = dirs = add = mod = dele = 0
    causes = {}
    dates = []
    for b in blocks:
        m = _OVERVIEW_RE.search(b)
        if m:
            files += int(m.group(1)); dirs += int(m.group(2))
        add += sum(int(x) for x in _ACTION_RE["add"].findall(b))
        mod += sum(int(x) for x in _ACTION_RE["mod"].findall(b))
        dele += sum(int(x) for x in _ACTION_RE["del"].findall(b))
        c = _CAUSE_RE.search(b)
        if c:
            k = c.group(1).strip(); causes[k] = causes.get(k, 0) + 1
        t = _TIME_RE.search(b)
        if t:
            dates.append((t.group(2), t.group(1)))   # (tháng, ngày) để sắp xếp
    top = ", ".join(f"{k} ({v})" for k, v in sorted(causes.items(), key=lambda x: -x[1])[:3]) or "—"
    span = f"{min(dates)[1]}/{min(dates)[0]} – {max(dates)[1]}/{max(dates)[0]}" if dates else "—"
    return (f"| {year} | {len(blocks)} | {files} file · {dirs} thư mục | ✨ {add} · ✏️ {mod} · 🗑️ {dele} | {top} | {span} |")


def write_changelog(entry):
    """
    docs/CHANGELOG.md: chỉ giữ các lượt của NĂM HIỆN TẠI (mới nhất ở trên). Sang năm mới → tự tóm tắt năm cũ thành 1 dòng
    ở mục "Tổng kết các năm trước" (cuối trang) rồi bỏ chi tiết năm cũ. Chi tiết cũ vẫn xem được trong lịch sử git.
    Không phụ thuộc marker năm: năm của từng lượt đọc từ ô "⏱️ Time" nên file cũ/bị sửa tay vẫn xử lý đúng.
    """
    path = "docs/CHANGELOG.md"
    year_now = now_hanoi().year
    content = ""
    if os.path.exists(path):
        with open(path, "r", encoding="utf-8") as f:
            content = f.read()
    if ENTRIES_MARK not in content:
        content = CHANGELOG_HEADER + ENTRIES_MARK + "\n"   # thiếu marker → dựng lại khung chuẩn

    _, blocks, rows = _split_changelog(content)
    if entry:
        blocks.insert(0, entry.strip("\n"))

    # Gom theo năm; năm < năm nay → tóm tắt (không ghi đè dòng tổng kết đã có của năm đó)
    keep, old_by_year = [], {}
    for b in blocks:
        y = _block_year(b) or year_now
        if y < year_now:
            old_by_year.setdefault(y, []).append(b)
        else:
            keep.append(b)
    for y, bs in old_by_year.items():
        rows.setdefault(y, summarize_year(y, bs))

    out = CHANGELOG_HEADER + ENTRIES_MARK + "\n\n"
    out += "".join(b + "\n\n---\n\n" for b in keep)
    out += SUMMARY_MARK + "\n"
    if rows:
        out += f"{SUMMARY_TITLE}\n\n{SUMMARY_COLS}\n" + "\n".join(rows[y] for y in sorted(rows, reverse=True)) + "\n"
    with open(path, "w", encoding="utf-8") as f:
        f.write(out)


def generate_changelog(dir_diff):
    entry = build_changelog_entry(dir_diff)
    write_changelog(entry)


# ==========================================
# PHẦN 2: SINH CÂY THƯ MỤC
# ==========================================

SUMMARY_EXTENSIONS = {
    '.png': '🖼️ Ảnh PNG',
    '.jpg': '📸 Ảnh JPG',
    '.jpeg': '📸 Ảnh JPEG',
    '.svg': '🎨 Graphics SVG',
    '.deb': '📦 Package .deb',
    '.ipa': '📱 Apps iOS .ipa',
    '.json': '⚙️ Config .json'
}


# Hình cây: 🌲 gốc → 🌿 cành (thư mục) → 🍃 lá (tệp). Muốn đổi biểu tượng chỉ sửa 3 dòng dưới.
ICON_ROOT, ICON_DIR, ICON_FILE = "🌲", "🌿", "🍃"


MAX_FILES_SHOWN = 15     # chỉ dùng khi SHOW_FILE_NAMES=True: thư mục nhiều hơn chừng này tệp thì không liệt kê tên
SHOW_FILE_NAMES = False  # False = chỉ hiện SỐ LƯỢNG + LOẠI tệp của mỗi thư mục (gọn); True = liệt kê thêm tên tệp ở thư mục ít tệp
INFO_MAX_DEPTH = 2       # cây tóm gọn trong info.md: chỉ chừng này cấp thư mục, sâu hơn ghi [N thư mục] (mở từng nhánh trong tree.html)


def _scan_entries(dir_path):
    """(thư mục con, tên tệp, {đuôi: số lượng}) — đã bỏ EXCLUDE_DIRS, sắp A-Z."""
    try:
        entries = sorted(os.listdir(dir_path), key=str.lower)
    except OSError:
        return [], [], {}
    dirs, files, exts = [], [], {}
    for e in entries:
        if e in EXCLUDE_DIRS:
            continue
        if os.path.isdir(os.path.join(dir_path, e)):
            dirs.append(e)
            continue
        files.append(e)
        ext = os.path.splitext(e.lower())[1] or "không đuôi"
        exts[ext] = exts.get(ext, 0) + 1
    return dirs, files, exts


def _ext_text(exts, top=4):
    """'18 tệp (.py 12, .yaml 6)' — số lượng + loại tệp, loại nhiều nhất trước."""
    total = sum(exts.values())
    if not total:
        return ""
    items = sorted(exts.items(), key=lambda kv: (-kv[1], kv[0]))
    txt = ", ".join(f"{e} {n}" for e, n in items[:top]) + (", …" if len(items) > top else "")
    return f"{total} tệp ({txt})"


def _ext_short(exts, top=3):
    """'18 tệp · .py .yaml +1' — gọn, dùng cho dòng cây (số lượng từng loại xem ở khung chi tiết của tree.html)."""
    total = sum(exts.values())
    if not total:
        return ""
    items = sorted(exts.items(), key=lambda kv: (-kv[1], kv[0]))
    return f"{total} tệp · " + " ".join(e for e, _ in items[:top]) + (f" +{len(items) - top}" if len(items) > top else "")


def _split_files(files, exts):
    """(tên tệp được liệt kê, chuỗi số lượng+loại). Mặc định không liệt kê tên (SHOW_FILE_NAMES=False)."""
    names = list(files) if SHOW_FILE_NAMES and len(files) <= MAX_FILES_SHOWN else []
    return names, _ext_text(exts)


def _dir_label(name, exts):
    text = _ext_short(exts)
    return f"📁 {name}/" + (f"  {text}" if text else "")


def _tree_lines(dir_path, prefix="", depth=1):
    """Cây có đường kẻ ├── │ └── cho nhánh dir_path: mỗi thư mục kèm số lượng + loại tệp của chính nó."""
    dirs, files, exts = _scan_entries(dir_path)
    names, _ = _split_files(files, exts)
    items = [(d, True) for d in dirs] + [(n, False) for n in names]
    out = []
    for i, (name, is_dir) in enumerate(items):
        last = i == len(items) - 1
        conn, cont = ("└── ", "    ") if last else ("├── ", "│   ")
        if not is_dir:
            out.append(f"{prefix}{conn}{ICON_FILE} {name}")
            continue
        sub = os.path.join(dir_path, name)
        sd, _sf, sx = _scan_entries(sub)
        if depth >= INFO_MAX_DEPTH:
            out.append(f"{prefix}{conn}{_dir_label(name, sx)}" + (f"  ▸{len(sd)}" if sd else ""))
        else:
            out.append(f"{prefix}{conn}{_dir_label(name, sx)}")
            out += _tree_lines(sub, prefix + cont, depth + 1)
    return out


def _code(lines):
    return "```text\n" + "\n".join(lines) + "\n```"


def generate_summary_tree():
    """Cây tóm gọn cho info.md (giống tab "Cây" của tree.html lúc mới mở): một khối, chỉ thư mục + số lượng/loại tệp."""
    _d, _f, exts = _scan_entries(".")
    text = _ext_short(exts)
    return _code([f"{ICON_ROOT} Root/" + (f"  {text}" if text else "")] + _tree_lines("."))


# ==========================================
# ĐỒ THỊ TƯƠNG TÁC docs/tree.html (kéo nút, kéo nền, zoom 2 ngón, chạm nút để làm nổi nhánh)
# ==========================================
GRAPH_MAX_DEPTH = 8          # số cấp thư mục tối đa thành nút (sâu hơn thì tệp gộp vào nút cuối); đồ thị mở dần theo chạm
GRAPH_RADII = [0, 105, 190, 262]
GRAPH_GROUPS = [             # (nhóm, màu, các đuôi tệp)
    ("code", "#4f9a3a", {".py", ".yaml", ".yml", ".sh", ".js", ".html", ".css", ".x", ".xm", ".m", ".h"}),
    ("ipa", "#3b82c4", {".ipa", ".cyan"}),
    ("deb", "#d99a1f", {".deb", ".dylib", ".zip"}),
    ("md", "#c4553b", {".md"}),
    ("data", "#8e8e8e", {".json", ".txt", ".plist", ".csv"}),
]
GRAPH_OTHER = ("khác", "#9b6bd1")


def _graph_group(name):
    ext = os.path.splitext(name.lower())[1]
    for g, color, exts in GRAPH_GROUPS:
        if ext in exts:
            return g, color
    return GRAPH_OTHER


def _graph_scan(path, depth):
    """Trả về nút {name, dirs, groups{g:[color,count]}}; quá cấp thì gộp tệp của cả nhánh vào nút cuối."""
    node = {"name": os.path.basename(os.path.abspath(path)) if depth else "Root",
            "dirs": [], "groups": {}, "gext": {}, "exts": {}, "files": []}
    try:
        entries = sorted(os.listdir(path))
    except OSError:
        return node
    for e in entries:
        if e in EXCLUDE_DIRS:
            continue
        full = os.path.join(path, e)
        if os.path.isdir(full):
            if depth < GRAPH_MAX_DEPTH:
                node["dirs"].append(_graph_scan(full, depth + 1))
            else:
                sub = _graph_scan(full, depth + 1)
                _graph_merge(node, sub)
        else:
            g, color = _graph_group(e)
            node["groups"].setdefault(g, [color, 0])[1] += 1
            ext = os.path.splitext(e.lower())[1] or "không đuôi"
            node["exts"][ext] = node["exts"].get(ext, 0) + 1
            node["gext"].setdefault(g, {})[ext] = node["gext"].setdefault(g, {}).get(ext, 0) + 1
            if SHOW_FILE_NAMES:
                node["files"].append(e)
    return node


def _graph_merge(node, sub):
    for g, (color, n) in sub["groups"].items():
        node["groups"].setdefault(g, [color, 0])[1] += n
    for g, ex in sub["gext"].items():
        for e, n in ex.items():
            node["gext"].setdefault(g, {})[e] = node["gext"].setdefault(g, {}).get(e, 0) + n
    for e, n in sub["exts"].items():
        node["exts"][e] = node["exts"].get(e, 0) + n
    for d in sub["dirs"]:
        _graph_merge(node, d)


def _graph_flatten(node, parent, path, depth, nodes):
    """Làm phẳng cây thành danh sách nút (thư mục + chấm tệp) cho trang HTML."""
    i = len(nodes)
    full = (path + "/" + node["name"]) if depth else "Root"
    names, text = _split_files(sorted(node["files"], key=str.lower), node["exts"])
    nodes.append({"id": i, "p": parent, "k": "dir", "name": node["name"], "path": full, "d": depth,
                  "nd": len(node["dirs"]), "nf": sum(node["exts"].values()),
                  "fl": names, "fs": text, "ft": _ext_short(node["exts"]),
                  "ex": sorted(node["exts"].items(), key=lambda kv: (-kv[1], kv[0]))[:8]})
    total = sum(n for _, n in node["groups"].values())
    for g, (color, n) in sorted(node["groups"].items(), key=lambda kv: -kv[1][1])[:6]:
        gx = sorted(node["gext"].get(g, {}).items(), key=lambda kv: (-kv[1], kv[0]))
        nodes.append({"id": len(nodes), "p": i, "k": "leaf", "name": str(n), "g": g, "c": color, "n": n, "path": full,
                      "xt": " ".join(e for e, _ in gx[:3]) + (" …" if len(gx) > 3 else "")})
    for d in node["dirs"]:
        total += _graph_flatten(d, i, full if depth else "", depth + 1, nodes)
    nodes[i]["total"] = total
    return total


GRAPH_HTML = r"""<!DOCTYPE html>
<html lang="vi"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover">
<meta name="theme-color" content="#0f1115">
<title>CẤU TRÚC HỆ THỐNG</title>
<style>
:root{--bg:#0f1115;--sf:#181b22;--sf2:#20242d;--bd:#2a2f3a;--ac:#4c8dff;--tx:#e6e8ee;--mu:#8b93a1;--hh:150px}
*{box-sizing:border-box}
html,body{margin:0;height:100%;background:var(--bg);color:var(--tx);font:14px/1.4 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;overflow:hidden;-webkit-text-size-adjust:100%}
svg{width:100%;height:100%;touch-action:none;display:block;user-select:none;-webkit-user-select:none}
text{pointer-events:none}
button{font:inherit;color:var(--tx);background:var(--sf2);border:1px solid var(--bd);border-radius:10px;height:34px;padding:0 12px;white-space:nowrap;cursor:pointer}
button:active{background:var(--bd)}
#bar{position:fixed;top:0;left:0;right:0;z-index:5;padding:calc(10px + env(safe-area-inset-top)) 14px 10px;background:rgba(15,17,21,.94);border-bottom:1px solid var(--bd);display:flex;flex-direction:column;gap:10px}
.r1,.r2{display:flex;align-items:center;justify-content:space-between;gap:10px}
.ttl{min-width:0}.ttl b{display:block;font-size:16px;font-weight:650;letter-spacing:.1px}.ttl span{display:block;font-size:12px;color:var(--mu);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.seg{display:flex;background:var(--sf);border:1px solid var(--bd);border-radius:11px;padding:3px;flex:none}
.seg button{border:0;background:transparent;height:30px;border-radius:8px;color:var(--mu);font-weight:600}
.seg button.on{background:var(--ac);color:#fff}
.seg button{width:42px;padding:0;display:flex;align-items:center;justify-content:center}
button.ic{width:42px;padding:0;display:flex;align-items:center;justify-content:center}
button svg{width:19px;height:19px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.seg button svg circle{fill:currentColor;stroke:none}
.acts{display:flex;gap:8px;flex:none}
#spw{flex:1;min-width:0;height:34px;display:flex;align-items:center;gap:10px;padding:0 12px;background:var(--sf2);border:1px solid var(--bd);border-radius:10px;color:var(--mu)}
#spw svg{flex:none;width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
#spw .st{flex:none;width:26px;height:26px;padding:0;border:0;background:transparent;border-radius:50%;color:var(--tx);font-size:20px;line-height:1;display:flex;align-items:center;justify-content:center}
#spw .st:active{background:var(--bd)}
#sp{flex:1;min-width:0;height:22px;margin:0;background:transparent;-webkit-appearance:none;appearance:none;--p:30%}
#sp::-webkit-slider-runnable-track{height:4px;border-radius:2px;background:linear-gradient(to right,var(--ac) var(--p),var(--bd) var(--p))}
#sp::-moz-range-track{height:4px;border-radius:2px;background:var(--bd)}#sp::-moz-range-progress{height:4px;border-radius:2px;background:var(--ac)}
#sp::-webkit-slider-thumb{-webkit-appearance:none;width:20px;height:20px;margin-top:-8px;border-radius:50%;background:#fff;border:0;box-shadow:0 1px 4px rgba(0,0,0,.5)}
#sp::-moz-range-thumb{width:20px;height:20px;border-radius:50%;background:#fff;border:0;box-shadow:0 1px 4px rgba(0,0,0,.5)}
#leg{display:flex;gap:6px;overflow-x:auto;scrollbar-width:none}#leg::-webkit-scrollbar{display:none}
#leg span{flex:none;display:flex;align-items:center;gap:6px;font-size:12px;color:var(--mu);background:var(--sf);border:1px solid var(--bd);border-radius:999px;padding:3px 10px}
#leg i{width:8px;height:8px;border-radius:50%}
#hint{position:fixed;left:0;right:0;bottom:calc(10px + env(safe-area-inset-bottom));text-align:center;font-size:12px;color:var(--mu);pointer-events:none}
#info{position:fixed;left:12px;right:12px;bottom:calc(12px + env(safe-area-inset-bottom));z-index:6;background:var(--sf);border:1px solid var(--bd);border-radius:16px;padding:14px 16px;display:none;box-shadow:0 8px 28px rgba(0,0,0,.45)}
#info .p{font-weight:650;font-size:15px;word-break:break-all;padding-right:28px}#info .m{color:var(--mu);font-size:13px;margin-top:3px}
#info .c{display:flex;flex-wrap:wrap;gap:6px;margin-top:10px}#info .c span{background:var(--sf2);border:1px solid var(--bd);border-radius:999px;padding:2px 10px;font-size:12px}
#info .x{position:absolute;top:8px;right:8px;width:30px;height:30px;padding:0;border:0;background:transparent;color:var(--mu);font-size:16px}
#tree{position:fixed;inset:0;z-index:1;overflow:auto;padding:calc(var(--hh) + 10px) 12px 40px;display:none;-webkit-overflow-scrolling:touch;font:12.5px/1 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace}
#tree .r{white-space:pre;height:30px;display:flex;align-items:center;border-radius:8px;width:max-content;min-width:100%}
#tree .r.d{cursor:pointer}#tree .r.d:active{background:var(--sf2)}
#tree .pf{color:#4a5160}#tree .nm{color:var(--tx)}#tree .d .nm{color:#8db6ff;font-weight:600}#tree .st{color:var(--mu);margin-left:8px;font-size:11.5px}
#ts{position:fixed;right:12px;top:calc(var(--hh) + 6px);font-size:10px;color:#566;z-index:2;pointer-events:none}
</style></head><body>
<svg id="s"><g id="v"><g id="L"></g><g id="N"></g></g></svg>
<div id="tree"></div>
<div id="bar">
 <div class="r1"><div class="ttl"><b>CẤU TRÚC HỆ THỐNG</b><span>__SUB__</span></div>
  <div class="seg"><button id="tg" class="on" title="Đồ thị" aria-label="Đồ thị"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="5" r="2.4"/><circle cx="5" cy="19" r="2.4"/><circle cx="19" cy="19" r="2.4"/><path d="M12 7.4v4.2M12 11.6 6 17M12 11.6 18 17"/></svg></button><button id="tt" title="Cây" aria-label="Cây"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 5h16M8 12h12M12 19h8M4 5v7h4M8 12v7h4"/></svg></button></div></div>
 <div class="r2"><div class="acts"><button id="fit" class="ic" title="Vừa khung" aria-label="Vừa khung"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg></button><button id="re" class="ic" title="Thu gọn" aria-label="Thu gọn"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5"/></svg></button></div>
  <div id="spw" title="Giãn cách"><svg class="gi" viewBox="0 0 24 24" aria-hidden="true"><path d="M3 12h18M7 8l-4 4 4 4M17 8l4 4-4 4"/></svg><button class="st" id="spm" aria-label="Giảm giãn cách">−</button><input id="sp" type="range" min="50" max="260" value="100" aria-label="Giãn cách"><button class="st" id="spp" aria-label="Tăng giãn cách">+</button></div></div>
 <div id="leg">__LEGEND__</div>
</div>
<div id="hint">Chạm thư mục để mở/đóng · Root để thu gọn · __TIME__</div>
<div id="info"><button class="x" id="ix">✕</button><div id="ib"></div></div>
<script>
const D=__DATA__,NS="http://www.w3.org/2000/svg",svg=document.getElementById("s"),V=document.getElementById("v"),
LG=document.getElementById("L"),NG=document.getElementById("N"),info=document.getElementById("info"),ib=document.getElementById("ib"),
bar=document.getElementById("bar"),hint=document.getElementById("hint");
let W=innerWidth,H=innerHeight,tx=W/2,ty=H/2+60,k=Math.min(1,W/520),alpha=1,open=new Set([0]),act=[],sp=1,fitT=0,mode="graph";
function setHH(){document.documentElement.style.setProperty("--hh",bar.offsetHeight+"px")}
const nodes=D.map(n=>{const lab=n.k==="dir"?(n.name.length>11?n.name.slice(0,10)+"…":n.name):"",
 r=n.k==="leaf"?7:(n.id===0?30:Math.max(24,Math.min(40,lab.length*3.4+14)));
 return Object.assign(n,{x:0,y:0,vx:0,vy:0,vis:false,lab:lab,r:r,cr:n.k==="leaf"?24:r+9})});
const kids=nodes.map(()=>[]);nodes.forEach(n=>{if(n.p!==null&&n.p!==undefined)kids[n.p].push(n.id)});
function mk(t,a){const e=document.createElementNS(NS,t);for(const q in a)e.setAttribute(q,a[q]);return e}
nodes.forEach(n=>{if(n.p===null||n.p===undefined)return;n.line=mk("line",{stroke:n.k==="leaf"?n.c:"#4c8dff","stroke-opacity":n.k==="leaf"?.45:.38,"stroke-width":1.4});LG.appendChild(n.line)});
nodes.forEach((n,i)=>{const g=mk("g",{"data-i":i});
 if(n.k==="leaf"){g.appendChild(mk("circle",{r:n.r,fill:n.c}));const t=mk("text",{y:-12,"text-anchor":"middle","font-size":10,fill:"#aab1bf"});t.textContent=n.name+" "+n.xt;g.appendChild(t)}
 else{const root=n.id===0;n.ring=mk("circle",{r:n.r,fill:root?"#4c8dff":"#181b22",stroke:"#4c8dff","stroke-width":root?0:1.6});g.appendChild(n.ring);
  const t=mk("text",{y:4,"text-anchor":"middle","font-size":11,"font-weight":600,fill:root?"#fff":"#9cc0ff"});t.textContent=n.lab;g.appendChild(t);
  n.badge=mk("text",{y:n.r+14,"text-anchor":"middle","font-size":10,fill:"#8b93a1"});g.appendChild(n.badge)}
 g.style.display="none";if(n.line)n.line.style.display="none";n.el=g;NG.appendChild(g)});
function relayout(){
 act=[];
 for(const n of nodes){
  const was=n.vis,pn=n.p===null||n.p===undefined?null:nodes[n.p];
  n.vis=n.id===0||(pn&&pn.vis&&pn.k==="dir"&&open.has(pn.id));
  if(n.vis&&!was){if(pn){const a=Math.random()*6.283;n.x=pn.x+30*Math.cos(a);n.y=pn.y+30*Math.sin(a)}n.vx=n.vy=0}
  n.el.style.display=n.vis?"":"none";if(n.line)n.line.style.display=n.vis?"":"none";
  if(n.vis)act.push(n);
  if(n.k==="dir"){const kc=kids[n.id].length,closed=kc>0&&!open.has(n.id);
   n.ring.setAttribute("stroke-dasharray",closed?"4 3":"");n.badge.textContent=closed?"+"+kc:""}}
 alpha=1;clearTimeout(fitT);fitT=setTimeout(()=>{if(mode==="graph")fitView(true)},900)}
function tick(){
 if(mode!=="graph"){requestAnimationFrame(tick);return}
 const N=act.length,F=sp*Math.min(2.2,1+Math.max(0,N-12)*.03),F2=F*F;
 for(let i=0;i<N;i++){const a=act[i];for(let j=i+1;j<N;j++){const b=act[j];let dx=a.x-b.x,dy=a.y-b.y,d2=dx*dx+dy*dy+.01;
  const lim=90000*F2;if(d2>lim)continue;const f=(a.k==="leaf"||b.k==="leaf"?1100:3600)*F2/d2,d=Math.sqrt(d2);dx=dx/d*f;dy=dy/d*f;a.vx+=dx;a.vy+=dy;b.vx-=dx;b.vy-=dy;
  const md=a.cr+b.cr;if(d<md&&!(a.fixed&&b.fixed)){const push=(md-d)/2/d,px=(a.x-b.x)*push,py=(a.y-b.y)*push;if(!a.fixed){a.x+=px;a.y+=py}if(!b.fixed){b.x-=px;b.y-=py}}}}
 for(const n of act){if(n.p===null||n.p===undefined)continue;const p=nodes[n.p],rest=(n.k==="leaf"?50:110)*F;
  let dx=n.x-p.x,dy=n.y-p.y,d=Math.sqrt(dx*dx+dy*dy)||1,f=(d-rest)*.04;dx=dx/d*f;dy=dy/d*f;n.vx-=dx;n.vy-=dy;p.vx+=dx;p.vy+=dy}
 for(const n of act){n.vx-=n.x*.003;n.vy-=n.y*.003;if(n.fixed){n.vx=n.vy=0;continue}
  n.vx*=.82;n.vy*=.82;n.x+=n.vx*alpha;n.y+=n.vy*alpha}
 nodes[0].x*=.9;nodes[0].y*=.9;
 for(const n of act){n.el.setAttribute("transform","translate("+n.x.toFixed(1)+","+n.y.toFixed(1)+")");
  if(n.line){const p=nodes[n.p];n.line.setAttribute("x1",p.x);n.line.setAttribute("y1",p.y);n.line.setAttribute("x2",n.x);n.line.setAttribute("y2",n.y)}}
 alpha=Math.max(.05,alpha*.985);requestAnimationFrame(tick)}
function fitView(onlyShrink){
 if(!act.length)return;let x0=1e9,y0=1e9,x1=-1e9,y1=-1e9;
 for(const n of act){x0=Math.min(x0,n.x-n.cr);x1=Math.max(x1,n.x+n.cr);y0=Math.min(y0,n.y-n.cr);y1=Math.max(y1,n.y+n.cr)}
 const m=20,top=bar.offsetHeight+14,bot=44,bw=x1-x0,bh=y1-y0,nk=Math.min(2,(W-2*m)/bw,(H-top-bot)/bh);
 if(onlyShrink&&nk>=k)return;k=Math.max(.25,nk);tx=W/2-(x0+x1)/2*k;ty=top+(H-top-bot)/2-(y0+y1)/2*k;view()}
function view(){V.setAttribute("transform","translate("+tx+","+ty+") scale("+k+")")}
function w2(e){const r=svg.getBoundingClientRect();return{x:(e.clientX-r.left-tx)/k,y:(e.clientY-r.top-ty)/k}}
function zoom(f,cx,cy){const nk=Math.min(4,Math.max(.25,k*f));tx=cx-(cx-tx)*nk/k;ty=cy-(cy-ty)*nk/k;k=nk;view()}
const pts=new Map();let drag=null,down=null,moved=0,pd=0;
svg.addEventListener("pointerdown",e=>{svg.setPointerCapture(e.pointerId);pts.set(e.pointerId,{x:e.clientX,y:e.clientY});
 if(pts.size===1){const t=e.target.closest("[data-i]");down=drag=t?nodes[+t.dataset.i]:null;moved=0;alpha=Math.max(alpha,.4)}
 else{drag=null;down=null;moved=99;const v=[...pts.values()];pd=Math.hypot(v[0].x-v[1].x,v[0].y-v[1].y)}});
svg.addEventListener("pointermove",e=>{const o=pts.get(e.pointerId);if(!o)return;const dx=e.clientX-o.x,dy=e.clientY-o.y;o.x=e.clientX;o.y=e.clientY;moved+=Math.abs(dx)+Math.abs(dy);
 if(pts.size===2){const v=[...pts.values()],d=Math.hypot(v[0].x-v[1].x,v[0].y-v[1].y);if(pd)zoom(d/pd,(v[0].x+v[1].x)/2,(v[0].y+v[1].y)/2);pd=d}
 else if(drag){const q=w2(e);drag.x=q.x;drag.y=q.y;drag.fixed=true;alpha=.6}
 else{tx+=dx;ty+=dy;view()}});
function up(e){pts.delete(e.pointerId);if(drag)drag.fixed=false;
 if(pts.size===0){if(moved<8){down?tap(down):pick(null)}drag=down=null;pd=0}}
svg.addEventListener("pointerup",up);svg.addEventListener("pointercancel",up);
svg.addEventListener("wheel",e=>{e.preventDefault();zoom(e.deltaY<0?1.12:.89,e.clientX,e.clientY)},{passive:false});
function closeTree(i){open.delete(i);kids[i].forEach(closeTree)}
function toggle(n){if(n.id===0)open=new Set([0]);else if(kids[n.id].length){if(open.has(n.id))closeTree(n.id);else open.add(n.id)}relayout()}
function tap(n){if(n.k==="dir")toggle(n);pick(n)}
function chip(t){return "<span>"+t.replace(/&/g,"&amp;").replace(/</g,"&lt;")+"</span>"}
function pick(n){
 if(!n){info.style.display="none";hint.style.visibility="visible";return}
 let h;
 if(n.k==="leaf")h='<div class="p">'+n.path+'</div><div class="m">Nhóm '+n.g+' · '+n.n+' tệp</div><div class="c">'+n.xt.split(" ").filter(Boolean).map(chip).join("")+'</div>';
 else h='<div class="p">'+n.path+'</div><div class="m">'+n.total+' tệp trong nhánh · '+n.nd+' thư mục con · '+n.nf+' tệp trực tiếp</div>'+(n.ex&&n.ex.length?'<div class="c">'+n.ex.map(e=>chip(e[0]+" "+e[1])).join("")+'</div>':"");
 ib.innerHTML=h;info.style.display="block";hint.style.visibility="hidden"}
document.getElementById("ix").onclick=()=>pick(null);
const ICFIT='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>',ICALL='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 7l5 5 5-5M7 13l5 5 5-5"/></svg>';
const treeEl=document.getElementById("tree"),bg=document.getElementById("tg"),bt=document.getElementById("tt"),bf=document.getElementById("fit"),spw=document.getElementById("spw");
function renderTree(){
 const st=treeEl.scrollTop;treeEl.textContent="";
 function row(pf,nm,stt,id,cls){const d=document.createElement("div");d.className="r"+(cls?" "+cls:"");if(id!==null)d.dataset.i=id;
  const a=document.createElement("span");a.className="pf";a.textContent=pf;const b=document.createElement("span");b.className="nm";b.textContent=nm;d.append(a,b);
  if(stt){const c=document.createElement("span");c.className="st";c.textContent=stt;d.appendChild(c)}treeEl.appendChild(d)}
 function walk(n,prefix){
  const ds=kids[n.id].map(i=>nodes[i]).filter(m=>m.k==="dir"),items=ds.map(d=>({d})).concat((n.fl||[]).map(f=>({f})));
  items.forEach((it,i)=>{const last=i===items.length-1,conn=last?"└── ":"├── ",np=prefix+(last?"    ":"│   ");
   if(it.d){const d=it.d,isOpen=open.has(d.id),can=d.nd>0||(d.fl&&d.fl.length);
    row(prefix+conn,(can&&isOpen?"📂 ":"📁 ")+d.name+"/",(d.ft||"")+(can&&!isOpen&&d.nd?"  ▸"+d.nd:""),d.id,"d");
    if(isOpen)walk(d,np)}
   else row(prefix+conn,"🍃 "+it.f,"",null,"f")})}
 row("","🌲 Root/",nodes[0].ft||"",0,"d");walk(nodes[0],"");treeEl.scrollTop=st}
treeEl.addEventListener("click",e=>{const r=e.target.closest("[data-i]");if(!r)return;const n=nodes[+r.dataset.i];toggle(n);renderTree();pick(n)});
bf.onclick=()=>{if(mode==="graph")fitView(false);else{open=new Set(nodes.filter(n=>n.k==="dir").map(n=>n.id));relayout();renderTree()}};
const spEl=document.getElementById("sp"),spFill=()=>spEl.style.setProperty("--p",(spEl.value-spEl.min)/(spEl.max-spEl.min)*100+"%");spFill();
const spStep=d=>{spEl.value=Math.max(+spEl.min,Math.min(+spEl.max,+spEl.value+d));spEl.dispatchEvent(new Event("input"))};document.getElementById("spm").onclick=()=>spStep(-20);document.getElementById("spp").onclick=()=>spStep(20);
document.getElementById("sp").oninput=e=>{spFill();sp=e.target.value/100;alpha=1;clearTimeout(fitT);fitT=setTimeout(()=>fitView(true),900)};
document.getElementById("re").onclick=()=>{open=new Set([0]);nodes.forEach(n=>{n.x=n.y=0});relayout();pick(null);
 if(mode==="tree"){renderTree();treeEl.scrollTop=0}else{tx=W/2;ty=H/2+50;k=Math.min(1,W/520);view()}};
function setMode(m){mode=m;svg.style.display=m==="graph"?"block":"none";treeEl.style.display=m==="tree"?"block":"none";
 bg.classList.toggle("on",m==="graph");bt.classList.toggle("on",m==="tree");pick(null);
 bf.innerHTML=m==="graph"?ICFIT:ICALL;bf.title=bf.ariaLabel=m==="graph"?"Vừa khung":"Mở hết";spw.style.display=m==="graph"?"":"none";setHH();
 hint.style.display=m==="graph"?"":"none";
 if(m==="tree")renderTree()}
bg.onclick=()=>setMode("graph");bt.onclick=()=>setMode("tree");
addEventListener("resize",()=>{W=innerWidth;H=innerHeight;setHH()});
setHH();relayout();view();tick();
</script></body></html>
"""


def generate_graph_html():
    nodes = []
    _graph_flatten(_graph_scan(".", 0), None, "", 0, nodes)
    legend = "".join(f'<span><i style="background:{c}"></i>{g}</span>'
                     for g, c, _ in GRAPH_GROUPS + [(GRAPH_OTHER[0], GRAPH_OTHER[1], None)])
    html = (GRAPH_HTML.replace("__DATA__", json.dumps(nodes, ensure_ascii=False).replace("</", "<\\/"))
            .replace("__LEGEND__", legend)
            .replace("__SUB__", "%d thư mục · %d tệp" % _count_tree())
            .replace("__TIME__", now_hanoi().strftime("%d/%m/%Y %H:%M")))
    with open("docs/tree.html", "w", encoding="utf-8") as f:
        f.write(html)




def build_recent_dir_changes_note(dir_diff):
    """
    Dòng tóm tắt thay đổi thư mục gần nhất, hiển thị ngay trong info.md để
    đối chiếu nhanh với CHANGELOG.md mà không cần mở 2 file riêng.
    """
    if not (dir_diff["added"] or dir_diff["removed"] or dir_diff["renamed"]):
        return ""

    parts = []
    if dir_diff["added"]:
        parts.append(f"✨ +{len(dir_diff['added'])} thư mục mới")
    if dir_diff["removed"]:
        parts.append(f"🗑️ -{len(dir_diff['removed'])} thư mục đã xoá")
    if dir_diff["renamed"]:
        parts.append(f"🔀 {len(dir_diff['renamed'])} thư mục đổi tên")

    return "📝 *Thay đổi thư mục so với lần quét trước: " + ", ".join(parts) + "* — xem chi tiết tại `docs/CHANGELOG.md`\n\n"


def graph_page_url():
    """Link GitHub Pages tới docs/tree.html (github.com chỉ hiện mã nguồn). Ngoài Actions → link tương đối."""
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    if "/" not in repo:
        return "tree.html"
    owner, name = repo.split("/", 1)
    host = f"https://{owner.lower()}.github.io"
    base = host if name.lower() == f"{owner.lower()}.github.io" else f"{host}/{name}"
    return f"{base}/docs/tree.html"


def _count_tree():
    """(tổng số thư mục, tổng số tệp) — bỏ EXCLUDE_DIRS."""
    nd = nf = 0
    for _r, ds, fs in os.walk("."):
        ds[:] = [d for d in ds if d not in EXCLUDE_DIRS]
        nd += len(ds)
        nf += len(fs)
    return nd, nf


def generate_tree(dir_diff):
    tree_content = generate_summary_tree()
    n_dirs, n_files = _count_tree()
    with open("docs/info.md", "w", encoding="utf-8") as f:
        time_str = now_hanoi().strftime("%d/%m/%Y %H:%M")

        f.write("# 📂 Cấu trúc hệ thống\n\n")
        f.write(f"> ⏱️ Cập nhật **{time_str}** (giờ Hà Nội) · 📁 **{n_dirs}** thư mục · 📄 **{n_files}** tệp\n>\n")
        f.write(f"> 🕸️ **[Mở đồ thị tương tác]({graph_page_url()})**\n\n")
        note = build_recent_dir_changes_note(dir_diff)
        if note.strip():
            f.write(note.rstrip("\n") + "\n\n")
        f.write(tree_content)
        f.write("\n\n<sub>📁 thư mục, mỗi dòng ghi số tệp + loại tệp · ▸N = còn N thư mục con, mở từng nhánh trong đồ thị. ")
        f.write("Link đồ thị phải mở bằng GitHub Pages (mở file trên github.com chỉ thấy mã).</sub>\n")


# ==========================================
# MAIN: chạy đúng thứ tự
# ==========================================

def main():
    os.makedirs("docs", exist_ok=True)

    # 0) Lấy cây thư mục hiện tại + so sánh với commit HEAD (lần chạy trước)
    #    (phải làm trước generate_changelog vì changelog cần dir_diff để
    #    ghi nhận thư mục thêm/xoá/đổi tên — git không thấy được điều này)
    old_dirs, old_children = load_previous_snapshot()
    new_dirs, new_children = scan_directory_tree(".")
    dir_diff = diff_directory_changes(old_dirs, old_children, new_dirs, new_children)

    # 1) Changelog trước (đọc working tree hiện tại, trước khi commit)
    generate_changelog(dir_diff)

    # 1b) Đồ thị tương tác docs/tree.html
    generate_graph_html()

    # 2) Cây thư mục sau (chụp lại trạng thái mới nhất, gồm cả CHANGELOG.md)
    generate_tree(dir_diff)

    # 3) Dọn file snapshot cũ (không còn dùng — mốc so sánh nay là commit HEAD)
    for legacy in (LEGACY_SNAPSHOT, "docs/tree.svg"):
        if os.path.exists(legacy):
            os.remove(legacy)


if __name__ == "__main__":
    main()
