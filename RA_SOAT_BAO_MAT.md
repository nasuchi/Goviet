# Rà soát bảo mật GoViet 1.1.0

Phạm vi: toàn bộ `Sources/` (Engine, IME, Installer), `build.sh`, `Resources/*/Info.plist`.

## Kết luận nhanh
Không phát hiện lỗ hổng nghiêm trọng. GoViet **không kết nối mạng, không ghi log phím gõ, không cần quyền Trợ năng / Input Monitoring**. Đã sửa 5 điểm cần cải thiện (bảng dưới).

## Đã kiểm tra – an toàn
| Hạng mục | Kết quả |
|---|---|
| Kết nối mạng | Không có. Binary không liên kết `URLSession`/socket (đã kiểm bằng `nm -u`). |
| Lưu phím gõ | Chỉ giữ **từ đang gõ** trong RAM, xoá ngay khi kết thúc từ. Không ghi file, không `NSLog` nội dung gõ. |
| Ô mật khẩu | macOS tự bỏ qua bộ gõ trong ô mật khẩu (Secure Input) → GoViet không nhận được phím. |
| Quyền hệ thống | Dùng InputMethodKit + Carbon `RegisterEventHotKey`: không cần Accessibility / Input Monitoring / Screen Recording. |
| Chạy lệnh ngoài | Chỉ gọi `/usr/bin/xattr`, `/usr/bin/codesign` bằng đường dẫn tuyệt đối, tham số dạng mảng (không qua shell) → không có command injection. |
| Ghi/xoá file | Chỉ thao tác đúng `~/Library/Input Methods/GoViet.app`, đường dẫn cố định. |
| Crash do dữ liệu | Các `!` trong Engine chỉ tra bảng hằng với khoá đã kiểm soát; đầu vào giới hạn ở chữ/số ASCII. 81 test đạt. |
| Tuỳ chọn | Lưu trong UserDefaults của người dùng hiện tại (không chứa dữ liệu nhạy cảm). |

## Đã sửa
| # | Vấn đề | Mức | Cách sửa |
|---|---|---|---|
| 1 | Chưa bật **Hardened Runtime** → tiến trình nhận phím gõ có thể bị chèn thư viện (DYLD injection) | Trung bình | `codesign --options runtime` cho cả 2 app ([build.sh](file:///Users/huuanh/Documents/Vibe%20code/GoViet/build.sh)) |
| 2 | Trình cài đặt dùng `pkill -x GoViet` → có thể tắt nhầm tiến trình khác trùng tên | Thấp | Dừng đúng theo bundle ID qua `NSRunningApplication` |
| 3 | Trình cài đặt không kiểm tra gói có bị sửa đổi | Thấp | `codesign --verify --deep --strict` trước khi cài; sai chữ ký → từ chối |
| 4 | Giữ phím liên tục làm từ đang soạn dài vô hạn → xử lý O(n²) gây treo | Thấp (DoS cục bộ) | Giới hạn 32 ký tự / từ, quá thì tự ghi |
| 5 | Đóng cửa sổ Lựa chọn khi đang ghi phím tắt → bộ bắt phím không được gỡ, phím tắt bị tắt | Thấp | Tự dừng ghi khi cửa sổ đóng |
| – | Dòng `NSLog` debug | – | Đã xoá |

## Rủi ro còn lại (chấp nhận được / khuyến nghị)
- **Ký ad-hoc, chưa notarize**: khi gửi DMG cho người khác, Gatekeeper sẽ cảnh báo và không có bảo đảm nguồn gốc. Nếu phát hành rộng: ký bằng *Developer ID* + `notarytool`.
- **`xattr -cr`** gỡ cờ quarantine trên bản đã cài: cần thiết để macOS nạp bộ gõ, và chỉ áp dụng sau khi đã kiểm chữ ký (mục 3).
- **Không sandbox**: bộ gõ cần ghi tuỳ chọn, mở cửa sổ, đăng ký login item. Có thể sandbox ở bản sau nếu phát hành App Store.
- **Gõ tắt** lưu dạng văn bản thường trong UserDefaults – đừng lưu mật khẩu vào gõ tắt.
