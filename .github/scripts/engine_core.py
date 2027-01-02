# version: 2.5.0 | 2026-12-30 | ép version đã nâng vào make (PACKAGE_VERSION) và dừng build nếu .deb ra khác version (Makefile cố định PACKAGE_VERSION làm ô 'Nâng version' không có tác dụng) | trước đó 2.4.0 | 2026-12-12 | sửa tên .deb rootful bị thiếu kiến trúc (_.deb): chuẩn hoá Architecture + tên <id>_<ver>_<arch>.deb; .dylib đặt tên <id>_<ver>_iphoneos.dylib; MAKE_FAILED để phân biệt lỗi biên dịch | 2.3.0: thêm Roothide (iphoneos-arm64e); chọn nhiều loại thì loại nào dự án không hỗ trợ bị bỏ qua + cảnh báo, tự soạn mô tả vào control tạm thời, thu .dylib; không đổi cách gọi cũ
# .github/scripts/engine_core.py
import os
import subprocess
import shutil
import sys
import re
import tempfile

# Log build được ghi ra file này để bước "Tổng kết & Phân tích lỗi" trong workflow đọc
BUILD_LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build.log")
_ANSI = re.compile(r"\x1b\[[0-9;]*m")

def _write_log(line):
    try:
        with open(BUILD_LOG, "a", encoding="utf-8") as fh:
            fh.write(_ANSI.sub("", line) + "\n")
    except OSError:
        pass

MAKE_FAILED = False   # True khi một lệnh make thất bại (lỗi biên dịch/đóng gói) — build_engine dùng để quyết định có bỏ upstream không

def log(stage, msg):
    print(f"\n🚀 [{stage.upper()}] {msg}")

def run_cmd(cmd, cwd=None, env=None):
    full_env = os.environ.copy()
    if env: full_env.update(env)
    
    if 'THEOS' not in full_env:
        default_theos = "/opt/theos"
        if os.path.exists(default_theos): full_env['THEOS'] = default_theos
        else:
            log("ERROR", "Biến môi trường THEOS không tìm thấy!")
            sys.exit(1)

    try:
        process = subprocess.Popen(cmd, cwd=cwd, env=full_env, stdout=subprocess.PIPE, 
                                   stderr=subprocess.STDOUT, text=True, bufsize=1)
        for line in process.stdout:
            print(f"   [MAKE] {line.strip()}")
            _write_log(line.rstrip())
        if process.wait() != 0: raise subprocess.CalledProcessError(process.returncode, cmd)
    except Exception as e:
        global MAKE_FAILED
        MAKE_FAILED = True
        log("ERROR", f"Lệnh {' '.join(cmd)} thất bại: {e}")
        sys.exit(1)

VARIANTS = {
    # THEOS_PACKAGE_SCHEME ghi đè giá trị trong Makefile (tham số dòng lệnh luôn thắng); rỗng = rootful
    "rootless": {"scheme": "rootless", "label": "Rootless"},      # .deb iphoneos-arm64
    "roothide": {"scheme": "roothide", "label": "Roothide"},      # .deb iphoneos-arm64e (cần Theos bản roothide/theos)
    "rootful": {"scheme": "", "label": "Rootful"},                # .deb iphoneos-arm
}


def plan_variants(ecosystems):
    """Danh sách bản build cần chạy: [(tên, xuất_deb, xuất_dylib)]. Dylib được lấy từ bản Rootful (không phụ thuộc /var/jb)."""
    if ecosystems is None:
        return [("default", True, False)]
    want = set(ecosystems)
    plan = []
    if "rootless" in want:
        plan.append(("rootless", True, False))
    if "roothide" in want:
        plan.append(("roothide", True, False))
    if "rootful" in want or "dylib" in want:
        plan.append(("rootful", "rootful" in want, "dylib" in want))
    return plan


# Kiến trúc đúng của từng loại (khớp quy ước tên file <id>_<ver>_<arch>.deb)
EXPECTED_ARCH = {"rootful": "iphoneos-arm", "rootless": "iphoneos-arm64", "roothide": "iphoneos-arm64e"}


def normalize_deb(src, packages_dir, variant):
    """Đảm bảo .deb có trường Architecture và tên <id>_<ver>_<arch>.deb. Trả về đường dẫn file đã chuẩn hoá.
    Theos bản rootful (THEOS_PACKAGE_SCHEME rỗng) có thể ghi Architecture rỗng -> tên 'id_ver_.deb'.
    Khi đó đóng gói lại với Architecture đúng của loại đang build (giữ nguyên nội dung và chủ sở hữu root)."""
    pkg, ver, arch = (_dpkg_field(src, f) for f in ("Package", "Version", "Architecture"))
    want = EXPECTED_ARCH.get(variant)
    if not (pkg and ver):
        # dpkg-deb không đọc được: lấy id/version từ tên file và chỉ đổi tên theo loại đang build
        m = re.match(r"^(.+?)_([^_]+)_[^_]*\.deb$", os.path.basename(src))
        if not (m and want):
            return src
        final = os.path.join(packages_dir, f"{m.group(1)}_{m.group(2)}_{want}.deb")
        if os.path.abspath(src) != os.path.abspath(final):
            os.replace(src, final)
        log("WARN", f"Không đọc được gói bằng dpkg-deb, chỉ đổi tên thành {os.path.basename(final)}")
        return final
    if not arch:
        if not want:
            return src
        tmp = tempfile.mkdtemp(prefix="repack_")
        try:
            r = subprocess.run(["dpkg-deb", "-R", src, tmp], capture_output=True, text=True)
            ctl = os.path.join(tmp, "DEBIAN", "control")
            if r.returncode != 0 or not os.path.exists(ctl):
                log("WARN", f"Không mở được {os.path.basename(src)} để sửa Architecture")
                return src
            with open(ctl, encoding="utf-8") as fh:
                text = fh.read()
            text, n = re.subn(r"(?im)^Architecture:[^\n]*\n?", "", text)
            text = text.rstrip("\n") + f"\nArchitecture: {want}\n"
            with open(ctl, "w", encoding="utf-8") as fh:
                fh.write(text)
            fixed = os.path.join(packages_dir, f"{pkg}_{ver}_{want}.deb")
            r = subprocess.run(["dpkg-deb", "--root-owner-group", "-Zgzip", "-b", tmp, fixed], capture_output=True, text=True)
            if r.returncode != 0:
                log("WARN", f"Đóng gói lại thất bại: {r.stderr.strip()}")
                return src
            if os.path.abspath(src) != os.path.abspath(fixed):
                os.remove(src)
            log("FIX", f"Architecture rỗng -> {want}: {os.path.basename(fixed)}")
            return fixed
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    final = os.path.join(packages_dir, f"{pkg}_{ver}_{arch}.deb")
    if os.path.abspath(src) != os.path.abspath(final):
        os.replace(src, final)
    if want and arch != want:
        log("WARN", f"{variant}: gói ghi Architecture {arch}, mong đợi {want} (Theos/Makefile chưa ánh xạ đúng loại này).")
    return final


def _dpkg_field(deb, field):
    r = subprocess.run(["dpkg-deb", "-f", deb, field], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def extract_dylibs(deb_path, output_dir):
    """Lấy .dylib trong .deb, đặt tên <package>_<version>_<arch>.dylib (đúng quy ước repo Sileo/Feather)."""
    pkg, ver = (_dpkg_field(deb_path, f) for f in ("Package", "Version"))
    tmp = tempfile.mkdtemp(prefix="dylib_")
    r = subprocess.run(["dpkg-deb", "-x", deb_path, tmp], capture_output=True, text=True)
    if r.returncode != 0 or not (pkg and ver):
        log("WARN", f"Không đọc được {os.path.basename(deb_path)} để lấy dylib")
        return []
    found = []
    for root, _, files in os.walk(tmp):
        for f in files:
            full = os.path.join(root, f)
            if f.endswith(".dylib") and not os.path.islink(full):
                found.append(full)
    found.sort(key=lambda p: -os.path.getsize(p))
    out = []
    for n, path in enumerate(found):
        stem = os.path.splitext(os.path.basename(path))[0]
        # Quy ước .dylib: không ghi kiến trúc (một dylib dùng cho mọi loại), ví dụ com.kyic.autoac_2.1.167_iphoneos.dylib
        name = f"{pkg}_{ver}_iphoneos.dylib" if n == 0 else f"{pkg}-{stem}_{ver}_iphoneos.dylib"
        shutil.copy2(path, os.path.join(output_dir, name))
        out.append(name)
        log("SUCCESS", f"Đã xuất dylib: {name}")
    shutil.rmtree(tmp, ignore_errors=True)
    return out


def build_and_fix(target_dir, output_dir, new_ver=None, clean=True, ecosystems=None, describe=None):
    """
    ecosystems: None = một lần build như cũ (Makefile tự quyết scheme) | danh sách con của {rootless, roothide, rootful, dylib}.
    describe  : hàm (tên_bản_build) -> callback(control_path) trả về nội dung gốc để khôi phục, hoặc None.
                Mô tả được thêm vào control TẠM THỜI trong lúc build rồi khôi phục (không ghi vào repo).
    Module/handler do build_engine.py chạy TRƯỚC khi gọi hàm này (một cơ chế duy nhất).
    """
    target_dir = os.path.abspath(target_dir)
    global MAKE_FAILED
    MAKE_FAILED = False
    open(BUILD_LOG, "w").close()  # làm mới log cho lần build này

    # --- BUILD ---
    if not os.path.exists(os.path.join(target_dir, "Makefile")):
        log("ERROR", f"Không tìm thấy Makefile tại {target_dir}")
        sys.exit(1)

    variants = plan_variants(ecosystems)
    if not variants:
        log("ERROR", "Chưa chọn hệ sinh thái nào (Rootless / Roothide / Rootful / Dylib).")
        sys.exit(1)
    os.makedirs(output_dir, exist_ok=True)
    packages_dir = os.path.join(target_dir, "packages")
    control_path = os.path.join(target_dir, "control")
    exported = 0

    def build_variant(idx, name, export_deb, export_dylib):
        exported = 0
        log("BUILD", f"Biên dịch {os.path.basename(target_dir)} — {name}")
        if clean or idx > 0:             # đổi scheme bắt buộc make clean để không lẫn object cũ
            run_cmd(["make", "clean"], cwd=target_dir)
        else:
            log("BUILD", "Bỏ qua make clean (clean_build = false)")
        shutil.rmtree(packages_dir, ignore_errors=True)   # chỉ thu .deb của đúng bản build này

        cmd = ["make", "package", "FINALPACKAGE=1"]
        if new_ver:
            cmd.append(f"PACKAGE_VERSION={new_ver}")   # tham số dòng lệnh đè PACKAGE_VERSION cố định trong Makefile
        if name in VARIANTS:
            cmd.append(f"THEOS_PACKAGE_SCHEME={VARIANTS[name]['scheme']}")
        original = describe(name)(control_path) if describe else None
        try:
            run_cmd(cmd, cwd=target_dir)
        finally:
            if original is not None:
                with open(control_path, "w", encoding="utf-8") as fh:
                    fh.write(original)

        deb_files = sorted(f for f in os.listdir(packages_dir) if f.endswith(".deb")) if os.path.exists(packages_dir) else []
        if not deb_files:
            log("ERROR", f"Không tìm thấy file .deb nào sau khi build ({name}).")
            sys.exit(1)
        for file in deb_files:
            built_ver = _dpkg_field(os.path.join(packages_dir, file), "Version")
            if new_ver and built_ver and built_ver != new_ver:
                log("ERROR", f"{file} mang version {built_ver} nhưng đã nâng lên {new_ver}. Kiểm tra Makefile của dự án (PACKAGE_VERSION cố định?).")
                sys.exit(1)
            src = normalize_deb(os.path.join(packages_dir, file), packages_dir, name)
            file = os.path.basename(src)
            if export_deb:
                shutil.copy2(src, os.path.join(output_dir, file))
                log("SUCCESS", f"Đã xuất file: {file}")
                exported += 1
            if export_dylib:
                exported += len(extract_dylibs(src, output_dir))
        return exported

    skipped = []
    for idx, (name, export_deb, export_dylib) in enumerate(variants):
        try:
            exported += build_variant(idx, name, export_deb, export_dylib)
        except SystemExit:
            if len(variants) == 1:
                raise                       # chọn đúng 1 loại mà lỗi → báo lỗi như cũ
            # Chọn nhiều loại (Tweaking all): loại nào dự án không hỗ trợ / không build được thì bỏ qua, loại khác vẫn tiếp tục
            skipped.append(name)
            log("WARN", f"Bỏ qua {name}: dự án không build được loại này (Makefile chưa hỗ trợ?).")
            print(f"::warning::{os.path.basename(target_dir)}: bỏ qua {name} (không build được)", flush=True)
            shutil.rmtree(packages_dir, ignore_errors=True)

    if not exported:
        log("ERROR", "Build xong nhưng không có tệp nào để xuất." if not skipped else
            f"Mọi loại đều không build được ({', '.join(skipped)}).")
        sys.exit(1)
    if skipped:
        log("WARN", f"Đã bỏ qua: {', '.join(skipped)} — các loại còn lại đã xuất xong.")
    return True
