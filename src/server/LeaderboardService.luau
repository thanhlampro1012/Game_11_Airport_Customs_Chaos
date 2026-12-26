--!strict
-- Điểm do server ghi nhận. Chỉ luồng nền mới gọi dịch vụ lưu trữ.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local GameTypes = require(Shared:WaitForChild("GameTypes"))
local Localization = require(Shared:WaitForChild("Localization"))

local LeaderboardService = {}
local LIMIT = 6
local PENDING_LIMIT = 64
local gold = Color3.fromRGB(253, 205, 74)
local cyan = Color3.fromRGB(103, 232, 249)
local white = Color3.fromRGB(241, 245, 249)
local medals = { gold, Color3.fromRGB(203, 213, 225), Color3.fromRGB(253, 164, 103) }

type Score = { name: string, value: number }
type Board = {
	key: string,
	store: OrderedDataStore?,
	online: { [number]: Score },
	saved: { [number]: number },
	pending: { [number]: Score },
	global: { [number]: Score }?,
	status: TextLabel,
	rows: { { name: TextLabel, score: TextLabel } },
}
local boards: { Board } = {}

local function bilingual(key: string): string
	return Localization.t("en", key) .. " / " .. Localization.t("vi", key)
end

local function label(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Position = UDim2.fromScale(x, y)
	text.Size = UDim2.fromScale(w, h)
	text.Font = Enum.Font.GothamBold
	text.BackgroundTransparency = 1
	text.TextColor3 = color
	text.Text = ""
	text.TextScaled = true
	text.Parent = parent
	return text
end

local function createBoard(map: Folder, name: string, key: string, metric: string, accent: Color3): Board
	local part = map:FindFirstChild(name) :: Part
	local face = part:FindFirstChild("Rankings") :: SurfaceGui
	local status = label(face, "Source", 0.03, 0.92, 0.94, 0.055, accent)
	label(face, "Metric", 0.03, 0.175, 0.94, 0.06, white).Text = bilingual(metric)
	local board: Board = { key = key, online = {}, saved = {}, pending = {}, global = nil, store = nil, rows = {}, status = status }
	for rank = 1, LIMIT do
		local y = 0.26 + (rank - 1) * 0.108
		local stripe = Instance.new("Frame")
		stripe.Name = "Rank" .. rank
		stripe.BorderSizePixel = 0
		stripe.BackgroundColor3 = if rank % 2 == 1 then Color3.fromRGB(24, 46, 74) else Color3.fromRGB(15, 31, 54)
		stripe.Position = UDim2.fromScale(0.02, y)
		stripe.Size = UDim2.fromScale(0.96, 0.1)
		stripe.Parent = face
		local color = medals[rank] or white
		label(stripe, "Position", 0.01, 0.12, 0.09, 0.76, color).Text = string.format("%02d", rank)
		local username = label(stripe, "Username", 0.13, 0.12, 0.63, 0.76, white)
		username.TextXAlignment = Enum.TextXAlignment.Left
		local score = label(stripe, "Score", 0.77, 0.12, 0.21, 0.76, color)
		score.TextXAlignment = Enum.TextXAlignment.Right
		table.insert(board.rows, { name = username, score = score })
	end
	return board
end

local function render(board: Board)
	local global = board.global
	local rows: { Score } = {}
	if global then
		for id, row in pairs(global) do
			local live = board.online[id]
			if not live or live.value < row.value then
				table.insert(rows, row)
			end
		end
	else
		for i, name in ipairs(GameConfig.BOT_NAMES) do
			local score = if board.key == "correctCalls" then 5 - i else i
			table.insert(rows, { name = Localization.t("en", "rank_bot") .. " " .. name, value = score })
		end
	end
	for id, row in pairs(board.online) do
		local old = if global then global[id] else nil
		if not global or (id > 0 and row.value > 0 and (not old or row.value >= old.value)) then
			table.insert(rows, row)
		end
	end
	table.sort(rows, function(a: Score, b: Score)
		if a.value == b.value then
			return a.name < b.name
		end
		return a.value > b.value
	end)
	board.status.Text = bilingual(if global then "rank_global" else "rank_local")
	for i, line in ipairs(board.rows) do
		local row = rows[i]
		line.name.Text = if row then row.name else "—"
		line.score.Text = if row then tostring(row.value) else ""
	end
end

-- Giữ điểm cao nhất của mỗi UserId. Giới hạn RAM kể cả khi API tắt lâu.
local function retain(rows: { [number]: Score }, id: number, row: Score, limit: number)
	local previous = rows[id]
	if previous then
		if previous.value < row.value then
			rows[id] = row
		end
		return
	end
	local count, lowest = 0, id
	rows[id] = row
	for userId, entry in pairs(rows) do
		count += 1
		if entry.value < rows[lowest].value then
			lowest = userId
		end
	end
	if count > limit then
		rows[lowest] = nil
	end
end

local function publish(board: Board, id: number, row: Score)
	local store = board.store
	local score = row.value
	if not store or id <= 0 or score <= (board.saved[id] or 0) then
		return
	end
	-- Hai bộ đếm chỉ tăng. Không để bản lưu cũ ghi đè điểm cao hơn từ server khác.
	store:UpdateAsync(tostring(id), function(old: unknown)
		local nextValue = if type(old) == "number" then math.max(old, score) else score
		return nextValue, nil, nil
	end)
	local pending = board.pending[id]
	if pending and pending.value <= score then
		board.pending[id] = nil
	end
	if board.online[id] == row then
		board.saved[id] = score
	end
	if board.global then
		retain(board.global, id, row, LIMIT)
	end
end

local function connectStore(board: Board): OrderedDataStore
	local suffix = if game:GetService("RunService"):IsStudio() then "_STUDIO_v1" else "_v1"
	local store = board.store or DataStoreService:GetOrderedDataStore("AirportCustomsChaos_" .. board.key .. suffix)
	board.store = store
	return store
end

local function refresh(board: Board)
	local store = connectStore(board)
	for id, row in pairs(board.pending) do
		publish(board, id, row)
	end
	for id, row in pairs(board.online) do
		publish(board, id, row)
	end
	local page = store:GetSortedAsync(false, LIMIT, 1):GetCurrentPage()
	local top: { [number]: Score } = {}
	for _, entry in ipairs(page) do
		local id = tonumber(entry.key)
		if id and id > 0 and type(entry.value) == "number" then
			local known = board.online[id] or (if board.global then board.global[id] else nil)
			local name = if known then known.name else ""
			if name == "" or string.sub(name, 1, 1) == "#" then
				local ok, result = pcall(function()
					return Players:GetNameFromUserIdAsync(id)
				end)
				name = if ok then result else "#" .. tostring(id)
			end
			top[id] = { name = name, value = entry.value }
		end
	end
	board.global = top
end

function LeaderboardService.init(map: Folder)
	boards = {
		createBoard(map, "OfficerLeaderboardBoard", "correctCalls", "rank_calls", cyan),
		createBoard(map, "SmugglerLeaderboardBoard", "smuggleWins", "rank_wins", gold),
	}
	for _, board in ipairs(boards) do
		render(board)
		task.spawn(function()
			while map.Parent do
				if not pcall(refresh, board) then
					board.store = nil
					board.global = nil
				end
				render(board)
				task.wait(60)
			end
		end)
	end
end

function LeaderboardService.syncPlayer(player: Player, calls: number, wins: number, role: GameTypes.RoleKind, streak: number, vip: boolean)
	for _, board in ipairs(boards) do
		local value = if board.key == "correctCalls" then calls else wins
		local previous = board.online[player.UserId]
		if not previous or previous.value ~= value then
			board.online[player.UserId] = { name = player.Name, value = value }
			render(board)
		end
	end

	-- StateSync chạy cả sau respawn và sau khi mua pass, không cần tạo thêm kết nối.
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local signature = role .. "/" .. streak .. "/" .. tostring(vip) .. "/" .. tostring(calls + wins)
	local old = head:FindFirstChild("CustomsTitle")
	if old then
		if old:GetAttribute("Signature") == signature then
			return
		end
		old:Destroy()
	end
	local tag = Instance.new("BillboardGui")
	tag.Name = "CustomsTitle"
	tag:SetAttribute("Signature", signature)
	tag.Adornee = head
	tag.MaxDistance = 65
	tag.StudsOffsetWorldSpace = Vector3.new(0, 3.35, 0)
	tag.Size = UDim2.fromOffset(200, 64)
	tag.LightInfluence = 0
	local officer = role == "OFFICER"
	local rankIdx = GameConfig.rankForScore(calls + wins)
	local rankSpec = GameConfig.RANKS[rankIdx + 1] or GameConfig.RANKS[1]
	local title = label(tag, "Role", 0, 0.31, 1, 0.31, if officer then cyan else Color3.fromRGB(253, 164, 103))
	title.Text = bilingual(if officer then "role_officer" else "role_smuggler") .. " · " .. rankSpec.nameEn
	title.TextStrokeTransparency = 0.15
	local line = label(tag, "Streak", 0, 0.65, 1, 0.28, white)
	line.Text = bilingual("win_streak") .. "  " .. streak
	line.TextStrokeTransparency = 0.15
	if vip then
		local badge = label(tag, "VIP", 0, 0, 1, 0.3, gold)
		badge.Text = bilingual("vip_badge")
		badge.TextStrokeTransparency = 0.1
	end
	tag.Parent = head
end

function LeaderboardService.removePlayer(id: number)
	for _, board in ipairs(boards) do
		local row = board.online[id]
		board.online[id] = nil
		if row then
			if id > 0 and row.value > (board.saved[id] or 0) then
				retain(board.pending, id, row, PENDING_LIMIT)
				task.spawn(function()
					pcall(publish, board, id, row)
					render(board)
				end)
			end
			render(board)
		end
		board.saved[id] = nil
	end
end

function LeaderboardService.flush()
	for _, board in ipairs(boards) do
		if not board.store and (next(board.pending) or next(board.online)) then
			pcall(connectStore, board)
		end
		for id, row in pairs(board.pending) do
			pcall(publish, board, id, row)
		end
		for id, row in pairs(board.online) do
			pcall(publish, board, id, row)
		end
	end
end

return LeaderboardService
