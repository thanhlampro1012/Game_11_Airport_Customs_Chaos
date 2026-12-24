#!/usr/bin/env python3
"""Kiểm định 10 lớp toàn diện cho Game 11: Airport Customs Chaos."""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "Game_11_Airport_Customs_Chaos"
REQUIRED_FILES = [
    ".luaurc", "rokit.toml", "selene.toml", "default.project.json", ".vscode/tasks.json", ".gitignore",
    "GO_LIVE.md", "src/server/OnboardingService.luau",
    "README.md", "AGENTS.md", "GDD_CHI_TIET.md", "MASTER_PROMPTS_5_PHA_ANTI_IDE.md", "QA_RELEASE_CHECKLIST.md",
    "STUDIO_COMMAND_BAR_BUILD_MAP.luau",
    f"{PROJECT_NAME}_MVP.rbxlx", f"{PROJECT_NAME}_Package.rbxmx", "sourcemap.json",
    "src/shared/GameTypes.luau", "src/shared/RemoteNames.luau", "src/shared/Localization.luau",
    "src/shared/GameConfig.luau", "src/shared/DestinationConfig.luau", "src/shared/MonetizationConfig.luau",
    "src/server/MapBuilder.luau", "src/server/QueueVisuals.luau", "src/server/SecurityGuard.luau", "src/server/DataProfileService.luau",
    "src/server/MonetizationService.luau", "src/server/CustomsRoundService.luau", "src/server/init.server.luau",
    "src/server/LeaderboardService.luau", "src/server/AchievementService.luau",
    "src/client/EffectsAndAudioController.luau", "src/client/XrayVisualizer.luau", "src/client/WorldSpectacleController.luau",
    "src/client/HudController.luau", "src/client/HudLayout.luau", "src/client/WaypointController.luau", "src/client/init.client.luau",
    "tests/run.luau",
    "tools/map_manifest.json", "tools/build_roblox_artifacts.py", "tools/verify_project.py",
    "tools/test_security_fuzz.py", "tools/test_release.py", "tools/test_comprehensive_audit.py",
    "tools/studio_probe.luau", "tools/playtest.ps1", "tools/test_playtest.py",
]


def extract_scripts(xml_path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    for item in ET.parse(xml_path).getroot().iter("Item"):
        cls = item.attrib.get("class")
        if cls in ("ModuleScript", "Script", "LocalScript"):
            props = item.find("Properties")
            if props is None:
                continue
            ne = props.find("string[@name='Name']")
            se = props.find("ProtectedString[@name='Source']")
            if ne is not None and se is not None and ne.text:
                out[f"{cls}:{ne.text}"] = se.text or ""
    return out


def _env() -> dict[str, str]:
    e = os.environ.copy()
    e["PATH"] = f"{Path.home() / '.rokit' / 'bin'}{os.pathsep}{e.get('PATH', '')}"
    return e


def require_tool(name: str, env: dict[str, str]) -> str:
    path = shutil.which(name, path=env["PATH"])
    if not path:
        raise SystemExit(f"[FAIL] Missing {name}. Run 'rokit install' and check PATH.")
    return path


def verify_landmarks(folder: ET.Element, builder: str, studio: str) -> None:
    # Enum.Material values serialized in Roblox XML.
    materials = {"SmoothPlastic": 272, "Neon": 288, "Asphalt": 1376, "Metal": 1088}
    expected = {
        "XrayConveyor": "Asphalt", "XrayGlowScreen": "Neon", "SuitcaseProp": "SmoothPlastic",
        "QueueBag1": "SmoothPlastic", "QueueBag2": "SmoothPlastic", "QueueBag3": "SmoothPlastic",
        "OfficerDesk": "SmoothPlastic", "SirenLight": "Neon", "DetainChute": "Neon",
        "BoardingGatePad": "Neon", "TerminalSpawn": "SmoothPlastic",
        "OfficerLeaderboardBoard": "Metal", "SmugglerLeaderboardBoard": "Metal",
        "OfficerBoardPost": "Metal", "SmugglerBoardPost": "Metal",
    }
    for name in ("ScanGlowLeft", "ScanGlowRight", "ScanHeader", "GateEdgeLeft", "GateEdgeRight",
                 "BoardingLight", "DeskTrim", "JailEdgeLeft", "JailEdgeRight"):
        expected[name] = "Neon"
    for name, material in expected.items():
        cls = "SpawnLocation" if name == "TerminalSpawn" else "Part"
        matches = [item for item in folder.findall("Item") if item.findtext("Properties/string[@name='Name']") == name]
        assert len(matches) == 1 and matches[0].get("class") == cls, f"Missing, duplicate or invalid {name}"
        props = matches[0].find("Properties")
        assert props is not None
        xyz = tuple(float(props.findtext(f"CoordinateFrame[@name='CFrame']/{axis}")) for axis in "XYZ")
        if name.endswith("LeaderboardBoard"):
            face = matches[0].find("Item[@class='SurfaceGui']")
            assert face is not None and face.findtext("Properties/string[@name='Name']") == "Rankings"
            assert face.findtext("Properties/token[@name='Face']") == "2"
            assert face.findtext("Properties/token[@name='SizingMode']") == "1"
            assert face.findtext("Properties/float[@name='PixelsPerStud']") == "64"
            title = face.findtext("Item[@class='TextLabel']/Properties/string[@name='Text']")
            assert title and len(title.splitlines()) == 2
            en, vi = title.splitlines()
            for source in (builder, studio):
                assert f'makeBoard(folder, "{name}", {{ titleEn = "{en}", titleVi = "{vi}" }}' in source
                assert "face.Face = Enum.NormalId.Back" in source and "face.PixelsPerStud = 64" in source
        assert props.findtext("token[@name='Material']") == str(materials[material]), f"Wrong material: {name}"
        for source in (builder, studio):
            if cls == "SpawnLocation":
                assert 'spawn.Name = "TerminalSpawn"' in source and 'Instance.new("SpawnLocation")' in source
                assert "spawn.Neutral = true" in source and f"spawn.Material = Enum.Material.{material}" in source
                pos = re.search(r"spawn\.CFrame = CFrame\.new\(([^)]+)\)", source)
            else:
                pos = re.search(rf'"{name}", Vector3\.new\([^)]+\), Vector3\.new\(([^)]+)\), Color3\.fromRGB\([^)]+\), Enum\.Material\.{material}\b', source)
            assert pos and tuple(map(float, pos[1].split(","))) == xyz, f"Position or material mismatch: {name}"


RELEASE_KEYS = {
    "GAMEPASSES": ("vip_chief", "double_coins", "xray_pro"),
    "DEV_PRODUCTS": ("coins_s", "coins_l", "bail_out"),
    "ACHIEVEMENTS": ("first_catch", "sharp_eye", "master_thief", "winning_five", "foil_expert", "terminal_tycoon"),
}


def release_errors(offers: str, config: str) -> list[str]:
    """Chỉ nhận cấu hình trực tiếp, không chạy mã Luau khi kiểm tra ID."""
    errors: list[str] = []
    comments = re.compile(r"--\[(=*)\[.*?\]\1\]|--[^\n]*", re.S)
    offers, config = (comments.sub("", text) for text in (offers, config))

    def assignments(source: str, field: str) -> int:
        # Include writes after the table, including table["field"] = value.
        target = rf"""(?:\b{field}|\[\s*["']{field}["']\s*\])"""
        return len(re.findall(rf"{target}\s*(?:[+*/-]?=)(?!=)", source))

    flag = "DEV_FREE_TEST_IN_STUDIO"
    if assignments(offers, flag) != 1 or not re.search(rf"\b{flag}\s*=\s*false\s*,", offers):
        errors.append("MonetizationConfig.luau: set DEV_FREE_TEST_IN_STUDIO = false")

    offer_count = len(RELEASE_KEYS["GAMEPASSES"]) + len(RELEASE_KEYS["DEV_PRODUCTS"])
    if assignments(offers, "assetId") != offer_count:
        errors.append("MonetizationConfig.luau: declare assetId once per offer, without overrides")
    if assignments(config, "badgeId") != len(RELEASE_KEYS["ACHIEVEMENTS"]):
        errors.append("GameConfig.luau: declare badgeId once per achievement, without overrides")

    for group, required in RELEASE_KEYS.items():
        badges = group == "ACHIEVEMENTS"
        source = config if badges else offers
        file = "GameConfig.luau" if badges else "MonetizationConfig.luau"
        field = "badgeId" if badges else "assetId"
        blocks = re.findall(rf"\b{group}\s*=\s*\{{(.*?)\}}\s*::", source, re.S)
        if len(blocks) != 1:
            errors.append(f"{file}: missing or ambiguous {group}")
            continue
        rows = re.findall(r"(?:(\w+)\s*=\s*)?\{([^{}]+)\}", blocks[0])
        seen: set[str] = set()
        ids: dict[int, str] = {}
        for outer, body in rows:
            key_field = "id" if badges else "key"
            keys = re.findall(rf'\b{key_field}\s*=\s*"([^"]+)"', body)
            name = keys[0] if len(keys) == 1 and (badges or keys[0] == outer) else ""
            if not name or name not in required or name in seen:
                errors.append(f"{file}: invalid or duplicate key in {group}: {outer or keys}")
                continue
            seen.add(name)
            values = re.findall(rf"\b{field}\s*=\s*([^,]+)", body)
            raw = values[0].strip() if len(values) == 1 else "missing/duplicate"
            if not re.fullmatch(r"[1-9][0-9]{0,15}", raw) or int(raw) > 2**53 - 1:
                errors.append(f"{file}: {group}.{name}.{field} = {raw!r}; expected a positive integer ID")
            elif int(raw) in ids:
                errors.append(f"{file}: {group}.{name} shares {field} with {ids[int(raw)]}")
            else:
                ids[int(raw)] = name
        for name in sorted(set(required) - seen):
            errors.append(f"{file}: missing {group}.{name}")
    return errors


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--release", action="store_true", help="Require LIVE configuration before the 10 checks")
    args = parser.parse_args()
    if not __debug__:
        raise SystemExit("[FAIL] Verification requires Python assertions. Disable -O and PYTHONOPTIMIZE.")
    missing = [f for f in REQUIRED_FILES if not (ROOT / f).exists()]
    assert not missing, f"Missing: {missing}"
    config = (ROOT / "src/shared/GameConfig.luau").read_text(encoding="utf-8")
    offers = (ROOT / "src/shared/MonetizationConfig.luau").read_text(encoding="utf-8")
    if args.release:
        errors = release_errors(offers, config)
        if errors:
            for error in errors:
                print(f"[FAIL] {error}")
            raise SystemExit(f"[FAIL] RELEASE BLOCKED: {len(errors)} configuration issue(s). See GO_LIVE.md.")
        print("[PASS] Release configuration: free test disabled, 6 offer IDs and 6 badge IDs")
    prompts = (ROOT / "MASTER_PROMPTS_5_PHA_ANTI_IDE.md").read_text(encoding="utf-8")
    for p in ("Prompt 0.1", "Prompt 0.2", "Prompt 1.1", "Prompt 1.2", "Prompt 2.1", "Prompt 2.2", "Prompt 3.1", "Prompt 3.2", "Prompt 4.1", "Prompt 4.2", "Prompt 5.1", "Prompt 5.2"):
        assert p in prompts, f"Missing {p}"
    print(f"[PASS] 1/10 Structure ({len(REQUIRED_FILES)} files) & 12 Master Prompts")

    forbidden = [r"(?<!task\.)\bwait\s*\(", r"(?<!task\.)\bspawn\s*\(", r"(?<!task\.)\bdelay\s*\(", r"\bBodyVelocity\b", r"\bBodyGyro\b", r":\s*any\b"]
    files = list((ROOT / "src").rglob("*.luau")) + [ROOT / "STUDIO_COMMAND_BAR_BUILD_MAP.luau", ROOT / "tools/studio_probe.luau"]
    for f in files:
        txt = f.read_text(encoding="utf-8")
        assert txt.startswith("--!strict"), f"{f.name} missing --!strict"
        for pat in forbidden:
            for ln, line in enumerate(txt.splitlines(), 1):
                assert not re.search(pat, line.split("--")[0]), f"{f.name}:{ln} forbidden {pat}"
    print(f"[PASS] 2/10 Strict Luau rules ({len(files)} files)")

    expected: dict[str, str] = {}
    for p in (ROOT / "src" / "shared").glob("*.luau"):
        expected[f"ModuleScript:{p.stem}"] = p.read_text(encoding="utf-8")
    for p in (ROOT / "src" / "server").glob("*.luau"):
        expected["Script:Server" if p.name == "init.server.luau" else f"ModuleScript:{p.stem}"] = p.read_text(encoding="utf-8")
    for p in (ROOT / "src" / "client").glob("*.luau"):
        expected["LocalScript:Client" if p.name == "init.client.luau" else f"ModuleScript:{p.stem}"] = p.read_text(encoding="utf-8")
    for lbl in (f"{PROJECT_NAME}_MVP.rbxlx", f"{PROJECT_NAME}_Package.rbxmx"):
        assert extract_scripts(ROOT / lbl) == expected, f"3-layer mismatch in {lbl}"
    assert json.loads((ROOT / "sourcemap.json").read_text(encoding="utf-8"))["name"] == PROJECT_NAME
    print(f"[PASS] 3/10 3-layer byte-for-byte sync ({len(expected)} scripts)")

    tree = ET.parse(ROOT / f"{PROJECT_NAME}_MVP.rbxlx")
    spawns = [it for it in tree.getroot().iter("Item") if it.attrib.get("class") == "SpawnLocation"]
    assert len(spawns) >= 1 and all((sp.find("Properties/bool[@name='Neutral']") is not None and sp.find("Properties/bool[@name='Neutral']").text == "true") for sp in spawns)
    builder = (ROOT / "src/server/MapBuilder.luau").read_text(encoding="utf-8")
    studio = (ROOT / "STUDIO_COMMAND_BAR_BUILD_MAP.luau").read_text(encoding="utf-8")
    parts = re.findall(r'^\s*makePart\(folder, (.+)\)$', builder, re.M)
    assert parts and sorted(parts) == sorted(re.findall(r'^makePart\(folder, (.+)\)$', studio, re.M)), "Studio map differs from MapBuilder"
    folder = next(item for item in tree.findall("./Item[@class='Workspace']/Item[@class='Folder']") if item.findtext("Properties/string[@name='Name']") == "AirportCustomsMap")
    names = [part.split('"')[1] for part in parts] + ["TerminalSpawn", "PassengerNPC"]
    assert sorted(names) == sorted(it.findtext("Properties/string[@name='Name']") for it in folder.findall("Item"))
    verify_landmarks(folder, builder, studio)
    for display_name, gui_name in (("XrayWorldScreen", "WorldXrayDisplay"), ("FlightInfoBoard", "FlightBoard")):
        panel = next(it for it in folder.findall("Item") if it.findtext("Properties/string[@name='Name']") == display_name)
        gui = panel.find("Item[@class='SurfaceGui']")
        assert gui is not None and gui.findtext("Properties/string[@name='Name']") == gui_name, f"Missing {gui_name}"
    details = re.findall(r'^\s*makePart\(bag, (.+)\)$', builder, re.M)
    assert details and details == re.findall(r'^\s*makePart\(bag, (.+)\)$', studio, re.M)
    for item in folder.findall("Item"):
        if item.findtext("Properties/string[@name='Name']") in {"SuitcaseProp", "QueueBag1", "QueueBag2", "QueueBag3"}:
            assert {child.findtext("Properties/string[@name='Name']") for child in item.findall("Item")} == {row.split('"')[1] for row in details}
    npc = next(it for it in folder.findall("Item[@class='Model']") if it.findtext("Properties/string[@name='Name']") == "PassengerNPC")
    npc_rows = re.findall(r'^\s*makePart\(npc, (.+)\)$', builder, re.M)
    assert npc_rows == re.findall(r'^makePart\(npc, (.+)\)$', studio, re.M), "Studio NPC differs from MapBuilder"
    limbs = {it.findtext("Properties/string[@name='Name']") for it in npc.findall("Item[@class='Part']")}
    assert {"Torso", "Head", "LeftArm", "RightArm", "LeftLeg", "RightLeg"} <= limbs
    assert limbs == {row.split('"')[1] for row in npc_rows}
    print("[PASS] 4/10 Map, 2 bilingual leaderboards, 4 suitcases, PassengerNPC & SpawnLocation Neutral=true")

    dp = (ROOT / "src/server/DataProfileService.luau").read_text(encoding="utf-8")
    for field in ("tbl.ownedSkins", "tbl.equippedSkin", "tbl.achievements", "tbl.recentReceipts", "tbl.receipts", "tbl.bailCredits", "tbl.upgrades", "tbl.redeemedCodes", "tbl.lastDailyDay", "tbl.dailyQuestProgress"):
        assert field in dp, f"Missing {field}"
    assert all(token in dp for token in ("RECEIPT_LIMIT = 50", "table.remove(snap.recentReceipts, 1)",
                                         "table.insert(snap.recentReceipts, purchaseId)", "table.find(p.recentReceipts, purchaseId)",
                                         "task.wait(60)", "if dirty[id] and writable[id]", "closing = true",
                                         "while pending > 0", "currentLedger(snap.recentReceipts, old, p.revision)"))
    print("[PASS] 5/10 Profile restore, 50 receipts, dirty autosave and shutdown guards")

    mon = (ROOT / "src/server/MonetizationService.luau").read_text(encoding="utf-8")
    sec = (ROOT / "src/server/SecurityGuard.luau").read_text(encoding="utf-8")
    assert "PromptGamePassPurchaseFinished" in mon and "ProcessReceipt" in mon and "assetId <= 0" in mon
    assert "sanitizeBagList" in sec and "cleanupPlayer" in sec
    svc = (ROOT / "src/server/CustomsRoundService.luau").read_text(encoding="utf-8")
    sync = svc.split("local function syncPlayer(", 1)[1].split("\nend", 1)[0]
    assert 'not currentCase.isBot and player.UserId == currentCase.travelerId and role == "SMUGGLER"' in sync
    assert "selectedIds = if ownsBag then currentCase.selectedIds else nil" in sync
    assert sync.count("currentCase.selectedIds") == 2 and sync.count("selectedIds =") == 1
    assert "xrayEntries = buildXrayEntries(currentCase.selectedIds," in sync
    assert "recentReceipts" not in sync and "receipts =" not in sync
    assert svc.count("stateSync:FireClient(") == 1 and "stateSync:FireAllClients(" not in svc
    assert "activeCase = sanitizedCase" in sync and "stateSync:FireClient(player, payload)" in sync
    assert 'itemId = if obscure then "obscured" else spec.id' in svc
    assert 'xrayTint = if obscure then "OBSCURED"' in svc
    names = (ROOT / "src/shared/RemoteNames.luau").read_text(encoding="utf-8")
    server = (ROOT / "src/server/init.server.luau").read_text(encoding="utf-8")
    client = (ROOT / "src/client/init.client.luau").read_text(encoding="utf-8")
    assert "and not (officer and canPierceFoil)" in svc and "table.clear(scans)" in svc
    verdict = svc.split("function CustomsRoundService.handleOfficerDecision", 1)[1].split("\nend", 1)[0]
    assert "phaseTimer <= 0 or round ~= roundNumber" in verdict
    assert "personalResults[player.UserId]" in svc and "table.clear(personalResults)" in svc
    assert "madeDecision =" in svc and "xrayProPass = xrayPass" in svc
    assert "decisionRaw: unknown, round: unknown" in server and 'SecurityGuard.checkRateLimit(player, "verdict"' in server
    assert "game:BindToClose(" in server and "DataProfileService.saveAllActive()" in server
    assert "SecurityGuard.sanitizeBagList(listRaw)" in server and "seen[entry]" in sec
    assert "Enum.ProductPurchaseDecision.NotProcessedYet" in mon and "if not ok or not granted" in mon
    assert 'ONBOARDING_ACTION = "OnboardingAction"' in names and "makeRemote(RemoteNames.ONBOARDING_ACTION)" in server
    assert "wr(RemoteNames.ONBOARDING_ACTION)" in client and "action: unknown, round: unknown" in server
    assert 'SecurityGuard.checkRateLimit(player, "onboarding"' in server
    assert 'INTERROGATE = "Interrogate"' in names and "makeRemote(RemoteNames.INTERROGATE)" in server
    assert "wr(RemoteNames.INTERROGATE)" in client
    assert 'SecurityGuard.checkRateLimit(player, "interrogate"' in server
    assert "action: unknown, choice: unknown, round: unknown" in server
    assert "round ~= roundNumber" in svc and "replyDeadline" in svc and "defaultReply()" in svc
    print("[PASS] 6/10 Security, interrogation, X-Ray privacy & LIVE monetization guards")

    loc = (ROOT / "src/shared/Localization.luau").read_text(encoding="utf-8")
    keys = re.findall(r"^\t([a-zA-Z0-9_]+)\s*=\s*\{", loc, re.M)
    defined = set(keys)
    assert len(keys) == len(defined), "Duplicate localization key"
    used = set()
    for f in (ROOT / "src").rglob("*.luau"):
        used.update(re.findall(r'Localization\.t\([^,]+,\s*"([^"]+)"\)', f.read_text(encoding="utf-8")))
    used.update(re.findall(r'\.notify\(\w+, "(\w+)"', mon))
    used.update(re.findall(r'notifyAll\("(\w+)"', svc))
    used.update(re.findall(r'"((?:interrogate|verdict|stamp)_\w+)"', config + svc))
    assets = {
        "SKINS": {"classic_amber", "royal_gold", "cyber_neon", "chicken_plush", "stealth_agent"},
        "ACHIEVEMENTS": set(RELEASE_KEYS["ACHIEVEMENTS"]),
    }
    for group, ids in assets.items():
        count = len(ids)
        block = config.split(f"{group} = {{", 1)[1].split("} ::", 1)[0]
        entries = re.findall(r'{ id = "([^"]+)"[^}]+}', block)
        assert set(entries) == ids and len(entries) == count and block.count("nameEn =") == block.count("nameVi =") == count
    ach = (ROOT / "src/server/AchievementService.luau").read_text(encoding="utf-8")
    assert "badgeId <= 0" in ach and "AwardBadgeAsync" in ach and "p.achievements[spec.id]" in ach
    assert ach.index("badgeId <= 0") < ach.index("pcall(") < ach.index("AwardBadgeAsync(")
    assert "BadgeService:AwardBadge(" not in ach and "AchievementService.check(" in svc
    assert "grantProduct" in mon and "bailOut" in mon and "spendBail" in svc and "act == \"skin\"" in server
    ranks = (ROOT / "src/server/LeaderboardService.luau").read_text(encoding="utf-8")
    used.update(re.findall(r'"((?:rank_|role_)\w+|vip_badge|win_streak)"', ranks))
    assert not (used - defined), f"Missing keys: {used - defined}"
    for key, body in re.findall(r'^\t(\w+)\s*=\s*\{([^}]*)\}', loc, re.M):
        translations = dict(re.findall(r'\b(en|vi)\s*=\s*"([^"]+)"', body))
        assert translations.keys() == {"en", "vi"}, f"Missing EN/VI text: {key}"
        assert all(value.strip() for value in translations.values()), f"Blank translation: {key}"
        assert re.findall(r"%[ds]", translations["en"]) == re.findall(r"%[ds]", translations["vi"]), f"Format mismatch: {key}"
    for offer in re.findall(r'\{ key = [^}]+\}', offers):
        assert all(re.search(rf'{field} = "[^"]+"', offer) for field in ("nameEn", "nameVi")), f"Missing offer translation: {offer}"
    hud = (ROOT / "src/client/HudController.luau").read_text(encoding="utf-8")
    assert "officerDecision:FireServer(decision, current.roundNumber)" in hud
    assert "codeInput:ReleaseFocus(false)" in hud and "storeOpen() and btn.Visible and btn.Active" in hud
    effects = (ROOT / "src/client/EffectsAndAudioController.luau").read_text(encoding="utf-8")
    assert "wall.CFrame ~= lastWall" in effects and "human.CameraOffset ~= lastOffset" in effects
    assert 'st.verdict == "wrong" and officer and st.madeDecision' in hud
    assert not re.search(r'showToast\(\s*["\x27]', hud), "Use localization for HUD messages"
    assert not re.search(r'\.(?:Text|PlaceholderText)\s*=\s*"[A-Za-z]', hud), "Localize HUD text"
    assert not re.search(r'mkBtn\(\w+,\s*"\w+",\s*"[^"]+"', hud), "Localize button labels"
    actions = re.search(r"local actionSize = UDim2.new\(0\.5, -(\d+), 0, (\d+)\)", hud)
    assert actions and int(actions[2]) >= 46, "Decision buttons must be at least 46px tall"
    for button in ("ApproveBtn", "DetainBtn"):
        assert any(f'"{button}"' in line and "actionSize" in line for line in hud.splitlines()), button
    assert 'Instance.new("UIGridLayout")' in hud and 'packList.AutomaticCanvasSize = Enum.AutomaticSize.Y' in hud
    assert 'badge.Name = "PickOrder"' in hud and "Enum.ApplyStrokeMode.Border" in hud
    for key in ("Q", "E", "B", "M"):
        assert re.search(rf"Enum\.KeyCode\.{key}\b", hud)
    assert "Enum.KeyCode.Tab" not in hud, "Do not hijack Roblox Tab PlayerList"
    assert "UserInputService:GetFocusedTextBox()" in hud and "keyboard:Disconnect()" in hud
    assert "helpModal" in hud and "addTextLimit" in hud
    print(f"[PASS] 7/10 {len(defined)} bilingual keys, mobile HUD, shortcuts and Help Modal verified")

    assert all(key in svc for key in ("hd_xray", "fast_stamp", "gold_luggage", "foil_pro"))
    assert "table.insert(bagQueue, bag)" in svc and "table.remove(bagQueue, 1) or generateBotCase()" in svc
    assert "table.remove(bagQueue, position)" in svc and "pendingRole" in svc and "autoDecision()" in svc
    for field in ("queueLength", "queuePosition"):
        assert field in sync and f"st.{field}" in hud
    visuals = (ROOT / "src/server/QueueVisuals.luau").read_text(encoding="utf-8")
    assert "QueueVisuals.step(dt)" in svc and "torso:ApplyImpulse(" in visuals and "boarding" in visuals
    assert "tab_skins" in hud and "tab_achievements" in hud and "skin.material" in visuals
    assert "lastUiSig" in hud
    assert all(key in ranks for key in ("GetOrderedDataStore", "GetSortedAsync(false", "correctCalls", "smuggleWins",
                                        "task.wait(60)", "pcall(refresh", "BillboardGui", "GameConfig.BOT_NAMES"))
    fallback = ranks.split("if not pcall(refresh, board) then", 1)[1].split("task.wait(60)", 1)[0]
    assert "board.store = nil" in fallback and "board.global = nil" in fallback and "render(board)" in fallback
    assert all(key in ranks for key in ("board.online", "rank_local", "rank_global", "board.pending", "PENDING_LIMIT"))
    types = (ROOT / "src/shared/GameTypes.luau").read_text(encoding="utf-8")
    events = {"DOUBLE_BOUNTY", "STRICT_ORGANIC_BAN", "RUSH_HOUR"}
    event_list = svc.split("local events:", 1)[1].splitlines()[0]
    assert set(re.findall(r'"([A-Z_]+)"', event_list)) == events
    for event in events:
        assert event in types and event in hud and f'flightEvent == "{event}"' in svc
    assert "FLIGHT_EVENT_MIN_GAP = 4" in config and "FLIGHT_EVENT_MAX_GAP = 5" in config
    assert "AI_INSPECT_SEC = 4" in config and "replyDeadline - cut" in svc
    assert "RUSH_INSPECT_SEC = 10" in config and "RUSH_SPEED = 1.5" in config
    assert "LeaderboardService.init(mapFolder)" in server and "LeaderboardService.syncPlayer(" in svc
    assert "winStreak[officer.UserId]" in svc and "winStreak[trav.UserId]" in svc
    funnel = (ROOT / "src/server/OnboardingService.luau").read_text(encoding="utf-8")
    assert "pcall(" in funnel and "AnalyticsService:LogOnboardingFunnelStepEvent(" in funnel
    assert all(f'"{step}"' in funnel and f'"{step}"' in server + svc
               for step in ("Joined", "FirstScanOrBag", "RoleChanged", "FirstUpgrade", "ShopOpened"))
    assert 'onboardingAction:FireServer("shop")' in hud and 'onboardingAction:FireServer("scan"' in hud
    print("[PASS] 8/10 Gameplay, skins, achievements, events, rankings, HUD and onboarding")

    env = _env()
    selene = require_tool("selene", env)
    r = subprocess.run([selene, "src", "STUDIO_COMMAND_BAR_BUILD_MAP.luau", "tools/studio_probe.luau"], cwd=ROOT, env=env, capture_output=True, text=True)
    results = r.stdout + "\n" + r.stderr
    assert r.returncode == 0 and not re.search(r"\b[1-9]\d* (?:warnings?|(?:parse )?errors?)\b", results), f"Selene failed:\n{results}"
    print("[PASS] 9/10 Selene lint (0 errors, 0 warnings)")

    rojo = require_tool("rojo", env)
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "check.rbxl"
        r = subprocess.run([rojo, "build", "default.project.json", "-o", str(out)], cwd=ROOT, env=env, capture_output=True, text=True)
        assert r.returncode == 0 and out.is_file() and out.stat().st_size > 0, f"Rojo failed:\n{r.stdout}\n{r.stderr}"
    print("[PASS] 10/10 Rojo build verified")

    lsp = env.get("LUAU_LSP_BIN")
    if not (lsp and Path(lsp).exists()):
        lsp = shutil.which("luau-lsp", path=env["PATH"])
    defs = env.get("LUAU_DEFS")
    if lsp and defs and Path(defs).exists():
        r = subprocess.run([lsp, "analyze", "--platform=roblox", f"--definitions={defs}", "--sourcemap=sourcemap.json", "src"],
                           cwd=ROOT, env=env, capture_output=True, text=True, encoding="utf-8")
        out = (r.stdout or "") + (r.stderr or "")
        errs = [ln for ln in out.splitlines() if re.search(r"TypeError|SyntaxError|DeprecatedApi|UnknownGlobal|Sourcemap parsing failed", ln)]
        assert not errs, "luau-lsp errors:\n" + "\n".join(errs[:40])
        print("[PASS] Extra: luau-lsp strict type check (0 errors, sourcemap synced)")
    else:
        print("[INFO] luau-lsp skipped (set LUAU_LSP_BIN & LUAU_DEFS)")

    lune = env.get("LUNE_BIN")
    if not (lune and Path(lune).exists()):
        lune = shutil.which("lune", path=env["PATH"])
    if lune and (ROOT / "tests/run.luau").exists():
        r = subprocess.run([lune, "run", "tests/run.luau"], cwd=ROOT, env=env, capture_output=True, text=True, encoding="utf-8")
        assert r.returncode == 0, f"Lune layout tests failed:\n{r.stdout}\n{r.stderr}"
        print(f"[PASS] Extra: {(r.stdout or '').strip()}")
    else:
        print("[INFO] lune skipped (set LUNE_BIN)")

    print(f"=== ALL 10/10 CHECKS PASSED: {PROJECT_NAME} ===")


if __name__ == "__main__":
    main()
