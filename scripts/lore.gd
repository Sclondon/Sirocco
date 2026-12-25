class_name Lore
## Every world's lore, shown on its page (scripts/ui/planet_page.gd; the user, 2026-12-25: "make it so when you click
## on a planet it opens up its lore page"). Keyed by the planet's name in Data.PLANETS; tools/planet_page_check.gd
## says when one is missing. To change a world's words, change them here.
## The words are Claude's, after the houses in DESIGN.md and GuildArchive's six entries. Two to four short sentences.
## Systems change hands in a run, so a text names the house whose seat a world is, never which side holds it now.
## The real stars (Data.SYSTEMS "real") and the Solar System's facts are true ones.

const TEXT := {
	# Ossuren
	"Zahra": "Seat of House Ossuren. Its cities walk: hide domes on legs, following the ore across the sand. The star is a hypergiant that dims and flares every few decades, and the caravans count generations by it.",
	"Ennedi": "Shallow seas over black rock, ringed with beaches of natural glass. Ossuren families come here to cut it. The oldest pieces are never sold.",
	# Vael
	"Kesh": "An ice world under a cluster so bright that ships dim their viewports on approach. Water leaves under Vael's seal, and every cask is weighed twice. Vael permits no mines here.",
	"Ourika": "A rose-coloured giant with thin rings. Silk is spun on platforms in the upper cloud, where the thread can hang for miles without touching anything.",
	"Nefta": "Seat of House Vael. The house began as well keepers, and its palaces are still built around still pools. Petitioners wait beside the water until it is calm.",
	# Karst
	"Siwa": "Seat of House Karst. The foundries have not been cold in four hundred years. Its lakes are green with metal, and nobody swims in them.",
	"Tamar": "Half the surface is molten. Karst's crews work the crust between eruptions and are paid by the hour, not the ton. The sun is a red supergiant that fills much of the sky.",
	# Aurelline
	"Hadra": "Salt flats over a buried city. No one knows who built it. Aurelline sells what comes up and keeps a list of what should not have.",
	"Dakhla": "Seat of House Aurelline, a palace city floating in the cloud tops of a giant. Its bankers hold the debts of every other house. The gilding is real.",
	"Amaranth": "One of the four spice worlds. The sand is deep pink and stains whatever it touches. Dealers can be known by their hands.",
	# Nacre
	"Corvel": "Seat of House Nacre. The forests are coral pink and the towers are grown, not built. Its physicians treat anyone who lands, from any side.",
	"Brisk": "A small grey world with no air. It sends Corvel ore and salt, and Corvel sends it everything else.",
	# Rusk
	"Ochre": "Seat of House Rusk, and one of the four spice worlds. Rusk raided the spice convoys until it owned what they carried. Dunes cover most of it; the towns are old hulls, half buried.",
	"Tallow": "A pale giant with broad rings and no port. Rusk's raiders once hid in the rings. Some of their caches have never been found.",
	"Sennet": "An ice moon of Tallow. Its lamps were the only lights for raiders coming home, and they are still lit.",
	# Astrel
	"Vesper": "Seat of House Astrel. Ash keeps the sky dark at noon, so the observatories never close. Every chart in use was checked here first.",
	"Grail": "White salt and violet canyons. Astrel's first navigators are buried here with their instruments, still running.",
	# Verdane
	"Lumen": "Seat of House Verdane. It was bare rock when the first gardeners landed. The oldest tree on it is nine hundred years old and has a guard.",
	"Pell": "Lumen's moon. Verdane keeps its seed vault here, in the cold: one of everything that has ever grown.",
	"Halcyon": "An ice world Verdane means to thaw. The work is planned to take six thousand years, and is on schedule.",
	# Corith
	"Aurel": "The palace world: white ziggurats, and an avenue that takes a day to walk. The court sits here when the Emperor is not at Sol.",
	"Regalia": "A giant with wide rings, kept by the throne. Its star is among the most luminous known, and the court reads its flares as omens. Ships may orbit. None may dock.",
	"Crest": "A moon of Regalia, kept for ceremony. Every emperor since the second has been crowned here, in a hall of plain glass.",
	"Bastion": "The throne's garrison. The guns point outward and inward.",
	# Lirr
	"Cinder": "Seat of House Lirr. Its crystals grow in the heat around the lava fields. A good lens takes thirty years, and is started by one maker and finished by another.",
	"Mire": "Acid marsh from pole to pole. Lirr tests its glass here. Nobody lives on it by choice.",
	"Cerule": "One of the four spice worlds. The blue of its dunes shifts as you walk past them. Lirr was grinding lenses from the sand before anyone thought to burn it.",
	# Rhime
	"Glacis": "Seat of House Rhime. Its towns are cut deep in the ice, away from the star. Eta Carinae has nearly torn itself apart once already, and Rhime expects it to try again.",
	"Pale": "A quiet giant tipped on its side, with thin upright rings. Rhime sounds one bell for every ship lost here.",
	"Sleet": "A moon of Pale. The first Rhime settlement was here. It lasted one winter, which was eleven years long.",
	# Solenne
	"Mirage": "Seat of House Solenne. Mirror fields cover the glass plains and send the light to the towers. From orbit it can look like a second sun.",
	# Sable
	"Shroud": "Seat of House Sable. No map of it has ever been sold, though many have been offered. Pirates use its ports, and Sable does not discuss it.",
	"Solferine": "One of the four spice worlds, and the most dangerous. The dunes are black glass, cracked with fire. Its spice is the strongest there is.",
	# Sol
	"Mercury": "The closest world to the Sun. A day here, sunrise to sunrise, lasts two of its years. The ice in its polar craters has never seen light.",
	"Venus": "The cloud is acid and the ground is hot enough to melt lead. The old probes are still down there, crushed.",
	"Earth": "Where people come from. The Emperor keeps his seat at Sol for that reason alone. The oldest charts still give every distance from here.",
	"Mars": "The first world people settled after their own. The oldest domes are kept as they were. The dust still gets in.",
	"Jupiter": "The largest world at Sol. Its red storm has been turning since before anyone could see it. There is nowhere to land.",
	"Saturn": "The rings are nearly all water ice, and in most places no thicker than a house. Cutting them is forbidden, and has been tried.",
	"Uranus": "It lies on its side, so each pole has forty-two years of day and then forty-two of night.",
	"Neptune": "The last world out from the Sun, with the fastest winds at Sol. It was found by arithmetic before anyone saw it.",
	"Moon": "The first other world anyone walked on. With no wind to move them, the first footprints are still there.",
	"Io": "Jupiter's pull keeps it molten inside, and hundreds of volcanoes repaint it. No map of Io stays right for long.",
	"Europa": "Ice over a dark sea, kept liquid by Jupiter's pull. Cutters work the shell in blocks and keep whatever they find frozen in it. Crews do not stay long: the radiation is bad.",
	"Ganymede": "The largest moon at Sol, bigger than Mercury. It has a magnetic field of its own, and faint auroras to go with it.",
	"Callisto": "The most cratered ground at Sol, and very little has happened to it since. It lies outside the worst of Jupiter's radiation, so crews from Europa rest here.",
	"Titan": "Saturn's largest moon. It has rain, rivers and seas, all of them methane. The air is so thick, and the pull so weak, that a person with wings can fly.",
	# Ivren
	"Halde": "Desert at the edge of the charts. Its people wear silk against the sand, and no one passes through on the way to anywhere else.",
	"Wenna": "A violet giant with rings that stand upright. Glass is blown in orbit, where there is no weight to spoil it.",
	# Calder
	"Brae": "Cold, clear and nearly empty. Its star cluster is thought to have been pulled from another galaxy. The nights are crowded with old stars.",
	"Tolt": "Bare grey rock with one deep valley that holds air. Everything alive on Tolt lives in it.",
	# Thessa
	"Cairn": "Miners stack a stone for each year they come back. The lava takes the stacks, and they start again.",
	"Mereth": "Ocean and weather, and a few green islands. The silk boats are out for months and steer by the swell.",
	# Ombral
	"Sorrel": "A dry seabed. The wrecks on it are ships for sailing water, and older than any house.",
	"Parr": "A banded giant. Its one port drifts with the wind and comes round again every nine days.",
	# Fenn
	"Ashby": "Dark blue glass plains, smooth enough to land on anywhere. The sky is full of stars still forming.",
	"Wick": "Pale dunes. Each house keeps a lamp in the window all night, and no one will say who began it.",
	# Yarrow
	"Tarn": "One deep ocean. Divers have been as far down as eleven miles and heard something below that.",
	"Gorse": "A dry little ore world. It has two towns, and they do not speak.",
	# Sedge
	"Quill": "Snow plains cut by long blue cracks. Its star cluster is one of the smallest known, and the sky is almost black.",
	"Dross": "Someone smelted metal here before the houses existed. The slag heaps are the size of hills, and people dig them for relics.",
	# Varn
	"Lusk": "A blue giant with slow storms. Pilots learn to fly in them, and most of the ones who stay are teachers.",
	"Scree": "A small world of loose stone. It is still settling, and the towns are built on skids.",
	# Ilis
	"Rook": "Ilis is the heart of a small galaxy that the Milky Way is slowly taking in, so Rook's stars came from elsewhere. So did its relics.",
	"Hollin": "White salt under a crowded sky. There is no night to speak of, and the people sleep in cellars.",
	# Tamsin
	"Fable": "A warm ocean world, long thought to be a sailors' story. It was charted twice and lost both times.",
	"Gloam": "Its glass is dark green and the light comes through it like evening. Tamsin's traders winter here.",
	# Orrin
	"Wold": "Low gold hills on the far side of the core. Ships from the houses take so long to arrive that their news is history.",
	"Cress": "An ice world with green things living in the cracks. No one planted them.",
}


static func of(i: int) -> String:
	return String(TEXT.get(Data.planet_name(i), ""))
