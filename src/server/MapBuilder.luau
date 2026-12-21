--!strict
-- src/server/MapBuilder.luau
-- Dựng nhà ga sân bay sáng đẹp: Hàng chờ, Cổng X-Ray Conveyor, Quầy Hải Quan, Máng Giam Giữ & Cổng Lên Máy Bay

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local MapBuilder = {}

-- Giữ các object tùy chỉnh nếu trùng tên nhưng khác class.
local function findManaged(parent: Instance, name: string, className: string): Instance?
	local child = parent:FindFirstChild(name)
	if child and child.ClassName ~= className then
		child.Name = name .. "_Preserved"
		return nil
	end
	return child
end

local function makePart(parent: Instance, name: string, size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material, collide: boolean?, transp: number?): Part
	local p = (findManaged(parent, name, "Part") :: Part?) or Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = CFrame.new(pos)
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = if collide == nil then true else collide
	p.Transparency = transp or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeBoard(parent: Folder, name: string, title: { titleEn: string, titleVi: string }, accent: Color3)
	local board = parent:FindFirstChild(name) :: Part
	local face = (findManaged(board, "Rankings", "SurfaceGui") :: SurfaceGui?) or Instance.new("SurfaceGui")
	face.Name = "Rankings"
	face.Face = Enum.NormalId.Back
	face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	face.PixelsPerStud = 64
	face.LightInfluence = 0
	face.Parent = board

	local header = (findManaged(face, "Title", "TextLabel") :: TextLabel?) or Instance.new("TextLabel")
	header.Name = "Title"
	header.Size = UDim2.fromScale(1, 0.16)
	header.BackgroundColor3 = accent
	header.Font = Enum.Font.GothamBold
	header.TextColor3 = Color3.fromRGB(9, 20, 39)
	header.TextScaled = true
	header.Text = title.titleEn .. "\n" .. title.titleVi
	header.Parent = face
end

function MapBuilder.ensureMapBuilt(): Folder
	local folder = (findManaged(Workspace, GameConfig.MAP_FOLDER_NAME, "Folder") :: Folder?) or Instance.new("Folder")
	folder.Name = GameConfig.MAP_FOLDER_NAME
	folder.Parent = Workspace

	-- Sàn nhà ga sáng & tường kính
	makePart(folder, "TerminalFloor", Vector3.new(84, 1, 64), Vector3.new(0, -0.5, 0), Color3.fromRGB(226, 232, 240), Enum.Material.Marble)
	makePart(folder, "BackWall", Vector3.new(84, 18, 2), Vector3.new(0, 9, -31), Color3.fromRGB(148, 163, 184), Enum.Material.Concrete)
	makePart(folder, "OfficerLeaderboardBoard", Vector3.new(20, 12, 0.8), Vector3.new(-16, 10.5, -29.6), Color3.fromRGB(9, 20, 39), Enum.Material.Metal)
	makePart(folder, "SmugglerLeaderboardBoard", Vector3.new(20, 12, 0.8), Vector3.new(16, 10.5, -29.6), Color3.fromRGB(9, 20, 39), Enum.Material.Metal)
	makePart(folder, "OfficerBoardPost", Vector3.new(2, 4.5, 0.8), Vector3.new(-16, 2.25, -29.6), Color3.fromRGB(51, 65, 85), Enum.Material.Metal)
	makePart(folder, "SmugglerBoardPost", Vector3.new(2, 4.5, 0.8), Vector3.new(16, 2.25, -29.6), Color3.fromRGB(51, 65, 85), Enum.Material.Metal)
	makeBoard(folder, "OfficerLeaderboardBoard", { titleEn = "TOP CUSTOMS OFFICERS", titleVi = "TOP HẢI QUAN XUẤT SẮC" }, Color3.fromRGB(103, 232, 249))
	makeBoard(folder, "SmugglerLeaderboardBoard", { titleEn = "SMUGGLING KINGS", titleVi = "VUA BUÔN LẬU" }, Color3.fromRGB(251, 191, 36))
	makePart(folder, "LeftWall", Vector3.new(2, 18, 64), Vector3.new(-41, 9, 0), Color3.fromRGB(186, 230, 253), Enum.Material.Glass, true, 0.45)
	makePart(folder, "RightWall", Vector3.new(2, 18, 64), Vector3.new(41, 9, 0), Color3.fromRGB(186, 230, 253), Enum.Material.Glass, true, 0.45)

	-- Băng chuyền soi X-Ray trung tâm
	makePart(folder, "XrayConveyor", Vector3.new(44, 1.4, 7), Vector3.new(0, 0.7, -4), Color3.fromRGB(30, 41, 59), Enum.Material.Asphalt)
	makePart(folder, "XrayArchLeft", Vector3.new(2, 10, 1.4), Vector3.new(-6, 5, -6.5), Color3.fromRGB(51, 65, 85), Enum.Material.Metal)
	makePart(folder, "XrayArchRight", Vector3.new(2, 10, 1.4), Vector3.new(6, 5, -6.5), Color3.fromRGB(51, 65, 85), Enum.Material.Metal)
	makePart(folder, "XrayArchTop", Vector3.new(15, 2.5, 8), Vector3.new(0, 10.5, -4), Color3.fromRGB(51, 65, 85), Enum.Material.Metal)
	makePart(folder, "XrayGlowScreen", Vector3.new(8.5, 6.5, 0.6), Vector3.new(0, 5.2, -4), Color3.fromRGB(56, 189, 248), Enum.Material.Neon, false, 0.55)

	-- Va-li 3D chạy trên băng chuyền
	makePart(folder, "SuitcaseProp", Vector3.new(3.4, 2.2, 1.8), Vector3.new(-5, 2.5, -4), Color3.fromRGB(245, 158, 11), Enum.Material.SmoothPlastic, false)
	makePart(folder, "QueueBag1", Vector3.new(3.4, 2.2, 1.8), Vector3.new(-10, 2.5, -4), Color3.fromRGB(14, 165, 233), Enum.Material.SmoothPlastic, false)
	makePart(folder, "QueueBag2", Vector3.new(3.4, 2.2, 1.8), Vector3.new(-15, 2.5, -4), Color3.fromRGB(225, 65, 110), Enum.Material.SmoothPlastic, false)
	makePart(folder, "QueueBag3", Vector3.new(3.4, 2.2, 1.8), Vector3.new(-20, 2.5, -4), Color3.fromRGB(20, 184, 166), Enum.Material.SmoothPlastic, false)

	for _, name in ipairs({ "SuitcaseProp", "QueueBag1", "QueueBag2", "QueueBag3" }) do
		local bag = folder:WaitForChild(name) :: Part
		makePart(bag, "BandLeft", Vector3.new(0.18, 2.24, 1.85), bag.Position + Vector3.new(-1.04, 0, 0), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)
		makePart(bag, "BandRight", Vector3.new(0.18, 2.24, 1.85), bag.Position + Vector3.new(1.04, 0, 0), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)
		makePart(bag, "Handle", Vector3.new(0.98, 0.14, 0.23), bag.Position + Vector3.new(0, 1.53, 0), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)
		makePart(bag, "PostLeft", Vector3.new(0.12, 0.44, 0.14), bag.Position + Vector3.new(-0.39, 1.32, 0), Color3.fromRGB(203, 213, 225), Enum.Material.SmoothPlastic, false)
		makePart(bag, "PostRight", Vector3.new(0.12, 0.44, 0.14), bag.Position + Vector3.new(0.39, 1.32, 0), Color3.fromRGB(203, 213, 225), Enum.Material.SmoothPlastic, false)
		makePart(bag, "Ticket", Vector3.new(0.46, 0.58, 0.06), bag.Position + Vector3.new(0.62, 0.5, 0.92), Color3.fromRGB(254, 249, 195), Enum.Material.SmoothPlastic, false)
	end

	local npc = (findManaged(folder, "PassengerNPC", "Model") :: Model?) or Instance.new("Model")
	npc.Name = "PassengerNPC"
	npc.Parent = folder
	makePart(npc, "Torso", Vector3.new(1.8, 1.9, 1), Vector3.new(2.8, 2.65, 3), Color3.fromRGB(14, 116, 144), Enum.Material.SmoothPlastic, false)
	makePart(npc, "Head", Vector3.new(1.42, 1.35, 1.24), Vector3.new(2.8, 4.275, 3), Color3.fromRGB(241, 183, 129), Enum.Material.SmoothPlastic, false)
	makePart(npc, "Cap", Vector3.new(1.58, 0.42, 1.46), Vector3.new(2.8, 4.97, 3), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)
	makePart(npc, "Visor", Vector3.new(1.62, 0.13, 0.6), Vector3.new(2.8, 4.78, 2.15), Color3.fromRGB(251, 146, 60), Enum.Material.SmoothPlastic, false)
	makePart(npc, "LeftEye", Vector3.new(0.15, 0.19, 0.08), Vector3.new(2.52, 4.31, 2.37), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)
	makePart(npc, "RightEye", Vector3.new(0.15, 0.19, 0.08), Vector3.new(3.08, 4.31, 2.37), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)
	makePart(npc, "Smile", Vector3.new(0.38, 0.08, 0.08), Vector3.new(2.8, 3.98, 2.37), Color3.fromRGB(120, 53, 15), Enum.Material.SmoothPlastic, false)
	makePart(npc, "Backpack", Vector3.new(1.48, 1.6, 0.52), Vector3.new(2.8, 2.72, 3.73), Color3.fromRGB(249, 115, 22), Enum.Material.SmoothPlastic, false)
	makePart(npc, "LeftArm", Vector3.new(0.52, 1.75, 0.75), Vector3.new(1.6, 2.68, 3), Color3.fromRGB(241, 183, 129), Enum.Material.SmoothPlastic, false)
	makePart(npc, "RightArm", Vector3.new(0.52, 1.75, 0.75), Vector3.new(4, 2.68, 3), Color3.fromRGB(241, 183, 129), Enum.Material.SmoothPlastic, false)
	makePart(npc, "LeftLeg", Vector3.new(0.77, 1.7, 0.85), Vector3.new(2.34, 0.85, 3), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)
	makePart(npc, "RightLeg", Vector3.new(0.77, 1.7, 0.85), Vector3.new(3.26, 0.85, 3), Color3.fromRGB(30, 41, 59), Enum.Material.SmoothPlastic, false)

	-- Quầy Hải Quan & đèn còi báo động
	makePart(folder, "OfficerDesk", Vector3.new(14, 3.5, 4), Vector3.new(0, 1.75, 10), Color3.fromRGB(30, 58, 138), Enum.Material.SmoothPlastic)
	makePart(folder, "SirenLight", Vector3.new(2, 1.4, 2), Vector3.new(0, 12.2, -4), Color3.fromRGB(239, 68, 68), Enum.Material.Neon, false, 0.5)

	-- Máng giam giữ bên trái (JailZone) & Cổng lên máy bay bên phải (BoardingGate)
	makePart(folder, "DetainChute", Vector3.new(14, 0.6, 8), Vector3.new(-28, 0.3, -12), Color3.fromRGB(220, 38, 38), Enum.Material.Neon, false, 0.35)
	makePart(folder, "JailGlassWall", Vector3.new(14, 10, 0.8), Vector3.new(-28, 5, -18), Color3.fromRGB(248, 113, 113), Enum.Material.Glass, true, 0.55)
	makePart(folder, "BoardingGatePad", Vector3.new(14, 0.6, 8), Vector3.new(28, 0.3, -12), Color3.fromRGB(34, 197, 94), Enum.Material.Neon, false, 0.35)
	makePart(folder, "BoardingArch", Vector3.new(14, 2.5, 2), Vector3.new(28, 10, -18), Color3.fromRGB(22, 163, 74), Enum.Material.Metal)

	-- Hàng chờ hành khách
	local spawn = (findManaged(folder, "TerminalSpawn", "SpawnLocation") :: SpawnLocation?) or Instance.new("SpawnLocation")
	spawn.Name = "TerminalSpawn"
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, 0.5, 22)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.CanCollide = true
	spawn.Transparency = 0
	spawn.Enabled = true
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(14, 165, 233)
	spawn.Parent = folder

	Lighting.ClockTime = 13.5
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(160, 175, 195)
	Lighting.OutdoorAmbient = Color3.fromRGB(190, 205, 225)
	return folder
end

return MapBuilder
