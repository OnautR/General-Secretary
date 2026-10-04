extends RefCounted
## Tooltip texts of the player UI in one place: key figures (tile captions), pages, map modes.
## `T.tile()` looks its caption up in TERMS, so a new tile with a known caption explains itself.
## Keep the wording in line with docs/ECONOMY.md.

const TERMS := {
	# economy
	"National income": "Net material product: everything produced minus what was used up producing it.\nThe main yardstick of the plan and of the economy.",
	"Growth": "Change of national income against last year.\nThe plan expects about 3–4 % a year.",
	"Satisfaction": "Mood of the population (0–100). Rises when living conditions grow faster than expectations.\nBelow 35 there is a risk of unrest.",
	"Budget": "Balance of the state budget this year: revenue minus spending (estimate).\nA deficit is covered by printing money – the purchasing-power overhang grows.",
	"Western debt": "Debt with Western banks in Valutamark (VM).\nInterest is paid in hard currency every year.",
	"Wear": "Average wear of plants and equipment. Worn plants produce less and break down.\nMaintenance and modernisation bring it down.",
	"Wear of plants": "Average wear of plants and equipment. Worn plants produce less and break down.\nMaintenance and modernisation bring it down.",
	"Revenue": "Everything the state takes in this year: profit levy from the enterprises, turnover tax, social insurance …",
	"Spending": "Everything the state pays this year: subsidies, social policy, housing, investment, army, administration …",
	"Balance": "Revenue minus spending (this year's estimate). Gold = surplus, red = deficit.",
	"Overhang": "Purchasing-power overhang: money people hold but cannot spend because the shops are empty.\nLonger queues, worse mood. Price rises and more consumer goods soak it up.",
	"State debt": "Internal debt of the state with the State Bank – the sum of all deficits so far.",
	"Debt ratio": "Western debt divided by yearly export earnings in the West.\nAbove 1.0 banks get nervous; at 1.5 they stop lending (credit freeze).",
	"Reserves": "Hard-currency reserves (Valutamark) available to pay cash for Western goods.",
	"Export earnings": "Hard currency earned by selling goods to the West this year.",
	"On order": "Western machinery packages ordered and not yet delivered.",
	"Installed": "Western machinery packages working in your works.",
	"Spare parts": "Yearly hard-currency cost to keep the installed Western machinery running.\nWithout spare parts it decays.",
	"KoKo heat": "How much attention Schalck-Golodkowski's front companies (KoKo) have drawn.\nEvery COCOM deal adds heat; at 100 % a deal is exposed.",
	"Fund": "Construction fund this year: the share of national income set aside for building projects.",
	"Projects need": "What all projects under way would like to spend this year (cost ÷ years).\nIf it exceeds the fund, projects run late and get dearer.",
	"Projects": "Building projects under way (houses, railways, works, modernisation …).",
	"Population": "People living in the GDR (millions). Falls with emigration and a low birth rate.",
	"Emigration": "People leaving for the West each year (legal and illegal).\nA stricter border and a better mood lower it.",
	"Living conditions": "What people actually get: consumer goods, housing, social services (index, 1970 = 100).",
	"Expectations": "What people expect – it grows with Western TV and past improvements (index, 1970 = 100).",
	"Flats built": "Flats finished this year (thousands) by the housing programme and Bezirk estates.",
	"Housing shortage": "Families still waiting for a flat of their own (thousands).",
	# foreign & defence
	"Cold War tension": "World tension (0 = détente, 100 = war scare). Higher tension makes Western credit dearer\nand weakens your negotiating position.",
	"Your influence on it": "How much your own decisions (army, border, crises) push tension up (+) or down (−).",
	"Defence": "Defence budget level of the National People's Army. Pleases Moscow, costs national income.",
	"Border": "How tightly the border is sealed. Stricter = less emigration, but the West notices.",
	"Moscow": "Relations with Moscow (0–100). Low relations plus reforms build Soviet pressure.",
	"Moscow relations": "Relations with Moscow (0–100). Low relations plus reforms build Soviet pressure.",
	"Soviet pressure": "Builds while Moscow relations are below 40 and you run a reform course.\nAt the limit Soviet troops intervene.",
	"Reform course": "How far your reforms have moved away from the Soviet model.",
	"Prestige": "The Republic's standing at home and abroad, measured against the Federal Republic (0–100).\nFollows the historical triumphs; you push it up or down.",
	"Your influence on prestige": "How far your own choices (sport, doping, boycotts, chips) moved prestige above (+) or below (−) history.\nLifts satisfaction, negotiating power and backing.",
	"Income per head vs. FRG": "National income per head as a share of the Federal Republic (official GDR figures).",
	"Consumption vs. FRG": "Consumption per head as a share of the Federal Republic – what people see on West German TV.",
	"Last Olympics GDR : FRG": "Medals at the last summer Games: GDR against the Federal Republic.",
	"Athletes' strength": "Strength of the elite athletes (1.00 = historical). Follows sports funding with a lag of years.",
	"Olympic gold GDR : FRG": "Gold medals at all summer Games so far.",
	"Chip programme progress": "Progress of the microelectronics programme. Each memory chip needs a certain level.",
	# trade & resources
	"Clearing balance": "Balance of your RGW clearing account in transfer roubles (XTR).\nBelow the limit the RGW partners stop delivering on credit.",
	"Limit": "Lowest clearing balance the RGW partners accept.",
	"Resources short": "Raw materials that could not be covered last year – the works that need them produced less.",
	"Extra RGW cost": "Transfer roubles paid last year for extra RGW deliveries beyond the plan imports.",
	"Deposits < 15 yrs": "Deposits that will be exhausted within 15 years at the current rate of extraction.",
	"Raw materials": "Stockpile of raw materials. Released to the works when a resource runs short.",
	"Consumer goods for shops": "Stockpile of consumer goods. Goes to the shops and soaks up the purchasing-power overhang.",
}

## Tooltips of the pages / tabs, by screen id → page id.
const PAGES := {
	"economy": {
		"overview": "Key figures and the four main charts of the economy",
		"budget": "Revenue and expenditure of the state – set taxes, prices and spending",
		"valuta": "Hard currency: Western debt, export drive and consumer imports",
		"machinery": "Buy complete Western machinery packages for your works",
		"construction": "Construction fund and all building projects in queue order",
		"income": "Output, investment, technology and where growth came from",
		"living": "Population, emigration, living conditions and housing",
	},
	"foreign": {
		"overview": "Cold War tension and how you influence it",
		"military": "Defence budget and border regime",
		"moscow": "Relations with Moscow and the risk of Soviet intervention",
		"bloc": "The other Eastern bloc states – relations and influence",
		"west": "The Federal Republic as your yardstick: scoreboard and prestige",
		"sport": "Elite sport, doping, the Olympic Games and the chip race",
	},
	"politburo": {
		"chamber": "The Politbüro and Central Committee, bills under consultation and the vote",
		"cadres": "Promote your cadres into the Central Committee, retire opponents",
		"demands": "Your pledges and what the factions demand of you",
		"laws": "The core laws of the Republic and the reforms each allows – propose a change as a bill",
		"history": "Every bill with its course, and the Politbüro log",
	},
	"industry": {
		"kombinate": "All Kombinate with their works – expand, modernise, overhaul",
		"regions": "The 15 Bezirke: logistics, pollution, wear and mood",
		"stock": "Stockpiled machines, raw materials and consumer goods",
	},
	"resources": {
		"balance": "How each raw material was covered last year",
		"deposits": "Deposits by resource with remaining reserves",
	},
}

## What each map mode shows (the "i" next to the map-mode title).
const MAP_MODES := {
	"plan": "Plan fulfilment per Bezirk: output of its works against their plan.\nThe greener, the better the plan is fulfilled.",
	"output": "Industrial output per Bezirk (bn M a year).",
	"industry": "The leading industry of each Bezirk (the good it produces most).",
	"tech": "Average technology level of the works in each Bezirk.",
	"productivity": "Output per worker in each Bezirk.",
	"resources": "Deposits of raw materials and where they lie.",
	"energy": "Energy and fuel production per Bezirk.",
	"pollution": "Air and water pollution – from lignite, chemistry and power stations.\nHurts the mood; filters bring it down.",
	"logistics": "Transport & supply: how well rail and road serve the Bezirk.\nPoor logistics costs output.",
	"population": "Population per Bezirk.",
	"satisfaction": "Mood per Bezirk – where unrest is most likely.",
	"construction": "Building projects under way (crane = number of projects).\nIn build mode, click a Bezirk to build there.",
	"wear": "Average wear of the plants in each Bezirk.",
	"western": "Western machinery installed or on order per Bezirk.",
}


static func term(caption: String) -> String:
	return TERMS.get(caption, "")


static func page(screen: String, id: String) -> String:
	return PAGES.get(screen, {}).get(id, "")
