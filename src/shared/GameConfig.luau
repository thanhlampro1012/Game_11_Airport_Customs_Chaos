--!strict
-- src/shared/GameConfig.luau
-- Dữ liệu vật phẩm soi X-Ray, câu khai báo, nâng cấp F2P & AI Bot cho Game 11: Airport Customs Chaos

type Declaration = { en: string, vi: string, itemId: string? }

export type Skin = {
	id: string, nameEn: string, nameVi: string, price: number,
	color: Color3, trim: Color3, material: Enum.Material,
}
export type Achievement = {
	id: string, nameEn: string, nameVi: string, goal: number, reward: number, badgeId: number,
}

local GameConfig = {
	MAP_FOLDER_NAME = "AirportCustomsMap",
	PACK_SEC = 14,
	INSPECT_SEC = 18,
	AI_INSPECT_SEC = 4,
	VERDICT_SEC = 5,
	MAX_BAG_ITEMS = 4,
	INTERROGATION = {
		REPLY_SECONDS = 4,
		DEFAULT_REPLY = 1,
		BOT_CLUE_CHANCE = 0.28,
		CONTRABAND_BONUS = 0.12,
		QUESTIONS = {
			{ prompt = "interrogate_noise", replies = { "interrogate_wheels", "interrogate_alarm" }, stammer = "interrogate_stammer_noise" },
			{ prompt = "interrogate_pocket", replies = { "interrogate_socks", "interrogate_zipper" }, stammer = "interrogate_stammer_pocket" },
		},
	},
	FLIGHT_EVENT_MIN_GAP = 4,
	FLIGHT_EVENT_MAX_GAP = 5,
	RUSH_INSPECT_SEC = 10,
	RUSH_SPEED = 1.5,
	XRAY_CONTRAST = {
		DEFAULT = 20,
		METAL_START = 35,
		DANGER_START = 70,
		AUTO_FOCUS_LEVEL = 2,
		SWEEP_SECONDS = 0.58,
	},

	STARTING_COINS = 300,
	STARTING_REPUTATION = 100,
	VIP_REP_MULTIPLIER = 1.2,
	REP_RECOVERY = 2,
	DETAINED_PENALTY = 15,
	DETENTION_SEC = 15,
	WRONG_DETAIN_PENALTY = 15,
	CORRECT_DETAIN_REWARD = 160,
	CORRECT_APPROVE_REWARD = 90,
	SMUGGLE_CLEAN_BONUS = 60,

	DETAIN_SLIDE_IMPULSE = Vector3.new(-68, 22, 0),
	BOARDING_POS = Vector3.new(28, 3, -12),
	JAIL_POS = Vector3.new(-30, 3, -12),
	OFFICER_POS = Vector3.new(0, 3, 6),

	ITEMS = {
		{ id = "bread", nameEn = "Baguette", nameVi = "Bánh Mì", contraband = false, xrayTint = "ORGANIC", reward = 20, penalty = 0 },
		{ id = "clothes", nameEn = "Socks Pack", nameVi = "Vớ Du Lịch", contraband = false, xrayTint = "ORGANIC", reward = 15, penalty = 0 },
		{ id = "laptop", nameEn = "Old Laptop", nameVi = "Laptop Cũ", contraband = false, xrayTint = "METAL", reward = 35, penalty = 0 },
		{ id = "chicken", nameEn = "Live Chicken", nameVi = "Gà Sống!", contraband = true, xrayTint = "ORGANIC", reward = 140, penalty = 70 },
		{ id = "gold_brick", nameEn = "Fake Gold", nameVi = "Vàng Giả", contraband = true, xrayTint = "METAL", reward = 190, penalty = 90 },
		{ id = "rubber_snake", nameEn = "Giant Snake", nameVi = "Rắn Nhựa", contraband = true, xrayTint = "ORGANIC", reward = 120, penalty = 50 },
		{ id = "tick_clock", nameEn = "Ticking Clock", nameVi = "Đồng Hồ Tích Tắc", contraband = true, xrayTint = "DANGER", reward = 260, penalty = 120 },
		{ id = "mystery_potion", nameEn = "Fizz Potion", nameVi = "Thuốc Bí Ẩn", contraband = true, xrayTint = "DANGER", reward = 210, penalty = 100 },
		{ id = "lead_foil", nameEn = "Lead Foil", nameVi = "Giấy Bạc Chì", contraband = false, xrayTint = "METAL", reward = 10, penalty = 0 },
		{ id = "dragon_egg", seasonTag = "LUNAR_NEW_YEAR", nameEn = "Dragon Egg", nameVi = "Trứng Rồng", contraband = true, xrayTint = "DANGER", reward = 600, penalty = 300 },
		{ id = "karaoke_speaker", seasonTag = "FESTIVAL", nameEn = "Karaoke Speaker", nameVi = "Loa Kẹo Kéo", contraband = true, xrayTint = "METAL", reward = 225, penalty = 105 },
		{ id = "robo_cat", seasonTag = "FUTURE", nameEn = "Robo Cat", nameVi = "Mèo Máy", contraband = true, xrayTint = "METAL", reward = 240, penalty = 110 },
		{ id = "toy_clock", seasonTag = "TOY_FAIR", nameEn = "Toy Clock", nameVi = "Đồng Hồ Đồ Chơi", contraband = false, xrayTint = "METAL", reward = 45, penalty = 0 },
		{ id = "plush_chicken", seasonTag = "TOY_FAIR", nameEn = "Plush Chicken", nameVi = "Gà Bông", contraband = false, xrayTint = "ORGANIC", reward = 40, penalty = 0 },
	},

	DECLARATIONS = {
		{ en = "Just snacks for grandma, officer!", vi = "Chỉ có bánh kẹo biếu bà thôi ạ!" },
		{ en = "Work laptop and clean laundry.", vi = "Laptop đi làm với quần áo sạch." },
		{ en = "Nothing ticking, I promise!", vi = "Không có gì kêu tích tắc đâu!" },
		{ en = "Gift souvenirs from my vacation.", vi = "Quà lưu niệm chuyến du lịch thôi!" },
		{ itemId = "dragon_egg", en = "Breakfast. If it hatches, it's my pet.", vi = "Bữa sáng ạ. Nếu nó nở thì là thú cưng!" },
		{ itemId = "karaoke_speaker", en = "That echo? My suitcase loves karaoke.", vi = "Tiếng vọng ấy ạ? Va-li em mê hát karaoke!" },
		{ itemId = "robo_cat", en = "My cat only eats batteries.", vi = "Mèo nhà em chỉ ăn pin thôi ạ!" },
		{ itemId = "toy_clock", en = "It ticks, but it's always recess.", vi = "Có tích tắc, nhưng lúc nào cũng giờ ra chơi!" },
		{ itemId = "plush_chicken", en = "My chicken lays cotton balls.", vi = "Gà nhà em chỉ đẻ bông gòn!" },
	} :: { Declaration },

	BOT_NAMES = { "TouristKai", "ChefMina", "GrannyPops", "AgentDuck" },

	DEFAULT_SKIN = "classic_amber",
	SKINS = {
		{ id = "classic_amber", nameEn = "Classic Amber", nameVi = "Hổ Phách Cổ Điển", price = 0, color = Color3.fromRGB(245, 158, 11), trim = Color3.fromRGB(30, 41, 59), material = Enum.Material.SmoothPlastic },
		{ id = "royal_gold", nameEn = "Dragon Gold", nameVi = "Va-li Vàng Rồng", price = 1200, color = Color3.fromRGB(255, 194, 42), trim = Color3.fromRGB(146, 25, 44), material = Enum.Material.Metal },
		{ id = "cyber_neon", nameEn = "Cyberpunk", nameVi = "Va-li Cyberpunk", price = 900, color = Color3.fromRGB(23, 224, 255), trim = Color3.fromRGB(126, 34, 206), material = Enum.Material.Neon },
		{ id = "chicken_plush", nameEn = "Plush Chicken", nameVi = "Va-li Gà Bông", price = 450, color = Color3.fromRGB(255, 246, 184), trim = Color3.fromRGB(234, 88, 12), material = Enum.Material.Fabric },
		{ id = "stealth_agent", nameEn = "Stealth Agent", nameVi = "Va-li Điệp Viên", price = 1500, color = Color3.fromRGB(18, 24, 37), trim = Color3.fromRGB(52, 211, 153), material = Enum.Material.Metal },
	} :: { Skin },

	-- Điền 6 Badge ID tại đây. AchievementService đọc cùng danh sách khi cấp và khôi phục.
	ACHIEVEMENTS = {
		{ id = "first_catch", nameEn = "First Bust", nameVi = "Bắt Lần Đầu", goal = 1, reward = 100, badgeId = 0 },
		{ id = "sharp_eye", nameEn = "Sharp Eye", nameVi = "Thánh Soi", goal = 10, reward = 300, badgeId = 0 },
		{ id = "master_thief", nameEn = "Master Thief", nameVi = "Siêu Đạo Chích", goal = 5, reward = 250, badgeId = 0 },
		{ id = "winning_five", nameEn = "Five in a Row", nameVi = "Chuỗi Thắng 5", goal = 5, reward = 350, badgeId = 0 },
		{ id = "foil_expert", nameEn = "Foil Expert", nameVi = "Chuyên Gia Xuyên Chì", goal = 1, reward = 200, badgeId = 0 },
		{ id = "terminal_tycoon", nameEn = "Terminal Tycoon", nameVi = "Đại Gia Nhà Ga", goal = 5000, reward = 500, badgeId = 0 },
	} :: { Achievement },

	F2P_UPGRADES = {
		{ id = "hd_xray", nameEn = "HD X-Ray Lens", nameVi = "Thấu Kính X-Ray HD", baseCost = 180, stepCost = 150, maxLevel = 5 },
		{ id = "foil_pro", nameEn = "Lead Lining", nameVi = "Lót Chì Ngụy Trang", baseCost = 220, stepCost = 160, maxLevel = 5 },
		{ id = "fast_stamp", nameEn = "Turbo Stamp", nameVi = "Con Dấu Nhanh", baseCost = 200, stepCost = 140, maxLevel = 5 },
		{ id = "gold_luggage", nameEn = "Gold Suitcase", nameVi = "Va-li Vàng", baseCost = 260, stepCost = 190, maxLevel = 5 },
	},

	GIFTCODES = {
		CUSTOMS11 = 250,
		XRAYPRO = 300,
		CHICKENPASS = 350,
	} :: { [string]: number },

	DAILY_REWARDS = { 90, 140, 200, 280, 380, 500, 750 },
	DAILY_QUEST_GOAL = 4,
	DAILY_QUEST_REWARD = 300,
}

-- Chỉ dùng khi AI ra quyết định. Giữ nguyên xác suất cho va-li có tối đa một món cấm.
function GameConfig.aiCatchChance(bannedCount: number, foil: boolean, foilLevel: number): number
	local base = if bannedCount > 0 then (if foil then 0.28 else 0.62) else 0.14
	local extra = math.max(0, bannedCount - 1) * 0.10
	return math.clamp(base - foilLevel * 0.05 + extra, 0.08, 0.90)
end

function GameConfig.findSkin(id: string): Skin?
	for _, skin in ipairs(GameConfig.SKINS) do
		if skin.id == id then
			return skin
		end
	end
	return nil
end

return GameConfig
