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
| `scripts/notify.py` | **2.5.0** | 2027-01-02 | mẫu tin thống nhất: ngày luôn dd/mm/yyyy (fmt_date), dòng '⏰ Thời gian' dùng chung (foot_time); tin đóng gói cùng khung tin build (App · Dung lượng · Phiên bản · Bundle ID · Trạng thái → 📝 Mô tả cập nhật); tin build Tweak có nút/dòng 🔄 JSON cập nhật |
| `scripts/package_engine.py` | **3.2.2** | 2027-01-02 | ngày phát hành ghi dd/mm/yyyy (trước đây yyyy-mm-dd, lệch với tin build Tweak) |
| `scripts/plan.py` | **1.2.1** | 2026-12-16 | đổi tên lựa chọn 'All' → 'All Project' |
| `scripts/publish.py` | **2.3.2** | 2027-01-02 | tweak: lỗi ghi JSON cập nhật không còn im lặng — hiện ở bảng hàng đợi (⚠️) + output feed_error; tin Telegram build Tweak có nút 🔄 JSON cập nhật (feed_url) |
| `scripts/setup_theos.py` | _chưa đánh số_ | — | — |
| `scripts/upstream.py` | _chưa đánh số_ | — | — |
| `scripts/versions.py` | **1.4.0** | 2027-01-01 | tự gán thêm dòng '# <đường dẫn thật của file>' ngay dưới dòng version (thay version_stamp.py); thêm --paths điền một lần cho mọi file; theo dõi cả .github/ISSUE_TEMPLATE |
| `workflows/Auto-Retry.yaml` | **1.3.1** | 2026-12-30 | thêm GH_REPO để gh run rerun chạy được khi job không checkout |
| `workflows/Dump-Unified.yaml` | **3.0.0** | 2026-12-29 | rút gọn: luôn dump đầy đủ, không lọc rác/Swift, bỏ chỉ lấy class và các ô tuỳ chọn phụ; luôn vá @class + tạo Bridge.h |
| `workflows/Hook-Fix.yaml` | **4.1.1** | 2026-12-29 | bỏ ô runner (luôn Ubuntu) |
| `workflows/Package.yaml` | **3.11.2** | 2027-01-01 | tên tệp IPA <App>-Tên_v<phiên bản>.ipa (chỉ một '_' trước phiên bản) + ghi chú gọn (cần package_engine.py 3.2.1) |
| `workflows/Visibility.yaml` | **1.0.0** | 2026-12-30 | công tắc đổi repo build giữa Riêng tư và Công khai chỉ bằng một lần bấm (cần secret ADMIN_PAT có quyền quản trị repo) |
| `workflows/tweaks.yaml` | **3.15.4** | 2027-01-02 | tin Telegram nhận FEED_URL (nút 🔄 JSON cập nhật) |

File _chưa đánh số_ sẽ được ghi số ở lần sửa tiếp theo của chính file đó.

## Lịch sử đổi phiên bản

| Ngày | File | Phiên bản | Ghi chú | Commit |
|------|------|-----------|---------|--------|
| 2027-01-02 | `workflows/tweaks.yaml` | 3.15.4 | tin Telegram nhận FEED_URL (nút 🔄 JSON cập nhật) | `0a44b48` |
| 2027-01-02 | `scripts/publish.py` | 2.3.2 | tweak: lỗi ghi JSON cập nhật không còn im lặng — hiện ở bảng hàng đợi (⚠️) + output feed_error; tin Telegram build Tweak có nút 🔄 JSON cập nhật (feed_url) | `d224eb5` |
| 2027-01-02 | `scripts/package_engine.py` | 3.2.2 | ngày phát hành ghi dd/mm/yyyy (trước đây yyyy-mm-dd, lệch với tin build Tweak) | `d224eb5` |
| 2027-01-02 | `scripts/notify.py` | 2.5.0 | mẫu tin thống nhất: ngày luôn dd/mm/yyyy (fmt_date), dòng '⏰ Thời gian' dùng chung (foot_time); tin đóng gói cùng khung tin build (App · Dung lượng · Phiên bản · Bundle ID · Trạng thái → 📝 Mô tả cập nhật); tin build Tweak có nút/dòng 🔄 JSON cập nhật | `d224eb5` |
| 2027-01-02 | `scripts/build_engine.py` | 2.5.0 | tự đóng gói chức năng cập nhật vào mọi dự án: chép KyicUpdate.h + KyicUpdateAuto.x (tự kiểm tra khi mở app) và thêm file vào Makefile (wildcard hay liệt kê thủ công đều được; KYIC_AUTO_UPDATE=false để tắt) | `d224eb5` |
| 2027-01-01 | `workflows/Package.yaml` | 3.11.0 | IPA đặt tên <App>_v<phiên bản>.ipa; Release MỘT chỗ cố định mỗi app (tag app-<tên>, giữ 3 bản IPA gần nhất) chứa cả IPA lẫn <App>.json (link không đổi, bỏ all.json/Tweaks.json); ghi chú phát hành + tin Telegram có app, bundle, tweak đã tiêm, mới/sửa lỗi, ngày (cần package_engine.py 3.2.0, publish.py 2.3.0, notify.py 2.4.0) | `2e49492` |
| 2027-01-01 | `workflows/Package.yaml` | 3.11.1 | Release theo quy ước cũ: mỗi phiên bản một Release, tag v<phiên bản>, tiêu đề = tên app thuần (kho Feather lấy tên từ tiêu đề, phiên bản từ tag); bỏ ASSET_KEEP (cần publish.py 2.3.1) | `7efdb70` |
| 2027-01-01 | `workflows/Package.yaml` | 3.11.2 | tên tệp IPA <App>-Tên_v<phiên bản>.ipa (chỉ một '_' trước phiên bản) + ghi chú gọn (cần package_engine.py 3.2.1) | `fde06be` |
| 2027-01-01 | `scripts/versions.py` | 1.4.0 | tự gán thêm dòng '# <đường dẫn thật của file>' ngay dưới dòng version (thay version_stamp.py); thêm --paths điền một lần cho mọi file; theo dõi cả .github/ISSUE_TEMPLATE | `d536e58` |
| 2027-01-01 | `scripts/publish.py` | 2.3.0 | RELEASE_MODE=app (Package): MỘT Release cố định cho mỗi app (tag app-<tên>) chứa IPA mới + <Tên>.json chung, link JSON không đổi; giữ ASSET_KEEP bản gần nhất; đọc tên/phiên bản từ dist/RELEASE_META.json (không phụ thuộc job output, vì output chứa số có thể bị GitHub bỏ); bỏ all.json và dọn all.json/Tweaks.json cũ | `e711c35` |
| 2027-01-01 | `scripts/publish.py` | 2.3.1 | RELEASE_MODE=app theo quy ước cũ: MỖI PHIÊN BẢN một Release (tag v<phiên bản>, tiêu đề = tên app thuần), IPA + <Tên>.json cộng dồn chung Release; tag trùng app khác thì thêm <tên>- ở đầu | `ecd4cf5` |
| 2027-01-01 | `scripts/package_engine.py` | 3.2.0 | đầu ra đặt tên <App>_v<phiên bản>.ipa (tên + phiên bản đọc từ Info.plist của IPA, bỏ _run<N>); ghi chú phát hành = app + tweak đã tiêm + 'có gì mới' của từng tweak (đọc từ control .deb) + ngày; ghi dist/RELEASE_META.json cho Phát hành/Telegram (không phụ thuộc job output); Xcode đổi tên IPA theo phiên bản (cần Package.yml 3.11.0, publish.py 2.3.0, notify.py 2.4.0) | `e711c35` |
| 2027-01-01 | `scripts/package_engine.py` | 3.2.1 | tên tệp <App>_v<phiên bản>: dấu cách/'_' trong tên app → '-' (chỉ còn một '_' trước phiên bản, kho Feather không cắt nhầm tên); ghi chú bớt dòng lặp (bỏ dòng 'Cập nhật…' và 'Đầu ra') | `6f36b57` |
| 2027-01-01 | `scripts/notify.py` | 2.4.0 | notify_package() viết lại theo kiểu tin build Tweak: App · phiên bản · Bundle ID · tweak đã tiêm · 📝 Mô tả cập nhật (ngày, tính năng mới/sửa lỗi của từng tweak) · nút Release/JSON; đọc dist/RELEASE_META.json (không phụ thuộc job output) | `e711c35` |
| 2027-01-01 | `scripts/notify.py` | 2.4.1 | sửa SyntaxError trên Python 3.11 (dấu \\ trong f-string ở build_voice_script) | `64ab1df` |
| 2026-12-31 | `workflows/tweaks.yaml` | 3.15.3 (lần đầu) | sửa bước 2.3 'Lưu version': đẩy commit version qua cây làm việc tạm (cherry-pick), không còn 'cannot rebase: You have unstaged changes' khi cây build đang bẩn | `9cc4376` |
| 2026-12-31 | `workflows/Visibility.yaml` | 1.0.0 (lần đầu) | công tắc đổi repo build giữa Riêng tư và Công khai chỉ bằng một lần bấm (cần secret ADMIN_PAT có quyền quản trị repo) | `9cc4376` |
| 2026-12-31 | `workflows/Package.yaml` | 3.8.1 (lần đầu) | ô Runner thành ô nhập (trống = Xcode theo xcode.json, tiêm tweak macos-latest; hoặc gõ latest, 26, 15, nhãn đầy đủ), kiểm tra sớm ở bước Lập kế hoạch, bỏ Variable MAC_RUNNER | `9cc4376` |
| 2026-12-31 | `workflows/Package.yaml` | 3.10.0 | ô Thêm tweak chỉ nhận link .deb/.dylib (cần package_engine.py 3.1.0) | `0061569` |
| 2026-12-31 | `workflows/Hook-Fix.yaml` | 4.1.1 (lần đầu) | bỏ ô runner (luôn Ubuntu) | `9cc4376` |
| 2026-12-31 | `workflows/Dump-Unified.yaml` | 3.0.0 (lần đầu) | rút gọn: luôn dump đầy đủ, không lọc rác/Swift, bỏ chỉ lấy class và các ô tuỳ chọn phụ; luôn vá @class + tạo Bridge.h | `9cc4376` |
| 2026-12-31 | `workflows/Auto-Retry.yaml` | 1.3.1 (lần đầu) | thêm GH_REPO để gh run rerun chạy được khi job không checkout | `9cc4376` |
| 2026-12-31 | `scripts/versions.py` | 1.2.0 (lần đầu) | VERSIONS.md chuyển từ .github/ sang docs/ (gom file tự sinh về một chỗ) | `9cc4376` |
| 2026-12-31 | `scripts/versions.py` | 1.3.0 | --stamp tự dọn dòng version: chỉ giữ bản hiện tại + 1 bản gần nhất ('trước đó'), bảng VERSIONS.md chỉ hiện mô tả bản hiện tại | `53d699a` |
| 2026-12-31 | `scripts/publish.py` | 2.1.0 (lần đầu) | thêm stage 'ipas' (IPA → inbox → repo/apps/ của kho), PUBLISH_EXTS (Release nhận .ipa/.cyan/.zip), TAG_PREFIX, APP_LABEL; dpkg-deb vắng thì bỏ qua | `9cc4376` |
| 2026-12-31 | `scripts/publish.py` | 2.2.0 | khi phát hành Release: ghi/ghi đè file JSON cập nhật <Dự án>.json + all.json trong Release cố định 'updates' (dạng AltStore, giữ 10 bản gần nhất, link không đổi) | `8b6c7aa` |
| 2026-12-31 | `scripts/plan.py` | 1.2.1 (lần đầu) | đổi tên lựa chọn 'All' → 'All Project' | `9cc4376` |
| 2026-12-31 | `scripts/package_engine.py` | 2.4.0 (lần đầu) | ô Tên app / Bundle ID riêng (thay ô Tuỳ chọn khác; OPTIONS vẫn dùng được); ghi RELEASE_TITLE/NOTES + output pub_name/pub_ver cho bước Phát hành | `9cc4376` |
| 2026-12-31 | `scripts/package_engine.py` | 2.4.1 | ô Tên app / Bundle ID riêng (thay ô Tuỳ chọn khác; OPTIONS vẫn dùng được); ghi RELEASE_TITLE/NOTES + output pub_name/pub_ver cho bước Phát hành | `4a0e056` |
| 2026-12-31 | `scripts/package_engine.py` | 2.4.2 | sửa nội dung (tự gán) | `fca0630` |
| 2026-12-31 | `scripts/package_engine.py` | 2.4.1 | sửa __version__ còn ghi 2.3.0 làm workflow báo engine quá cũ | `391b7b8` |
| 2026-12-31 | `scripts/package_engine.py` | 3.1.0 | ô Thêm tweak chỉ nhận link .deb/.dylib (cần Package.yml 3.10.0) | `ca2fd55` |
| 2026-12-31 | `scripts/notify.py` | 2.3.0 (lần đầu) | thêm notify_dump() (python3 notify.py dump) cho Dump-Unified.yaml: phiên bản app, số header/class, thay đổi so với bản cũ, tình trạng hook, bước lỗi | `9cc4376` |
| 2026-12-31 | `scripts/modules/ytmusic_handler.py` | 1.1.0 (lần đầu) | tự nối headers/YouTubeMusicHeader vào dự án trước khi build | `9cc4376` |
| 2026-12-31 | `scripts/modules/yt_handler.py` | 1.2.0 (lần đầu) | bỏ qua dự án YouTube Music (bundle ID chứa chuỗi của YouTube) | `9cc4376` |
| 2026-12-31 | `scripts/main.py` | 1.0.0 (lần đầu) | điều hướng repo build: `main.py docs` = tự gán version + dựng docs/ (VERSIONS.md, info.md, tree.html, CHANGELOG.md) + commit/push; thay ~70 dòng shell trong tweaks.yaml | `9cc4376` |
| 2026-12-31 | `scripts/logs.py` | 2.4.1 (lần đầu) | tab Đồ thị/Cây dùng emoji 🎄/📚; thêm nút thả toàn bộ cây (⌄⌄) cạnh thanh trượt; thanh Giãn cách chỉ còn khung trượt (bỏ icon, −, +); Vừa khung chỉ hiện ở tab Đồ thị | `9cc4376` |
| 2026-12-31 | `scripts/hooks.py` | 1.4.0 (lần đầu) | không đổi tên class nếu class mới thiếu method đang hook hoặc fingerprint quá nhỏ; nhớ selector đã mất qua nhiều lần dump; xuất nodump; báo đường dẫn file đầy đủ \| 1.3.0 \| đọc @protocol trong header (method khai báo ở protocol không còn bị coi là "chưa kiểm chứng"); sửa re.split maxsplit; trước đó:  list-dumps/latest-dump (tự chọn thư mục), dựng fingerprint từ lịch sử git, báo tên dump sai kèm danh sách hợp lệ, check-all xuất broken/broken_dumps | `9cc4376` |
| 2026-12-31 | `scripts/gemini.py` | 1.0.0 (lần đầu) | DÙNG CHUNG — file này GIỐNG HỆT ở repo build và repo kho (2KGT.github.io) | `9cc4376` |
| 2026-12-31 | `scripts/fix_imports.py` | 1.0.0 (lần đầu) | — | `9cc4376` |
| 2026-12-31 | `scripts/engine_core.py` | 2.5.0 (lần đầu) | ép version đã nâng vào make (PACKAGE_VERSION) và dừng build nếu .deb ra khác version (Makefile cố định PACKAGE_VERSION làm ô 'Nâng version' không có tác dụng) | `9cc4376` |
| 2026-12-31 | `scripts/deb_desc.py` | 1.1.1 (lần đầu) | sửa dòng 'Hỗ trợ tốt nhất' lặp YouTube ở dự án khác: bundle ID khớp trọn từ (YouTube Music không còn bị nhận là YouTube), tên hiển thị 'YouTube Music' | `9cc4376` |
| 2026-12-31 | `scripts/clean.py` | 1.3.0 (lần đầu) | DÙNG CHUNG — file GIỐNG HỆT ở repo build và repo kho; thêm chức năng 3 (RUN_CLEAN_PAGES): xoá lịch sử Pages (runs 'pages build and deployment' + Deployments github-pages cũ, giữ bản đang chạy) | `9cc4376` |
| 2026-12-31 | `scripts/build_engine.py` | 2.3.0 (lần đầu) | không bỏ upstream khi lỗi không phải do make (đóng gói/xuất file) \| 2.2.0: nhận thêm hệ sinh thái roothide; build nhiều hệ sinh thái (INPUT_ECO), tự soạn mô tả/ghi chú (INPUT_NOTES → control tạm thời + RELEASE_NOTES.md), xuất has_dylib/ecosystems/release_title | `9cc4376` |
| 2026-12-31 | `scripts/build_engine.py` | 2.4.0 | BuildInfo.h thêm TWEAK_PACKAGE_ID + TWEAK_UPDATE_URL (link JSON cập nhật của dự án); tự chép templates/KyicUpdate.h vào dự án để nút 'Kiểm tra cập nhật' chỉ cần gọi KyicCheckUpdate() | `8b6c7aa` |

## Quy ước

- `MAJOR`: đổi ô nhập hoặc cách file nối với file khác. `MINOR`: thêm tính năng tương thích. `PATCH`: sửa lỗi.
- Chỉ file được sửa mới tăng số. Workflow cảnh báo nếu file bị sửa mà số không đổi.
- Workflow ghi rõ engine tối thiểu (`REQUIRES_ENGINE`) và dừng sớm ở bước `plan` nếu thiếu.
- Push sửa file trong `.github/` → workflow tự gán version (patch+1) và ngày cho file đó; muốn nâng MINOR/MAJOR thì tự sửa dòng `version:`.
- File workflow (`.github/workflows/`) chỉ tự gán được khi repo có secret `WORKFLOW_PAT`; không có thì chỉ cảnh báo.
