# Mountain Homestead (working title)

Status: playable. The original idea notes are kept below; see GAME_LOGIC.md (decisions section 13) and GAPS.md for what is built.

## Pitch
You are a ~40-year-old who finally did it: bought a big piece of land high on a snowy mountain
(great deal, you own all of it) to build the shack you always dreamed of. A few minutes by truck
below is a small snowy town. Cozy survival: chop trees, build and upgrade your home with the wood,
keep the furnace alive through freezing nights, drive to town for breakfast, supplies and better tools.

## Core loop
1. Morning: wake in the cabin, check the fire, wood stock and warmth.
2. Go out on the land: chop trees, haul logs (by hand early, by truck later).
3. Process: split logs, stack firewood, plank wood for building.
4. Drive to town: breakfast (buff), sell/buy, upgrade tools, buy materials and furniture.
5. Build: expand and improve the house with what you cut.
6. Evening: get back before dark, feed the furnace, survive the night. Repeat, colder each week.

## Pillars
- Cozy but with real stakes: the cold is the threat, not monsters.
- Everything you build comes from the land you cut.
- Visible progress: the shack grows from a ruin into a home.
- Two places, two moods: quiet mountain vs. warm small town.

## Systems (first thoughts)
- Warmth: body temperature, cabin temperature, furnace fuel burn rate, insulation upgrades.
- Chopping: axe tiers (hand axe, felling axe, chainsaw later), stamina, tree types and sizes.
- Wood: logs, firewood, planks; drying/seasoning is optional depth.
- Building: modular cabin (rooms, roof, windows, insulation, porch), placeable furniture.
- Truck: drive the mountain road, carry capacity, snow and ice, fuel; chains/upgrades later.
- Town: diner (breakfast buff, rumours), general store, hardware/tool shop, sawmill, a few NPCs.
- Time: day/night, weather, seasons deepening into winter; storms that block the road.
- Economy: sell surplus lumber for money, spend on tools and materials.

## Look and feel
Low-poly, snowy, warm interior light against cold exterior. Reuse Quarry Days' approach
(Godot 4.3, GL Compatibility, low-poly, Meshy models) where it fits.

## Decisions
- Single player only.
- First person.
- A gentle story: warm and personal, not wild. A reason you came home, the town's people,
  and something about the land's past that you uncover slowly while you rebuild.
- Character: ~40, worked hard for years, then quit his job, took his savings and bought the land because
  living up here was always his dream. No tragedy behind it: this is a man doing what he always wanted.
- After the story ends the game continues as a sandbox: keep working the land, earn money, and buy home
  decor and comforts (clocks, rugs, lamps, a radio, a bigger bed, trophies) plus further upgrades.
- Long-lived: many hours of play. Progress is paced by upgrades, so chopping and hauling stays satisfying.

## Progression (long game)
- Cabin: many upgrade stages (ruin -> shack -> cabin -> lodge): roof, walls, insulation, windows,
  second room, porch, workshop, cellar, better furnace, furniture.
- Tools: hand axe -> felling axe -> splitting maul -> chainsaw; better saw, sled, log carrier.
- Truck: beat-up pickup -> better engine, bigger bed, chains/snow tyres -> a proper work truck.
- Cold gear: coat, boots, gloves, hat, thermal layers; each tier lets you work longer in worse weather.
- Weapons / defence: flare, bear spray, hunting rifle later; used to scare off or defend, not a shooter.
- Town trust: the more you trade and talk, the more the shops offer and the story advances.

## Wildlife events (rare, random, only ~3 kinds)
1. Wolves: a pack is around; chopping is unsafe, you must wait, hold them off with fire/flares, or go home.
2. Bear: shows up while you're chopping; run to the cabin/truck or scare it with gear.
3. Blizzard: a whiteout rolls in while you're out; visibility drops, the cold bites fast, you must reach shelter (cabin, truck, a lean-to) or burn through gear to survive.
Rules: telegraphed (tracks, howls, noises), never unfair, and better gear makes them easier to handle.

## World and map
- One big hand-laid map, covered in forest, with mountains stretching to the horizon in every direction.
- Free roam: wide forest to chop in, explore and get a little lost in. Past a soft limit the game warns
  you ("too far, you could get lost out here") and turns you back instead of using an invisible wall.
- Layout: your land and cabin high on the mountain -> a winding switchback road down -> the town in the valley.
- Getting to town: walk, or drive the truck. The drive is part of the cozy feeling.
- The road: zigzag switchbacks through snowy forest. Random encounters on it, e.g. a deer standing in the
  road that you wait out or steer around; later maybe fallen branches or drifts.

## Opening arc: build the road first
1. Day one: no usable road. You walk down to town (on foot, longer and colder).
2. In town you buy the tools to clear the road (saw, shovel, axe, maybe a winch or gravel).
3. You clear and fix the trail up the mountain, bit by bit.
4. Once the road is open, the truck can make the trip. From then on the drive is a daily ritual.
The truck, the road and the town trip are the first big progression goal.

## The town
- Small snowy mountain town you can walk or drive around and explore, not just menus.
- Diner: you actually sit down and have breakfast (buff for the day); a choice at the table, then heading out.
- Tool shop: axes, saws, shovels, chainsaws and other tools (no weapon shop as such).
- Clothing store: coats, boots, gloves, hats, thermal gear.
- Furniture store: furniture and decor for the cabin (later clocks, rugs, lamps, radio).
- A few NPCs and ordinary houses you can walk into and look around, for town atmosphere only.
- Exact layout to be decided when we build it.

## The secret in the land: the buried bunker
- Somewhere out in the forest, hidden under snow and roots, is an abandoned underground bomb shelter.
- Discovery: while roaming, the player walks across a patch where the ground sounds like metal (footstep
  sound changes, a faint hollow clang). Clearing snow and brush reveals a rusted hatch.
- Inside: a small underground bunker, cold and dark at first. Old supplies, a bunk, a radio, notes and
  photos that tell a gentle story about who built it and why, and why the land was sold so cheap.
- Story stays warm and mysterious, not horror: the bunker is a place to restore, not a place to fear.
- Gameplay tie-ins: a second shelter during blizzards, extra storage, a workshop, a cellar for supplies,
  and clues that unlock with town trust (townsfolk remember the former owner).
- Sandbox afterwards: keep restoring and decorating the bunker as another home upgrade.

### Bunker backstory (decided)
A cold-war era family shelter built by the land's first owner. The old man who runs the diner knew him
as a kid. He opens up a little more each time you become a regular, and his stories point you to
the bunker's notes, the hidden spots and the reason the land sold so cheap.

## Names (chosen)
- Game: Timberline. Town: Pinecrest. Player: Jack Reyes. First owner: Samuel Harlan. Mountain: Whitepine Peak.

## Name ideas (original list)
- Character: Walt Harlan, Jack Reyes, Tom Brandt, Eli Corbin.
- Town: Pinecrest, Hollow Creek, Elk Ridge, Stillwater.
- Mountain: Mount Alder, Iron Crown, Cold Spur, Whitepine Peak.
- Game title: Timberline, High Pines, Winter Hearth, Own Two Feet.

## Open questions
- Which names do we pick?
- How big is the map and how long is the road (minutes of driving)?
- Does the story have a final milestone (the lodge completed, a winter survived)?

## First prototype (when we start for real)
One snowy slope, one ruined shack, a few choppable trees, an axe, a furnace with fuel and a
cold meter, and a day/night cycle. Prove that chopping, hauling and keeping warm is fun.
