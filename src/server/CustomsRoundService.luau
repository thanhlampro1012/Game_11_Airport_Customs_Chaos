--!strict
-- src/server/CustomsRoundService.luau
-- Lõi gameplay: Destination Rulesets -> Lead Foil Decoy Bluffing -> Xoay ca Duty Officer + K9 Support -> Hỏi cung mâu thuẫn -> Phạt Xu & Mini-game phòng giam

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local GameTypes = require(Shared:WaitForChild("GameTypes"))
local Localization = require(Shared:WaitForChild("Localization"))
local DestinationConfig = require(Shared:WaitForChild("DestinationConfig"))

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
type DestinationId = GameTypes.DestinationId

-- Dữ liệu gốc chỉ dùng trên server. Mỗi client nhận một ActiveCase riêng.
type ServerCase = {
	skinId: string?,
	stickerId: string?,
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
local activeDestination: DestinationId = "STANDARD"
local dutyOfficerId: number? = nil
local dutyOfficerCursor = 0
local k9UsedThisRound: { [number]: boolean } = {}
local k9OrganicHint: boolean? = nil
local k9AssistUsers: { number } = {}
local detainedUserIdThisRound: number? = nil
local pairWrongApprovals: { [string]: number } = {}

local playerRole: { [number]: RoleKind } = {}
type Detention = { seconds: number, loss: number, root: BasePart?, hits: number, lastHitAt: number, startedAt: number }

-- Dùng thời gian đồng bộ Workspace:GetServerTimeNow() trên Roblox và fallback os.clock() cho offline CLI test
local function serverClock(): number
	local ok, t = pcall(function()
		return Workspace:GetServerTimeNow()
	end)
	if ok and type(t) == "number" then
		return t
	end
	return os.clock()
end

-- Sóng tam giác chu kỳ 2.0s (tốc độ 0.92/s trong [0.04, 0.96]), khởi điểm 0.50 đi lên — đồng bộ pha tuyệt đối với client qua GetServerTimeNow()
local function isJailWaveInGreen(elapsed: number): boolean
	local wavePhase = math.max(0, elapsed) % 2.0
	local pos: number
	if wavePhase <= 0.5 then
		pos = 0.5 + 0.92 * wavePhase
	elseif wavePhase <= 1.5 then
		pos = 0.96 - 0.92 * (wavePhase - 0.5)
	else
		pos = 0.04 + 0.92 * (wavePhase - 1.5)
	end
	-- Vùng xanh client [0.36, 0.64] cộng dung sai uplink ±0.16 (~175ms one-way ping)
	return pos >= 0.20 and pos <= 0.80
end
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

local function setResult(player: Player, key: string, amount: number, extra: number?)
	if extra ~= nil then
		personalResults[player.UserId] = {
			en = string.format(Localization.t("en", key), amount, extra),
			vi = string.format(Localization.t("vi", key), amount, extra),
		}
	else
		personalResults[player.UserId] = {
			en = string.format(Localization.t("en", key), amount),
			vi = string.format(Localization.t("vi", key), amount),
		}
	end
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
local contradictionDetected = false
local mood: GameTypes.TravelerMood = "CALM"
local replyDeadline = 0

local function isBanned(spec: typeof(GameConfig.ITEMS[1])): boolean
	if spec.contraband then
		return true
	end
	if flightEvent == "STRICT_ORGANIC_BAN" and spec.xrayTint == "ORGANIC" then
		return true
	end
	local dest = DestinationConfig.get(activeDestination)
	if dest.banOrganicExceptClothes and spec.xrayTint == "ORGANIC" and spec.id ~= "clothes" then
		return true
	end
	return false
end

local function findItemSpec(itemId: string): typeof(GameConfig.ITEMS[1])?
	for _, spec in ipairs(GameConfig.ITEMS) do
		if spec.id == itemId then
			return spec
		end
	end
	return nil
end

local function hasContraband(itemIds: { string }): (boolean, number, number, number)
	local dest = DestinationConfig.get(activeDestination)
	local bannedCount = 0
	local value = 0
	local penaltySum = 0
	for _, id in ipairs(itemIds) do
		local spec = findItemSpec(id)
		if spec then
			local reward = spec.reward
			if activeDestination == "TOY_FAIR" and (id == "toy_clock" or id == "plush_chicken") then
				reward = math.floor(reward * dest.toyCleanMult)
			end
			value += reward
			if isBanned(spec) then
				bannedCount += 1
				penaltySum += spec.penalty
			end
		end
	end
	return bannedCount > 0, value, bannedCount, math.floor(penaltySum * dest.penaltyMult)
end

local function getSmugglerFoilLevel(): number
	if currentCase.isBot then
		return 0
	end
	local trav = Players:GetPlayerByUserId(currentCase.travelerId)
	if trav and playerRole[trav.UserId] then
		return DataProfileService.get(trav).upgrades.foil_pro or 0
	end
	return 0
end

local function canOfficerPierceFoil(xrayPass: boolean, hdLevel: number): boolean
	if xrayPass then
		return true
	end
	if hdLevel < GameConfig.XRAY_CONTRAST.AUTO_FOCUS_LEVEL then
		return false
	end
	local foilLvl = getSmugglerFoilLevel()
	return hdLevel > foilLvl
end

-- Chọn tối đa MAX_FOIL_OBSCURED món bị che khi có lead_foil (bao gồm cả đồ sạch làm mồi nhử!).
local function pickObscuredSlots(itemIds: { string }): { [number]: boolean }
	local obscured: { [number]: boolean } = {}
	local foilPresent = table.find(itemIds, "lead_foil") ~= nil
	if not foilPresent then
		return obscured
	end
	local bannedSlots: { number } = {}
	local legalSlots: { number } = {}
	for i, id in ipairs(itemIds) do
		if id ~= "lead_foil" then
			local spec = findItemSpec(id)
			if spec then
				if isBanned(spec) then
					table.insert(bannedSlots, i)
				else
					table.insert(legalSlots, i)
				end
			end
		end
	end
	local count = 0
	for _, slot in ipairs(bannedSlots) do
		if count >= GameConfig.MAX_FOIL_OBSCURED then
			break
		end
		obscured[slot] = true
		count += 1
	end
	-- Decoy Bluffing: nếu còn slot, che thêm cả món hợp pháp để Hải Quan không thể chắc chắn 100%.
	for _, slot in ipairs(legalSlots) do
		if count >= GameConfig.MAX_FOIL_OBSCURED then
			break
		end
		obscured[slot] = true
		count += 1
	end
	return obscured
end

-- Mỗi lượt có tối đa ba bản X-Ray. Tách người xem, Hải Quan và Hải Quan xuyên chì.
local scans: { [string]: { XrayBagEntry } } = {}
local function buildXrayEntries(itemIds: { string }, canPierceFoil: boolean, officer: boolean): { XrayBagEntry }
	local view = if not officer then "spectator" elseif canPierceFoil then "focused" else "officer"
	local cached = scans[view]
	if cached then
		return cached
	end
	local obscuredSlots = pickObscuredSlots(itemIds)
	local entries: { XrayBagEntry } = {}
	for idx, id in ipairs(itemIds) do
		local spec = findItemSpec(id)
		if spec then
			local obscure = obscuredSlots[idx] == true and not (officer and canPierceFoil)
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
	elseif #legal > 0 and rng:NextNumber() < 0.25 then
		-- Thỉnh thoảng Bot cũng dùng chì bọc đồ sạch làm mồi nhử!
		table.insert(chosen, "lead_foil")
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
	local stickers: { [number]: string } = {}
	if currentCase.skinId then
		skins[1] = currentCase.skinId
	end
	if currentCase.stickerId then
		stickers[1] = currentCase.stickerId
	end
	for i = 1, math.min(3, #bagQueue) do
		skins[i + 1] = bagQueue[i].skinId or GameConfig.DEFAULT_SKIN
		stickers[i + 1] = bagQueue[i].stickerId or GameConfig.DEFAULT_STICKER
	end
	QueueVisuals.updateQueue(skins, stickers)
	QueueVisuals.setTravelerLook(currentCase.travelerId)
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
	if root then
		pcall(function()
			root:SetNetworkOwner(player)
		end)
		if spawnPad and spawnPad:IsA("BasePart") then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = spawnPad.CFrame * CFrame.new(0, 3.5, 0)
		end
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
		elseif player and sentence.seconds <= GameConfig.DETENTION_SEC - GameConfig.JAIL_FLIGHT_SEC then
			local root = rootPart(player)
			if root and root ~= sentence.root then
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.new(GameConfig.JAIL_POS)
				root.Anchored = true
				sentence.root = root
			end
		end
	end
end

local function replySecondsLeft(): number
	return math.max(0, math.ceil(phaseTimer - replyDeadline - 1e-6))
end

local function checkBagContradiction(qIndex: number, choice: number): boolean
	if choice ~= 1 then
		return false
	end
	local question = interview.QUESTIONS[qIndex]
	if not question or not question.contradictOnSafe then
		return false
	end
	local kind = question.contradictOnSafe
	for _, id in ipairs(currentCase.selectedIds) do
		local spec = findItemSpec(id)
		if spec then
			if kind == "METAL" and spec.xrayTint == "METAL" then
				return true
			elseif kind == "ORGANIC" and spec.xrayTint == "ORGANIC" and spec.id ~= "clothes" then
				return true
			elseif kind == "NOISY" and (id == "tick_clock" or id == "toy_clock" or id == "chicken" or id == "plush_chicken" or id == "karaoke_speaker") then
				return true
			end
		end
	end
	return false
end

local function defaultReply()
	if questionIndex and not replyKey then
		replyKey = interview.QUESTIONS[questionIndex].replies[interview.DEFAULT_REPLY]
		contradictionDetected = checkBagContradiction(questionIndex, interview.DEFAULT_REPLY)
		mood = "SWEATING"
	end
end

local function botReply(index: number)
	local question = interview.QUESTIONS[index]
	local guilty = hasContraband(currentCase.selectedIds)
	local chance = interview.BOT_CLUE_CHANCE + (if guilty then interview.CONTRABAND_BONUS else 0)
	if rng:NextNumber() >= chance then
		replyKey = question.replies[1]
		contradictionDetected = checkBagContradiction(index, 1)
		mood = if contradictionDetected then "NERVOUS" else "CALM"
	elseif rng:NextNumber() < 0.6 then
		replyKey = question.stammer
		contradictionDetected = guilty
		mood = "NERVOUS"
	else
		local hasMetal = false
		for _, id in ipairs(currentCase.selectedIds) do
			local spec = findItemSpec(id)
			if spec and spec.xrayTint == "METAL" then
				hasMetal = true
				break
			end
		end
		replyKey = if hasMetal then "interrogate_no_metal" else "interrogate_all_metal"
		contradictionDetected = true
		mood = "SWEATING"
	end
end

local function officerList(): { Player }
	local result: { Player } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if playerRole[plr.UserId] == "OFFICER" then
			table.insert(result, plr)
		end
	end
	table.sort(result, function(a: Player, b: Player)
		return a.UserId < b.UserId
	end)
	return result
end

local function hasOfficer(): boolean
	return #officerList() > 0
end

local function pickDutyOfficer()
	local officers = officerList()
	if #officers == 0 then
		dutyOfficerId = nil
		return
	end
	dutyOfficerCursor = (dutyOfficerCursor % #officers) + 1
	local chosen = officers[dutyOfficerCursor]
	dutyOfficerId = chosen.UserId
	-- Chỉ đưa Duty Officer về sau quầy nếu họ đang đứng gần điểm hồi sinh.
	local root = rootPart(chosen)
	if root then
		local dist = (root.Position - Vector3.new(0, 3, 22)).Magnitude
		if dist < 10 then
			root.CFrame = CFrame.new(GameConfig.OFFICER_POS)
		end
	end
end

local function updateWorldBubble()
	if questionIndex and replyKey then
		QueueVisuals.setTravelerBubble(Localization.t("vi", replyKey), mood)
	else
		QueueVisuals.setTravelerBubble(currentCase.declarationVi, mood)
	end
end

local function syncPlayer(player: Player, cue: GameTypes.InspectionCue?)
	if not remotesRef or not playerRole[player.UserId] then
		return
	end
	local prof = DataProfileService.get(player)
	local xrayPass = MonetizationService.hasGamepass(player, "xray_pro")
	local pierce = canOfficerPierceFoil(xrayPass, prof.upgrades.hd_xray or 0)
	local role = playerRole[player.UserId] or "OFFICER"
	local vip = applyVip(player)
	local sentence = detained[player.UserId]
	local careerScore = prof.correctCalls + prof.smuggleWins
	local rankIndex = GameConfig.rankForScore(careerScore)
	LeaderboardService.syncPlayer(player, prof.correctCalls, prof.smuggleWins, role, winStreak[player.UserId] or 0, vip)
	local ownsBag = not currentCase.isBot and player.UserId == currentCase.travelerId and role == "SMUGGLER"
	local isDuty = role == "OFFICER" and (dutyOfficerId == nil or dutyOfficerId == player.UserId)
	local sanitizedCase: ActiveCase = {
		travelerId = currentCase.travelerId,
		travelerName = currentCase.travelerName,
		declarationEn = currentCase.declarationEn,
		declarationVi = currentCase.declarationVi,
		xrayEntries = buildXrayEntries(currentCase.selectedIds, pierce, role == "OFFICER"),
		selectedIds = if ownsBag then currentCase.selectedIds else nil,
		isBot = currentCase.isBot,
		dutyOfficerId = dutyOfficerId,
		destinationId = activeDestination,
		k9OrganicAlert = if role == "OFFICER" then k9OrganicHint else nil,
		detainedUserId = detainedUserIdThisRound,
		stickerId = currentCase.stickerId,
	}
	local exchange: GameTypes.Interrogation? = nil
	if questionIndex and (role == "OFFICER" or ownsBag) then
		exchange = {
			question = questionIndex,
			replyKey = replyKey,
			mood = mood,
			secondsLeft = if replyKey then 0 else replySecondsLeft(),
			contradiction = if role == "OFFICER" and xrayPass and replyKey then contradictionDetected else nil,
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
		destinationId = activeDestination,
		k9OrganicHint = if role == "OFFICER" then k9OrganicHint else nil,
		detainedUserId = detainedUserIdThisRound,
		queueLength = #bagQueue,
		queuePosition = queuePosition(player.UserId),
		nextRole = pendingRole[player.UserId],
		activeCase = sanitizedCase,
		playerData = {
			coins = prof.coins,
			ownedSkins = prof.ownedSkins,
			equippedSkin = prof.equippedSkin,
			ownedStamps = prof.ownedStamps,
			equippedStamp = prof.equippedStamp,
			ownedStickers = prof.ownedStickers,
			equippedSticker = prof.equippedSticker,
			achievements = prof.achievements,
			seasonXp = prof.seasonXp,
			seasonClaimed = prof.seasonClaimed,
			careerScore = careerScore,
			rankIndex = rankIndex,
			tutorialDone = prof.tutorialDone,
			saveWarning = DataProfileService.hasSaveWarning(player),
			isDutyOfficer = isDuty,
			canK9Sniff = role == "OFFICER" and not isDuty and phase == "INSPECTION" and not k9UsedThisRound[player.UserId],
			winStreak = winStreak[player.UserId] or 0,
			jailSeconds = if sentence then math.ceil(sentence.seconds) else 0,
			jailHits = if sentence then sentence.hits else 0,
			jailStartedAt = if sentence then sentence.startedAt else nil,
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
	local repMult = GameConfig.reputationMultiplier(playerRep[player.UserId] or GameConfig.STARTING_REPUTATION)
	local destMult = DestinationConfig.get(activeDestination).rewardMult
	local pass = MonetizationService.hasGamepass(player, "double_coins")
	return DataProfileService.addCoins(player, math.floor(base * repMult * destMult) * multiplier, pass)
end

local function computeOfficerCatchBonus(): number
	local dest = DestinationConfig.get(activeDestination)
	local bonus = 1.0
	for _, id in ipairs(currentCase.selectedIds) do
		local spec = findItemSpec(id)
		if spec and isBanned(spec) then
			if activeDestination == "TOKYO" and spec.xrayTint == "METAL" then
				bonus = math.max(bonus, dest.electronicsBonusMult)
			elseif activeDestination == "TROPICAL" and spec.xrayTint == "ORGANIC" then
				bonus = math.max(bonus, dest.organicCatchBonusMult)
			elseif activeDestination == "TOY_FAIR" and (id == "tick_clock" or id == "chicken") then
				bonus = math.max(bonus, dest.toyRealCatchMult)
			end
		end
	end
	return bonus
end

local function resolveVerdict(officer: Player?, decision: "approve" | "detain")
	defaultReply()
	local scanTimeLeft = phaseTimer
	local guilty, bagVal, _, penaltyFine = hasContraband(currentCase.selectedIds)
	phase = "VERDICT"
	phaseTimer = GameConfig.VERDICT_SEC
	detainedUserIdThisRound = nil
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

	local winTradeBlocked = false
	if officer and not currentCase.isBot then
		local pairKey = tostring(officer.UserId) .. ":" .. tostring(currentCase.travelerId)
		if decision == "approve" and guilty then
			local count = (pairWrongApprovals[pairKey] or 0) + 1
			pairWrongApprovals[pairKey] = count
			if count >= GameConfig.WIN_TRADE_LIMIT then
				winTradeBlocked = true
			end
		elseif officerCorrect then
			pairWrongApprovals[pairKey] = nil
		end
	end

	if officer then
		winStreak[officer.UserId] = if officerCorrect then (winStreak[officer.UserId] or 0) + 1 else 0
		local prof = DataProfileService.get(officer)
		local stampLvl = prof.upgrades.fast_stamp or 0
		local hdLvl = prof.upgrades.hd_xray or 0
		local stampMult = 1.0 + stampLvl * 0.12
		if officerCorrect then
			local baseRew = if guilty then GameConfig.CORRECT_DETAIN_REWARD * computeOfficerCatchBonus() else GameConfig.CORRECT_APPROVE_REWARD
			local fastBonus = if hdLvl >= 3 and scanTimeLeft >= GameConfig.XRAY_CONTRAST.FAST_STAMP_SEC then (1 + GameConfig.XRAY_CONTRAST.FAST_STAMP_BONUS) else 1
			local rew = awardBounty(officer, baseRew * stampMult * fastBonus)
			DataProfileService.recordOutcome(officer, true)
			DataProfileService.addSeasonXp(officer, 25, vipActive[officer.UserId] == true)
			recoverRep(officer)
			setResult(officer, if guilty then "verdict_bust" else "verdict_clear", rew)
			-- Thưởng cho đồng đội K9 đã hỗ trợ trong lượt này.
			for _, k9Id in ipairs(k9AssistUsers) do
				local k9Plr = Players:GetPlayerByUserId(k9Id)
				if k9Plr and k9Plr ~= officer then
					local k9Gain = awardBounty(k9Plr, GameConfig.K9_ASSIST_REWARD)
					DataProfileService.addSeasonXp(k9Plr, 15, vipActive[k9Id] == true)
					local channels = remotesRef
					if channels then
						channels.toastNotify:FireClient(k9Plr, string.format(Localization.t(CustomsRoundService.getLanguage(k9Plr), "k9_assist_paid"), k9Gain))
					end
				end
			end
		else
			local rep = playerRep[officer.UserId] or GameConfig.STARTING_REPUTATION
			local loss = math.min(rep, GameConfig.WRONG_DETAIN_PENALTY)
			playerRep[officer.UserId] = rep - loss
			DataProfileService.addSeasonXp(officer, 8, vipActive[officer.UserId] == true)
			setResult(officer, if guilty then "verdict_miss" else "verdict_mistake", -loss)
		end
		checkAchievements(officer, officerCorrect and guilty, table.find(currentCase.selectedIds, "lead_foil") ~= nil)
	end

	if not currentCase.isBot then
		local trav = Players:GetPlayerByUserId(currentCase.travelerId)
		if trav and playerRole[trav.UserId] == "SMUGGLER" then
			winStreak[trav.UserId] = if decision == "approve" and not winTradeBlocked then (winStreak[trav.UserId] or 0) + 1 else 0
			local travProf = DataProfileService.get(trav)
			local lugLvl = travProf.upgrades.gold_luggage or 0
			local lugMult = 1.0 + lugLvl * 0.15
			if decision == "approve" then
				if winTradeBlocked then
					setResult(trav, "verdict_wintrade", 0)
					if remotesRef then
						remotesRef.toastNotify:FireClient(trav, Localization.t(CustomsRoundService.getLanguage(trav), "verdict_wintrade"))
					end
				else
					local gain = awardBounty(trav, (bagVal + (if guilty then GameConfig.SMUGGLE_CLEAN_BONUS else 40)) * lugMult)
					DataProfileService.recordOutcome(trav, false)
					DataProfileService.addSeasonXp(trav, 25, vipActive[trav.UserId] == true)
					recoverRep(trav)
					local root = rootPart(trav)
					if root then
						root.CFrame = CFrame.new(GameConfig.BOARDING_POS)
					end
					setResult(trav, "verdict_boarding", gain)
					notifyAll("traveler_passed", trav.DisplayName, gain)
				end
			elseif guilty then
				local loss = math.min(playerRep[trav.UserId], GameConfig.DETAINED_PENALTY)
				playerRep[trav.UserId] -= loss
				local fine = math.min(travProf.coins, math.floor(penaltyFine * GameConfig.CONFISCATION_FINE_RATE))
				if fine > 0 then
					DataProfileService.addCoins(trav, -fine, false)
				end
				DataProfileService.addSeasonXp(trav, 10, vipActive[trav.UserId] == true)
				detainedUserIdThisRound = trav.UserId
				detained[trav.UserId] = { seconds = GameConfig.DETENTION_SEC, loss = loss, root = nil, hits = 0, lastHitAt = 0, startedAt = serverClock() }
				local root = rootPart(trav)
				if root then
					pcall(function()
						root:SetNetworkOwner(nil)
					end)
					local dtFlight = GameConfig.JAIL_FLIGHT_SEC
					local vel = (GameConfig.JAIL_POS - root.Position) / dtFlight + Vector3.new(0, Workspace.Gravity * dtFlight / 2, 0)
					root:ApplyImpulse((vel - root.AssemblyLinearVelocity) * root.AssemblyMass)
				end
				if fine > 0 then
					setResult(trav, "verdict_jail_fine", -loss, fine)
				else
					setResult(trav, "verdict_jail", -loss)
				end
				notifyAll("traveler_detained", trav.DisplayName, nil)
			else
				local compensation = DataProfileService.addCoins(trav, 80, MonetizationService.hasGamepass(trav, "double_coins"))
				DataProfileService.addSeasonXp(trav, 15, vipActive[trav.UserId] == true)
				setResult(trav, "verdict_compensation", compensation)
				notifyAll("traveler_compensated", trav.DisplayName, compensation)
			end
			checkAchievements(trav, false, false)
		end
	end

	syncAll()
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
	activeDestination = DestinationConfig.forRound(roundNumber).id
	flightEvent = nil
	if roundNumber == nextEventRound then
		flightEvent = events[rng:NextInteger(1, #events)]
		nextEventRound += rng:NextInteger(GameConfig.FLIGHT_EVENT_MIN_GAP, GameConfig.FLIGHT_EVENT_MAX_GAP)
	end
	local rush = flightEvent == "RUSH_HOUR"
	table.clear(scans)
	table.clear(k9UsedThisRound)
	table.clear(k9AssistUsers)
	k9OrganicHint = nil
	detainedUserIdThisRound = nil
	contradictionDetected = false
	currentCase = table.remove(bagQueue, 1) or generateBotCase()
	pickDutyOfficer()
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
	updateWorldBubble()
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
	if not dutyOfficerId then
		dutyOfficerId = player.UserId
	end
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
	k9UsedThisRound[userId] = nil
	if dutyOfficerId == userId then
		pickDutyOfficer()
	end
	if wasOfficer and phase == "INSPECTION" and next(playerRole) and not hasOfficer() then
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
	for key in pairs(pairWrongApprovals) do
		local prefix = tostring(userId) .. ":"
		local suffix = ":" .. tostring(userId)
		if string.sub(key, 1, #prefix) == prefix or string.sub(key, -#suffix) == suffix then
			pairWrongApprovals[key] = nil
		end
	end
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
	local prof = DataProfileService.get(player)
	local rankIndex = GameConfig.rankForScore(prof.correctCalls + prof.smuggleWins)
	for _, itemId in ipairs(itemIds) do
		local spec = findItemSpec(itemId)
		if not spec then
			return
		end
		if not DestinationConfig.isItemUnlocked(activeDestination, rankIndex, spec) then
			local channels = remotesRef
			if channels then
				local lang = CustomsRoundService.getLanguage(player)
				channels.toastNotify:FireClient(player, string.format(Localization.t(lang, "item_locked"), spec.unlockRank))
			end
			return
		end
	end
	local decl = chooseDeclaration(itemIds)
	local bag: ServerCase = {
		travelerId = id,
		travelerName = player.DisplayName,
		declarationEn = decl.en,
		declarationVi = decl.vi,
		selectedIds = table.clone(itemIds),
		skinId = prof.equippedSkin,
		stickerId = prof.equippedSticker,
		isBot = false,
	}
	table.insert(bagQueue, bag)
	OnboardingService.record(player, "FirstScanOrBag")
	updateBags()
	syncAll()
end

function CustomsRoundService.handleInterrogation(player: Player, action: "ask" | "answer", choice: number, round: number)
	local maxQ = #interview.QUESTIONS
	if phase ~= "INSPECTION" or phaseTimer <= 0 or round ~= roundNumber or choice < 1 or choice > maxQ then
		return
	end
	local role = playerRole[player.UserId]
	local owner = not currentCase.isBot and player.UserId == currentCase.travelerId
	if action == "ask" then
		if role ~= "OFFICER" or owner or questionIndex then
			return
		end
		if dutyOfficerId ~= nil and dutyOfficerId ~= player.UserId then
			if remotesRef then
				local duty = Players:GetPlayerByUserId(dutyOfficerId)
				local name = if duty then duty.DisplayName else "Officer"
				remotesRef.toastNotify:FireClient(player, string.format(Localization.t(CustomsRoundService.getLanguage(player), "duty_wait"), name))
			end
			return
		end
		OnboardingService.record(player, "FirstScanOrBag")
		questionIndex = choice
		if currentCase.isBot then
			botReply(choice)
		elseif playerRole[currentCase.travelerId] ~= "SMUGGLER" then
			defaultReply()
		else
			replyDeadline = math.max(0, phaseTimer - interview.REPLY_SECONDS)
		end
	elseif action == "answer" then
		local index = questionIndex
		if not owner or role ~= "SMUGGLER" or not index or replyKey or replySecondsLeft() == 0 then
			return
		end
		if choice ~= 1 and choice ~= 2 then
			return
		end
		replyKey = interview.QUESTIONS[index].replies[choice]
		contradictionDetected = checkBagContradiction(index, choice)
		local foilLvl = DataProfileService.get(player).upgrades.foil_pro or 0
		if contradictionDetected then
			mood = if foilLvl >= 3 then "NERVOUS" else "SWEATING"
		else
			mood = if choice == 1 then "CALM" else "NERVOUS"
		end
	else
		return
	end
	updateWorldBubble()
	syncAll()
end

function CustomsRoundService.handleSpecialAction(player: Player, action: string, arg: number)
	local id = player.UserId
	if action == "k9_sniff" then
		if phase ~= "INSPECTION" or phaseTimer <= 0 or arg ~= roundNumber then
			return
		end
		if playerRole[id] ~= "OFFICER" or dutyOfficerId == id or k9UsedThisRound[id] then
			return
		end
		k9UsedThisRound[id] = true
		table.insert(k9AssistUsers, id)
		local foundOrganic = false
		for _, itemId in ipairs(currentCase.selectedIds) do
			local spec = findItemSpec(itemId)
			if spec and isBanned(spec) and spec.xrayTint == "ORGANIC" then
				foundOrganic = true
				break
			end
		end
		k9OrganicHint = foundOrganic
		if remotesRef then
			for _, plr in ipairs(Players:GetPlayers()) do
				if playerRole[plr.UserId] == "OFFICER" then
					local lang = CustomsRoundService.getLanguage(plr)
					remotesRef.toastNotify:FireClient(plr, Localization.t(lang, if foundOrganic then "k9_alert_yes" else "k9_alert_no"))
				end
			end
		end
		syncAll()
	elseif action == "jail_hit" then
		local sentence = detained[id]
		if not sentence or sentence.hits >= GameConfig.JAIL_MINI_MAX_HITS then
			return
		end
		local now = os.clock()
		if now - sentence.lastHitAt < 1.2 then
			return
		end
		sentence.lastHitAt = now
		sentence.hits += 1
		local lang = CustomsRoundService.getLanguage(player)
		local serverTimedHit = isJailWaveInGreen(serverClock() - sentence.startedAt)
		if arg == 1 and serverTimedHit then
			local reduction = math.min(sentence.seconds, GameConfig.JAIL_MINI_REDUCE_SEC)
			sentence.seconds -= reduction
			if sentence.seconds <= 0 then
				release(player, false)
			end
			local channels = remotesRef
			if channels then
				channels.toastNotify:FireClient(player, string.format(Localization.t(lang, "jail_hit_ok"), math.ceil(reduction)))
			end
		else
			if remotesRef then
				remotesRef.toastNotify:FireClient(player, Localization.t(lang, "jail_hit_miss"))
			end
		end
		syncPlayer(player)
	end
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
	if dutyOfficerId ~= nil and dutyOfficerId ~= player.UserId then
		if remotesRef then
			local duty = Players:GetPlayerByUserId(dutyOfficerId)
			local name = if duty then duty.DisplayName else "Officer"
			remotesRef.toastNotify:FireClient(player, string.format(Localization.t(CustomsRoundService.getLanguage(player), "duty_wait"), name))
		end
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
		updateWorldBubble()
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
