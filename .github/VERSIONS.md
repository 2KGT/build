<!-- TỰ ĐỘNG TẠO bởi scripts/versions.py — đừng sửa tay. Muốn đổi số: sửa dòng `version:` đầu từng file. -->
# Phiên bản hệ thống build

## Hiện tại

| File | Phiên bản | Ngày | Mô tả |
|------|-----------|------|-------|
| `scripts/build_engine.py` | **2.3.0** | 2026-12-12 | không bỏ upstream khi lỗi không phải do make (đóng gói/xuất file) \| 2.2.0: nhận thêm hệ sinh thái roothide; build nhiều hệ sinh thái (INPUT_ECO), tự soạn mô tả/ghi chú (INPUT_NOTES → control tạm thời + RELEASE_NOTES.md), xuất has_dylib/ecosystems/release_title |
| `scripts/changelog.py` | _chưa đánh số_ | — | — |
| `scripts/clean.py` | _chưa đánh số_ | — | — |
| `scripts/deb_desc.py` | **1.0.0** | 2026-11-13 | soạn mô tả + ghi chú phiên bản tự động (sửa lỗi / tính năng / chú ý / hỗ trợ tốt nhất) cho .deb, Release, Sileo, Telegram |
| `scripts/engine_core.py` | **2.4.0** | 2026-12-12 | sửa tên .deb rootful bị thiếu kiến trúc (_.deb): chuẩn hoá Architecture + tên <id>_<ver>_<arch>.deb; .dylib đặt tên <id>_<ver>_iphoneos.dylib; MAKE_FAILED để phân biệt lỗi biên dịch \| 2.3.0: thêm Roothide (iphoneos-arm64e); chọn nhiều loại thì loại nào dự án không hỗ trợ bị bỏ qua + cảnh báo, tự soạn mô tả vào control tạm thời, thu .dylib; không đổi cách gọi cũ |
| `scripts/header_tools.py` | _chưa đánh số_ | — | — |
| `scripts/hooks.py` | **1.2.0** | 2026-11-06 | list-dumps/latest-dump (tự chọn thư mục), dựng fingerprint từ lịch sử git, báo tên dump sai kèm danh sách hợp lệ, check-all xuất broken/broken_dumps |
| `scripts/modules/bilibili_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/fb_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/instagram_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/spotify_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/tiktok_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/twitter_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/yt_handler.py` | **1.1.0** | 2026-11-06 | thêm HEADER_DIRS (dump của người dùng) để hooks.py nối dự án YouTube với headers/YouTubeHeader |
| `scripts/package_engine.py` | **2.6.0** | 2026-12-12 | Bộ tweak = None (ô 2️⃣ trống) → chỉ ký lại IPA, không dừng nữa; kiểm tra link IPA (thiếu/hỏng thì dừng) ngay ở bước lập kế hoạch \| 2.5.0: ô Bộ tweak dùng "None"; CLEAN_BUILD cho dự án tự biên dịch; ghi chú phát hành (NOTES → release_notes.md); lệnh notify gửi Telegram (tin + IPA/tệp dist/) |
| `scripts/plan.py` | **1.1.1** | 2026-11-13 | khôi phục: chỉ đổi <Dự án>/control mới kích hoạt build khi push (sửa file Logos/xoá file KHÔNG tự build) |
| `scripts/publish.py` | **2.0.0** | 2026-11-15 | CHỈ CHUYỂN HÀNG theo hàng đợi deb → dylib → Release tới đúng địa chỉ; phân loại/đặt kệ do repo Sileo (intake.py) làm |
| `scripts/setup_theos.py` | _chưa đánh số_ | — | — |
| `scripts/tgbot.py` | **1.1.0** | 2026-11-13 | gửi cả .deb và .dylib; nội dung tin lấy từ RELEASE_NOTES.md; hiện liên kết Release / trạng thái đẩy lên repo Sileo |
| `scripts/upstream.py` | _chưa đánh số_ | — | — |
| `scripts/versions.py` | **1.0.0** | 2026-11-06 | tự dựng VERSIONS.md từ dòng version trong file + git log; cảnh báo quên tăng số |
| `tweaks.catalog.json` | **1.1.0** | 2026-11-06 | chia tweak bên thứ ba thành gói video/ui/khac |

File _chưa đánh số_ sẽ được ghi số ở lần sửa tiếp theo của chính file đó.

## Lịch sử đổi phiên bản

| Ngày | File | Phiên bản | Ghi chú | Commit |
|------|------|-----------|---------|--------|
| 2026-12-12 | `scripts/package_engine.py` | 2.5.1 | 'Tự chọn' để trống ô 2️⃣ mà đã chọn Ký → tự hiểu là 'Chỉ ký lại IPA' (không cần gõ none) \| 2.5.0: ô Bộ tweak dùng "None"; CLEAN_BUILD cho dự án tự biên dịch; ghi chú phát hành (NOTES → release_notes.md); lệnh notify gửi Telegram (tin + IPA/tệp dist/) | `763dc64` |
| 2026-12-12 | `scripts/package_engine.py` | 2.6.0 | Bộ tweak = None (ô 2️⃣ trống) → chỉ ký lại IPA, không dừng nữa; kiểm tra link IPA (thiếu/hỏng thì dừng) ngay ở bước lập kế hoạch \| 2.5.0: ô Bộ tweak dùng "None"; CLEAN_BUILD cho dự án tự biên dịch; ghi chú phát hành (NOTES → release_notes.md); lệnh notify gửi Telegram (tin + IPA/tệp dist/) | `6397380` |
| 2026-12-12 | `scripts/engine_core.py` | 2.3.0 | thêm Roothide (iphoneos-arm64e); chọn nhiều loại thì loại nào dự án không hỗ trợ bị bỏ qua + cảnh báo, tự soạn mô tả vào control tạm thời, thu .dylib; không đổi cách gọi cũ | `bdc96d2` |
| 2026-12-12 | `scripts/engine_core.py` | 2.4.0 | sửa tên .deb rootful bị thiếu kiến trúc (_.deb): chuẩn hoá Architecture + tên <id>_<ver>_<arch>.deb; .dylib đặt tên <id>_<ver>_iphoneos.dylib; MAKE_FAILED để phân biệt lỗi biên dịch \| 2.3.0: thêm Roothide (iphoneos-arm64e); chọn nhiều loại thì loại nào dự án không hỗ trợ bị bỏ qua + cảnh báo, tự soạn mô tả vào control tạm thời, thu .dylib; không đổi cách gọi cũ | `53acc54` |
| 2026-12-12 | `scripts/build_engine.py` | 2.2.0 | nhận thêm hệ sinh thái roothide; build nhiều hệ sinh thái (INPUT_ECO), tự soạn mô tả/ghi chú (INPUT_NOTES → control tạm thời + RELEASE_NOTES.md), xuất has_dylib/ecosystems/release_title | `bdc96d2` |
| 2026-12-12 | `scripts/build_engine.py` | 2.3.0 | không bỏ upstream khi lỗi không phải do make (đóng gói/xuất file) \| 2.2.0: nhận thêm hệ sinh thái roothide; build nhiều hệ sinh thái (INPUT_ECO), tự soạn mô tả/ghi chú (INPUT_NOTES → control tạm thời + RELEASE_NOTES.md), xuất has_dylib/ecosystems/release_title | `53acc54` |
| 2026-12-11 | `tweaks.catalog.json` | 1.1.0 (lần đầu) | chia tweak bên thứ ba thành gói video/ui/khac | `c41914a` |
| 2026-12-11 | `scripts/versions.py` | 1.0.0 (lần đầu) | tự dựng VERSIONS.md từ dòng version trong file + git log; cảnh báo quên tăng số | `c41914a` |
| 2026-12-11 | `scripts/tgbot.py` | 1.1.0 (lần đầu) | gửi cả .deb và .dylib; nội dung tin lấy từ RELEASE_NOTES.md; hiện liên kết Release / trạng thái đẩy lên repo Sileo | `c41914a` |
| 2026-12-11 | `scripts/publish.py` | 2.0.0 (lần đầu) | CHỈ CHUYỂN HÀNG theo hàng đợi deb → dylib → Release tới đúng địa chỉ; phân loại/đặt kệ do repo Sileo (intake.py) làm | `c41914a` |
| 2026-12-11 | `scripts/plan.py` | 1.1.1 (lần đầu) | khôi phục: chỉ đổi <Dự án>/control mới kích hoạt build khi push (sửa file Logos/xoá file KHÔNG tự build) | `c41914a` |
| 2026-12-11 | `scripts/package_engine.py` | 2.2.1 (lần đầu) | Sửa cảnh báo danh sách preset để nhận Package.yaml và giữ đúng tên dự án trong repo | `c41914a` |
| 2026-12-11 | `scripts/package_engine.py` | 2.3.0 | thêm chức năng Build Xcode → IPA (MODE=xcode, lệnh xcode); plan chặn ô không thuộc chức năng đã chọn | `2fd9ef5` |
| 2026-12-11 | `scripts/package_engine.py` | 2.4.0 | Build Xcode: tự nâng version (VER_TYPE, cùng kiểu tweaks.yml) theo mục "version" trong xcode.json; plan kiểm đếm trước, xcode ghi + báo file để commit | `72355cd` |
| 2026-12-11 | `scripts/package_engine.py` | 2.5.0 | ô Bộ tweak dùng "None"; CLEAN_BUILD cho dự án tự biên dịch; ghi chú phát hành (NOTES → release_notes.md); lệnh notify gửi Telegram (tin + IPA/tệp dist/) | `7d1b4e6` |
| 2026-12-11 | `scripts/modules/yt_handler.py` | 1.1.0 (lần đầu) | thêm HEADER_DIRS (dump của người dùng) để hooks.py nối dự án YouTube với headers/YouTubeHeader | `c41914a` |
| 2026-12-11 | `scripts/hooks.py` | 1.2.0 (lần đầu) | list-dumps/latest-dump (tự chọn thư mục), dựng fingerprint từ lịch sử git, báo tên dump sai kèm danh sách hợp lệ, check-all xuất broken/broken_dumps | `c41914a` |
| 2026-12-11 | `scripts/engine_core.py` | 2.1.0 (lần đầu) | build nhiều hệ sinh thái (Rootless/Rootful/Dylib), tự soạn mô tả vào control tạm thời, thu .dylib; không đổi cách gọi cũ | `c41914a` |
| 2026-12-11 | `scripts/deb_desc.py` | 1.0.0 (lần đầu) | soạn mô tả + ghi chú phiên bản tự động (sửa lỗi / tính năng / chú ý / hỗ trợ tốt nhất) cho .deb, Release, Sileo, Telegram | `c41914a` |
| 2026-12-11 | `scripts/build_engine.py` | 2.1.0 (lần đầu) | build nhiều hệ sinh thái (INPUT_ECO), tự soạn mô tả/ghi chú (INPUT_NOTES → control tạm thời + RELEASE_NOTES.md), xuất has_dylib/ecosystems/release_title | `c41914a` |

## Quy ước

- `MAJOR`: đổi ô nhập hoặc cách file nối với file khác. `MINOR`: thêm tính năng tương thích. `PATCH`: sửa lỗi.
- Chỉ file được sửa mới tăng số. Workflow cảnh báo nếu file bị sửa mà số không đổi.
- Workflow ghi rõ engine tối thiểu (`REQUIRES_ENGINE`) và dừng sớm ở bước `plan` nếu thiếu.
- Workflow chỉ dùng một đuôi: `.yml`.
