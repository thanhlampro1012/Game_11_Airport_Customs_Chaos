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
export type DestinationId = "STANDARD" | "TOKYO" | "TROPICAL" | "ROYAL_GALA" | "TOY_FAIR"

export type BaggageItemSpec = {
	id: string,
	seasonTag: string?,
	unlockRank: number,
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
	dutyOfficerId: number?,
	destinationId: DestinationId?,
	k9OrganicAlert: boolean?,
	detainedUserId: number?,
	stickerId: string?,
}

export type PlayerSnapshot = {
	coins: number,
	role: RoleKind,
	correctCalls: number,
	smuggleWins: number,
	careerScore: number,
	rankIndex: number,
	reputation: number,
	ownedSkins: { [string]: boolean },
	equippedSkin: string,
	ownedStamps: { [string]: boolean },
	equippedStamp: string,
	ownedStickers: { [string]: boolean },
	equippedSticker: string,
	achievements: { [string]: boolean },
	seasonXp: number,
	seasonClaimed: { [number]: boolean },
	winStreak: number,
	jailSeconds: number,
	jailHits: number,
	jailStartedAt: number?,
	bailCredits: number,
	streak: number,
	upgrades: { [string]: number },
	dailyQuestProgress: number,
	dailyQuestGoal: number,
	dailyQuestClaimed: boolean,
	tutorialDone: boolean,
	saveWarning: boolean,
	isDutyOfficer: boolean,
	canK9Sniff: boolean,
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
	contradiction: boolean?,
}

export type StatePayload = {
	phase: RoundPhase,
	interrogation: Interrogation?,
	flightEvent: FlightEvent?,
	destinationId: DestinationId,
	k9OrganicHint: boolean?,
	detainedUserId: number?,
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
