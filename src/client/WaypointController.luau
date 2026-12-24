--!strict
-- src/client/WaypointController.luau
-- 3D distance-aware BillboardGui waypoints for Airport Customs Chaos

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local GameTypes = require(Shared:WaitForChild("GameTypes"))
local Localization = require(Shared:WaitForChild("Localization"))
local EffectsAndAudioController = require(script.Parent:WaitForChild("EffectsAndAudioController"))

type StatePayload = GameTypes.StatePayload
type Lang = Localization.Lang

local WaypointController = {}

local cachedMap: Instance? = nil
local xrayLabel: TextLabel? = nil
local suitcaseLabel: TextLabel? = nil
local boardingLabel: TextLabel? = nil
local detainLabel: TextLabel? = nil

local function makeBeacon(part: BasePart, name: string, offsetY: number, width: number, col: Color3): TextLabel
	local old = part:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = name
	bb.Size = UDim2.new(0, width, 0, 28)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 140
	bb.Enabled = false
	bb.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundColor3 = Color3.fromRGB(9, 15, 28)
	lbl.BackgroundTransparency = 0.2
	lbl.TextColor3 = col
	lbl.Font = Enum.Font.GothamBold
	lbl.TextScaled = true
	lbl.Text = ""
	lbl.Parent = bb

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = 1.5
	s.Parent = lbl
	local cap = Instance.new("UITextSizeConstraint")
	cap.MinTextSize = 9
	cap.MaxTextSize = 13
	cap.Parent = lbl
	return lbl
end

local function destroyBeacon(lbl: TextLabel?)
	if lbl and lbl.Parent then
		lbl.Parent:Destroy()
	end
end

local function setBeaconState(lbl: TextLabel?, visible: boolean, text: string?, color: Color3?)
	if not lbl or not lbl.Parent then
		return
	end
	local bb = lbl.Parent
	if bb and bb:IsA("BillboardGui") then
		bb.Enabled = visible
	end
	if visible and text then
		lbl.Text = text
	end
	if color then
		lbl.TextColor3 = color
		local st = lbl:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = color
		end
	end
end

local function getPlayerPos(): Vector3?
	local char = Players.LocalPlayer.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	return nil
end

local function withDist(lbl: TextLabel?, text: string, myPos: Vector3?): string
	if not (lbl and myPos) then
		return text
	end
	local bb = lbl.Parent
	local part = if bb then bb.Parent else nil
	if part and part:IsA("BasePart") then
		local dist = math.floor((part.Position - myPos).Magnitude + 0.5)
		return text .. " · " .. tostring(dist) .. "m"
	end
	return text
end

local function attachIfMissing(map: Instance, partName: string, guiName: string, offsetY: number, width: number, col: Color3, current: TextLabel?): TextLabel?
	if current and current.Parent then
		return current
	end
	local part = map:FindFirstChild(partName)
	if part and part:IsA("BasePart") then
		return makeBeacon(part, guiName, offsetY, width, col)
	end
	return nil
end

function WaypointController.cleanup()
	destroyBeacon(xrayLabel)
	destroyBeacon(suitcaseLabel)
	destroyBeacon(boardingLabel)
	destroyBeacon(detainLabel)
	xrayLabel = nil
	suitcaseLabel = nil
	boardingLabel = nil
	detainLabel = nil
	cachedMap = nil
end

function WaypointController.update(st: StatePayload, lang: Lang)
	local map = Workspace:FindFirstChild(GameConfig.MAP_FOLDER_NAME)
	if not map then
		return
	end
	if cachedMap ~= map then
		WaypointController.cleanup()
		cachedMap = map
	end

	if EffectsAndAudioController.isMotionReduced() then
		setBeaconState(xrayLabel, false, nil, nil)
		setBeaconState(suitcaseLabel, false, nil, nil)
		setBeaconState(boardingLabel, false, nil, nil)
		setBeaconState(detainLabel, false, nil, nil)
		return
	end

	xrayLabel = attachIfMissing(map, "XrayConveyor", "WpXray", 4.6, 126, Color3.fromRGB(56, 189, 248), xrayLabel)
	suitcaseLabel = attachIfMissing(map, "SuitcaseProp", "WpSuitcase", 3.4, 128, Color3.fromRGB(250, 204, 21), suitcaseLabel)
	boardingLabel = attachIfMissing(map, "BoardingGatePad", "WpBoarding", 5.2, 134, Color3.fromRGB(74, 222, 128), boardingLabel)
	detainLabel = attachIfMissing(map, "DetainChute", "WpDetain", 5.2, 134, Color3.fromRGB(248, 113, 113), detainLabel)

	local myPos = getPlayerPos()
	local isOfficer = st.playerData.role == "OFFICER"
	local ownsActiveBag = not st.activeCase.isBot and st.activeCase.travelerId == Players.LocalPlayer.UserId

	setBeaconState(
		xrayLabel,
		isOfficer and st.phase == "INSPECTION",
		withDist(xrayLabel, Localization.t(lang, "wp_xray"), myPos),
		Color3.fromRGB(56, 189, 248)
	)
	setBeaconState(
		suitcaseLabel,
		(not isOfficer) and ownsActiveBag and st.phase == "INSPECTION",
		withDist(suitcaseLabel, Localization.t(lang, "wp_suitcase"), myPos),
		Color3.fromRGB(250, 204, 21)
	)
	setBeaconState(
		boardingLabel,
		st.phase == "VERDICT" and st.verdict == "approved",
		withDist(boardingLabel, Localization.t(lang, "wp_boarding"), myPos),
		Color3.fromRGB(74, 222, 128)
	)
	setBeaconState(
		detainLabel,
		(st.phase == "VERDICT" and st.verdict == "detained") or st.playerData.jailSeconds > 0,
		withDist(detainLabel, Localization.t(lang, "wp_detain"), myPos),
		Color3.fromRGB(248, 113, 113)
	)
end

return WaypointController
