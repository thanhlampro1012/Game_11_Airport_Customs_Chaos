--!strict
-- Onboarding một lần cho mỗi người chơi. Các tên này là mã Analytics nội bộ.
local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")
local DataProfileService = require(script.Parent:WaitForChild("DataProfileService"))

local OnboardingService = {}
export type Milestone = "Joined" | "FirstScanOrBag" | "RoleChanged" | "FirstUpgrade" | "ShopOpened"
local steps: { Milestone } = { "Joined", "FirstScanOrBag", "RoleChanged", "FirstUpgrade", "ShopOpened" }

local retrying: { [Player]: boolean } = {}

local function sendPending(player: Player): boolean
	local profile = DataProfileService.get(player)
	local sent = profile.onboardingSent
	while sent < #steps and profile.onboardingSeen[steps[sent + 1]] do
		local index = sent + 1
		local ok = pcall(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, index, steps[index])
		end)
		if not ok then
			return false
		end
		sent = index
		DataProfileService.saveOnboardingProgress(player, sent)
	end
	return true
end

function OnboardingService.record(player: Player, milestone: Milestone)
	if RunService:IsStudio() or not DataProfileService.isLoaded(player) then
		return
	end
	local profile = DataProfileService.get(player)
	local sent = profile.onboardingSent
	local seen = profile.onboardingSeen
	if sent >= #steps or (seen[milestone] and milestone ~= "Joined" and (retrying[player] or not seen[steps[sent + 1]])) then
		return
	end

	-- Giữ mốc đến sớm cho đến khi đủ các bước trước, kể cả khi vào lại server.
	if not seen[milestone] then
		seen[milestone] = true
		DataProfileService.saveOnboardingProgress(player, sent)
	end
	if sendPending(player) or retrying[player] then
		return
	end

	-- Tự thử lại cả mốc cuối. Không chặn vòng chơi hoặc gửi lại mốc đã thành công.
	retrying[player] = true
	task.spawn(function()
		for _, seconds in ipairs({ 2, 5, 15 }) do
			task.wait(seconds)
			if not DataProfileService.isLoaded(player) or sendPending(player) then
				break
			end
		end
		retrying[player] = nil
	end)
end

return OnboardingService
