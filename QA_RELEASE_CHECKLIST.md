# Release Checklist — Airport Customs Chaos

Danh sách kiểm tra kỹ thuật, playtest Studio và chuẩn bị media DevOrbit trước khi publish public.
*(Chi tiết quy trình điền ID & publish xem [GO_LIVE.md](GO_LIVE.md) và [PLAYTEST_REPORT.md](PLAYTEST_REPORT.md).)*

## 1. Kiểm tra tự động
- [x] `Python 3.13`, `Rojo 7.4.4`, `Selene 0.27.1`, `luau-lsp`, `luau` CLI (`0.751` trên CI).
- [x] `python -X utf8 tools/build_roblox_artifacts.py` đồng bộ 3 lớp (`src/`, `_MVP.rbxlx`, `_Package.rbxmx`, `sourcemap.json`).
- [x] `python -X utf8 tools/verify_project.py` đạt **`10/10 CHECKS PASSED`** + `Extra: luau-lsp` (0 lỗi) + `Selene 0/0` + `Rojo OK`.
- [x] `python -X utf8 tools/test_release.py` (`Ran 5 tests ... OK`) và `python -X utf8 tools/test_comprehensive_audit.py` (`COMPREHENSIVE AUDIT PASSED`).
- [x] CI `.github/workflows/ci.yml` tự cài Rokit `v1.2.0` + `luau-lsp` + `luau 0.751` và chạy đủ 5 bộ kiểm tra (`verify_project`, `test_release`, `test_comprehensive_audit`, `test_security_fuzz`, `test_playtest`).
- [x] Backend Optimistic Concurrency Control (`revision` + `currentLedger` CAS + cờ `writable` + HUD `saveWarning` + FIFO 50 receipts) và guard `DataProfileService.isLoaded` trên toàn bộ remote handler.

## 2. Playtest Matrix (Roblox Studio / Private Server)
- [ ] **Solo (`Play / F5`) + Bot:** Soi X-Ray, hỏi cung, duyệt / bắt giữ, đổi vai Hải Quan ↔ Hành khách.
- [ ] **Đa người chơi (2P & 12P):** Hàng đợi va-li, bảo mật thông tin `selectedIds` chỉ gửi riêng chủ va-li, lớp giấy bạc chì `lead_foil`, thẩm vấn thời gian thực.
- [ ] **3 sự kiện chuyến bay & Destination:** `DOUBLE_BOUNTY`, `STRICT_ORGANIC_BAN`, `RUSH_HOUR`, chuyển điểm đến `TOKYO` → `TROPICAL` → `ROYAL_GALA`.
- [ ] **Giữ đồ, Season Pass & Bảng xếp hạng:** 5 skin va-li, Stamps/Stickers, 6 thành tựu, Season Pass, 2 bảng xếp hạng song ngữ EN/VI.

### Device Emulator (bắt buộc kiểm cả **VI** và **EN**)
| Cỡ màn hình | Chế độ | Kiểm tra chính | VI | EN |
| :--- | :--- | :--- | :---: | :---: |
| `320×568` | Dọc · Touch | Nút Duyệt / Bắt giữ ≥ `46px`, thanh kéo X-Ray nhạy, Shop cuộn mượt | [ ] | [ ] |
| `390×844` | Dọc · Touch | Không vướng thumbstick/jump, chữ rõ ràng không tràn | [ ] | [ ] |
| `844×390` | Ngang · Touch | Roblox topbar inset không che tiêu đề modal / cảnh báo `saveWarning` | [ ] | [ ] |
| `768×1024` | iPad | Quan sát toàn bộ băng chuyền `XrayConveyor` & 2 bảng xếp hạng | [ ] | [ ] |
| `1920×1080` | PC | Phím tắt `Q`/`E`/`B`/`M`, `WorldXrayDisplay`, `FlightBoard` | [ ] | [ ] |

## 3. Asset ID & Badge ID trước khi Publish LIVE
Điền đủ **12 ID** vào [MonetizationConfig.luau](src/shared/MonetizationConfig.luau) + [GameConfig.luau](src/shared/GameConfig.luau) và đổi **`DEV_FREE_TEST_IN_STUDIO = false`**:

| Loại | Key | Giá / Ghi chú | ID |
| :--- | :--- | :---: | :---: |
| GamePass | `vip_chief` | 149 R$ | `0` |
| GamePass | `double_coins` | 199 R$ | `0` |
| GamePass | `xray_pro` | 129 R$ | `0` |
| DevProduct | `coins_s` (+500 Xu) | 49 R$ | `0` |
| DevProduct | `coins_l` (+2,200 Xu) | 149 R$ | `0` |
| DevProduct | `bail_out` | 29 R$ | `0` |
| Badge | `first_catch`, `sharp_eye`, `master_thief`, `winning_five`, `foil_expert`, `terminal_tycoon` | 6 `badgeId` | `0` |

Chạy cổng kiểm tra cuối trước khi mở public:
```powershell
python -X utf8 tools/build_roblox_artifacts.py; python -X utf8 tools/verify_project.py --release
```

## 4. Ảnh thật & Clip cho Roblox / DevOrbit
- [ ] Đối chiếu/cập nhật Icon `512×512` và 3 ảnh in-game thật (`16:9`):
  1. Bàn Hải Quan soi tia X-Ray xuyên va-li trên `XrayConveyor`.
  2. Khoảnh khắc đóng dấu BẮT GIỮ hất va-li vào `DetainChute` đèn còi đỏ.
  3. Khu xếp hàng + 2 bảng xếp hạng song ngữ `Officer` / `Smuggler`.
- [ ] Quay 1 clip `10–15s` cảnh soi X-Ray, hỏi cung và đập dấu.
- [ ] Thay ảnh `D:\GITHUB\DevOrbit\media\covers\airport-customs-chaos.jpg`, sau đó chạy trong `D:\GITHUB\DevOrbit`:
```powershell
python scripts/media_variants.py; python scripts/media_variants.py --check
```
- [ ] Bật API Services trên bản thử riêng, xác minh 5 bước Analytics funnel, mở Public theo [GO_LIVE.md](GO_LIVE.md).
