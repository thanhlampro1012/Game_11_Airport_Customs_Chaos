--!strict
-- src/client/HudLayout.luau
-- Bo cuc HUD thuan theo kich thuoc man hinh (moi nut tren thanh tren >= 44px)

export type Rect = { x: number, y: number, w: number, h: number }

export type Layout = {
	compact: boolean,
	topBar: Rect,
	topButtons: { Rect },
	eventBadge: Rect,
	toast: Rect,
	deck: Rect,
	shopModal: Rect,
	settingsModal: Rect,
	helpModal: Rect,
	titleCard: Rect,
	minTap: number,
}

local HudLayout = {}

local MARGIN = 8
HudLayout.MIN_TAP = 44

local function rect(x: number, y: number, w: number, h: number): Rect
	return {
		x = math.floor(x + 0.5),
		y = math.floor(y + 0.5),
		w = math.floor(w + 0.5),
		h = math.floor(h + 0.5),
	}
end

local function centerModal(vw: number, vh: number, insetTop: number, maxW: number, maxH: number): Rect
	local minY = insetTop + 4
	local availH = math.max(180, vh - minY - 8)
	local w = math.min(vw - 16, maxW)
	local h = math.min(availH, maxH)
	local y = minY + math.floor((availH - h) / 2)
	return rect((vw - w) / 2, y, w, h)
end

function HudLayout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
end

function HudLayout.compute(vw: number, vh: number, _touch: boolean, insetTop: number): Layout
	local compact = vw < 720
	local topY = insetTop + 6
	local barW = math.min(vw - MARGIN * 2, 780)
	local barH = if compact then 100 else 52
	local topBar = rect((vw - barW) / 2, topY, barW, barH)

	local topButtons: { Rect } = {}
	if compact then
		local specs = {
			{ x = 0.00, w = 0.29, y = 52 },
			{ x = 0.29, w = 0.28, y = 52 },
			{ x = 0.57, w = 0.25, y = 52 },
			{ x = 0.82, w = 0.18, y = 52 },
			{ x = 0.82, w = 0.18, y = 4 },
		}
		for _, sp in ipairs(specs) do
			table.insert(topButtons, rect(math.floor(barW * sp.x) + 3, sp.y, math.max(44, math.floor(barW * sp.w) - 6), HudLayout.MIN_TAP))
		end
	else
		local specs = {
			{ x = 0.42, w = 0.14 },
			{ x = 0.56, w = 0.13 },
			{ x = 0.69, w = 0.12 },
			{ x = 0.81, w = 0.10 },
			{ x = 0.91, w = 0.09 },
		}
		for _, sp in ipairs(specs) do
			table.insert(topButtons, rect(math.floor(barW * sp.x) + 3, 4, math.max(44, math.floor(barW * sp.w) - 6), HudLayout.MIN_TAP))
		end
	end

	local y = topY + barH + 6
	local eventW = math.min(vw - MARGIN * 2, 580)
	local eventBadge = rect((vw - eventW) / 2, y, eventW, 32)
	y += 38
	local toastW = math.min(vw - MARGIN * 2, 520)
	local toast = rect((vw - toastW) / 2, y, toastW, 30)

	local deckW = math.min(vw - MARGIN * 2, 760)
	local deckH = math.min(216, math.max(120, vh - (y + 36) - MARGIN))
	local deck = rect((vw - deckW) / 2, vh - deckH - MARGIN, deckW, deckH)

	local shopModal = centerModal(vw, vh, insetTop, 440, 340)
	local settingsModal = centerModal(vw, vh, insetTop, 390, 326)
	local helpModal = centerModal(vw, vh, insetTop, 430, 230)
	local titleCard = centerModal(vw, vh, insetTop, 420, 260)

	return {
		compact = compact,
		topBar = topBar,
		topButtons = topButtons,
		eventBadge = eventBadge,
		toast = toast,
		deck = deck,
		shopModal = shopModal,
		settingsModal = settingsModal,
		helpModal = helpModal,
		titleCard = titleCard,
		minTap = HudLayout.MIN_TAP,
	}
end

return HudLayout
