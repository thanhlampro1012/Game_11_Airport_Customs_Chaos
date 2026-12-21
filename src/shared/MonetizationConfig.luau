--!strict
-- src/shared/MonetizationConfig.luau
-- Cấu hình GamePass & DevProduct F2P cho Game 11: Airport Customs Chaos

local RunService = game:GetService("RunService")

export type Offer = { key: string, assetId: number, nameEn: string, nameVi: string, priceRobux: number }
type Product = Offer & { coins: number }

-- GO_LIVE.md: chỉ dùng 0 cho bản thử. Điền ID số của đúng experience,
-- đặt cờ thành false, build lại rồi chạy python tools/verify_project.py --release.
local MonetizationConfig = {
	DEV_FREE_TEST_IN_STUDIO = true,
	-- Creator Dashboard > Monetization > Passes > Copy Asset ID.
	GAMEPASSES = {
		vip_chief = { key = "vip_chief", assetId = 0, nameEn = "VIP Customs Chief", nameVi = "Trưởng hải quan VIP", priceRobux = 149 },
		double_coins = { key = "double_coins", assetId = 0, nameEn = "2x Terminal Coins", nameVi = "Nhân đôi Xu", priceRobux = 199 },
		xray_pro = { key = "xray_pro", assetId = 0, nameEn = "Pro Foil-Piercing X-Ray", nameVi = "Máy soi X-Ray xuyên chì", priceRobux = 129 },
	} :: { [string]: Offer },
	-- Monetization > Developer Products. Không dùng ID của Pass hoặc icon.
	DEV_PRODUCTS = {
		coins_s = { key = "coins_s", assetId = 0, nameEn = "+500 Coins", nameVi = "+500 Xu", coins = 500, priceRobux = 49 },
		coins_l = { key = "coins_l", assetId = 0, nameEn = "+2,200 Coins", nameVi = "+2.200 Xu", coins = 2200, priceRobux = 149 },
		bail_out = { key = "bail_out", assetId = 0, nameEn = "Instant Bailout", nameVi = "Bảo lãnh tức thì", coins = 0, priceRobux = 29 },
	} :: { [string]: Product },
}

function MonetizationConfig.canUseStudioFreeTest(): boolean
	return MonetizationConfig.DEV_FREE_TEST_IN_STUDIO and RunService:IsStudio()
end

return MonetizationConfig
