--!strict
-- src/client/HudController.luau
-- Giao diện PC & Mobile (<=392px), chống mất click khi StateSync, có Help Modal & Shop song ngữ đầy đủ

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DestinationConfig = require(Shared:WaitForChild("DestinationConfig"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local GameTypes = require(Shared:WaitForChild("GameTypes"))
local Localization = require(Shared:WaitForChild("Localization"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))

local EffectsAndAudioController = require(script.Parent:WaitForChild("EffectsAndAudioController"))
local XrayVisualizer = require(script.Parent:WaitForChild("XrayVisualizer"))
local WorldSpectacleController = require(script.Parent:WaitForChild("WorldSpectacleController"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))
local WaypointController = require(script.Parent:WaitForChild("WaypointController"))

type StatePayload = GameTypes.StatePayload
type Lang = Localization.Lang

export type ClientRemotes = {
	submitBag: RemoteEvent,
	interrogate: RemoteEvent,
	specialAction: RemoteEvent,
	officerDecision: RemoteEvent,
	switchRole: RemoteEvent,
	onboardingAction: RemoteEvent,
	shopAction: RemoteEvent,
	monetizeRequest: RemoteEvent,
	setLanguage: RemoteEvent,
	stateSync: RemoteEvent,
	toastNotify: RemoteEvent,
}

local HudController = {}

local function addCorner(p: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = p
end

local function addStroke(p: GuiObject, col: Color3, thick: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = thick
	s.Parent = p
	return s
end

local function addTextLimit(obj: GuiObject, minSz: number, maxSz: number)
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = minSz
	tc.MaxTextSize = maxSz
	tc.Parent = obj
end

local function mkBtn(parent: Instance, name: string, txt: string, size: UDim2, pos: UDim2, bg: Color3, primary: boolean?): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = bg
	b.TextColor3 = Color3.fromRGB(248, 250, 252)
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.Text = txt
	b.Parent = parent
	addCorner(b, 8)
	addTextLimit(b, if primary then 13 else 10, if primary then 17 else 14)
	return b
end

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

local function createInterrogation(gui: ScreenGui, deck: Frame, remote: RemoteEvent, menuOpen: () -> boolean)
	local questions = GameConfig.INTERROGATION.QUESTIONS
	local round = 0
	local submittedRound = 0
	local bar = Instance.new("Frame")
	bar.Name = "InterrogationBanner"
	bar.Size = UDim2.new(1, -16, 0, 44)
	bar.Position = UDim2.new(0, 8, 0, -48)
	bar.BackgroundColor3 = Color3.fromRGB(12, 26, 45)
	bar.Visible = false
	bar.Parent = deck
	addCorner(bar, 9)

	local function label(parent: Frame, name: string, size: UDim2, pos: UDim2): TextLabel
		local text = Instance.new("TextLabel")
		text.Name = name
		text.Size = size
		text.Position = pos
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBold
		text.TextColor3 = Color3.fromRGB(241, 245, 249)
		text.TextScaled = true
		text.TextWrapped = true
		text.Text = ""
		text.Parent = parent
		addTextLimit(text, 9, 14)
		return text
	end

	local moodText = label(bar, "TravelerMood", UDim2.new(0.26, -6, 1, -6), UDim2.fromOffset(3, 3))
	local dialogue = label(bar, "Exchange", UDim2.new(0.74, -8, 1, -4), UDim2.new(0.26, 4, 0, 2))
	local popup = Instance.new("Frame")
	popup.Name = "ReplyPopup"
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Position = UDim2.fromScale(0.5, 0.5)
	popup.Size = UDim2.new(0.92, 0, 0, 142)
	popup.BackgroundColor3 = Color3.fromRGB(9, 20, 39)
	popup.Active = true
	popup.Visible = false
	popup.ZIndex = 10
	popup.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(460, 142)
	limit.Parent = popup
	addCorner(popup, 12)
	addStroke(popup, Color3.fromRGB(56, 189, 248), 2)
	local countdown = label(popup, "ReplyTime", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(10, 8))
	countdown.TextColor3 = Color3.fromRGB(253, 224, 71)
	local prompt = label(popup, "Question", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 32))
	countdown.ZIndex = popup.ZIndex + 1
	prompt.ZIndex = popup.ZIndex + 1
	local asks: { TextButton } = {}
	local askIndices: { number } = { 1, 2 }
	local replies: { TextButton } = {}
	for i = 1, 2 do
		local ask = mkBtn(bar, "Ask" .. i, "", UDim2.new(0.37, -5, 0, 38), UDim2.new(0.26 + (i - 1) * 0.37, 0, 0, 3), Color3.fromRGB(30, 64, 125))
		ask.TextWrapped = true
		ask.MouseButton1Click:Connect(function()
			if bar.Visible and ask.Visible and not menuOpen() then
				remote:FireServer("ask", askIndices[i], round)
			end
		end)
		asks[i] = ask
		local answer = mkBtn(popup, "Reply" .. i, "", UDim2.new(0.5, -14, 0, 58), UDim2.new((i - 1) * 0.5, if i == 1 then 10 else 4, 0, 72), Color3.fromRGB(30, 64, 175))
		answer.TextWrapped = true
		answer.ZIndex = popup.ZIndex + 1
		answer.MouseButton1Click:Connect(function()
			if popup.Visible and submittedRound ~= round then
				submittedRound = round
				popup.Visible = false
				remote:FireServer("answer", i, round)
			end
		end)
		replies[i] = answer
	end

	return function(st: StatePayload, lang: Lang)
		round = st.roundNumber
		local qOffset = ((round - 1) % 2) * 2
		askIndices[1] = math.min(#questions, qOffset + 1)
		askIndices[2] = math.min(#questions, qOffset + 2)
		local exchange = st.interrogation
		local officer = st.playerData.role == "OFFICER"
		local inspecting = st.phase == "INSPECTION"
		local canAsk = officer and inspecting and not exchange
		local ownsBag = not officer and st.activeCase.selectedIds ~= nil
		local answered = exchange ~= nil and exchange.replyKey ~= nil
		bar.Visible = (officer and (inspecting or answered)) or (ownsBag and answered)
		popup.Visible = ownsBag and inspecting and exchange ~= nil and not answered and exchange.secondsLeft > 0 and submittedRound ~= round
		local mood = if exchange then exchange.mood else "CALM"
		if mood == "SWEATING" then
			moodText.Text = "💦 " .. Localization.t(lang, "mood_sweating")
			moodText.TextColor3 = Color3.fromRGB(253, 151, 133)
		elseif mood == "NERVOUS" then
			moodText.Text = "💧 " .. Localization.t(lang, "mood_nervous")
			moodText.TextColor3 = Color3.fromRGB(253, 211, 97)
		else
			moodText.Text = Localization.t(lang, "mood_calm")
			moodText.TextColor3 = Color3.fromRGB(94, 234, 175)
		end
		for i, ask in ipairs(asks) do
			ask.Visible = canAsk
			ask.Text = Localization.t(lang, questions[askIndices[i]].prompt)
		end
		dialogue.Visible = exchange ~= nil
		if not exchange then
			return
		end
		local question = questions[exchange.question] or questions[1]
		local line = Localization.t(lang, question.prompt)
		local reply = exchange.replyKey
		local response = if reply then Localization.t(lang, reply) else string.format(Localization.t(lang, "interrogate_wait"), exchange.secondsLeft)
		if exchange.contradiction then
			response ..= "  " .. Localization.t(lang, "interrogate_contradiction")
		end
		dialogue.Text = line .. "\n" .. response
		if popup.Visible then
			prompt.Text = line
			countdown.Text = string.format(Localization.t(lang, "interrogate_reply"), exchange.secondsLeft)
			for i, button in ipairs(replies) do
				button.Text = Localization.t(lang, question.replies[i])
			end
		end
	end, popup, bar
end

local function mkSuitcaseViewport(parent: Instance, spec: GameConfig.Skin): (ViewportFrame, Model)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Preview3D_" .. spec.id
	vp.Size = UDim2.fromOffset(52, 42)
	vp.Position = UDim2.fromOffset(2, 5)
	vp.BackgroundColor3 = Color3.fromRGB(9, 15, 28)
	vp.Ambient = Color3.fromRGB(220, 224, 238)
	vp.LightColor = Color3.fromRGB(255, 255, 255)
	vp.LightDirection = Vector3.new(-1, -1, -1)
	vp.BorderSizePixel = 0
	vp.Parent = parent
	addCorner(vp, 7)
	addStroke(vp, spec.trim, 1.3)

	local wm = Instance.new("WorldModel")
	wm.Parent = vp
	local model = Instance.new("Model")
	model.Name = "SuitcasePreview"

	local function addPart(name: string, size: Vector3, col: Color3, mat: Enum.Material, offset: CFrame): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = col
		p.Material = mat
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = offset
		p.Parent = model
		return p
	end

	local body = addPart("Body", Vector3.new(1.5, 1.05, 0.62), spec.color, spec.material, CFrame.new(0, -0.05, 0))
	addPart("StrapL", Vector3.new(0.16, 1.09, 0.66), spec.trim, Enum.Material.Metal, CFrame.new(-0.42, -0.05, 0))
	addPart("StrapR", Vector3.new(0.16, 1.09, 0.66), spec.trim, Enum.Material.Metal, CFrame.new(0.42, -0.05, 0))
	addPart("Handle", Vector3.new(0.56, 0.16, 0.18), spec.trim, Enum.Material.Metal, CFrame.new(0, 0.56, 0))
	addPart("Clasp", Vector3.new(0.24, 0.16, 0.08), Color3.fromRGB(250, 204, 21), Enum.Material.Metal, CFrame.new(0, 0.24, 0.34))
	model.PrimaryPart = body
	model.Parent = wm

	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(1.65, 0.85, 2.05), Vector3.new(0, 0.02, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam
	return vp, model
end

local function shopTabs(shop: Frame, store: ScrollingFrame, footer: { GuiObject }, remote: RemoteEvent)
	local pages = { store }
	local tabs: { TextButton } = {}
	local keys = { "tab_store", "tab_skins", "tab_achievements" }
	local function selectPage(index: number)
		for i, page in ipairs(pages) do
			page.Visible = i == index
			tabs[i].BackgroundColor3 = if i == index then Color3.fromRGB(14, 102, 126) else Color3.fromRGB(51, 65, 85)
		end
		for _, control in ipairs(footer) do
			control.Visible = index == 1
		end
	end
	for i, key in ipairs(keys) do
		local tab = mkBtn(shop, key, "", UDim2.new(1 / 3, -10, 0, 40), UDim2.new((i - 1) / 3, 5, 0, 46), Color3.fromRGB(51, 65, 85))
		tab.TextWrapped = true
		tab.MouseButton1Click:Connect(function()
			selectPage(i)
		end)
		table.insert(tabs, tab)
		if i > 1 then
			local page = Instance.new("ScrollingFrame")
			page.Name = key .. "_list"
			page.Position = store.Position
			page.Size = UDim2.new(1, -24, 1, -104)
			page.CanvasSize = UDim2.new()
			page.AutomaticCanvasSize = Enum.AutomaticSize.Y
			page.ScrollingDirection = Enum.ScrollingDirection.Y
			page.BackgroundTransparency = 1
			page.BorderSizePixel = 0
			page.ScrollBarThickness = 5
			page.Parent = shop
			local layout = Instance.new("UIListLayout")
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 7)
			layout.Parent = page
			table.insert(pages, page)
		end
	end
	selectPage(1)

	local skins: { TextButton } = {}
	local stamps: { TextButton } = {}
	local stickers: { TextButton } = {}
	local badges: { TextLabel } = {}
	local passButtons: { TextButton } = {}
	local passXpLabel = Instance.new("TextLabel")
	passXpLabel.Name = "PassXpLine"
	passXpLabel.LayoutOrder = 100
	passXpLabel.Size = UDim2.new(1, -10, 0, 28)
	passXpLabel.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	passXpLabel.TextColor3 = Color3.fromRGB(250, 204, 21)
	passXpLabel.Font = Enum.Font.GothamBold
	passXpLabel.TextScaled = true
	passXpLabel.Text = ""
	passXpLabel.Parent = pages[3]
	addTextLimit(passXpLabel, 10, 14)
	addCorner(passXpLabel, 6)

	local function makeSectionHeader(parent: ScrollingFrame, order: number): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.LayoutOrder = order
		lbl.Size = UDim2.new(1, -10, 0, 24)
		lbl.BackgroundColor3 = Color3.fromRGB(14, 102, 126)
		lbl.TextColor3 = Color3.fromRGB(248, 250, 252)
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextScaled = true
		lbl.Text = ""
		lbl.Parent = parent
		addTextLimit(lbl, 9, 13)
		addCorner(lbl, 6)
		return lbl
	end

	local hdrSkins = makeSectionHeader(pages[2], 0)
	local skinPreviewModels: { Model } = {}
	for i, spec in ipairs(GameConfig.SKINS) do
		local row = Instance.new("Frame")
		row.Name = "SkinRow_" .. spec.id
		row.Size = UDim2.new(1, -10, 0, 52)
		row.BackgroundTransparency = 1
		row.LayoutOrder = i
		row.Parent = pages[2]
		local _vp, sModel = mkSuitcaseViewport(row, spec)
		table.insert(skinPreviewModels, sModel)
		local button = mkBtn(row, "Skin_" .. spec.id, "", UDim2.new(1, -60, 0, 48), UDim2.fromOffset(58, 2), Color3.fromRGB(30, 41, 59))
		button.TextWrapped = true
		button.MouseButton1Click:Connect(function()
			if shop.Visible and pages[2].Visible then
				remote:FireServer("skin", spec.id)
			end
		end)
		skins[i] = button
	end
	local hdrStamps = makeSectionHeader(pages[2], 20)
	for i, spec in ipairs(GameConfig.STAMPS) do
		local button = mkBtn(pages[2], "Stamp_" .. spec.id, "", UDim2.new(1, -10, 0, 42), UDim2.new(), Color3.fromRGB(30, 41, 59))
		button.TextWrapped = true
		button.LayoutOrder = 20 + i
		local sample = Instance.new("Frame")
		sample.Size = UDim2.new(0, 8, 1, -12)
		sample.Position = UDim2.fromOffset(5, 6)
		sample.BackgroundColor3 = spec.detainColor
		sample.Parent = button
		addCorner(sample, 4)
		button.MouseButton1Click:Connect(function()
			if shop.Visible and pages[2].Visible then
				remote:FireServer("stamp", spec.id)
			end
		end)
		stamps[i] = button
	end
	local hdrStickers = makeSectionHeader(pages[2], 40)
	for i, spec in ipairs(GameConfig.STICKERS) do
		local button = mkBtn(pages[2], "Sticker_" .. spec.id, "", UDim2.new(1, -10, 0, 42), UDim2.new(), Color3.fromRGB(30, 41, 59))
		button.TextWrapped = true
		button.LayoutOrder = 40 + i
		local sample = Instance.new("Frame")
		sample.Size = UDim2.new(0, 8, 1, -12)
		sample.Position = UDim2.fromOffset(5, 6)
		sample.BackgroundColor3 = spec.color
		sample.Parent = button
		addCorner(sample, 4)
		button.MouseButton1Click:Connect(function()
			if shop.Visible and pages[2].Visible then
				remote:FireServer("sticker", spec.id)
			end
		end)
		stickers[i] = button
	end

	local hdrBadges = makeSectionHeader(pages[3], 0)
	for i, spec in ipairs(GameConfig.ACHIEVEMENTS) do
		local label = Instance.new("TextLabel")
		label.Name = "Achievement_" .. spec.id
		label.LayoutOrder = i
		label.Size = UDim2.new(1, -10, 0, 44)
		label.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		label.TextWrapped = true
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.Parent = pages[3]
		addTextLimit(label, 10, 13)
		addCorner(label, 8)
		badges[i] = label
	end
	local hdrPass = makeSectionHeader(pages[3], 99)
	for i, spec in ipairs(GameConfig.SEASON_PASS) do
		local tierIdx = spec.tier
		local btn = mkBtn(pages[3], "PassTier_" .. tierIdx, "", UDim2.new(1, -10, 0, 40), UDim2.new(), Color3.fromRGB(30, 41, 59))
		btn.LayoutOrder = 100 + i
		btn.TextWrapped = true
		btn.MouseButton1Click:Connect(function()
			if shop.Visible and pages[3].Visible then
				remote:FireServer("pass_claim", tierIdx)
			end
		end)
		passButtons[i] = btn
	end

	return function(lang: Lang, data: GameTypes.PlayerSnapshot?)
		for i, key in ipairs(keys) do
			tabs[i].Text = Localization.t(lang, key)
		end
		hdrSkins.Text = Localization.t(lang, "style_skins")
		hdrStamps.Text = Localization.t(lang, "style_stamps")
		hdrStickers.Text = Localization.t(lang, "style_stickers")
		hdrBadges.Text = Localization.t(lang, "goal_badges")
		hdrPass.Text = Localization.t(lang, "goal_pass")
		if not data then
			return
		end
		for i, spec in ipairs(GameConfig.SKINS) do
			local equipped = data.equippedSkin == spec.id
			local owned = data.ownedSkins[spec.id]
			local name = if lang == "vi" then spec.nameVi else spec.nameEn
			local action = if equipped then Localization.t(lang, "skin_active")
				elseif owned then Localization.t(lang, "skin_equip")
				else string.format(Localization.t(lang, "skin_price"), spec.price)
			skins[i].Text = name .. "\n" .. action
			skins[i].BackgroundColor3 = if equipped then Color3.fromRGB(21, 115, 65) else Color3.fromRGB(30, 41, 59)
		end
		for i, spec in ipairs(GameConfig.STAMPS) do
			local equipped = data.equippedStamp == spec.id
			local owned = data.ownedStamps[spec.id]
			local name = if lang == "vi" then spec.nameVi else spec.nameEn
			local action = if equipped then Localization.t(lang, "skin_active")
				elseif owned then Localization.t(lang, "skin_equip")
				else string.format(Localization.t(lang, "skin_price"), spec.price)
			stamps[i].Text = name .. " · " .. action
			stamps[i].BackgroundColor3 = if equipped then Color3.fromRGB(21, 115, 65) else Color3.fromRGB(30, 41, 59)
		end
		for i, spec in ipairs(GameConfig.STICKERS) do
			local equipped = data.equippedSticker == spec.id
			local owned = data.ownedStickers[spec.id]
			local name = if lang == "vi" then spec.nameVi else spec.nameEn
			local action = if equipped then Localization.t(lang, "skin_active")
				elseif owned then Localization.t(lang, "skin_equip")
				else string.format(Localization.t(lang, "skin_price"), spec.price)
			stickers[i].Text = spec.mark .. " " .. name .. " · " .. action
			stickers[i].BackgroundColor3 = if equipped then Color3.fromRGB(21, 115, 65) else Color3.fromRGB(30, 41, 59)
		end
		local progress: { [string]: number } = {
			sharp_eye = data.correctCalls, master_thief = data.smuggleWins,
			winning_five = data.winStreak, terminal_tycoon = data.coins,
		}
		for i, spec in ipairs(GameConfig.ACHIEVEMENTS) do
			local name = if lang == "vi" then spec.nameVi else spec.nameEn
			local done = data.achievements[spec.id]
			if not done and spec.id == "foil_expert" then
				name ..= "\n" .. Localization.t(lang, "foil_goal")
			end
			badges[i].TextColor3 = if done then Color3.fromRGB(253, 224, 71) else Color3.fromRGB(241, 245, 249)
			badges[i].Text = if done then string.format(Localization.t(lang, "achievement_done"), name)
				else string.format(Localization.t(lang, "achievement_goal"), name, progress[spec.id] or 0, spec.goal, spec.reward)
		end
		passXpLabel.Text = string.format(Localization.t(lang, "pass_xp_line"), data.seasonXp)
		for i, spec in ipairs(GameConfig.SEASON_PASS) do
			local claimed = data.seasonClaimed[spec.tier] == true
			local ready = not claimed and data.seasonXp >= spec.xp
			local total = spec.rewardCoins + (if data.vipPass then spec.vipExtraCoins else 0)
			if claimed then
				passButtons[i].Text = string.format(Localization.t(lang, "pass_tier_claimed"), spec.tier)
				passButtons[i].BackgroundColor3 = Color3.fromRGB(21, 115, 65)
			elseif ready then
				passButtons[i].Text = string.format(Localization.t(lang, "pass_tier_claim"), spec.tier, total)
				passButtons[i].BackgroundColor3 = Color3.fromRGB(146, 64, 14)
			else
				passButtons[i].Text = string.format(Localization.t(lang, "pass_tier_label"), spec.tier, spec.xp, total)
				passButtons[i].BackgroundColor3 = Color3.fromRGB(30, 41, 59)
			end
		end
	end, skinPreviewModels, pages[2]
end

function HudController.init(remotes: ClientRemotes)
	local plr = Players.LocalPlayer
	local lang: Lang = Localization.detectLang(plr.LocaleId)
	remotes.setLanguage:FireServer(lang)

	local gui = Instance.new("ScreenGui")
	gui.Name = "AirportCustomsHUD"
	gui.ResetOnSpawn = false
	gui.Parent = plr:WaitForChild("PlayerGui")

	local top = Instance.new("Frame")
	top.Name = "TopBar"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	top.BackgroundTransparency = 0.08
	top.Parent = gui
	addCorner(top, 12)
	addStroke(top, Color3.fromRGB(56, 189, 248), 1.5)
	local topMax = Instance.new("UISizeConstraint")
	topMax.MaxSize = Vector2.new(780, 148)
	topMax.Parent = top

	local lblStatus = Instance.new("TextLabel")
	lblStatus.BackgroundTransparency = 1
	lblStatus.TextColor3 = Color3.fromRGB(125, 211, 252)
	lblStatus.Font = Enum.Font.GothamBold
	lblStatus.TextScaled = true
	lblStatus.TextWrapped = true
	lblStatus.TextXAlignment = Enum.TextXAlignment.Left
	lblStatus.Text = Localization.t(lang, "phase_inspect")
	lblStatus.Parent = top
	addTextLimit(lblStatus, 10, 14)

	local lblCoins = Instance.new("TextLabel")
	lblCoins.BackgroundTransparency = 1
	lblCoins.TextColor3 = Color3.fromRGB(250, 204, 21)
	lblCoins.Font = Enum.Font.GothamBold
	lblCoins.TextScaled = true
	lblCoins.TextWrapped = true
	lblCoins.Text = ""
	lblCoins.Parent = top
	addTextLimit(lblCoins, 10, 13)

	local btnSwap = mkBtn(top, "SwapBtn", Localization.t(lang, "btn_swap_role"), UDim2.new(), UDim2.new(), Color3.fromRGB(67, 56, 202))
	local btnLang = mkBtn(top, "LangBtn", string.upper(lang), UDim2.new(), UDim2.new(), Color3.fromRGB(51, 65, 85))
	local btnSfx = mkBtn(top, "SfxBtn", Localization.t(lang, "btn_sfx_on"), UDim2.new(), UDim2.new(), Color3.fromRGB(51, 65, 85))
	local btnHelp = mkBtn(top, "HelpBtn", Localization.t(lang, "btn_settings"), UDim2.new(), UDim2.new(), Color3.fromRGB(71, 85, 105))
	local btnShop = mkBtn(top, "ShopBtn", Localization.t(lang, "btn_shop"), UDim2.new(), UDim2.new(), Color3.fromRGB(146, 64, 14))

	local toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Size = UDim2.new(0.92, 0, 0, 30)
	toast.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
	toast.TextColor3 = Color3.fromRGB(254, 240, 138)
	toast.Font = Enum.Font.GothamMedium
	toast.TextScaled = true
	toast.TextWrapped = true
	toast.Visible = false
	toast.Parent = gui
	addCorner(toast, 8)
	addTextLimit(toast, 9, 13)
	local tmax = Instance.new("UISizeConstraint")
	tmax.MaxSize = Vector2.new(520, 34)
	tmax.Parent = toast

	local notices: { string } = {}
	local eventBadge = Instance.new("TextLabel")
	eventBadge.Name = "FlightEventBadge"
	eventBadge.AnchorPoint = Vector2.new(0.5, 0)
	eventBadge.Size = UDim2.new(0.95, 0, 0, 32)
	eventBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	eventBadge.Font = Enum.Font.GothamBlack
	eventBadge.TextScaled = true
	eventBadge.TextWrapped = true
	eventBadge.Text = ""
	eventBadge.Visible = false
	eventBadge.Parent = gui
	addCorner(eventBadge, 8)
	addTextLimit(eventBadge, 9, 15)
	local eventMax = Instance.new("UISizeConstraint")
	eventMax.MaxSize = Vector2.new(580, 32)
	eventMax.Parent = eventBadge

	local function positionNotices()
		local y = top.Size.Y.Offset + 14
		eventBadge.Position = UDim2.new(top.Position.X.Scale, 0, 0, y)
		toast.Position = UDim2.new(top.Position.X.Scale, 0, 0, y + (if eventBadge.Visible then 38 else 0))
	end

	local function showEvent(event: GameTypes.FlightEvent?)
		eventBadge.Visible = event ~= nil
		positionNotices()
		if event == "STRICT_ORGANIC_BAN" then
			eventBadge.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
			eventBadge.Text = Localization.t(lang, "flight_organic")
		elseif event == "DOUBLE_BOUNTY" then
			eventBadge.BackgroundColor3 = Color3.fromRGB(146, 64, 14)
			eventBadge.Text = Localization.t(lang, "flight_bounty")
		elseif event == "RUSH_HOUR" then
			eventBadge.BackgroundColor3 = Color3.fromRGB(109, 40, 217)
			eventBadge.Text = Localization.t(lang, "flight_rush")
		end
	end

	local function nextToast()
		local msg = table.remove(notices, 1)
		toast.Visible = msg ~= nil
		if msg and gui.Parent then
			toast.Text = msg
			task.delay(if #notices >= 1 then 1.5 else 2.2, nextToast)
		end
	end
	local function showToast(msg: string)
		if #notices < 4 then
			table.insert(notices, msg)
		end
		if not toast.Visible then
			nextToast()
		end
	end

	local deck = Instance.new("Frame")
	deck.AnchorPoint = Vector2.new(0.5, 1)
	deck.Name = "ActionDeck"
	deck.BackgroundColor3 = Color3.fromRGB(9, 15, 28)
	deck.BackgroundTransparency = 0.08
	deck.Parent = gui
	addCorner(deck, 14)
	addStroke(deck, Color3.fromRGB(56, 189, 248), 1.8)
	local dmax = Instance.new("UISizeConstraint")
	dmax.MaxSize = Vector2.new(760, 272)
	dmax.Parent = deck

	local queueLabel = Instance.new("TextLabel")
	queueLabel.Size = UDim2.new(1, -16, 0, 20)
	queueLabel.Position = UDim2.new(0, 8, 0, -24)
	queueLabel.BackgroundColor3 = Color3.fromRGB(9, 15, 28)
	queueLabel.TextColor3 = Color3.fromRGB(125, 211, 252)
	queueLabel.Font = Enum.Font.GothamBold
	queueLabel.TextScaled = true
	queueLabel.Text = ""
	queueLabel.Parent = deck
	addCorner(queueLabel, 7)
	addTextLimit(queueLabel, 9, 13)
	local shop = Instance.new("Frame")
	local helpModal = Instance.new("Frame")
	local settingsModal = Instance.new("Frame")
	local titleCard = Instance.new("Frame")
	local function menuOpen(): boolean
		return shop.Visible or helpModal.Visible or settingsModal.Visible
	end
	local updateInterrogation, replyPopup, questionBar = createInterrogation(gui, deck, remotes.interrogate, menuOpen)
	local function gameplayBlocked(): boolean
		return menuOpen() or replyPopup.Visible
	end

	local banner = Instance.new("TextLabel")
	banner.Size = UDim2.new(1, -20, 0, 22)
	banner.Position = UDim2.new(0, 10, 0, 6)
	banner.BackgroundTransparency = 1
	banner.TextColor3 = Color3.fromRGB(226, 232, 240)
	banner.Font = Enum.Font.GothamBold
	banner.TextScaled = true
	banner.TextWrapped = true
	banner.TextXAlignment = Enum.TextXAlignment.Left
	banner.Text = ""
	banner.Parent = deck
	addTextLimit(banner, 9, 13)

	local xrayRow = Instance.new("Frame")
	xrayRow.Size = UDim2.new(1, -16, 0, 68)
	xrayRow.Position = UDim2.new(0, 8, 0, 32)
	xrayRow.BackgroundColor3 = Color3.fromRGB(3, 18, 32)
	xrayRow.Parent = deck
	addCorner(xrayRow, 10)
	addStroke(xrayRow, Color3.fromRGB(14, 165, 233), 1)
	local xl = Instance.new("UIListLayout")
	xl.FillDirection = Enum.FillDirection.Horizontal
	xl.Padding = UDim.new(0, 6)
	xl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	xl.VerticalAlignment = Enum.VerticalAlignment.Center
	xl.Parent = xrayRow

	local packList = Instance.new("ScrollingFrame")
	packList.Name = "PackItems"
	packList.Size = UDim2.new(1, -16, 1, -96)
	packList.Position = xrayRow.Position
	packList.BackgroundTransparency = 1
	packList.BorderSizePixel = 0
	packList.ScrollBarThickness = 5
	packList.ScrollingDirection = Enum.ScrollingDirection.Y
	packList.CanvasSize = UDim2.new()
	packList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	packList.ScrollBarImageColor3 = Color3.fromRGB(125, 211, 252)
	packList.Visible = false
	packList.Parent = deck
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = packList
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = packList

	local function slot(control: GuiObject, start: number, width: number, y: number)
		control.Position = UDim2.new(start, 3, 0, y)
		control.Size = UDim2.new(width, -6, 0, 44)
	end

	-- Màn hình ngang thấp cần chừa riêng một cột cho thông báo và hàng đợi.
	local split = false
	local function positionQueue()
		queueLabel.Position = if split then UDim2.new(0, 8, 0, 228)
			else UDim2.new(0, 8, 0, if questionBar.Visible then -72 else -24)
	end

	local function resizeHud()
		local size = gui.AbsoluteSize
		local L = HudLayout.compute(size.X, size.Y, UserInputService.TouchEnabled, 0)
		shop.Size = UDim2.fromOffset(L.shopModal.w, L.shopModal.h)
		settingsModal.Size = UDim2.fromOffset(L.settingsModal.w, L.settingsModal.h)
		helpModal.Size = UDim2.fromOffset(L.helpModal.w, L.helpModal.h)
		titleCard.Size = UDim2.fromOffset(L.titleCard.w, L.titleCard.h)
		local compact = size.X < 720
		split = size.Y < 480 and size.X >= 500
		local center = if split then 0.20 else 0.5
		top.Position = UDim2.new(center, 0, 0, 8)
		eventBadge.Size = if split then UDim2.new(0.4, -12, 0, 32) else UDim2.new(0.95, 0, 0, 32)
		toast.Size = if split then UDim2.new(0.4, -12, 0, 30) else UDim2.new(0.92, 0, 0, 30)
		queueLabel.Parent = if split then top else deck
		positionQueue()
		if split then
			top.Size = UDim2.new(0.4, -12, 0, 148)
			slot(lblStatus, 0, 0.5, 4)
			slot(lblCoins, 0.5, 0.5, 4)
			slot(btnSwap, 0, 0.5, 52)
			slot(btnShop, 0.5, 0.5, 52)
			slot(btnHelp, 0, 0.4, 100)
			slot(btnSfx, 0.4, 0.3, 100)
			slot(btnLang, 0.7, 0.3, 100)
		elseif compact then
			top.Size = UDim2.new(0.96, 0, 0, 100)
			slot(lblStatus, 0, 0.42, 4)
			slot(lblCoins, 0.42, 0.40, 4)
			slot(btnLang, 0.82, 0.18, 4)
			slot(btnSwap, 0, 0.29, 52)
			slot(btnShop, 0.29, 0.28, 52)
			slot(btnHelp, 0.57, 0.25, 52)
			slot(btnSfx, 0.82, 0.18, 52)
		else
			top.Size = UDim2.new(0.96, 0, 0, 52)
			slot(lblStatus, 0, 0.21, 4)
			slot(lblCoins, 0.21, 0.21, 4)
			slot(btnSwap, 0.42, 0.14, 4)
			slot(btnShop, 0.56, 0.13, 4)
			slot(btnHelp, 0.69, 0.12, 4)
			slot(btnSfx, 0.81, 0.10, 4)
			slot(btnLang, 0.91, 0.09, 4)
		end
		positionNotices()
		local width = if split then size.X * 0.6 - 12 else size.X
		local columns = if width <= 480 then 2 elseif width < 720 then 3 else 4
		grid.FillDirectionMaxCells = columns
		grid.CellSize = UDim2.new(1 / columns, -8, 0, 48)
		local tall = packList.Visible and size.Y >= 550
		deck.Position = UDim2.new(if split then 0.7 else 0.5, 0, 1, -10)
		deck.Size = if split then UDim2.new(0.6, -12, 0, 216) else UDim2.new(0.96, 0, 0, if tall then 272 else 216)
	end
	resizeHud()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeHud)
	packList:GetPropertyChangedSignal("Visible"):Connect(resizeHud)

	-- Khoảng trống 16 px giữa hai phán quyết, cách thanh trượt 6 px.
	local actionSize = UDim2.new(0.5, -16, 0, 50)
	local btnApprove = mkBtn(deck, "ApproveBtn", Localization.t(lang, "btn_approve"), actionSize, UDim2.new(0, 8, 1, -58), Color3.fromRGB(21, 115, 65), true)
	local btnDetain = mkBtn(deck, "DetainBtn", Localization.t(lang, "btn_detain"), actionSize, UDim2.new(0.5, 8, 1, -58), Color3.fromRGB(185, 28, 28), true)
	local btnK9 = mkBtn(deck, "K9SniffBtn", Localization.t(lang, "btn_k9_sniff"), UDim2.new(1, -16, 0, 50), UDim2.new(0, 8, 1, -58), Color3.fromRGB(14, 102, 126), true)
	local btnSendBag = mkBtn(deck, "SendBagBtn", Localization.t(lang, "btn_submit"), UDim2.new(1, -16, 0, 50), UDim2.new(0, 8, 1, -58), Color3.fromRGB(146, 64, 14), true)
	btnApprove.Visible = false
	btnDetain.Visible = false
	btnK9.Visible = false
	btnSendBag.Visible = false

	-- Thanh mini-game thoát giam (timing bar chạy qua vùng xanh)
	local jailBar = Instance.new("Frame")
	jailBar.Name = "JailTimingBar"
	jailBar.Size = UDim2.new(1, -16, 0, 26)
	jailBar.Position = UDim2.new(0, 8, 0, 124)
	jailBar.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	jailBar.Visible = false
	jailBar.Parent = deck
	addCorner(jailBar, 6)
	addStroke(jailBar, Color3.fromRGB(248, 113, 113), 1)
	local jailZone = Instance.new("Frame")
	jailZone.Size = UDim2.new(0.28, 0, 1, -4)
	jailZone.Position = UDim2.new(0.36, 0, 0, 2)
	jailZone.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
	jailZone.BorderSizePixel = 0
	jailZone.Parent = jailBar
	addCorner(jailZone, 4)
	local jailCursor = Instance.new("Frame")
	jailCursor.Size = UDim2.new(0, 8, 1, 2)
	jailCursor.AnchorPoint = Vector2.new(0.5, 0.5)
	jailCursor.Position = UDim2.fromScale(0.5, 0.5)
	jailCursor.BackgroundColor3 = Color3.fromRGB(254, 240, 138)
	jailCursor.BorderSizePixel = 0
	jailCursor.Parent = jailBar
	local jailHitBtn = mkBtn(deck, "JailBreakBtn", "", UDim2.new(1, -16, 0, 36), UDim2.new(0, 8, 0, 84), Color3.fromRGB(21, 115, 65))
	jailHitBtn.Visible = false
	local jailCursorPos = 0.5
	local jailStartedAt = 0.0
	local jailAnimConn = RunService.PreRender:Connect(function(_dt: number)
		if not jailBar.Visible then
			return
		end
		-- Đồng bộ pha tuyệt đối theo Workspace:GetServerTimeNow() (không trôi pha FPS, không lệch RTT một chiều)
		local elapsed = math.max(0, Workspace:GetServerTimeNow() - jailStartedAt)
		local wavePhase = elapsed % 2.0
		if wavePhase <= 0.5 then
			jailCursorPos = 0.5 + 0.92 * wavePhase
		elseif wavePhase <= 1.5 then
			jailCursorPos = 0.96 - 0.92 * (wavePhase - 0.5)
		else
			jailCursorPos = 0.04 + 0.92 * (wavePhase - 1.5)
		end
		jailCursor.Position = UDim2.fromScale(jailCursorPos, 0.5)
	end)
	gui.Destroying:Connect(function()
		jailAnimConn:Disconnect()
	end)

	-- Thanh hướng dẫn nhanh 1 lượt đầu cho người mới
	local tutBar = Instance.new("Frame")
	tutBar.Name = "TutorialBanner"
	tutBar.AnchorPoint = Vector2.new(0.5, 0)
	tutBar.Size = UDim2.new(0.95, 0, 0, 30)
	tutBar.Position = UDim2.new(0.5, 0, 0, 118)
	tutBar.BackgroundColor3 = Color3.fromRGB(14, 102, 126)
	tutBar.Visible = false
	tutBar.Parent = gui
	addCorner(tutBar, 8)
	local tutMax = Instance.new("UISizeConstraint")
	tutMax.MaxSize = Vector2.new(580, 32)
	tutMax.Parent = tutBar
	local tutText = Instance.new("TextLabel")
	tutText.Size = UDim2.new(1, -86, 1, -4)
	tutText.Position = UDim2.fromOffset(8, 2)
	tutText.BackgroundTransparency = 1
	tutText.TextColor3 = Color3.fromRGB(248, 250, 252)
	tutText.Font = Enum.Font.GothamBold
	tutText.TextScaled = true
	tutText.TextWrapped = true
	tutText.Text = Localization.t(lang, "tutorial_step")
	tutText.Parent = tutBar
	addTextLimit(tutText, 8, 12)
	local tutSkip = mkBtn(tutBar, "TutorialSkip", Localization.t(lang, "tutorial_skip"), UDim2.new(0, 72, 1, -6), UDim2.new(1, -76, 0, 3), Color3.fromRGB(21, 115, 65))
	tutSkip.MouseButton1Click:Connect(function()
		tutBar.Visible = false
		remotes.onboardingAction:FireServer("tutorial_done")
	end)

	-- Nhãn cảnh báo mất đồng bộ lưu DataStore
	local saveBanner = Instance.new("TextLabel")
	saveBanner.Name = "SaveWarningBanner"
	saveBanner.AnchorPoint = Vector2.new(0.5, 0)
	saveBanner.Size = UDim2.new(0.95, 0, 0, 26)
	saveBanner.Position = UDim2.new(0.5, 0, 0, 152)
	saveBanner.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
	saveBanner.TextColor3 = Color3.fromRGB(254, 240, 138)
	saveBanner.Font = Enum.Font.GothamBlack
	saveBanner.TextScaled = true
	saveBanner.Visible = false
	saveBanner.Text = Localization.t(lang, "save_warning")
	saveBanner.Parent = gui
	addCorner(saveBanner, 6)
	addTextLimit(saveBanner, 9, 12)

	local packLocked = false
	local jailed = false
	local decidedRound = -1
	local bailOffer = MonetizationConfig.DEV_PRODUCTS.bail_out
	local showBail = bailOffer.assetId > 0 or MonetizationConfig.canUseStudioFreeTest()
	local selectedPack: { string } = { "clothes", "laptop" }

	jailHitBtn.MouseButton1Click:Connect(function()
		if jailed and jailBar.Visible and not gameplayBlocked() then
			local hitGreen = jailCursorPos >= 0.36 and jailCursorPos <= 0.64
			remotes.specialAction:FireServer("jail_hit", if hitGreen then 1 else 0)
		end
	end)

	btnSendBag.MouseButton1Click:Connect(function()
		if gameplayBlocked() then
			return
		end
		if jailed and btnSendBag.Active then
			remotes.monetizeRequest:FireServer("product", "bail_out")
			return
		end
		if packLocked then
			return
		end
		if #selectedPack == 0 then
			showToast(Localization.t(lang, "bag_empty"))
			return
		end
		remotes.submitBag:FireServer(selectedPack)
	end)
	btnSwap.MouseButton1Click:Connect(function()
		if gameplayBlocked() then
			return
		end
		remotes.switchRole:FireServer()
	end)

	-- Shop modal (song ngữ + hiện cấp độ/giá + GamePasses + DevProducts + tiến độ quest)
	shop.Name = "ShopModal"
	shop.AnchorPoint = Vector2.new(0.5, 0.5)
	shop.Position = UDim2.new(0.5, 0, 0.5, 0)
	shop.Size = UDim2.new(0.92, 0, 1, -16)
	shop.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	shop.Visible = false
	shop.Parent = gui
	addCorner(shop, 14)
	addStroke(shop, Color3.fromRGB(56, 189, 248), 2)
	local smax = Instance.new("UISizeConstraint")
	smax.MaxSize = Vector2.new(440, 330)
	smax.Parent = shop

	local shopHeader = Instance.new("TextLabel")
	shopHeader.Size = UDim2.new(1, -110, 0, 30)
	shopHeader.Position = UDim2.new(0, 14, 0, 8)
	shopHeader.BackgroundTransparency = 1
	shopHeader.TextColor3 = Color3.fromRGB(125, 211, 252)
	shopHeader.Font = Enum.Font.GothamBold
	shopHeader.TextScaled = true
	shopHeader.TextXAlignment = Enum.TextXAlignment.Left
	shopHeader.Text = Localization.t(lang, "btn_shop")
	shopHeader.Parent = shop
	addTextLimit(shopHeader, 11, 16)

	local closeShop = mkBtn(shop, "CloseShop", Localization.t(lang, "btn_close"), UDim2.new(0, 74, 0, 28), UDim2.new(1, -84, 0, 10), Color3.fromRGB(185, 28, 28))

	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Size = UDim2.new(1, -24, 1, -186)
	listScroll.Position = UDim2.new(0, 12, 0, 94)
	listScroll.BackgroundTransparency = 1
	listScroll.CanvasSize = UDim2.new()
	listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listScroll.ScrollBarThickness = 4
	listScroll.Parent = shop
	local function storeOpen(): boolean
		return shop.Visible and listScroll.Visible and not replyPopup.Visible
	end
	local ll = Instance.new("UIListLayout")
	ll.Padding = UDim.new(0, 6)
	ll.Parent = listScroll

	local upgButtons: { [string]: { btn: TextButton, nameEn: string, nameVi: string, baseCost: number, stepCost: number, maxLevel: number } } = {}
	for _, upg in ipairs(GameConfig.F2P_UPGRADES) do
		local b = mkBtn(listScroll, "Upg_" .. upg.id, if lang == "vi" then upg.nameVi else upg.nameEn, UDim2.new(1, -8, 0, 34), UDim2.new(0, 0, 0, 0), Color3.fromRGB(30, 41, 59))
		local uIdCopy = upg.id
		b.MouseButton1Click:Connect(function()
			if storeOpen() then
				remotes.shopAction:FireServer("upgrade", uIdCopy)
			end
		end)
		upgButtons[upg.id] = { btn = b, nameEn = upg.nameEn, nameVi = upg.nameVi, baseCost = upg.baseCost, stepCost = upg.stepCost, maxLevel = upg.maxLevel }
	end
	local bailButton: TextButton? = nil
	local offerLabels: { [string]: () -> () } = {}
	local ownedPasses: { [string]: boolean } = {}
	local function addOffer(kind: string, key: string, spec: MonetizationConfig.Offer)
		if spec.assetId <= 0 and not MonetizationConfig.canUseStudioFreeTest() then
			return
		end
		local isPass = kind == "gamepass"
		local color = if isPass then Color3.fromRGB(146, 64, 14) else Color3.fromRGB(14, 102, 126)
		local btn = mkBtn(listScroll, (if isPass then "Pass_" else "Prod_") .. key, "", UDim2.new(1, -8, 0, 34), UDim2.new(), color)
		if key == "bail_out" then
			bailButton = btn
			btn.Visible = false
		elseif key == "vip_chief" then
			btn.Size = UDim2.new(1, -8, 0, 54)
			btn.TextWrapped = true
		end
		local function refreshLabel()
			local name = if lang == "vi" then spec.nameVi else spec.nameEn
			local label = if isPass then string.format(Localization.t(lang, "pass_offer"), name) else name
			local owned = ownedPasses[key] == true
			btn.Active = not owned
			btn.AutoButtonColor = not owned
			btn.BackgroundColor3 = if owned then Color3.fromRGB(21, 115, 65) else color
			btn.Text = if owned then string.format(Localization.t(lang, "pass_owned"), name)
				elseif spec.assetId <= 0 then string.format(Localization.t(lang, "studio_offer"), label)
				else string.format(Localization.t(lang, "robux_price"), label, spec.priceRobux)
			if key == "vip_chief" then
				btn.Text ..= "\n" .. Localization.t(lang, "vip_perks")
			end
		end
		refreshLabel()
		offerLabels[key] = refreshLabel
		btn.MouseButton1Click:Connect(function()
			if storeOpen() and btn.Visible and btn.Active then
				remotes.monetizeRequest:FireServer(kind, key)
			end
		end)
	end
	for key, spec in pairs(MonetizationConfig.GAMEPASSES) do
		addOffer("gamepass", key, spec)
	end
	for key, spec in pairs(MonetizationConfig.DEV_PRODUCTS) do
		addOffer("product", key, spec)
	end

	local codeInput = Instance.new("TextBox")
	codeInput.Name = "Giftcode"
	codeInput.Size = UDim2.new(0.65, -20, 0, 36)
	codeInput.Position = UDim2.new(0, 12, 1, -82)
	codeInput.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
	codeInput.TextColor3 = Color3.fromRGB(248, 250, 252)
	codeInput.PlaceholderColor3 = Color3.fromRGB(203, 213, 225)
	codeInput.PlaceholderText = Localization.t(lang, "gift_placeholder")
	codeInput.Text = ""
	codeInput.ClearTextOnFocus = false
	codeInput.Font = Enum.Font.Gotham
	codeInput.TextSize = 13
	codeInput.Parent = shop
	addCorner(codeInput, 8)
	local function hideShop()
		if UserInputService:GetFocusedTextBox() == codeInput then
			codeInput:ReleaseFocus(false)
		end
		shop.Visible = false
	end
	closeShop.MouseButton1Click:Connect(hideShop)
	local btnRedeem = mkBtn(shop, "RedeemBtn", Localization.t(lang, "btn_redeem"), UDim2.new(0.35, -12, 0, 36), UDim2.new(0.65, 0, 1, -82), Color3.fromRGB(21, 115, 65))
	btnRedeem.MouseButton1Click:Connect(function()
		if storeOpen() and #codeInput.Text > 0 then
			remotes.shopAction:FireServer("code", codeInput.Text)
			codeInput.Text = ""
		end
	end)
	local btnDaily = mkBtn(shop, "DailyBtn", Localization.t(lang, "btn_daily"), UDim2.new(0.5, -16, 0, 34), UDim2.new(0, 12, 1, -42), Color3.fromRGB(29, 78, 216))
	btnDaily.MouseButton1Click:Connect(function()
		if storeOpen() then
			remotes.shopAction:FireServer("daily", "")
		end
	end)
	local btnQuest = mkBtn(shop, "QuestBtn", Localization.t(lang, "quest"), UDim2.new(0.5, -16, 0, 34), UDim2.new(0.5, 4, 1, -42), Color3.fromRGB(126, 34, 206))
	btnQuest.TextWrapped = true
	btnQuest.MouseButton1Click:Connect(function()
		if storeOpen() then
			remotes.shopAction:FireServer("quest", "")
		end
	end)

	local updateTabs, skinPreviewModels, skinsPage = shopTabs(shop, listScroll, { codeInput, btnRedeem, btnDaily, btnQuest }, remotes.shopAction)
	updateTabs(lang, nil)

	-- Help Modal song ngữ EN/VI
	helpModal.Name = "helpModal"
	helpModal.AnchorPoint = Vector2.new(0.5, 0.5)
	helpModal.Position = UDim2.new(0.5, 0, 0.5, 0)
	helpModal.Size = UDim2.new(0.9, 0, 0, 210)
	helpModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	helpModal.Visible = false
	helpModal.Parent = gui
	addCorner(helpModal, 14)
	addStroke(helpModal, Color3.fromRGB(56, 189, 248), 2)
	local hmax = Instance.new("UISizeConstraint")
	hmax.MaxSize = Vector2.new(430, 230)
	hmax.Parent = helpModal

	local helpText = Instance.new("TextLabel")
	helpText.Size = UDim2.new(1, -24, 1, -54)
	helpText.Position = UDim2.new(0, 12, 0, 12)
	helpText.BackgroundTransparency = 1
	helpText.TextColor3 = Color3.fromRGB(226, 232, 240)
	helpText.Font = Enum.Font.Gotham
	helpText.TextWrapped = true
	helpText.TextScaled = true
	addTextLimit(helpText, 9, 13)
	helpText.TextYAlignment = Enum.TextYAlignment.Top
	helpText.Text = Localization.t(lang, "help_body")
	helpText.Parent = helpModal

	local btnMotion = mkBtn(helpModal, "ReduceMotion", "", UDim2.new(0.65, -16, 0, 34), UDim2.new(0, 12, 1, -44), Color3.fromRGB(30, 58, 138))
	local btnCloseHelp = mkBtn(helpModal, "CloseHelp", Localization.t(lang, "btn_close"), UDim2.new(0.35, -16, 0, 34), UDim2.new(0.65, 4, 1, -44), Color3.fromRGB(51, 65, 85))
	btnCloseHelp.MouseButton1Click:Connect(function()
		helpModal.Visible = false
	end)

	settingsModal.Name = "SettingsModal"
	settingsModal.AnchorPoint = Vector2.new(0.5, 0.5)
	settingsModal.Position = UDim2.fromScale(0.5, 0.5)
	settingsModal.Size = UDim2.new(0.92, 0, 0, 320)
	settingsModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	settingsModal.Visible = false
	settingsModal.ZIndex = 16
	settingsModal.Active = true
	settingsModal.Parent = gui
	addCorner(settingsModal, 14)
	addStroke(settingsModal, Color3.fromRGB(56, 189, 248), 2)
	local stmax = Instance.new("UISizeConstraint")
	stmax.MaxSize = Vector2.new(390, 326)
	stmax.Parent = settingsModal

	local setHeader = Instance.new("TextLabel")
	setHeader.Size = UDim2.new(0.66, 0, 0, 30)
	setHeader.Position = UDim2.fromOffset(14, 10)
	setHeader.BackgroundTransparency = 1
	setHeader.TextColor3 = Color3.fromRGB(125, 211, 252)
	setHeader.Font = Enum.Font.GothamBold
	setHeader.TextScaled = true
	setHeader.TextXAlignment = Enum.TextXAlignment.Left
	setHeader.ZIndex = 17
	setHeader.Text = Localization.t(lang, "settings_title")
	setHeader.Parent = settingsModal
	addTextLimit(setHeader, 11, 16)

	local btnCloseSet = mkBtn(settingsModal, "CloseSettings", Localization.t(lang, "btn_close"), UDim2.new(0, 76, 0, 40), UDim2.new(1, -88, 0, 6), Color3.fromRGB(185, 28, 28))
	btnCloseSet.ZIndex = 17
	local btnSetLang = mkBtn(settingsModal, "SetLangBtn", "", UDim2.new(1, -28, 0, 44), UDim2.fromOffset(14, 52), Color3.fromRGB(51, 65, 85))
	btnSetLang.ZIndex = 17
	local btnSetBgm = mkBtn(settingsModal, "SetBgmBtn", "", UDim2.new(1, -28, 0, 44), UDim2.fromOffset(14, 104), Color3.fromRGB(30, 41, 59))
	btnSetBgm.ZIndex = 17
	local btnSetSfx = mkBtn(settingsModal, "SetSfxBtn", "", UDim2.new(1, -28, 0, 44), UDim2.fromOffset(14, 156), Color3.fromRGB(30, 41, 59))
	btnSetSfx.ZIndex = 17
	local btnSetMotion = mkBtn(settingsModal, "SetMotionBtn", "", UDim2.new(1, -28, 0, 44), UDim2.fromOffset(14, 208), Color3.fromRGB(67, 56, 202))
	btnSetMotion.ZIndex = 17
	local btnSetHelp = mkBtn(settingsModal, "SetHelpBtn", Localization.t(lang, "settings_help"), UDim2.new(1, -28, 0, 44), UDim2.fromOffset(14, 260), Color3.fromRGB(14, 116, 144))
	btnSetHelp.ZIndex = 17

	local function refreshSettingsTexts()
		setHeader.Text = Localization.t(lang, "settings_title")
		btnCloseSet.Text = Localization.t(lang, "btn_close")
		btnSetLang.Text = Localization.t(lang, "settings_lang") .. ": " .. string.upper(lang)
		btnSetBgm.Text = Localization.t(lang, "settings_bgm") .. ": " .. tostring(math.floor(EffectsAndAudioController.getBgmVolume() * 100 + 0.5)) .. "%"
		local sfxPct = if EffectsAndAudioController.isSfxEnabled() then math.floor(EffectsAndAudioController.getSfxVolume() * 100 + 0.5) else 0
		btnSetSfx.Text = Localization.t(lang, "settings_sfx") .. ": " .. tostring(sfxPct) .. "%"
		btnSetMotion.Text = Localization.t(lang, "settings_motion") .. ": " .. Localization.t(lang, if EffectsAndAudioController.isMotionReduced() then "opt_on" else "opt_off")
		btnSetHelp.Text = Localization.t(lang, "settings_help")
		btnHelp.Text = Localization.t(lang, "btn_settings")
		btnSfx.Text = if EffectsAndAudioController.isSfxEnabled() then Localization.t(lang, "btn_sfx_on") else Localization.t(lang, "btn_sfx_off")
	end
	refreshSettingsTexts()

	local function stepVol(cur: number): number
		if cur > 0.85 then
			return 0.7
		elseif cur > 0.55 then
			return 0.4
		elseif cur > 0.1 then
			return 0.0
		end
		return 1.0
	end

	btnCloseSet.Activated:Connect(function()
		settingsModal.Visible = false
	end)
	btnSetBgm.Activated:Connect(function()
		EffectsAndAudioController.setBgmVolume(stepVol(EffectsAndAudioController.getBgmVolume()))
		refreshSettingsTexts()
	end)
	btnSetSfx.Activated:Connect(function()
		EffectsAndAudioController.setSfxVolume(stepVol(EffectsAndAudioController.getSfxVolume()))
		EffectsAndAudioController.playBagScan()
		refreshSettingsTexts()
	end)
	btnSetHelp.Activated:Connect(function()
		settingsModal.Visible = false
		helpModal.Visible = true
	end)

	local profileLoaded = false
	local titleDismissed = false
	local titleOpenedAt = os.clock()

	local titleOverlay = Instance.new("Frame")
	titleOverlay.Name = "TitleOverlay"
	titleOverlay.Size = UDim2.fromScale(1, 1)
	titleOverlay.BackgroundColor3 = Color3.fromRGB(9, 15, 28)
	titleOverlay.BackgroundTransparency = 0.28
	titleOverlay.BorderSizePixel = 0
	titleOverlay.Active = true
	titleOverlay.ZIndex = 60
	titleOverlay.Parent = gui

	titleCard.Name = "TitleCard"
	titleCard.AnchorPoint = Vector2.new(0.5, 0.5)
	titleCard.Position = UDim2.fromScale(0.5, 0.5)
	titleCard.Size = UDim2.new(0.9, 0, 0, 256)
	titleCard.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	titleCard.BackgroundTransparency = 0.06
	titleCard.ZIndex = 61
	titleCard.Parent = titleOverlay
	addCorner(titleCard, 16)
	addStroke(titleCard, Color3.fromRGB(56, 189, 248), 2)
	local tcmax = Instance.new("UISizeConstraint")
	tcmax.MaxSize = Vector2.new(420, 260)
	tcmax.Parent = titleCard

	local lblTitleName = Instance.new("TextLabel")
	lblTitleName.Size = UDim2.new(1, -28, 0, 44)
	lblTitleName.Position = UDim2.fromOffset(14, 20)
	lblTitleName.BackgroundTransparency = 1
	lblTitleName.TextColor3 = Color3.fromRGB(250, 204, 21)
	lblTitleName.Font = Enum.Font.GothamBlack
	lblTitleName.TextScaled = true
	lblTitleName.ZIndex = 62
	lblTitleName.Text = Localization.t(lang, "title_name")
	lblTitleName.Parent = titleCard
	addTextLimit(lblTitleName, 16, 26)

	local lblTitleSub = Instance.new("TextLabel")
	lblTitleSub.Size = UDim2.new(1, -32, 0, 44)
	lblTitleSub.Position = UDim2.fromOffset(16, 68)
	lblTitleSub.BackgroundTransparency = 1
	lblTitleSub.TextColor3 = Color3.fromRGB(203, 213, 225)
	lblTitleSub.Font = Enum.Font.GothamMedium
	lblTitleSub.TextWrapped = true
	lblTitleSub.TextScaled = true
	lblTitleSub.ZIndex = 62
	lblTitleSub.Text = Localization.t(lang, "title_sub")
	lblTitleSub.Parent = titleCard
	addTextLimit(lblTitleSub, 11, 14)

	local lblTitleStatus = Instance.new("TextLabel")
	lblTitleStatus.Size = UDim2.new(1, -32, 0, 24)
	lblTitleStatus.Position = UDim2.fromOffset(16, 118)
	lblTitleStatus.BackgroundTransparency = 1
	lblTitleStatus.TextColor3 = Color3.fromRGB(56, 189, 248)
	lblTitleStatus.Font = Enum.Font.GothamBold
	lblTitleStatus.TextScaled = true
	lblTitleStatus.ZIndex = 62
	lblTitleStatus.Text = Localization.t(lang, "title_loading")
	lblTitleStatus.Parent = titleCard
	addTextLimit(lblTitleStatus, 10, 14)

	local btnPlayTitle = mkBtn(titleCard, "PlayBtn", Localization.t(lang, "btn_play"), UDim2.new(0.62, 0, 0, 46), UDim2.new(0.19, 0, 0, 150), Color3.fromRGB(71, 85, 105))
	btnPlayTitle.ZIndex = 62
	local btnTitleLang = mkBtn(titleCard, "TitleLangBtn", Localization.t(lang, "title_lang_btn"), UDim2.new(0.48, 0, 0, 40), UDim2.new(0.26, 0, 0, 204), Color3.fromRGB(51, 65, 85))
	btnTitleLang.ZIndex = 62

	local function refreshTitleTexts()
		local ready = profileLoaded or (os.clock() - titleOpenedAt >= 5)
		lblTitleName.Text = Localization.t(lang, "title_name")
		lblTitleSub.Text = Localization.t(lang, "title_sub")
		lblTitleStatus.Text = Localization.t(lang, if ready then "title_ready" else "title_loading")
		lblTitleStatus.TextColor3 = if ready then Color3.fromRGB(74, 222, 128) else Color3.fromRGB(56, 189, 248)
		btnPlayTitle.Text = Localization.t(lang, "btn_play")
		btnPlayTitle.BackgroundColor3 = if ready then Color3.fromRGB(21, 115, 65) else Color3.fromRGB(71, 85, 105)
		btnTitleLang.Text = Localization.t(lang, "title_lang_btn")
	end
	refreshTitleTexts()
	top.Visible = false
	deck.Visible = false
	btnPlayTitle.Activated:Connect(function()
		if not profileLoaded and (os.clock() - titleOpenedAt) < 5 then
			return
		end
		titleDismissed = true
		titleOverlay.Visible = false
		top.Visible = true
		deck.Visible = true
		EffectsAndAudioController.startBgm()
		EffectsAndAudioController.playPaChime()
	end)
	task.delay(5.2, function()
		if not titleDismissed and titleOverlay.Parent then
			refreshTitleTexts()
		end
	end)

	local stamp = Instance.new("Frame")
	stamp.Name = "VerdictStamp"
	stamp.Visible = false
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Position = UDim2.fromScale(0.5, 0.5)
	stamp.Size = UDim2.fromScale(0.62, 0.14)
	stamp.BackgroundColor3 = Color3.fromRGB(5, 14, 26)
	stamp.BackgroundTransparency = 0.04
	stamp.ZIndex = 8
	stamp.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(358, 98)
	limit.Parent = stamp
	local stampScale = Instance.new("UIScale")
	stampScale.Parent = stamp
	addCorner(stamp, 10)
	local border = addStroke(stamp, Color3.new(1, 1, 1), 4)
	local stampText = Instance.new("TextLabel")
	stampText.Size = UDim2.new(1, -24, 1, -18)
	stampText.Position = UDim2.fromOffset(12, 9)
	stampText.BackgroundTransparency = 1
	stampText.Font = Enum.Font.GothamBlack
	stampText.TextScaled = true
	stampText.Text = ""
	stampText.ZIndex = 9
	stampText.Parent = stamp

	local function labelStamp(detained: boolean, stampId: string?)
		local style = GameConfig.findStamp(stampId or GameConfig.DEFAULT_STAMP) or GameConfig.STAMPS[1]
		stamp.BackgroundColor3 = style.bgColor
		border.Color = if detained then style.detainColor else style.approveColor
		stampText.TextColor3 = border.Color
		stampText.Text = if detained then Localization.t(lang, "stamp_detained") else Localization.t(lang, "stamp_approved")
	end

	-- Thanh trượt nằm ngoài xrayRow để StateSync chỉ dựng lại các thẻ.
	local config = GameConfig.XRAY_CONTRAST
	local percent = config.DEFAULT
	local autoFocus = false
	local hdLensLevel = 0
	local isXrayPro = false
	local pointer: InputObject? = nil
	local cards: { { entry: GameTypes.XrayBagEntry, chip: Frame, edge: UIStroke, text: TextLabel, shape: Frame } } = {}
	local panel = Instance.new("Frame")
	panel.Name = "ContrastSlider"
	panel.Visible = false
	panel.BackgroundTransparency = 1
	panel.Position = UDim2.new(0, 10, 0, 104)
	panel.Size = UDim2.new(1, -20, 0, 48)
	panel.Parent = deck

	local function contrastLabel(parent: GuiObject, x: number, width: number): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(x, 0)
		label.Size = UDim2.new(width, 0, 0, 17)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(226, 232, 240)
		label.Text = ""
		label.Parent = parent
		addTextLimit(label, 8, 11)
		return label
	end

	local mode = contrastLabel(panel, 0, 0.25)
	local value = contrastLabel(panel, 0, 0.25)
	value.Position = UDim2.new(0, 0, 0, 20)
	local hit = Instance.new("TextButton")
	hit.Name = "ContrastDrag"
	hit.Position = UDim2.fromScale(0.25, 0)
	hit.Size = UDim2.fromScale(0.75, 1)
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.AutoButtonColor = false
	hit.Parent = panel

	local rail = Instance.new("Frame")
	rail.Name = "Rail"
	rail.BackgroundTransparency = 1
	rail.Size = UDim2.new(1, -20, 0, 8)
	rail.Position = UDim2.new(0, 10, 0, 26)
	rail.Parent = hit
	local function bandLabel(start: number, finish: number, tint: string): TextLabel
		local segment = Instance.new("Frame")
		segment.BackgroundColor3 = tintColor(tint)
		segment.BorderSizePixel = 0
		segment.Position = UDim2.fromScale(start / 100, 0)
		segment.Size = UDim2.new((finish - start) / 100, -1, 1, 0)
		segment.Parent = rail
		addCorner(segment, 3)
		local label = contrastLabel(rail, start / 100, (finish - start) / 100)
		label.Position = UDim2.new(start / 100, 0, 0, -26)
		return label
	end
	local low = bandLabel(0, config.METAL_START, "ORGANIC")
	local mid = bandLabel(config.METAL_START, config.DANGER_START, "METAL")
	local high = bandLabel(config.DANGER_START, 100, "DANGER")
	local knob = Instance.new("Frame")
	knob.Name = "Thumb"
	knob.Size = UDim2.fromOffset(18, 18)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.BackgroundColor3 = Color3.fromRGB(248, 250, 252)
	knob.Parent = rail
	addCorner(knob, 9)
	addStroke(knob, Color3.fromRGB(15, 23, 42), 2)

	-- Vệt quét là lớp phủ riêng, không chiếm vị trí trong UIListLayout.
	local beam = Instance.new("Frame")
	beam.Name = "ScanBeam"
	beam.Size = UDim2.fromOffset(3, 60)
	beam.BorderSizePixel = 0
	beam.Visible = false
	beam.ZIndex = 4
	beam.Parent = deck
	local halo = addStroke(beam, Color3.new(1, 1, 1), 4)
	halo.Transparency = 0.7

	local function paintContrast()
		local band = if percent < config.METAL_START then "ORGANIC" elseif percent < config.DANGER_START then "METAL" else "DANGER"
		local from = if band == "ORGANIC" then 0 elseif band == "METAL" then config.METAL_START else config.DANGER_START
		local to = if band == "ORGANIC" then config.METAL_START elseif band == "METAL" then config.DANGER_START else 100
		local focus = 1 - math.abs(2 * (percent - from) / (to - from) - 1)
		local color = tintColor(band)
		local widen = if hdLensLevel >= 1 then 6 else 0
		value.Text = tostring(percent) .. "%"
		value.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35)
		knob.Position = UDim2.fromScale(percent / 100, 0.5)
		low.TextTransparency = if band == "ORGANIC" then 0 else 0.35
		mid.TextTransparency = if band == "METAL" then 0 else 0.35
		high.TextTransparency = if band == "DANGER" then 0 else 0.35
		beam.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.65)
		halo.Color = color
		EffectsAndAudioController.setXrayGlow(GameConfig.MAP_FOLDER_NAME, color, percent / 100)
		for _, card in ipairs(cards) do
			local entry = card.entry
			local soft = entry.foilHint == "SOFT" and band == "ORGANIC"
			local dense = entry.foilHint == "DENSE" and band == "METAL"
			local hint = entry.obscuredByFoil and (soft or dense)
			local nearBand = (entry.xrayTint == "ORGANIC" and percent < config.METAL_START + widen)
				or (entry.xrayTint == "METAL" and percent >= config.METAL_START - widen and percent < config.DANGER_START + widen)
				or (entry.xrayTint == "DANGER" and percent >= config.DANGER_START - widen)
			local match = entry.xrayTint == band or nearBand
			local visibleDetail = match or autoFocus or isXrayPro
			local accent = if hint then color elseif visibleDetail then tintColor(entry.xrayTint) elseif hdLensLevel >= config.BAND_ICON_LEVEL then tintColor(entry.xrayTint) else Color3.fromRGB(71, 85, 105)
			card.edge.Color = accent
			card.edge.Thickness = if match or hint then 3 else 1
			card.edge.Transparency = if match then 0 elseif hint then 0.55 - 0.42 * focus elseif visibleDetail then 0.2 else 0.62
			card.chip.BackgroundColor3 = Color3.fromRGB(12, 23, 40):Lerp(accent, if match then 0.42 elseif visibleDetail then 0.22 else 0.08)
			card.shape.Visible = true
			card.shape.BackgroundTransparency = 1
			if hint then
				XrayVisualizer.render(card.shape, entry.itemId, accent, true, entry.foilHint)
			elseif visibleDetail then
				XrayVisualizer.render(card.shape, entry.itemId, accent, entry.obscuredByFoil, entry.foilHint)
			else
				XrayVisualizer.render(card.shape, "obscured", accent, true, entry.foilHint)
			end
			local text = if lang == "vi" then entry.labelVi else entry.labelEn
			if hint then
				text = if soft then Localization.t(lang, "xray_soft") else Localization.t(lang, "xray_dense")
			elseif not visibleDetail then
				text = Localization.t(lang, "xray_hidden")
			elseif match and band == "DANGER" then
				text = Localization.t(lang, "xray_warning") .. "\n" .. text
			end
			card.text.Text = text
			card.text.TextTransparency = if match or autoFocus or isXrayPro then 0 elseif hint then 0.12 - 0.1 * focus else 0.25
		end
	end

	local sweep: RBXScriptConnection? = nil
	local function stopScan()
		pointer = nil
		beam.Visible = false
		if sweep then
			sweep:Disconnect()
			sweep = nil
		end
	end

	local function slide(x: number)
		local width = rail.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local nextValue = math.round(math.clamp((x - rail.AbsolutePosition.X) / width, 0, 1) * 100)
		if percent ~= nextValue then
			percent = nextValue
			paintContrast()
		end
		if not sweep and not EffectsAndAudioController.isMotionReduced() then
			local progress = 0
			beam.Position = UDim2.fromOffset(8, 36)
			beam.Visible = true
			sweep = RunService.PreRender:Connect(function(dt: number)
				progress += dt / config.SWEEP_SECONDS
				if progress >= 1 and not pointer then
					stopScan()
					return
				end
				beam.Position = UDim2.new(progress % 1, 8 - (progress % 1) * 19, 0, 36)
			end)
		end
	end

	local lastState: StatePayload? = nil
	local reportedScan = false
	local openedShop = false
	local reportedShop = false
	local function reportShop()
		if openedShop and not reportedShop and lastState then
			reportedShop = true
			remotes.onboardingAction:FireServer("shop")
		end
	end

	hit.InputBegan:Connect(function(input: InputObject)
		if pointer or not panel.Visible or gameplayBlocked() then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pointer = input
			slide(input.Position.X)
			local current = lastState
			if not reportedScan and current and current.phase == "INSPECTION" and current.playerData.role == "OFFICER" then
				reportedScan = true
				remotes.onboardingAction:FireServer("scan", current.roundNumber)
			end
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input: InputObject)
		local active = pointer
		if not active then
			return
		end
		if active.UserInputType == Enum.UserInputType.Touch then
			if input == active then
				slide(input.Position.X)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			slide(input.Position.X)
		end
	end)
	local released = UserInputService.InputEnded:Connect(function(input: InputObject)
		local active = pointer
		if active and (input == active or (active.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1)) then
			pointer = nil
		end
	end)
	local blurred = UserInputService.WindowFocusReleased:Connect(stopScan)
	local function refreshMotion()
		local reduced = EffectsAndAudioController.isMotionReduced()
		btnMotion.Text = if reduced then Localization.t(lang, "motion_reduced") else Localization.t(lang, "motion_full")
		btnMotion.BackgroundColor3 = if reduced then Color3.fromRGB(15, 105, 98) else Color3.fromRGB(30, 58, 138)
		btnSetMotion.Text = Localization.t(lang, "settings_motion") .. ": " .. Localization.t(lang, if reduced then "opt_on" else "opt_off")
		if reduced then
			stopScan()
		end
	end
	refreshMotion()
	btnMotion.MouseButton1Click:Connect(function()
		EffectsAndAudioController.setReduceMotion(not EffectsAndAudioController.isMotionReduced())
		refreshMotion()
	end)
	btnSetMotion.Activated:Connect(function()
		EffectsAndAudioController.setReduceMotion(not EffectsAndAudioController.isMotionReduced())
		refreshMotion()
	end)
	local motionChanged = GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
		EffectsAndAudioController.setReduceMotion(GuiService.ReducedMotionEnabled)
		refreshMotion()
	end)
	gui.Destroying:Connect(function()
		stopScan()
		moved:Disconnect()
		released:Disconnect()
		blurred:Disconnect()
		motionChanged:Disconnect()
		EffectsAndAudioController.clearRound()
		EffectsAndAudioController.resetXrayGlow()
	end)

	local function clearXray()
		table.clear(cards)
		for _, ch in ipairs(xrayRow:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
	end

	local packButtons: { [string]: { button: TextButton, title: TextLabel, edge: UIStroke, badge: TextLabel } } = {}
	local currentRank = 0
	local currentDest: GameTypes.DestinationId = "STANDARD"
	local function isItemUnlocked(item: typeof(GameConfig.ITEMS[1])): boolean
		return DestinationConfig.isItemUnlocked(currentDest, currentRank, item)
	end
	local function renderPackButtons()
		for _, item in ipairs(GameConfig.ITEMS) do
			local cell = packButtons[item.id]
			local unlocked = isItemUnlocked(item)
			local index = table.find(selectedPack, item.id)
			local baseName = if lang == "vi" then item.nameVi else item.nameEn
			cell.title.Text = if unlocked then baseName else baseName .. "\n" .. string.format(Localization.t(lang, "item_locked"), item.unlockRank)
			cell.title.Size = UDim2.new(1, if index then -36 else -10, 1, -6)
			cell.badge.Visible = index ~= nil
			cell.badge.Text = if index then tostring(index) else ""
			cell.edge.Enabled = index ~= nil
			cell.button.BackgroundColor3 = if not unlocked then Color3.fromRGB(24, 24, 36) elseif index then Color3.fromRGB(12, 74, 110) else Color3.fromRGB(30, 41, 59)
		end
	end
	for index, item in ipairs(GameConfig.ITEMS) do
		local id = item.id
		local b = mkBtn(packList, "Pick_" .. id, "", UDim2.new(), UDim2.new(), Color3.fromRGB(30, 41, 59))
		b.LayoutOrder = index
		local edge = addStroke(b, Color3.fromRGB(103, 232, 249), 2)
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		local title = Instance.new("TextLabel")
		title.Name = "ItemName"
		title.Position = UDim2.fromOffset(5, 3)
		title.BackgroundTransparency = 1
		title.TextColor3 = Color3.fromRGB(248, 250, 252)
		title.Font = Enum.Font.GothamMedium
		title.TextScaled = true
		title.TextWrapped = true
		addTextLimit(title, 12, 15)
		title.Parent = b
		local badge = Instance.new("TextLabel")
		badge.Name = "PickOrder"
		badge.Position = UDim2.new(1, -27, 0.5, -11)
		badge.Size = UDim2.fromOffset(22, 22)
		badge.BackgroundColor3 = Color3.fromRGB(103, 232, 249)
		badge.TextColor3 = Color3.fromRGB(9, 20, 39)
		badge.Font = Enum.Font.GothamBold
		badge.TextSize = 14
		addCorner(badge, 11)
		badge.Parent = b
		packButtons[id] = { button = b, title = title, edge = edge, badge = badge }
		b.MouseButton1Click:Connect(function()
			if packLocked or gameplayBlocked() then
				return
			end
			if not isItemUnlocked(item) then
				showToast(string.format(Localization.t(lang, "item_locked"), item.unlockRank))
				return
			end
			local picked = table.find(selectedPack, id)
			if picked then
				table.remove(selectedPack, picked)
			elseif #selectedPack < GameConfig.MAX_BAG_ITEMS then
				table.insert(selectedPack, id)
			else
				showToast(string.format(Localization.t(lang, "bag_full"), GameConfig.MAX_BAG_ITEMS))
			end
			renderPackButtons()
			banner.Text = string.format(Localization.t(lang, "pack_hint"), #selectedPack)
		end)
	end

	local lastUiSig = ""

	local function syncPass(key: string, owned: boolean)
		if ownedPasses[key] ~= owned then
			ownedPasses[key] = owned
			local refresh = offerLabels[key]
			if refresh then
				refresh()
			end
		end
	end

	local function refreshShop(st: StatePayload)
		syncPass("vip_chief", st.playerData.vipPass)
		syncPass("double_coins", st.playerData.doubleCoins)
		syncPass("xray_pro", st.playerData.xrayProPass)
		updateTabs(lang, st.playerData)
		jailed = st.playerData.jailSeconds > 0
		local bail = bailButton
		if bail then
			bail.Visible = jailed
		end
		if st.playerData.dailyQuestClaimed then
			btnQuest.Text = Localization.t(lang, "quest_claimed")
		else
			btnQuest.Text = Localization.t(lang, "quest") .. " (" .. tostring(st.playerData.dailyQuestProgress) .. "/" .. tostring(st.playerData.dailyQuestGoal) .. ")"
		end
		for uId, info in pairs(upgButtons) do
			local lvl = st.playerData.upgrades[uId] or 0
			local label = if lang == "vi" then info.nameVi else info.nameEn
			if lvl >= info.maxLevel then
				info.btn.Text = string.format(Localization.t(lang, "upgrade_max"), label)
			else
				info.btn.Text = string.format(Localization.t(lang, "upgrade_price"), label, lvl, info.maxLevel, info.baseCost + lvl * info.stepCost)
			end
		end
	end

	local function applyState(st: StatePayload)
		lastState = st
		reportShop()
		if currentRank ~= st.playerData.rankIndex or currentDest ~= st.destinationId then
			currentRank = st.playerData.rankIndex
			currentDest = st.destinationId
			DestinationConfig.pruneLockedItems(currentDest, currentRank, selectedPack)
		end
		hdLensLevel = st.playerData.upgrades.hd_xray or 0
		isXrayPro = st.playerData.xrayProPass
		saveBanner.Visible = st.playerData.saveWarning
		tutBar.Visible = not st.playerData.tutorialDone and st.playerData.role == "OFFICER" and not menuOpen()
		WorldSpectacleController.updateDisplays(st, lang)
		local rankSpec = GameConfig.RANKS[currentRank + 1] or GameConfig.RANKS[1]
		local rankName = if lang == "vi" then rankSpec.nameVi else rankSpec.nameEn
		local roleText = if st.playerData.role == "OFFICER"
			then (if st.playerData.isDutyOfficer then Localization.t(lang, "role_officer") else Localization.t(lang, "role_k9"))
			else Localization.t(lang, "role_smuggler")
		lblStatus.Text = string.format(Localization.t(lang, "role_timer"), roleText .. " · " .. rankName, st.phaseTimer)
		lblCoins.Text = tostring(st.playerData.coins) .. " " .. Localization.t(lang, "coins") .. " | " .. tostring(st.playerData.reputation) .. "%"
		refreshShop(st)
		showEvent(st.flightEvent)
		packList.Visible = st.playerData.role == "SMUGGLER"
		xrayRow.Visible = not packList.Visible

		local destSpec = DestinationConfig.get(st.destinationId)
		local queueText = destSpec.code .. " · " .. Localization.t(lang, destSpec.nameKey) .. "   |   " .. string.format(Localization.t(lang, "queue_count"), st.queueLength)
		if st.nextRole then
			local nextName = if st.nextRole == "OFFICER" then Localization.t(lang, "role_officer") else Localization.t(lang, "role_smuggler")
			queueText ..= "   |   " .. string.format(Localization.t(lang, "role_pending"), nextName)
		end
		queueLabel.Text = queueText
		updateInterrogation(st, lang)
		if replyPopup.Visible then
			hideShop()
			helpModal.Visible = false
		end
		positionQueue()
		local inspecting = st.phase == "INSPECTION"
		local ownsBag = st.activeCase.selectedIds ~= nil
		packLocked = jailed or ownsBag or st.queuePosition > 0 or st.nextRole ~= nil
		if st.playerData.role == "OFFICER" then
			jailBar.Visible = false
			jailHitBtn.Visible = false
			local isDuty = st.playerData.isDutyOfficer
			btnApprove.Visible = inspecting and isDuty
			btnDetain.Visible = inspecting and isDuty
			btnK9.Visible = inspecting and not isDuty
			btnK9.Active = st.playerData.canK9Sniff
			btnK9.AutoButtonColor = st.playerData.canK9Sniff
			btnK9.Text = if st.playerData.canK9Sniff then Localization.t(lang, "btn_k9_sniff") else Localization.t(lang, "k9_used")
			btnK9.BackgroundColor3 = if st.playerData.canK9Sniff then Color3.fromRGB(14, 102, 126) else Color3.fromRGB(51, 65, 85)
			btnSendBag.Visible = false
			local decl = if lang == "vi" then st.activeCase.declarationVi else st.activeCase.declarationEn
			local ban = if lang == "vi" then st.verdictBannerVi else st.verdictBannerEn
			local k9Tag = if st.k9OrganicHint == true then "  |  " .. Localization.t(lang, "k9_alert_yes")
				elseif st.k9OrganicHint == false then "  |  " .. Localization.t(lang, "k9_alert_no")
				else ""
			banner.Text = if inspecting then (st.activeCase.travelerName .. ': "' .. decl .. '"' .. k9Tag) else ban

			local canFocus = st.playerData.xrayProPass
				or hdLensLevel >= GameConfig.XRAY_CONTRAST.FULL_AUTOFOCUS_LEVEL
			local sig = "OFF|" .. tostring(st.roundNumber) .. "|" .. lang .. "|" .. tostring(canFocus) .. "|" .. tostring(hdLensLevel)
			for _, entry in ipairs(st.activeCase.xrayEntries) do
				sig ..= "|" .. entry.itemId .. ":" .. (entry.foilHint or "")
			end
			if sig ~= lastUiSig then
				lastUiSig = sig
				panel.Visible = true
				autoFocus = canFocus
				mode.Text = if isXrayPro then Localization.t(lang, "xray_thermal")
					elseif autoFocus then Localization.t(lang, "xray_auto")
					else Localization.t(lang, "xray_contrast")
				low.Text = Localization.t(lang, "xray_organic")
				mid.Text = Localization.t(lang, "xray_metal")
				high.Text = Localization.t(lang, "xray_danger")
				clearXray()
				for _, ent in ipairs(st.activeCase.xrayEntries) do
					local chip = Instance.new("Frame")
					chip.Size = UDim2.new(0.25, -8, 0, 56)
					chip.Parent = xrayRow
					addCorner(chip, 8)
					local edge = addStroke(chip, tintColor(ent.xrayTint), 1)
					local shape = Instance.new("Frame")
					shape.AnchorPoint = Vector2.new(0.5, 0)
					shape.Position = UDim2.new(0.5, 0, 0, 3)
					shape.Size = UDim2.new(1, -8, 0, 32)
					shape.BackgroundTransparency = 1
					shape.Visible = true
					shape.Parent = chip
					local txt = Instance.new("TextLabel")
					txt.Size = UDim2.new(1, -6, 0, 20)
					txt.Position = UDim2.new(0, 3, 1, -22)
					txt.BackgroundTransparency = 1
					txt.TextColor3 = Color3.fromRGB(255, 255, 255)
					txt.Font = Enum.Font.GothamBold
					txt.TextScaled = true
					txt.TextWrapped = true
					txt.Parent = chip
					addTextLimit(txt, 8, 11)
					table.insert(cards, { entry = ent, chip = chip, edge = edge, text = txt, shape = shape })
				end
				paintContrast()
			end
		else
			if panel.Visible then
				stopScan()
				EffectsAndAudioController.resetXrayGlow()
				panel.Visible = false
			end
			btnApprove.Visible = false
			btnDetain.Visible = false
			btnK9.Visible = false
			btnSendBag.Visible = true
			btnSendBag.Active = not packLocked
			btnSendBag.AutoButtonColor = not packLocked
			btnSendBag.BackgroundColor3 = if packLocked then Color3.fromRGB(51, 65, 85) else Color3.fromRGB(146, 64, 14)
			if ownsBag then
				btnSendBag.Text = if inspecting then Localization.t(lang, "queue_scan") else Localization.t(lang, "queue_done")
			elseif st.queuePosition > 0 then
				btnSendBag.Text = string.format(Localization.t(lang, "queue_place"), st.queuePosition, st.queueLength)
			elseif st.nextRole then
				btnSendBag.Text = Localization.t(lang, "queue_locked")
			else
				btnSendBag.Text = Localization.t(lang, "btn_submit")
			end
			if packLocked then
				banner.Text = if lang == "vi" then st.verdictBannerVi else st.verdictBannerEn
			else
				banner.Text = string.format(Localization.t(lang, "pack_hint"), #selectedPack)
			end
			local showMini = jailed and st.playerData.jailHits < GameConfig.JAIL_MINI_MAX_HITS
			if showMini then
				if type(st.playerData.jailStartedAt) == "number" then
					jailStartedAt = st.playerData.jailStartedAt
				elseif not jailBar.Visible then
					jailStartedAt = Workspace:GetServerTimeNow()
				end
			end
			jailBar.Visible = showMini
			jailHitBtn.Visible = showMini
			packList.Visible = st.playerData.role == "SMUGGLER" and not showMini
			if showMini then
				jailHitBtn.Text = string.format(Localization.t(lang, "jail_break_btn"), st.playerData.jailHits, GameConfig.JAIL_MINI_MAX_HITS, GameConfig.JAIL_MINI_REDUCE_SEC)
			end
			if jailed then
				banner.Text = string.format(Localization.t(lang, "jail_timer"), st.playerData.jailSeconds)
				local credit = st.playerData.bailCredits
				local canBail = showBail or credit > 0
				btnSendBag.Active = canBail
				btnSendBag.AutoButtonColor = canBail
				btnSendBag.BackgroundColor3 = if canBail then Color3.fromRGB(14, 102, 126) else Color3.fromRGB(51, 65, 85)
				local offerName = if lang == "vi" then bailOffer.nameVi else bailOffer.nameEn
				btnSendBag.Text = if credit > 0 then string.format(Localization.t(lang, "bail_use"), credit)
					elseif not showBail then banner.Text
					elseif bailOffer.assetId <= 0 then string.format(Localization.t(lang, "studio_offer"), offerName)
					else string.format(Localization.t(lang, "robux_price"), offerName, bailOffer.priceRobux)
				local bail = bailButton
				if bail then
					bail.Text = btnSendBag.Text
				end
			end
			local sig = "SMUG|" .. tostring(st.roundNumber) .. "|" .. lang .. "|" .. tostring(currentRank) .. "|" .. currentDest
			if sig ~= lastUiSig then
				lastUiSig = sig
				clearXray()
				renderPackButtons()
			end
		end
	end

	local function decide(decision: "approve" | "detain")
		local current = lastState
		if not current or current.phase ~= "INSPECTION" or current.playerData.role ~= "OFFICER" or not current.playerData.isDutyOfficer then
			return
		end
		if decidedRound == current.roundNumber then
			return
		end
		if gameplayBlocked() or UserInputService:GetFocusedTextBox() then
			return
		end
		decidedRound = current.roundNumber
		remotes.officerDecision:FireServer(decision, current.roundNumber)
	end
	btnApprove.MouseButton1Click:Connect(function()
		decide("approve")
	end)
	btnDetain.MouseButton1Click:Connect(function()
		decide("detain")
	end)
	btnK9.MouseButton1Click:Connect(function()
		local current = lastState
		if current and current.playerData.canK9Sniff and not gameplayBlocked() then
			EffectsAndAudioController.playK9Bark()
			remotes.specialAction:FireServer("k9_sniff", current.roundNumber)
		end
	end)

	local function toggleShop()
		if replyPopup.Visible then
			return
		end
		stopScan()
		helpModal.Visible = false
		settingsModal.Visible = false
		if shop.Visible then
			hideShop()
		else
			shop.Visible = true
			openedShop = true
			reportShop()
		end
	end
	btnShop.MouseButton1Click:Connect(toggleShop)

	local function typingOrMenu(): boolean
		return UserInputService:GetFocusedTextBox() ~= nil or GuiService.MenuIsOpen
	end
	local keyboard = UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or input.UserInputType ~= Enum.UserInputType.Keyboard or typingOrMenu() or titleOverlay.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			decide("approve")
		elseif input.KeyCode == Enum.KeyCode.E then
			decide("detain")
		elseif input.KeyCode == Enum.KeyCode.B or input.KeyCode == Enum.KeyCode.M then
			toggleShop()
		end
	end)
	local previewSpinAngle = 0
	local previewConn = RunService.RenderStepped:Connect(function(dt: number)
		if shop.Visible and skinsPage.Visible and not EffectsAndAudioController.isMotionReduced() then
			previewSpinAngle += dt * 1.15
			local rotCf = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, previewSpinAngle, 0)
			for _, m in ipairs(skinPreviewModels) do
				if m.Parent then
					m:PivotTo(rotCf)
				end
			end
		end
	end)
	-- Không chiếm phím Tab để giữ nguyên PlayerList mặc định của Roblox.
	gui.Destroying:Connect(function()
		keyboard:Disconnect()
		previewConn:Disconnect()
		WaypointController.cleanup()
		WorldSpectacleController.clear()
	end)

	btnHelp.MouseButton1Click:Connect(function()
		if replyPopup.Visible then
			return
		end
		stopScan()
		hideShop()
		helpModal.Visible = false
		settingsModal.Visible = not settingsModal.Visible
		if settingsModal.Visible then
			refreshSettingsTexts()
		end
	end)
	btnSfx.MouseButton1Click:Connect(function()
		local nxt = not EffectsAndAudioController.isSfxEnabled()
		EffectsAndAudioController.setSfxEnabled(nxt)
		refreshSettingsTexts()
	end)
	local function switchLanguage()
		lang = if lang == "en" then "vi" else "en"
		btnLang.Text = string.upper(lang)
		shopHeader.Text = Localization.t(lang, "btn_shop")
		closeShop.Text = Localization.t(lang, "btn_close")
		btnRedeem.Text = Localization.t(lang, "btn_redeem")
		btnDaily.Text = Localization.t(lang, "btn_daily")
		for _, refreshLabel in pairs(offerLabels) do
			refreshLabel()
		end
		codeInput.PlaceholderText = Localization.t(lang, "gift_placeholder")
		btnSwap.Text = Localization.t(lang, "btn_swap_role")
		btnShop.Text = Localization.t(lang, "btn_shop")
		btnApprove.Text = Localization.t(lang, "btn_approve")
		btnDetain.Text = Localization.t(lang, "btn_detain")
		btnSendBag.Text = Localization.t(lang, "btn_submit")
		helpText.Text = Localization.t(lang, "help_body")
		btnCloseHelp.Text = Localization.t(lang, "btn_close")
		tutText.Text = Localization.t(lang, "tutorial_step")
		tutSkip.Text = Localization.t(lang, "tutorial_skip")
		saveBanner.Text = Localization.t(lang, "save_warning")
		refreshMotion()
		refreshSettingsTexts()
		refreshTitleTexts()
		if stamp.Visible and lastState then
			labelStamp(lastState.verdict == "detained", lastState.playerData.equippedStamp)
		end
		lastUiSig = ""
		if lastState then
			applyState(lastState)
		else
			updateTabs(lang, nil)
			lblStatus.Text = Localization.t(lang, "phase_inspect")
			btnQuest.Text = Localization.t(lang, "quest")
			for _, info in pairs(upgButtons) do
				info.btn.Text = if lang == "vi" then info.nameVi else info.nameEn
			end
		end
		remotes.setLanguage:FireServer(lang)
	end
	btnLang.MouseButton1Click:Connect(switchLanguage)
	btnSetLang.Activated:Connect(switchLanguage)
	btnTitleLang.Activated:Connect(switchLanguage)

	-- Chỉ xử lý âm thanh khi nhận gói mới. Đổi ngôn ngữ không phát lại hiệu ứng.
	local lastCueTimer = -1
	local function playStateEffects(st: StatePayload, previous: StatePayload?)
		local newPhase = not previous or previous.roundNumber ~= st.roundNumber or previous.phase ~= st.phase
		local officer = st.playerData.role == "OFFICER"
		if newPhase then
			EffectsAndAudioController.clearRound()
			lastCueTimer = -1
			if st.phase == "INSPECTION" then
				decidedRound = -1
				EffectsAndAudioController.playBagScan()
				if previous and (previous.destinationId ~= st.destinationId or (st.flightEvent and not previous.flightEvent)) then
					EffectsAndAudioController.playPaChime()
				end
			elseif st.phase == "VERDICT" then
				if st.verdict == "approved" or st.verdict == "detained" then
					local detained = st.verdict == "detained"
					labelStamp(detained, st.playerData.equippedStamp)
					EffectsAndAudioController.showVerdict(GameConfig.MAP_FOLDER_NAME, detained, stamp, stampScale)
					if detained then
						EffectsAndAudioController.playDetainSiren()
						EffectsAndAudioController.playContrabandPop()
						WorldSpectacleController.spawnContrabandPop(EffectsAndAudioController.isMotionReduced())
					else
						EffectsAndAudioController.playApproveStamp()
					end
				elseif st.verdict == "wrong" and officer and st.madeDecision then
					EffectsAndAudioController.playWrongBuzzer()
				end
			end
		end
		if officer and st.phase == "INSPECTION" and st.inspectionCue and st.phaseTimer ~= lastCueTimer then
			lastCueTimer = st.phaseTimer
			if st.inspectionCue == "tick" then
				EffectsAndAudioController.playTickClock()
			elseif st.inspectionCue == "cluck" then
				EffectsAndAudioController.playChickenCluck()
			end
		end
		if previous and st.playerData.coins > previous.playerData.coins then
			EffectsAndAudioController.playCoinWin()
		end
	end

	local stateConnection = remotes.stateSync.OnClientEvent:Connect(function(payload: unknown)
		local st = payload :: StatePayload
		local previous = lastState
		if not profileLoaded then
			profileLoaded = true
			if not titleDismissed then
				refreshTitleTexts()
			end
		end
		applyState(st)
		WaypointController.update(st, lang)
		playStateEffects(st, previous)
	end)

	local toastConnection = remotes.toastNotify.OnClientEvent:Connect(function(msg: unknown)
		if type(msg) == "string" then
			showToast(msg :: string)
		end
	end)
	gui.Destroying:Connect(function()
		stateConnection:Disconnect()
		toastConnection:Disconnect()
	end)
end

return HudController
