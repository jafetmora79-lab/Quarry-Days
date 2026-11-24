# Timberline: where the game is vs. the plan

Reviewed against DESIGN.md and GAME_LOGIC.md after phases 1-3 (survival loop, town and economy, saving and map, truck and storm-blocked road).

## A. Logic errors and loopholes in what is already built

1. **Sleeping skips time for free.** `Survival.sleep()` jumps to 07:00 from any hour (sleep at 08:00 and you lose 23 hours), refills stamina fully,
   and nothing happens if the furnace runs dry while you sleep. The plan says you "wake cold with a penalty" and that fuel at night is the main danger.
   Fix: only allow sleep after about 17:00 or when stamina is low; simulate the night in steps (fuel, warmth, hunger) and wake cold if the fire died.
2. **A pillar is broken: "everything you build comes from the land you cut".** Cabin projects cost only money. Wood only turns into cash.
   Fix: projects need materials too (planks made from your own logs at the workshop or sawmill, plus bought nails, glass, insulation).
3. **The daily breakfast ritual is not enforced.** Three cans (nine with the cellar) skip the diner for days, breakfast costs $6, hunger 0 does nothing,
   and you do not wake hungry. Fix: wake hungry (about 30), fewer and weaker cans, slowness at hunger 0, breakfast tied to the day's buff.
4. **Trip length is far below the plan.** Plan: about 8 minutes on foot, 3 by truck. Now: the road is 646 m, about 2.7 min walking (1.7 sprinting) and about 1 min by truck.
   The town trip is cheap and the truck barely matters. Fix: a much longer switchback road, or a bigger map.
5. **Shops have no opening hours** (plan: they close at night). The diner serves breakfast at 3 a.m.
6. **Collapse has no penalty.** Plan: lose part of what you carry or some cash, a day passes, gear takes some wear. Now: some time passes and you wake with 40 warmth.
7. **Cold rules missing:** stamina does not stop recovering below 15 warmth, vision does not narrow, no wetness, no cabin cooling curve (fire out means cold immediately),
   no per-room temperature, outdoor cold never changes (`outside_cold` is a constant 1.0).
8. **Names clash.** The diner calls the first owner "Harlan" and the player's finished lodge reads "HARLAN LODGE", while the player's name candidate was Walt Harlan.
   The repo is "Timberlane", the game "Timberline". Pick the player's name and the lodge sign.
9. **Walking through drifts but not trees** is fine, but nothing shows blockages or cleared segments on the minimap (plan: cleared segments drawn as they open).
10. **Town trust only raises the mill quota.** Plan: shops also offer more as trust and gear tier grow.

## B. Plan items not built yet (by impact)

- **Seasons and weather:** days never shorten, no weather states (light/heavy snow, wind), no blizzard, no radio forecast, no winter plateau.
- **Wildlife and danger:** wolves, bear, blizzard, a deer in the road; flares, bear spray, hunting rifle.
- **Truck depth:** fuel, condition, bed capacity (carry logs), chains, ice and snow grip, plough, engine upgrades, road segment states (rough, graded).
- **Hauling progression:** sled, weight slowing you down, the truck bed.
- **Tools and crafting:** chainsaw, planks, saw bench, crafted furniture; boots, gloves and hats.
- **Bunker and story:** the metal-sound patch, the hatch, restoration stages, the generator, story milestones, the sandbox ending.
- **Cabin:** the bedroom extension as a real room, stove cooking, furniture placement (it is auto-placed now), per-room heat.
- **Town life:** walking NPCs, furnished interiors, trust-based stock.
- **Difficulty options** (cold strength, wildlife frequency, fuel burn, stamina cost).

## C. Suggested order

1. Fix section A items 1, 2, 3, 5 and 6 (they break the survival and economy loops that are already in).
2. Seasons and weather, with the blizzard.
3. Truck depth and hauling (fuel, bed, sled), plus a longer road.
4. Wildlife.
5. Bunker, generator and story.
6. Polish: models, sound, NPCs.
