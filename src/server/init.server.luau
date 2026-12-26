--!strict
-- src/server/init.server.luau
-- Khởi chạy Server cho Game 11: Airport Customs Chaos

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local Localization = require(Shared:WaitForChild("Localization"))

local CustomsRoundService = require(script:WaitForChild("CustomsRoundService"))
local DataProfileService = require(script:WaitForChild("DataProfileService"))
local OnboardingService = require(script:WaitForChild("OnboardingService"))
local LeaderboardService = require(script:WaitForChild("LeaderboardService"))
local MapBuilder = require(script:WaitForChild("MapBuilder"))
local MonetizationService = require(script:WaitForChild("MonetizationService"))
local SecurityGuard = require(script:WaitForChild("SecurityGuard"))

local oldFolder = ReplicatedStorage:FindFirstChild(RemoteNames.FOLDER_NAME)
if oldFolder then
	oldFolder:Destroy()
end
local remotesFolder = Instance.new("Folder")
remotesFolder.Name = RemoteNames.FOLDER_NAME
remotesFolder.Parent = ReplicatedStorage

local function makeRemote(name: string): RemoteEvent
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = remotesFolder
	return ev
end

local submitBagRemote = makeRemote(RemoteNames.SUBMIT_BAG)
local decisionRemote = makeRemote(RemoteNames.OFFICER_DECISION)
local interrogateRemote = makeRemote(RemoteNames.INTERROGATE)
local specialRemote = makeRemote(RemoteNames.SPECIAL_ACTION)
local switchRoleRemote = makeRemote(RemoteNames.SWITCH_ROLE)
local onboardingRemote = makeRemote(RemoteNames.ONBOARDING_ACTION)
local shopRemote = makeRemote(RemoteNames.SHOP_ACTION)
local monetizeRemote = makeRemote(RemoteNames.MONETIZE_REQUEST)
local langRemote = makeRemote(RemoteNames.SET_LANGUAGE)
local stateSyncRemote = makeRemote(RemoteNames.STATE_SYNC)
local toastRemote = makeRemote(RemoteNames.TOAST_NOTIFY)

local mapFolder = MapBuilder.ensureMapBuilt()
DataProfileService.init()
LeaderboardService.init(mapFolder)
MonetizationService.init({
	isDetained = CustomsRoundService.isDetained,
	bailOut = CustomsRoundService.bailOut,
	refresh = CustomsRoundService.refresh,
	notify = function(player: Player, key: string, nameEn: string, nameVi: string)
		local lang = CustomsRoundService.getLanguage(player)
		local name = if lang == "vi" then nameVi else nameEn
		toastRemote:FireClient(player, string.format(Localization.t(lang, key), name))
	end,
})
CustomsRoundService.init(mapFolder, { stateSync = stateSyncRemote, toastNotify = toastRemote })

local function onJoin(player: Player)
	if player.Parent ~= Players then
		return
	end
	DataProfileService.loadPlayer(player)
	if player.Parent ~= Players or not DataProfileService.isLoaded(player) then
		return
	end
	MonetizationService.preloadPlayerPasses(player)
	if player.Parent ~= Players or not DataProfileService.isLoaded(player) then
		return
	end
	CustomsRoundService.onPlayerAdded(player)
	OnboardingService.record(player, "Joined")
end

Players.PlayerAdded:Connect(onJoin)
Players.PlayerRemoving:Connect(function(plr: Player)
	CustomsRoundService.onPlayerRemoving(plr.UserId)
	LeaderboardService.removePlayer(plr.UserId)
	MonetizationService.cleanupPlayer(plr.UserId)
	DataProfileService.cleanupPlayer(plr.UserId)
	SecurityGuard.cleanupPlayer(plr.UserId)
end)

for _, plr in ipairs(Players:GetPlayers()) do
	task.spawn(onJoin, plr)
end

submitBagRemote.OnServerEvent:Connect(function(player: Player, listRaw: unknown)
	if not SecurityGuard.checkRateLimit(player, "bag", 0.4, 3) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	local clean = SecurityGuard.sanitizeBagList(listRaw)
	if clean then
		CustomsRoundService.handleSubmitBag(player, clean)
	end
end)

decisionRemote.OnServerEvent:Connect(function(player: Player, decisionRaw: unknown, round: unknown)
	if not SecurityGuard.checkRateLimit(player, "verdict", 0.3, 4) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	if type(round) ~= "number" or round < 1 or round % 1 ~= 0 then
		return
	end
	if decisionRaw == "approve" or decisionRaw == "detain" then
		CustomsRoundService.handleOfficerDecision(player, decisionRaw :: "approve" | "detain", round)
	end
end)

interrogateRemote.OnServerEvent:Connect(function(player: Player, action: unknown, choice: unknown, round: unknown)
	if not SecurityGuard.checkRateLimit(player, "interrogate", 0.25, 4) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	if action ~= "ask" and action ~= "answer" then
		return
	end
	if type(choice) ~= "number" or choice % 1 ~= 0 or choice < 1 or choice > 4 then
		return
	end
	if type(round) ~= "number" or round < 1 or round % 1 ~= 0 then
		return
	end
	CustomsRoundService.handleInterrogation(player, action :: "ask" | "answer", choice, round)
end)

specialRemote.OnServerEvent:Connect(function(player: Player, action: unknown, arg: unknown)
	if not SecurityGuard.checkRateLimit(player, "special", 0.35, 3) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	if not SecurityGuard.isSafeShortString(action, 20) then
		return
	end
	if type(arg) ~= "number" or arg % 1 ~= 0 or arg < 0 then
		return
	end
	CustomsRoundService.handleSpecialAction(player, action :: string, arg :: number)
end)

switchRoleRemote.OnServerEvent:Connect(function(player: Player)
	if not SecurityGuard.checkRateLimit(player, "role", 0.4, 3) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	CustomsRoundService.handleSwitchRole(player)
end)

-- Client chỉ báo hai tương tác UI. Server quyết định mốc và kiểm tra vòng soi.
onboardingRemote.OnServerEvent:Connect(function(player: Player, action: unknown, round: unknown)
	if not SecurityGuard.checkRateLimit(player, "onboarding", 0, 4) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	if action == "shop" and round == nil then
		OnboardingService.record(player, "ShopOpened")
	elseif action == "tutorial_done" and round == nil then
		DataProfileService.markTutorialDone(player)
		CustomsRoundService.refresh(player)
	elseif action == "scan" and type(round) == "number" and round >= 1 and round % 1 == 0 then
		CustomsRoundService.recordScan(player, round :: number)
	end
end)

shopRemote.OnServerEvent:Connect(function(player: Player, actionRaw: unknown, argRaw: unknown)
	if not SecurityGuard.checkRateLimit(player, "shop", 0.25, 5) then
		return
	end
	if not DataProfileService.isLoaded(player) or not SecurityGuard.isSafeShortString(actionRaw, 24) then
		return
	end
	local act = actionRaw :: string
	local lang = CustomsRoundService.getLanguage(player)
	if act == "skin" and SecurityGuard.isSafeShortString(argRaw, 32) then
		if argRaw == "stealth_agent" and not DataProfileService.get(player).ownedSkins.stealth_agent
			and not MonetizationService.vipVerified(player) then
			if player.Parent == Players then
				toastRemote:FireClient(player, Localization.t(lang, "vip_pending"))
			end
			return
		end
		-- Chống rò ghost profile nếu người chơi thoát phòng trong lúc vipVerified() đang chờ mạng
		if player.Parent ~= Players or not DataProfileService.isLoaded(player) then
			return
		end
		if MonetizationService.hasGamepass(player, "vip_chief") then
			DataProfileService.unlockVip(player)
		end
		toastRemote:FireClient(player, DataProfileService.equipSkin(player, argRaw :: string, lang))
	elseif act == "stamp" and SecurityGuard.isSafeShortString(argRaw, 32) then
		toastRemote:FireClient(player, DataProfileService.equipStamp(player, argRaw :: string, lang))
	elseif act == "sticker" and SecurityGuard.isSafeShortString(argRaw, 32) then
		toastRemote:FireClient(player, DataProfileService.equipSticker(player, argRaw :: string, lang))
	elseif act == "pass_claim" and type(argRaw) == "number" and argRaw % 1 == 0 then
		local ok, rew = DataProfileService.claimSeasonTier(player, argRaw :: number, MonetizationService.hasGamepass(player, "vip_chief"))
		toastRemote:FireClient(player, if ok then string.format(Localization.t(lang, "pass_claimed_toast"), argRaw :: number, rew) else Localization.t(lang, "pass_unavailable"))
	elseif act == "upgrade" and SecurityGuard.isSafeShortString(argRaw, 32) then
		local ok, msg = DataProfileService.buyUpgrade(player, argRaw :: string, lang)
		if ok then
			OnboardingService.record(player, "FirstUpgrade")
		end
		toastRemote:FireClient(player, msg)
	elseif act == "daily" then
		local ok, rew = DataProfileService.claimDaily(player)
		toastRemote:FireClient(player, if ok then string.format(Localization.t(lang, "daily_reward"), rew) else Localization.t(lang, "daily_claimed"))
	elseif act == "quest" then
		local ok, rew = DataProfileService.claimQuest(player)
		toastRemote:FireClient(player, if ok then string.format(Localization.t(lang, "quest_reward"), rew) else Localization.t(lang, "quest_unavailable"))
	elseif act == "code" and SecurityGuard.isSafeShortString(argRaw, 24) then
		local ok, rew = DataProfileService.redeemCode(player, argRaw :: string)
		toastRemote:FireClient(player, if ok then string.format(Localization.t(lang, "code_reward"), rew) else Localization.t(lang, "code_invalid"))
	end
	CustomsRoundService.refresh(player)
end)

monetizeRemote.OnServerEvent:Connect(function(player: Player, kindRaw: unknown, keyRaw: unknown)
	if not SecurityGuard.checkRateLimit(player, "monetize", 0.5, 3) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	if SecurityGuard.isSafeShortString(kindRaw, 16) and SecurityGuard.isSafeShortString(keyRaw, 32) then
		MonetizationService.handleRequest(player, kindRaw :: string, keyRaw :: string)
	end
end)

langRemote.OnServerEvent:Connect(function(player: Player, langRaw: unknown)
	if not SecurityGuard.checkRateLimit(player, "lang", 0.3, 4) then
		return
	end
	if not DataProfileService.isLoaded(player) then
		return
	end
	if langRaw == "en" or langRaw == "vi" then
		CustomsRoundService.setLanguage(player, langRaw :: "en" | "vi")
	end
end)

local heartbeat = RunService.Heartbeat:Connect(function(dt: number)
	CustomsRoundService.heartbeat(dt)
end)

game:BindToClose(LeaderboardService.flush)
game:BindToClose(function()
	heartbeat:Disconnect()
	DataProfileService.saveAllActive()
end)
