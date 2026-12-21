--!strict
-- Chạy trong Command Bar bên Client sau khi Play. Chỉ đọc, không ghi vào game.
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local Players = game:GetService("Players")
assert(RunService:IsStudio() and RunService:IsRunning() and RunService:IsClient(), "Run in Studio Play / Client")
local player = assert(Players.LocalPlayer, "LocalPlayer missing")
local hud = assert(player:WaitForChild("PlayerGui"):FindFirstChild("AirportCustomsHUD"), "Wait for the HUD")
local map = assert(workspace:FindFirstChild("AirportCustomsMap"), "Map not streamed in")
for _, name in ipairs({
	"TerminalSpawn", "XrayConveyor", "XrayGlowScreen", "SuitcaseProp", "OfficerDesk",
	"SirenLight", "DetainChute", "BoardingGatePad", "JailGlassWall", "PassengerNPC",
}) do
	assert(map:FindFirstChild(name), "Missing " .. name)
end
local pad = map:FindFirstChild("TerminalSpawn")
assert(pad and pad:IsA("SpawnLocation") and pad.Enabled and pad.Neutral, "Invalid TerminalSpawn")
local deck = hud:FindFirstChild("ActionDeck")
assert(deck and deck:IsA("Frame"), "Missing ActionDeck")
local approve = deck:FindFirstChild("ApproveBtn")
local detain = deck:FindFirstChild("DetainBtn")
assert(approve and approve:IsA("TextButton") and detain and detain:IsA("TextButton"), "Missing decisions")
if approve.Visible and detain.Visible then
	local gap = detain.AbsolutePosition.X - approve.AbsolutePosition.X - approve.AbsoluteSize.X
	assert(math.min(approve.AbsoluteSize.Y, detain.AbsoluteSize.Y) >= 46 and gap >= 12, "Decision layout")
end

local initialMemory = Stats:GetTotalMemoryUsageMb()
local initialCount = Stats.InstanceCount
print("[ACC] Map and HUD ready. Play for 30 seconds.")
for sample = 1, 3 do
	local elapsed = 0
	local frames: { number } = {}
	repeat
		local dt = RunService.PreRender:Wait()
		elapsed += dt
		table.insert(frames, dt * 1000)
	until elapsed >= 10
	table.sort(frames)
	local memory = Stats:GetTotalMemoryUsageMb()
	print(string.format(
		"[ACC] %d/3 | %.1f FPS | p95 %.1f ms | %.1f MB (%+.1f) | instances %+d",
		sample, #frames / elapsed, frames[math.ceil(0.95 * #frames)], memory,
		memory - initialMemory, Stats.InstanceCount - initialCount
	))
end
