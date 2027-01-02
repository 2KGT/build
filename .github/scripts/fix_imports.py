#!/usr/bin/env python3
# version: 1.0.0 | 2026-12-29
# Làm cho các header dump được Tweak #import trực tiếp có thể biên dịch. Chỉ sửa bản trên runner lúc build,
# KHÔNG commit, nên headers/ trong repo (chuẩn so sánh của hooks.py) giữ nguyên.
# Dùng: fix_imports.py <thư mục dự án>
import os, re, shlex, subprocess, sys, tempfile

CC = shlex.split(os.environ.get("HEADER_CC", "xcrun --sdk iphoneos clang"))
FLAGS = ["-fsyntax-only", "-x", "objective-c", "-fobjc-arc", "-arch", "arm64", "-ferror-limit=0"]
SRC = (".x", ".xm", ".xi", ".xmi", ".m", ".mm", ".h")
RE_IMPORT = re.compile(r'^\s*#\s*(?:import|include)\s*["<]([^">]+)[">]', re.M)
RE_CLASS = re.compile(r"^@interface\s+(\w+)\b(?!\s*\()", re.M)
RE_PROTO = re.compile(r"^@protocol\s+(\w+)\s*(?:<[^>]*>)?\s*$", re.M)
SYSTEM = re.compile(r"^(NS|UI|CA|AV|WK|MK|SK|PH|CL|MTK?|UN|AS)[A-Z]")
NOT_CLASS = re.compile(r"^(BOOL|SEL|IMP|Class|NSInteger|NSUInteger|NSRange|NSZone|unichar|(CG|CF|CT|CM|CV)\w+)$")
MARK = "// [fiximport]"


def read(p):
    with open(p, encoding="utf-8", errors="ignore") as f:
        return f.read()


def write(p, t):
    with open(p, "w", encoding="utf-8") as f:
        f.write(t)


def direct_imports(proj):
    """Header trong headers/<dump>/ được mã nguồn dự án import (trừ Bridge.h)."""
    found = []
    for root, dirs, names in os.walk(proj):
        dirs[:] = [d for d in dirs if d not in (".theos", "obj", "packages", "headers")]
        for n in names:
            if not n.endswith(SRC):
                continue
            for inc in RE_IMPORT.findall(read(os.path.join(root, n))):
                parts = inc.split("/")
                if len(parts) < 2 or parts[-1] == "Bridge.h":
                    continue
                path = os.path.join("headers", parts[-2], parts[-1])
                if os.path.isfile(path) and path not in found:
                    found.append(path)
    return found


def index(folder):
    classes, protos = {}, {}
    for n in sorted(os.listdir(folder)):
        if not n.endswith(".h") or n == "Bridge.h":
            continue
        text = read(os.path.join(folder, n))
        for c in RE_CLASS.findall(text):
            classes.setdefault(c, n)
        for p in RE_PROTO.findall(text):
            protos.setdefault(p, n)
    return classes, protos


def prepare(path, idx, done):
    """Thêm import lớp cha/protocol và khai báo trước cho kiểu được dùng (đệ quy)."""
    if path in done:
        return
    done.add(path)
    folder, name = os.path.split(path)
    if folder not in idx:
        idx[folder] = index(folder)
    classes, protos = idx[folder]
    text = read(path)
    if MARK in text:
        return
    imports, stubs, fwd_p = [], [], set()

    def need(table, key):
        if table.get(key) and table[key] != name:
            imports.append(table[key])
            prepare(os.path.join(folder, table[key]), idx, done)
        return key in table

    def interface(m):
        head, sup, adopted = m.group(1), m.group(2), m.group(3)
        if sup and not need(classes, sup) and not SYSTEM.match(sup):
            stubs.append(f"@interface {sup} : NSObject\n@end")
        if adopted is None:
            return head
        keep = [p.strip() for p in adopted.split(",") if need(protos, p.strip()) or SYSTEM.match(p.strip())]
        return head + (f" <{', '.join(keep)}>" if keep else "")

    text = re.sub(r"^(@interface\s+\w+\s*(?::\s*(\w+))?(?:\s*\(\w*\))?)(?:\s*<([^>]*)>)?", interface, text, flags=re.M)
    body = "\n".join(l for l in text.split("\n") if not l.startswith(("@class", "@protocol", "@interface", "//")))
    structs = set(re.findall(r"\b(?:struct|union)\s+(\w+)", body))
    used = set(re.findall(r"\b([A-Z]\w+)\s*(?:<[^>()]*>)?\s*\*", body))
    used = sorted(c for c in used - structs if not NOT_CLASS.match(c))
    for group in re.findall(r"(?:\bid|\*)?\s*<([A-Za-z_][\w, ]*)>", body):
        fwd_p.update(p.strip() for p in group.split(",") if p.strip() in protos)
    head = [MARK, "#pragma once", "#import <Foundation/Foundation.h>", "#import <UIKit/UIKit.h>"]
    head += [f'#import "{h}"' for h in dict.fromkeys(imports)]
    if used:
        head.append(f"@class {', '.join(used)};")
    if fwd_p:
        head.append(f"@protocol {', '.join(sorted(fwd_p))};")
    write(path, "\n".join(head + stubs) + "\n" + text)


def compile_all(headers):
    with tempfile.NamedTemporaryFile("w", suffix=".m", delete=False) as f:
        f.write("".join(f'#import "{os.path.abspath(h)}"\n' for h in headers))
    r = subprocess.run(CC + FLAGS + [f.name], capture_output=True, text=True)
    os.unlink(f.name)
    return r.returncode, r.stderr


def disable(errors):
    """Bọc #if 0 quanh đúng dòng khai báo gây lỗi. Trả về danh sách dòng đã tắt."""
    by_file = {}
    for path, line in errors:
        by_file.setdefault(path, set()).add(line)
    off = []
    for path, nums in by_file.items():
        lines = read(path).split("\n")
        for n in sorted(nums, reverse=True):
            src = lines[n - 1].strip() if 0 < n <= len(lines) else ""
            member = src.startswith(("-", "+", "@property")) or (src.endswith(";") and not src.startswith(("@", "#", "}")))
            if member:
                lines[n - 1:n] = ["#if 0", lines[n - 1], "#endif"]
                off.append(f"{os.path.relpath(path)}: `{src}`")
        write(path, "\n".join(lines))
    return off


def report(lines):
    print("\n".join(lines))
    out = os.environ.get("GITHUB_STEP_SUMMARY")
    if out:
        with open(out, "a", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")


def main(proj):
    headers = direct_imports(proj)
    if not headers:
        print(f"{proj}: không #import trực tiếp header dump nào — bỏ qua.")
        return 0
    idx, done = {}, set()
    for h in headers:
        prepare(h, idx, done)
    off, root = [], os.path.abspath("headers") + os.sep
    for _ in range(10):
        code, err = compile_all(headers)
        if code == 0:
            report([f"### 🧩 Header import trực tiếp: {len(headers)} file biên dịch được"]
                   + [f"- Đã tắt khai báo lỗi {x}" for x in off])
            return 0
        errs = [(os.path.abspath(p), int(n)) for p, n in re.findall(r"^(.+?):(\d+):\d+: (?:fatal )?error:", err, re.M)]
        fixed = disable([e for e in errs if e[0].startswith(root)])
        if not fixed:
            break
        off += fixed
    report(["### ⛔ Header import trực tiếp vẫn lỗi", "```"]
           + [l for l in err.split("\n") if "error:" in l][:20] + ["```"])
    print("::error::Header dump được import không biên dịch được — xem tóm tắt")
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
