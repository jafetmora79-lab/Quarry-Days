# Timberline: Game Logic (draft v1)

All numbers are starting guesses to be tuned in play. Time is in game minutes unless stated.

## 1. Time and weather
- 1 game day = 24 real minutes (1 real second = 1 game minute). Sunrise 07:00, sunset 17:00 in deep winter, 20:00 early on.
- Days get shorter as the season deepens: the game starts in late autumn and reaches deep winter around day 30.
- Weather states: clear, light snow, heavy snow, wind, blizzard. Chosen each morning from a forecast
  (radio in the cabin shows tomorrow's weather, accurate about 80% of the time).
- Outdoor temperature = base for the day (falls over the season) + weather modifier + time of day + altitude.

## 2. Warmth (the core survival system)
- Difficulty goal: forgiving. Cold is a gentle pressure early (long grace before real damage) and only gets tense
  in deep winter and blizzards. Warnings come early and recovery is always close.
- Body warmth: 0 to 100. Starts at 100.
- Drain per game minute outside = outdoor cold - clothing insulation, never below 0.
  - Example: cold 1.0/min, tier-1 gear halves it, tier-3 gear drops it to a tenth.
- Recovery: standing near a fire or inside a heated room restores 2/min; hot food and drink give a one-off boost and a
  short warm buff.
- Below 40: screen frosts and the player slows. Below 15: stamina doesn't recover and vision narrows.
  At 0: you pass out and wake at the cabin or bunker (see failure).
- Wetness: wading water or falling in snow adds wetness, which doubles cold drain until you dry by a fire.

## 2b. Hunger (daily breakfast)
- Hunger meter 0 to 100. You wake up hungry (about 30) every morning, so a trip to the diner is the daily ritual.
- Drains slowly (about 100 over a game day). Heavy work (chopping) drains faster.
- A diner breakfast fills most of the meter and gives a warmth and stamina buff for several hours.
- Low hunger (below 30): stamina regenerates slowly and warmth drains faster. At 0: weak and slowed, but you never die
  of hunger, you just can't work well until you eat.
- Emergency food at home (canned goods, bought in town) gives a small refill, so one bad day isn't a disaster, but only
  the diner gives the full buff.
- Later: a stove lets you cook simple meals from bought ingredients, never as good as the diner.

## 3. Cabin and furnace
- The cabin has an indoor temperature per room. Insulation level, windows and doors set how fast it loses heat.
- Furnace burns fuel: 1 log of firewood = 60 min at base efficiency; upgraded furnace stretches that.
- If the fire is out, indoor temperature falls toward the outdoor temperature over about 3 game hours.
- Sleeping: only allowed when you are warm enough indoors; sleeping skips to morning, and the furnace burns at half
  rate overnight. If the furnace runs out while you sleep, you wake cold with a penalty.
- Failure rule: running out of fuel at night is the main danger. It should be avoidable, not instant death.

## 4. Chopping and wood
- Trees have type, size and health. Bigger tree = more logs and more hits.
- Swing costs stamina (about 6). Stamina 100, regenerates 8/s resting, slower when cold.
- Axe tier sets damage and stamina cost per swing. Chainsaw drains fuel instead of stamina.
- Felled tree -> logs (long) -> cut to rounds -> split to firewood (splitting maul) or planks (sawmill/saw bench).
- Trees do not regrow quickly. Land has a finite count near the cabin, so you have to roam further over time.
- Carry limit: by hand about 2 logs, then log carrier, sled, then the truck bed. Weight slows movement.

## 4b. Tools do not wear out
- Tools never break. Each tier is simply better (more damage, less stamina, bigger capacity). Upgrades are pure progress.

## 5. Building the cabin
- Upgrades are projects with a material list (planks, firewood, nails, glass, insulation).
- Stages: shack -> sealed shack -> cabin -> lodge. Each stage raises insulation, storage and available furniture.
- Materials can be cut yourself (planks, beams) or bought in town (nails, glass, insulation, fixtures).
- Buy and build: some things are bought ready-made, others are crafted at home from your own wood and parts.
  Crafted: planks, firewood, simple furniture (table, shelf, bench), fences. Bought: nails, glass, insulation, stoves,
  tools, clothes, finer furniture.
- Furniture: placeable objects from the furniture store, snapped to a grid. Some give gameplay effects
  (better bed = faster rest, stove = cooking, radio = forecast, clock = shows time).

## 6. Economy
- Money from selling firewood, planks and logs in town (price depends on quality and how much the town needs).
- Spend on tools, clothing, furniture, fuel, truck parts.
- Prices rise slightly through winter for firewood, so winter stockpiling pays off.
- Sandbox endgame: reliable income, endless decor and comfort purchases.

## 7. The truck and the road
- Truck needs fuel, has a condition, and a bed with carry capacity.
- Road is a chain of segments. Each segment has a state: overgrown, blocked, rough, cleared, graded.
- Clearing a segment takes tools and time (saw fallen trees, shovel snow, fill ruts). Cleared segments stay cleared.
- Truck can only pass segments that are cleared; rough segments risk damage and slow driving.
- Ice and snow reduce grip. Chains and winter tyres are upgrades.
- Encounters on the road: a deer stands in the road. It moves on after 10-25 s, or you honk to speed it up.
  Hitting a deer damages the truck and costs money.
- Upgrades: engine, bed capacity, tyres, chains, plough blade, better truck later.

## 8. Town and trips
- The town has opening hours. Shops close at night, so you can't loot them.
- Diner: breakfast gives a warmth buff and a stamina buff for several hours. Sitting for the meal advances story talk.
- Prices and stock change as story trust and your gear tier go up.
- Walking the road takes about 8 real minutes each way (shortcut trails and a few points of interest keep it
  interesting); driving is about 3. There is no fast travel; only the first walk is a long one.

## 9. Wildlife events
- A director rolls once per game day to see whether an event can start, with weather and area limits.
- Max one event per day, and never in the first 3 days or while the player is inside.
- Telegraph first: tracks, howls, noises and animals seen at a distance for 30-60 s before any danger.
- Wolves: a pack circles at the edge of sight and loses interest; they back off if you walk at them. Flares (F) and bear spray (G) drive them off at once.
  They never hurt you. You can wait them out at the cabin. Tracks in the snow and howls warn you first.
- Bear: walks up, rears and roars to scare you off, then drops and leaves if you give it room (or run if you press it). It never hurts you. Flares and bear spray send it away at once.
- Blizzard: forecast sometimes warns. Visibility drops, drain climbs, tracks fade. You need shelter in time.
  Surviving builds nothing special, but being caught out without gear costs items or condition.
- Damage: decided to be none: the animals are tense and forgiving, never harmful (the cold is the only real threat).

## 10. Failure and recovery
- Health 0 or warmth 0: the player collapses and wakes at the cabin (or the bunker if closest).
- Penalty: lose a tenth of your cash (5 to 150) and half the wood you carry, and a day passes. Tools and gear never wear. Near the shelter you wake on its bunk; wood in its stash is safe.
- No hard permadeath. The game stays cozy; consequences are time and resources.

## 11. Story and progression
- No chapters. It is day after day with steady progress. Story beats are triggered by milestones and trust
  (first night, road opened, first breakfast in town, bunker found, and so on), never as a separate chapter screen.
- Diner owner trust grows with each visit, and his stories point to bunker clues.
- Bunker: found by roaming (metal sound patch), hatch reveal, then restore in stages: clear the hatch, get the door open,
  light and heat, storage, and then the generator.
- Generator (mid game): a big goal. Find or buy parts, repair a rusted generator, and keep it fuelled. Once running,
  the bunker has power for lights, radio, a heater and a workshop, and it works as a second shelter in blizzards.
- No day limit and no deadline. Everything is player-paced: a player can spend several days just chopping and selling
  wood to save money, and the story only moves when they do the things that move it (visit the diner, find the bunker,
  restore the generator). The winter deepens with time, but progress never expires or fails.
- The story reaches a gentle conclusion (the bunker's story told), then the game keeps running as a sandbox.

## 11b. Map and clock HUD (same style as Quarry Days)
- Reuse the Quarry Days corner minimap: a round map with a steel ring, rendered from an overhead camera, north up,
  centred on the player, with a player arrow and markers (cabin, road, town, bunker once found).
- Around the circle runs a thin clock bar showing the time of day: the ring is a 24-hour dial (or the sunrise to sunset arc),
  with a marker for the current time. It shows day and night at a glance: warm colour for day, dark blue for night,
  and a small sun/moon marker. A shorter bar or tick marks the furnace's remaining fuel can be added later.
- The map is drawn as the player explores (fog of war, like GTA): unexplored ground is dark or blank, and the area
  within a radius of the player is revealed as they walk, drive or chop through it. Explored areas stay on the map.
- Landmarks (cabin, town, bunker, the road) appear the first time they are seen. Cleared road segments are drawn as
  they open. Only the minimap and the full map screen use this; no paper map to buy.
- The revealed area is saved with the game.

## 12. Save and difficulty
- Autosave on sleep and at the diner. Manual save at any time in safe areas.
- Difficulty options: cold strength, wildlife frequency, fuel burn, stamina cost.

## 13. First prototype scope
- Cabin shell with a furnace, one axe, 10 trees, a warmth meter, day/night, sleep, and fuel burning.
- No town and no truck yet. Goal: prove that the chop -> carry -> burn -> survive loop is fun.

## Decisions so far
- Winter plateaus: cold deepens through the first weeks, then holds at a harsh but fair level, so long
  playthroughs never become unwinnable. Blizzards stay the occasional spike on top of it.
- Map is explore-to-reveal; no day limit; story is player-paced.
- Cold is forgiving.
- Real hunger system: daily trip to the diner.
- Tools never wear out.
- Both buying and crafting.
- Walks to town are about 8 minutes, not 25.

## Cold rules and sound (Phase 4)

- **Cabin heat (0-100).** The furnace builds it (3 per minute while it burns); with the fire out the logs leak it away (0.55 per minute x the outside cold x the cabin's leakiness, so insulation slows it). Above 35 the cabin keeps you warm; warming indoors scales with the heat. Even a cold cabin is out of the wind: half the cold drain.
- **Wetness (0-100).** Snowfall out in the open soaks you (up to 2.2 per minute in a blizzard, less in a good coat). Soaked, the cold drains up to 60% faster and breath comes back 20% slower. You dry by the fire (8 per minute), in a heated cabin (4), slowly in a cold one (1.2) or in clear weather (0.5).
- **Shivering** starts at 40 warmth and grows to freezing: you move up to 22% slower, your stamina cap falls by a third, stamina recovers at under half speed, the view narrows and goes pale, the camera trembles, and you hear your own breath.
- **Sound** (all synthesised, tools/make_sounds.py): wind that follows the weather and is muffled by walls and the truck's cab, the furnace crackling where it stands, snow and board footsteps, the axe and the falling tree, wolves howling from the direction they come from, the bear's huffing and roar, the truck's engine, and a slow generative piece of music that fades in storms, at night and while something dangerous is near. Pause menu: music and sound switches.

## 13. Added since the first draft (decisions)
- Names: the game is Timberline (the repo is Timberlane), the town Pinecrest, the player Jack Reyes, the old owner Samuel Harlan, the mountain Whitepine Peak. Change them freely.
- Safety kit: signal flares ($14, F) and bear spray ($40, G) at the tool shop.
- Truck: chains (storms slow it half as much), a plough blade (drive through snow drifts), tuned and big engines.
- Cold gear: wool hat, lined gloves and insulated boots, on top of the coat tiers.
- Trees: a felled tree leaves a solid stump with growth rings; it grows back as a sapling after four days.
- Furniture: M picks up the nearest piece inside the cabin and sets it down, R turns it. The bedroom project builds a partitioned corner with a nightstand lamp.
- Cooking: beans warmed on a burning furnace feed more than cold ones and warm you a little.
- The shelter: a buried hatch found by the hollow-ringing ground; a generator (parts from the tool shop, jerry-can fuel) gives light, heat, the radio forecast, a bench saw (logs into firewood), a stash crate (wood safe from a collapse) and a bunk to sleep on. Its last note ends the story; the game then continues as a sandbox.
- Townsfolk walk the streets by day and go in at dusk and in storms.
