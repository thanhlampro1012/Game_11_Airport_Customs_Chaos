--!strict
-- src/shared/GameConfig.luau
-- Dữ liệu vật phẩm soi X-Ray, câu khai báo, nâng cấp F2P, cosmetic sinks & AI Bot cho Game 11: Airport Customs Chaos

type Declaration = { en: string, vi: string, itemId: string? }

export type Skin = {
	id: string, nameEn: string, nameVi: string, price: number,
	color: Color3, trim: Color3, material: Enum.Material,
}
export type StampStyle = {
	id: string, nameEn: string, nameVi: string, price: number,
	approveColor: Color3, detainColor: Color3, bgColor: Color3,
}
export type StickerStyle = {
	id: string, nameEn: string, nameVi: string, price: number,
	color: Color3, mark: string,
}
export type RankSpec = {
	index: number, minScore: number, nameEn: string, nameVi: string, color: Color3,
}
export type SeasonTier = {
	tier: number, xp: number, rewardCoins: number, bonusSticker: string?, bonusStamp: string?, vipExtraCoins: number,
}
export type Achievement = {
	id: string, nameEn: string, nameVi: string, goal: number, reward: number, badgeId: number,
}
export type QuestionSpec = {
	id: string,
	prompt: string,
	replies: { string },
	stammer: string,
	contradictOnSafe: ("METAL" | "ORGANIC" | "NOISY")?,
}

local GameConfig = {
	MAP_FOLDER_NAME = "AirportCustomsMap",
	PACK_SEC = 14,
	INSPECT_SEC = 18,
	AI_INSPECT_SEC = 4,
	VERDICT_SEC = 5,
	MAX_BAG_ITEMS = 4,
	MAX_FOIL_OBSCURED = 2,
	MAX_ACTIVE_DUTY_OFFICERS = 1,
	WIN_TRADE_LIMIT = 2,
	INTERROGATION = {
		REPLY_SECONDS = 4,
		DEFAULT_REPLY = 1,
		BOT_CLUE_CHANCE = 0.28,
		CONTRABAND_BONUS = 0.12,
		QUESTIONS = {
			{
				id = "noise",
				prompt = "interrogate_noise",
				replies = { "interrogate_wheels", "interrogate_alarm" },
				stammer = "interrogate_stammer_noise",
				contradictOnSafe = "NOISY",
			},
			{
				id = "pocket",
				prompt = "interrogate_pocket",
				replies = { "interrogate_socks", "interrogate_zipper" },
				stammer = "interrogate_stammer_pocket",
				contradictOnSafe = nil,
			},
			{
				id = "metal",
				prompt = "interrogate_metal_q",
				replies = { "interrogate_no_metal", "interrogate_some_metal" },
				stammer = "interrogate_all_metal",
				contradictOnSafe = "METAL",
			},
			{
				id = "organic",
				prompt = "interrogate_organic_q",
				replies = { "interrogate_no_organic", "interrogate_snack_only" },
				stammer = "interrogate_stammer_organic",
				contradictOnSafe = "ORGANIC",
			},
		} :: { QuestionSpec },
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
		FULL_AUTOFOCUS_LEVEL = 5,
		BAND_ICON_LEVEL = 4,
		FAST_STAMP_SEC = 8,
		FAST_STAMP_BONUS = 0.10,
		SWEEP_SECONDS = 0.58,
	},

	STARTING_COINS = 300,
	STARTING_REPUTATION = 100,
	VIP_REP_MULTIPLIER = 1.2,
	REP_RECOVERY = 2,
	DETAINED_PENALTY = 15,
	DETENTION_SEC = 15,
	JAIL_FLIGHT_SEC = 0.72,
	JAIL_MINI_REDUCE_SEC = 3,
	JAIL_MINI_MAX_HITS = 2,
	WRONG_DETAIN_PENALTY = 15,
	CORRECT_DETAIN_REWARD = 185,
	CORRECT_APPROVE_REWARD = 115,
	K9_ASSIST_REWARD = 50,
	SMUGGLE_CLEAN_BONUS = 50,
	CONFISCATION_FINE_RATE = 0.5,

	DETAIN_SLIDE_IMPULSE = Vector3.new(-68, 22, 0),
	BOARDING_POS = Vector3.new(28, 3, -12),
	JAIL_POS = Vector3.new(-30, 3, -12),
	OFFICER_POS = Vector3.new(0, 3, 13),

	ITEMS = {
		{ id = "bread", unlockRank = 0, nameEn = "Baguette", nameVi = "Bánh Mì", contraband = false, xrayTint = "ORGANIC", reward = 25, penalty = 0 },
		{ id = "clothes", unlockRank = 0, nameEn = "Socks Pack", nameVi = "Vớ Du Lịch", contraband = false, xrayTint = "ORGANIC", reward = 20, penalty = 0 },
		{ id = "laptop", unlockRank = 0, nameEn = "Old Laptop", nameVi = "Laptop Cũ", contraband = false, xrayTint = "METAL", reward = 40, penalty = 0 },
		{ id = "chicken", unlockRank = 0, nameEn = "Live Chicken", nameVi = "Gà Sống!", contraband = true, xrayTint = "ORGANIC", reward = 125, penalty = 65 },
		{ id = "gold_brick", unlockRank = 0, nameEn = "Fake Gold", nameVi = "Vàng Giả", contraband = true, xrayTint = "METAL", reward = 155, penalty = 85 },
		{ id = "rubber_snake", unlockRank = 0, nameEn = "Giant Snake", nameVi = "Rắn Nhựa", contraband = true, xrayTint = "ORGANIC", reward = 110, penalty = 55 },
		{ id = "tick_clock", unlockRank = 2, nameEn = "Ticking Clock", nameVi = "Đồng Hồ Tích Tắc", contraband = true, xrayTint = "DANGER", reward = 195, penalty = 110 },
		{ id = "mystery_potion", unlockRank = 1, nameEn = "Fizz Potion", nameVi = "Thuốc Bí Ẩn", contraband = true, xrayTint = "DANGER", reward = 165, penalty = 90 },
		{ id = "lead_foil", unlockRank = 0, nameEn = "Lead Foil", nameVi = "Giấy Bạc Chì", contraband = false, xrayTint = "METAL", reward = 10, penalty = 0 },
		{ id = "dragon_egg", seasonTag = "LUNAR_NEW_YEAR", unlockRank = 3, nameEn = "Dragon Egg", nameVi = "Trứng Rồng", contraband = true, xrayTint = "DANGER", reward = 380, penalty = 220 },
		{ id = "karaoke_speaker", seasonTag = "FESTIVAL", unlockRank = 1, nameEn = "Karaoke Speaker", nameVi = "Loa Kẹo Kéo", contraband = true, xrayTint = "METAL", reward = 175, penalty = 95 },
		{ id = "robo_cat", seasonTag = "FUTURE", unlockRank = 2, nameEn = "Robo Cat", nameVi = "Mèo Máy", contraband = true, xrayTint = "METAL", reward = 185, penalty = 100 },
		{ id = "toy_clock", seasonTag = "TOY_FAIR", unlockRank = 0, nameEn = "Toy Clock", nameVi = "Đồng Hồ Đồ Chơi", contraband = false, xrayTint = "METAL", reward = 50, penalty = 0 },
		{ id = "plush_chicken", seasonTag = "TOY_FAIR", unlockRank = 0, nameEn = "Plush Chicken", nameVi = "Gà Bông", contraband = false, xrayTint = "ORGANIC", reward = 45, penalty = 0 },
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
		{ id = "royal_gold", nameEn = "Dragon Gold", nameVi = "Va-li Vàng Rồng", price = 1800, color = Color3.fromRGB(255, 194, 42), trim = Color3.fromRGB(146, 25, 44), material = Enum.Material.Metal },
		{ id = "cyber_neon", nameEn = "Cyberpunk", nameVi = "Va-li Cyberpunk", price = 1400, color = Color3.fromRGB(23, 224, 255), trim = Color3.fromRGB(126, 34, 206), material = Enum.Material.Neon },
		{ id = "chicken_plush", nameEn = "Plush Chicken", nameVi = "Va-li Gà Bông", price = 750, color = Color3.fromRGB(255, 246, 184), trim = Color3.fromRGB(234, 88, 12), material = Enum.Material.Fabric },
		{ id = "stealth_agent", nameEn = "Stealth Agent", nameVi = "Va-li Điệp Viên", price = 2400, color = Color3.fromRGB(18, 24, 37), trim = Color3.fromRGB(52, 211, 153), material = Enum.Material.Metal },
	} :: { Skin },

	DEFAULT_STAMP = "classic",
	STAMPS = {
		{ id = "classic", nameEn = "Classic Ink", nameVi = "Mực Cổ Điển", price = 0, approveColor = Color3.fromRGB(74, 252, 156), detainColor = Color3.fromRGB(255, 97, 87), bgColor = Color3.fromRGB(5, 14, 26) },
		{ id = "inferno", nameEn = "Inferno Seal", nameVi = "Con Dấu Lửa", price = 1200, approveColor = Color3.fromRGB(253, 224, 71), detainColor = Color3.fromRGB(249, 115, 22), bgColor = Color3.fromRGB(48, 12, 10) },
		{ id = "cyber", nameEn = "Holo Cyber", nameVi = "Dấu Hologram", price = 1800, approveColor = Color3.fromRGB(34, 211, 238), detainColor = Color3.fromRGB(232, 121, 249), bgColor = Color3.fromRGB(14, 18, 46) },
		{ id = "royal", nameEn = "Imperial Gold", nameVi = "Ấn Hoàng Gia", price = 2800, approveColor = Color3.fromRGB(250, 204, 21), detainColor = Color3.fromRGB(244, 63, 94), bgColor = Color3.fromRGB(34, 20, 4) },
	} :: { StampStyle },

	DEFAULT_STICKER = "boarding",
	STICKERS = {
		{ id = "boarding", nameEn = "Paper Tag", nameVi = "Thẻ Giấy", price = 0, color = Color3.fromRGB(254, 249, 195), mark = "✈" },
		{ id = "vip_star", nameEn = "Gold Star", nameVi = "Sao Vàng", price = 850, color = Color3.fromRGB(251, 191, 36), mark = "★" },
		{ id = "danger_tape", nameEn = "Hazard Tape", nameVi = "Băng Cảnh Báo", price = 1350, color = Color3.fromRGB(239, 68, 68), mark = "!" },
		{ id = "neon_paw", nameEn = "K9 Paw", nameVi = "Dấu Chân K9", price = 1950, color = Color3.fromRGB(34, 211, 238), mark = "✦" },
	} :: { StickerStyle },

	RANKS = {
		{ index = 0, minScore = 0, nameEn = "Cadet", nameVi = "Thực Tập", color = Color3.fromRGB(148, 163, 184) },
		{ index = 1, minScore = 5, nameEn = "Inspector", nameVi = "Kiểm Soát", color = Color3.fromRGB(94, 234, 212) },
		{ index = 2, minScore = 15, nameEn = "Senior", nameVi = "Chuyên Viên", color = Color3.fromRGB(56, 189, 248) },
		{ index = 3, minScore = 30, nameEn = "Captain", nameVi = "Đội Trưởng", color = Color3.fromRGB(251, 191, 36) },
		{ index = 4, minScore = 60, nameEn = "Director", nameVi = "Cục Trưởng", color = Color3.fromRGB(244, 114, 182) },
		{ index = 5, minScore = 100, nameEn = "Legend", nameVi = "Huyền Thoại", color = Color3.fromRGB(253, 224, 71) },
	} :: { RankSpec },

	SEASON_PASS = {
		{ tier = 1, xp = 50, rewardCoins = 120, bonusSticker = nil, bonusStamp = nil, vipExtraCoins = 60 },
		{ tier = 2, xp = 120, rewardCoins = 180, bonusSticker = nil, bonusStamp = nil, vipExtraCoins = 90 },
		{ tier = 3, xp = 210, rewardCoins = 240, bonusSticker = "vip_star", bonusStamp = nil, vipExtraCoins = 120 },
		{ tier = 4, xp = 320, rewardCoins = 320, bonusSticker = nil, bonusStamp = nil, vipExtraCoins = 160 },
		{ tier = 5, xp = 450, rewardCoins = 400, bonusSticker = nil, bonusStamp = "inferno", vipExtraCoins = 200 },
		{ tier = 6, xp = 600, rewardCoins = 500, bonusSticker = nil, bonusStamp = nil, vipExtraCoins = 250 },
		{ tier = 7, xp = 780, rewardCoins = 650, bonusSticker = "neon_paw", bonusStamp = nil, vipExtraCoins = 300 },
		{ tier = 8, xp = 1000, rewardCoins = 1000, bonusSticker = nil, bonusStamp = "royal", vipExtraCoins = 500 },
	} :: { SeasonTier },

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
		{ id = "hd_xray", nameEn = "HD X-Ray Lens", nameVi = "Thấu Kính X-Ray HD", baseCost = 280, stepCost = 260, maxLevel = 5 },
		{ id = "foil_pro", nameEn = "Lead Lining", nameVi = "Lót Chì Ngụy Trang", baseCost = 320, stepCost = 280, maxLevel = 5 },
		{ id = "fast_stamp", nameEn = "Turbo Stamp", nameVi = "Con Dấu Nhanh", baseCost = 300, stepCost = 250, maxLevel = 5 },
		{ id = "gold_luggage", nameEn = "Gold Suitcase", nameVi = "Va-li Vàng", baseCost = 360, stepCost = 320, maxLevel = 5 },
	},

	GIFTCODES = {
		CUSTOMS11 = 250,
		XRAYPRO = 300,
		CHICKENPASS = 350,
		FLIGHT2026 = 400,
		K9SQUAD = 300,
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

function GameConfig.reputationMultiplier(rep: number): number
	if rep >= 90 then
		return 1.2
	elseif rep >= 50 then
		return 1.0
	elseif rep >= 20 then
		return 0.8
	end
	return 0.6
end

function GameConfig.rankForScore(score: number): number
	local rank = 0
	for _, spec in ipairs(GameConfig.RANKS) do
		if score >= spec.minScore then
			rank = spec.index
		end
	end
	return rank
end

function GameConfig.findSkin(id: string): Skin?
	for _, skin in ipairs(GameConfig.SKINS) do
		if skin.id == id then
			return skin
		end
	end
	return nil
end

function GameConfig.findStamp(id: string): StampStyle?
	for _, stamp in ipairs(GameConfig.STAMPS) do
		if stamp.id == id then
			return stamp
		end
	end
	return nil
end

function GameConfig.findSticker(id: string): StickerStyle?
	for _, sticker in ipairs(GameConfig.STICKERS) do
		if sticker.id == id then
			return sticker
		end
	end
	return nil
end

return GameConfig
