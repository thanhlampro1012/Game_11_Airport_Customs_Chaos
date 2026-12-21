--!strict
-- src/server/SecurityGuard.luau
-- Chống Exploit, NaN, rate-limit sliding window 1s và validate danh sách vật phẩm va-li

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local SecurityGuard = {}

local lastEventAt: { [string]: number } = {}
local windowLog: { [string]: { number } } = {}
local validItemIds: { [string]: boolean } = {}
for _, spec in ipairs(GameConfig.ITEMS) do
	validItemIds[spec.id] = true
end

function SecurityGuard.isSafeShortString(val: unknown, maxLen: number): boolean
	if type(val) ~= "string" then
		return false
	end
	local txt = val :: string
	return #txt > 0 and #txt <= maxLen
end

function SecurityGuard.checkRateLimit(player: Player, channel: string, minCooldownSec: number, maxPerSec: number): boolean
	local now = os.clock()
	local key = tostring(player.UserId) .. ":" .. channel
	local prev = lastEventAt[key]
	if prev and (now - prev) < minCooldownSec then
		return false
	end
	local log = windowLog[key]
	if not log then
		log = {}
		windowLog[key] = log
	end
	local writePtr = 1
	for readPtr = 1, #log do
		if (now - log[readPtr]) < 1.0 then
			log[writePtr] = log[readPtr]
			writePtr += 1
		end
	end
	while #log >= writePtr do
		table.remove(log)
	end
	if #log >= maxPerSec then
		return false
	end
	table.insert(log, now)
	lastEventAt[key] = now
	return true
end

function SecurityGuard.sanitizeBagList(raw: unknown): { string }?
	if type(raw) ~= "table" or getmetatable(raw) ~= nil then
		return nil
	end
	-- Duyệt cả khóa lạ và các phần tử sau lỗ trống. Không nhận một phần va-li.
	local clean: { string } = {}
	local seen: { [string]: boolean } = {}
	local count = 0
	local highest = 0
	for key, entry in pairs(raw :: { [unknown]: unknown }) do
		if type(key) ~= "number" or key < 1 or key > GameConfig.MAX_BAG_ITEMS or key % 1 ~= 0 then
			return nil
		end
		if type(entry) ~= "string" or #entry > 64 or not validItemIds[entry] or seen[entry] then
			return nil
		end
		seen[entry] = true
		clean[key] = entry
		count += 1
		highest = math.max(highest, key)
	end
	if count == 0 or highest ~= count then
		return nil
	end
	return clean
end

function SecurityGuard.cleanupPlayer(userId: number)
	local prefix = tostring(userId) .. ":"
	for k in pairs(lastEventAt) do
		if string.sub(k, 1, #prefix) == prefix then
			lastEventAt[k] = nil
		end
	end
	for k in pairs(windowLog) do
		if string.sub(k, 1, #prefix) == prefix then
			windowLog[k] = nil
		end
	end
end

return SecurityGuard
