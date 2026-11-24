# Mountain Homestead (working title)

Status: idea stage. Written so the idea isn't lost. Nothing is built yet.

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
3. Third event (to pick): a whiteout blizzard that traps you out, or a stranded traveller in need of help.
Rules: telegraphed (tracks, howls, noises), never unfair, and better gear makes them easier to handle.

## Open questions
- Ending: is there a final goal (the finished lodge), or does it stay open after the story?
- What is the third random event: blizzard or stranded traveller?
- Name of the character, the town and the mountain.
- How big is the land, and is it one hand-made map or generated?
- Story seed: why did the character come home, and what is the secret of the land?

## First prototype (when we start for real)
One snowy slope, one ruined shack, a few choppable trees, an axe, a furnace with fuel and a
cold meter, and a day/night cycle. Prove that chopping, hauling and keeping warm is fun.
