#!/usr/bin/env python3
"""Chạy module Luau thật với đồng hồ và DataStore giả lập, không gọi Roblox.
Dùng python tools/test_security_fuzz.py --luau <đường dẫn luau.exe> hoặc đặt LUAU_CLI.
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULES = ("shared/GameTypes", "shared/GameConfig", "shared/DestinationConfig", "shared/Localization", "shared/MonetizationConfig",
           "server/SecurityGuard", "server/DataProfileService", "server/MonetizationService",
           "server/LeaderboardService", "server/OnboardingService")

STUBS = r"""--!strict
local now, day = 0, 20000
local os = {clock = function() return now end, time = function() return day * 86400 end}
local Vector3 = {new = function(...) return {...} end}
local Color3 = {fromRGB = Vector3.new}
local Enum = {Material = {}, ProductPurchaseDecision = {PurchaseGranted = true, NotProcessedYet = false}}
local widgets = {}
local Instance = {new = function()
    local widget = {}
    table.insert(widgets, widget)
    return widget
end}
local UDim2 = {fromScale = Vector3.new}
Enum.Font = {}
Enum.TextXAlignment = {}
local warnings = 0
local function warn(message, id)
    assert(message == "AirportCustoms: profile save pending" and id == 3, message)
    warnings += 1
end

-- Bộ lập lịch theo thời gian ảo để thử cả lúc DataStore đang ghi dở.
local jobs = {}
local task = {wait = coroutine.yield}
local function resume(co, ...)
    local ok, seconds = coroutine.resume(co, ...)
    assert(ok, tostring(seconds))
    if coroutine.status(co) ~= "dead" then
        jobs[co] = now + (seconds or 0.01)
    end
end
function task.spawn(callback, ...)
    resume(coroutine.create(callback), ...)
end
local function advance(seconds)
    local finish = now + seconds
    while true do
        local job, due = nil, math.huge
        for co, t in pairs(jobs) do
            if t < due then job, due = co, t end
        end
        if not job or due > finish then break end
        now = due
        jobs[job] = nil
        resume(job)
    end
    now = finish
end

local function clone(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, v in pairs(value) do copy[key] = clone(v) end
    return copy
end

local saved, writes, retries = {}, {}, {}
local latency = 0
local store = {}
function store:GetAsync(key)
    if key == "u_404" then error("read failed") end
    return clone(saved[key])
end
function store:UpdateAsync(key, transform)
    writes[key] = (writes[key] or 0) + 1
    if (retries[key] or 0) > 0 then
        retries[key] -= 1
        error("write failed")
    end
    if latency > 0 then task.wait(latency) end
    local result = transform(clone(saved[key]))
    if result then
        -- Roblox có thể gọi lại callback, kết quả lần đầu bị bỏ.
        result = transform(clone(saved[key]))
        saved[key] = clone(result)
    end
    return result
end

local players = {}
local function player(id)
    local p = {UserId = id, Parent = players}
    function p:FindFirstChild()
        return {Parent = self, FindFirstChild = function() return {} end}
    end
    players[id] = p
    return p
end
function players:GetPlayerByUserId(id) return self[id] end
local passFinished
local market = {PromptGamePassPurchaseFinished = {Connect = function(_, cb) passFinished = cb end}}
local stub = {WaitForChild = function(_, name) return name end}
local script = {Parent = stub}
local services = {
    Players = players, MarketplaceService = market, AnalyticsService = {},
    ReplicatedStorage = {WaitForChild = function() return stub end},
    DataStoreService = {GetDataStore = function() return store end},
    RunService = {IsStudio = function() return false end},
}
local game = {GetService = function(_, name) return assert(services[name], name) end}
local modules = {}
local function require(name) return assert(modules[name], name) end
"""

TESTS = r"""
local guard = modules.SecurityGuard
local sanitize = guard.sanitizeBagList
local items = modules.GameConfig.ITEMS
local valid, invalid = 0, 0
local function reject(raw)
    assert(sanitize(raw) == nil, "accepted malformed bag")
    invalid += 1
end
local function accept(raw)
    local result = assert(sanitize(raw), "rejected valid bag")
    assert(result ~= raw and #result == #raw)
    for i, id in ipairs(raw) do assert(result[i] == id) end
    valid += 1
end
reject(nil)
local cycle = {"bread"}
cycle[2] = cycle
for _, bad in ipairs({
    false, 0, 0/0, math.huge, -math.huge, "bread", {}, cycle,
    {"bread", 0/0}, {"bread", math.huge}, {"bread", {"laptop"}},
    {"lead_foil", "lead_foil"}, {"bread", "bread"}, {"bread", "alien"},
    {"bread", ""}, {"bread", string.rep("x", 8192)}, {"bread", false},
    {["1"]="bread"}, {"bread", role="OFFICER"}, {[0]="bread"}, {[-1]="bread"},
    {[1.5]="bread"}, {[math.huge]="bread"}, {[true]="bread"}, {[{}]="bread"},
    {[1]="bread", [3]="laptop"}, {[1]="bread", [1000000]="chicken"},
    {"bread", "laptop", "chicken", "clothes", "lead_foil"},
    {"bread", "laptop", "chicken", "clothes", hidden="lead_foil"},
    table.create(100,"bread"), table.create(101,"bread"), table.create(10000,"bread"),
    setmetatable({"bread"}, {__index = function() error("unexpected index") end})
}) do reject(bad) end
accept({[3]="bread", [1]="lead_foil", [2]="clothes"})
for _, item in ipairs(items) do accept({item.id}) end
math.randomseed(5101)
for i = 1, 5000 do
    local bag = {}
    while #bag < 1 + i % modules.GameConfig.MAX_BAG_ITEMS do
        local id = items[math.random(#items)].id
        if not table.find(bag, id) then table.insert(bag, id) end
    end
    accept(bag)
    local mode = i % 5
    if mode == 0 then bag[1] = "unknown_" .. i
    elseif mode == 1 then bag[#bag+1] = bag[1]
    elseif mode == 2 then bag[tostring(i)] = bag[1]
    elseif mode == 3 then bag[math.random(#bag)] = {bag[1]}
    else bag[#bag+2] = "bread" end
    reject(bag)
end
print("[PASS] bags: " .. valid .. " valid, " .. invalid .. " rejected, seed 5101")

local a, b = player(1), player(2)
local sliding, submit = 0, 0
for i = 0, 49 do
    now = i / 50
    if guard.checkRateLimit(a, "window", 0, 5) then sliding += 1 end
    if guard.checkRateLimit(a, "bag", BAG_COOLDOWN, BAG_LIMIT) then submit += 1 end
end
assert(sliding == 5 and submit == 3)
assert(guard.checkRateLimit(b, "window", 0, 5))
assert(guard.checkRateLimit(a, "other", 0, 5))
now = 0.999
assert(not guard.checkRateLimit(a, "window", 0, 5))
now = 1
assert(guard.checkRateLimit(a, "window", 0, 5))
assert(not guard.checkRateLimit(a, "window", 0, 5))
now = 1.021
assert(guard.checkRateLimit(a, "window", 0, 5))
guard.cleanupPlayer(1)
assert(guard.checkRateLimit(a, "window", 0, 5))
assert(guard.checkRateLimit(a, "bag", BAG_COOLDOWN, BAG_LIMIT))
print("[PASS] 50 req/s: sliding 5 accepted, 45 blocked; SubmitBag 3 accepted, 47 blocked; expiry, isolation, cleanup")

local dp = modules.DataProfileService
local mon = modules.MonetizationService
local products = modules.MonetizationConfig.DEV_PRODUCTS
products.coins_s.assetId = 91
products.bail_out.assetId = 92
local grants, notices = 0, {}
mon.init({refresh = function() grants += 1 end, notify = function(_, k) table.insert(notices, k) end, bailOut = function() return false end})
local function buy(receipt, product)
    return market.ProcessReceipt({PlayerId=1, ProductId=product or 91, PurchaseId=receipt})
end
dp.init()
dp.init()
do
    saved.u_71 = {coins=math.huge, correctCalls=0/0, smuggleWins=-1, streak=50, dailyQuestDay=day,
        dailyQuestProgress=99, onboardingSent=0/0, bailCredits=math.huge, upgrades={hd_xray=0/0, foil_pro=999, extra=4}}
    local p = dp.loadPlayer(player(71))
    assert(p.coins == modules.GameConfig.STARTING_COINS and p.correctCalls == 0 and p.smuggleWins == 0)
    assert(p.streak == #modules.GameConfig.DAILY_REWARDS and p.dailyQuestProgress == modules.GameConfig.DAILY_QUEST_GOAL)
    assert(p.bailCredits == 0 and p.onboardingSent == 0 and p.upgrades.extra == nil)
    assert(p.upgrades.hd_xray == 0 and p.upgrades.foil_pro == 5)
    saved.u_72 = {revision=1.5, coins=1234}
    local bad = player(72)
    assert(dp.loadPlayer(bad).coins == 1234 and not dp.canProcessPurchase(bad))
    dp.cleanupPlayer(71)
    dp.cleanupPlayer(72)
    print("[PASS] profile counters, invalid revision, non-finite balances and upgrade bounds")
end
do
    local p = player(90)
    saved.u_90 = {coins=123, receipts={old=true, b=true, unused=false},
        recentReceipts={[1]="b", [2]="a", [3]="b", [5]="new"}}
    local mixed = dp.loadPlayer(p)
    assert(table.concat(mixed.recentReceipts, ",") == "old,a,b,new")
    assert(dp.savePlayer(90) and not saved.u_90.receipts)
    dp.cleanupPlayer(90)
    dp.loadPlayer(p)
    for _, id in ipairs({"old", "a", "b", "new"}) do
        local ok, fresh = dp.grantProduct(p, id, 500, false)
        assert(ok and not fresh and dp.get(p).coins == 123)
    end
    dp.cleanupPlayer(90)
    print("[PASS] mixed legacy and recent receipts, duplicate IDs, sparse entries and reload")
end
local profile = dp.loadPlayer(a)
local initial = profile.coins
assert(not buy("") and not buy("bad", 99))
retries.u_1 = 1
assert(not buy("1") and profile.coins == initial and #profile.recentReceipts == 0)
for i=1,55 do assert(buy(tostring(i))) end
local ids = saved.u_1.recentReceipts
assert(#ids == 50 and not saved.u_1.receipts and grants == 55)
for i=1,50 do assert(ids[i] == tostring(i+5)) end
assert(saved.u_1.coins == initial + 55 * products.coins_s.coins)
assert(buy("bail", 92) and buy("bail", 92) and saved.u_1.bailCredits == 1)
dp.cleanupPlayer(1)
profile = dp.loadPlayer(a)
for _, id in ipairs(saved.u_1.recentReceipts) do assert(buy(id, if id=="bail" then 92 else 91)) end
assert(grants == 56 and profile.bailCredits == 1 and profile.coins == saved.u_1.coins)
saved.u_1.recentReceipts[1] = "other-server"
assert(buy("other-server") and not buy("stale") and grants == 56)
assert(saved.u_1.recentReceipts[1] == "other-server")
saved.u_2 = {receipts = {abc=true, xyz=true}, coins=12}
local legacy = dp.loadPlayer(b)
assert(table.find(legacy.recentReceipts, "abc") and table.find(legacy.recentReceipts, "xyz"))
assert(dp.savePlayer(2) and not saved.u_2.receipts and #saved.u_2.recentReceipts == 2)
print("[PASS] receipts: 55 purchases, 50 retained, replay after reload, bailout, write failure, legacy, stale server")

local traveler = player(6)
local progress = dp.loadPlayer(traveler)
for i=1,modules.GameConfig.DAILY_QUEST_GOAL do dp.recordOutcome(traveler, false) end
day += 1
assert(not dp.claimQuest(traveler) and progress.dailyQuestProgress == 0)
for i=1,modules.GameConfig.DAILY_QUEST_GOAL do dp.recordOutcome(traveler, false) end
assert(dp.claimQuest(traveler) and not dp.claimQuest(traveler))
day += 1
dp.recordOutcome(traveler, true)
assert(progress.dailyQuestProgress == 1 and not progress.dailyQuestClaimed)
assert(dp.savePlayer(6))
saved.u_6.coins = 9123
saved.u_6.revision += 1
dp.addCoins(traveler, 1, false)
assert(not dp.savePlayer(6) and saved.u_6.coins == 9123)
assert(not dp.grantProduct(traveler, "conflict", 500, false))
assert(not dp.canProcessPurchase(traveler))
dp.cleanupPlayer(6)
assert(dp.loadPlayer(traveler).coins == 9123, "reload latest after conflict")
print("[PASS] UTC rollover without rejoin, stale balance with unchanged receipts")

local c, d, e = player(3), player(4), player(404)
dp.loadPlayer(c)
dp.loadPlayer(d)
dp.loadPlayer(e)
dp.addCoins(c, 10, false)
dp.addCoins(e, 99, false)
latency = 1
advance(59.9)
assert(not writes.u_3)
advance(0.2)
assert(writes.u_3 == 1 and not writes.u_4 and not writes.u_404, "dirty profiles only")
dp.addCoins(c, 20, false)
advance(1)
assert(saved.u_3.coins == initial + 10 and warnings == 0, "successful in-flight snapshot")
retries.u_3 = 1
advance(60)
assert(writes.u_3 == 2 and saved.u_3.coins == initial + 10 and warnings == 1, "retry expected")
advance(60)
assert(writes.u_3 == 3 and saved.u_3.coins == initial + 30)
advance(60)
assert(writes.u_3 == 3)
print("[PASS] autosave: 60s, dirty only, concurrent change retained, failed save retried, failed read protected")

latency = 0
local prompts = 0
function market:PromptProductPurchase()
    prompts += 1
    error("checkout offline")
end
mon.handleRequest(e, "product", "coins_s")
assert(prompts == 0 and notices[#notices] == "profile_unavailable")
mon.handleRequest(d, "product", "coins_s")
assert(prompts == 1 and notices[#notices] == "purchase_unavailable")
local joining = player(15)
local result = nil
task.spawn(function()
    result = market.ProcessReceipt({PlayerId=15, ProductId=91, PurchaseId="joining"})
end)
advance(0.25)
assert(result == nil)
dp.loadPlayer(joining)
advance(0.5)
assert(result == true and saved.u_15.coins == initial + products.coins_s.coins)
player(16)
task.spawn(function()
    result = market.ProcessReceipt({PlayerId=16, ProductId=91, PurchaseId="timeout"})
end)
advance(10.5)
assert(result == false and not saved.u_16)
print("[PASS] checkout denied on failed read, prompt error handled, early receipt and timeout")
do
    local old = player(73)
    local read = store.GetAsync
    function store:GetAsync(key)
        if key == "u_73" then
            task.wait(2)
            return {coins=22}
        end
        return read(self, key)
    end
    task.spawn(dp.loadPlayer, old)
    old.Parent = nil
    dp.cleanupPlayer(73)
    store.GetAsync = read
    saved.u_73 = {coins=2300}
    local current = player(73)
    dp.loadPlayer(current)
    dp.addCoins(current, 44, false)
    advance(2.1)
    assert(dp.isLoaded(current) and not dp.isLoaded(old) and not dp.canProcessPurchase(old))
    assert(dp.get(current).coins == 2344)
    dp.cleanupPlayer(73)
    assert(saved.u_73.coins == 2344)
    print("[PASS] delayed load cannot replace a rejoined player's profile")
end
do
    local owner = player(74)
    dp.loadPlayer(owner)
    local count = 0
    local pass = modules.MonetizationConfig.GAMEPASSES.vip_chief
    pass.assetId = 123
    function market:UserOwnsGamePassAsync() return false end
    function market:PromptGamePassPurchase() count += 1 end
    mon.preloadPlayerPasses(owner)
    mon.handleRequest(owner, "gamepass", "vip_chief")
    passFinished(owner, 123, true)
    mon.handleRequest(owner, "gamepass", "vip_chief")
    assert(count == 1 and mon.hasGamepass(owner, "vip_chief"))
    owner.Parent = nil
    mon.cleanupPlayer(74)
    dp.cleanupPlayer(74)
    passFinished(owner, 123, true)
    assert(not mon.hasGamepass(owner, "vip_chief"))
    print("[PASS] no repeat prompt for owned pass or stale pass callback after leave")
end
do
    local analytics = modules.OnboardingService
    local offline, calls = true, 0
    local p = player(91)
    local progress = dp.loadPlayer(p)
    function services.AnalyticsService:LogOnboardingFunnelStepEvent(_, index)
        calls += 1
        if offline and index == 5 then error("temporary outage") end
    end
    for _, key in ipairs({"Joined", "FirstScanOrBag", "RoleChanged", "FirstUpgrade", "ShopOpened"}) do
        analytics.record(p, key)
    end
    assert(progress.onboardingSent == 4 and calls == 5)
    for i=1,10 do analytics.record(p, "ShopOpened") end
    assert(calls == 5)
    offline = false
    advance(2.1)
    assert(progress.onboardingSent == 5 and calls == 6)
    analytics.record(p, "ShopOpened")
    dp.cleanupPlayer(91)
    assert(saved.u_91.onboardingSent == 5 and calls == 6)
    local old = player(92)
    dp.loadPlayer(old)
    function services.AnalyticsService:LogOnboardingFunnelStepEvent()
        calls += 1
        error("offline")
    end
    analytics.record(old, "Joined")
    dp.cleanupPlayer(92)
    advance(23)
    assert(calls == 7 and not dp.isLoaded(old))
    print("[PASS] final onboarding step retries, no duplicate events or retries after leave")
end
dp.addCoins(c, 5, false)
retries.u_3 = 3
task.spawn(dp.cleanupPlayer, 3)
advance(4)
assert(saved.u_3.coins == initial+30)
advance(60)
assert(saved.u_3.coins == initial+35 and not dp.isLoaded(c))
latency = 1
dp.addCoins(d, 9, false)
task.spawn(dp.savePlayer, 4)
dp.addCoins(d, 1, false)
dp.addCoins(b, 11, false)
local done = false
task.spawn(function() dp.saveAllActive() done = true end)
assert(not done)
advance(1.2)
assert(not done and saved.u_4.coins == initial+9 and saved.u_2.coins == 23, "parallel save")
advance(1.1)
assert(done and saved.u_4.coins == initial+10 and writes.u_4 == 2, "in-flight shutdown")
assert(not buy("closing"))
advance(65)
assert(not next(jobs) and warnings == 2, "unexpected pending jobs or save warnings")
print("[PASS] leave retry, parallel shutdown waits for writes, autosave stopped")

-- Bảng xếp hạng thật với OrderedDataStore giả lập, có thể ngắt ghi giữa hai chu kỳ.
do
    local boards = modules.LeaderboardService
    local scores, online = {}, true
    function services.DataStoreService:GetOrderedDataStore(key)
        scores[key] = scores[key] or {}
        local values = scores[key]
        return {
            UpdateAsync = function(_, id, update)
                assert(online, "temporary outage")
                values[id] = update(values[id])
            end,
            GetSortedAsync = function()
                local page = {}
                for id, value in pairs(values) do
                    table.insert(page, {key=id, value=value})
                end
                return {GetCurrentPage = function() return page end}
            end,
        }
    end
    function players:GetNameFromUserIdAsync(id) return "P" .. id end
    local map = {Parent=true}
    function map:FindFirstChild() return self end
    local function top()
        for _, widget in ipairs(widgets) do
            if widget.Name == "Score" and widget.Parent.Name == "Rank1" then return widget.Text end
        end
        error("missing first row")
    end
    boards.init(map)
    local function points(id, value)
        local p = player(id)
        p.Name = "P" .. id
        boards.syncPlayer(p, value, 0, "OFFICER", 0, false)
    end
    points(42, 31)
    advance(60)
    boards.removePlayer(42)
    assert(top() == "31", "disconnect lost first place")
    points(41, 44)
    online = false
    boards.removePlayer(41)
    advance(60)
    online = true
    advance(60)
    assert(top() == "44", "failed to retry disconnected player")
    points(40, 51)
    online = false
    boards.removePlayer(40)
    advance(60)
    online = true
    boards.flush()
    assert(scores.AirportCustomsChaos_correctCalls_v1["40"] == 51)
    map.Parent = nil
    advance(60)
    assert(not next(jobs))
    print("[PASS] leaderboard disconnect, write outage, 60s recovery, flush and worker cleanup")
end
"""


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--luau", default=os.environ.get("LUAU_CLI") or shutil.which("luau"))
    args = parser.parse_args()
    if not args.luau:
        parser.error("Luau CLI required: pass --luau PATH or set LUAU_CLI")
    server = (ROOT / "src/server/init.server.luau").read_text(encoding="utf-8")
    bag = re.search(r'checkRateLimit\(player, "bag", ([\d.]+), (\d+)\)', server)
    if not bag:
        raise SystemExit("SubmitBag rate limit missing")
    chunks = [STUBS, f"local BAG_COOLDOWN, BAG_LIMIT = {bag[1]}, {bag[2]}"]
    for path in MODULES:
        source = (ROOT / f"src/{path}.luau").read_text(encoding="utf-8")
        chunks.append(f"modules.{Path(path).name} = (function()\n{source}\nend)()")
    chunks.append(TESTS)
    with tempfile.TemporaryDirectory(prefix="airport-fuzz-") as directory:
        script = Path(directory) / "security.luau"
        script.write_text("\n".join(chunks), encoding="utf-8")
        result = subprocess.run([args.luau, str(script)], timeout=30)
        if result.returncode:
            raise SystemExit(result.returncode)


if __name__ == "__main__":
    main()
