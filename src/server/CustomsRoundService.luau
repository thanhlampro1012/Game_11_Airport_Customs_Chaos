--!strict
-- src/server/CustomsRoundService.luau
-- Lõi gameplay: Xếp đồ va-li -> Soi X-Ray băng chuyền -> Duyệt / Bắt giữ -> ApplyImpulse lên máng giam giữ

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local GameTypes = require(Shared:WaitForChild("GameTypes"))
local Localization = require(Shared:WaitForChild("Localization"))

local DataProfileService = require(script.Parent:WaitForChild("DataProfileService"))
local AchievementService = require(script.Parent:WaitForChild("AchievementService"))
local OnboardingService = require(script.Parent:WaitForChild("OnboardingService"))
local LeaderboardService = require(script.Parent:WaitForChild("LeaderboardService"))
local MonetizationService = require(script.Parent:WaitForChild("MonetizationService"))

local QueueVisuals = require(script.Parent:WaitForChild("QueueVisuals"))

type RoleKind = GameTypes.RoleKind
type RoundPhase = GameTypes.RoundPhase
type XrayBagEntry = GameTypes.XrayBagEntry
type ActiveCase = GameTypes.ActiveCase
type StatePayload = GameTypes.StatePayload

-- Dữ liệu gốc chỉ dùng trên server. Mỗi client nhận một ActiveCase riêng.
type ServerCase = {
	skinId: string?,
	travelerId: number,
	travelerName: string,
	declarationEn: string,
	declarationVi: string,
	selectedIds: { string },
	isBot: boolean,
}

export type RemotesBundle = {
	stateSync: RemoteEvent,
	toastNotify: RemoteEvent,
}

local CustomsRoundService = {}

local mapRef: Folder? = nil
local remotesRef: RemotesBundle? = nil
local phase: RoundPhase = "INSPECTION"
local phaseTimer: number = GameConfig.INSPECT_SEC
local roundNumber = 1

local playerRole: { [number]: RoleKind } = {}
type Detention = { seconds: number, loss: number, root: BasePart? }
local detained: { [number]: Detention } = {}
local vipActive: { [number]: boolean } = {}
local playerRep: { [number]: number } = {}
local winStreak: { [number]: number } = {}
local playerLang: { [number]: "en" | "vi" } = {}

-- Chỉ va-li thật mới giữ chỗ. Bot lấp chỗ trống ngay lúc lấy lượt.
local bagQueue: { ServerCase } = {}
local pendingRole: { [number]: RoleKind } = {}
local currentCase: ServerCase = {
	travelerId = -1,
	travelerName = "TouristKai",
	declarationEn = "Just snacks for grandma, officer!",
	declarationVi = "Chỉ có bánh kẹo biếu bà thôi ạ!",
	selectedIds = {},
	isBot = true,
}


local verdictBannerEn = "Inspect the suitcase on the X-Ray belt!"
local verdictBannerVi = "Kiểm tra va-li trên băng chuyền X-Ray!"
local syncAccum = 0.0
local verdict: GameTypes.Verdict? = nil
local personalResults: { [number]: { en: string, vi: string } } = {}

local function setResult(player: Player, key: string, amount: number)
	personalResults[player.UserId] = {
		en = string.format(Localization.t("en", key), amount),
		vi = string.format(Localization.t("vi", key), amount),
	}
end
local tickAt = -1
local cluckAt = -1
local rng = Random.new()
local events: { GameTypes.FlightEvent } = { "DOUBLE_BOUNTY", "STRICT_ORGANIC_BAN", "RUSH_HOUR" }
local flightEvent: GameTypes.FlightEvent? = nil
local nextEventRound = rng:NextInteger(GameConfig.FLIGHT_EVENT_MIN_GAP, GameConfig.FLIGHT_EVENT_MAX_GAP)
local interview = GameConfig.INTERROGATION
local questionIndex: number? = nil
local replyKey: string? = nil
local mood: GameTypes.TravelerMood = "CALM"
local replyDeadline = 0

local function isBanned(spec: typeof(GameConfig.ITEMS[1])): boolean
	return spec.contraband or (flightEvent == "STRICT_ORGANIC_BAN" and spec.xrayTint == "ORGANIC")
end

local function findItemSpec(itemId: string): typeof(GameConfig.ITEMS[1])?
	for _, spec in ipairs(GameConfig.ITEMS) do
		if spec.id == itemId then
			return spec
		end
	end
	return nil
end

local function hasContraband(itemIds: { string }): (boolean, number, number)
	local bannedCount = 0
	local value = 0
	for _, id in ipairs(itemIds) do
		local spec = findItemSpec(id)
		if spec then
			value += spec.reward
			if isBanned(spec) then
				bannedCount += 1
			end
		end
	end
	return bannedCount > 0, value, bannedCount
end

-- Mỗi lượt có tối đa ba bản X-Ray. Tách người xem, Hải Quan và Hải Quan xuyên chì.
local scans: { [string]: { XrayBagEntry } } = {}
local function buildXrayEntries(itemIds: { string }, canPierceFoil: boolean, officer: boolean): { XrayBagEntry }
	local view = if not officer then "spectator" elseif canPierceFoil then "focused" else "officer"
	local cached = scans[view]
	if cached then
		return cached
	end
	local foilPresent = false
	for _, id in ipairs(itemIds) do
		if id == "lead_foil" then
			foilPresent = true
			break
		end
	end
	local entries: { XrayBagEntry } = {}
	for _, id in ipairs(itemIds) do
		local spec = findItemSpec(id)
		if spec then
			local obscure = foilPresent and isBanned(spec) and not (officer and canPierceFoil)
			-- Kim loại và vật nguy hiểm dùng chung dấu hiệu để tránh nhận ra vàng qua màu.
			local hint: ("SOFT" | "DENSE")? = nil
			if obscure and officer then
				hint = if spec.xrayTint == "ORGANIC" then "SOFT" else "DENSE"
			end
			local entry: XrayBagEntry = {
				itemId = if obscure then "obscured" else spec.id,
				labelEn = if obscure then "?? BLURRED ??" else spec.nameEn,
				labelVi = if obscure then "?? NHIỄU CHÌ ??" else spec.nameVi,
				xrayTint = if obscure then "OBSCURED" else spec.xrayTint :: GameTypes.XrayTint,
				obscuredByFoil = obscure,
				foilHint = hint,
			}
			table.insert(entries, entry)
		end
	end
	scans[view] = entries
	return entries
end

local function queuePosition(userId: number): number
	for i, bag in ipairs(bagQueue) do
		if bag.travelerId == userId then
			return i
		end
	end
	return 0
end

local function chooseDeclaration(ids: { string }): typeof(GameConfig.DECLARATIONS[1])
	local generic: { typeof(GameConfig.DECLARATIONS[1]) } = {}
	local matched: { typeof(GameConfig.DECLARATIONS[1]) } = {}
	local foil = table.find(ids, "lead_foil") ~= nil
	for _, line in ipairs(GameConfig.DECLARATIONS) do
		local itemId = line.itemId
		if not itemId then
			table.insert(generic, line)
		elseif not foil and table.find(ids, itemId) then
			-- Không để lời khai tiết lộ món bị che trong va-li đã xếp hàng.
			table.insert(matched, line)
		end
	end
	local choices = if #matched > 0 then matched else generic
	return choices[rng:NextInteger(1, #choices)]
end

local function generateBotCase(): ServerCase
	local botName = GameConfig.BOT_NAMES[rng:NextInteger(1, #GameConfig.BOT_NAMES)]
	local legal: { string } = {}
	local banned: { string } = {}
	for _, spec in ipairs(GameConfig.ITEMS) do
		if spec.id ~= "lead_foil" then
			table.insert(if isBanned(spec) then banned else legal, spec.id)
		end
	end
	local chosen: { string } = {}
	if #banned > 0 and rng:NextNumber() < 0.58 then
		table.insert(chosen, banned[rng:NextInteger(1, #banned)])
		if rng:NextNumber() < 0.45 then
			table.insert(chosen, "lead_foil")
		end
	end
	while #chosen < 3 and #legal > 0 do
		local index = rng:NextInteger(1, #legal)
		table.insert(chosen, legal[index])
		table.remove(legal, index)
	end
	for i = #chosen, 2, -1 do
		local j = rng:NextInteger(1, i)
		chosen[i], chosen[j] = chosen[j], chosen[i]
	end
	local decl = chooseDeclaration(chosen)

	return {
		travelerId = -rng:NextInteger(1, 999),
		travelerName = botName,
		declarationEn = decl.en,
		declarationVi = decl.vi,
		selectedIds = chosen,
		isBot = true,
	}
end

local function setSirenColor(color: Color3, transp: number)
	if not mapRef then
		return
	end
	local siren = mapRef:FindFirstChild("SirenLight")
	if siren and siren:IsA("BasePart") then
		siren.Color = color
		siren.Transparency = transp
	end
end

local function rootPart(player: Player): BasePart?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function updateBags()
	local skins: { [number]: string } = {}
	if currentCase.skinId then
		skins[1] = currentCase.skinId
	end
	for i = 1, math.min(3, #bagQueue) do
		skins[i + 1] = bagQueue[i].skinId or GameConfig.DEFAULT_SKIN
	end
	QueueVisuals.updateQueue(skins)
end

local function applyVip(player: Player): boolean
	local id = player.UserId
	if not vipActive[id] and MonetizationService.hasGamepass(player, "vip_chief") then
		vipActive[id] = true
		playerRep[id] = (playerRep[id] or GameConfig.STARTING_REPUTATION)
			+ math.round(GameConfig.STARTING_REPUTATION * (GameConfig.VIP_REP_MULTIPLIER - 1))
		DataProfileService.unlockVip(player)
	end
	return vipActive[id] == true
end

local function recoverRep(player: Player)
	local vip = applyVip(player)
	local cap = GameConfig.STARTING_REPUTATION * (if vip then GameConfig.VIP_REP_MULTIPLIER else 1)
	local amount = GameConfig.REP_RECOVERY * (if vip then 2 else 1)
	playerRep[player.UserId] = math.min(cap, playerRep[player.UserId] + amount)
end

local function release(player: Player, bail: boolean)
	local id = player.UserId
	local sentence = detained[id]
	if not sentence then
		return
	end
	detained[id] = nil
	if sentence.root then
		sentence.root.Anchored = false
	end
	local root = rootPart(player)
	local spawnPad = mapRef and mapRef:FindFirstChild("TerminalSpawn")
	if root and spawnPad and spawnPad:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = spawnPad.CFrame * CFrame.new(0, 3.5, 0)
	end
	if bail then
		playerRep[id] += sentence.loss
		QueueVisuals.openJail()
		local channels = remotesRef
		if channels then
			local lang = playerLang[id] or Localization.detectLang(player.LocaleId)
			channels.toastNotify:FireClient(player, string.format(Localization.t(lang, "bail_success"), sentence.loss))
		end
	end
end

local function stepDetention(dt: number)
	for id, sentence in pairs(detained) do
		local player = Players:GetPlayerByUserId(id)
		sentence.seconds -= dt
		if player and sentence.seconds <= 0 then
			release(player, false)
		elseif player and sentence.seconds <= GameConfig.DETENTION_SEC - 0.25 then
			local root = rootPart(player)
			if root and root ~= sentence.root then
				root.CFrame = CFrame.new(GameConfig.JAIL_POS)
				root.Anchored = true
				sentence.root = root
			end
		end
	end
end

local function replySecondsLeft(): number
	-- Tránh làm tròn lên thêm một giây do sai số cộng dồn qua nhiều frame.
	return math.max(0, math.ceil(phaseTimer - replyDeadline - 1e-6))
end

local function defaultReply()
	if questionIndex and not replyKey then
		replyKey = interview.QUESTIONS[questionIndex].replies[interview.DEFAULT_REPLY]
		mood = "SWEATING"
	end
end

local function botReply(index: number)
	local question = interview.QUESTIONS[index]
	local guilty = hasContraband(currentCase.selectedIds)
	local chance = interview.BOT_CLUE_CHANCE + (if guilty then interview.CONTRABAND_BONUS else 0)
	if rng:NextNumber() >= chance then
		replyKey = question.replies[1]
		mood = "CALM"
	elseif rng:NextNumber() < 0.6 then
		replyKey = question.stammer
		mood = "NERVOUS"
	else
		-- Mâu thuẫn với hình soi nhưng không nêu tên hay ID món bị che.
		local hasMetal = false
		for _, id in ipairs(currentCase.selectedIds) do
			local spec = findItemSpec(id)
			if spec and spec.xrayTint == "METAL" then
				hasMetal = true
				break
			end
		end
		replyKey = if hasMetal then "interrogate_no_metal" else "interrogate_all_metal"
		mood = "SWEATING"
	end
end

local function syncPlayer(player: Player, cue: GameTypes.InspectionCue?)
	if not remotesRef or not playerRole[player.UserId] then
		return
	end
	local prof = DataProfileService.get(player)
	local xrayPass = MonetizationService.hasGamepass(player, "xray_pro")
	local pierce = xrayPass or (prof.upgrades.hd_xray or 0) >= GameConfig.XRAY_CONTRAST.AUTO_FOCUS_LEVEL
	local role = playerRole[player.UserId] or "OFFICER"
	local vip = applyVip(player)
	local sentence = detained[player.UserId]
	LeaderboardService.syncPlayer(player, prof.correctCalls, prof.smuggleWins, role, winStreak[player.UserId] or 0, vip)
	local ownsBag = not currentCase.isBot and player.UserId == currentCase.travelerId and role == "SMUGGLER"
	local sanitizedCase: ActiveCase = {
		travelerId = currentCase.travelerId,
		travelerName = currentCase.travelerName,
		declarationEn = currentCase.declarationEn,
		declarationVi = currentCase.declarationVi,
		xrayEntries = buildXrayEntries(currentCase.selectedIds, pierce, role == "OFFICER"),
		selectedIds = if ownsBag then currentCase.selectedIds else nil,
		isBot = currentCase.isBot,
	}
	local exchange: GameTypes.Interrogation? = nil
	if questionIndex and (role == "OFFICER" or ownsBag) then
		exchange = {
			question = questionIndex,
			replyKey = replyKey,
			mood = mood,
			secondsLeft = if replyKey then 0 else replySecondsLeft(),
		}
	end
	local result = personalResults[player.UserId]
	local payload: StatePayload = {
		phase = phase,
		interrogation = exchange,
		verdict = verdict,
		madeDecision = role == "OFFICER" and result ~= nil,
		inspectionCue = if phase == "INSPECTION" and role == "OFFICER" then cue else nil,
		phaseTimer = math.max(0, math.ceil(phaseTimer)),
		roundNumber = roundNumber,
		flightEvent = flightEvent,
		queueLength = #bagQueue,
		queuePosition = queuePosition(player.UserId),
		nextRole = pendingRole[player.UserId],
		activeCase = sanitizedCase,
		playerData = {
			coins = prof.coins,
			ownedSkins = prof.ownedSkins,
			equippedSkin = prof.equippedSkin,
			achievements = prof.achievements,
			winStreak = winStreak[player.UserId] or 0,
			jailSeconds = if sentence then math.ceil(sentence.seconds) else 0,
			bailCredits = prof.bailCredits,
			role = role,
			correctCalls = prof.correctCalls,
			smuggleWins = prof.smuggleWins,
			reputation = math.floor(playerRep[player.UserId] or GameConfig.STARTING_REPUTATION),
			streak = prof.streak,
			upgrades = prof.upgrades,
			dailyQuestProgress = prof.dailyQuestProgress,
			dailyQuestGoal = GameConfig.DAILY_QUEST_GOAL,
			dailyQuestClaimed = prof.dailyQuestClaimed,
			vipPass = vip,
			doubleCoins = MonetizationService.hasGamepass(player, "double_coins"),
			xrayProPass = xrayPass,
		},
		verdictBannerEn = if result then result.en else verdictBannerEn,
		verdictBannerVi = if result then result.vi else verdictBannerVi,
	}
	remotesRef.stateSync:FireClient(player, payload)
end

local function syncAll(cue: GameTypes.InspectionCue?)
	for _, plr in ipairs(Players:GetPlayers()) do
		syncPlayer(plr, cue)
	end
end

function CustomsRoundService.getLanguage(player: Player): GameTypes.LangCode
	return playerLang[player.UserId] or Localization.detectLang(player.LocaleId)
end

function CustomsRoundService.isDetained(player: Player): boolean
	return detained[player.UserId] ~= nil
end

function CustomsRoundService.bailOut(player: Player, studioTest: boolean): boolean
	if not detained[player.UserId] or (not studioTest and not DataProfileService.spendBail(player)) then
		return false
	end
	release(player, true)
	syncPlayer(player)
	if not studioTest then
		task.spawn(DataProfileService.savePlayer, player.UserId)
	end
	return true
end

local function checkAchievements(player: Player, caught: boolean, foil: boolean)
	local channels = remotesRef
	if channels then
		AchievementService.check(player, winStreak[player.UserId] or 0, caught, foil, CustomsRoundService.getLanguage(player), channels.toastNotify)
	end
end

function CustomsRoundService.refresh(player: Player)
	if playerRole[player.UserId] then
		checkAchievements(player, false, false)
		syncPlayer(player)
	end
end

local function notifyAll(key: string, traveler: string, coins: number?)
	if not remotesRef then
		return
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local template = Localization.t(CustomsRoundService.getLanguage(plr), key)
		local msg = if coins then string.format(template, traveler, coins) else string.format(template, traveler)
		remotesRef.toastNotify:FireClient(plr, msg)
	end
end

local function awardBounty(player: Player, base: number): number
	local multiplier = if flightEvent == "DOUBLE_BOUNTY" then 2 else 1
	local pass = MonetizationService.hasGamepass(player, "double_coins")
	return DataProfileService.addCoins(player, math.floor(base) * multiplier, pass)
end

local function resolveVerdict(officer: Player?, decision: "approve" | "detain")
	defaultReply()
	local guilty, bagVal = hasContraband(currentCase.selectedIds)
	-- Khóa lượt trước khi cấp thưởng để chỉ nhận một quyết định.
	phase = "VERDICT"
	phaseTimer = GameConfig.VERDICT_SEC
	QueueVisuals.verdict(decision)
	local officerCorrect = (decision == "detain" and guilty) or (decision == "approve" and not guilty)
	verdict = if not officerCorrect then "wrong" elseif decision == "detain" then "detained" else "approved"

	local headline = if decision == "approve" then "stamp_approved" elseif guilty then "stamp_detained" else "verdict_innocent"
	verdictBannerEn = Localization.t("en", headline)
	verdictBannerVi = Localization.t("vi", headline)

	if decision == "detain" then
		setSirenColor(Color3.fromRGB(239, 68, 68), 0.05)
	else
		setSirenColor(Color3.fromRGB(34, 197, 94), 0.25)
	end

	if officer then
		winStreak[officer.UserId] = if officerCorrect then (winStreak[officer.UserId] or 0) + 1 else 0
		local stampLvl = DataProfileService.get(officer).upgrades.fast_stamp or 0
		local stampMult = 1.0 + stampLvl * 0.12
		if officerCorrect then
			local baseRew = if guilty then GameConfig.CORRECT_DETAIN_REWARD else GameConfig.CORRECT_APPROVE_REWARD
			local rew = awardBounty(officer, baseRew * stampMult)
			DataProfileService.recordOutcome(officer, true)
			recoverRep(officer)
			setResult(officer, if guilty then "verdict_bust" else "verdict_clear", rew)
		else
			local rep = playerRep[officer.UserId] or GameConfig.STARTING_REPUTATION
			local loss = math.min(rep, GameConfig.WRONG_DETAIN_PENALTY)
			playerRep[officer.UserId] = rep - loss
			setResult(officer, if guilty then "verdict_miss" else "verdict_mistake", -loss)
		end
		checkAchievements(officer, officerCorrect and guilty, table.find(currentCase.selectedIds, "lead_foil") ~= nil)
	end

	if not currentCase.isBot then
		local trav = Players:GetPlayerByUserId(currentCase.travelerId)
		if trav and playerRole[trav.UserId] == "SMUGGLER" then
			winStreak[trav.UserId] = if decision == "approve" then (winStreak[trav.UserId] or 0) + 1 else 0
			local lugLvl = DataProfileService.get(trav).upgrades.gold_luggage or 0
			local lugMult = 1.0 + lugLvl * 0.15
			if decision == "approve" then
				local gain = awardBounty(trav, (bagVal + (if guilty then GameConfig.SMUGGLE_CLEAN_BONUS else 40)) * lugMult)
				DataProfileService.recordOutcome(trav, false)
				recoverRep(trav)
				local root = rootPart(trav)
				if root then
					root.CFrame = CFrame.new(GameConfig.BOARDING_POS)
				end
				setResult(trav, "verdict_boarding", gain)
				notifyAll("traveler_passed", trav.DisplayName, gain)
			elseif guilty then
				local loss = math.min(playerRep[trav.UserId], GameConfig.DETAINED_PENALTY)
				playerRep[trav.UserId] -= loss
				detained[trav.UserId] = { seconds = GameConfig.DETENTION_SEC, loss = loss, root = nil }
				local root = rootPart(trav)
				if root then
					root:ApplyImpulse(GameConfig.DETAIN_SLIDE_IMPULSE * root.AssemblyMass)
				end
				setResult(trav, "verdict_jail", -loss)
				notifyAll("traveler_detained", trav.DisplayName, nil)
			else
				local compensation = DataProfileService.addCoins(trav, 80, MonetizationService.hasGamepass(trav, "double_coins"))
				setResult(trav, "verdict_compensation", compensation)
				notifyAll("traveler_compensated", trav.DisplayName, compensation)
			end
			checkAchievements(trav, false, false)
		end
	end

	syncAll()
end

local function hasOfficer(): boolean
	for _, role in pairs(playerRole) do
		if role == "OFFICER" then
			return true
		end
	end
	return false
end

local function startInspection()
	-- Va-li đã gửi giữ nguyên chủ và vai cho đến khi có phán quyết.
	for userId, role in pairs(pendingRole) do
		if queuePosition(userId) == 0 and not detained[userId] then
			playerRole[userId] = role
			pendingRole[userId] = nil
			local player = Players:GetPlayerByUserId(userId)
			if player then
				OnboardingService.record(player, "RoleChanged")
			end
		end
	end
	-- Luật chỉ có hiệu lực trong vòng đang soi, không sửa cấu hình vật phẩm.
	flightEvent = nil
	if roundNumber == nextEventRound then
		flightEvent = events[rng:NextInteger(1, #events)]
		nextEventRound += rng:NextInteger(GameConfig.FLIGHT_EVENT_MIN_GAP, GameConfig.FLIGHT_EVENT_MAX_GAP)
	end
	local rush = flightEvent == "RUSH_HOUR"
	table.clear(scans)
	currentCase = table.remove(bagQueue, 1) or generateBotCase()
	phase = "INSPECTION"
	verdict = nil
	table.clear(personalResults)
	questionIndex = nil
	replyKey = nil
	replyDeadline = 0
	mood = "CALM"
	local scanTime = if rush then GameConfig.RUSH_INSPECT_SEC else GameConfig.INSPECT_SEC
	phaseTimer = if hasOfficer() or next(playerRole) == nil then scanTime else GameConfig.AI_INSPECT_SEC
	local ids = currentCase.selectedIds
	tickAt = if table.find(ids, "tick_clock") or table.find(ids, "toy_clock") then phaseTimer - 1 else -1
	cluckAt = if table.find(ids, "chicken") or table.find(ids, "plush_chicken") then phaseTimer - 2 else -1
	verdictBannerEn = currentCase.travelerName .. "'s bag entered X-Ray!"
	verdictBannerVi = "Va-li của " .. currentCase.travelerName .. " đang đi qua máy soi!"
	setSirenColor(Color3.fromRGB(239, 68, 68), 0.5)
	QueueVisuals.beginInspection(roundNumber, if rush then GameConfig.RUSH_SPEED else 1)
	updateBags()
end

function CustomsRoundService.init(mapFolder: Folder, remotes: RemotesBundle)
	mapRef = mapFolder
	remotesRef = remotes
	QueueVisuals.init(mapFolder)
	startInspection()
end

function CustomsRoundService.onPlayerAdded(player: Player)
	playerRole[player.UserId] = "OFFICER"
	playerRep[player.UserId] = GameConfig.STARTING_REPUTATION
	AchievementService.restoreBadges(player)
	CustomsRoundService.refresh(player)
end

function CustomsRoundService.onPlayerRemoving(userId: number)
	if not currentCase.isBot and currentCase.travelerId == userId then
		defaultReply()
	end
	local position = queuePosition(userId)
	if position > 0 then
		table.remove(bagQueue, position)
		updateBags()
	end
	pendingRole[userId] = nil
	local wasOfficer = playerRole[userId] == "OFFICER"
	personalResults[userId] = nil
	playerRole[userId] = nil
	if wasOfficer and phase == "INSPECTION" and next(playerRole) and not hasOfficer() then
		-- AI tiếp quản đúng va-li đang soi. Các mốc đếm ngược giữ thời gian còn lại.
		local cut = math.max(0, phaseTimer - GameConfig.AI_INSPECT_SEC)
		phaseTimer -= cut
		replyDeadline = math.max(0, replyDeadline - cut)
		tickAt -= cut
		cluckAt -= cut
	end
	local sentence = detained[userId]
	if sentence and sentence.root then
		sentence.root.Anchored = false
	end
	playerRep[userId] = nil
	vipActive[userId] = nil
	detained[userId] = nil
	winStreak[userId] = nil
	playerLang[userId] = nil
	syncAll()
end

function CustomsRoundService.setLanguage(player: Player, lang: "en" | "vi")
	playerLang[player.UserId] = lang
	syncPlayer(player)
end

function CustomsRoundService.handleSwitchRole(player: Player)
	local id = player.UserId
	local role = playerRole[id]
	if not role then
		return
	end
	if pendingRole[id] then
		pendingRole[id] = nil
	else
		pendingRole[id] = if role == "OFFICER" then "SMUGGLER" else "OFFICER"
	end
	syncPlayer(player)
end

function CustomsRoundService.handleSubmitBag(player: Player, itemIds: { string })
	local id = player.UserId
	if detained[id] or playerRole[id] ~= "SMUGGLER" or pendingRole[id] or queuePosition(id) > 0 then
		return
	end
	if not currentCase.isBot and currentCase.travelerId == id then
		return
	end
	if #itemIds == 0 or #itemIds > GameConfig.MAX_BAG_ITEMS or #bagQueue >= 12 then
		return
	end
	local decl = chooseDeclaration(itemIds)
	local bag: ServerCase = {
		travelerId = id,
		travelerName = player.DisplayName,
		declarationEn = decl.en,
		declarationVi = decl.vi,
		selectedIds = table.clone(itemIds),
		skinId = DataProfileService.get(player).equippedSkin,
		isBot = false,
	}
	table.insert(bagQueue, bag)
	OnboardingService.record(player, "FirstScanOrBag")
	updateBags()
	syncAll()
end

function CustomsRoundService.handleInterrogation(player: Player, action: "ask" | "answer", choice: number, round: number)
	if phase ~= "INSPECTION" or phaseTimer <= 0 or round ~= roundNumber or (choice ~= 1 and choice ~= 2) then
		return
	end
	local role = playerRole[player.UserId]
	local owner = not currentCase.isBot and player.UserId == currentCase.travelerId
	if action == "ask" then
		-- Tất cả Hải Quan cùng xử lý một va-li. Câu hỏi đầu tiên giữ lượt.
		if role ~= "OFFICER" or owner or questionIndex then
			return
		end
		OnboardingService.record(player, "FirstScanOrBag")
		questionIndex = choice
		if currentCase.isBot then
			botReply(choice)
		elseif playerRole[currentCase.travelerId] ~= "SMUGGLER" then
			defaultReply()
		else
			-- Dùng đồng hồ đếm ngược hiện tại, không kéo dài thời gian soi.
			replyDeadline = math.max(0, phaseTimer - interview.REPLY_SECONDS)
		end
	elseif action == "answer" then
		local index = questionIndex
		if not owner or role ~= "SMUGGLER" or not index or replyKey or replySecondsLeft() == 0 then
			return
		end
		replyKey = interview.QUESTIONS[index].replies[choice]
		mood = if choice == 1 then "CALM" else "NERVOUS"
	else
		return
	end
	syncAll()
end

function CustomsRoundService.recordScan(player: Player, round: number)
	if phase == "INSPECTION" and round == roundNumber and playerRole[player.UserId] == "OFFICER" then
		OnboardingService.record(player, "FirstScanOrBag")
	end
end

function CustomsRoundService.handleOfficerDecision(player: Player, decision: "approve" | "detain", round: number)
	if phase ~= "INSPECTION" or phaseTimer <= 0 or round ~= roundNumber or playerRole[player.UserId] ~= "OFFICER" then
		return
	end
	if not currentCase.isBot and currentCase.travelerId == player.UserId then
		return
	end
	OnboardingService.record(player, "FirstScanOrBag")
	resolveVerdict(player, decision)
end

local function autoDecision(): "approve" | "detain"
	local guilty, _, bannedCount = hasContraband(currentCase.selectedIds)
	if currentCase.isBot then
		return if guilty then "detain" else "approve"
	end
	local foil = table.find(currentCase.selectedIds, "lead_foil") ~= nil
	local trav = Players:GetPlayerByUserId(currentCase.travelerId)
	local foilLvl = if trav and playerRole[trav.UserId] then DataProfileService.get(trav).upgrades.foil_pro or 0 else 0
	local catchChance = GameConfig.aiCatchChance(bannedCount, foil, foilLvl)
	return if rng:NextNumber() < catchChance then "detain" else "approve"
end

function CustomsRoundService.heartbeat(dt: number)
	phaseTimer -= dt
	QueueVisuals.step(dt)
	stepDetention(dt)
	local expired = phase == "INSPECTION" and questionIndex ~= nil and not replyKey and replySecondsLeft() == 0
	if expired then
		defaultReply()
	end
	if phaseTimer <= 0 then
		if phase == "INSPECTION" then
			resolveVerdict(nil, autoDecision())
		else
			roundNumber += 1
			startInspection()
			syncAll()
		end
		syncAccum = 0
		return
	end

	syncAccum += dt
	if expired or syncAccum >= 0.45 then
		syncAccum = 0
		-- Chỉ gửi nhịp âm thanh đến hạn, không gửi danh sách hay vị trí món.
		local cue: GameTypes.InspectionCue? = nil
		if phase == "INSPECTION" then
			if phaseTimer <= tickAt then
				cue = "tick"
				tickAt = phaseTimer - 2.6
			elseif phaseTimer <= cluckAt then
				cue = "cluck"
				cluckAt = phaseTimer - rng:NextInteger(5, 7)
			end
		end
		syncAll(cue)
	end
end

return CustomsRoundService
