--!strict
local BadgeService = game:GetService("BadgeService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Localization = require(Shared:WaitForChild("Localization"))
local DataProfileService = require(script.Parent:WaitForChild("DataProfileService"))

local AchievementService = {}

-- Nguồn Badge ID duy nhất: src/shared/GameConfig.luau, mục ACHIEVEMENTS.
local function award(player: Player, badgeId: number)
	if badgeId <= 0 or player.UserId <= 0 then
		return
	end
	task.spawn(function()
		pcall(function()
			if not BadgeService:UserHasBadgeAsync(player.UserId, badgeId) then
				BadgeService:AwardBadgeAsync(player.UserId, badgeId)
			end
		end)
	end)
end

-- Thử lại huy hiệu Roblox khi vào game, không trả thưởng Xu lần nữa.
function AchievementService.restoreBadges(player: Player)
	local unlocked = DataProfileService.get(player).achievements
	for _, spec in ipairs(GameConfig.ACHIEVEMENTS) do
		if unlocked[spec.id] then
			award(player, spec.badgeId)
		end
	end
end

function AchievementService.check(player: Player, streak: number, caught: boolean, foil: boolean, lang: Localization.Lang, toast: RemoteEvent)
	local p = DataProfileService.get(player)
	local progress = {
		first_catch = if caught then 1 else 0,
		sharp_eye = p.correctCalls,
		master_thief = p.smuggleWins,
		winning_five = streak,
		foil_expert = if caught and foil then 1 else 0,
	} :: { [string]: number }
	for _, spec in ipairs(GameConfig.ACHIEVEMENTS) do
		-- Kiểm tra số dư cuối cùng sau khi cộng thưởng các mốc khác.
		local current = if spec.id == "terminal_tycoon" then p.coins else progress[spec.id]
		if not p.achievements[spec.id] and current >= spec.goal then
			p.achievements[spec.id] = true
			DataProfileService.addCoins(player, spec.reward, false)
			local name = if lang == "vi" then spec.nameVi else spec.nameEn
			toast:FireClient(player, string.format(Localization.t(lang, "achievement_win"), name, spec.reward))
			award(player, spec.badgeId)
		end
	end
end

return AchievementService
