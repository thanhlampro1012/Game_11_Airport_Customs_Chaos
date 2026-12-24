--!strict
-- Một hành khách đại diện cho va-li đang soi, kể cả lượt bot, kèm bong bóng lời khai & sticker va-li.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Workspace = game:GetService("Workspace")

local QueueVisuals = {}
type Limb = { weld: Weld, pivot: CFrame, direction: number }
local limbs: { Limb } = {}
local bags: { BasePart } = {}
local colors: { Color3 } = {}
local torso: BasePart
local head: BasePart? = nil
local bubbleLabel: TextLabel? = nil
local bubbleGui: BillboardGui? = nil
local start: Vector3
local gate: Vector3
local chute: Vector3
local boarding: Vector3

local OUTFIT_COLORS = {
	Color3.fromRGB(14, 116, 144),
	Color3.fromRGB(126, 34, 206),
	Color3.fromRGB(190, 24, 93),
	Color3.fromRGB(21, 128, 61),
	Color3.fromRGB(180, 83, 9),
	Color3.fromRGB(29, 78, 216),
}

local scan = 0
local exitTime = 0
local decision: ("approve" | "detain")? = nil
local flightTime = GameConfig.JAIL_FLIGHT_SEC
local moveSpeed = 1
local airborne = false
local finished = false
local colorOffset = 0
local wall: BasePart
local closed: CFrame
local doorTime = 0
local chickenFaces: { [BasePart]: { Part } } = {}

local function walk(position: Vector3, yaw: number, distance: number, stride: number)
	local swing = math.sin(distance * 1.8) * 0.52 * stride
	local bob = math.abs(swing) * 0.18
	torso.CFrame = CFrame.new(position + Vector3.new(0, bob, 0)) * CFrame.Angles(0, yaw, 0)
	for _, limb in ipairs(limbs) do
		limb.weld.C0 = limb.pivot * CFrame.Angles(swing * limb.direction, 0, 0)
	end
end

local function moveBags(progress: number, outgoing: number)
	for index, bag in ipairs(bags) do
		local x = (progress - index) * 5
		if index == 1 then
			x += outgoing * 19
		end
		bag.CFrame = CFrame.new(x, 2.5, -4)
	end
end

local function ensureBubble(npcHead: BasePart)
	local existing = npcHead:FindFirstChild("SpeechBubble")
	if existing and existing:IsA("BillboardGui") then
		bubbleGui = existing
		local lbl = existing:FindFirstChild("Text")
		if lbl and lbl:IsA("TextLabel") then
			bubbleLabel = lbl
		end
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "SpeechBubble"
	gui.Adornee = npcHead
	gui.Size = UDim2.fromOffset(220, 56)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 60
	gui.LightInfluence = 0
	gui.Enabled = false
	gui.Parent = npcHead

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(9, 20, 39)
	bg.BackgroundTransparency = 0.12
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = bg
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(56, 189, 248)
	stroke.Thickness = 1.5
	stroke.Parent = bg

	local txt = Instance.new("TextLabel")
	txt.Name = "Text"
	txt.Size = UDim2.new(1, -12, 1, -8)
	txt.Position = UDim2.fromOffset(6, 4)
	txt.BackgroundTransparency = 1
	txt.Font = Enum.Font.GothamBold
	txt.TextColor3 = Color3.fromRGB(241, 245, 249)
	txt.TextScaled = true
	txt.TextWrapped = true
	txt.Text = ""
	txt.Parent = bg

	bubbleGui = gui
	bubbleLabel = txt
end

function QueueVisuals.init(folder: Folder)
	wall = folder:WaitForChild("JailGlassWall") :: BasePart
	closed = wall.CFrame
	for _, name in ipairs({ "SuitcaseProp", "QueueBag1", "QueueBag2", "QueueBag3" }) do
		local bag = folder:WaitForChild(name) :: BasePart
		for _, label in ipairs({ "BandLeft", "BandRight", "Handle", "PostLeft", "PostRight", "Ticket" }) do
			local detail = bag:WaitForChild(label) :: BasePart
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bag
			weld.Part1 = detail
			weld.Parent = detail
			detail.Massless = true
			detail.Anchored = false
		end
		table.insert(bags, bag)
		table.insert(colors, bag.Color)
	end
	local npc = folder:WaitForChild("PassengerNPC")
	torso = npc:WaitForChild("Torso") :: BasePart
	local foundHead = npc:FindFirstChild("Head")
	if foundHead and foundHead:IsA("BasePart") then
		head = foundHead
		ensureBubble(foundHead)
	end
	start = torso.Position
	gate = Vector3.new(start.X, start.Y, -10)
	local pad = folder:WaitForChild("BoardingGatePad") :: BasePart
	local slide = folder:WaitForChild("DetainChute") :: BasePart
	boarding = pad.Position + Vector3.new(0, start.Y + pad.Size.Y / 2, 0)
	chute = slide.Position + Vector3.new(0, start.Y + slide.Size.Y / 2, 0)

	-- Khớp ở vai và hông. Chỉ thân người được neo khi đi bộ.
	local directions: { [string]: number } = { LeftLeg = 1, RightLeg = -1, LeftArm = -1, RightArm = 1 }
	for _, part in ipairs(npc:GetChildren()) do
		if part:IsA("BasePart") and part ~= torso and part.Anchored then
			local direction = directions[part.Name]
			local joint = Instance.new("Weld")
			joint.Part0 = torso
			joint.Part1 = part
			joint.C1 = if direction then CFrame.new(0, part.Size.Y / 2, 0) else CFrame.new()
			joint.C0 = torso.CFrame:ToObjectSpace(part.CFrame) * joint.C1
			joint.Parent = torso
			part.Massless = true
			part.Anchored = false
			if direction then
				table.insert(limbs, { weld = joint, pivot = joint.C0, direction = direction })
			end
		end
	end
end

function QueueVisuals.setTravelerBubble(text: string, mood: string?)
	local gui, label = bubbleGui, bubbleLabel
	if not gui or not label then
		return
	end
	local prefix = if mood == "SWEATING" then "💦 " elseif mood == "NERVOUS" then "💧 " else ""
	label.Text = prefix .. text
	gui.Enabled = text ~= ""
end

function QueueVisuals.setTravelerLook(travelerId: number)
	if not torso then
		return
	end
	local idx = (math.abs(travelerId) % #OUTFIT_COLORS) + 1
	torso.Color = OUTFIT_COLORS[idx]
end

-- Các chi tiết luôn đi cùng va-li, tái sử dụng khi đổi mẫu hoặc chuyển hàng.
local function chickenFace(bag: BasePart, show: boolean)
	local face = chickenFaces[bag]
	if not face and show then
		face = {}
		chickenFaces[bag] = face
		local function detail(name: string, offset: Vector3, size: Vector3, color: Color3)
			local part = Instance.new("Part")
			part.Name = name
			part.Shape = Enum.PartType.Ball
			part.Size = size
			part.Color = color
			part.CanCollide = false
			part.Massless = true
			part.CFrame = bag.CFrame * CFrame.new(offset)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bag
			weld.Part1 = part
			weld.Parent = part
			part.Parent = bag
			table.insert(chickenFaces[bag], part)
		end
		for _, x in ipairs({ -0.44, 0.44 }) do
			detail("Eye", Vector3.new(x, 0.12, 0.92), Vector3.new(0.22, 0.28, 0.14), Color3.fromRGB(18, 24, 37))
		end
		detail("Beak", Vector3.new(0, -0.18, 0.96), Vector3.new(0.54, 0.33, 0.42), Color3.fromRGB(245, 128, 12))
		detail("Comb", Vector3.new(0, 0.95, 0.76), Vector3.new(0.7, 0.54, 0.44), Color3.fromRGB(229, 45, 52))
	end
	if face then
		for _, part in ipairs(face) do
			part.Transparency = if show then 0 else 1
		end
	end
end

function QueueVisuals.updateQueue(skins: { [number]: string }, stickers: { [number]: string }?)
	for i, bag in ipairs(bags) do
		local skin = GameConfig.findSkin(skins[i] or GameConfig.DEFAULT_SKIN) or GameConfig.SKINS[1]
		local color = colors[(colorOffset + i - 1) % #colors + 1]
		if i > 1 and not skins[i] then
			color = color:Lerp(Color3.fromRGB(148, 163, 184), 0.52)
		end
		bag.Color = if skins[i] then skin.color else color
		bag.Material = skin.material
		for _, label in ipairs({ "BandLeft", "BandRight", "Handle" }) do
			local trim = bag:WaitForChild(label) :: BasePart
			trim.Color = skin.trim
			trim.Material = if skin.id == "cyber_neon" then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		local ticket = bag:FindFirstChild("Ticket")
		if ticket and ticket:IsA("BasePart") then
			local stickerId = if stickers then stickers[i] else nil
			local sticker = if stickerId then GameConfig.findSticker(stickerId) else nil
			ticket.Color = if sticker then sticker.color else Color3.fromRGB(254, 249, 195)
			ticket.Material = if sticker and sticker.id == "neon_paw" then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		chickenFace(bag, skin.id == "chicken_plush")
	end
end

function QueueVisuals.openJail()
	doorTime = 2
end

function QueueVisuals.beginInspection(round: number, speed: number)
	moveSpeed = speed
	flightTime = 0.62 / speed
	scan = 0
	exitTime = 0
	decision = nil
	airborne = false
	finished = false
	torso.Anchored = true
	walk(start, 0, 0, 0)
	colorOffset = round - 1
	moveBags(0, 0)
end

function QueueVisuals.verdict(result: "approve" | "detain")
	decision = result
end

function QueueVisuals.step(dt: number)
	if doorTime > 0 then
		doorTime = math.max(0, doorTime - dt)
		local lift = math.min(1, (2 - doorTime) / 0.4, doorTime / 0.4)
		wall.CFrame = if doorTime == 0 then closed else closed * CFrame.new(0, lift * 10.5, 0)
	end
	if finished then
		return
	end
	if scan < 1 then
		-- Kết thúc bước qua cổng trước cả khi có phán quyết sớm.
		scan = math.min(1, scan + dt * moveSpeed / (if decision then 1.25 else 4))
		local pos = start:Lerp(gate, scan)
		local height = 1.4 * math.clamp(4.1 - math.abs(pos.Z + 4), 0, 1)
		walk(pos + Vector3.new(0, height, 0), 0, scan * 13, math.min(1, (1 - scan) * 10))
		moveBags(scan, 0)
		return
	end
	if not decision then
		return
	end

	exitTime += dt
	local outgoing = math.min(1, exitTime * moveSpeed / 2)
	moveBags(1, outgoing)
	if decision == "approve" then
		local t = math.min(1, exitTime * moveSpeed / 3.1)
		local yaw = -math.atan2(boarding.X - gate.X, gate.Z - boarding.Z)
		walk(gate:Lerp(boarding, t), yaw * math.min(1, t * 8), 13 + (boarding - gate).Magnitude * t, math.min(1, (1 - t) * 10))
		finished = t == 1
	elseif not airborne then
		-- Vận tốc đầu để đến đúng tâm máng sau flightTime giây.
		torso.Anchored = false
		torso:SetNetworkOwner(nil)
		torso.AssemblyAngularVelocity = Vector3.zero
		local velocity = (chute - torso.Position) / flightTime + Vector3.new(0, Workspace.Gravity * flightTime / 2, 0)
		torso:ApplyImpulse((velocity - torso.AssemblyLinearVelocity) * torso.AssemblyMass)
		airborne = true
	elseif exitTime >= flightTime and not torso.Anchored then
		torso.Anchored = true
		walk(chute, math.pi / 2, 0, 0)
	end
	if decision == "detain" and outgoing == 1 and torso.Anchored then
		finished = true
	end
end

-- Chỉ dùng khi debug hoặc kiểm tra phụ thuộc head
function QueueVisuals.hasBubble(): boolean
	return head ~= nil and bubbleGui ~= nil
end

return QueueVisuals
