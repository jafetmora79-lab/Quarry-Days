# Timberline: the plan to compete

Two targets, one game.

| | OpenGame Game Jam #1 | Meshy Z-Axis Awards |
|---|---|---|
| Deadline | **18 Dec 2026, 11:59 pm PT** (3 weeks) | **24 Jan 2027, 23:59 UTC** (8 weeks) |
| What is judged | The live web build at close | A demo video + description (+ optional playable link) |
| Criteria | Creativity, depth, fun, performance, visual fidelity (equal) | Creativity 40%, craft 30%, AI innovation 30% |
| Meshy prize | Best use of Meshy: 62.5k / 37.5k / 25k credits | Best Use of Meshy: $5k / $3k / $1k cash |
| Main prizes | Best game $25k / $17.5k / $7.5k; per genre $2.5k / $1.5k / $1k | Gaming track $5k / $3k / $1k, 7 finalists $300 |
| Hard rules | Made during the jam (project started 24 Nov 2026: OK), runs in a desktop browser, no download, complete game, individual entrant 18+ | Finished after 1 Feb 2026, at least one key AI-made 3D asset, 18+ |

The OpenGame jam comes first: everything we build for it is also the Z-Axis entry, and the jam deadline forces the game to be finished.
Genre for the jam: **Shooter & survival** (survival) or **Simulation & management**. Survival fits better.

## Where the game stands (honest)

Strong: a cohesive winter valley, lots of systems that already work (cold, hunger, stamina, chopping and hauling, furnace, money and five shops,
cabin upgrades, truck, weather and blizzards, wildlife and predators, a town with people, a buried shelter with a story), and a lot of Meshy work
(house kit, plants, animals, the new mountains). The new HUD and menus.

What would lose us points with judges who play for 5 to 15 minutes:

1. **The first five minutes.** A long walk, no clear goal on screen, no teaching. Judges must understand the goal in 30 seconds and feel progress in 3 minutes.
2. **No ending.** OpenGame wants "a clear objective or a replayable loop"; the story ends in a sandbox but nothing on screen says what you are working toward.
3. **Game feel of the core action.** Chopping is a floating axe and a number. It needs weight: arms or gloves, impact, chips, sound, the tree's fall.
4. **People look like boxes.** The villagers are primitive figures next to Meshy buildings; that is the biggest visual-fidelity hit.
5. **Web performance.** About 37 s from page load to playable (the world is generated on load: terrain, 34,000 tree tries, batching). Jam target: under 10 s. And the web build does not draw 3D yet (being fixed now).
6. **Sound.** Synthesised loops; fine, but a judge notices.
7. **Items.** Felling axe, carrier and maul are only numbers; no chainsaw, sled or inventory.

## The plan (3 weeks to the jam)

### Week 1 (27 Nov to 3 Dec): it runs well in a browser, and the first 10 minutes are great
- Fix the WebGL rendering bug (in progress), ship fonts with the game (the browser cannot use Windows fonts), web-safe frost and warm filter.
- Load time under 10 s: bake the generated world (terrain, tree placement, scatter) at export time instead of on load; load the town and far mountains after the first frame.
- A **goal tracker** on the HUD: the current objective, one line, always visible ("Get a shovel in Pinecrest", "Dig out the road: 2 drifts left", "Keep the furnace burning tonight").
- **Onboarding**: the first morning teaches by doing (chop, carry, feed the furnace, the cold), short prompts, no text walls.
- **Chopping game feel**: gloved hands on the axe (Meshy), chips and snow puffs, a hit flash, a camera nudge, layered sounds, the tree creaking and falling with a thud and a snow burst.

### Week 2 (4 to 10 Dec): depth, characters, items, an ending
- **Townsfolk as Meshy characters** (rigged, walking), like The Veil's people: 6 to 8 of them, with the diner owner as the story's heart.
- **Items**: felling axe, splitting maul, chainsaw (fuel, noise draws wolves), log sled, log carrier as real models; a hotbar (1 to 6, mouse wheel) and a Tab inventory.
- **A story with an ending**: the shelter's secret leads to a final night: a great storm (day 10 to 14) you must be ready for (furnace upgraded, wood stacked, road open). Survive it: the credits roll, then sandbox.
- Events that make stories: a wolf night, a whiteout drive, a lost dog, a town request board (simple fetch and deliver jobs that pay).

### Week 3 (11 to 18 Dec): polish, test, ship
- Playtests with F2 notes every day; balance the money and the cold.
- Performance pass on mid hardware (45+ fps at 1080p in the browser), memory under 1.2 GB.
- Sound pass (better loops, more one-shots, music for day and night).
- Submit with the OpenGame CLI by **16 Dec** (two days of margin). The version live at close is the one judged.

### Then for Z-Axis (19 Dec to 24 Jan)
- Keep improving the game from the jam feedback.
- A 2 to 3 minute **trailer** (capture from the game: valley flyover, chopping, the town, the storm night, the Meshy assets) and a short **making-of** (ChatGPT image, Meshy model, in game) for Best Use of Meshy.
- The write-up: where AI and 3D were used, the workflow, the tools declaration.
- Optional: "Build in Public" posts (paid per view tier, with #ad disclosure).

## What I need from you
- **ChatGPT concept images** (I will write the prompts): townsfolk (6 to 8), gloved hands holding the axe, felling axe, chainsaw, maul, log sled, log carrier.
- **Meshy credits**: about 400 to 600 for characters, items and redos (balance 1,316).
- **Daily playtests** with F2 notes from week 1 on.
- **You register and submit**: both contests are for individuals 18+ entering under their own name; I cannot sign up for you.
- **Decisions**: the ending (storm night, as above, or your idea), and whether to cut anything if time runs short (my order: inventory UI depth, then events, never the first 10 minutes).

## Risks
- The jam's "made during the jam" rule: the project's history starts 24 Nov 2026 (after the 18 Nov opening) and earlier assets are allowed; keep the git history as evidence.
- Web performance of a big open world is the biggest technical risk; if load time cannot get near 10 s, cut the world's size or defer distant content.
- Three weeks is tight. The plan keeps the game playable and submittable at the end of every week, so we can ship whatever stage we reach.

## Web build status (27 Nov 2026)
- Godot 4.3 web templates installed; preset "Web" (single-threaded) in export_presets.cfg; `python tools/dev/serve_web.py` serves build/web without caching; `node tools/dev/web_probe.mjs "<url>" <seconds> <dir>` runs it in headless Chrome on the real GPU and prints the WEBDIAG console lines and saves screenshots.
- Fixed for the web: the audio buses are declared in default_bus_layout.tres (making them at runtime crashed WebGL audio); the warm filter and the pause blur are off on the web (their mipmapped screen copy fails in WebGL: GL_INVALID_FRAMEBUFFER_OPERATION, Godot issue 91717).
- Still broken: no 3D is drawn in the browser (sky and HUD only, 95 draw calls against about 2,100 on desktop), even with a fresh camera, no environment, no sky, fog, shadows or adjustments. A one-cube project with the same render settings works, so it is something the world builds. Page-address switches for finding it are in Game._web_flags (autostart, fps, probe, hide=, hidecls=, hidemi=, hidemj=, showmi=, matfix=, noenv, simplecam, nosky, norad, noadj, notone, nofog, noshadow, nomap).
- Load time in headless Chrome: about 37 s from page load to playable.
