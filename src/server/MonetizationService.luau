--!strict
-- src/server/MonetizationService.luau
-- Quản lý GamePass/DevProduct F2P với chốt chặn LIVE assetId <= 0

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataProfileService = require(script.Parent:WaitForChild("DataProfileService"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))

export type Hooks = {
	isDetained: (Player) -> boolean,
	bailOut: (Player, boolean) -> boolean,
	refresh: (Player) -> (),
	notify: (player: Player, key: string, nameEn: string, nameVi: string) -> (),
}

local MonetizationService = {}
local passCache: { [number]: { [string]: boolean } } = {}
local hooksRef: Hooks? = nil

function MonetizationService.init(hooks: Hooks)
	hooksRef = hooks
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(plr: Player, passId: number, purchased: boolean)
		if not purchased or plr.Parent ~= Players or not DataProfileService.isLoaded(plr) then
			return
		end
		local c = passCache[plr.UserId]
		if not c then
			c = {}
			passCache[plr.UserId] = c
		end
		for passKey, spec in pairs(MonetizationConfig.GAMEPASSES) do
			if spec.assetId == passId and passId > 0 then
				c[passKey] = true
				hooks.refresh(plr)
				hooks.notify(plr, "pass_unlocked", spec.nameEn, spec.nameVi)
			end
		end
	end)
	MarketplaceService.ProcessReceipt = function(info: { PlayerId: number, ProductId: number, PurchaseId: string }): Enum.ProductPurchaseDecision
		local plr = Players:GetPlayerByUserId(info.PlayerId)
		if not plr or type(info.PurchaseId) ~= "string" or info.PurchaseId == "" then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		for prodKey, prod in pairs(MonetizationConfig.DEV_PRODUCTS) do
			if prod.assetId == info.ProductId and prod.assetId > 0 then
				-- Biên lai có thể đến trước khi PlayerAdded đọc xong hồ sơ.
				local deadline = os.clock() + 10
				while plr.Parent == Players and not DataProfileService.isLoaded(plr) and os.clock() < deadline do
					task.wait(0.1)
				end
				if plr.Parent ~= Players or not DataProfileService.canProcessPurchase(plr) then
					return Enum.ProductPurchaseDecision.NotProcessedYet
				end
				local bail = prodKey == "bail_out"
				local ok, granted, fresh = pcall(DataProfileService.grantProduct, plr, info.PurchaseId, prod.coins, bail)
				if not ok or not granted then
					return Enum.ProductPurchaseDecision.NotProcessedYet
				end
				if fresh and plr.Parent == Players then
					if bail then
						if not hooks.bailOut(plr, false) then
							hooks.notify(plr, "bail_saved", prod.nameEn, prod.nameVi)
						end
					else
						hooks.notify(plr, "product_granted", prod.nameEn, prod.nameVi)
					end
					hooks.refresh(plr)
				end
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

function MonetizationService.preloadPlayerPasses(player: Player)
	local cache: { [string]: boolean } = {}
	passCache[player.UserId] = cache
	task.spawn(function()
		for passKey, spec in pairs(MonetizationConfig.GAMEPASSES) do
			if player.Parent ~= Players or passCache[player.UserId] ~= cache then
				return
			end
			if spec.assetId > 0 then
				local ok = false
				local owns = false
				for attempt = 1, 3 do
					local callOk, callRes = pcall(function()
						return MarketplaceService:UserOwnsGamePassAsync(player.UserId, spec.assetId)
					end)
					if callOk then
						ok = true
						owns = callRes == true
						break
					end
					if attempt < 3 then
						task.wait(0.5 * attempt)
					end
				end
				if ok and player.Parent == Players and passCache[player.UserId] == cache then
					cache[passKey] = cache[passKey] == true or owns == true
					local hooks = hooksRef
					if hooks then
						hooks.refresh(player)
					end
				end
			end
		end
	end)
end

function MonetizationService.hasGamepass(player: Player, passKey: string): boolean
	local cache = passCache[player.UserId]
	return cache ~= nil and cache[passKey] == true
end

-- nil nghĩa là API chưa xác nhận. Không tính phí Xu trước khi biết quyền VIP.
function MonetizationService.vipVerified(player: Player): boolean
	local spec = MonetizationConfig.GAMEPASSES.vip_chief
	local cache = passCache[player.UserId]
	if spec.assetId <= 0 or (cache and cache.vip_chief ~= nil) then
		return true
	end
	if not cache then
		return false
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, spec.assetId)
	end)
	if not ok or player.Parent ~= Players or cache ~= passCache[player.UserId] then
		return false
	end
	cache.vip_chief = cache.vip_chief == true or owns == true
	return true
end

function MonetizationService.handleRequest(player: Player, kind: string, key: string)
	if not hooksRef or not DataProfileService.isLoaded(player) then
		return
	end
	if kind == "gamepass" then
		local spec = MonetizationConfig.GAMEPASSES[key]
		if not spec or MonetizationService.hasGamepass(player, key) then
			return
		end
		if spec.assetId <= 0 then
			if MonetizationConfig.canUseStudioFreeTest() then
				local cache = passCache[player.UserId]
				if not cache then
					cache = {}
					passCache[player.UserId] = cache
				end
				cache[key] = true
				hooksRef.refresh(player)
				hooksRef.notify(player, "studio_granted", spec.nameEn, spec.nameVi)
			else
				hooksRef.notify(player, "offer_unavailable", spec.nameEn, spec.nameVi)
			end
			return
		end
		local ok = pcall(function()
			MarketplaceService:PromptGamePassPurchase(player, spec.assetId)
		end)
		if not ok then
			hooksRef.notify(player, "purchase_unavailable", spec.nameEn, spec.nameVi)
		end
	elseif kind == "product" then
		local prod = MonetizationConfig.DEV_PRODUCTS[key]
		if not prod then
			return
		end
		if key == "bail_out" then
			if not hooksRef.isDetained(player) or hooksRef.bailOut(player, false) then
				return
			end
		end
		if prod.assetId <= 0 then
			if MonetizationConfig.canUseStudioFreeTest() then
				if key == "bail_out" then
					hooksRef.bailOut(player, true)
					return
				end
				DataProfileService.addCoins(player, prod.coins, false)
				hooksRef.refresh(player)
				hooksRef.notify(player, "studio_granted", prod.nameEn, prod.nameVi)
			else
				hooksRef.notify(player, "offer_unavailable", prod.nameEn, prod.nameVi)
			end
			return
		end
		if not DataProfileService.canProcessPurchase(player) then
			hooksRef.notify(player, "profile_unavailable", prod.nameEn, prod.nameVi)
			return
		end
		local ok = pcall(function()
			MarketplaceService:PromptProductPurchase(player, prod.assetId)
		end)
		if not ok then
			hooksRef.notify(player, "purchase_unavailable", prod.nameEn, prod.nameVi)
		end
	end
end

function MonetizationService.cleanupPlayer(userId: number)
	passCache[userId] = nil
end

return MonetizationService
