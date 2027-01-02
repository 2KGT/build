<!-- TỰ ĐỘNG TẠO bởi scripts/versions.py — đừng sửa tay. Muốn đổi số: sửa dòng `version:` đầu từng file. -->
# Phiên bản hệ thống build

## Hiện tại

| File | Phiên bản | Ngày | Mô tả |
|------|-----------|------|-------|
| `ISSUE_TEMPLATE/bug_report.yml` | _chưa đánh số_ | — | — |
| `ISSUE_TEMPLATE/config.yml` | _chưa đánh số_ | — | — |
| `ISSUE_TEMPLATE/feature_request.yml` | _chưa đánh số_ | — | — |
| `scripts/build_engine.py` | **2.5.0** | 2027-01-02 | tự đóng gói chức năng cập nhật vào mọi dự án: chép KyicUpdate.h + KyicUpdateAuto.x (tự kiểm tra khi mở app) và thêm file vào Makefile (wildcard hay liệt kê thủ công đều được; KYIC_AUTO_UPDATE=false để tắt) |
| `scripts/changelog.py` | _chưa đánh số_ | — | — |
| `scripts/clean.py` | **1.3.0** | 2026-12-15 | DÙNG CHUNG — file GIỐNG HỆT ở repo build và repo kho; thêm chức năng 3 (RUN_CLEAN_PAGES): xoá lịch sử Pages (runs 'pages build and deployment' + Deployments github-pages cũ, giữ bản đang chạy) |
| `scripts/deb_desc.py` | **1.1.1** | 2026-12-31 | sửa dòng 'Hỗ trợ tốt nhất' lặp YouTube ở dự án khác: bundle ID khớp trọn từ (YouTube Music không còn bị nhận là YouTube), tên hiển thị 'YouTube Music' |
| `scripts/engine_core.py` | **2.5.0** | 2026-12-30 | ép version đã nâng vào make (PACKAGE_VERSION) và dừng build nếu .deb ra khác version (Makefile cố định PACKAGE_VERSION làm ô 'Nâng version' không có tác dụng) |
| `scripts/fix_imports.py` | **1.0.0** | 2026-12-29 | — |
| `scripts/gemini.py` | **1.0.0** | 2026-12-15 | DÙNG CHUNG — file này GIỐNG HỆT ở repo build và repo kho (2KGT.github.io) |
| `scripts/header_tools.py` | _chưa đánh số_ | — | — |
| `scripts/hooks.py` | **1.4.0** | 2026-12-29 | không đổi tên class nếu class mới thiếu method đang hook hoặc fingerprint quá nhỏ; nhớ selector đã mất qua nhiều lần dump; xuất nodump; báo đường dẫn file đầy đủ \| 1.3.0 \| đọc @protocol trong header (method khai báo ở protocol không còn bị coi là "chưa kiểm chứng"); sửa re.split maxsplit; trước đó:  list-dumps/latest-dump (tự chọn thư mục), dựng fingerprint từ lịch sử git, báo tên dump sai kèm danh sách hợp lệ, check-all xuất broken/broken_dumps |
| `scripts/logs.py` | **2.4.1** | 2026-12-26 | tab Đồ thị/Cây dùng emoji 🎄/📚; thêm nút thả toàn bộ cây (⌄⌄) cạnh thanh trượt; thanh Giãn cách chỉ còn khung trượt (bỏ icon, −, +); Vừa khung chỉ hiện ở tab Đồ thị |
| `scripts/main.py` | **1.0.0** | 2026-12-17 | điều hướng repo build: `main.py docs` = tự gán version + dựng docs/ (VERSIONS.md, info.md, tree.html, CHANGELOG.md) + commit/push; thay ~70 dòng shell trong tweaks.yaml |
| `scripts/modules/bilibili_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/fb_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/instagram_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/spotify_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/tiktok_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/twitter_handler.py` | _chưa đánh số_ | — | — |
| `scripts/modules/yt_handler.py` | **1.2.0** | 2026-12-31 | bỏ qua dự án YouTube Music (bundle ID chứa chuỗi của YouTube) |
| `scripts/modules/ytmusic_handler.py` | **1.1.0** | 2026-12-30 | tự nối headers/YouTubeMusicHeader vào dự án trước khi build |
| `scripts/notify.py` | **2.5.1** | 2027-01-03 | tin đóng gói nhận cả .apk |
| `scripts/package_engine.py` | **3.3.0** | 2027-01-03 | thêm chức năng Build Android → APK (plan_android, cmd_android: zipalign + apksigner, ký debug/keystore) |
| `scripts/plan.py` | **1.2.1** | 2026-12-16 | đổi tên lựa chọn 'All' → 'All Project' |
| `scripts/publish.py` | **2.3.2** | 2027-01-02 | tweak: lỗi ghi JSON cập nhật không còn im lặng — hiện ở bảng hàng đợi (⚠️) + output feed_error; tin Telegram build Tweak có nút 🔄 JSON cập nhật (feed_url) |
| `scripts/setup_theos.py` | _chưa đánh số_ | — | — |
| `scripts/upstream.py` | _chưa đánh số_ | — | — |
| `scripts/versions.py` | **1.4.0** | 2027-01-01 | tự gán thêm dòng '# <đường dẫn thật của file>' ngay dưới dòng version (thay version_stamp.py); thêm --paths điền một lần cho mọi file; theo dõi cả .github/ISSUE_TEMPLATE |
| `workflows/Auto-Retry.yaml` | **1.3.1** | 2026-12-30 | thêm GH_REPO để gh run rerun chạy được khi job không checkout |
| `workflows/Dump-Unified.yaml` | **3.0.0** | 2026-12-29 | rút gọn: luôn dump đầy đủ, không lọc rác/Swift, bỏ chỉ lấy class và các ô tuỳ chọn phụ; luôn vá @class + tạo Bridge.h |
| `workflows/Hook-Fix.yaml` | **4.1.1** | 2026-12-29 | bỏ ô runner (luôn Ubuntu) |
| `workflows/Package.yaml` | **3.12.0** | 2027-01-03 | thêm chức năng 'Build Android → APK' (ô 🤖 Dự án Android, ô Ký thêm 'Ký APK (debug/keystore)', chạy Ubuntu + JDK, đầu ra .apk vào Release; cần package_engine.py 3.3.0) |
| `workflows/Visibility.yaml` | **1.0.0** | 2026-12-30 | công tắc đổi repo build giữa Riêng tư và Công khai chỉ bằng một lần bấm (cần secret ADMIN_PAT có quyền quản trị repo) |
| `workflows/tweaks.yaml` | **3.15.4** | 2027-01-02 | tin Telegram nhận FEED_URL (nút 🔄 JSON cập nhật) |

File _chưa đánh số_ sẽ được ghi số ở lần sửa tiếp theo của chính file đó.

## Lịch sử đổi phiên bản

| Ngày | File | Phiên bản | Ghi chú | Commit |
|------|------|-----------|---------|--------|
| 2027-01-03 | `workflows/Package.yaml` | 3.12.0 | thêm chức năng 'Build Android → APK' (ô 🤖 Dự án Android, ô Ký thêm 'Ký APK (debug/keystore)', chạy Ubuntu + JDK, đầu ra .apk vào Release; cần package_engine.py 3.3.0) | `cb5fc73` |
| 2027-01-03 | `scripts/package_engine.py` | 3.3.0 | thêm chức năng Build Android → APK (plan_android, cmd_android: zipalign + apksigner, ký debug/keystore) | `ad937b6` |
| 2027-01-03 | `scripts/notify.py` | 2.5.1 | tin đóng gói nhận cả .apk | `ad937b6` |
| 2027-01-02 | `workflows/tweaks.yaml` | 3.15.4 (lần đầu) | tin Telegram nhận FEED_URL (nút 🔄 JSON cập nhật) | `2c62bf1` |
| 2027-01-02 | `workflows/Visibility.yaml` | 1.0.0 (lần đầu) | công tắc đổi repo build giữa Riêng tư và Công khai chỉ bằng một lần bấm (cần secret ADMIN_PAT có quyền quản trị repo) | `2c62bf1` |
| 2027-01-02 | `workflows/Package.yaml` | 3.11.2 (lần đầu) | tên tệp IPA <App>-Tên_v<phiên bản>.ipa (chỉ một '_' trước phiên bản) + ghi chú gọn (cần package_engine.py 3.2.1) | `2c62bf1` |
| 2027-01-02 | `workflows/Hook-Fix.yaml` | 4.1.1 (lần đầu) | bỏ ô runner (luôn Ubuntu) | `2c62bf1` |
| 2027-01-02 | `workflows/Dump-Unified.yaml` | 3.0.0 (lần đầu) | rút gọn: luôn dump đầy đủ, không lọc rác/Swift, bỏ chỉ lấy class và các ô tuỳ chọn phụ; luôn vá @class + tạo Bridge.h | `2c62bf1` |
| 2027-01-02 | `workflows/Auto-Retry.yaml` | 1.3.1 (lần đầu) | thêm GH_REPO để gh run rerun chạy được khi job không checkout | `2c62bf1` |
| 2027-01-02 | `scripts/versions.py` | 1.4.0 (lần đầu) | tự gán thêm dòng '# <đường dẫn thật của file>' ngay dưới dòng version (thay version_stamp.py); thêm --paths điền một lần cho mọi file; theo dõi cả .github/ISSUE_TEMPLATE | `2c62bf1` |
| 2027-01-02 | `scripts/publish.py` | 2.3.2 (lần đầu) | tweak: lỗi ghi JSON cập nhật không còn im lặng — hiện ở bảng hàng đợi (⚠️) + output feed_error; tin Telegram build Tweak có nút 🔄 JSON cập nhật (feed_url) | `2c62bf1` |
| 2027-01-02 | `scripts/plan.py` | 1.2.1 (lần đầu) | đổi tên lựa chọn 'All' → 'All Project' | `2c62bf1` |
| 2027-01-02 | `scripts/package_engine.py` | 3.2.2 (lần đầu) | ngày phát hành ghi dd/mm/yyyy (trước đây yyyy-mm-dd, lệch với tin build Tweak) | `2c62bf1` |
| 2027-01-02 | `scripts/notify.py` | 2.5.0 (lần đầu) | mẫu tin thống nhất: ngày luôn dd/mm/yyyy (fmt_date), dòng '⏰ Thời gian' dùng chung (foot_time); tin đóng gói cùng khung tin build (App · Dung lượng · Phiên bản · Bundle ID · Trạng thái → 📝 Mô tả cập nhật); tin build Tweak có nút/dòng 🔄 JSON cập nhật | `2c62bf1` |
| 2027-01-02 | `scripts/modules/ytmusic_handler.py` | 1.1.0 (lần đầu) | tự nối headers/YouTubeMusicHeader vào dự án trước khi build | `2c62bf1` |
| 2027-01-02 | `scripts/modules/yt_handler.py` | 1.2.0 (lần đầu) | bỏ qua dự án YouTube Music (bundle ID chứa chuỗi của YouTube) | `2c62bf1` |
| 2027-01-02 | `scripts/main.py` | 1.0.0 (lần đầu) | điều hướng repo build: `main.py docs` = tự gán version + dựng docs/ (VERSIONS.md, info.md, tree.html, CHANGELOG.md) + commit/push; thay ~70 dòng shell trong tweaks.yaml | `2c62bf1` |
| 2027-01-02 | `scripts/logs.py` | 2.4.1 (lần đầu) | tab Đồ thị/Cây dùng emoji 🎄/📚; thêm nút thả toàn bộ cây (⌄⌄) cạnh thanh trượt; thanh Giãn cách chỉ còn khung trượt (bỏ icon, −, +); Vừa khung chỉ hiện ở tab Đồ thị | `2c62bf1` |
| 2027-01-02 | `scripts/hooks.py` | 1.4.0 (lần đầu) | không đổi tên class nếu class mới thiếu method đang hook hoặc fingerprint quá nhỏ; nhớ selector đã mất qua nhiều lần dump; xuất nodump; báo đường dẫn file đầy đủ \| 1.3.0 \| đọc @protocol trong header (method khai báo ở protocol không còn bị coi là "chưa kiểm chứng"); sửa re.split maxsplit; trước đó:  list-dumps/latest-dump (tự chọn thư mục), dựng fingerprint từ lịch sử git, báo tên dump sai kèm danh sách hợp lệ, check-all xuất broken/broken_dumps | `2c62bf1` |
| 2027-01-02 | `scripts/gemini.py` | 1.0.0 (lần đầu) | DÙNG CHUNG — file này GIỐNG HỆT ở repo build và repo kho (2KGT.github.io) | `2c62bf1` |
| 2027-01-02 | `scripts/fix_imports.py` | 1.0.0 (lần đầu) | — | `2c62bf1` |
| 2027-01-02 | `scripts/engine_core.py` | 2.5.0 (lần đầu) | ép version đã nâng vào make (PACKAGE_VERSION) và dừng build nếu .deb ra khác version (Makefile cố định PACKAGE_VERSION làm ô 'Nâng version' không có tác dụng) | `2c62bf1` |
| 2027-01-02 | `scripts/deb_desc.py` | 1.1.1 (lần đầu) | sửa dòng 'Hỗ trợ tốt nhất' lặp YouTube ở dự án khác: bundle ID khớp trọn từ (YouTube Music không còn bị nhận là YouTube), tên hiển thị 'YouTube Music' | `2c62bf1` |
| 2027-01-02 | `scripts/clean.py` | 1.3.0 (lần đầu) | DÙNG CHUNG — file GIỐNG HỆT ở repo build và repo kho; thêm chức năng 3 (RUN_CLEAN_PAGES): xoá lịch sử Pages (runs 'pages build and deployment' + Deployments github-pages cũ, giữ bản đang chạy) | `2c62bf1` |
| 2027-01-02 | `scripts/build_engine.py` | 2.5.0 (lần đầu) | tự đóng gói chức năng cập nhật vào mọi dự án: chép KyicUpdate.h + KyicUpdateAuto.x (tự kiểm tra khi mở app) và thêm file vào Makefile (wildcard hay liệt kê thủ công đều được; KYIC_AUTO_UPDATE=false để tắt) | `2c62bf1` |

## Quy ước

- `MAJOR`: đổi ô nhập hoặc cách file nối với file khác. `MINOR`: thêm tính năng tương thích. `PATCH`: sửa lỗi.
- Chỉ file được sửa mới tăng số. Workflow cảnh báo nếu file bị sửa mà số không đổi.
- Workflow ghi rõ engine tối thiểu (`REQUIRES_ENGINE`) và dừng sớm ở bước `plan` nếu thiếu.
- Push sửa file trong `.github/` → workflow tự gán version (patch+1) và ngày cho file đó; muốn nâng MINOR/MAJOR thì tự sửa dòng `version:`.
- File workflow (`.github/workflows/`) chỉ tự gán được khi repo có secret `WORKFLOW_PAT`; không có thì chỉ cảnh báo.
