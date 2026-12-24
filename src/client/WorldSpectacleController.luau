--!strict
-- src/client/WorldSpectacleController.luau
-- Màn hình X-Ray 3D trên cổng, bảng chuyến bay 3D và hiệu ứng Contraband Pop-out 3D phía client

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local DestinationConfig = require(Shared:WaitForChild("DestinationConfig"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local GameTypes = require(Shared:WaitForChild("GameTypes"))
local Localization = require(Shared:WaitForChild("Localization"))

local XrayVisualizer = require(script.Parent:WaitForChild("XrayVisualizer"))

type StatePayload = GameTypes.StatePayload
type Lang = Localization.Lang

local WorldSpectacleController = {}

local activePopFolder: Folder? = nil
local popCleanupConn: RBXScriptConnection? = nil
local lastWorldSig = ""
local lastFlightSig = ""

local function tintColor(tint: string): Color3
	if tint == "OBSCURED" then
		return Color3.fromRGB(100, 116, 139)
	elseif tint == "DANGER" then
		return Color3.fromRGB(239, 68, 68)
	elseif tint == "METAL" then
		return Color3.fromRGB(245, 158, 11)
	end
	return Color3.fromRGB(34, 197, 94)
end

local function clearPop()
	if popCleanupConn then
		popCleanupConn:Disconnect()
		popCleanupConn = nil
	end
	if activePopFolder then
		activePopFolder:Destroy()
		activePopFolder = nil
	end
end

function WorldSpectacleController.clear()
	clearPop()
end

function WorldSpectacleController.updateDisplays(st: StatePayload, lang: Lang)
	local map = Workspace:FindFirstChild(GameConfig.MAP_FOLDER_NAME)
	if not map then
		return
	end

	-- 1. Màn hình X-Ray 3D trên cổng cho toàn bộ phòng cùng xem
	local screenPart = map:FindFirstChild("XrayWorldScreen")
	local xrayGui = if screenPart then screenPart:FindFirstChild("WorldXrayDisplay") else nil
	if xrayGui and xrayGui:IsA("SurfaceGui") then
		local sig = st.roundNumber .. "|" .. st.phase .. "|" .. tostring(st.verdict or "") .. "|" .. lang
		for _, entry in ipairs(st.activeCase.xrayEntries) do
			sig ..= "|" .. entry.itemId
		end
		if sig ~= lastWorldSig then
			lastWorldSig = sig
			local oldGrid = xrayGui:FindFirstChild("Slots")
			if oldGrid then
				oldGrid:Destroy()
			end
			local holder = Instance.new("Frame")
			holder.Name = "Slots"
			holder.Position = UDim2.fromScale(0.03, 0.24)
			holder.Size = UDim2.fromScale(0.94, 0.54)
			holder.BackgroundColor3 = Color3.fromRGB(3, 18, 32)
			holder.BorderSizePixel = 0
			holder.Parent = xrayGui
			local layout = Instance.new("UIListLayout")
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			layout.VerticalAlignment = Enum.VerticalAlignment.Center
			layout.Padding = UDim.new(0.02, 0)
			layout.Parent = holder

			for _, entry in ipairs(st.activeCase.xrayEntries) do
				local card = Instance.new("Frame")
				card.Size = UDim2.fromScale(0.23, 0.9)
				card.BackgroundColor3 = Color3.fromRGB(12, 26, 45)
				card.BorderSizePixel = 0
				card.Parent = holder
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 8)
				corner.Parent = card
				local col = tintColor(entry.xrayTint)
				local stroke = Instance.new("UIStroke")
				stroke.Color = col
				stroke.Thickness = 3
				stroke.Parent = card

				local iconBox = Instance.new("Frame")
				iconBox.Size = UDim2.fromScale(1, 0.68)
				iconBox.Position = UDim2.fromScale(0, 0.04)
				iconBox.BackgroundTransparency = 1
				iconBox.Parent = card
				XrayVisualizer.render(iconBox, entry.itemId, col, entry.obscuredByFoil, entry.foilHint)

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(0.92, 0.26)
				lbl.Position = UDim2.fromScale(0.04, 0.72)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.GothamBold
				lbl.TextScaled = true
				lbl.TextColor3 = Color3.fromRGB(241, 245, 249)
				lbl.Text = if lang == "vi" then entry.labelVi else entry.labelEn
				lbl.Parent = card
			end

			local status = xrayGui:FindFirstChild("StatusLine")
			if not status then
				local created = Instance.new("TextLabel")
				created.Name = "StatusLine"
				created.Size = UDim2.fromScale(0.96, 0.16)
				created.Position = UDim2.fromScale(0.02, 0.81)
				created.BackgroundTransparency = 1
				created.Font = Enum.Font.GothamBlack
				created.TextScaled = true
				created.Parent = xrayGui
				status = created
			end
			if status and status:IsA("TextLabel") then
				if st.phase == "VERDICT" and st.verdict == "detained" then
					status.TextColor3 = Color3.fromRGB(255, 97, 87)
					status.Text = Localization.t(lang, "stamp_detained")
				elseif st.phase == "VERDICT" and st.verdict == "approved" then
					status.TextColor3 = Color3.fromRGB(74, 252, 156)
					status.Text = Localization.t(lang, "stamp_approved")
				else
					status.TextColor3 = Color3.fromRGB(125, 211, 252)
					status.Text = st.activeCase.travelerName
				end
			end
		end
	end

	-- 2. Bảng chuyến bay & luật điểm đến 3D
	local boardPart = map:FindFirstChild("FlightInfoBoard")
	local boardGui = if boardPart then boardPart:FindFirstChild("FlightBoard") else nil
	if boardGui and boardGui:IsA("SurfaceGui") then
		local eventKey = tostring(st.flightEvent or "")
		local fSig = st.destinationId .. "|" .. eventKey .. "|" .. lang
		if fSig ~= lastFlightSig then
			lastFlightSig = fSig
			local dest = DestinationConfig.get(st.destinationId)
			local body = boardGui:FindFirstChild("FlightBody")
			if not body then
				local created = Instance.new("Frame")
				created.Name = "FlightBody"
				created.Size = UDim2.fromScale(0.94, 0.74)
				created.Position = UDim2.fromScale(0.03, 0.23)
				created.BackgroundTransparency = 1
				created.Parent = boardGui
				body = created
			end
			if body and body:IsA("Frame") then
				for _, ch in ipairs(body:GetChildren()) do
					if ch:IsA("GuiObject") then
						ch:Destroy()
					end
				end
				local nameLbl = Instance.new("TextLabel")
				nameLbl.Size = UDim2.fromScale(1, 0.34)
				nameLbl.BackgroundTransparency = 1
				nameLbl.Font = Enum.Font.GothamBlack
				nameLbl.TextScaled = true
				nameLbl.TextColor3 = dest.accent
				nameLbl.Text = dest.code .. "  ·  " .. Localization.t(lang, dest.nameKey)
				nameLbl.Parent = body

				local ruleLbl = Instance.new("TextLabel")
				ruleLbl.Size = UDim2.fromScale(1, 0.3)
				ruleLbl.Position = UDim2.fromScale(0, 0.35)
				ruleLbl.BackgroundTransparency = 1
				ruleLbl.Font = Enum.Font.GothamBold
				ruleLbl.TextScaled = true
				ruleLbl.TextWrapped = true
				ruleLbl.TextColor3 = Color3.fromRGB(241, 245, 249)
				ruleLbl.Text = Localization.t(lang, dest.ruleKey)
				ruleLbl.Parent = body

				if st.flightEvent then
					local evKey = if st.flightEvent == "DOUBLE_BOUNTY" then "flight_bounty" elseif st.flightEvent == "STRICT_ORGANIC_BAN" then "flight_organic" else "flight_rush"
					local evLbl = Instance.new("TextLabel")
					evLbl.Size = UDim2.fromScale(1, 0.28)
					evLbl.Position = UDim2.fromScale(0, 0.69)
					evLbl.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
					evLbl.Font = Enum.Font.GothamBlack
					evLbl.TextScaled = true
					evLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
					evLbl.Text = Localization.t(lang, evKey)
					evLbl.Parent = body
				end
			end
		end
	end
end

function WorldSpectacleController.spawnContrabandPop(reducedMotion: boolean)
	clearPop()
	if reducedMotion then
		return
	end
	local map = Workspace:FindFirstChild(GameConfig.MAP_FOLDER_NAME)
	local bag = if map then map:FindFirstChild("SuitcaseProp") else nil
	if not bag or not bag:IsA("BasePart") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "LocalContrabandPop"
	folder.Parent = Workspace
	activePopFolder = folder

	local palette = {
		Color3.fromRGB(251, 191, 36),
		Color3.fromRGB(239, 68, 68),
		Color3.fromRGB(34, 211, 238),
		Color3.fromRGB(244, 114, 182),
		Color3.fromRGB(74, 222, 128),
		Color3.fromRGB(255, 255, 255),
	}
	type Piece = { part: Part, vel: Vector3, spin: Vector3 }
	local pieces: { Piece } = {}
	for i = 1, 8 do
		local p = Instance.new("Part")
		p.Size = if i == 1 then Vector3.new(1.1, 1.1, 1.1) else Vector3.new(0.55, 0.55, 0.35)
		p.Shape = if i <= 2 then Enum.PartType.Ball else Enum.PartType.Block
		p.Material = if i <= 3 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Color = palette[((i - 1) % #palette) + 1]
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = bag.CFrame * CFrame.new(0, 1.5, 0)
		p.Parent = folder
		local angle = (i / 8) * math.pi * 2
		table.insert(pieces, {
			part = p,
			vel = Vector3.new(math.cos(angle) * 9, 14 + (i % 3) * 3.5, math.sin(angle) * 9),
			spin = Vector3.new(4 + i, 5, 3 + i * 0.5),
		})
	end

	local elapsed = 0
	popCleanupConn = RunService.PreRender:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= 2.2 then
			clearPop()
			return
		end
		for _, piece in ipairs(pieces) do
			piece.vel += Vector3.new(0, -34 * dt, 0)
			local nextPos = piece.part.Position + piece.vel * dt
			if nextPos.Y < 0.6 then
				nextPos = Vector3.new(nextPos.X, 0.6, nextPos.Z)
				piece.vel = Vector3.new(piece.vel.X * 0.6, math.abs(piece.vel.Y) * 0.45, piece.vel.Z * 0.6)
			end
			piece.part.CFrame = CFrame.new(nextPos) * CFrame.Angles(piece.spin.X * elapsed, piece.spin.Y * elapsed, piece.spin.Z * elapsed)
			piece.part.Transparency = math.clamp((elapsed - 1.4) / 0.8, 0, 1)
		end
	end)
end

return WorldSpectacleController
