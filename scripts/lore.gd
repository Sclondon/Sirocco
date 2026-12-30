class_name Lore
## Every world's lore, shown on its page (scripts/ui/planet_page.gd; the user, 2026-12-25: "make it so when you click
## on a planet it opens up its lore page"). Keyed by the planet's name in Data.PLANETS; tools/planet_page_check.gd
## says when one is missing. To change a world's words, change them here.
## The words are ChatGPT's, as it wrote them (the user, 2026-12-26: "The lore should be written by chat gpt"), from the
## game's facts: DESIGN.md's houses and each row's look and trade. About 140 to 200 characters each.
## Systems change hands in a run, so a text names the house whose seat a world is, never which side holds it now.

const TEXT := {
	# Ossuren
	"Zahra": "Seat of House Ossuren. The first crawler cities followed buried ore seams across the highlands. Caravan families still register their dead at roadside rib arches.",
	"Ennedi": "Glass cutters work the shallow seas, harvesting sheets from the dark seabed. Old caravan wells are still maintained, though few now hold water.",
	# Vael
	"Kesh": "Ice crews maintain deep-bore pumps and carry water in insulated tank trains. The open seas are left unharvested during the coldest part of each local year.",
	"Ourika": "Silk merchants operate from a floating port beneath the rings. Their contracts are traditionally woven into narrow bands, and disputed agreements are cut in half.",
	"Nefta": "Seat of House Vael. Its island cisterns supply passing fleets, while silk houses maintain storm shelters for visiting crews. Every harbour keeps a dry dock.",
	# Karst
	"Siwa": "Seat of House Karst. Foundries process ore beside the acid lakes, using sealed channels to cool their machinery. Workers traditionally leave one tool unfinished.",
	"Tamar": "Ore crews extract metal from the lava fields using temporary smelters. Their camps move whenever a new flow crosses an established haul road.",
	# Aurelline
	"Hadra": "Relic hunters search the crater floors for objects exposed by shifting salt. Finds are catalogued by weight and material, never by their presumed age or origin.",
	"Dakhla": "Seat of House Aurelline. The palace city trades in relics and commissioned art. Its oldest gallery contains thousands of empty frames, each bearing a donor's name.",
	"Amaranth": "Spice harvesters mark their routes with buried ceramic plates, since dunes erase surface tracks. The fine spice is stored in sealed glass before export.",
	# Nacre
	"Corvel": "Seat of House Nacre. Reef growers cultivate glass and maintain freshwater nurseries for passing ships. Local healers keep records on shell tablets that can be replanted.",
	"Brisk": "Ore and salt crews work from sealed extraction camps. Labor contracts are often paid in advance, and abandoned equipment is left where it stops working.",
	# Rusk
	"Ochre": "Seat of House Rusk. Spice crews work the deep dunes alongside independent ore salvagers. Old raider hulls serve as depots, and some still carry their original names.",
	"Tallow": "Its broad rings provide a useful landmark for ships crossing the system. Salvagers occasionally search the ring plane, though no permanent port has survived there.",
	"Sennet": "Ice crews cut glass-bearing deposits beneath the surface and ship the blocks to nearby systems. The oldest mining shelters remain sealed, with their lights still running.",
	# Astrel
	"Vesper": "Seat of House Astrel. Observatory crews time the lava tides against distant stars. The local day is divided by the shadows cast from bronze towers.",
	"Grail": "Salt miners work around the crater rims, while relic hunters search the exposed ground below. Pale stones found here are often mistaken for ordinary salt.",
	# Verdane
	"Lumen": "Seat of House Verdane. Garden terraces supply food and silk to nearby systems. Some coastal forests are cultivated entirely underwater, with harvesters working from glass diving bells.",
	"Pell": "Lumen's only moon has no port. Verdane botanists use sealed chambers beneath the surface to study how seeds respond to prolonged isolation from sunlight.",
	"Halcyon": "Verdane researchers once used the ice fields to trial cold-resistant crops. The abandoned greenhouses remain frozen beneath the surface, with their plants still growing slowly.",
	# Corith
	"Aurel": "Seat of the Imperial House and palace world. Imperial ceremonies follow strict processions between the white cities. The palace kitchens import their water rather than draw from local seas.",
	"Regalia": "Its wide rings are studied by imperial astronomers, who use them to calibrate long-range instruments. No settlement has been established in the upper atmosphere.",
	"Crest": "The port supplies passing ships with locally grown organics. Its glass plains freeze into broad sheets, and landing crews wait for the surface to settle before unloading.",
	"Bastion": "Imperial garrisons train here in isolation from the settled worlds. The grey plains are planted with hardy food crops, and every regiment tends its own field.",
	# Lirr
	"Cinder": "Seat of House Lirr. Crystal growers work beside the lava seas, using controlled cooling to produce glass of exceptional clarity. Even common windows are cut to exact dimensions.",
	"Mire": "Its acid marshes support little permanent life, but specialist collectors gather resilient organisms beneath the cloud cover. Landing parties use sealed walkways to reach the few dry islands.",
	"Cerule": "The dunes of Cerule support a spreading blue slime mold that produces the substance bearing the world's name. Cerule is one of four xenogenetic spices, a hyper-efficient and addictive organosubstance used as fertilizer, universal food and the backbone of the food factory planets.",
	# Rhime
	"Glacis": "Seat of House Rhime. Ice miners supply water and coolant to distant fleets. Families live in buried bunkers, where meals are traditionally shared in complete silence during storms.",
	"Pale": "The ice giant's rings are a hazard to passing ships. Rhime prospectors once proposed a harvesting station, but the cost of maintaining it proved too high.",
	"Sleet": "Pale's tiny moon is covered in water ice. Rhime climbers once used its frozen slopes to practise hauling heavy loads, and the old climbing routes are still marked with iron stakes.",
	# Solenne
	"Mirage": "Seat of House Solenne. Mirror fields collect sunlight for export, while glassworkers shape the amber deposits into lenses. At dusk, the towers turn their mirrors away from the settlements.",
	# Sable
	"Shroud": "Seat of House Sable. Couriers depart from hidden landing grounds beneath the cloud cover. Local markets trade in maps, untraceable messages and relics with their identifying marks removed.",
	"Solferine": "Spice crews work only in sealed suits near the glowing fissures. Its powerful spice is transported in small quantities, since even a minor leak can contaminate an entire cargo hold.",
	# Sol
	"Mercury": "A day on Mercury lasts longer than its year. Imperial clockmakers once used the slow passage of the Sun across its sky to test mechanical timepieces.",
	"Venus": "Venus rotates in the opposite direction to most planets. Imperial chemists harvest its upper clouds for compounds used in industrial glassmaking.",
	"Earth": "Humanity's original home, now a source of silk and organic goods. Its surviving cities occupy a fraction of the old settled land, while vast regions have returned to wilderness.",
	"Mars": "Mining settlements extract ore from the ancient volcanic terrain. The dry river valleys attract relic hunters, though most exposed structures have been buried beneath dust.",
	"Jupiter": "Jupiter's Great Red Spot is a storm larger than Earth that has persisted for centuries. Imperial weather houses sell forecasts based on its changing shape.",
	"Saturn": "Saturn's rings are made mostly of countless pieces of water ice. Imperial merchants once used their shifting brightness to time cargo departures across the outer system.",
	"Uranus": "Uranus rotates almost on its side, giving its poles decades of continuous sunlight or darkness. Imperial engineers tested long-duration power cells beneath its cloud tops.",
	"Neptune": "Neptune has supersonic winds, among the fastest measured in the Solar System. Imperial pilots use its atmosphere to test the stability of unmanned cargo gliders.",
	"Moon": "Earth's moon supplies glass to nearby ports. Its low gravity makes loading easy, but fine dust gets into machinery and damages seals unless removed carefully.",
	"Io": "Io has hundreds of active volcanoes, driven by tidal heating from Jupiter. Karst engineers once tested heat-resistant mining equipment against its constant eruptions.",
	"Europa": "A small port supplies passing ships with water drawn from beneath the ice. The buried ocean is kept out of public surveys, despite repeated requests from Nacre researchers.",
	"Ganymede": "Ganymede is the only moon known to have its own magnetic field. Imperial metalworkers once used its auroras to study how magnetic fields affect charged ore particles.",
	"Callisto": "Callisto's ancient surface is covered in impact craters, with almost no signs of geological renewal. Relic traders prize meteorites collected from its oldest basins.",
	"Titan": "Ore crews work beneath the orange haze, using sealed machinery to operate in the cold. Methane lakes and rivers shape the local terrain, and landing crews keep clear of their shores.",
	# Ivren
	"Halde": "The first settlers arrived as a failed mining expedition and stayed when their ships could not make the return journey. Their descendants still build homes around the original landing site.",
	"Wenna": "Its floating port was assembled from cargo platforms after an earlier station broke apart. Glass merchants now occupy the upper decks, while relic buyers gather in the old docking ring.",
	# Calder
	"Brae": "The port began as a water depot for ships stranded during a long supply interruption. Its glassworkers use ice from the open sea to cool their furnaces, leaving pale marks in the shoreline.",
	"Tolt": "Organics are grown in heated underground chambers, with each settlement competing to produce the first harvest after the long dark. Visitors are rarely invited below ground.",
	# Thessa
	"Cairn": "The first ore crews built their smelters beside the lava channels to save on fuel. Their descendants still use the same sites, though the flows have buried several early settlements.",
	"Mereth": "Island communities build their silk houses above the high-water mark. Glass is worked in open-sided workshops, where the sea breeze carries away the heat.",
	# Ombral
	"Sorrel": "Relic hunters search the salt flats after the acid lakes recede. Local glassworkers favour cloudy finishes, since perfectly clear glass is difficult to produce here.",
	"Parr": "Its floating port began as a livestock station, before organics became the more profitable cargo. The old feeding decks are now used as public markets.",
	# Fenn
	"Ashby": "The first glassworks were built using fragments of naturally fused ground. Their furnaces still operate around the original foundations, despite repeated attempts to relocate them.",
	"Wick": "Silk growers work in sheltered compounds between the dunes. Relic buyers arrive from distant systems, and the port's only public building is a large covered auction hall.",
	# Yarrow
	"Tarn": "Water crews work from floating settlements above the deep ocean. Organics are harvested from the upper waters, but the deeper currents remain largely unexplored.",
	"Gorse": "Ore prospectors once crossed the surface on foot, marking promising deposits with piles of brown stone. Those markers now form a crude network of paths between the port and the mines.",
	# Sedge
	"Quill": "Water and silk shipments leave through a port built into the ice. The local settlements hold an annual lights festival during the longest period of darkness.",
	"Dross": "Relic hunters search the cooled margins of the lava fields. The port's market is busiest after eruptions, when fresh ground exposes objects buried for generations.",
	# Varn
	"Lusk": "The floating port is built around a glassworks that uses the planet's upper atmosphere for cooling. Silk merchants occupy the outer platforms, where the movement is less noticeable.",
	"Scree": "Ore crews work in short shifts to avoid overheating their machinery. Organics are grown in sealed containers, and the port imports nearly everything needed to keep them alive.",
	# Ilis
	"Rook": "Its first settlement formed around a wrecked survey vessel, whose cargo became the foundation of the local relic trade. The original hull remains at the centre of the port.",
	"Hollin": "Glassworkers draw material from the salt flats and use shallow acid lakes to separate impurities. The process produces a distinctive green tint that is difficult to reproduce elsewhere.",
	# Tamsin
	"Fable": "The sandy islands support small water and silk settlements. Local pilots navigate between them using painted poles, since the channels change after every major storm.",
	"Gloam": "Glassworkers use the dark green deposits to make heavy panes for industrial buildings. The port's oldest structure is a greenhouse, still used to grow food for arriving crews.",
	# Orrin
	"Wold": "Ore and relic crews share the same inland routes, often competing for access to newly exposed deposits. The port has no paved streets, as the gold sand quickly buries them.",
	"Cress": "Organics are grown in heated caverns beneath the ice. The first settlers arrived with no livestock, and the descendants of their original seed stock remain the basis of local food production.",
}


static func of(i: int) -> String:
	return String(TEXT.get(Data.planet_name(i), ""))
