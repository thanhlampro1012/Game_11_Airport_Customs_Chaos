#!/usr/bin/env python3
"""Biên dịch đồng bộ 3 lớp + Single-Source-of-Truth Map chuẩn Rojo 7.4.4 cho Game 11: Airport Customs Chaos."""
from __future__ import annotations

import json
from pathlib import Path
from typing import Any
from xml.sax.saxutils import escape

PROJECT_ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = PROJECT_ROOT / "src"
PROJECT_NAME = "Game_11_Airport_Customs_Chaos"
MANIFEST_PATH = PROJECT_ROOT / "tools" / "map_manifest.json"
MAP_BUILDER_OUT = SRC_DIR / "server" / "MapBuilder.luau"
STUDIO_SCRIPT_OUT = PROJECT_ROOT / "STUDIO_COMMAND_BAR_BUILD_MAP.luau"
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


def fmt_num(value: float | int) -> str:
    if isinstance(value, int):
        return str(value)
    if value.is_integer():
        return str(int(value))
    return f"{value:g}"


def fmt_vec(vec: list[float]) -> str:
    return ", ".join(fmt_num(x) for x in vec)


MAT = {
    "SmoothPlastic": 272,
    "Neon": 288,
    "Marble": 784,
    "Concrete": 816,
    "Metal": 1088,
    "Glass": 1568,
    "Asphalt": 1376,
}


def load_manifest() -> dict[str, Any]:
    return json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))


def format_luau_part(parent: str, part: dict[str, Any]) -> str:
    name = part["name"]
    size = fmt_vec(part["size"])
    pos = fmt_vec(part["pos"])
    color = fmt_vec(part["color"])
    material = part["material"]
    collide = part.get("collide", True)
    transp = float(part.get("transparency", 0.0))
    args = f'{parent}, "{name}", Vector3.new({size}), Vector3.new({pos}), Color3.fromRGB({color}), Enum.Material.{material}'
    if not collide or transp > 0.0:
        args += f", {'true' if collide else 'false'}"
    if transp > 0.0:
        args += f", {fmt_num(transp)}"
    return f"makePart({args})"


def build_luau_common(manifest: dict[str, Any], is_server: bool) -> str:
    indent = "\t" if is_server else ""
    boards_by_name = {b["name"]: b for b in manifest["boards"]}
    displays_by_name = {d["name"]: d for d in manifest.get("customDisplays", [])}

    lines: list[str] = []
    for part in manifest["parts"]:
        lines.append(f"{indent}{format_luau_part('folder', part)}")
        name = part["name"]
        if name in boards_by_name:
            b = boards_by_name[name]
            accent = fmt_vec(b["accent"])
            lines.append(
                f'{indent}makeBoard(folder, "{name}", {{ titleEn = "{b["titleEn"]}", titleVi = "{b["titleVi"]}" }}, Color3.fromRGB({accent}))'
            )
        if name in displays_by_name:
            d = displays_by_name[name]
            accent = fmt_vec(d["accent"])
            lines.append(
                f'{indent}makeDisplay(folder, "{name}", "{d["guiName"]}", Enum.NormalId.{d["face"]}, {{ titleEn = "{d["titleEn"]}", titleVi = "{d["titleVi"]}" }}, Color3.fromRGB({accent}))'
            )

    bag_names = ", ".join(f'"{n}"' for n in manifest["bagNames"])
    lines.append("")
    lines.append(f"{indent}for _, name in ipairs({{ {bag_names} }}) do")
    lines.append(f"{indent}\tlocal bag = folder:WaitForChild(name) :: Part")
    for det in manifest["bagDetails"]:
        dsize = fmt_vec(det["size"])
        doff = fmt_vec(det["offset"])
        dcol = fmt_vec(det["color"])
        lines.append(
            f'{indent}\tmakePart(bag, "{det["name"]}", Vector3.new({dsize}), bag.Position + Vector3.new({doff}), Color3.fromRGB({dcol}), Enum.Material.SmoothPlastic, false)'
        )
    lines.append(f"{indent}end")
    lines.append("")
    lines.append(f'{indent}local npc = (findManaged(folder, "PassengerNPC", "Model") :: Model?) or Instance.new("Model")')
    lines.append(f'{indent}npc.Name = "PassengerNPC"')
    lines.append(f"{indent}npc.Parent = folder")
    for np in manifest["npcParts"]:
        nsize = fmt_vec(np["size"])
        npos = fmt_vec(np["pos"])
        ncol = fmt_vec(np["color"])
        lines.append(
            f'{indent}makePart(npc, "{np["name"]}", Vector3.new({nsize}), Vector3.new({npos}), Color3.fromRGB({ncol}), Enum.Material.SmoothPlastic, false)'
        )

    sp = manifest["spawn"]
    light = manifest["lighting"]
    lines.append("")
    lines.append(
        f'{indent}local spawn = (findManaged(folder, "{sp["name"]}", "SpawnLocation") :: SpawnLocation?) or Instance.new("SpawnLocation")'
    )
    lines.append(f'{indent}spawn.Name = "{sp["name"]}"')
    lines.append(f"{indent}spawn.Size = Vector3.new({fmt_vec(sp['size'])})")
    lines.append(f"{indent}spawn.CFrame = CFrame.new({fmt_vec(sp['pos'])})")
    lines.append(f"{indent}spawn.Material = Enum.Material.{sp['material']}")
    lines.append(f"{indent}spawn.CanCollide = true")
    lines.append(f"{indent}spawn.Transparency = 0")
    lines.append(f"{indent}spawn.Enabled = true")
    lines.append(f"{indent}spawn.TopSurface = Enum.SurfaceType.Smooth")
    lines.append(f"{indent}spawn.BottomSurface = Enum.SurfaceType.Smooth")
    lines.append(f"{indent}spawn.Anchored = true")
    lines.append(f"{indent}spawn.Neutral = true")
    lines.append(f"{indent}spawn.Color = Color3.fromRGB({fmt_vec(sp['color'])})")
    lines.append(f"{indent}spawn.Parent = folder")
    lines.append("")
    lines.append(f"{indent}Lighting.ClockTime = {fmt_num(light['clockTime'])}")
    lines.append(f"{indent}Lighting.Brightness = {fmt_num(light['brightness'])}")
    lines.append(f"{indent}Lighting.Ambient = Color3.fromRGB({fmt_vec(light['ambient'])})")
    lines.append(f"{indent}Lighting.OutdoorAmbient = Color3.fromRGB({fmt_vec(light['outdoorAmbient'])})")
    return "\n".join(lines)


HELPERS_LUAU = """-- Giữ các object tùy chỉnh nếu trùng tên nhưng khác class.
local function findManaged(parent: Instance, name: string, className: string): Instance?
	local child = parent:FindFirstChild(name)
	if child and child.ClassName ~= className then
		child.Name = name .. "_Preserved"
		return nil
	end
	return child
end

local function makePart(parent: Instance, name: string, size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material, collide: boolean?, transp: number?): Part
	local p = (findManaged(parent, name, "Part") :: Part?) or Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = CFrame.new(pos)
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = if collide == nil then true else collide
	p.Transparency = transp or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeBoard(parent: Folder, name: string, title: { titleEn: string, titleVi: string }, accent: Color3)
	local board = parent:FindFirstChild(name) :: Part
	local face = (findManaged(board, "Rankings", "SurfaceGui") :: SurfaceGui?) or Instance.new("SurfaceGui")
	face.Name = "Rankings"
	face.Face = Enum.NormalId.Back
	face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	face.PixelsPerStud = 64
	face.LightInfluence = 0
	face.Parent = board

	local header = (findManaged(face, "Title", "TextLabel") :: TextLabel?) or Instance.new("TextLabel")
	header.Name = "Title"
	header.Size = UDim2.fromScale(1, 0.16)
	header.BackgroundColor3 = accent
	header.Font = Enum.Font.GothamBold
	header.TextColor3 = Color3.fromRGB(9, 20, 39)
	header.TextScaled = true
	header.Text = title.titleEn .. "\\n" .. title.titleVi
	header.Parent = face
end

local function makeDisplay(parent: Folder, name: string, guiName: string, side: Enum.NormalId, title: { titleEn: string, titleVi: string }, accent: Color3)
	local panel = parent:FindFirstChild(name) :: Part
	local face = (findManaged(panel, guiName, "SurfaceGui") :: SurfaceGui?) or Instance.new("SurfaceGui")
	face.Name = guiName
	face.Face = side
	face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	face.PixelsPerStud = 64
	face.LightInfluence = 0
	face.Parent = panel

	local header = (findManaged(face, "Title", "TextLabel") :: TextLabel?) or Instance.new("TextLabel")
	header.Name = "Title"
	header.Size = UDim2.fromScale(1, 0.2)
	header.BackgroundColor3 = accent
	header.Font = Enum.Font.GothamBold
	header.TextColor3 = Color3.fromRGB(9, 20, 39)
	header.TextScaled = true
	header.Text = title.titleEn .. "\\n" .. title.titleVi
	header.Parent = face
end
"""


def generate_luau_maps(manifest: dict[str, Any]) -> None:
    map_builder = f"""--!strict
-- src/server/MapBuilder.luau
-- Tự động sinh từ tools/map_manifest.json (Single Source of Truth)

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local MapBuilder = {{}}

{HELPERS_LUAU}
function MapBuilder.ensureMapBuilt(): Folder
	local folder = (findManaged(Workspace, GameConfig.MAP_FOLDER_NAME, "Folder") :: Folder?) or Instance.new("Folder")
	folder.Name = GameConfig.MAP_FOLDER_NAME
	folder.Parent = Workspace

{build_luau_common(manifest, True)}
	return folder
end

return MapBuilder
"""
    MAP_BUILDER_OUT.write_text(map_builder, encoding="utf-8")

    studio_script = f"""--!strict
-- STUDIO_COMMAND_BAR_BUILD_MAP.luau
-- Tự động sinh từ tools/map_manifest.json (Single Source of Truth)

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

{HELPERS_LUAU}
local folder = (findManaged(Workspace, "{manifest['folderName']}", "Folder") :: Folder?) or Instance.new("Folder")
folder.Name = "{manifest['folderName']}"
folder.Parent = Workspace

{build_luau_common(manifest, False)}
print("[OK] Built {manifest['folderName']}!")
"""
    STUDIO_SCRIPT_OUT.write_text(studio_script, encoding="utf-8")


def surface_gui_xml(ref: RefGen, gui_name: str, face_token: int, title_en: str, title_vi: str, accent: list[int], height_scale: float) -> str:
    r, g, b = rgb_f(*accent)
    return f"""      <Item class="SurfaceGui" referent="{ref.next()}"><Properties>
        <string name="Name">{escape(gui_name)}</string><token name="Face">{face_token}</token><token name="SizingMode">1</token>
        <float name="PixelsPerStud">64</float><float name="LightInfluence">0</float></Properties>
        <Item class="TextLabel" referent="{ref.next()}"><Properties>
          <string name="Name">Title</string><string name="Text">{escape(title_en)}&#10;{escape(title_vi)}</string>
          <UDim2 name="Size"><XS>1</XS><XO>0</XO><YS>{height_scale}</YS><YO>0</YO></UDim2>
          <Color3 name="BackgroundColor3"><R>{r}</R><G>{g}</G><B>{b}</B></Color3>
          <Color3 name="TextColor3"><R>0.035294</R><G>0.078431</G><B>0.152941</B></Color3>
          <token name="Font">19</token><bool name="TextScaled">true</bool>
        </Properties></Item>
      </Item>
"""


def part_xml(
    ref: RefGen,
    cls: str,
    name: str,
    size: list[float] | tuple[float, float, float],
    pos: list[float] | tuple[float, float, float],
    rgb: list[int] | tuple[int, int, int],
    mat: str = "SmoothPlastic",
    collide: bool = True,
    transp: float = 0.0,
    extra_xml: str = "",
) -> str:
    cr, cg, cb = rgb_f(int(rgb[0]), int(rgb[1]), int(rgb[2]))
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
{extra_xml}    </Item>
"""


def build_map_xml(ref: RefGen, manifest: dict[str, Any]) -> str:
    boards_by_name = {b["name"]: b for b in manifest["boards"]}
    displays_by_name = {d["name"]: d for d in manifest.get("customDisplays", [])}
    bag_set = set(manifest["bagNames"])

    parts_xml: list[str] = []
    for part in manifest["parts"]:
        name = part["name"]
        extra = ""
        if name in boards_by_name:
            b = boards_by_name[name]
            extra += surface_gui_xml(ref, b["guiName"], int(b["faceToken"]), b["titleEn"], b["titleVi"], b["accent"], 0.16)
        if name in displays_by_name:
            d = displays_by_name[name]
            extra += surface_gui_xml(ref, d["guiName"], int(d["faceToken"]), d["titleEn"], d["titleVi"], d["accent"], 0.2)
        if name in bag_set:
            pos = part["pos"]
            for det in manifest["bagDetails"]:
                off = det["offset"]
                center = (pos[0] + off[0], pos[1] + off[1], pos[2] + off[2])
                extra += part_xml(ref, "Part", det["name"], det["size"], center, det["color"], "SmoothPlastic", False, 0.0)
        parts_xml.append(
            part_xml(
                ref,
                "Part",
                name,
                part["size"],
                part["pos"],
                part["color"],
                part["material"],
                bool(part.get("collide", True)),
                float(part.get("transparency", 0.0)),
                extra,
            )
        )

    sp = manifest["spawn"]
    parts_xml.append(part_xml(ref, "SpawnLocation", sp["name"], sp["size"], sp["pos"], sp["color"], sp["material"], True, 0.0))

    passenger_xml = "".join(
        part_xml(ref, "Part", np["name"], np["size"], np["pos"], np["color"], "SmoothPlastic", False, 0.0)
        for np in manifest["npcParts"]
    )
    parts_xml.append(
        f'    <Item class="Model" referent="{ref.next()}"><Properties><string name="Name">PassengerNPC</string></Properties>\n{passenger_xml}    </Item>\n'
    )
    return f"""    <Item class="Folder" referent="{ref.next()}"><Properties><string name="Name">{escape(manifest['folderName'])}</string></Properties>\n{''.join(parts_xml)}    </Item>\n"""


def script_xml(ref: RefGen, cls: str, name: str, src: str, children: str = "") -> str:
    return f"""    <Item class="{cls}" referent="{ref.next()}">
      <Properties><string name="Name">{escape(name)}</string><ProtectedString name="Source">{cdata(src)}</ProtectedString></Properties>
{children}    </Item>
"""


def code_sections(ref: RefGen) -> tuple[str, str, str]:
    sh_items = "".join(
        script_xml(ref, "ModuleScript", p.stem, p.read_text(encoding="utf-8"))
        for p in sorted((SRC_DIR / "shared").glob("*.luau"))
    )
    sh = f"""    <Item class="Folder" referent="{ref.next()}"><Properties><string name="Name">Shared</string></Properties>\n{sh_items}    </Item>\n"""
    sv_init = (SRC_DIR / "server" / "init.server.luau").read_text(encoding="utf-8")
    sv_ch = "".join(
        script_xml(ref, "ModuleScript", p.stem, p.read_text(encoding="utf-8"))
        for p in sorted((SRC_DIR / "server").glob("*.luau"))
        if p.name != "init.server.luau"
    )
    sv = script_xml(ref, "Script", "Server", sv_init, sv_ch)
    cl_init = (SRC_DIR / "client" / "init.client.luau").read_text(encoding="utf-8")
    cl_ch = "".join(
        script_xml(ref, "ModuleScript", p.stem, p.read_text(encoding="utf-8"))
        for p in sorted((SRC_DIR / "client").glob("*.luau"))
        if p.name != "init.client.luau"
    )
    cl = script_xml(ref, "LocalScript", "Client", cl_init, cl_ch)
    return sh, sv, cl


def main() -> None:
    manifest = load_manifest()
    generate_luau_maps(manifest)

    r1 = RefGen()
    map_xml = build_map_xml(r1, manifest)
    sh1, sv1, cl1 = code_sections(r1)
    light = manifest["lighting"]
    ar, ag, ab = rgb_f(*light["ambient"])
    or_, og, ob = rgb_f(*light["outdoorAmbient"])
    RBXLX_OUT.write_text(
        f"""<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
  <External>null</External><External>nil</External>
  <Item class="Workspace" referent="{r1.next()}"><Properties><string name="Name">Workspace</string><float name="Gravity">196.2</float></Properties>\n{map_xml}  </Item>
  <Item class="Lighting" referent="{r1.next()}"><Properties>
    <string name="Name">Lighting</string><float name="Brightness">{light['brightness']}</float><float name="ClockTime">{light['clockTime']}</float>
    <Color3 name="Ambient"><R>{ar}</R><G>{ag}</G><B>{ab}</B></Color3>
    <Color3 name="OutdoorAmbient"><R>{or_}</R><G>{og}</G><B>{ob}</B></Color3>
  </Properties></Item>
  <Item class="ReplicatedStorage" referent="{r1.next()}"><Properties><string name="Name">ReplicatedStorage</string></Properties>\n{sh1}  </Item>
  <Item class="ServerScriptService" referent="{r1.next()}"><Properties><string name="Name">ServerScriptService</string></Properties>\n{sv1}  </Item>
  <Item class="StarterPlayer" referent="{r1.next()}"><Properties><string name="Name">StarterPlayer</string></Properties><Item class="StarterPlayerScripts" referent="{r1.next()}"><Properties><string name="Name">StarterPlayerScripts</string></Properties>\n{cl1}    </Item></Item>
</roblox>\n""",
        encoding="utf-8",
    )

    r2 = RefGen()
    sh2, sv2, cl2 = code_sections(r2)
    RBXMX_OUT.write_text(
        f"""<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
  <External>null</External><External>nil</External>
  <Item class="Folder" referent="{r2.next()}"><Properties><string name="Name">{PROJECT_NAME}_Package</string></Properties>\n{sh2}{sv2}{cl2}  </Item>
</roblox>\n""",
        encoding="utf-8",
    )

    SOURCEMAP_OUT.write_text(
        json.dumps(
            {
                "name": PROJECT_NAME,
                "className": "DataModel",
                "children": [
                    {
                        "name": "ReplicatedStorage",
                        "className": "ReplicatedStorage",
                        "children": [
                            {
                                "name": "Shared",
                                "className": "Folder",
                                "filePaths": ["src/shared"],
                                "children": [
                                    {"name": p.stem, "className": "ModuleScript", "filePaths": [f"src/shared/{p.name}"]}
                                    for p in sorted((SRC_DIR / "shared").glob("*.luau"))
                                ],
                            }
                        ],
                    },
                    {
                        "name": "ServerScriptService",
                        "className": "ServerScriptService",
                        "children": [
                            {
                                "name": "Server",
                                "className": "Script",
                                "filePaths": ["src/server", "src/server/init.server.luau"],
                                "children": [
                                    {"name": p.stem, "className": "ModuleScript", "filePaths": [f"src/server/{p.name}"]}
                                    for p in sorted((SRC_DIR / "server").glob("*.luau"))
                                    if p.name != "init.server.luau"
                                ],
                            }
                        ],
                    },
                    {
                        "name": "StarterPlayer",
                        "className": "StarterPlayer",
                        "children": [
                            {
                                "name": "StarterPlayerScripts",
                                "className": "StarterPlayerScripts",
                                "children": [
                                    {
                                        "name": "Client",
                                        "className": "LocalScript",
                                        "filePaths": ["src/client", "src/client/init.client.luau"],
                                        "children": [
                                            {"name": p.stem, "className": "ModuleScript", "filePaths": [f"src/client/{p.name}"]}
                                            for p in sorted((SRC_DIR / "client").glob("*.luau"))
                                            if p.name != "init.client.luau"
                                        ],
                                    }
                                ],
                            }
                        ],
                    },
                ],
            },
            indent=2,
            ensure_ascii=False,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"[OK] Generated MapBuilder.luau, STUDIO_COMMAND_BAR_BUILD_MAP.luau and built {RBXLX_OUT.name} ({RBXLX_OUT.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
