#!/usr/bin/env python3
"""Kiểm thử toàn diện tĩnh + mô phỏng cân bằng kinh tế Monte Carlo cho Game 11: Airport Customs Chaos."""
from __future__ import annotations

import json
import math
import random
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def parse_items(config_text: str) -> list[dict[str, object]]:
    block = config_text.split("ITEMS = {", 1)[1].split("\n\t},", 1)[0]
    items: list[dict[str, object]] = []
    for m in re.finditer(r"\{([^{}]+)\}", block):
        body = m.group(1)
        id_m = re.search(r'id\s*=\s*"([^"]+)"', body)
        rank_m = re.search(r"unlockRank\s*=\s*(\d+)", body)
        contra_m = re.search(r"contraband\s*=\s*(true|false)", body)
        tint_m = re.search(r'xrayTint\s*=\s*"([^"]+)"', body)
        rew_m = re.search(r"reward\s*=\s*(\d+)", body)
        pen_m = re.search(r"penalty\s*=\s*(\d+)", body)
        assert id_m and rank_m and contra_m and tint_m and rew_m and pen_m, f"Incomplete item: {body}"
        items.append({
            "id": id_m.group(1),
            "unlockRank": int(rank_m.group(1)),
            "contraband": contra_m.group(1) == "true",
            "xrayTint": tint_m.group(1),
            "reward": int(rew_m.group(1)),
            "penalty": int(pen_m.group(1)),
        })
    return items


def calc_total_sinks(config_text: str) -> int:
    total = 0
    for table_name in ("SKINS", "STAMPS", "STICKERS"):
        block = config_text.split(f"{table_name} = {{", 1)[1].split("} ::", 1)[0]
        for p in re.findall(r"price\s*=\s*(\d+)", block):
            total += int(p)
    upg_block = config_text.split("F2P_UPGRADES = {", 1)[1].split("\n\t},", 1)[0]
    for base_s, step_s, max_s in re.findall(r"baseCost\s*=\s*(\d+),\s*stepCost\s*=\s*(\d+),\s*maxLevel\s*=\s*(\d+)", upg_block):
        base, step, mx = int(base_s), int(step_s), int(max_s)
        total += sum(base + lvl * step for lvl in range(mx))
    return total


def audit_static_contracts() -> None:
    config = (ROOT / "src/shared/GameConfig.luau").read_text(encoding="utf-8")
    svc = (ROOT / "src/server/CustomsRoundService.luau").read_text(encoding="utf-8")
    dp = (ROOT / "src/server/DataProfileService.luau").read_text(encoding="utf-8")
    hud = (ROOT / "src/client/HudController.luau").read_text(encoding="utf-8")
    dest = (ROOT / "src/shared/DestinationConfig.luau").read_text(encoding="utf-8")
    manifest = json.loads((ROOT / "tools/map_manifest.json").read_text(encoding="utf-8"))

    # 1. Không còn dead mechanics
    assert "penaltySum += spec.penalty" in svc and "CONFISCATION_FINE_RATE" in svc, "Item penalties must be active"
    assert "reputationMultiplier" in config and "reputationMultiplier" in svc, "Reputation multiplier must be active"
    assert "FULL_AUTOFOCUS_LEVEL = 5" in config, "hd_xray Lv.5 must have unique effect"
    assert "FAST_STAMP_SEC" in config and "hdLvl >= 3" in svc and "scanTimeLeft >= GameConfig.XRAY_CONTRAST.FAST_STAMP_SEC" in svc, "hd_xray Lv.3 must snapshot scanTimeLeft before phaseTimer reset"
    assert "k9OrganicHint == true" in hud and "destSpec.code" in hud, "Duty Officer K9 alert and Destination HUD tag must display"
    assert "BAND_ICON_LEVEL" in config and "config.BAND_ICON_LEVEL" in hud, "hd_xray Lv.4 must have unique effect"
    assert "hdLevel > foilLvl" in svc, "foil_pro must counter hd_xray in PvP"
    assert "DestinationConfig.isItemUnlocked" in svc and "DestinationConfig.isItemUnlocked" in hud and "DestinationConfig.pruneLockedItems" in hud, "Item unlockRank must be enforced on server and client"

    # 2. Lead Foil Decoy Bluffing hoạt động cho cả đồ hợp pháp
    assert "Decoy Bluffing" in svc and "legalSlots" in svc and "MAX_FOIL_OBSCURED" in svc

    # 3. Multiplayer / UX / Safety fixes
    assert "SetNetworkOwner(nil)" in svc and "SetNetworkOwner(player)" in svc, "Real player impulse must manage NetworkOwnership"
    assert "JAIL_FLIGHT_SEC" in svc and "JAIL_FLIGHT_SEC = 0.72" in config
    assert "dutyOfficerId" in svc and "pairWrongApprovals" in svc, "Duty rotation and anti-win-trade must exist"
    assert "ContextActionService" not in hud and "Enum.KeyCode.Tab" not in hud, "HUD must not hijack Tab"
    assert 'st.roundNumber' in hud.split("local sig = \"OFF|\"", 1)[1].splitlines()[0], "lastUiSig must include roundNumber"
    assert "hasSaveWarning" in dp and "saveWarning = DataProfileService.hasSaveWarning" in svc and "saveBanner.Visible" in hud

    # 4. Giai đoạn 2–3 completeness
    for key in ("STANDARD", "TOKYO", "TROPICAL", "ROYAL_GALA", "TOY_FAIR"):
        assert f'id = "{key}"' in dest, f"Missing destination {key}"
    assert "k9_sniff" in svc and "jail_hit" in svc, "K9 and jail mini-game handlers missing"
    assert "equipStamp" in dp and "equipSticker" in dp and "claimSeasonTier" in dp
    assert "WorldSpectacleController.updateDisplays" in hud and "WorldSpectacleController.spawnContrabandPop" in hud
    assert "XrayVisualizer.render" in hud

    # 5. Map manifest parity with .rbxlx
    place = ET.parse(ROOT / "Game_11_Airport_Customs_Chaos_MVP.rbxlx")
    folder = next(it for it in place.findall("./Item[@class='Workspace']/Item[@class='Folder']") if it.findtext("Properties/string[@name='Name']") == manifest["folderName"])
    xml_names = {it.findtext("Properties/string[@name='Name']") for it in folder.findall("Item")}
    expected_names = {p["name"] for p in manifest["parts"]} | {manifest["spawn"]["name"], "PassengerNPC"}
    assert xml_names == expected_names, f"Manifest mismatch: {xml_names ^ expected_names}"

    # 6. Check client modules localization hygiene
    for client_file in (ROOT / "src/client").glob("*.luau"):
        text = client_file.read_text(encoding="utf-8")
        assert not re.search(r'\.(?:Text|PlaceholderText)\s*=\s*"[A-Za-z]', text), f"Hardcoded text in {client_file.name}"
    print("[PASS] Static contract audit: gameplay hooks, HUD localization and top-level map names checked")


def catch_chance(banned_count: int, foil: bool) -> float:
    # GameConfig.aiCatchChance với foil_pro cấp 0.
    if banned_count == 0:
        return 0.14
    return min(0.90, (0.28 if foil else 0.62) + (banned_count - 1) * 0.10)


def audit_economy_monte_carlo() -> None:
    assert catch_chance(0, True) == catch_chance(0, False) == 0.14
    assert math.isclose(catch_chance(3, True), 0.48)
    config = (ROOT / "src/shared/GameConfig.luau").read_text(encoding="utf-8")
    items = parse_items(config)
    assert len(items) == 14, f"Expected 14 items, got {len(items)}"
    total_sink = calc_total_sinks(config)
    assert total_sink >= 25000, f"Coin sink too small ({total_sink} < 25000)"

    destinations = (ROOT / "src/shared/DestinationConfig.luau").read_text(encoding="utf-8")
    rotation = int(re.search(r"ROTATION_ROUNDS\s*=\s*(\d+)", destinations)[1])
    rules = {}
    for name, block in re.findall(r'id = "([A-Z_]+)",(.*?)\n\t\},', destinations, re.S):
        rules[name] = {
            "unlock": set(re.findall(r'"(\w+)"', block.split("unlockItems = {")[1].split("}")[0])),
            "banOrganic": "banOrganicExceptClothes = true" in block,
            **{key: float(value) for key, value in re.findall(r"(\w+Mult) = ([\d.]+)", block)},
        }
    names = list(rules)
    assert len(names) == 5 and rotation > 0
    constants = {k: float(v) for k, v in re.findall(r"\b([A-Z_]+)\s*=\s*([\d.]+)", config)}
    rep_rules = config.split("function GameConfig.reputationMultiplier", 1)[1].split("\nend", 1)[0]
    steps = re.findall(r"rep >= (\d+) then\s+return ([\d.]+)", rep_rules)
    floor_mult = float(rep_rules.rsplit("return", 1)[1])
    rep_mult = next((float(m) for minimum, m in steps if constants["STARTING_REPUTATION"] >= int(minimum)), floor_mult)

    # Mỗi mẫu là một lượt độc lập ở rank 0, không nâng cấp, không pass.
    # Chọn đồ lúc gửi, áp dụng luật thưởng/phạt lúc soi ở lượt kế tiếp.
    rng = random.Random(2026)
    rounds = 10000
    gap = (int(constants["FLIGHT_EVENT_MIN_GAP"]), int(constants["FLIGHT_EVENT_MAX_GAP"]))
    next_event = rng.randint(*gap)
    smuggler = officer = 0
    def destination(turn: int) -> str:
        return names[(max(0, turn - 1) // rotation) % len(names)]

    def bounty(base: float, rule: dict, event: str | None) -> int:
        return math.floor(base * rep_mult * rule["rewardMult"]) * (2 if event == "DOUBLE_BOUNTY" else 1)

    for turn in range(1, rounds + 1):
        rule = rules[destination(turn)]
        previous = rules[destination(turn - 1)]
        event = None
        if turn == next_event:
            event = rng.choice(("DOUBLE_BOUNTY", "STRICT_ORGANIC_BAN", "RUSH_HOUR"))
            next_event += rng.randint(*gap)

        banned_ids = {it["id"] for it in items if it["contraband"] or (
            it["xrayTint"] == "ORGANIC" and (
                event == "STRICT_ORGANIC_BAN" or (rule["banOrganic"] and it["id"] != "clothes")
            )
        )}
        bag = rng.sample([it for it in items if it["unlockRank"] == 0 or it["id"] in previous["unlock"]], 3)
        illegal = [it for it in bag if it["id"] in banned_ids]
        foil = any(it["id"] == "lead_foil" for it in bag)
        if rng.random() < catch_chance(len(illegal), foil):
            if illegal:
                penalty = math.floor(sum(int(it["penalty"]) for it in illegal) * rule["penaltyMult"])
                smuggler -= min(int(constants["STARTING_COINS"]), math.floor(penalty * constants["CONFISCATION_FINE_RATE"]))
            else:
                smuggler += 80  # Bồi thường không qua awardBounty.
        else:
            value = sum(
                math.floor(int(it["reward"]) * (rule["toyCleanMult"] if it["id"] in ("toy_clock", "plush_chicken") else 1))
                for it in bag
            )
            smuggler += bounty(value + (constants["SMUGGLE_CLEAN_BONUS"] if illegal else 40), rule, event)

        # Bot mang tối đa một món cấm. Giả định Hải Quan quyết định đúng 70%.
        if rng.random() < 0.70:
            if rng.random() < 0.58:
                item = rng.choice([it for it in items if it["id"] in banned_ids])
                bonus = 1.0
                if item["xrayTint"] == "METAL":
                    bonus = rule["electronicsBonusMult"]
                elif item["xrayTint"] == "ORGANIC":
                    bonus = rule["organicCatchBonusMult"]
                if item["id"] in ("tick_clock", "chicken"):
                    bonus = max(bonus, rule["toyRealCatchMult"])
                officer += bounty(constants["CORRECT_DETAIN_REWARD"] * bonus, rule, event)
            else:
                officer += bounty(constants["CORRECT_APPROVE_REWARD"], rule, event)

    ev_new_smuggler = smuggler / rounds
    ev_officer = officer / rounds
    assert ev_new_smuggler > 0 and ev_officer > 0, "Both roles must have positive EV"
    assert ev_new_smuggler < ev_officer * 2.2, f"Smuggler EV ({ev_new_smuggler:.1f}) too skewed vs Officer ({ev_officer:.1f})"
    print(f"[PASS] Economy Monte Carlo (10,000 rounds): New Smuggler EV={ev_new_smuggler:.1f}, Officer EV={ev_officer:.1f}, Total Sink={total_sink:,} Coins")


def main() -> None:
    audit_static_contracts()
    audit_economy_monte_carlo()
    print("=== COMPREHENSIVE AUDIT PASSED ===")


if __name__ == "__main__":
    main()
