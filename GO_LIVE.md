# Checklist Go-LIVE · Airport Customs Chaos

**Chỉ mở Public khi bản build cuối đạt 10/10, lệnh `--release` trả mã 0 và các kiểm tra trên Roblox đã hoàn tất.** Bản phát triển cho phép ID bằng 0 và test miễn phí trong Studio. Lệnh verify thông thường vẫn có thể đạt 10/10 ở cấu hình này.

## 1. Chuẩn bị hai môi trường

- [ ] Trong [Creator Dashboard](https://create.roblox.com/dashboard/creations), kiểm tra tài khoản hoặc nhóm sở hữu, experience và start place cần phát hành. Lưu lại phiên bản đang chạy để có thể khôi phục.
- [ ] Dùng một **experience thử nghiệm riêng** đã lưu lên Roblox, giới hạn người được Playtest. Chỉ tạo thêm place trong cùng experience vẫn dùng chung DataStore.
- [ ] Trong Studio của bản thử, vào **File → Experience Settings → Security**, bật **Enable Studio Access to API Services** và lưu. Đóng rồi vào lại để kiểm tra Xu, skin, thành tựu và bảng xếp hạng. Thử tắt API để kiểm tra chế độ RAM. Giữ tùy chọn Studio này tắt trên experience LIVE để tránh ghi vào dữ liệu thật. Xem [hướng dẫn DataStore của Roblox](https://create.roblox.com/docs/cloud-services/data-stores).
- [ ] Nếu experience chính chưa tồn tại, lưu bản đầu với quyền truy cập hạn chế trước khi tạo các sản phẩm. Xác nhận đúng chủ sở hữu mỗi lần đổi môi trường.

## 2. Điền 12 ID cho experience phát hành

Trong Dashboard của **đúng experience**, mở từng mục, chọn **⋯ → Copy Asset ID**. Dán số nguyên dương trực tiếp, không có dấu nháy. Không dùng ID của icon, place hay universe. Sửa source rồi build lại, tránh sửa trực tiếp XML.

### GamePass và DevProduct

Mở [MonetizationConfig.luau](src/shared/MonetizationConfig.luau). Trong **Monetization**, chọn [Passes](https://create.roblox.com/docs/production/monetization/passes) hoặc [Developer Products](https://create.roblox.com/docs/production/monetization/developer-products). Đối chiếu giá đang bán với `priceRobux` mà Shop hiển thị.

| Xong | Loại | Trường cần điền | Quyền lợi cần thử |
|---|---|---|---|
| ☐ | Pass | `GAMEPASSES.vip_chief.assetId` | Uy tín đầu 120, hồi nhanh, skin Điệp Viên và tag VIP |
| ☐ | Pass | `GAMEPASSES.double_coins.assetId` | Nhân đôi Xu thưởng trong vòng |
| ☐ | Pass | `GAMEPASSES.xray_pro.assetId` | Đọc tên món bị chì che |
| ☐ | Product | `DEV_PRODUCTS.coins_s.assetId` | Cộng 500 Xu đúng một lần mỗi giao dịch |
| ☐ | Product | `DEV_PRODUCTS.coins_l.assetId` | Cộng 2.200 Xu đúng một lần mỗi giao dịch |
| ☐ | Product | `DEV_PRODUCTS.bail_out.assetId` | Thả ngay và hoàn uy tín, lưu lượt nếu biên lai đến muộn |

- [ ] Kiểm tra sản phẩm được bật bán. Sau khi điền ID thật, đặt `DEV_FREE_TEST_IN_STUDIO = false`. Với ID dương, Studio có thể gọi luồng mua thật ngay cả khi cờ test đang bật. Chỉ dùng tài khoản và phương thức thử đã được chủ dự án cho phép.

### Badge

Mở **Engagement → Badges** và kiểm tra từng [badge đã bật](https://create.roblox.com/docs/production/publishing/badges). Điền cột `badgeId` trong [GameConfig.ACHIEVEMENTS](src/shared/GameConfig.luau). [AchievementService](src/server/AchievementService.luau) đọc trực tiếp từ bảng này khi cấp và khôi phục huy hiệu.

| Xong | ID nội bộ | Điều kiện |
|---|---|---|
| ☐ | `first_catch` | Bắt đúng lần đầu |
| ☐ | `sharp_eye` | 10 phán quyết đúng |
| ☐ | `master_thief` | 5 lần qua cổng |
| ☐ | `winning_five` | 5 lượt thắng liên tiếp |
| ☐ | `foil_expert` | Bắt đúng va-li có hàng cấm bọc chì |
| ☐ | `terminal_tycoon` | Có 5.000 Xu |

- [ ] Kiểm tra bằng tài khoản thử chưa có badge. Vào lại và xác nhận không được cộng Xu lần hai.

## 3. Cấu hình game và kiểm tra thiết bị

- [ ] Trong Dashboard, mở phần cài đặt của **start place**. Đặt [Max Players](https://create.roblox.com/docs/reference/engine/classes/Players#MaxPlayers) bằng **12**. Thử 1 người với bot, 2 người đổi vai và 12 người gồm 1 Hải Quan và 11 hành khách xếp hàng. Dùng [Server & Clients](https://create.roblox.com/docs/studio/testing-modes) cho tối đa 8 client cục bộ, dùng server thử riêng cho 12 tài khoản. Một người vẫn bắt đầu chơi được.
- [ ] Trong phần thiết bị hỗ trợ của experience, bật **Computer**, **Phone** và **Tablet**. Thử phím Q/E, Tab/B, nhập Giftcode, kéo X-Ray bằng ngón tay, cuộn chọn món, Help và Reduce Motion. Kiểm tra EN/VI ở 320–392 px và tablet.
- [ ] Hoàn thành **Content Ratings / Maturity & Compliance** theo biểu mẫu Dashboard hiện tại. Xem xét cảnh bắt giữ, hiệu ứng va chạm, hàng cấm giả tưởng và giao dịch Robux. Trả lời theo nội dung thực tế, kiểm tra đối tượng được phép chơi và các yêu cầu phát hành của chủ sở hữu. Xem [Content Ratings](https://create.roblox.com/docs/production/promotion/content-maturity).

## 4. Xác minh Analytics

- [ ] Dùng tài khoản thử mới trên bản Playtest đã publish. Studio bỏ qua việc gửi Analytics. Trong Creator Dashboard, xem **Analytics → Funnels** và đối chiếu các mốc sau.

| Bước | Tên Analytics | Tín hiệu |
|---|---|---|
| 1 | `Joined` | Server đã khởi tạo người chơi |
| 2 | `FirstScanOrBag` | Hải Quan kéo thanh X-Ray trong lượt, hỏi cung hoặc phán quyết hợp lệ, hoặc hành khách gửi va-li được nhận |
| 3 | `RoleChanged` | Vai mới thực sự có hiệu lực ở đầu lượt |
| 4 | `FirstUpgrade` | Server xác nhận mua nâng cấp bằng Xu thành công |
| 5 | `ShopOpened` | Đã mở Shop bằng nút hoặc phím tắt và đạt bốn mốc trước |

- [ ] Mở Shop sớm rồi đóng lại. Thử đổi vai rồi hủy và mua khi thiếu Xu. Các thao tác này không được tự hoàn thành các bước còn thiếu. Vào lại để hoàn tất những mốc còn thiếu.
- [ ] Khi đã mở Shop trước lúc mua, bước 5 được gửi sau bước 4, không cần mở lần nữa. Đây là phễu hoàn thành mốc, không dùng khoảng thời gian giữa bước 4 và 5 để đo thời gian mở Shop. Roblox tự tính các bước bị bỏ qua, nên server giữ tiến độ và gửi lần lượt. Xem [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events).

## 5. Chạy kiểm định cuối trong PowerShell

Từ thư mục gốc, dùng Python, Selene và Rojo của dự án. Fuzz-test cần Luau CLI có trong PATH hoặc biến `LUAU_CLI` trỏ đến `luau.exe`.

```powershell
python tools/build_roblox_artifacts.py
if ($LASTEXITCODE -ne 0) { throw "Build failed" }
python tools/verify_project.py
if ($LASTEXITCODE -ne 0) { throw "Verify failed" }
python tools/test_security_fuzz.py
if ($LASTEXITCODE -ne 0) { throw "Fuzz failed" }
python -B tools/test_playtest.py
if ($LASTEXITCODE -ne 0) { throw "Playtest failed" }
python -B tools/test_release.py
if ($LASTEXITCODE -ne 0) { throw "Release tests failed" }
python tools/verify_project.py --release
if ($LASTEXITCODE -ne 0) { throw "Release blocked" }
```

- [ ] Hai lần verify đều đạt **10/10**, Selene có 0 errors và 0 warnings, Rojo build thành công và fuzz-test PASS. Nếu gặp `RELEASE BLOCKED`, sửa các mục được liệt kê rồi chạy lại cả khối.
- [ ] `--release` kiểm tra định dạng ID, tên mục, ID trùng trong cùng loại, các lần gán lại ID và cờ test. Khai báo mỗi ID một lần trực tiếp trong bảng cấu hình. Dùng giá trị `false` cố định cho cờ test. Lệnh chạy cục bộ nên chủ dự án vẫn cần xác minh quyền sở hữu, giá, trạng thái bán và badge trên Dashboard.

## 6. Publish có kiểm soát

- [ ] Mở đúng [bản MVP vừa build](Game_11_Airport_Customs_Chaos_MVP.rbxlx). Trong Studio, xác nhận experience và start place đích trước khi Publish. Giữ quyền Playtest trong lúc kiểm tra bản đã tải lên.
- [ ] Sau khi thử xong, vào **Publish settings → Manage Audience → Manage access**, chọn **Public** và lưu khi đủ điều kiện. Xem [quy trình phát hành của Roblox](https://create.roblox.com/docs/production/publishing/publish-experiences-and-places).
- [ ] Theo dõi lỗi server, lưu hồ sơ, giao dịch và phễu. Nếu cấp trùng hoặc mất dữ liệu, giới hạn truy cập, ghi nhận phiên bản lỗi và khôi phục phiên bản đã kiểm chứng.
