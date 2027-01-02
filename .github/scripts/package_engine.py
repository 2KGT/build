#!/usr/bin/env python3
# version: 3.3.0 | 2027-01-03 | thêm chức năng Build Android → APK (plan_android, cmd_android: zipalign + apksigner, ký debug/keystore) | trước đó 3.2.2 | 2027-01-02 | ngày phát hành ghi dd/mm/yyyy (trước đây yyyy-mm-dd, lệch với tin build Tweak)
# .github/scripts/package_engine.py
"""
ĐỘNG CƠ ĐÓNG GÓI – thay cho main.yml + cyan_ts.yml + ipa.yml (+ _build_tweaks.yml đã mất)

Mọi nguồn tweak đi qua MỘT danh sách token, rồi qua cùng một "bể" (pool/):

  nguồn (token)                          ->  pool/  ->  [ký giả]  ->  đầu ra (dist/)
  ─────────────────────────────────────      ──────      ────────      ──────────────
                                             .dylib                   .cyan  (cgen)
  repo:YouMod   (artifact của tweaks.yml)    .appex                   .zip   (TrollFools)
  https://...deb|dylib|zip                   .framework               .zip   (deb/dylib đã ký)
  file:debs/abc.deb (file trong repo)        .bundle

Lệnh con:
  plan     (Ubuntu) mở rộng + kiểm tra đầu vào, quyết định cần công cụ nào
  resolve  (macOS) tải / build từng mục vào pool/  (repo:X chưa có artifact -> tự biên dịch)
  sign     ký tweak trong pool/ theo SIGN_MODE
  make     tạo đầu ra trong dist/ rồi ký IPA theo SIGN_MODE
  xcode    (MODE=xcode) chạy <Dự án>/ci/build.sh → IPA vào dist/, rồi ký theo SIGN_MODE

MODE (ô Chức năng):
  tweak  tiêm tweak/deb/dự án vào IPA (mặc định, như trước)
  android (MODE=android) chạy <Dự án>/ci/build.sh → APK vào dist/, rồi căn (zipalign) + ký APK theo SIGN_MODE
  xcode  build dự án Xcode trong repo thành IPA. Dự án Xcode = thư mục có xcode.json + ci/build.sh
         (xcode.json: runner, xcode, go). Ô của chức năng kia phải để mặc định, không thì plan dừng.

SIGN_MODE:
  none   không ký
  fake   ldid -S (TrollStore / TrollFools / jailbreak). IPA: giải nén, ký mọi Mach-O, nén lại
  cert   chứng chỉ thật: tweak bằng codesign, IPA bằng fastlane resign (cần p12 + mobileprovision)

Token đặc biệt:
  none      (không kèm tweak nào khác) = không tiêm gì, chỉ ký lại IPA có sẵn
  -tên      bớt một tweak khỏi danh sách đã mở rộng (vd: repo:YouMod -file:debs/x.deb)
OPTIONS (một ô gọn thay cho nhiều ô): name="YouTube Plus" bundle=com.x.y flags=-uwe ent=path/ent.plist strict=1
  name→APP_NAME · bundle→BUNDLE_ID · flags→CYAN_FLAGS · ent→ENTITLEMENTS · strict→STRICT (biến riêng lẻ, nếu có, được ưu tiên)

PRESET (ô Bộ tweak): tên một dự án trong repo → tự thành repo:Tên (thêm dự án mới = thêm tên vào danh sách chọn);
  'Chỉ ký IPA' → none (cũ: 'Chỉ ký lại IPA') · 'Tự chọn' → chỉ dùng ô Thêm/bớt

Kiểm soát lỗi: tweak BÊN THỨ BA (link) build lỗi → bỏ qua, báo trong tóm tắt, các tweak khác vẫn tiếp tục.
  Dự án CỦA BẠN (repo:, file:) lỗi → dừng. strict=1 → dừng ngay cả khi tweak bên thứ ba lỗi.

ĐẦU RA — đặt tên theo app, không còn hậu tố _run<N>:
  <App>_v<phiên bản>.ipa · .cyan · TrollFools_<App>_v<phiên bản>.zip · <App>_v<phiên bản>_debs.zip
  App = ô Tên app mới; trống thì lấy tên trong Info.plist của IPA. Phiên bản = CFBundleShortVersionString của IPA.
  Không có IPA: đúng 1 tweak → lấy tên + phiên bản của tweak; nhiều tweak → 'Tweaks' + run<N>.
  dist/RELEASE_TITLE.txt · RELEASE_NOTES.md · RELEASE_META.json: để bước Phát hành + Telegram đọc (không phát hành).
  Ghi chú = app, tweak đã tiêm (tên + phiên bản), 'có gì mới' của từng tweak (khối 'Cập nhật tự động' trong control .deb), ngày.

Biến môi trường: TOKENS EXCLUDE IPA_URL APP_NAME BUNDLE_ID CYAN_FLAGS OUT_IPA OUT_CYAN OUT_TF OUT_DEB
                 SIGN_MODE OPTIONS PRESET NO_PRESET STRICT ENTITLEMENTS HAS_CERT SIGN_IDENTITY SIGN_KEYCHAIN SIGN_PROFILE
                 APP_VERSION IPA_PATH THEOS GITHUB_REPOSITORY GITHUB_RUN_NUMBER BUILD_ENGINE
                 MODE XCODE_PROJECT OUTPUT CI_CACHE
"""
import bz2
import glob
import gzip
import io
import json
import lzma
import os
import plistlib
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from datetime import datetime, timedelta, timezone

import deb_desc      # MARKER của khối 'Cập nhật tự động' — một nguồn duy nhất với build Tweak

__version__ = "3.3.0"   # workflow Package.yml kiểm tra dòng này (REQUIRES_ENGINE)

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.environ.get("GITHUB_WORKSPACE") or os.getcwd()
POOL = os.path.join(ROOT, "pool")
DIST = os.path.join(ROOT, "dist")
SRC = os.path.join(ROOT, ".pkgwork")

DIR_KINDS = {".appex": "appex", ".framework": "framework", ".bundle": "bundle"}
FILE_KINDS = {".deb": "deb", ".dylib": "dylib"}
MACHO_MAGIC = {b"\xfe\xed\xfa\xce", b"\xfe\xed\xfa\xcf", b"\xce\xfa\xed\xfe", b"\xcf\xfa\xed\xfe",
               b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca"}
URL_RE = re.compile(r"^https?://", re.I)


# ───────────────────────── tiện ích chung ─────────────────────────
def env(key, default=""):
    return os.environ.get(key, default)


def flag(key):
    return env(key).strip().lower() in ("true", "1", "yes")


def log(tag, msg):
    print(f"[{tag}] {msg}", flush=True)


def append_file(path, text):
    if path:
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(text)


def summary(lines):
    append_file(env("GITHUB_STEP_SUMMARY"), "\n".join(lines) + "\n")


def set_output(key, value):
    append_file(env("GITHUB_OUTPUT"), f"{key}={value}\n")


class Skip(Exception):
    """Lỗi của một mục có thể bỏ qua (tweak bên thứ ba) — xem SOFT."""


SOFT = False


def die(msg, hint=""):
    if SOFT:
        raise Skip(msg)
    print(f"\n❌ {msg}")
    if hint:
        print(f"💡 {hint}")
    summary(["## ❌ Đóng gói dừng lại", msg] + ([f"_{hint}_"] if hint else []))
    sys.exit(1)


def run(cmd, cwd=None, check=True, capture=False, extra_env=None):
    log("RUN", " ".join(cmd) if isinstance(cmd, list) else cmd)
    r = subprocess.run(cmd, cwd=cwd, text=True, capture_output=capture,
                       env=dict(os.environ, **extra_env) if extra_env else None)
    if check and r.returncode != 0:
        if capture:
            print((r.stdout or "") + (r.stderr or ""))
        die(f"Lệnh thất bại ({r.returncode}): {cmd if isinstance(cmd, str) else ' '.join(cmd)}")
    return r


def sh(cmd, cwd=None):
    run(["bash", "-c", cmd], cwd=cwd)


def file_base(text, fallback="App"):
    """Phần tên app trong tên tệp: chỉ dấu '_' nằm TRƯỚC phiên bản (kho Feather cắt tên tại '_' đầu tiên), nên dấu cách và '_' trong tên app đổi thành '-'.
    Không dùng dấu cách vì GitHub tự đổi dấu cách trong tên asset thành dấu chấm."""
    return re.sub(r"(?:[^\w.]|_)+", "-", (text or "").strip(), flags=re.UNICODE).strip("-.") or fallback


def safe_name(text, fallback="App"):
    text = re.sub(r"[^\w.\-]+", "_", (text or "").strip(), flags=re.UNICODE).strip("_")
    return text or fallback


def under_root(rel):
    path = os.path.normpath(os.path.join(ROOT, rel))
    if path != ROOT and not path.startswith(ROOT + os.sep):
        die(f"Đường dẫn nằm ngoài repo: {rel}")
    return path


# ───────────────────────── OPTIONS (key=value) ─────────────────────────
OPTION_KEYS = {"name": "APP_NAME", "bundle": "BUNDLE_ID", "flags": "CYAN_FLAGS", "ent": "ENTITLEMENTS", "strict": "STRICT"}


SPECIAL_LABELS = {"(chưa chọn)": "", "Tự chọn": "", "Chỉ ký IPA": "none", "Chỉ ký lại IPA": "none"}


def check_extra_links():
    """Ô Thêm tweak (TOKENS do người dùng nhập) chỉ nhận link tải file .deb hoặc .dylib."""
    bad = [t for t in split_tokens(env("TOKENS"))
           if not (URL_RE.match(t) and t.split("?")[0].split("#")[0].lower().endswith((".deb", ".dylib")))]
    if bad:
        die("Ô Thêm tweak chỉ nhận link .deb hoặc .dylib. Không hợp lệ: " + ", ".join(bad),
            "Dán link tải trực tiếp (https://….deb hoặc ….dylib), cách nhau dấu , hoặc dấu cách.")


def apply_preset():
    """Ô Bộ tweak -> token. Tên dự án trong repo tự thành repo:Tên. Không có PRESET (workflow cũ) thì giữ nguyên TOKENS."""
    label = env("PRESET").strip()
    if not label:
        return
    if label in SPECIAL_LABELS:
        tok = SPECIAL_LABELS[label]
        if label == "(chưa chọn)":
            os.environ["NO_PRESET"] = "true"
    elif os.path.isfile(os.path.join(ROOT, label, "control")):
        tok = f"repo:{label}"
    else:
        die(f"Bộ tweak '{label}' không phải dự án trong repo cũng không phải bộ có sẵn.",
            "Chọn lại ở bước 1, hoặc dùng 'Tự chọn' rồi nhập tweak ở bước 2.")
    os.environ["TOKENS"] = f"{tok} {env('TOKENS')}".strip()


def choice_options(text, input_name):
    """Danh sách options của một input choice trong file workflow (khớp đúng khoá input, không khớp chữ trong chú thích)."""
    m = re.search(r"^\s+" + re.escape(input_name) + r":\s*\n.*?options:\s*\[(.*?)\]", text, re.S | re.M)
    return {o.strip().strip("'\"") for o in m.group(1).split(",")} if m else set()


def warn_missing_choices():
    """Nhắc khi có dự án trong repo mà chưa có trong danh sách chọn của workflow."""
    text = ""
    for fname in ("Package.yml", "Package.yaml"):
        try:
            with open(os.path.join(ROOT, ".github", "workflows", fname), encoding="utf-8") as fh:
                text = fh.read()
            break
        except OSError:
            continue
    if not text:
        return
    options = choice_options(text, "preset")
    projects = [n for n in sorted(os.listdir(ROOT)) if not n.startswith(".") and os.path.isfile(os.path.join(ROOT, n, "control"))]
    missing = [p for p in projects if options and p not in options]
    if missing:
        print(f"::warning::Dự án chưa có trong ô Bộ tweak: {', '.join(missing)} — thêm tên vào options của input 'preset' trong Package.yml.")
    xoptions = choice_options(text, "xcode_project")
    xmissing = [p for p in xcode_projects() if xoptions and p not in xoptions]
    if xmissing:
        print(f"::warning::Dự án Xcode chưa có trong ô Dự án Xcode: {', '.join(xmissing)} — thêm tên vào options của input 'xcode_project'.")


def apply_options():
    raw = env("OPTIONS").strip()
    if not raw:
        return
    try:
        parts = shlex.split(raw)
    except ValueError as e:
        die(f"Ô OPTIONS sai cú pháp: {e}", 'Dùng key=value, giá trị có dấu cách thì đặt trong ngoặc kép: name="YouTube Plus"')
    for part in parts:
        key, sep, value = part.partition("=")
        if not sep or key.lower() not in OPTION_KEYS:
            die(f"Tuỳ chọn không hợp lệ: '{part}'", "Khoá hợp lệ: " + ", ".join(f"{k}=…" for k in OPTION_KEYS))
        target = OPTION_KEYS[key.lower()]
        if not os.environ.get(target):            # biến riêng lẻ (nếu có) được ưu tiên
            os.environ[target] = value


# ───────────────────────── token → danh sách mục ─────────────────────────
def split_tokens(text):
    return [t for t in re.split(r"[\s,]+", (text or "").strip()) if t]


def classify(token):
    low = token.lower()
    if low.startswith("repo:"):
        return ("repo", token[5:], "")
    if low.startswith("file:"):
        return ("file", token[5:], "")
    if URL_RE.match(token):
        return ("url", token, "")
    return ("unknown", token, "")


def key_of(token):
    kind, value, _ = classify(token)
    return f"{kind}:{value.lower()}"


def split_inputs(tokens_text):
    """Tách token thường, danh sách bớt (-tên) và cờ 'none'."""
    plain, minus, has_none = [], [], False
    for tok in split_tokens(tokens_text):
        if tok.lower() == "none":
            has_none = True
        elif tok.startswith("-") and len(tok) > 1:
            minus.append(tok[1:])
        elif tok != "-":
            plain.append(tok)
    return plain, minus, has_none


def only_none(tokens_text):
    plain, _, has_none = split_inputs(tokens_text)
    return has_none and not plain


def build_plan(tokens_text, exclude_text):
    plain, minus, _ = split_inputs(tokens_text)
    if only_none(tokens_text):
        return []
    excluded = {key_of(t) for t in split_tokens(exclude_text) + minus}
    entries, seen, unknown = [], set(), []
    for tok in plain:
        key = key_of(tok)
        if key in excluded or key in seen:
            continue
        kind, value, _ = classify(tok)
        if kind == "unknown":
            unknown.append(value)
            continue
        seen.add(key)
        entries.append({"key": key, "type": kind, "name": value})
    if unknown:
        die("Không hiểu mục: " + ", ".join(unknown),
            "Chỉ dùng repo:Dự_án · link https://… · file:đường_dẫn (catalog đã bỏ).")
    return entries


def describe(entry):
    return entry["type"] + (" · tự biên dịch" if entry.get("local_build") else ""), entry["name"]


# ───────────────────────── plan ─────────────────────────
def find_artifact_run(proj):
    """Id lần chạy tweaks.yml mới nhất còn artifact của dự án. '' = chưa có, None = không hỏi được (thiếu gh/lỗi mạng)."""
    if not shutil.which("gh") or not env("GITHUB_REPOSITORY"):
        return None
    art = f"tweak-release-{proj}"
    r = subprocess.run(["gh", "api", f"repos/{env('GITHUB_REPOSITORY')}/actions/artifacts?name={art}&per_page=10",
                        "--jq", ".artifacts[] | select(.expired==false) | .workflow_run.id"],
                       text=True, capture_output=True)
    if r.returncode != 0:
        return None
    ids = r.stdout.split()
    return ids[0] if ids else ""


def cmd_plan():
    warn_missing_choices()
    if env("SIGN_MODE", "none").startswith("apk-") and env("MODE") != "android":
        die("Kiểu ký APK chỉ dùng cho chức năng 'Build Android → APK'.",
            "Chọn 'Không ký', 'Ký giả (ldid)' hoặc 'Ký chứng chỉ (p12)' cho iOS.")
    if env("MODE") == "android":
        return plan_android()
    if env("ANDROID_PROJECT").strip() not in ("", XCODE_NONE):
        die("Ô 🤖 Dự án Android chỉ dùng cho chức năng 'Build Android → APK'.",
            f"Để ô đó là '{XCODE_NONE}', hoặc đổi Chức năng.")
    if env("MODE") == "xcode":
        return plan_xcode()
    if env("XCODE_PROJECT").strip() not in ("", XCODE_NONE):
        die("Chức năng 'Tiêm tweak' không dùng ô 🛠️ Dự án Xcode.",
            f"Để ô Dự án Xcode là '{XCODE_NONE}', hoặc đổi Chức năng sang 'Build Xcode → IPA'.")
    mode = env("SIGN_MODE", "none") or "none"
    if flag("NO_PRESET") and not env("TOKENS").strip():
        die("Chưa chọn bộ tweak.", "Ở bước 1 chọn một bộ (AutoAC, AutoDL...) hoặc 'Tự chọn' rồi dán link .deb/.dylib ở bước 2.")
    none_only = only_none(env("TOKENS"))
    entries = build_plan(env("TOKENS"), env("EXCLUDE"))
    outs = {k: flag(k) for k in ("OUT_IPA", "OUT_CYAN", "OUT_TF", "OUT_DEB")}

    if not entries and not none_only:
        die("Danh sách tweak đang trống.", "Chọn một bộ ở bước 1, hoặc dán link .deb/.dylib ở bước 2.")
    if not any(outs.values()):
        die("Chưa chọn đầu ra nào.", "Chọn một mục ở bước 3 (Đầu ra).")
    if none_only:
        if not outs["OUT_IPA"]:
            die("'none' (không tiêm tweak) chỉ dùng được với đầu ra IPA.", "Chọn đầu ra IPA, hoặc nhập tweak.")
        if mode == "none":
            die("Không tweak và không ký thì không có gì để làm.", "Chọn kiểu ký ở bước 4, hoặc nhập tweak.")
    if outs["OUT_IPA"] and not env("IPA_URL").strip():
        die("Xuất IPA cần link IPA.", "Điền 'Link IPA' hoặc chọn đầu ra khác.")
    if mode == "cert" and not flag("HAS_CERT"):
        die("Chưa có secret chứng chỉ để ký.",
            "Thêm 3 secret trong Settings → Secrets and variables → Actions: SIGN_P12_BASE64, SIGN_P12_PASSWORD, SIGN_PROFILE_BASE64.")
    ent = env("ENTITLEMENTS").strip()
    if ent:
        if mode != "fake":
            log("WARN", "Entitlements chỉ áp dụng cho kiểu 'Ký giả (ldid)' → bỏ qua.")
        elif not os.path.isfile(under_root(ent)):
            die(f"Không thấy file entitlements: {ent}")

    for e in entries:
        if e["type"] == "file":
            if not os.path.exists(under_root(e["name"])):
                die(f"Không thấy file trong repo: {e['name']}")
        elif e["type"] == "repo":
            if not os.path.isfile(os.path.join(ROOT, e["name"], "control")):
                die(f"'repo:{e['name']}' không phải dự án (thiếu {e['name']}/control).")
            run_id = find_artifact_run(e["name"])
            if run_id == "":            # chưa từng build -> tự biên dịch
                if not any(os.path.isfile(os.path.join(ROOT, e["name"], m)) for m in ("Makefile", "makefile", "GNUmakefile")):
                    die(f"'repo:{e['name']}' chưa có artifact và dự án không có Makefile để tự biên dịch.",
                        "Chạy tweaks.yml build dự án này trước.")
                e["local_build"] = True
            elif run_id is None:
                log("WARN", f"Không kiểm tra được artifact của '{e['name']}' → sẽ thử tải, thiếu thì tự biên dịch.")

    local_builds = [e["name"] for e in entries if e.get("local_build")]
    needs_theos = bool(local_builds)
    needs_cyan = outs["OUT_IPA"] and not none_only or outs["OUT_CYAN"]
    needs_ldid = needs_theos or mode == "fake"
    needs_dpkg = outs["OUT_TF"] or outs["OUT_DEB"] or mode != "none" or needs_theos   # Theos đóng gói bằng dpkg-deb
    needs_fastlane = mode == "cert" and outs["OUT_IPA"]
    for key, val in (("mode", "tweak"), ("runner", "macos-latest"), ("xcode_version", ""), ("needs_go", False),
                     ("count", len(entries)), ("needs_theos", needs_theos), ("needs_cyan", needs_cyan),
                     ("needs_ldid", needs_ldid), ("needs_dpkg", needs_dpkg), ("needs_fastlane", needs_fastlane)):
        set_output(key, str(val).lower() if isinstance(val, bool) else val)

    lines = ["## 🗺️ Kế hoạch đóng gói", ""]
    if entries:
        lines += ["| # | Loại | Mục |", "|---|------|-----|"]
        lines += ["| %d | %s | `%s` |" % ((i,) + describe(e)) for i, e in enumerate(entries, 1)]
    else:
        lines.append("- Không tiêm tweak: chỉ ký lại IPA có sẵn")
    wanted = [label for key, label in (("OUT_IPA", "IPA"), ("OUT_CYAN", ".cyan"), ("OUT_TF", "TrollFools"), ("OUT_DEB", "DEB/dylib")) if outs[key]]
    sign_label = {"none": "không ký", "fake": "ký giả (ldid -S)", "cert": "ký chứng chỉ (codesign + fastlane)"}.get(mode, mode)
    lines += ["", f"- Phiên bản: workflow **{env('PKG_WORKFLOW_VERSION', '?')}** · engine **{__version__}**",
              f"- Đầu ra: **{', '.join(wanted)}**", f"- Ký: **{sign_label}**",
              f"- Lỗi tweak bên thứ ba: **{'dừng ngay (strict)' if flag('STRICT') else 'bỏ qua và báo'}**",
              f"- Cần Theos build: **{'có' if needs_theos else 'không'}**"]
    if local_builds:
        lines.append(f"- Tự biên dịch (chưa có artifact): **{', '.join(local_builds)}**")
    summary(lines)
    for e in entries:
        log("PLAN", "{} {}".format(*describe(e)))
    log("PLAN", f"✅ {len(entries)} mục | ký={mode} theos={needs_theos} cyan={needs_cyan}")


# ───────────────────────── Build Xcode → IPA ─────────────────────────
XCODE_NONE = "(không dùng)"


def is_xcode_project(name):
    path = os.path.join(ROOT, name)
    return os.path.isfile(os.path.join(path, "xcode.json")) and os.path.isfile(os.path.join(path, "ci", "build.sh"))


def xcode_projects():
    return [n for n in sorted(os.listdir(ROOT)) if not n.startswith(".") and is_xcode_project(n)]


def plan_xcode():
    proj = env("XCODE_PROJECT").strip()
    mode = env("SIGN_MODE", "none") or "none"
    if not proj or proj == XCODE_NONE:
        die("Chưa chọn dự án Xcode.", "Chọn dự án ở ô 🛠️ Dự án Xcode. Có sẵn: " + (", ".join(xcode_projects()) or "(chưa có)"))
    if not is_xcode_project(proj):
        die(f"'{proj}' không phải dự án Xcode (cần {proj}/xcode.json và {proj}/ci/build.sh).")
    # Ô của chức năng Tiêm tweak phải để mặc định — chặn để tránh tưởng nó có tác dụng
    wrong = []
    if env("PRESET").strip() not in ("", "(chưa chọn)"):
        wrong.append("1️⃣ Bộ tweak (để '(chưa chọn)')")
    if env("TOKENS").strip():
        wrong.append("2️⃣ Thêm tweak (để trống)")
    if env("IPA_URL").strip():
        wrong.append("3️⃣ Link IPA (để trống)")
    if env("OUTPUT").strip() not in ("", "IPA"):
        wrong.append("4️⃣ Đầu ra (để 'IPA')")
    if env("OPTIONS").strip() or env("APP_NAME").strip() or env("BUNDLE_ID").strip():
        wrong.append("6️⃣ Tên app · 7️⃣ Bundle ID (để trống)")
    if wrong:
        die("Chức năng 'Build Xcode → IPA' không dùng các ô: " + " · ".join(wrong),
            "Đưa các ô đó về mặc định, hoặc đổi Chức năng sang 'Tiêm tweak vào IPA'.")
    if mode == "cert" and not flag("HAS_CERT"):
        die("Chưa có secret chứng chỉ để ký.",
            "Thêm 3 secret trong Settings → Secrets and variables → Actions: SIGN_P12_BASE64, SIGN_P12_PASSWORD, SIGN_PROFILE_BASE64.")
    try:
        with open(os.path.join(ROOT, proj, "xcode.json"), encoding="utf-8") as fh:
            cfg = json.load(fh)
    except (OSError, ValueError) as e:
        die(f"{proj}/xcode.json lỗi: {e}")
    runner, xcode = cfg.get("runner") or "macos-latest", str(cfg.get("xcode") or "latest-stable")
    needs_go = bool(cfg.get("go"))
    for key, val in (("mode", "xcode"), ("runner", runner), ("xcode_version", xcode), ("needs_go", needs_go),
                     ("count", 0), ("needs_theos", False), ("needs_cyan", False), ("needs_ldid", mode == "fake"),
                     ("needs_dpkg", False), ("needs_fastlane", mode == "cert")):
        set_output(key, str(val).lower() if isinstance(val, bool) else val)
    sign_label = {"none": "không ký", "fake": "ký giả (ldid -S)", "cert": "ký chứng chỉ (fastlane)"}.get(mode, mode)
    summary(["## 🗺️ Kế hoạch Build Xcode", "",
             f"- Phiên bản: workflow **{env('PKG_WORKFLOW_VERSION', '?')}** · engine **{__version__}**",
             f"- Dự án: **{proj}** (`{proj}/ci/build.sh`)",
             f"- Runner: **{runner}** · Xcode **{xcode}** · Go: **{'có' if needs_go else 'không'}**",
             f"- Ký IPA: **{sign_label}**"])
    log("PLAN", f"✅ xcode {proj} | runner={runner} xcode={xcode} go={needs_go} ký={mode}")


def cmd_xcode():
    proj = env("XCODE_PROJECT").strip()
    if not is_xcode_project(proj):
        die(f"'{proj}' không phải dự án Xcode.")
    shutil.rmtree(DIST, ignore_errors=True)
    os.makedirs(DIST)
    cache = env("CI_CACHE") or os.path.join(tempfile.gettempdir(), "ci-cache")
    run(["bash", os.path.join("ci", "build.sh")], cwd=os.path.join(ROOT, proj),
        extra_env={"OUT_DIR": DIST, "CI_CACHE": cache})
    ipas = sorted(glob.glob(os.path.join(DIST, "*.ipa")))
    if not ipas:
        die(f"{proj}/ci/build.sh chạy xong nhưng không có .ipa trong dist/.")
    mode = env("SIGN_MODE", "none")
    for ipa in ipas:
        if mode == "fake":
            sign_ipa_fake(ipa)
        elif mode == "cert":
            sign_ipa_cert(ipa)
    info = ipa_info(ipas[0])
    ver = safe_name(info.get("version", ""), "") if info.get("version") else ""
    if ver and len(ipas) == 1:                          # <Dự án>_v<phiên bản>.ipa — mỗi phiên bản một tên, không ghi đè bản cũ
        new = os.path.join(DIST, f"{file_base(proj)}_v{ver}.ipa")
        if new != ipas[0]:
            os.replace(ipas[0], new)
            ipas = [new]
    run_no = env("GITHUB_RUN_NUMBER", "0")
    set_output("release_name", f"{proj} ({run_no})")
    write_release_meta(proj, ver or f"run{run_no}", [], ipas, bundle=info.get("bundle", ""), min_os=info.get("min_os", ""))
    lines = ["## 📦 Đầu ra (Build Xcode)", "", "| Tệp | Dung lượng |", "|-----|-----------|"]
    lines += [f"| `{os.path.basename(p)}` | {os.path.getsize(p) / 1048576:.1f} MB |" for p in ipas]
    summary(lines)
    for p in ipas:
        log("MAKE", f"✅ {os.path.basename(p)}")


# ───────────────────────── Build Android → APK ─────────────────────────
def is_android_project(name):
    path = os.path.join(ROOT, name)
    return os.path.isfile(os.path.join(path, "android.json")) and os.path.isfile(os.path.join(path, "ci", "build.sh"))


def android_projects():
    return [n for n in sorted(os.listdir(ROOT)) if not n.startswith(".") and is_android_project(n)]


def plan_android():
    proj = env("ANDROID_PROJECT").strip()
    mode = env("SIGN_MODE", "none") or "none"
    if not proj or proj == XCODE_NONE:
        die("Chưa chọn dự án Android.", "Chọn dự án ở ô 🤖 Dự án Android. Có sẵn: " + (", ".join(android_projects()) or "(chưa có)"))
    if not is_android_project(proj):
        die(f"'{proj}' không phải dự án Android (cần {proj}/android.json và {proj}/ci/build.sh).")
    if mode in ("fake", "cert"):
        die("Kiểu ký IPA không dùng cho APK.", "Chọn 'Không ký', 'Ký APK (debug)' hoặc 'Ký APK (keystore)'.")
    wrong = []
    if env("PRESET").strip() not in ("", "(chưa chọn)"):
        wrong.append("1️⃣ Bộ tweak (để '(chưa chọn)')")
    if env("TOKENS").strip():
        wrong.append("2️⃣ Thêm tweak (để trống)")
    if env("IPA_URL").strip():
        wrong.append("3️⃣ Link IPA (để trống)")
    if env("OUTPUT").strip() not in ("", "IPA"):
        wrong.append("4️⃣ Đầu ra (để 'IPA')")
    if env("OPTIONS").strip() or env("APP_NAME").strip() or env("BUNDLE_ID").strip():
        wrong.append("6️⃣ Tên app · 7️⃣ Bundle ID (để trống)")
    if env("XCODE_PROJECT").strip() not in ("", XCODE_NONE):
        wrong.append("🛠️ Dự án Xcode (để '(không dùng)')")
    if flag("PUBLISH_IPA"):
        wrong.append("☁️ Phát hành repo IPA (tắt — APK không vào kho iOS)")
    if wrong:
        die("Chức năng 'Build Android → APK' không dùng các ô: " + " · ".join(wrong),
            "Đưa các ô đó về mặc định, hoặc đổi Chức năng.")
    if mode == "apk-keystore" and not flag("HAS_KEYSTORE"):
        die("Chưa có secret keystore để ký APK.",
            "Thêm trong Settings → Secrets and variables → Actions: ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS "
            "(tuỳ chọn: ANDROID_KEY_PASSWORD, mặc định = mật khẩu keystore).")
    try:
        with open(os.path.join(ROOT, proj, "android.json"), encoding="utf-8") as fh:
            cfg = json.load(fh)
    except (OSError, ValueError) as e:
        die(f"{proj}/android.json lỗi: {e}")
    runner, java = cfg.get("runner") or "ubuntu-latest", str(cfg.get("java") or "17")
    if not re.fullmatch(r"\d{1,2}", java):
        die(f"{proj}/android.json: 'java' phải là số phiên bản JDK (vd 17), đang là '{java}'.")
    for key, val in (("mode", "android"), ("runner", runner), ("java_version", java), ("xcode_version", ""), ("needs_go", False),
                     ("count", 0), ("needs_theos", False), ("needs_cyan", False), ("needs_ldid", False),
                     ("needs_dpkg", False), ("needs_fastlane", False)):
        set_output(key, str(val).lower() if isinstance(val, bool) else val)
    sign_label = {"none": "không ký (giữ nguyên APK từ build.sh)", "apk-debug": "ký debug (khoá tạm theo lần chạy)",
                  "apk-keystore": "ký bằng keystore (secret)"}.get(mode, mode)
    summary(["## 🗺️ Kế hoạch Build Android", "",
             f"- Phiên bản: workflow **{env('PKG_WORKFLOW_VERSION', '?')}** · engine **{__version__}**",
             f"- Dự án: **{proj}** (`{proj}/ci/build.sh`)",
             f"- Runner: **{runner}** · JDK **{java}**",
             f"- Ký APK: **{sign_label}**"])
    log("PLAN", f"✅ android {proj} | runner={runner} jdk={java} ký={mode}")


def sdk_tool(name):
    """zipalign / apksigner / aapt2 trong build-tools mới nhất của Android SDK (runner Ubuntu có sẵn), không thì tìm trong PATH."""
    home = env("ANDROID_HOME") or env("ANDROID_SDK_ROOT")
    found = glob.glob(os.path.join(home, "build-tools", "*", name)) if home else []
    found.sort(key=lambda p: [int(x) for x in re.findall(r"\d+", os.path.basename(os.path.dirname(p)))])
    path = found[-1] if found else shutil.which(name)
    if not path:
        die(f"Không tìm thấy {name} trong Android SDK.", "Runner cần có Android SDK build-tools (ubuntu-latest có sẵn).")
    return path


def apk_info(path):
    """aapt2 dump badging -> {'name','version','bundle','min_sdk'}; {} nếu không đọc được."""
    try:
        out = subprocess.run([sdk_tool("aapt2"), "dump", "badging", path], text=True, capture_output=True, check=True).stdout
    except (subprocess.CalledProcessError, OSError, SystemExit):
        return {}
    pick = lambda pat: (re.search(pat, out) or [None, ""])[1]
    label = pick(r"application-label(?:-vi)?:'([^']*)'") or pick(r"application-label:'([^']*)'")
    return {"name": label.strip(), "bundle": pick(r"package: name='([^']*)'"),
            "version": pick(r"versionName='([^']*)'") or pick(r"versionCode='([^']*)'"),
            "min_sdk": pick(r"sdkVersion:'([^']*)'")}


def sign_apk(apk, mode):
    """Căn (zipalign) rồi ký (apksigner v2/v3) tại chỗ; mật khẩu truyền qua biến môi trường, không lộ trong log."""
    tmp = tempfile.mkdtemp(prefix="apksign_")
    aligned = os.path.join(tmp, "aligned.apk")
    run([sdk_tool("zipalign"), "-f", "-p", "4", apk, aligned])
    if mode == "apk-keystore":
        ks, alias = env("ANDROID_KS_PATH"), env("ANDROID_KEY_ALIAS")
        store_pass = env("ANDROID_KEYSTORE_PASSWORD")
        key_pass = env("ANDROID_KEY_PASSWORD") or store_pass
        if not (ks and os.path.isfile(ks) and alias and store_pass):
            die("Thiếu keystore/alias/mật khẩu để ký APK.", "Kiểm tra 4 secret ANDROID_KEYSTORE_*.")
    else:
        ks, alias, store_pass, key_pass = os.path.join(tmp, "debug.jks"), "androiddebugkey", "android", "android"
        run(["keytool", "-genkeypair", "-keystore", ks, "-storepass", store_pass, "-keypass", key_pass, "-alias", alias,
             "-keyalg", "RSA", "-keysize", "2048", "-validity", "10000", "-dname", "CN=Android Debug,O=Android,C=US"],
            capture=True)
    out = os.path.join(tmp, "signed.apk")
    run([sdk_tool("apksigner"), "sign", "--ks", ks, "--ks-key-alias", alias, "--ks-pass", "env:KS_PASS", "--key-pass", "env:KEY_PASS",
         "--v4-signing-enabled", "false", "--out", out, aligned],
        extra_env={"KS_PASS": store_pass, "KEY_PASS": key_pass})
    run([sdk_tool("apksigner"), "verify", out])
    os.replace(out, apk)
    shutil.rmtree(tmp, ignore_errors=True)


def cmd_android():
    proj = env("ANDROID_PROJECT").strip()
    if not is_android_project(proj):
        die(f"'{proj}' không phải dự án Android.")
    shutil.rmtree(DIST, ignore_errors=True)
    os.makedirs(DIST)
    cache = env("CI_CACHE") or os.path.join(tempfile.gettempdir(), "ci-cache")
    run(["bash", os.path.join("ci", "build.sh")], cwd=os.path.join(ROOT, proj),
        extra_env={"OUT_DIR": DIST, "CI_CACHE": cache})
    apks = sorted(glob.glob(os.path.join(DIST, "*.apk")))
    if not apks:
        die(f"{proj}/ci/build.sh chạy xong nhưng không có .apk trong dist/.")
    mode = env("SIGN_MODE", "none")
    for apk in apks:
        if mode in ("apk-debug", "apk-keystore"):
            sign_apk(apk, mode)
        elif apk.endswith("-unsigned.apk"):
            print(f"::warning::{os.path.basename(apk)} chưa ký nên không cài được. Chọn 'Ký APK (debug)' hoặc 'Ký APK (keystore)'.")
    info = apk_info(apks[0])
    ver = safe_name(info.get("version", ""), "") if info.get("version") else ""
    if ver and len(apks) == 1:                          # <Dự án>_v<phiên bản>.apk — mỗi phiên bản một tên
        new = os.path.join(DIST, f"{file_base(proj)}_v{ver}.apk")
        if new != apks[0]:
            os.replace(apks[0], new)
            apks = [new]
    run_no = env("GITHUB_RUN_NUMBER", "0")
    set_output("release_name", f"{proj} ({run_no})")
    write_release_meta(proj, ver or f"run{run_no}", [], apks, bundle=info.get("bundle", ""))
    lines = ["## 📦 Đầu ra (Build Android)", "", "| Tệp | Dung lượng |", "|-----|-----------|"]
    lines += [f"| `{os.path.basename(p)}` | {os.path.getsize(p) / 1048576:.1f} MB |" for p in apks]
    if mode == "apk-debug":
        lines += ["", "⚠️ Khoá debug tạo mới mỗi lần chạy: APK bản sau **không cài đè** được lên bản trước. Dùng 'Ký APK (keystore)' để cập nhật liền mạch."]
    summary(lines)
    for p in apks:
        log("MAKE", f"✅ {os.path.basename(p)}")


# ───────────────────────── resolve (nhập vào pool/) ─────────────────────────
def pool_dest(name):
    os.makedirs(POOL, exist_ok=True)
    dest, stem, n = os.path.join(POOL, name), name, 1
    while os.path.exists(dest):
        n += 1
        base, ext = os.path.splitext(stem)
        dest = os.path.join(POOL, f"{base}_{n}{ext}")
    return dest


def ingest(path, origin, strict=False):
    """Đưa file/thư mục vào pool/. Trả về danh sách item {name, kind, path, origin}."""
    items = []
    base = os.path.basename(path.rstrip(os.sep))
    ext = os.path.splitext(base)[1].lower()

    if os.path.isdir(path):
        if ext in DIR_KINDS:
            dest = pool_dest(base)
            shutil.copytree(path, dest, symlinks=True)
            return [{"name": os.path.basename(dest), "kind": DIR_KINDS[ext], "path": dest, "origin": origin}]
        for name in sorted(os.listdir(path)):
            items += ingest(os.path.join(path, name), origin)
        return items

    if ext in FILE_KINDS:
        dest = pool_dest(base)
        shutil.copy2(path, dest)
        return [{"name": os.path.basename(dest), "kind": FILE_KINDS[ext], "path": dest, "origin": origin}]
    if ext == ".zip":
        tmp = tempfile.mkdtemp(prefix="pkgzip_")
        run(["unzip", "-q", "-o", path, "-d", tmp])
        found = ingest(tmp, origin)
        if not found and strict:
            die(f"Không thấy .deb/.dylib/.appex... trong {base}")
        return found
    if strict:
        die(f"Định dạng không hỗ trợ: {base}", "Hỗ trợ: .deb .dylib .zip (chứa deb/dylib/appex/framework/bundle)")
    log("SKIP", f"Bỏ qua {base}")
    return []


def download(url, dest_dir):
    name = os.path.basename(url.split("?")[0].rstrip("/")) or "download.bin"
    dest = os.path.join(dest_dir, name)
    run(["curl", "-fL", "--retry", "3", "--silent", "--show-error", "-o", dest, url])
    return dest


def build_project_local(proj):
    """Chưa có artifact: biên dịch ngay dự án trong repo bằng chính build_engine.py (cùng handler, upstream, gating)."""
    out = os.path.join(ROOT, "output")
    shutil.rmtree(out, ignore_errors=True)
    engine = env("BUILD_ENGINE") or os.path.join(SCRIPT_DIR, "build_engine.py")
    run([sys.executable, engine], cwd=ROOT,
        extra_env={"INPUT_PROJECT": proj, "INPUT_VER_TYPE": "", "INPUT_CLEAN_BUILD": env("INPUT_CLEAN_BUILD") or "true"})
    debs = sorted(glob.glob(os.path.join(out, "*.deb")))
    if not debs:
        die(f"Tự biên dịch '{proj}' xong nhưng không có .deb trong output/.")
    items = []
    for deb in debs:
        items += ingest(deb, f"build:{proj}")
    return items


def resolve_repo_project(proj):
    run_id = find_artifact_run(proj)
    if not run_id:
        log("REPO", f"'{proj}': chưa có artifact (hoặc không hỏi được) → tự biên dịch")
        return build_project_local(proj)
    art = f"tweak-release-{proj}"
    tmp = tempfile.mkdtemp(prefix="pkgrepo_")
    run(["gh", "run", "download", run_id, "-R", env("GITHUB_REPOSITORY"), "-n", art, "-D", tmp])
    items = ingest(tmp, f"repo:{proj}")
    if not items:
        die(f"Artifact '{art}' không chứa .deb/.dylib nào.")
    return items


def resolve_entry(e):
    if e["type"] == "file":
        return ingest(under_root(e["name"]), f"file:{e['name']}", strict=True)
    if e["type"] == "url":
        tmp = tempfile.mkdtemp(prefix="pkgurl_")
        return ingest(download(e["name"], tmp), "url", strict=True)
    if e["type"] == "repo":
        return resolve_repo_project(e["name"])
    die(f"Loại mục không hợp lệ: '{e['type']}'")


def cmd_resolve():
    entries = build_plan(env("TOKENS"), env("EXCLUDE"))
    os.makedirs(POOL, exist_ok=True)
    manifest, failures = [], []
    global SOFT
    for i, e in enumerate(entries, 1):
        log("POOL", f"({i}/{len(entries)}) {' '.join(describe(e))}")
        SOFT = e["type"] == "url" and not flag("STRICT")      # chỉ tweak bên thứ ba được phép lỗi
        try:
            items = resolve_entry(e)
        except Skip as ex:
            failures.append((e, str(ex)))
            log("POOL", f"⚠️ BỎ QUA {e['name']}: {ex}")
            print(f"::warning::Tweak '{e['name']}' bị bỏ qua: {ex}")
            continue
        finally:
            SOFT = False
        for it in items:
            it["entry"] = e["name"]
            log("POOL", f"   + {it['kind']:<9} {it['name']}")
        manifest += items
    if failures:
        summary(["## ⚠️ Tweak bị bỏ qua (build lỗi)", "", "| Tweak | Lý do |", "|-------|-------|"] +
                [f"| `{e['name']}` | {str(r).replace('|', '/')[:140]} |" for e, r in failures])
        if not manifest:
            die("Mọi tweak đều lỗi, không còn gì để đóng gói.")
    with open(os.path.join(POOL, "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
    lines = ["## 🧺 Bể tweak (pool)", "", "| Loại | Tệp | Nguồn |", "|------|-----|-------|"]
    lines += [f"| {m['kind']} | `{m['name']}` | {m['origin']} |" for m in manifest]
    summary(lines)
    log("POOL", f"✅ {len(manifest)} tệp")


def load_manifest():
    path = os.path.join(POOL, "manifest.json")
    if not os.path.isfile(path):
        die("Chưa có pool/manifest.json (bước resolve chưa chạy).")
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


# ───────────────────────── sign (theo SIGN_MODE) ─────────────────────────
def is_macho(path):
    try:
        with open(path, "rb") as fh:
            return fh.read(4) in MACHO_MAGIC
    except OSError:
        return False


def sign_cmd(path, ent):
    if env("SIGN_MODE") == "cert":
        cmd = ["codesign", "-f", "-s", env("SIGN_IDENTITY")]
        if env("SIGN_KEYCHAIN"):
            cmd += ["--keychain", env("SIGN_KEYCHAIN")]
        return cmd + [path]
    return ["ldid", f"-S{ent}" if ent else "-S", path]


def sign_file(path, ent):
    return subprocess.run(sign_cmd(path, ent), text=True, capture_output=True).returncode == 0


def sign_tree(root, ent):
    done = failed = 0
    for cur, dirs, files in os.walk(root):
        for f in files:
            p = os.path.join(cur, f)
            if os.path.islink(p) or not is_macho(p):
                continue
            if sign_file(p, ent):
                done += 1
            else:
                failed += 1
                log("SIGN", f"⚠️ ký lỗi: {os.path.relpath(p, root)}")
    return done, failed


def entitlements_path():
    ent = env("ENTITLEMENTS").strip()
    return under_root(ent) if ent and env("SIGN_MODE") == "fake" else ""


def check_sign_tools():
    mode = env("SIGN_MODE")
    tool = "codesign" if mode == "cert" else "ldid"
    if not shutil.which(tool):
        die(f"Không tìm thấy {tool} trên runner.")
    if mode == "cert" and not env("SIGN_IDENTITY"):
        die("Thiếu SIGN_IDENTITY (bước nhập chứng chỉ chưa chạy?).")


def cmd_sign():
    check_sign_tools()
    ent = entitlements_path()
    manifest, total, bad = load_manifest(), 0, 0
    for it in manifest:
        if it["kind"] == "dylib":
            ok = sign_file(it["path"], ent)
            total, bad = total + (1 if ok else 0), bad + (0 if ok else 1)
        elif it["kind"] in DIR_KINDS.values():
            d, f = sign_tree(it["path"], ent)
            total, bad = total + d, bad + f
        elif it["kind"] == "deb":
            tmp = tempfile.mkdtemp(prefix="pkgsign_")
            run(["dpkg-deb", "-R", it["path"], tmp])
            d, f = sign_tree(tmp, ent)
            if d:
                new = it["path"] + ".new"
                run(["dpkg-deb", "--root-owner-group", "-b", tmp, new])
                os.replace(new, it["path"])
            total, bad = total + d, bad + f
            shutil.rmtree(tmp, ignore_errors=True)
        log("SIGN", f"{it['kind']:<9} {it['name']}")
    label = "chứng chỉ (codesign)" if env("SIGN_MODE") == "cert" else "giả (ldid -S)"
    summary([f"## ✍️ Ký tweak — {label}", f"- Đã ký: **{total}** tệp Mach-O", f"- Lỗi: **{bad}**"])
    if bad:
        log("SIGN", f"⚠️ {bad} tệp ký lỗi (build vẫn tiếp tục)")
    log("SIGN", f"✅ ký {total} tệp")


def sign_ipa_fake(ipa):
    """ldid -S mọi Mach-O trong .app rồi nén lại IPA (Payload ở gốc)."""
    check_sign_tools()
    tmp = tempfile.mkdtemp(prefix="pkgipa_")
    run(["unzip", "-q", "-o", ipa, "-d", tmp])
    payload = os.path.join(tmp, "Payload")
    if not os.path.isdir(payload):
        die("IPA không có thư mục Payload/.")
    done, bad = sign_tree(payload, entitlements_path())
    os.remove(ipa)
    run(["zip", "-qry", ipa, "Payload"], cwd=tmp)
    shutil.rmtree(tmp, ignore_errors=True)
    log("SIGN", f"IPA ký giả: {done} tệp, lỗi {bad}")
    return done, bad


def sign_ipa_cert(ipa):
    """Ký lại toàn bộ IPA bằng chứng chỉ + mobileprovision (fastlane resign, gọi codesign bên dưới)."""
    for key in ("SIGN_IDENTITY", "SIGN_PROFILE"):
        if not env(key):
            die(f"Thiếu {key} (bước nhập chứng chỉ chưa chạy?).")
    if not shutil.which("fastlane"):
        die("Không tìm thấy fastlane trên runner.")
    cmd = ["fastlane", "run", "resign", f"ipa:{ipa}", f"signing_identity:{env('SIGN_IDENTITY')}",
           f"provisioning_profile:{env('SIGN_PROFILE')}"]
    if env("SIGN_KEYCHAIN"):
        cmd.append(f"keychain_path:{env('SIGN_KEYCHAIN')}")
    if env("APP_NAME").strip():
        cmd.append(f"display_name:{env('APP_NAME')}")
    if env("BUNDLE_ID").strip():
        cmd.append(f"bundle_id:{env('BUNDLE_ID')}")
    run(cmd)


# ───────────────────────── đọc IPA / .deb: tên, phiên bản, "có gì mới" ─────────────────────────
VN_TZ = timezone(timedelta(hours=7))
ARCH_ECO = {"iphoneos-arm64": "rootless", "iphoneos-arm": "rootful", "iphoneos-arm64e": "roothide"}
SKIP_INFO = ("🗓️", "🧩")        # dòng thông tin của tweak đã có chỗ khác trong ghi chú (ngày phát hành, hệ sinh thái)


def today():
    return datetime.now(VN_TZ).strftime("%d/%m/%Y")     # hiển thị dd/mm/yyyy (cùng kiểu mọi tin/ghi chú)


def ipa_info(path):
    """Info.plist của .app trong IPA -> {'name','version','bundle'}; {} nếu không đọc được (không cần PlistBuddy)."""
    try:
        with zipfile.ZipFile(path) as z:
            plists = sorted((n for n in z.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", n)), key=len)
            if not plists:
                return {}
            data = plistlib.loads(z.read(plists[0]))
    except Exception:
        return {}
    return {"name": str(data.get("CFBundleDisplayName") or data.get("CFBundleName") or "").strip(),
            "version": str(data.get("CFBundleShortVersionString") or data.get("CFBundleVersion") or "").strip(),
            "bundle": str(data.get("CFBundleIdentifier") or "").strip(),
            "min_os": str(data.get("MinimumOSVersion") or "").strip()}


def _decompress(name, blob):
    if name.endswith(".gz"):
        return gzip.decompress(blob)
    if name.endswith(".xz"):
        return lzma.decompress(blob)
    if name.endswith(".bz2"):
        return bz2.decompress(blob)
    if name.endswith(".zst"):
        r = subprocess.run(["zstd", "-dc"], input=blob, capture_output=True)
        if r.returncode != 0:
            raise ValueError("không giải nén được control.tar.zst")
        return r.stdout
    return blob


def parse_control(text):
    """control (RFC822 gập dòng) -> dict. Dòng nối tiếp bỏ 1 khoảng trắng đầu; ' .' thành dòng trống."""
    fields, key = {}, None
    for line in text.splitlines():
        if line[:1] in (" ", "\t") and key:
            fields[key] += "\n" + ("" if line.strip() == "." else line[1:])
        elif ":" in line:
            key, _, val = line.partition(":")
            key = key.strip()
            fields[key] = val.strip()
    return fields


def _deb_control_py(path):
    """Đọc thẳng từ file ar (gz/xz/bz2; zst cần lệnh zstd)."""
    try:
        with open(path, "rb") as fh:
            if fh.read(8) != b"!<arch>\n":
                return {}
            blob = name = None
            while True:
                hdr = fh.read(60)
                if len(hdr) < 60:
                    return {}
                member, size = hdr[:16].decode("ascii", "replace").strip().rstrip("/"), int(hdr[48:58])
                if member.startswith("control.tar"):
                    name, blob = member, fh.read(size)
                    break
                fh.seek(size + size % 2, 1)
        with tarfile.open(fileobj=io.BytesIO(_decompress(name, blob))) as tf:
            for m in tf.getmembers():
                if m.isfile() and os.path.basename(m.name) == "control":
                    return parse_control(tf.extractfile(m).read().decode("utf-8", "replace"))
    except Exception:
        return {}
    return {}


def deb_control(path):
    """Các trường control của .deb; {} nếu lỗi. Ưu tiên đọc thẳng; .deb nén zstd (do dpkg-deb ở bước ký đóng lại) thì nhờ dpkg-deb -f."""
    c = _deb_control_py(path)
    if c or not shutil.which("dpkg-deb"):
        return c
    r = subprocess.run(["dpkg-deb", "-f", path], capture_output=True, text=True)
    return parse_control(r.stdout) if r.returncode == 0 else {}


def parse_update_block(desc):
    """Khối 'Cập nhật tự động' trong Description (deb_desc.py ghi) -> (sections, info).
    sections = [[nhãn, [mục...]]] (✨ Tính năng mới, 🐞 Sửa lỗi...), info = các dòng thông tin (📌 Hỗ trợ tốt nhất...)."""
    lines = desc.splitlines()
    idx = next((i for i, l in enumerate(lines) if deb_desc.MARKER in l), None)
    if idx is None:
        return [], []
    groups = []
    for raw in lines[idx + 2:]:                         # idx+1 là dòng '<Tweak> v<ver> — <ngày>'
        s = raw.strip()
        if not s or s == "…":
            continue
        if s.startswith("•") and groups:
            groups[-1][1].append(s.lstrip("•").strip())
        else:
            groups.append([s, []])
    return [g for g in groups if g[1]], [g[0] for g in groups if not g[1]]


def read_tweaks(manifest):
    """Tweak trong bể -> [{name, version, package, eco, sections, info, file}]. .deb gom theo (gói, phiên bản)."""
    out, seen = [], {}
    for m in manifest:
        if m.get("kind") == "deb":
            c = deb_control(m["path"])
            pkg = c.get("Package", "")
            name = c.get("Name") or pkg or os.path.splitext(m["name"])[0]
            ver, eco = c.get("Version", ""), ARCH_ECO.get(c.get("Architecture", ""), "")
            key = (pkg or name, ver)
            if key in seen:
                if eco and eco not in seen[key]["eco"]:
                    seen[key]["eco"].append(eco)
                continue
            sections, info = parse_update_block(c.get("Description", ""))
            seen[key] = {"name": name, "version": ver, "package": pkg, "eco": [eco] if eco else [],
                         "sections": sections, "info": info, "file": m["name"]}
            out.append(seen[key])
        elif m.get("kind") == "dylib":
            out.append({"name": os.path.splitext(m["name"])[0], "version": "", "package": "", "eco": [],
                        "sections": [], "info": [], "file": m["name"]})
    return out


# ───────────────────────── make (đầu ra) ─────────────────────────
def cyan_flag_args(raw):
    """Cờ cyan/cgen dạng argv. 'f' (nhận danh sách tệp) phải nằm cuối: -uwe -> ['-uwef']."""
    toks = (raw or "").split()
    if not toks:
        return ["-f"]
    toks = [t if t.startswith("-") else "-" + t for t in toks]
    if not any("f" in t[1:] for t in toks):
        toks[-1] += "f"
    return toks


def ver_text(ver):
    """'21.51.1' -> 'v21.51.1'; 'run12' (không biết phiên bản) -> '#12'."""
    if not ver:
        return ""
    return f"#{ver[3:]}" if re.fullmatch(r"run\d+", ver) else f"v{ver}"


def tweak_label(t):
    return t["name"] + (f" v{t['version']}" if t["version"] else "")


def build_notes(name, ver, bundle, tweaks, made, date):
    """Ghi chú phát hành: app + tweak đã tiêm + ngày + 'có gì mới' của từng tweak. Không lặp tiêu đề (tiêu đề Release đã là tên app) và không liệt kê tệp (Release tự hiện)."""
    lines = [f"📱 Ứng dụng: {name}" + (f" {ver_text(ver)}" if ver else "") + (f" ({bundle})" if bundle else "")]
    if tweaks:
        lines.append("🧩 Tweak đã tiêm: " + ", ".join(tweak_label(t) + (f" ({'/'.join(t['eco'])})" if t["eco"] else "") for t in tweaks))
    lines.append(f"🗓️ Phát hành: {date}")
    for t in tweaks:
        info = [i for i in t["info"] if not i.startswith(SKIP_INFO)]
        if not t["sections"] and not info:
            continue
        lines += ["", f"▸ {tweak_label(t)}"]
        for label, items in t["sections"]:
            lines.append(label)
            lines += [f"- {x}" for x in items]
        lines += info
    lines += ["", f"Đóng gói tự động · Package #{env('GITHUB_RUN_NUMBER', '0')}"]
    return "\n".join(lines).strip()[:6000] + "\n"


def write_release_meta(name, ver, manifest, made, bundle="", orig_name="", min_os=""):
    """Ghi tiêu đề + ghi chú + RELEASE_META.json vào dist/ cho bước Phát hành (publish.py) và Telegram.
    Các tệp này KHÔNG nằm trong danh sách tệp phát hành. Meta đi theo artifact nên không mất như job output."""
    set_output("pub_name", name)
    set_output("pub_ver", ver)
    tweaks, date = read_tweaks(manifest), today()
    title = f"{name} {ver_text(ver)}".strip()
    meta = {"schema": 1, "name": name, "version": ver, "bundle_id": bundle, "original_name": orig_name or name,
            "date": date, "title": title, "run": env("GITHUB_RUN_NUMBER", "0"), "min_os": min_os,
            "files": [os.path.basename(p) for p in made],
            "tweaks": [{"name": t["name"], "version": t["version"], "package": t["package"], "ecosystem": "/".join(t["eco"]),
                        "file": t["file"], "sections": t["sections"], "info": t["info"]} for t in tweaks]}
    with open(os.path.join(DIST, "RELEASE_TITLE.txt"), "w", encoding="utf-8") as fh:
        fh.write(title + "\n")
    with open(os.path.join(DIST, "RELEASE_NOTES.md"), "w", encoding="utf-8") as fh:
        fh.write(build_notes(name, ver, bundle, tweaks, made, date))
    with open(os.path.join(DIST, "RELEASE_META.json"), "w", encoding="utf-8") as fh:
        json.dump(meta, fh, ensure_ascii=False, indent=1)


def cmd_make():
    manifest = load_manifest()
    os.makedirs(DIST, exist_ok=True)
    run_no = env("GITHUB_RUN_NUMBER", "0")
    ipa_src = env("IPA_PATH") or "app.ipa"
    info = ipa_info(ipa_src) if flag("OUT_IPA") and os.path.isfile(ipa_src) else {}
    tweaks = read_tweaks(manifest)
    solo = tweaks[0] if len(tweaks) == 1 else None
    # Tên: ô Tên app mới > tên trong IPA > (không IPA, đúng 1 tweak) tên tweak > 'Tweaks'
    name = env("APP_NAME").strip() or info.get("name") or (solo["name"] if solo else "") or "Tweaks"
    ver = info.get("version") or env("APP_VERSION").strip()
    if not ver and not flag("OUT_IPA") and solo:
        ver = solo["version"]
    ver = safe_name(ver, "") if ver else ""
    base = file_base(name, "Tweaks")
    stem = f"{base}_v{ver}" if ver else f"{base}_run{run_no}"
    bundle = env("BUNDLE_ID").strip() or info.get("bundle", "")
    files = [m["path"] for m in manifest]
    made = []

    name_args = (["-n", env("APP_NAME")] if env("APP_NAME").strip() else []) + \
                (["-b", env("BUNDLE_ID")] if env("BUNDLE_ID").strip() else [])

    if flag("OUT_IPA"):
        out = os.path.join(DIST, f"{stem}.ipa")
        if files:
            run(["cyan", "-i", ipa_src, "-o", out] + cyan_flag_args(env("CYAN_FLAGS")) + files + name_args)
        else:                                   # token 'none': giữ nguyên IPA, chỉ ký lại
            shutil.copy2(ipa_src, out)
        mode = env("SIGN_MODE", "none")
        if mode == "fake":
            sign_ipa_fake(out)
        elif mode == "cert":
            sign_ipa_cert(out)
        made.append(out)

    if flag("OUT_CYAN"):
        out = os.path.join(DIST, f"{stem}.cyan")
        run(["cgen"] + cyan_flag_args(env("CYAN_FLAGS")) + files + name_args + ["-o", out])
        made.append(out)

    if flag("OUT_TF"):
        stage = tempfile.mkdtemp(prefix="pkgtf_")
        for m in manifest:
            if m["kind"] == "dylib":
                shutil.copy2(m["path"], stage)
            elif m["kind"] == "bundle":
                shutil.copytree(m["path"], os.path.join(stage, m["name"]), symlinks=True, dirs_exist_ok=True)
            elif m["kind"] == "deb":
                tmp = tempfile.mkdtemp(prefix="pkgdeb_")
                run(["dpkg-deb", "-x", m["path"], tmp])
                for cur, dirs, fs in os.walk(tmp):
                    for d in list(dirs):
                        if d.endswith(".bundle"):
                            shutil.copytree(os.path.join(cur, d), os.path.join(stage, d), symlinks=True, dirs_exist_ok=True)
                            dirs.remove(d)
                    for f in fs:
                        if f.endswith(".dylib") and not os.path.islink(os.path.join(cur, f)):
                            shutil.copy2(os.path.join(cur, f), stage)
                shutil.rmtree(tmp, ignore_errors=True)
        if not os.listdir(stage):
            log("MAKE", "⚠️ TrollFools: không có dylib/bundle nào để đóng gói")
        else:
            out = shutil.make_archive(os.path.join(DIST, f"TrollFools_{stem}"), "zip", stage)
            made.append(out)

    if flag("OUT_DEB"):
        stage = tempfile.mkdtemp(prefix="pkgdebzip_")
        for m in manifest:
            if m["kind"] in ("deb", "dylib"):
                shutil.copy2(m["path"], stage)
        if not os.listdir(stage):
            log("MAKE", "⚠️ DEB/dylib: pool không có .deb hay .dylib")
        else:
            out = shutil.make_archive(os.path.join(DIST, f"{stem}_debs"), "zip", stage)
            made.append(out)

    if not made:
        die("Không tạo được đầu ra nào.")
    set_output("release_name", f"{name} ({run_no})")
    write_release_meta(name, ver or f"run{run_no}", manifest, made, bundle=bundle, orig_name=info.get("name", ""), min_os=info.get("min_os", ""))
    lines = ["## 📦 Đầu ra", "", f"**{name}** {ver_text(ver)}".rstrip() + (f" · `{bundle}`" if bundle else ""), "",
             "| Tệp | Dung lượng |", "|-----|-----------|"]
    for p in made:
        lines.append(f"| `{os.path.basename(p)}` | {os.path.getsize(p) / 1048576:.1f} MB |")
    if tweaks:
        lines += ["", "Tweak đã tiêm: " + ", ".join(f"`{tweak_label(t)}`" for t in tweaks)]
    summary(lines)
    for p in made:
        log("MAKE", f"✅ {os.path.basename(p)}")


COMMANDS = {"plan": cmd_plan, "resolve": cmd_resolve, "sign": cmd_sign, "make": cmd_make, "xcode": cmd_xcode, "android": cmd_android,
            "version": lambda: print(__version__)}

if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in COMMANDS:
        sys.exit("Dùng: package_engine.py {" + "|".join(COMMANDS) + "}")
    if env("MODE") != "xcode":        # chế độ xcode: plan_xcode tự đọc ô thô để chặn ô sai
        apply_options()
        check_extra_links()       # phải chạy trước apply_preset (preset tự thêm repo:/none vào TOKENS)
        apply_preset()
    COMMANDS[sys.argv[1]]()
