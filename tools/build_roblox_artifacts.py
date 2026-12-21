#!/usr/bin/env python3
"""Biên dịch đồng bộ 3 lớp chuẩn Rojo 7.4.4 cho Game 11: Airport Customs Chaos."""
from __future__ import annotations

import json
from pathlib import Path
from xml.sax.saxutils import escape

PROJECT_ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = PROJECT_ROOT / "src"
PROJECT_NAME = "Game_11_Airport_Customs_Chaos"
RBXLX_OUT = PROJECT_ROOT / f"{PROJECT_NAME}_MVP.rbxlx"
RBXMX_OUT = PROJECT_ROOT / f"{PROJECT_NAME}_Package.rbxmx"
SOURCEMAP_OUT = PROJECT_ROOT / "sourcemap.json"


class RefGen:
    def __init__(self) -> None:
        self._n = 0

    def next(self) -> str:
        self._n += 1
        return f"RBX11{self._n:05d}"


def cdata(raw: str) -> str:
    return f"<![CDATA[{raw.replace(']]>', ']]]]><![CDATA[>')}]]>"


def rgb_f(r: int, g: int, b: int) -> tuple[float, float, float]:
    return (round(r / 255.0, 6), round(g / 255.0, 6), round(b / 255.0, 6))


MAT = {"SmoothPlastic": 272, "Neon": 288, "Marble": 784, "Concrete": 816, "Metal": 1088, "Glass": 1568, "Asphalt": 1376}


def part_xml(ref: RefGen, cls: str, name: str, size: tuple[float, float, float], pos: tuple[float, float, float], rgb: tuple[int, int, int], mat: str = "SmoothPlastic", collide: bool = True, transp: float = 0.0) -> str:
    cr, cg, cb = rgb_f(*rgb)
    details = ""
    if name in ("OfficerLeaderboardBoard", "SmugglerLeaderboardBoard"):
        title_en, title_vi, accent = (
            ("TOP CUSTOMS OFFICERS", "TOP HẢI QUAN XUẤT SẮC", (103, 232, 249))
            if name == "OfficerLeaderboardBoard" else ("SMUGGLING KINGS", "VUA BUÔN LẬU", (251, 191, 36))
        )
        r, g, b = rgb_f(*accent)
        details = f"""      <Item class="SurfaceGui" referent="{ref.next()}"><Properties>
        <string name="Name">Rankings</string><token name="Face">2</token><token name="SizingMode">1</token>
        <float name="PixelsPerStud">64</float><float name="LightInfluence">0</float></Properties>
        <Item class="TextLabel" referent="{ref.next()}"><Properties>
          <string name="Name">Title</string><string name="Text">{escape(title_en)}&#10;{escape(title_vi)}</string>
          <UDim2 name="Size"><XS>1</XS><XO>0</XO><YS>0.16</YS><YO>0</YO></UDim2>
          <Color3 name="BackgroundColor3"><R>{r}</R><G>{g}</G><B>{b}</B></Color3>
          <Color3 name="TextColor3"><R>0.035294</R><G>0.078431</G><B>0.152941</B></Color3>
          <token name="Font">19</token><bool name="TextScaled">true</bool>
        </Properties></Item>
      </Item>
"""
    if name in ("SuitcaseProp", "QueueBag1", "QueueBag2", "QueueBag3"):
        for label, dimensions, offset, color in (
            ("BandLeft", (0.18, 2.24, 1.85), (-1.04, 0, 0), (30, 41, 59)),
            ("BandRight", (0.18, 2.24, 1.85), (1.04, 0, 0), (30, 41, 59)),
            ("Handle", (0.98, 0.14, 0.23), (0, 1.53, 0), (30, 41, 59)),
            ("PostLeft", (0.12, 0.44, 0.14), (-0.39, 1.32, 0), (203, 213, 225)),
            ("PostRight", (0.12, 0.44, 0.14), (0.39, 1.32, 0), (203, 213, 225)),
            ("Ticket", (0.46, 0.58, 0.06), (0.62, 0.5, 0.92), (254, 249, 195)),
        ):
            center = (pos[0] + offset[0], pos[1] + offset[1], pos[2] + offset[2])
            details += part_xml(ref, "Part", label, dimensions, center, color, collide=False)
    spawn_tags = '\n        <bool name="Neutral">true</bool><bool name="Enabled">true</bool>' if cls == "SpawnLocation" else ""
    return f"""    <Item class="{cls}" referent="{ref.next()}">
      <Properties>
        <string name="Name">{escape(name)}</string>
        <bool name="Anchored">true</bool>
        <bool name="CanCollide">{'true' if collide else 'false'}</bool>
        <float name="Transparency">{transp:.3f}</float>
        <token name="Material">{MAT[mat]}</token>{spawn_tags}
        <token name="TopSurface">0</token><token name="BottomSurface">0</token>
        <Color3 name="Color"><R>{cr}</R><G>{cg}</G><B>{cb}</B></Color3>
        <Vector3 name="size"><X>{size[0]:.3f}</X><Y>{size[1]:.3f}</Y><Z>{size[2]:.3f}</Z></Vector3>
        <CoordinateFrame name="CFrame"><X>{pos[0]:.3f}</X><Y>{pos[1]:.3f}</Y><Z>{pos[2]:.3f}</Z><R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12><R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>
      </Properties>
{details}    </Item>
"""


def script_xml(ref: RefGen, cls: str, name: str, src: str, children: str = "") -> str:
    return f"""    <Item class="{cls}" referent="{ref.next()}">
      <Properties><string name="Name">{escape(name)}</string><ProtectedString name="Source">{cdata(src)}</ProtectedString></Properties>
{children}    </Item>
"""


def build_map(ref: RefGen) -> str:
    parts = [
        part_xml(ref, "Part", "TerminalFloor", (84, 1, 64), (0, -0.5, 0), (226, 232, 240), "Marble"),
        part_xml(ref, "Part", "BackWall", (84, 18, 2), (0, 9, -31), (148, 163, 184), "Concrete"),
        part_xml(ref, "Part", "OfficerLeaderboardBoard", (20, 12, 0.8), (-16, 10.5, -29.6), (9, 20, 39), "Metal"),
        part_xml(ref, "Part", "SmugglerLeaderboardBoard", (20, 12, 0.8), (16, 10.5, -29.6), (9, 20, 39), "Metal"),
        part_xml(ref, "Part", "OfficerBoardPost", (2, 4.5, 0.8), (-16, 2.25, -29.6), (51, 65, 85), "Metal"),
        part_xml(ref, "Part", "SmugglerBoardPost", (2, 4.5, 0.8), (16, 2.25, -29.6), (51, 65, 85), "Metal"),
        part_xml(ref, "Part", "LeftWall", (2, 18, 64), (-41, 9, 0), (186, 230, 253), "Glass", True, 0.45),
        part_xml(ref, "Part", "RightWall", (2, 18, 64), (41, 9, 0), (186, 230, 253), "Glass", True, 0.45),
        part_xml(ref, "Part", "ScanGlowLeft", (0.36, 7.8, 0.14), (-5.32, 5.3, -5.69), (34, 211, 238), "Neon", False),
        part_xml(ref, "Part", "BeltTrimLeft", (21.8, 0.16, 0.12), (-11, 0.95, -0.44), (251, 191, 36), "Neon", False),
        part_xml(ref, "Part", "EntranceLaneLeft", (0.32, 0.05, 22), (-8.4, 0.03, 15), (21, 42, 67), "SmoothPlastic", False),
        part_xml(ref, "Part", "EntryBeaconLeft", (0.32, 0.06, 3), (-8.4, 0.04, 2.5), (34, 211, 238), "Neon", False),
        part_xml(ref, "Part", "BoardingPillarLeft", (0.95, 8.75, 1.8), (21.5, 4.375, -18), (21, 42, 67), "Metal", False),
        part_xml(ref, "Part", "GateEdgeLeft", (0.38, 8.6, 0.12), (21.5, 4.3, -17.03), (74, 222, 128), "Neon", False),
        part_xml(ref, "Part", "JailEdgeLeft", (0.34, 10, 0.9), (-35.22, 5, -18), (251, 113, 133), "Neon", False),
        part_xml(ref, "Part", "WindowBeamLeft", (0.45, 1.1, 62), (-39.78, 17.45, 1), (21, 42, 67), "Metal", False),
        part_xml(ref, "Part", "WindowPostLeft1", (0.42, 17, 0.56), (-39.8, 8.5, -18), (148, 176, 193), "Metal", False),
        part_xml(ref, "Part", "WindowPostLeft2", (0.42, 17, 0.56), (-39.8, 8.5, 0), (148, 176, 193), "Metal", False),
        part_xml(ref, "Part", "WindowPostLeft3", (0.42, 17, 0.56), (-39.8, 8.5, 18), (148, 176, 193), "Metal", False),
        part_xml(ref, "Part", "ScanGlowRight", (0.36, 7.8, 0.14), (5.32, 5.3, -5.69), (34, 211, 238), "Neon", False),
        part_xml(ref, "Part", "BeltTrimRight", (21.8, 0.16, 0.12), (11, 0.95, -0.44), (251, 191, 36), "Neon", False),
        part_xml(ref, "Part", "EntranceLaneRight", (0.32, 0.05, 22), (8.4, 0.03, 15), (21, 42, 67), "SmoothPlastic", False),
        part_xml(ref, "Part", "EntryBeaconRight", (0.32, 0.06, 3), (8.4, 0.04, 2.5), (34, 211, 238), "Neon", False),
        part_xml(ref, "Part", "BoardingPillarRight", (0.95, 8.75, 1.8), (34.5, 4.375, -18), (21, 42, 67), "Metal", False),
        part_xml(ref, "Part", "GateEdgeRight", (0.38, 8.6, 0.12), (34.5, 4.3, -17.03), (74, 222, 128), "Neon", False),
        part_xml(ref, "Part", "JailEdgeRight", (0.34, 10, 0.9), (-20.78, 5, -18), (251, 113, 133), "Neon", False),
        part_xml(ref, "Part", "WindowBeamRight", (0.45, 1.1, 62), (39.78, 17.45, 1), (21, 42, 67), "Metal", False),
        part_xml(ref, "Part", "WindowPostRight1", (0.42, 17, 0.56), (39.8, 8.5, -18), (148, 176, 193), "Metal", False),
        part_xml(ref, "Part", "WindowPostRight2", (0.42, 17, 0.56), (39.8, 8.5, 0), (148, 176, 193), "Metal", False),
        part_xml(ref, "Part", "WindowPostRight3", (0.42, 17, 0.56), (39.8, 8.5, 18), (148, 176, 193), "Metal", False),
        part_xml(ref, "Part", "ScanHeader", (13.8, 0.32, 0.16), (0, 9.94, 0.09), (34, 211, 238), "Neon", False),
        part_xml(ref, "Part", "DeskTop", (14.6, 0.24, 4.5), (0, 3.62, 10), (21, 42, 67), "Metal", False),
        part_xml(ref, "Part", "DeskTrim", (13.2, 0.17, 0.1), (0, 3.07, 12.06), (34, 211, 238), "Neon", False),
        part_xml(ref, "Part", "BackWallFascia", (80, 1.3, 0.6), (0, 17.3, -29.64), (21, 42, 67), "Metal", False),
        part_xml(ref, "Part", "BoardingLight", (12, 0.32, 0.14), (28, 9.45, -16.92), (74, 222, 128), "Neon", False),
        part_xml(ref, "Part", "JailHeader", (14.8, 0.65, 1.35), (-28, 10.35, -18), (21, 42, 67), "Metal", False),
        part_xml(ref, "Part", "XrayConveyor", (44, 1.4, 7), (0, 0.7, -4), (30, 41, 59), "Asphalt"),
        part_xml(ref, "Part", "XrayArchLeft", (2, 10, 1.4), (-6, 5, -6.5), (51, 65, 85), "Metal"),
        part_xml(ref, "Part", "XrayArchRight", (2, 10, 1.4), (6, 5, -6.5), (51, 65, 85), "Metal"),
        part_xml(ref, "Part", "XrayArchTop", (15, 2.5, 8), (0, 10.5, -4), (51, 65, 85), "Metal"),
        part_xml(ref, "Part", "XrayGlowScreen", (8.5, 6.5, 0.6), (0, 5.2, -4), (56, 189, 248), "Neon", False, 0.55),
        part_xml(ref, "Part", "SuitcaseProp", (3.4, 2.2, 1.8), (-5, 2.5, -4), (245, 158, 11), "SmoothPlastic", False),
        part_xml(ref, "Part", "QueueBag1", (3.4, 2.2, 1.8), (-10, 2.5, -4), (14, 165, 233), "SmoothPlastic", False),
        part_xml(ref, "Part", "QueueBag2", (3.4, 2.2, 1.8), (-15, 2.5, -4), (225, 65, 110), "SmoothPlastic", False),
        part_xml(ref, "Part", "QueueBag3", (3.4, 2.2, 1.8), (-20, 2.5, -4), (20, 184, 166), "SmoothPlastic", False),
        part_xml(ref, "Part", "OfficerDesk", (14, 3.5, 4), (0, 1.75, 10), (30, 58, 138), "SmoothPlastic"),
        part_xml(ref, "Part", "SirenLight", (2, 1.4, 2), (0, 12.2, -4), (239, 68, 68), "Neon", False, 0.5),
        part_xml(ref, "Part", "DetainChute", (14, 0.6, 8), (-28, 0.3, -12), (220, 38, 38), "Neon", False, 0.35),
        part_xml(ref, "Part", "JailGlassWall", (14, 10, 0.8), (-28, 5, -18), (248, 113, 113), "Glass", True, 0.55),
        part_xml(ref, "Part", "BoardingGatePad", (14, 0.6, 8), (28, 0.3, -12), (34, 197, 94), "Neon", False, 0.35),
        part_xml(ref, "Part", "BoardingArch", (14, 2.5, 2), (28, 10, -18), (22, 163, 74), "Metal"),
        part_xml(ref, "SpawnLocation", "TerminalSpawn", (8, 1, 8), (0, 0.5, 22), (14, 165, 233), "SmoothPlastic"),
    ]
    passenger = [
        part_xml(ref, "Part", "Torso", (1.8, 1.9, 1), (2.8, 2.65, 3), (14, 116, 144), "SmoothPlastic", False),
        part_xml(ref, "Part", "Head", (1.42, 1.35, 1.24), (2.8, 4.275, 3), (241, 183, 129), "SmoothPlastic", False),
        part_xml(ref, "Part", "Cap", (1.58, 0.42, 1.46), (2.8, 4.97, 3), (30, 41, 59), "SmoothPlastic", False),
        part_xml(ref, "Part", "Visor", (1.62, 0.13, 0.6), (2.8, 4.78, 2.15), (251, 146, 60), "SmoothPlastic", False),
        part_xml(ref, "Part", "LeftEye", (0.15, 0.19, 0.08), (2.52, 4.31, 2.37), (30, 41, 59), "SmoothPlastic", False),
        part_xml(ref, "Part", "RightEye", (0.15, 0.19, 0.08), (3.08, 4.31, 2.37), (30, 41, 59), "SmoothPlastic", False),
        part_xml(ref, "Part", "Smile", (0.38, 0.08, 0.08), (2.8, 3.98, 2.37), (120, 53, 15), "SmoothPlastic", False),
        part_xml(ref, "Part", "Backpack", (1.48, 1.6, 0.52), (2.8, 2.72, 3.73), (249, 115, 22), "SmoothPlastic", False),
        part_xml(ref, "Part", "LeftArm", (0.52, 1.75, 0.75), (1.6, 2.68, 3), (241, 183, 129), "SmoothPlastic", False),
        part_xml(ref, "Part", "RightArm", (0.52, 1.75, 0.75), (4, 2.68, 3), (241, 183, 129), "SmoothPlastic", False),
        part_xml(ref, "Part", "LeftLeg", (0.77, 1.7, 0.85), (2.34, 0.85, 3), (30, 41, 59), "SmoothPlastic", False),
        part_xml(ref, "Part", "RightLeg", (0.77, 1.7, 0.85), (3.26, 0.85, 3), (30, 41, 59), "SmoothPlastic", False),
    ]
    parts.append(f'    <Item class="Model" referent="{ref.next()}"><Properties><string name="Name">PassengerNPC</string></Properties>\n{"".join(passenger)}    </Item>\n')
    return f"""    <Item class="Folder" referent="{ref.next()}"><Properties><string name="Name">AirportCustomsMap</string></Properties>\n{''.join(parts)}    </Item>\n"""


def code_sections(ref: RefGen) -> tuple[str, str, str]:
    sh_items = "".join(script_xml(ref, "ModuleScript", p.stem, p.read_text(encoding="utf-8")) for p in sorted((SRC_DIR / "shared").glob("*.luau")))
    sh = f"""    <Item class="Folder" referent="{ref.next()}"><Properties><string name="Name">Shared</string></Properties>\n{sh_items}    </Item>\n"""
    sv_init = (SRC_DIR / "server" / "init.server.luau").read_text(encoding="utf-8")
    sv_ch = "".join(script_xml(ref, "ModuleScript", p.stem, p.read_text(encoding="utf-8")) for p in sorted((SRC_DIR / "server").glob("*.luau")) if p.name != "init.server.luau")
    sv = script_xml(ref, "Script", "Server", sv_init, sv_ch)
    cl_init = (SRC_DIR / "client" / "init.client.luau").read_text(encoding="utf-8")
    cl_ch = "".join(script_xml(ref, "ModuleScript", p.stem, p.read_text(encoding="utf-8")) for p in sorted((SRC_DIR / "client").glob("*.luau")) if p.name != "init.client.luau")
    cl = script_xml(ref, "LocalScript", "Client", cl_init, cl_ch)
    return sh, sv, cl


def main() -> None:
    r1 = RefGen()
    map_xml = build_map(r1)
    sh1, sv1, cl1 = code_sections(r1)
    RBXLX_OUT.write_text(f"""<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
  <External>null</External><External>nil</External>
  <Item class="Workspace" referent="{r1.next()}"><Properties><string name="Name">Workspace</string><float name="Gravity">196.2</float></Properties>\n{map_xml}  </Item>
  <Item class="Lighting" referent="{r1.next()}"><Properties>
    <string name="Name">Lighting</string><float name="Brightness">2.6</float><float name="ClockTime">13.5</float>
    <Color3 name="Ambient"><R>0.627451</R><G>0.686275</G><B>0.764706</B></Color3>
    <Color3 name="OutdoorAmbient"><R>0.745098</R><G>0.803922</G><B>0.882353</B></Color3>
  </Properties></Item>
  <Item class="ReplicatedStorage" referent="{r1.next()}"><Properties><string name="Name">ReplicatedStorage</string></Properties>\n{sh1}  </Item>
  <Item class="ServerScriptService" referent="{r1.next()}"><Properties><string name="Name">ServerScriptService</string></Properties>\n{sv1}  </Item>
  <Item class="StarterPlayer" referent="{r1.next()}"><Properties><string name="Name">StarterPlayer</string></Properties><Item class="StarterPlayerScripts" referent="{r1.next()}"><Properties><string name="Name">StarterPlayerScripts</string></Properties>\n{cl1}    </Item></Item>
</roblox>\n""", encoding="utf-8")

    r2 = RefGen()
    sh2, sv2, cl2 = code_sections(r2)
    RBXMX_OUT.write_text(f"""<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
  <External>null</External><External>nil</External>
  <Item class="Folder" referent="{r2.next()}"><Properties><string name="Name">{PROJECT_NAME}_Package</string></Properties>\n{sh2}{sv2}{cl2}  </Item>
</roblox>\n""", encoding="utf-8")

    SOURCEMAP_OUT.write_text(json.dumps({
        "name": PROJECT_NAME,
        "className": "DataModel",
        "children": [
            {"name": "ReplicatedStorage", "className": "ReplicatedStorage", "children": [{"name": "Shared", "className": "Folder", "filePaths": ["src/shared"], "children": [{"name": p.stem, "className": "ModuleScript", "filePaths": [f"src/shared/{p.name}"]} for p in sorted((SRC_DIR / "shared").glob("*.luau"))]}]},
            {"name": "ServerScriptService", "className": "ServerScriptService", "children": [{"name": "Server", "className": "Script", "filePaths": ["src/server", "src/server/init.server.luau"], "children": [{"name": p.stem, "className": "ModuleScript", "filePaths": [f"src/server/{p.name}"]} for p in sorted((SRC_DIR / "server").glob("*.luau")) if p.name != "init.server.luau"]}]},
            {"name": "StarterPlayer", "className": "StarterPlayer", "children": [{"name": "StarterPlayerScripts", "className": "StarterPlayerScripts", "children": [{"name": "Client", "className": "LocalScript", "filePaths": ["src/client", "src/client/init.client.luau"], "children": [{"name": p.stem, "className": "ModuleScript", "filePaths": [f"src/client/{p.name}"]} for p in sorted((SRC_DIR / "client").glob("*.luau")) if p.name != "init.client.luau"]}]}]},
        ],
    }, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"[OK] Built {RBXLX_OUT.name} ({RBXLX_OUT.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
