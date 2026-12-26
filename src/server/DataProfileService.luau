--!strict
-- src/server/DataProfileService.luau
-- Lưu trữ DataStoreService:UpdateAsync an toàn (tự fallback RAM trong Studio)

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Localization = require(Shared:WaitForChild("Localization"))

export type SessionLock = {
	jobId: string,
	lockedAt: number,
}

export type StoredProfile = {
	revision: number,
	sessionLock: SessionLock?,
	coins: number,
	ownedSkins: { [string]: boolean },
	equippedSkin: string,
	ownedStamps: { [string]: boolean },
	equippedStamp: string,
	ownedStickers: { [string]: boolean },
	equippedSticker: string,
	achievements: { [string]: boolean },
	seasonXp: number,
	seasonClaimed: { [number]: boolean },
	tutorialDone: boolean,
	recentReceipts: { string },
	onboardingSeen: { [string]: boolean },
	onboardingSent: number,
	bailCredits: number,
	correctCalls: number,
	smuggleWins: number,
	streak: number,
	lastDailyDay: number,
	dailyQuestDay: number,
	dailyQuestProgress: number,
	dailyQuestClaimed: boolean,
	upgrades: { [string]: number },
	redeemedCodes: { [string]: boolean },
}

local DataProfileService = {}
local DATASTORE_NAME = "AirportCustomsChaos_LIVE_v1"
local RECEIPT_LIMIT = 50
local SESSION_LOCK_TTL_SEC = 300
local CURRENT_JOB_ID: string = (function()
	local ok, jid = pcall(function()
		return game.JobId
	end)
	if ok and type(jid) == "string" and #jid > 0 then
		return jid
	end
	return "job_" .. tostring(os.time()) .. "_" .. tostring(math.floor(os.clock() * 1000000)) .. "_" .. tostring(math.random(100000, 999999))
end)()
local closing = false
local started = false
local departing: { [number]: boolean } = {}
local sessions: { [number]: Player } = {}
local profiles: { [number]: StoredProfile } = {}
local dirty: { [number]: boolean } = {}
local writable: { [number]: boolean } = {}
local lockHeld: { [number]: boolean } = {}
local processing: { [number]: boolean } = {}
local activeSaves = 0
local store: DataStore? = nil

local function isForeignLockActive(rawLock: unknown, nowSec: number): boolean
	if type(rawLock) ~= "table" then
		return false
	end
	local tbl = rawLock :: { [string]: unknown }
	local lockJob = tbl.jobId
	local lockedAt = tbl.lockedAt
	return type(lockJob) == "string"
		and lockJob ~= ""
		and lockJob ~= CURRENT_JOB_ID
		and type(lockedAt) == "number"
		and (nowSec - lockedAt) < SESSION_LOCK_TTL_SEC
end

local function defaultProfile(): StoredProfile
	return {
		revision = 0,
		coins = GameConfig.STARTING_COINS,
		ownedSkins = { [GameConfig.DEFAULT_SKIN] = true },
		equippedSkin = GameConfig.DEFAULT_SKIN,
		ownedStamps = { [GameConfig.DEFAULT_STAMP] = true },
		equippedStamp = GameConfig.DEFAULT_STAMP,
		ownedStickers = { [GameConfig.DEFAULT_STICKER] = true },
		equippedSticker = GameConfig.DEFAULT_STICKER,
		achievements = {},
		seasonXp = 0,
		seasonClaimed = {},
		tutorialDone = false,
		recentReceipts = {},
		onboardingSeen = {},
		onboardingSent = 0,
		bailCredits = 0,
		correctCalls = 0,
		smuggleWins = 0,
		streak = 0,
		lastDailyDay = 0,
		dailyQuestDay = 0,
		dailyQuestProgress = 0,
		dailyQuestClaimed = false,
		upgrades = { hd_xray = 0, foil_pro = 0, fast_stamp = 0, gold_luggage = 0 },
		redeemedCodes = {},
	}
end

local function utcDay(): number
	return math.floor(os.time() / 86400)
end

-- Mọi người cùng xem một bảng điểm nên tên cột hiển thị cả hai ngôn ngữ.
local coinsColumn = Localization.t("en", "coins") .. " / " .. Localization.t("vi", "coins")
local scoreColumn = Localization.t("en", "score") .. " / " .. Localization.t("vi", "score")

local function syncStats(player: Player, p: StoredProfile)
	local ls = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	if not ls.Parent then
		ls.Name = "leaderstats"
		ls.Parent = player
	end
	local cObj = ls:FindFirstChild(coinsColumn)
	if not cObj then
		local iv = Instance.new("IntValue")
		iv.Name = coinsColumn
		iv.Parent = ls
		cObj = iv
	end
	local sObj = ls:FindFirstChild(scoreColumn)
	if not sObj then
		local iv = Instance.new("IntValue")
		iv.Name = scoreColumn
		iv.Parent = ls
		sObj = iv
	end
	local cIv = cObj :: IntValue
	cIv.Value = math.floor(p.coins)
	local sIv = sObj :: IntValue
	sIv.Value = math.floor(p.correctCalls + p.smuggleWins)
end

-- Thứ tự từ cũ đến mới. Hồ sơ cũ dùng tập ID nên không có mốc thời gian.
local function readReceipts(tbl: { [string]: unknown }): { string }
	local result: { string } = {}
	local recent = tbl.recentReceipts
	local legacy = tbl.receipts
	-- Hai định dạng có thể cùng tồn tại khi chuyển phiên bản. Giữ lần cuối
	-- của mỗi ID trong danh sách mới, kể cả khi có khoảng trống giữa các mục.
	local latest: { [string]: number } = {}
	if type(recent) == "table" then
		for index, value in pairs(recent :: { [unknown]: unknown }) do
			if type(index) == "number" and index > 0 and index % 1 == 0 and type(value) == "string" and value ~= "" then
				latest[value] = math.max(latest[value] or 0, index)
			end
		end
	end
	if type(legacy) == "table" then
		for key, used in pairs(legacy :: { [string]: unknown }) do
			if type(key) == "string" and key ~= "" and used == true and not latest[key] then
				table.insert(result, key)
			end
		end
		table.sort(result)
	end
	local ordered: { string } = {}
	for id in pairs(latest) do
		table.insert(ordered, id)
	end
	table.sort(ordered, function(a, b)
		return latest[a] < latest[b]
	end)
	for _, id in ipairs(ordered) do
		table.insert(result, id)
	end
	if #result > RECEIPT_LIMIT then
		return table.move(result, #result - RECEIPT_LIMIT + 1, #result, 1, {})
	end
	return result
end

local function refreshQuestDay(p: StoredProfile)
	local today = utcDay()
	if p.dailyQuestDay ~= today then
		p.dailyQuestDay = today
		p.dailyQuestProgress = 0
		p.dailyQuestClaimed = false
	end
end

local function snapshot(p: StoredProfile): StoredProfile
	local snap = table.clone(p)
	snap.revision += 1
	snap.recentReceipts = table.clone(p.recentReceipts)
	snap.onboardingSeen = table.clone(p.onboardingSeen)
	snap.ownedSkins = table.clone(p.ownedSkins)
	snap.ownedStamps = table.clone(p.ownedStamps)
	snap.ownedStickers = table.clone(p.ownedStickers)
	snap.achievements = table.clone(p.achievements)
	snap.seasonClaimed = table.clone(p.seasonClaimed)
	snap.upgrades = table.clone(p.upgrades)
	snap.redeemedCodes = table.clone(p.redeemedCodes)
	return snap
end

-- Chỉ nhận số hữu hạn có thể lưu chính xác. Giới hạn theo cấu hình hiện tại.
local function readCounter(raw: unknown, fallback: number, limit: number?): number
	if type(raw) ~= "number" or raw ~= raw or math.abs(raw) > 9007199254740991 then
		return fallback
	end
	return math.clamp(math.floor(raw), 0, limit or 9007199254740991)
end

function DataProfileService.loadPlayer(player: Player): StoredProfile
	local id = player.UserId
	sessions[id] = player
	departing[id] = nil
	local pending = profiles[id]
	if pending then
		syncStats(player, pending)
		return pending
	end
	local p = defaultProfile()
	local migrate = false
	if store then
		local ok = false
		local raw: unknown = nil
		local foreignLocked = false
		for attempt = 1, 3 do
			foreignLocked = false
			local callOk, callRes = pcall(function()
				return (store :: DataStore):GetAsync("u_" .. tostring(player.UserId))
			end)
			ok = callOk
			raw = callRes
			-- GetAsync có thể hoàn tất sau khi cùng UserId đã vào phiên khác.
			if sessions[id] ~= player then
				return p
			end
			if not ok or type(raw) ~= "table" then
				break
			end
			local rawTbl = raw :: { [string]: unknown }
			if not isForeignLockActive(rawTbl.sessionLock, os.time()) then
				break
			end
			foreignLocked = true
			if attempt == 3 then
				break
			end
			task.wait(0.5 * attempt)
			if sessions[id] ~= player then
				return p
			end
		end
		-- GetAsync có thể hoàn tất sau khi cùng UserId đã vào phiên khác.
		if sessions[id] ~= player then
			return p
		end
		local loaded = profiles[id]
		if loaded then
			return loaded
		end
		writable[id] = ok and not foreignLocked and (raw == nil or type(raw) == "table")
		if ok and type(raw) == "table" then
			local tbl = raw :: { [string]: unknown }
			if type(tbl.ownedSkins) == "table" then
				local owned = tbl.ownedSkins :: { [string]: unknown }
				for _, skin in ipairs(GameConfig.SKINS) do
					if owned[skin.id] == true then
						p.ownedSkins[skin.id] = true
					end
				end
			end
			local equipped = tbl.equippedSkin
			if type(equipped) == "string" and p.ownedSkins[equipped] then
				p.equippedSkin = equipped
			end
			if type(tbl.ownedStamps) == "table" then
				local owned = tbl.ownedStamps :: { [string]: unknown }
				for _, stamp in ipairs(GameConfig.STAMPS) do
					if owned[stamp.id] == true then
						p.ownedStamps[stamp.id] = true
					end
				end
			end
			local eqStamp = tbl.equippedStamp
			if type(eqStamp) == "string" and p.ownedStamps[eqStamp] then
				p.equippedStamp = eqStamp
			end
			if type(tbl.ownedStickers) == "table" then
				local owned = tbl.ownedStickers :: { [string]: unknown }
				for _, sticker in ipairs(GameConfig.STICKERS) do
					if owned[sticker.id] == true then
						p.ownedStickers[sticker.id] = true
					end
				end
			end
			local eqSticker = tbl.equippedSticker
			if type(eqSticker) == "string" and p.ownedStickers[eqSticker] then
				p.equippedSticker = eqSticker
			end
			p.seasonXp = readCounter(tbl.seasonXp, 0)
			if type(tbl.seasonClaimed) == "table" then
				for k, v in pairs(tbl.seasonClaimed :: { [unknown]: unknown }) do
					local idx = if type(k) == "number" then k else tonumber(k)
					if idx and idx >= 1 and idx <= #GameConfig.SEASON_PASS and idx % 1 == 0 and v == true then
						p.seasonClaimed[idx] = true
					end
				end
			end
			if type(tbl.tutorialDone) == "boolean" then
				p.tutorialDone = tbl.tutorialDone :: boolean
			end
			if type(tbl.achievements) == "table" then
				local earned = tbl.achievements :: { [string]: unknown }
				for _, spec in ipairs(GameConfig.ACHIEVEMENTS) do
					if earned[spec.id] == true then
						p.achievements[spec.id] = true
					end
				end
			end
			p.revision = readCounter(tbl.revision, 0)
			if tbl.revision ~= nil and (tbl.revision ~= p.revision or p.revision >= 9007199254740991) then
				writable[id] = false
			end
			p.recentReceipts = readReceipts(tbl)
			if type(tbl.onboardingSeen) == "table" then
				for name, reached in pairs(tbl.onboardingSeen :: { [string]: unknown }) do
					if type(name) == "string" and reached == true then
						p.onboardingSeen[name] = true
					end
				end
			end
			p.onboardingSent = readCounter(tbl.onboardingSent, 0, 5)
			migrate = type(tbl.receipts) == "table"
			p.bailCredits = readCounter(tbl.bailCredits, 0)
			p.coins = readCounter(tbl.coins, p.coins)
			p.correctCalls = readCounter(tbl.correctCalls, 0)
			p.smuggleWins = readCounter(tbl.smuggleWins, 0)
			if type(tbl.upgrades) == "table" then
				local levels = tbl.upgrades :: { [string]: unknown }
				for _, spec in ipairs(GameConfig.F2P_UPGRADES) do
					p.upgrades[spec.id] = readCounter(levels[spec.id], 0, spec.maxLevel)
				end
			end
			p.streak = readCounter(tbl.streak, 0, #GameConfig.DAILY_REWARDS)
			p.lastDailyDay = readCounter(tbl.lastDailyDay, 0)
			p.dailyQuestDay = readCounter(tbl.dailyQuestDay, 0)
			p.dailyQuestProgress = readCounter(tbl.dailyQuestProgress, 0, GameConfig.DAILY_QUEST_GOAL)
			if type(tbl.dailyQuestClaimed) == "boolean" then
				p.dailyQuestClaimed = tbl.dailyQuestClaimed :: boolean
			end
			if type(tbl.redeemedCodes) == "table" then
				for cKey, cFlag in pairs(tbl.redeemedCodes :: { [string]: unknown }) do
					if cFlag == true then
						p.redeemedCodes[cKey] = true
					end
				end
			end
		end
	end
	refreshQuestDay(p)
	profiles[player.UserId] = p
	dirty[id] = migrate
	syncStats(player, p)
	return p
end

function DataProfileService.get(player: Player): StoredProfile
	local existing = profiles[player.UserId]
	if existing then
		refreshQuestDay(existing)
		return existing
	end
	if player.Parent == nil then
		local ephemeral = defaultProfile()
		refreshQuestDay(ephemeral)
		return ephemeral
	end
	local p = DataProfileService.loadPlayer(player)
	refreshQuestDay(p)
	return p
end

function DataProfileService.addCoins(player: Player, amount: number, doublePass: boolean): number
	local p = DataProfileService.get(player)
	local gain = math.floor(amount)
	if gain > 0 and doublePass then
		gain = math.floor(gain * 2)
	end
	p.coins = math.max(0, p.coins + gain)
	dirty[player.UserId] = true
	syncStats(player, p)
	return gain
end

function DataProfileService.recordOutcome(player: Player, isOfficerWin: boolean)
	local p = DataProfileService.get(player)
	if isOfficerWin then
		p.correctCalls += 1
	else
		p.smuggleWins += 1
	end
	p.dailyQuestProgress = math.min(GameConfig.DAILY_QUEST_GOAL, p.dailyQuestProgress + 1)
	dirty[player.UserId] = true
	syncStats(player, p)
end

function DataProfileService.isLoaded(player: Player): boolean
	return sessions[player.UserId] == player and profiles[player.UserId] ~= nil
end

function DataProfileService.canProcessPurchase(player: Player): boolean
	local id = player.UserId
	return not closing and not departing[id] and DataProfileService.isLoaded(player) and writable[id] == true
end

function DataProfileService.hasSaveWarning(player: Player): boolean
	local id = player.UserId
	return store ~= nil and DataProfileService.isLoaded(player) and writable[id] == false
end

function DataProfileService.markTutorialDone(player: Player)
	local p = profiles[player.UserId]
	if p and not p.tutorialDone then
		p.tutorialDone = true
		dirty[player.UserId] = true
	end
end

function DataProfileService.addSeasonXp(player: Player, amount: number, isVip: boolean)
	local p = DataProfileService.get(player)
	local gain = math.max(0, math.floor(amount * (if isVip then 1.25 else 1)))
	if gain > 0 then
		p.seasonXp += gain
		dirty[player.UserId] = true
	end
end

function DataProfileService.equipStamp(player: Player, id: string, lang: Localization.Lang): string
	local stamp = GameConfig.findStamp(id)
	if not stamp then
		return Localization.t(lang, "stamp_invalid")
	end
	local p = DataProfileService.get(player)
	if not p.ownedStamps[id] then
		if p.coins < stamp.price then
			return Localization.t(lang, "insufficient_coins")
		end
		DataProfileService.addCoins(player, -stamp.price, false)
		p.ownedStamps[id] = true
	end
	p.equippedStamp = id
	dirty[player.UserId] = true
	return string.format(Localization.t(lang, "stamp_applied"), if lang == "vi" then stamp.nameVi else stamp.nameEn)
end

function DataProfileService.equipSticker(player: Player, id: string, lang: Localization.Lang): string
	local sticker = GameConfig.findSticker(id)
	if not sticker then
		return Localization.t(lang, "sticker_invalid")
	end
	local p = DataProfileService.get(player)
	if not p.ownedStickers[id] then
		if p.coins < sticker.price then
			return Localization.t(lang, "insufficient_coins")
		end
		DataProfileService.addCoins(player, -sticker.price, false)
		p.ownedStickers[id] = true
	end
	p.equippedSticker = id
	dirty[player.UserId] = true
	return string.format(Localization.t(lang, "sticker_applied"), if lang == "vi" then sticker.nameVi else sticker.nameEn)
end

function DataProfileService.claimSeasonTier(player: Player, tierIndex: number, isVip: boolean): (boolean, number)
	local spec: GameConfig.SeasonTier? = nil
	for _, entry in ipairs(GameConfig.SEASON_PASS) do
		if entry.tier == tierIndex then
			spec = entry
			break
		end
	end
	if not spec then
		return false, 0
	end
	local p = DataProfileService.get(player)
	if p.seasonClaimed[tierIndex] or p.seasonXp < spec.xp then
		return false, 0
	end
	p.seasonClaimed[tierIndex] = true
	local total = spec.rewardCoins + (if isVip then spec.vipExtraCoins else 0)
	DataProfileService.addCoins(player, total, false)
	if spec.bonusSticker then
		p.ownedStickers[spec.bonusSticker] = true
	end
	if spec.bonusStamp then
		p.ownedStamps[spec.bonusStamp] = true
	end
	dirty[player.UserId] = true
	return true, total
end

function DataProfileService.saveOnboardingProgress(player: Player, sent: number)
	local p = profiles[player.UserId]
	if p then
		p.onboardingSent = sent
		dirty[player.UserId] = true
	end
end

function DataProfileService.unlockVip(player: Player)
	local p = DataProfileService.get(player)
	if not p.ownedSkins.stealth_agent then
		p.ownedSkins.stealth_agent = true
		dirty[player.UserId] = true
	end
end

function DataProfileService.equipSkin(player: Player, id: string, lang: Localization.Lang): string
	local skin = GameConfig.findSkin(id)
	if not skin then
		return Localization.t(lang, "skin_invalid")
	end
	local p = DataProfileService.get(player)
	if not p.ownedSkins[id] then
		if p.coins < skin.price then
			return Localization.t(lang, "insufficient_coins")
		end
		DataProfileService.addCoins(player, -skin.price, false)
		p.ownedSkins[id] = true
	end
	p.equippedSkin = id
	dirty[player.UserId] = true
	return string.format(Localization.t(lang, "skin_applied"), if lang == "vi" then skin.nameVi else skin.nameEn)
end

function DataProfileService.buyUpgrade(player: Player, upgradeId: string, lang: Localization.Lang): (boolean, string)
	local p = DataProfileService.get(player)
	local found: typeof(GameConfig.F2P_UPGRADES[1])? = nil
	for _, spec in ipairs(GameConfig.F2P_UPGRADES) do
		if spec.id == upgradeId then
			found = spec
			break
		end
	end
	if not found then
		return false, Localization.t(lang, "upgrade_invalid")
	end
	local lvl = p.upgrades[upgradeId] or 0
	if lvl >= found.maxLevel then
		return false, Localization.t(lang, "upgrade_limit")
	end
	local cost = found.baseCost + lvl * found.stepCost
	if p.coins < cost then
		return false, Localization.t(lang, "insufficient_coins")
	end
	p.coins -= cost
	p.upgrades[upgradeId] = lvl + 1
	dirty[player.UserId] = true
	syncStats(player, p)
	local name = if lang == "vi" then found.nameVi else found.nameEn
	return true, string.format(Localization.t(lang, "upgrade_done"), name, lvl + 1)
end

function DataProfileService.claimDaily(player: Player): (boolean, number)
	local p = DataProfileService.get(player)
	local today = utcDay()
	if p.lastDailyDay == today then
		return false, 0
	end
	p.streak = if p.lastDailyDay == today - 1 then ((p.streak % #GameConfig.DAILY_REWARDS) + 1) else 1
	p.lastDailyDay = today
	local reward = GameConfig.DAILY_REWARDS[p.streak] or 90
	DataProfileService.addCoins(player, reward, false)
	return true, reward
end

function DataProfileService.claimQuest(player: Player): (boolean, number)
	local p = DataProfileService.get(player)
	if p.dailyQuestClaimed or p.dailyQuestProgress < GameConfig.DAILY_QUEST_GOAL then
		return false, 0
	end
	p.dailyQuestClaimed = true
	DataProfileService.addCoins(player, GameConfig.DAILY_QUEST_REWARD, false)
	return true, GameConfig.DAILY_QUEST_REWARD
end

function DataProfileService.redeemCode(player: Player, rawCode: string): (boolean, number)
	local compact = string.gsub(rawCode, "%s+", "")
	local code = string.upper(compact)
	local reward = GameConfig.GIFTCODES[code]
	if not reward then
		return false, 0
	end
	local p = DataProfileService.get(player)
	if p.redeemedCodes[code] then
		return false, 0
	end
	p.redeemedCodes[code] = true
	DataProfileService.addCoins(player, reward, false)
	return true, reward
end

-- Kiểm tra lại trong mỗi lần Roblox gọi callback UpdateAsync.
-- So sánh cả thứ tự để chặn bản lưu cũ sau khi danh sách đã đủ 50 ID.
local function currentLedger(expected: { string }, old: unknown, revision: number): boolean
	if old == nil then
		return revision == 0 and #expected == 0
	end
	if type(old) ~= "table" then
		return false
	end
	local tbl = old :: { [string]: unknown }
	if isForeignLockActive(tbl.sessionLock, os.time()) then
		return false
	end
	-- Hai phiên có thể có cùng biên lai nhưng số dư hoặc nâng cấp khác nhau.
	if (tbl.revision or 0) ~= revision then
		return false
	end
	local saved = readReceipts(tbl)
	if #expected ~= #saved then
		return false
	end
	for i, key in ipairs(saved) do
		if expected[i] ~= key then
			return false
		end
	end
	return true
end

-- Ghi giao dịch và quyền lợi trong cùng một lần cập nhật. Không gửi ID xuống client.
function DataProfileService.grantProduct(player: Player, purchaseId: string, coins: number, bailout: boolean): (boolean, boolean)
	local id = player.UserId
	while processing[id] and not closing do
		task.wait()
	end
	local p = profiles[id]
	local ds = store
	if not p or not ds or not DataProfileService.canProcessPurchase(player) or purchaseId == "" then
		return false, false
	end
	if table.find(p.recentReceipts, purchaseId) then
		return true, false
	end
	processing[id] = true
	activeSaves += 1
	local snap = snapshot(p)
	snap.sessionLock = { jobId = CURRENT_JOB_ID, lockedAt = os.time() }
	if #snap.recentReceipts >= RECEIPT_LIMIT then
		table.remove(snap.recentReceipts, 1)
	end
	table.insert(snap.recentReceipts, purchaseId)
	snap.coins += coins
	if bailout then
		snap.bailCredits += 1
	end
	local duplicate = false
	local ok, result = pcall(function()
		return ds:UpdateAsync("u_" .. tostring(id), function(old: unknown)
			duplicate = false
			if type(old) == "table" then
				local tbl = old :: { [string]: unknown }
				local legacy = tbl.receipts
				if table.find(readReceipts(tbl), purchaseId)
					or (type(legacy) == "table" and (legacy :: { [string]: unknown })[purchaseId] == true) then
					duplicate = true
					return nil
				end
			end
			return if currentLedger(p.recentReceipts, old, p.revision) then snap else nil
		end)
	end)
	activeSaves = math.max(0, activeSaves - 1)
	processing[id] = nil
	if ok and result == nil and not duplicate then
		writable[id] = false
	end
	if not ok or result == nil then
		return ok and duplicate, false
	end
	lockHeld[id] = true
	p.revision = snap.revision
	p.recentReceipts = snap.recentReceipts
	if bailout then
		p.bailCredits += 1
	end
	p.coins += coins
	syncStats(player, p)
	return true, true
end

function DataProfileService.spendBail(player: Player): boolean
	local p = profiles[player.UserId]
	if not p or p.bailCredits <= 0 then
		return false
	end
	p.bailCredits -= 1
	dirty[player.UserId] = true
	return true
end

local function forget(userId: number)
	profiles[userId] = nil
	writable[userId] = nil
	dirty[userId] = nil
	lockHeld[userId] = nil
	departing[userId] = nil
end

function DataProfileService.savePlayer(userId: number): boolean
	while processing[userId] do
		task.wait()
	end
	local ds = store
	local p = profiles[userId]
	local releasing = closing or departing[userId] == true
	if not p or not ds or not writable[userId] then
		return true
	end
	if not dirty[userId] and not (releasing and lockHeld[userId]) then
		return true
	end
	local snap = snapshot(p)
	snap.sessionLock = if releasing then nil else { jobId = CURRENT_JOB_ID, lockedAt = os.time() }
	-- Nếu game thay đổi dữ liệu trong lúc ghi, cờ dirty sẽ được bật lại.
	dirty[userId] = false
	processing[userId] = true
	activeSaves += 1
	local ok, result = pcall(function()
		return ds:UpdateAsync("u_" .. tostring(userId), function(old: unknown)
			return if currentLedger(snap.recentReceipts, old, p.revision) then snap else nil
		end)
	end)
	activeSaves = math.max(0, activeSaves - 1)
	processing[userId] = nil
	-- Callback từ chối phiên bản cũ. Không thử ghi lại mãi hoặc tính thêm phí.
	if ok and result == nil then
		writable[userId] = false
	end
	if not ok or result == nil then
		dirty[userId] = true
		return false
	end
	lockHeld[userId] = not releasing
	p.revision = snap.revision
	-- Khi chơi tiếp, thay đổi mới sẽ được lưu ở chu kỳ sau.
	return not dirty[userId] or (not closing and not departing[userId])
end

local function flush(userId: number, attempts: number)
	for attempt = 1, attempts do
		if DataProfileService.savePlayer(userId) then
			if departing[userId] then
				forget(userId)
			end
			return
		end
		if attempt < attempts then
			task.wait(attempt)
		end
	end
	warn("AirportCustoms: profile save pending", userId)
end

function DataProfileService.cleanupPlayer(userId: number)
	sessions[userId] = nil
	departing[userId] = true
	flush(userId, 3)
end

function DataProfileService.init()
	if started then
		return
	end
	started = true
	local storeName = if RunService:IsStudio() then "AirportCustomsChaos_STUDIO_v1" else DATASTORE_NAME
	local ok, ds = pcall(function()
		return DataStoreService:GetDataStore(storeName)
	end)
	if not ok then
		return
	end
	store = ds :: DataStore
	task.spawn(function()
		while not closing do
			task.wait(60)
			if closing then
				break
			end
			for id in pairs(profiles) do
				if dirty[id] and writable[id] and not processing[id] then
					task.spawn(flush, id, 1)
				end
			end
		end
	end)
end

function DataProfileService.saveAllActive()
	closing = true
	local deadline = os.clock() + 25
	local pending = 0
	-- Chờ cả hồ sơ đang ghi, đang giữ SessionLock và người vừa rời game. Mỗi người có luồng riêng.
	for id in pairs(profiles) do
		if processing[id] or ((dirty[id] or lockHeld[id]) and writable[id]) then
			pending += 1
			task.spawn(function()
				local ok, err = pcall(flush, id, 3)
				pending -= 1
				if not ok then
					warn("AirportCustoms: shutdown save failed", id, err)
				end
			end)
		end
	end
	while pending > 0 and os.clock() < deadline do
		task.wait(0.05)
	end
	while activeSaves > 0 and os.clock() < deadline do
		task.wait(0.05)
	end
	if pending > 0 then
		warn("AirportCustoms: unfinished saves at shutdown", pending)
	end
end

return DataProfileService
