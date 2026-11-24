# Timberline: Game Logic (draft v1)

All numbers are starting guesses to be tuned in play. Time is in game minutes unless stated.

## 1. Time and weather
- 1 game day = 24 real minutes (1 real second = 1 game minute). Sunrise 07:00, sunset 17:00 in deep winter, 20:00 early on.
- Days get shorter as the season deepens: the game starts in late autumn and reaches deep winter around day 30.
- Weather states: clear, light snow, heavy snow, wind, blizzard. Chosen each morning from a forecast
  (radio in the cabin shows tomorrow's weather, accurate about 80% of the time).
- Outdoor temperature = base for the day (falls over the season) + weather modifier + time of day + altitude.

## 2. Warmth (the core survival system)
- Body warmth: 0 to 100. Starts at 100.
- Drain per game minute outside = outdoor cold - clothing insulation, never below 0.
  - Example: cold 1.0/min, tier-1 gear halves it, tier-3 gear drops it to a tenth.
- Recovery: standing near a fire or inside a heated room restores 2/min; hot food and drink give a one-off boost and a
  short warm buff.
- Below 40: screen frosts and the player slows. Below 15: stamina doesn't recover and vision narrows.
  At 0: you pass out and wake at the cabin or bunker (see failure).
- Wetness: wading water or falling in snow adds wetness, which doubles cold drain until you dry by a fire.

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

## 5. Building the cabin
- Upgrades are projects with a material list (planks, firewood, nails, glass, insulation).
- Stages: shack -> sealed shack -> cabin -> lodge. Each stage raises insulation, storage and available furniture.
- Materials can be cut yourself (planks, beams) or bought in town (nails, glass, insulation, fixtures).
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
- Walking the road takes about 25 real minutes each way early on; driving is about 4.

## 9. Wildlife events
- A director rolls once per game day to see whether an event can start, with weather and area limits.
- Max one event per day, and never in the first 3 days or while the player is inside.
- Telegraph first: tracks, howls, noises and animals seen at a distance for 30-60 s before any danger.
- Wolves: a pack circles at distance and closes in if you keep working; flares, fire and the truck drive them off.
  You can wait them out at the cabin. Chopping near them is unsafe.
- Bear: appears at the forest edge. Standing tall, noise or bear spray repels it; running works only to the truck or cabin.
- Blizzard: forecast sometimes warns. Visibility drops, drain climbs, tracks fade. You need shelter in time.
  Surviving builds nothing special, but being caught out without gear costs items or condition.
- Damage: events hurt your health and warmth, not a death spiral; getting back to shelter always possible if you react.

## 10. Failure and recovery
- Health 0 or warmth 0: the player collapses and wakes at the cabin (or the bunker if closest).
- Penalty: lose part of the carried items or cash, a day passes, and the gear takes some wear.
- No hard permadeath. The game stays cozy; consequences are time and resources.

## 11. Story and progression
- Story chapters unlock from milestones: first night, road opened, first breakfast in town, bunker found, etc.
- Diner owner trust grows with each visit, and his stories point to bunker clues.
- Bunker: found by roaming (metal sound patch), hatch reveal, then restore in stages (power, heat, storage).
- Chapters end in a gentle conclusion, then the game keeps running as a sandbox.

## 12. Save and difficulty
- Autosave on sleep and at the diner. Manual save at any time in safe areas.
- Difficulty options: cold strength, wildlife frequency, fuel burn, stamina cost.

## 13. First prototype scope
- Cabin shell with a furnace, one axe, 10 trees, a warmth meter, day/night, sleep, and fuel burning.
- No town and no truck yet. Goal: prove that the chop -> carry -> burn -> survive loop is fun.

## Open questions
- How hard should the cold be on a first playthrough: forgiving or tense?
- Should hunger and food be a real system, or only breakfast buffs?
- Do tools wear out and need replacing?
- Is there a map and compass, or only landmarks?
- Should the player be able to craft at home, or only buy?
