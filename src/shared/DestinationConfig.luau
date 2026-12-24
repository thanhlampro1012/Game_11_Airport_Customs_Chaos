--!strict
-- src/shared/DestinationConfig.luau
-- Luật chuyến bay theo điểm đến (xoay vòng mỗi 4 lượt)

local GameTypes = require(script.Parent:WaitForChild("GameTypes"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

export type DestinationId = GameTypes.DestinationId

export type DestinationSpec = {
	id: DestinationId,
	code: string,
	nameKey: string,
	ruleKey: string,
	accent: Color3,
	unlockItems: { string },
	banOrganicExceptClothes: boolean,
	electronicsBonusMult: number,
	organicCatchBonusMult: number,
	rewardMult: number,
	penaltyMult: number,
	toyCleanMult: number,
	toyRealCatchMult: number,
}

local DestinationConfig = {}

local LIST: { DestinationSpec } = {
	{
		id = "STANDARD",
		code = "INT-01",
		nameKey = "dest_standard",
		ruleKey = "dest_rule_standard",
		accent = Color3.fromRGB(56, 189, 248),
		unlockItems = {},
		banOrganicExceptClothes = false,
		electronicsBonusMult = 1.0,
		organicCatchBonusMult = 1.0,
		rewardMult = 1.0,
		penaltyMult = 1.0,
		toyCleanMult = 1.0,
		toyRealCatchMult = 1.0,
	},
	{
		id = "TOKYO",
		code = "HND-09",
		nameKey = "dest_tokyo",
		ruleKey = "dest_rule_tokyo",
		accent = Color3.fromRGB(244, 114, 182),
		unlockItems = { "robo_cat", "karaoke_speaker" },
		banOrganicExceptClothes = false,
		electronicsBonusMult = 1.35,
		organicCatchBonusMult = 1.0,
		rewardMult = 1.0,
		penaltyMult = 1.0,
		toyCleanMult = 1.0,
		toyRealCatchMult = 1.0,
	},
	{
		id = "TROPICAL",
		code = "BALI-04",
		nameKey = "dest_tropical",
		ruleKey = "dest_rule_tropical",
		accent = Color3.fromRGB(74, 222, 128),
		unlockItems = {},
		banOrganicExceptClothes = true,
		electronicsBonusMult = 1.0,
		organicCatchBonusMult = 1.4,
		rewardMult = 1.0,
		penaltyMult = 1.0,
		toyCleanMult = 1.0,
		toyRealCatchMult = 1.0,
	},
	{
		id = "ROYAL_GALA",
		code = "RYL-77",
		nameKey = "dest_royal",
		ruleKey = "dest_rule_royal",
		accent = Color3.fromRGB(251, 191, 36),
		unlockItems = { "dragon_egg", "gold_brick" },
		banOrganicExceptClothes = false,
		electronicsBonusMult = 1.0,
		organicCatchBonusMult = 1.0,
		rewardMult = 1.4,
		penaltyMult = 1.4,
		toyCleanMult = 1.0,
		toyRealCatchMult = 1.0,
	},
	{
		id = "TOY_FAIR",
		code = "TOY-12",
		nameKey = "dest_toy",
		ruleKey = "dest_rule_toy",
		accent = Color3.fromRGB(167, 139, 250),
		unlockItems = {},
		banOrganicExceptClothes = false,
		electronicsBonusMult = 1.0,
		organicCatchBonusMult = 1.0,
		rewardMult = 1.0,
		penaltyMult = 1.0,
		toyCleanMult = 2.0,
		toyRealCatchMult = 1.5,
	},
}

local BY_ID: { [DestinationId]: DestinationSpec } = {}
for _, spec in ipairs(LIST) do
	BY_ID[spec.id] = spec
end

DestinationConfig.ROTATION_ROUNDS = 4
DestinationConfig.LIST = LIST

function DestinationConfig.get(id: DestinationId): DestinationSpec
	return BY_ID[id] or LIST[1]
end

function DestinationConfig.forRound(roundNumber: number): DestinationSpec
	local slot = math.floor(math.max(0, roundNumber - 1) / DestinationConfig.ROTATION_ROUNDS)
	return LIST[(slot % #LIST) + 1]
end

function DestinationConfig.isUnlockedByDestination(id: DestinationId, itemId: string): boolean
	local spec = DestinationConfig.get(id)
	return table.find(spec.unlockItems, itemId) ~= nil
end

function DestinationConfig.isItemUnlocked(id: DestinationId, rank: number, item: typeof(GameConfig.ITEMS[1])): boolean
	return rank >= item.unlockRank or DestinationConfig.isUnlockedByDestination(id, item.id)
end

-- Chỉ cập nhật danh sách đang soạn. Va-li đã gửi có bản sao riêng trên server.
function DestinationConfig.pruneLockedItems(id: DestinationId, rank: number, selection: { string })
	for _, item in ipairs(GameConfig.ITEMS) do
		if not DestinationConfig.isItemUnlocked(id, rank, item) then
			local index = table.find(selection, item.id)
			if index then
				table.remove(selection, index)
			end
		end
	end
end

return DestinationConfig
