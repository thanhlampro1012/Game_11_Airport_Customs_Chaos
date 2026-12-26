--!strict
-- src/client/EffectsAndAudioController.luau
-- SFX tổng hợp & cờ giảm chuyển động cho Game 11: Airport Customs Chaos

local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local EffectsAndAudioController = {}
local sfxEnabled = true
local bgmVolume = 0.7
local sfxVolume = 1.0
local bgmGroup: SoundGroup? = nil
local sfxGroup: SoundGroup? = nil
local bgmSound: Sound? = nil
local clearAudio: () -> ()
local screen: BasePart? = nil
local glow: PointLight? = nil
local baseColor = Color3.new()
local baseTransparency = 0

local function ensureGroups(): (SoundGroup, SoundGroup)
	if not bgmGroup or bgmGroup.Parent == nil then
		local existing = SoundService:FindFirstChild("ACC_BGM")
		if existing and existing:IsA("SoundGroup") then
			bgmGroup = existing
		else
			local g = Instance.new("SoundGroup")
			g.Name = "ACC_BGM"
			g.Volume = bgmVolume
			g.Parent = SoundService
			bgmGroup = g
		end
	end
	if not sfxGroup or sfxGroup.Parent == nil then
		local existing = SoundService:FindFirstChild("ACC_SFX")
		if existing and existing:IsA("SoundGroup") then
			sfxGroup = existing
		else
			local g = Instance.new("SoundGroup")
			g.Name = "ACC_SFX"
			g.Volume = if sfxEnabled then sfxVolume else 0
			g.Parent = SoundService
			sfxGroup = g
		end
	end
	return bgmGroup :: SoundGroup, sfxGroup :: SoundGroup
end

local BGM_ASSET_ID = 0 -- Điền Audio Asset ID khi đã upload nhạc nền sân bay

function EffectsAndAudioController.startBgm()
	local bg, _sg = ensureGroups()
	bg.Volume = bgmVolume
	if BGM_ASSET_ID <= 0 then
		if bgmSound and bgmSound.IsPlaying then
			bgmSound:Stop()
		end
		return
	end
	if not bgmSound or bgmSound.Parent == nil then
		local s = Instance.new("Sound")
		s.Name = "ACC_AmbientBgm"
		s.SoundId = "rbxassetid://" .. tostring(BGM_ASSET_ID)
		s.Looped = true
		s.Volume = 0.16
		s.PlaybackSpeed = 1.0
		s.SoundGroup = bg
		s.Parent = SoundService
		bgmSound = s
	end
	local activeBgm = bgmSound
	if activeBgm and bgmVolume > 0 and not activeBgm.IsPlaying then
		pcall(function()
			activeBgm:Play()
		end)
	end
end

function EffectsAndAudioController.getBgmVolume(): number
	return bgmVolume
end

function EffectsAndAudioController.setBgmVolume(vol: number)
	bgmVolume = math.clamp(vol, 0, 1)
	local bg, _sg = ensureGroups()
	bg.Volume = bgmVolume
	local activeBgm = bgmSound
	if bgmVolume <= 0 then
		if activeBgm and activeBgm.IsPlaying then
			activeBgm:Pause()
		end
	elseif activeBgm and not activeBgm.IsPlaying then
		pcall(function()
			activeBgm:Play()
		end)
	end
end

function EffectsAndAudioController.getSfxVolume(): number
	return sfxVolume
end

function EffectsAndAudioController.setSfxVolume(vol: number)
	sfxVolume = math.clamp(vol, 0, 1)
	sfxEnabled = sfxVolume > 0
	local _bg, sg = ensureGroups()
	sg.Volume = if sfxEnabled then sfxVolume else 0
	if not sfxEnabled then
		clearAudio()
	end
end

function EffectsAndAudioController.resetXrayGlow()
	if glow then
		glow:Destroy()
		glow = nil
	end
	if screen and screen.Parent then
		screen.Color = baseColor
		screen.Transparency = baseTransparency
	end
	screen = nil
end

-- Chỉ thay đổi bản sao trên client. Tìm lại màn hình nếu map vừa được stream vào.
function EffectsAndAudioController.setXrayGlow(mapName: string, color: Color3, intensity: number)
	local map = Workspace:FindFirstChild(mapName)
	local part = if map then map:FindFirstChild("XrayGlowScreen") else nil
	if not part or not part:IsA("BasePart") then
		return
	end
	if part ~= screen then
		EffectsAndAudioController.resetXrayGlow()
		screen = part
		baseColor = part.Color
		baseTransparency = part.Transparency
		local light = Instance.new("PointLight")
		light.Name = "LocalXrayGlow"
		light.Range = 12
		light.Parent = part
		glow = light
	end
	part.Color = color:Lerp(Color3.new(1, 1, 1), 0.16 * intensity)
	part.Transparency = 0.66 - 0.34 * intensity
	if glow then
		glow.Color = color
		glow.Brightness = 0.55 + 2.25 * intensity
	end
end

-- Một bộ đếm dùng chung cho nốt chờ và âm đang phát. Tự ngắt khi hết nốt.
type Note = { asset: string, pitch: number, volume: number, remaining: number, sound: Sound? }
local notes: { Note } = {}
local audioStep: RBXScriptConnection? = nil
local PING = "rbxasset://sounds/electronicpingshort.wav"
local BASS = "rbxasset://sounds/bass.wav"
local SNAP = "rbxasset://sounds/snap.wav"
local BUTTON = "rbxasset://sounds/button.wav"

clearAudio = function()
	if audioStep then
		audioStep:Disconnect()
		audioStep = nil
	end
	for _, note in ipairs(notes) do
		if note.sound then
			note.sound:Destroy()
		end
	end
	table.clear(notes)
end

local function advanceAudio(dt: number)
	for i = #notes, 1, -1 do
		local note = notes[i]
		note.remaining -= dt
		local active = note.sound
		if active then
			if note.remaining <= 0 or (active.IsLoaded and not active.IsPlaying) then
				active:Destroy()
				table.remove(notes, i)
			end
		elseif note.remaining <= 0 then
			local _bg, sg = ensureGroups()
			local sound = Instance.new("Sound")
			sound.SoundId = note.asset
			sound.PlaybackSpeed = note.pitch
			-- SoundGroup (sg.Volume = sfxVolume) đã tự nhân âm lượng SFX, không nhân thêm lần 2 tránh sfxVolume^2
			sound.Volume = note.volume
			sound.SoundGroup = sg
			sound.Parent = SoundService
			note.sound = sound
			note.remaining = 1.5 -- Giới hạn cả khi asset không tải được.
			sound:Play()
		end
	end
	if #notes == 0 then
		clearAudio()
	end
end

local function tone(asset: string, pitch: number, volume: number, at: number)
	if not sfxEnabled then
		return
	end
	local note: Note = { asset = asset, pitch = pitch, volume = volume, remaining = at, sound = nil }
	table.insert(notes, note)
	if not audioStep then
		audioStep = RunService.Heartbeat:Connect(advanceAudio)
	end
end

function EffectsAndAudioController.setSfxEnabled(enabled: boolean)
	sfxEnabled = enabled
	local _bg, sg = ensureGroups()
	sg.Volume = if enabled then sfxVolume else 0
	if not enabled then
		clearAudio()
	end
end

function EffectsAndAudioController.isSfxEnabled(): boolean
	return sfxEnabled
end

function EffectsAndAudioController.playApproveStamp()
	tone(BASS, 1.18, 0.34, 0)
	tone(SNAP, 0.82, 0.32, 0.04)
	tone(PING, 1.62, 0.14, 0.1)
end

function EffectsAndAudioController.playDetainSiren()
	for i = 0, 3 do
		tone(PING, if i % 2 == 0 then 1.26 else 0.82, 0.24, i * 0.16)
	end
	tone(BASS, 0.68, 0.24, 0.02)
end

function EffectsAndAudioController.playPaChime()
	tone(PING, 1.18, 0.16, 0)
	tone(PING, 0.94, 0.15, 0.26)
end

function EffectsAndAudioController.playK9Bark()
	tone(BASS, 1.65, 0.26, 0)
	tone(SNAP, 1.4, 0.18, 0.06)
	tone(BASS, 1.5, 0.22, 0.18)
end

function EffectsAndAudioController.playContrabandPop()
	tone(SNAP, 1.85, 0.28, 0)
	tone(BUTTON, 1.55, 0.2, 0.05)
	tone(PING, 1.9, 0.18, 0.12)
end

function EffectsAndAudioController.playBagScan()
	tone(PING, 0.92, 0.12, 0)
	tone(PING, 1.38, 0.14, 0.09)
end

function EffectsAndAudioController.playTickClock()
	tone(SNAP, 1.95, 0.085, 0)
	tone(SNAP, 1.55, 0.075, 0.5)
end

function EffectsAndAudioController.playChickenCluck()
	tone(BUTTON, 1.7, 0.095, 0)
	tone(BUTTON, 1.32, 0.11, 0.085)
	tone(BUTTON, 1.92, 0.08, 0.24)
end

function EffectsAndAudioController.playCoinWin()
	tone(PING, 1.35, 0.16, 0.18)
	tone(PING, 1.7, 0.17, 0.26)
	tone(PING, 2, 0.18, 0.34)
end

function EffectsAndAudioController.playWrongBuzzer()
	tone(BASS, 0.72, 0.32, 0)
	tone(BASS, 0.5, 0.28, 0.17)
end

local reduced = GuiService.ReducedMotionEnabled
local endVerdict: (() -> ())? = nil

function EffectsAndAudioController.isMotionReduced(): boolean
	return reduced
end

function EffectsAndAudioController.setReduceMotion(enabled: boolean)
	reduced = enabled
	if enabled and endVerdict then
		endVerdict()
	end
end

local function findPart(map: Instance?, name: string): BasePart?
	local part = if map then map:FindFirstChild(name) else nil
	return if part and part:IsA("BasePart") then part else nil
end

local function sparksAt(chute: BasePart): ParticleEmitter
	local sparks = Instance.new("ParticleEmitter")
	sparks.Enabled = false
	sparks.Rate = 0
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 240, 145), Color3.fromRGB(255, 80, 30))
	sparks.LightEmission = 1
	sparks.Lifetime = NumberRange.new(0.22, 0.58)
	sparks.Speed = NumberRange.new(9, 18)
	sparks.Size = NumberSequence.new(0.48, 0)
	sparks.SpreadAngle = Vector2.new(55, 55)
	sparks.Acceleration = Vector3.new(0, -32, 0)
	sparks.Parent = chute
	sparks:Emit(26)
	return sparks
end

function EffectsAndAudioController.clearRound()
	clearAudio()
	if endVerdict then
		endVerdict()
	end
end

function EffectsAndAudioController.showVerdict(mapName: string, detained: boolean, stamp: Frame, scale: UIScale)
	if endVerdict then
		endVerdict()
	end
	local animate = not reduced
	local map = Workspace:FindFirstChild(mapName)
	local source = findPart(map, if detained then "SirenLight" else "BoardingGatePad")
	local flash: PointLight? = nil
	local rotor: Attachment? = nil
	if source then
		local light = Instance.new("PointLight")
		light.Color = if detained then Color3.fromRGB(255, 36, 42) else Color3.fromRGB(45, 255, 133)
		light.Range = if detained then 20 else 16
		light.Brightness = 3
		light.Parent = source
		flash = light
		if detained and animate then
			local mount = Instance.new("Attachment")
			mount.Parent = source
			local cone = Instance.new("SpotLight")
			cone.Color = light.Color
			cone.Angle = 52
			cone.Range = 34
			cone.Brightness = 5
			cone.Parent = mount
			rotor = mount
		end
	end

	local impact = detained and animate
	local wall = if impact then findPart(map, "JailGlassWall") else nil
	local originalWall = if wall then wall.CFrame else nil
	local chute = if impact then findPart(map, "DetainChute") else nil
	local sparks = if chute then sparksAt(chute) else nil
	local camera = Workspace.CurrentCamera
	local subject = if impact and camera then camera.CameraSubject else nil
	local human = if subject and subject:IsA("Humanoid") then subject else nil
	local originalOffset = if human then human.CameraOffset else Vector3.zero
	local lastWall = originalWall
	local lastOffset = originalOffset

	-- Nhường quyền điều khiển nếu server mở cửa hoặc camera đổi offset giữa hiệu ứng.
	local function releaseChangedTargets()
		if wall and (not wall.Parent or wall.CFrame ~= lastWall) then
			wall = nil
		end
		if human and (not human.Parent or human.CameraOffset ~= lastOffset) then
			human = nil
		end
	end

	local function restoreImpact()
		releaseChangedTargets()
		if wall and wall.Parent and originalWall then
			wall.CFrame = originalWall
		end
		if human and human.Parent then
			human.CameraOffset = originalOffset
		end
		wall = nil
		human = nil
	end

	local step: RBXScriptConnection? = nil
	local function finish()
		if step then
			step:Disconnect()
			step = nil
		end
		restoreImpact()
		if sparks then
			sparks:Destroy()
		end
		if rotor then
			rotor:Destroy() -- Dọn cả SpotLight con.
		end
		if flash then
			flash:Destroy()
		end
		stamp.Visible = false
		scale.Scale = 1
		endVerdict = nil
	end

	endVerdict = finish
	stamp.Visible = true
	stamp.Rotation = if animate then (if detained then 7 else -7) else 0
	scale.Scale = if animate then 1.42 else 1
	local elapsed = 0
	step = RunService.PreRender:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= 0.9 then
			finish()
			return
		end
		if not animate then
			return
		end
		scale.Scale = 1 + 0.42 * math.exp(-10 * elapsed) * math.cos(24 * elapsed)
		if flash then
			flash.Brightness = if detained then 3.2 + 2.4 * math.cos(4 * math.pi * elapsed) else 4 - 3 * elapsed
		end
		if rotor then
			rotor.CFrame = CFrame.Angles(0, elapsed * 9, 0) * CFrame.Angles(-0.55, 0, 0)
		end
		if elapsed < 0.34 then
			releaseChangedTargets()
			local fade = (1 - elapsed / 0.34) ^ 2
			if wall and originalWall then
				wall.CFrame = originalWall * CFrame.new(0.56 * math.sin(90 * elapsed) * fade, 0.22 * math.sin(69 * elapsed) * fade, 0)
				lastWall = wall.CFrame
			end
			if human then
				human.CameraOffset = originalOffset + Vector3.new(0.105 * math.sin(76 * elapsed), 0.075 * math.cos(97 * elapsed), 0) * fade
				lastOffset = human.CameraOffset
			end
		elseif wall or human then
			restoreImpact()
		end
	end)
end

return EffectsAndAudioController
