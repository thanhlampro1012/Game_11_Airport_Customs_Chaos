--!strict
-- src/client/init.client.luau
-- Điểm khởi chạy Client cho Game 11: Airport Customs Chaos

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local HudController = require(script:WaitForChild("HudController"))

local folder = ReplicatedStorage:WaitForChild(RemoteNames.FOLDER_NAME)
local function wr(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

HudController.init({
	submitBag = wr(RemoteNames.SUBMIT_BAG),
	officerDecision = wr(RemoteNames.OFFICER_DECISION),
	interrogate = wr(RemoteNames.INTERROGATE),
	specialAction = wr(RemoteNames.SPECIAL_ACTION),
	switchRole = wr(RemoteNames.SWITCH_ROLE),
	onboardingAction = wr(RemoteNames.ONBOARDING_ACTION),
	shopAction = wr(RemoteNames.SHOP_ACTION),
	monetizeRequest = wr(RemoteNames.MONETIZE_REQUEST),
	setLanguage = wr(RemoteNames.SET_LANGUAGE),
	stateSync = wr(RemoteNames.STATE_SYNC),
	toastNotify = wr(RemoteNames.TOAST_NOTIFY),
})
