#!/usr/bin/env python3
"""Run the built place offline using Luau CLI. Stub physics and Roblox services."""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from test_security_fuzz import MODULES, STUBS
from verify_project import PROJECT_NAME, ROOT, extract_scripts

PLACE = ROOT / f"{PROJECT_NAME}_MVP.rbxlx"
GEOMETRY = r"""
local Vector3 = {}
local vec = {}
vec.__index = function(t,k)
 if k=="Magnitude" then return math.sqrt(t.X^2+t.Y^2+t.Z^2) end
 return vec[k]
end
function Vector3.new(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},vec) end
function vec.__add(a,b) return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function vec.__sub(a,b) return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function vec.__mul(a,b) return Vector3.new(a.X*b,a.Y*b,a.Z*b) end
function vec.__div(a,b) return a*(1/b) end
function vec:Lerp(to,t) return self+(to-self)*t end
Vector3.zero=Vector3.new()
local Color3={fromRGB=Vector3.new}
local CFrame={}
local cf={}
cf.__index=cf
function CFrame.new(x,y,z) return setmetatable({Position=if type(x)=="table" then x else Vector3.new(x,y,z)},cf) end
function CFrame.Angles() return CFrame.new() end
function cf:ToObjectSpace(b) return CFrame.new(b.Position-self.Position) end
function cf.__mul(a,b) return CFrame.new(a.Position+b.Position) end
local UDim = {new = function(scale, offset) return {Scale=scale, Offset=offset} end}
function UDim2.new(xs,xo,ys,yo) return {X=UDim.new(xs,xo), Y=UDim.new(ys,yo)} end
function UDim2.fromOffset(x,y) return UDim2.new(0,x,0,y) end
local impulses=0
local function group()
 local t={children={}}
 function t:WaitForChild(n) return assert(self.children[n],n) end
 function t:FindFirstChild(n) return self.children[n] end
 function t:GetChildren() local items={} for _,v in pairs(self.children) do table.insert(items,v) end return items end
 return t
end
local map=group()
local npc=group()
map.children.PassengerNPC=npc
local function part(parent,name,x,y,z,sx,sy,sz)
 local t=group()
 t.Name, t.Size, t.Anchored = name, Vector3.new(sx,sy,sz), true
 t.Color, t.CFrame = Vector3.zero, CFrame.new(x,y,z)
 t.AssemblyMass, t.AssemblyLinearVelocity = 2, Vector3.zero
 function t:IsA(n) return n=="BasePart" end
 function t:SetNetworkOwner(p) assert(not self.Anchored and not p) end
 function t:ApplyImpulse(v)
    assert(not self.Anchored and v.X<0 and v.Y>0)
    local seconds=(-28-self.Position.X)/(v.X/2)
    assert(math.abs(seconds-.62)<.001 or math.abs(seconds-.62/1.5)<.001)
    local dest=self.Position+v*(seconds/2)-Vector3.new(0,0.5*196.2*seconds^2,0)
    assert(math.abs(dest.Y-3.25)<.01)
    assert(math.abs(dest.X+28)<0.001 and math.abs(dest.Z+12)<0.001)
    impulses+=1
 end
 setmetatable(t,{__index=function(p,k) if k=="Position" then return p.CFrame.Position end end,
 __newindex=function(p,k,v) if k=="Position" then p.CFrame=CFrame.new(v) else rawset(p,k,v) end end})
 parent.children[name]=t
end
Enum.PartType = {Ball="Ball"}
Enum.Material = {SmoothPlastic="SmoothPlastic", Fabric="Fabric", Neon="Neon", Metal="Metal"}
services.Workspace = {Gravity=196.2}
services.BadgeService = {}
services.RunService.IsStudio = function() return true end
local list = {}
function players:GetPlayers() return list end
math.randomseed(61)
local Random = {new=function()
    return {NextInteger=function(_,a,b) return math.random(a,b) end, NextNumber=function() return math.random() end}
end}
"""

SIMULATION = r"""
local svc, dp, config = modules.CustomsRoundService, modules.DataProfileService, modules.GameConfig
local states, count, messages, frames = {}, tonumber(...), 0, 0
local function check(_, recipient, state)
    messages += 1
    local bag = state.activeCase
    local owns = not bag.isBot and bag.travelerId == recipient.UserId and state.playerData.role=="SMUGGLER"
    assert((bag.selectedIds ~= nil) == owns, "private bag ownership")
    assert(state.queuePosition <= state.queueLength and state.queueLength <= count)
    states[recipient.UserId] = state
end
dp.init()
svc.init(map, {stateSync={FireClient=check}, toastNotify={FireClient=function() end}})
for i=1,count do
    local p = player(i)
    p.Name, p.DisplayName, p.LocaleId = "P"..i, "P"..i, if i%2==1 then "en-us" else "vi-vn"
    table.insert(list,p)
    dp.loadPlayer(p)
    svc.onPlayerAdded(p)
    if i>1 then svc.handleSwitchRole(p) end
end
local officer = list[1]
local function tick(seconds)
    for _=1,math.ceil(seconds*30) do
        svc.heartbeat(1/30)
        frames += 1
    end
end
local function decide(action)
    local current = states[1].roundNumber
    svc.handleOfficerDecision(officer, action, current-1)
    assert(states[1].phase == "INSPECTION")
    svc.handleOfficerDecision(officer, action, current)
    assert(states[1].phase == "VERDICT")
    if count==3 and current==3 then
        -- 155 + 10 + 40, plus 50 for contraband, at starting reputation x1.2.
        assert(states[2].verdictBannerEn == string.format(modules.Localization.t("en","verdict_boarding"),306))
    end
    tick(5.1)
    assert(states[1].phase=="INSPECTION" and states[1].roundNumber==current+1)
end
assert(states[1].activeCase.isBot)
decide("approve")
for i=2,count do
    local p = list[i]
    local skin = config.SKINS[1+(i-2)%#config.SKINS]
    dp.addCoins(p, math.max(0, skin.price - dp.get(p).coins), false)
    dp.equipSkin(p, skin.id, "vi")
    assert(dp.get(p).equippedSkin == skin.id, "failed to equip "..skin.id)
    svc.handleSubmitBag(p, {"gold_brick", "lead_foil", "laptop"})
    svc.handleSubmitBag(p, {"bread"})
    assert(states[i].queuePosition==i-1)
end
assert(states[1].queueLength==count-1)
for i=2,count do
    decide("approve")
    local st = states[1]
    local bag = st.activeCase
    assert(bag.travelerId==i and states[i].activeCase.selectedIds[1]=="gold_brick")
    assert(map.children.SuitcaseProp.Color == config.SKINS[1+(i-2)%#config.SKINS].color)
    assert(bag.xrayEntries[1].itemId=="obscured" and bag.xrayEntries[1].foilHint=="DENSE")
    tick(0.6)
    assert(states[1].activeCase.xrayEntries == bag.xrayEntries, "reused scan")
    dp.get(officer).upgrades.hd_xray = 2
    svc.refresh(officer)
    assert(states[1].activeCase.xrayEntries[1].itemId=="gold_brick")
    assert(states[i].activeCase.xrayEntries[1].itemId=="obscured")
    dp.get(officer).upgrades.hd_xray = 0
    svc.handleInterrogation(officer,"ask",1,st.roundNumber)
    assert(states[1].activeCase.xrayEntries[1].itemId=="obscured")
    svc.handleInterrogation(list[i],"answer",2,st.roundNumber)
    assert(states[1].interrogation.mood=="NERVOUS")
end
decide("detain")
assert(states[1].activeCase.isBot)
if count==2 then
    local traveler, dest = list[2], modules.DestinationConfig
    local before = states[2].playerData
    assert(svc.isDetained(traveler))
    now += 2
    svc.handleSpecialAction(traveler,"jail_hit",1)
    assert(states[2].playerData.jailSeconds == before.jailSeconds - config.JAIL_MINI_REDUCE_SEC)
    tick(config.DETENTION_SEC - 5.1 - config.JAIL_MINI_REDUCE_SEC - 0.4)
    svc.refresh(traveler)
    assert(states[2].playerData.jailSeconds == 1)
    now += 2
    svc.handleSpecialAction(traveler,"jail_hit",1)
    assert(not svc.isDetained(traveler) and states[2].playerData.jailSeconds == 0)
    assert(states[2].playerData.reputation == before.reputation, "mini-game must not refund bail")

    while states[1].roundNumber < 2*dest.ROTATION_ROUNDS do decide("approve") end
    local selection = {"clothes", "robo_cat", "laptop", "karaoke_speaker"}
    local rank = states[2].playerData.rankIndex
    assert(states[2].destinationId == "TOKYO" and rank == 0)
    dest.pruneLockedItems(states[2].destinationId, rank, selection)
    assert(#selection == 4)
    decide("approve")
    assert(states[2].destinationId == "TROPICAL")
    svc.handleSubmitBag(traveler,selection)
    assert(states[2].queuePosition == 0)
    local earned = table.clone(selection)
    dest.pruneLockedItems(states[2].destinationId, 2, earned)
    assert(#earned == 4, "permanent rank unlocks must survive rotation")
    dest.pruneLockedItems(states[2].destinationId, rank, selection)
    assert(table.concat(selection,",") == "clothes,laptop")
    svc.handleSubmitBag(traveler,selection)
    assert(states[2].queuePosition == 1)
    print("[PASS] Jail countdown, immediate release and Tokyo to Tropical selection")

    while states[1].roundNumber < 3*dest.ROTATION_ROUNDS do decide("approve") end
    svc.handleSubmitBag(traveler,{"laptop"})
    decide("approve")
    assert(states[2].destinationId == "ROYAL_GALA" and states[2].activeCase.travelerId == 2)
    assert(config.reputationMultiplier(states[2].playerData.reputation) == 1)
    local multiplier = if states[2].flightEvent == "DOUBLE_BOUNTY" then 2 else 1
    local balance = dp.get(traveler).coins
    decide("approve")
    assert(dp.get(traveler).coins - balance == math.floor((40+40)*1.4)*multiplier, "Royal Gala reward")
    svc.handleSubmitBag(traveler,{"gold_brick"})
    decide("approve")
    assert(states[2].destinationId == "ROYAL_GALA" and states[2].activeCase.travelerId == 2)
    balance = dp.get(traveler).coins
    decide("detain")
    assert(balance - dp.get(traveler).coins == math.floor(math.floor(85*1.4)*0.5), "Royal Gala fine")
    print("[PASS] Royal Gala reward and confiscation fine")
end
if count==1 then
    svc.handleSwitchRole(officer)
    decide("approve")
    svc.handleSubmitBag(officer, {"laptop"})
    tick(config.AI_INSPECT_SEC+config.VERDICT_SEC+0.2)
    assert(states[1].activeCase.travelerId==1)
    tick(config.AI_INSPECT_SEC+0.1)
    assert(states[1].phase=="VERDICT")
end
if count==12 then
    local events, last, heap = {}, nil, gcinfo()
    local created = #widgets
    for i=1,300 do
        local st = states[1]
        if st.flightEvent then
            if last then assert(st.roundNumber-last>=4 and st.roundNumber-last<=5) end
            last = st.roundNumber
            events[st.flightEvent] = true
        end
        tick(4.1)
        decide(if i%2==0 then "approve" else "detain")
        heap = math.max(heap, gcinfo())
    end
    assert(events.DOUBLE_BOUNTY and events.RUSH_HOUR and events.STRICT_ORGANIC_BAN)
    assert(#widgets==created and impulses>=150)
    print(string.format("[PASS] 300 more rounds, 3 events, %d impulses, no new mock instances, peak sampled Luau heap %d KB",impulses,heap))
end
assert(config.aiCatchChance(0,true,0)==0.14)
assert(math.abs(config.aiCatchChance(1,true,0)-0.28)<1e-6)
assert(math.abs(config.aiCatchChance(3,true,0)-0.48)<1e-6)
assert(config.aiCatchChance(4,false,0)<=0.9 and config.aiCatchChance(1,true,5)==0.08)
print(string.format("[PASS] players=%d, ticks=%d, syncs=%d", count, frames, messages))
"""


def read_geometry() -> list[str]:
    folder = next((node for node in ET.parse(PLACE).findall("./Item[@class='Workspace']/Item[@class='Folder']")
                   if node.findtext("Properties/string[@name='Name']") == "AirportCustomsMap"), None)
    if folder is None:
        raise ValueError("Missing map")
    calls = []

    def visit(parent: ET.Element, owner: str) -> None:
        for node in parent.findall("Item"):
            name = json.dumps(node.findtext("Properties/string[@name='Name']"))
            if node.get("class") == "Model":
                visit(node, "npc")
            elif node.get("class") in ("Part", "SpawnLocation"):
                coords = [float(node.findtext(f"Properties/{prop}/{axis}"))
                          for prop in ("CoordinateFrame", "Vector3") for axis in "XYZ"]
                calls.append(f"part({owner},{name}," + ",".join(map(str, coords)) + ")")
                visit(node, f"{owner}.children[{name}]")

    visit(folder, "map")
    return calls


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--luau", default=os.environ.get("LUAU_CLI") or shutil.which("luau"))
    args = parser.parse_args()
    if not args.luau:
        parser.error("Pass --luau <path> or set LUAU_CLI")
    scripts = extract_scripts(PLACE)
    geometry = read_geometry()
    print(f"Reading {len(scripts)} scripts and {len(geometry)} parts from {PLACE.name}", flush=True)
    chunks = [STUBS, GEOMETRY, *geometry]
    for path in (*MODULES, "AchievementService", "QueueVisuals", "CustomsRoundService"):
        name = Path(path).name
        source = scripts[f"ModuleScript:{name}"]
        chunks.append(f"modules.{name}=(function()\n{source}\nend)()")
    chunks.append(SIMULATION)
    with tempfile.TemporaryDirectory(prefix="airport-play-") as directory:
        script = Path(directory) / "play.luau"
        script.write_text("\n".join(chunks), encoding="utf-8")
        for count in range(1, 13):
            subprocess.run([args.luau, str(script), "-a", str(count)], check=True, timeout=60)


if __name__ == "__main__":
    main()
