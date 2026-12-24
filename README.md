# GAME 11: AIRPORT CUSTOMS CHAOS (Soi X-Ray & Buôn Lậu Sân Bay)

Bộ mã nguồn Roblox **Luau `--!strict` + Rojo `7.4.4` + Selene `0.27.1`**, đồng bộ 3 lớp hoàn chỉnh.

## Chơi thử ngay trong 5 giây
1. Mở **`Game_11_Airport_Customs_Chaos_MVP.rbxlx`** bằng **Roblox Studio** → bấm **`Play (F5)`**.
2. Mặc định bạn vào vai **Hải Quan** soi màn hình X-Ray với các AI hành khách (`TouristKai`, `ChefMina`, `GrannyPops`, `AgentDuck`).
3. Bấm nút **`ĐỔI VAI / SWAP ROLE`** trên TopBar để thử ngay vai **Buôn Lậu** (xếp tối đa 4 món, thử thêm `Giấy Bạc Chì` làm nhiễu X-Ray!).
4. Giftcodes: `CUSTOMS11`, `XRAYPRO`, `CHICKENPASS`.

## Kiểm định & Build
```powershell
python tools/build_roblox_artifacts.py
python tools/verify_project.py
python -B tools/test_comprehensive_audit.py
```

## Tính năng mới (3 giai đoạn nâng cấp)
- **Single-Source-of-Truth Map (`tools/map_manifest.json`)**: tự sinh `MapBuilder.luau`, `STUDIO_COMMAND_BAR_BUILD_MAP.luau` và `.rbxlx`.
- **X-Ray Silhouette & Bluffing thật**: kéo thanh tương phản để lộ đồ ngoài dải, Giấy Bạc Chì che tối đa 2 món (kể cả đồ sạch làm mồi nhử), `hd_xray` Lv.1–5 đối kháng `foil_pro`.
- **Kinh tế cân bằng & Sink dài hạn (33.700 Xu)**: khóa đồ hiếm theo Cấp bậc, phạt Xu khi bị bắt, Reputation ảnh hưởng thưởng, 4 Con dấu VFX, 4 Nhãn dán va-li, 6 Cấp bậc & Vé Chuyến Bay 8 mốc.
- **Sân khấu 3D & Multiplayer**: màn hình X-Ray 3D trên cổng, bảng chuyến bay 3D theo 5 điểm đến (`STANDARD`/`TOKYO`/`TROPICAL`/`ROYAL_GALA`/`TOY_FAIR`), hiệu ứng bung hàng cấm 3D, xoay ca Hải Quan + Vai hỗ trợ chó **K9**, mini-game thoát giam, hỏi cung 4 câu bắt mâu thuẫn & chống cày điểm Win-Trading.

## Playtest

Xem [kết quả và những việc cần người thật](PLAYTEST_REPORT.md) cùng [bộ hình ảnh và video](marketing/README.md).
Trong PowerShell 7, chạy `pwsh -NoProfile -File .\tools\playtest.ps1 -OpenStudio` hoặc chọn task số 5 trong VS Code.
Đặt `LUAU_CLI` trỏ tới `luau.exe` để chạy cả mô phỏng. Khi chỉ kiểm thử tự động, bỏ `-OpenStudio`.

## Chuẩn bị phát hành

Làm theo [checklist Go-LIVE](GO_LIVE.md) để điền 6 ID bán hàng, 6 Badge ID, kiểm tra Analytics và cấu hình thiết bị. Trước khi Publish, chạy thêm `python tools/verify_project.py --release`. Chế độ này chặn bản còn bật test miễn phí hoặc thiếu ID thật.
