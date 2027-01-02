// BuildInfo.h — thông tin của lần build này. Đặt cạnh Tweak.x (Tweak.x tự nạp khi file tồn tại).
// Mọi macro đều tuỳ chọn: thiếu macro nào thì Tweak.x dùng giá trị mặc định của nó.
#ifndef AUTOAC_BUILD_INFO_H
#define AUTOAC_BUILD_INFO_H

// Số phiên bản hiển thị ở trang (i), nhật ký và nhãn "Đã dọn …"
#define TWEAK_BUILD_VERSION @"2.1.161"

// Số tweak nguồn đã được tích hợp vào bản build (0 = không hiện dòng "Đã tích hợp")
#define TWEAK_UPSTREAM_COUNT 1

// Danh sách tweak nguồn hiển thị ở dòng "• Đã tích hợp: …" (cách nhau dấu phẩy)
#define TWEAK_UPSTREAM_INFO @"YouTube X"

// 1 = bản build có YouTube X và đã bọc được công tắc quảng cáo / phát nền
#define TWEAK_UPSTREAM_YOUTUBEX_GATED 1

// 1 = bản build có NoYTPremium và công tắc "NoYTPremium" điều khiển luôn phần của nó
#define TWEAK_UPSTREAM_NOYTPREMIUM_GATED 0

#endif
