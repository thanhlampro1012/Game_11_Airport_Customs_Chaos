--!strict
-- src/client/XrayVisualizer.luau
-- Dựng hình bóng (silhouette) X-Ray bằng UI primitives cho cả HUD 2D và màn hình X-Ray 3D

local XrayVisualizer = {}

local function addPiece(parent: Frame, size: UDim2, pos: UDim2, color: Color3, cornerPx: number, rot: number?, transparency: number?): Frame
	local part = Instance.new("Frame")
	part.AnchorPoint = Vector2.new(0.5, 0.5)
	part.Size = size
	part.Position = pos
	part.BackgroundColor3 = color
	part.BackgroundTransparency = transparency or 0.15
	part.BorderSizePixel = 0
	if rot then
		part.Rotation = rot
	end
	part.Parent = parent
	if cornerPx > 0 then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, cornerPx)
		c.Parent = part
	end
	return part
end

function XrayVisualizer.render(canvas: Frame, itemId: string, color: Color3, obscured: boolean, foilHint: ("SOFT" | "DENSE")?)
	for _, child in ipairs(canvas:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if obscured then
		if foilHint == "SOFT" then
			addPiece(canvas, UDim2.fromOffset(30, 22), UDim2.fromScale(0.5, 0.52), color, 11, -6, 0.35)
		else
			addPiece(canvas, UDim2.fromOffset(28, 22), UDim2.fromScale(0.5, 0.5), color, 3, 0, 0.32)
		end
		addPiece(canvas, UDim2.fromOffset(38, 4), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(226, 232, 240), 2, -18, 0.45)
		return
	end
	if itemId == "bread" then
		addPiece(canvas, UDim2.fromOffset(34, 12), UDim2.fromScale(0.5, 0.54), color, 6, -12)
		addPiece(canvas, UDim2.fromOffset(4, 10), UDim2.fromScale(0.38, 0.52), Color3.fromRGB(15, 23, 42), 2, 18, 0.55)
		addPiece(canvas, UDim2.fromOffset(4, 10), UDim2.fromScale(0.55, 0.52), Color3.fromRGB(15, 23, 42), 2, 18, 0.55)
	elseif itemId == "clothes" then
		addPiece(canvas, UDim2.fromOffset(10, 20), UDim2.fromScale(0.42, 0.48), color, 4, -6)
		addPiece(canvas, UDim2.fromOffset(14, 9), UDim2.fromScale(0.52, 0.72), color, 4, 0)
	elseif itemId == "laptop" then
		addPiece(canvas, UDim2.fromOffset(28, 16), UDim2.fromScale(0.5, 0.42), color, 3)
		addPiece(canvas, UDim2.fromOffset(34, 5), UDim2.fromScale(0.5, 0.72), color, 2)
	elseif itemId == "chicken" or itemId == "plush_chicken" then
		addPiece(canvas, UDim2.fromOffset(22, 16), UDim2.fromScale(0.46, 0.6), color, 8)
		addPiece(canvas, UDim2.fromOffset(12, 12), UDim2.fromScale(0.68, 0.36), color, 6)
		addPiece(canvas, UDim2.fromOffset(6, 5), UDim2.fromScale(0.84, 0.36), Color3.fromRGB(251, 146, 60), 2)
		addPiece(canvas, UDim2.fromOffset(5, 6), UDim2.fromScale(0.68, 0.18), Color3.fromRGB(239, 68, 68), 3)
	elseif itemId == "gold_brick" then
		addPiece(canvas, UDim2.fromOffset(32, 14), UDim2.fromScale(0.5, 0.58), color, 2)
		addPiece(canvas, UDim2.fromOffset(24, 6), UDim2.fromScale(0.5, 0.36), color, 2, 0, 0.35)
	elseif itemId == "rubber_snake" then
		addPiece(canvas, UDim2.fromOffset(26, 7), UDim2.fromScale(0.46, 0.34), color, 4, -14)
		addPiece(canvas, UDim2.fromOffset(24, 7), UDim2.fromScale(0.52, 0.56), color, 4, 14)
		addPiece(canvas, UDim2.fromOffset(22, 7), UDim2.fromScale(0.48, 0.76), color, 4, -8)
	elseif itemId == "tick_clock" or itemId == "toy_clock" then
		addPiece(canvas, UDim2.fromOffset(24, 24), UDim2.fromScale(0.5, 0.54), color, 12)
		addPiece(canvas, UDim2.fromOffset(8, 5), UDim2.fromScale(0.32, 0.22), color, 2, -28)
		addPiece(canvas, UDim2.fromOffset(8, 5), UDim2.fromScale(0.68, 0.22), color, 2, 28)
		addPiece(canvas, UDim2.fromOffset(3, 9), UDim2.fromScale(0.5, 0.44), Color3.fromRGB(15, 23, 42), 1)
	elseif itemId == "mystery_potion" then
		addPiece(canvas, UDim2.fromOffset(22, 18), UDim2.fromScale(0.5, 0.64), color, 9)
		addPiece(canvas, UDim2.fromOffset(8, 12), UDim2.fromScale(0.5, 0.3), color, 2)
		addPiece(canvas, UDim2.fromOffset(12, 4), UDim2.fromScale(0.5, 0.16), color, 2)
	elseif itemId == "lead_foil" then
		addPiece(canvas, UDim2.fromOffset(30, 22), UDim2.fromScale(0.5, 0.5), color, 2)
		addPiece(canvas, UDim2.fromOffset(22, 2), UDim2.fromScale(0.5, 0.38), Color3.fromRGB(15, 23, 42), 1, -10, 0.4)
		addPiece(canvas, UDim2.fromOffset(22, 2), UDim2.fromScale(0.5, 0.62), Color3.fromRGB(15, 23, 42), 1, 10, 0.4)
	elseif itemId == "dragon_egg" then
		addPiece(canvas, UDim2.fromOffset(22, 28), UDim2.fromScale(0.5, 0.52), color, 11)
		addPiece(canvas, UDim2.fromOffset(6, 10), UDim2.fromScale(0.5, 0.52), Color3.fromRGB(254, 240, 138), 2, 22, 0.2)
	elseif itemId == "karaoke_speaker" then
		addPiece(canvas, UDim2.fromOffset(20, 26), UDim2.fromScale(0.5, 0.52), color, 3)
		addPiece(canvas, UDim2.fromOffset(12, 12), UDim2.fromScale(0.5, 0.62), Color3.fromRGB(15, 23, 42), 6, 0, 0.4)
		addPiece(canvas, UDim2.fromOffset(8, 8), UDim2.fromScale(0.5, 0.32), Color3.fromRGB(15, 23, 42), 4, 0, 0.4)
	elseif itemId == "robo_cat" then
		addPiece(canvas, UDim2.fromOffset(24, 18), UDim2.fromScale(0.5, 0.56), color, 5)
		addPiece(canvas, UDim2.fromOffset(8, 8), UDim2.fromScale(0.32, 0.28), color, 1, -24)
		addPiece(canvas, UDim2.fromOffset(8, 8), UDim2.fromScale(0.68, 0.28), color, 1, 24)
		addPiece(canvas, UDim2.fromOffset(5, 5), UDim2.fromScale(0.4, 0.52), Color3.fromRGB(15, 23, 42), 2, 0, 0.25)
		addPiece(canvas, UDim2.fromOffset(5, 5), UDim2.fromScale(0.6, 0.52), Color3.fromRGB(15, 23, 42), 2, 0, 0.25)
	else
		addPiece(canvas, UDim2.fromOffset(22, 22), UDim2.fromScale(0.5, 0.5), color, 5)
	end
end

return XrayVisualizer
