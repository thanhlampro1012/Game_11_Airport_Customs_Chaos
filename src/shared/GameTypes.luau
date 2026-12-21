--!strict
-- src/shared/GameTypes.luau
-- Kiểu dữ liệu nghiêm ngặt cho Game 11: Airport Customs Chaos

export type LangCode = "en" | "vi"
export type RoleKind = "OFFICER" | "SMUGGLER"
export type RoundPhase = "PACKING" | "INSPECTION" | "VERDICT"
export type Verdict = "approved" | "detained" | "wrong"
export type InspectionCue = "tick" | "cluck"
export type FlightEvent = "DOUBLE_BOUNTY" | "STRICT_ORGANIC_BAN" | "RUSH_HOUR"
export type XrayTint = "ORGANIC" | "METAL" | "DANGER"

export type BaggageItemSpec = {
	id: string,
	seasonTag: string?,
	nameEn: string,
	nameVi: string,
	contraband: boolean,
	xrayTint: XrayTint,
	reward: number,
	penalty: number,
}

export type XrayBagEntry = {
	itemId: string,
	labelEn: string,
	labelVi: string,
	xrayTint: XrayTint | "OBSCURED",
	obscuredByFoil: boolean,
	-- Dấu hiệu chung cho nhiều món, không phải loại vật liệu chính xác.
	foilHint: ("SOFT" | "DENSE")?,
}

export type ActiveCase = {
	travelerId: number,
	travelerName: string,
	declarationEn: string,
	declarationVi: string,
	xrayEntries: { XrayBagEntry },
	-- Chỉ có trong StateSync gửi cho hành khách sở hữu va-li.
	selectedIds: { string }?,
	isBot: boolean,
}

export type PlayerSnapshot = {
	coins: number,
	role: RoleKind,
	correctCalls: number,
	smuggleWins: number,
	reputation: number,
	ownedSkins: { [string]: boolean },
	equippedSkin: string,
	achievements: { [string]: boolean },
	winStreak: number,
	jailSeconds: number,
	bailCredits: number,
	streak: number,
	upgrades: { [string]: number },
	dailyQuestProgress: number,
	dailyQuestGoal: number,
	dailyQuestClaimed: boolean,
	vipPass: boolean,
	doubleCoins: boolean,
	xrayProPass: boolean,
}

export type TravelerMood = "CALM" | "NERVOUS" | "SWEATING"
export type Interrogation = {
	question: number,
	replyKey: string?,
	secondsLeft: number,
	mood: TravelerMood,
}

export type StatePayload = {
	phase: RoundPhase,
	interrogation: Interrogation?,
	flightEvent: FlightEvent?,
	verdict: Verdict?,
	madeDecision: boolean,
	inspectionCue: InspectionCue?,
	phaseTimer: number,
	roundNumber: number,
	-- Chỉ tính va-li đang chờ. Vị trí bắt đầu từ 1, ngoài hàng là 0.
	queueLength: number,
	queuePosition: number,
	nextRole: RoleKind?,
	activeCase: ActiveCase,
	playerData: PlayerSnapshot,
	verdictBannerEn: string,
	verdictBannerVi: string,
}

return {}
