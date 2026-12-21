# Playtest · Airport Customs Chaos

**22/12/2026 · Bản phát triển đạt 10/10. Chưa sẵn sàng mở Public.**

## Phần cần chủ dự án thực hiện

1. [ ] [Cài lại Roblox Studio](https://create.roblox.com/docs/studio/setup), đăng nhập và mở thư mục repo trong VS Code. Task **5. Verify and open in Studio** sẽ build và mở [bản MVP](Game_11_Airport_Customs_Chaos_MVP.rbxlx). Windows còn đăng ký Studio nhưng đường dẫn cũ không có tệp chạy. Phiên Codex này cũng chưa kết nối Studio.
2. [ ] Bấm **F5**, mở **Explorer**, **Output** và **Command Bar** bên **Client**. Khi HUD xuất hiện, dán [studio_probe.luau](tools/studio_probe.luau) vào Command Bar. Chơi 30 giây và lưu ba dòng `[ACC]`. Chạy lại sau 10 phút trên cùng thiết bị. Lưu cả lỗi màu đỏ và thao tác ngay trước lỗi.
3. [ ] Chạy các kịch bản bên dưới trên PC, điện thoại và tablet. Nhờ bạn bè thử server riêng để xác nhận luồng 12 người. Chỉ dùng experience thử tách biệt khi bật API Services.
4. [ ] Cung cấp 6 ID bán hàng và 6 Badge ID đúng experience theo [GO_LIVE.md](GO_LIVE.md). Duyệt giá, quyền lợi, thiết bị, biểu mẫu nội dung và [hình ảnh quảng bá](marketing/README.md). Giữ test Studio cho tới khi có ID thật.
5. [ ] Quyết định thời điểm mở thử cho người chơi và thời điểm Public. Chưa có bản nào được Publish từ lần kiểm tra này.

## Kịch bản cần quan sát trực tiếp

| Phiên | Thao tác | Điều kiện đạt |
|---|---|---|
| Solo | F5, dùng Q/E, đổi vai, gửi va-li | Đứng tại TerminalSpawn, bot lấp hàng, va-li đúng mẫu, không kẹt timer |
| 2 client | A làm Hải Quan, B gửi vàng và chì. A hỏi khi B đang nhập Giftcode | Shop đóng, bản nháp còn nguyên. B trả lời được trong 4 giây. A chưa nâng cấp chỉ thấy nhiễu |
| 2 client | Kiểm tra cả cho qua và bắt giữ. Bật Reduce Motion và tắt âm | Hướng chuyển động đúng, cửa giam trở về chỗ cũ, không rung camera khi giảm chuyển động |
| 4–8 client | Gửi đồng thời, đổi vai giữa hàng, thoát khi đang soi | Thứ tự đúng, không xử lý trùng. Khi Hải Quan cuối cùng thoát, AI tiếp quản trong tối đa 4 giây |
| 12 tài khoản | Server riêng với 1 Hải Quan và 11 hành khách | Mỗi va-li được xử lý một lần. Chỉ chủ va-li nhận danh sách gốc |
| Mobile và tablet | Thử EN/VI, xoay dọc và ngang, kéo X-Ray, cuộn 14 món, mở bàn phím | Đọc được chữ, không mất thao tác khi nhận StateSync, không bấm xuyên Shop |
| Dữ liệu | Tắt API để thử RAM. Trên experience thử, bật lại API, kiếm Xu rồi vào lại | Không ghi đè hồ sơ thật, số dư và vật phẩm khớp, không nhận lại thưởng đã lĩnh |
| Mua hàng | Sau khi có ID, xác minh trên Dashboard và tài khoản thử được phép | Mỗi biên lai được cấp một lần. Kiểm tra cả bảo lãnh đến sau khi hết giam |

[Server & Clients](https://create.roblox.com/docs/studio/testing-modes) hỗ trợ tối đa 8 client giả lập cục bộ. Các phép đo trong Studio chịu ảnh hưởng của số cửa sổ đang chạy. Hãy ghi riêng kết quả thiết bị thật và kết quả giả lập.

| Thiết bị, phiên bản, số người | FPS trung bình | p95 ms/frame | MB đầu và cuối | Số instance thay đổi | Lỗi và ảnh chụp |
|---|---|---|---|---|---|
| PC | Chưa đo | | | | |
| Điện thoại | Chưa đo | | | | |
| Tablet | Chưa đo | | | | |

Probe đo 3 khoảng, mỗi khoảng ít nhất 10 giây, chỉ đọc dữ liệu, không nằm trong bản phát hành. [Stats](https://create.roblox.com/docs/reference/engine/classes/Stats) đo bộ nhớ tiến trình. p95 là ngưỡng mà 95% khung hình có thời gian xử lý bằng hoặc thấp hơn. Xem xu hướng qua nhiều lần đo. Một lần tăng MB chưa đủ kết luận có rò rỉ.

## Kết quả đã xác nhận bằng công cụ

| Kiểm tra | Kết quả |
|---|---|
| Build và verify | 10/10. Selene 0 errors, 0 warnings. Rojo build thành công. Luau LSP không có lỗi kiểu |
| Artifact | 18 script đồng bộ, 88 Part và SpawnLocation trong map, 121 khóa EN/VI |
| Kiểm tra đầu vào | 5.015 va-li hợp lệ, 5.034 bị từ chối. SubmitBag nhận 3 và chặn 47 trong phép thử 50 yêu cầu/giây |
| Mô phỏng server | Đọc XML của chính bản MVP. Chạy riêng từng mức từ 1 đến 12 người. Kiểm tra FIFO, quyền đọc X-Ray, hết lượt, phản hồi và 5 skin |
| Chạy kéo dài | 12 người, 300 vòng bổ sung, đủ 3 sự kiện. Tổng kịch bản 84.987 nhịp, 78.166 lần gửi trạng thái và 151 cú đẩy. Không phát sinh thêm Instance giả lập trong đoạn 300 vòng |
| HUD giả lập riêng | 12 chiều rộng và 7 kích thước ngang, popup, phím tắt, cảm ứng, nhãn pass EN/VI và hủy rung khi camera đổi. Đây là ca thử trong thư mục tạm, chưa đo hiển thị thật |
| Release | 5 nhóm unit test đạt. Bản sao dùng ID mô phỏng đạt 10/10. Đã thử 65 cấu hình sai. Repo chính bị chặn đúng 13 mục gồm 12 ID bằng 0 và cờ test Studio |
| Video | 288 khung hình, 12 giây. Đã giải mã hết video và xem thử 4 khung hình |

Bài test offline dùng Luau CLI với dịch vụ giả lập và kiểm tra quỹ đạo toán học. Vật lý va chạm, render, độ trễ mạng, DataStore thật, giao dịch Robux, Analytics và quyền tài khoản vẫn chờ Playtest. Mẫu 20 ms nhân tạo đã cho kết quả 50 FPS khi kiểm tra công thức của probe.

## Thay đổi cần theo dõi khi chơi thử

- Map có thêm 28 chi tiết cố định, không va chạm. Ba bản map đã đồng bộ. X-Ray dùng lại tối đa ba nhóm dữ liệu mỗi lượt và xóa cache khi đổi va-li.
- Đã xét 1.470 tổ hợp gồm 1–4 món khác nhau. Khi AI xử lý, mỗi món cấm từ món thứ hai cộng 10 điểm phần trăm vào xác suất bắt, tối đa 90%. Không đổi giá, phần thưởng cơ bản hay quyết định của Hải Quan thật.
- Ví dụ với đồng hồ tích tắc, chì, trứng rồng và mèo máy, người mới nhận 1.170 Xu nếu qua cửa. Xác suất bị AI bắt tăng từ 28% lên 48%. Giá trị kỳ vọng mỗi lần gửi giảm từ 842,4 xuống 608,4 Xu, chưa tính sự kiện, nâng cấp, thời gian giam hay thành tựu. Cần đối chiếu với hành vi thật trước khi chốt giá.

## Chạy lại bằng PowerShell 7

```powershell
pwsh -NoProfile -File .\tools\playtest.ps1 -OpenStudio
```

Để chạy toàn bộ kiểm thử tự động, đặt Luau CLI trong PATH hoặc đặt biến `LUAU_CLI` trỏ đến `luau.exe`, rồi chạy lệnh dưới đây. Có thể truyền đường dẫn bằng `-Luau`. Khi dùng `-OpenStudio` mà thiếu CLI, trình mở game sẽ cảnh báo và bỏ qua hai bài Luau offline. Xem [tham số mở tệp Studio](https://create.roblox.com/docs/studio/cli).

```powershell
pwsh -NoProfile -File .\tools\playtest.ps1
```

## Mở thử có kiểm soát

Bắt đầu bằng một nhóm nhỏ được mời. Ghi thời gian tới va-li đầu tiên, số lần đổi vai, số lỗi mua hàng và các bước rơi nhiều trong phễu. Đối chiếu các phiên trong ngày tiếp theo khi có dữ liệu thật. Nếu gặp mất dữ liệu, cấp trùng hoặc treo vòng, dừng mở rộng, giữ bản đang chạy ở chế độ hạn chế và khôi phục bản ổn định đã xác minh. Chỉ mở Public sau khi hoàn thành [checklist phát hành](GO_LIVE.md).
