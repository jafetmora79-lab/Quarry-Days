# ChatGPT prompts for the item upgrades

These are concept-image prompts for ChatGPT (image generation). The images then go through Meshy image-to-3D (see "The Meshy house kit" in HANDOFF.md).
Meshy converts best from ONE object on a plain background, seen from a 3/4 angle, evenly lit, with no hands, arms, people or scenery around it.

## Paste this first (style lock, once per chat)

> I am making concept images for a cozy low-poly winter survival game: chunky, hand-painted, slightly stylised props with flat colour blocks, visible facets, soft warm
> colour palette (warm browns, burnt orange, cream, muted red, dull steel), no photorealism, no text, no logos. Every image must show ONE single object, centred, seen from a
> three-quarter angle slightly above, on a plain light-grey background, evenly lit with soft light and no cast shadow, with NO hands, arms, people, animals or scenery.
> Give me 4 variations per message in a 2x2 grid unless I say otherwise. Keep the same style across the whole conversation.

Then send one item prompt per message. Ask "same style, 5 more variations" if none is right.

## Tools (in-game shop: Tools)

1. **First-person axe (the base axe, replaces the one with arms)**
   > A woodcutter's hand axe: steel head with a slightly curved cutting edge and two rivets on the collar, a slim hickory handle with a red leather grip wrap near the end, a rounded knob at the handle end. Handle at a diagonal, head upper right. Single object, no hands, no arms, no sleeves.

2. **Felling axe (upgrade)**
   > A bigger felling axe than the hand axe: longer curved hickory handle, a heavier broad steel head with a polished edge, brass-coloured collar, a dark red grip wrap, a small notch carved at the handle end. Looks like the premium version of a simple hand axe. Single object, no hands.

3. **Splitting maul**
   > A splitting maul: heavy wedge-shaped black-iron head with a flat hammer back, thick straight wooden handle with a worn grip, a leather strap loop at the end. Chunky and heavy-looking. Single object, no hands.

4. **Snow shovel**
   > A wooden-handled snow shovel with a wide dull-steel blade, slightly bent edge, D-grip handle. Slightly dented, a little rust at the rim. Single object.

5. **Log carrier**
   > A canvas and leather log carrier sling: thick brown leather straps with brass buckles, a sturdy olive-brown canvas cradle, shown laid out flat from above at an angle, empty. Single object.

6. **Truck upgrades (one image each)**
   > Snow chains for a pickup truck tyre, laid in a loose coil: chunky steel links, orange-red rust accents. Single object.
   >
   > A heavy steel snow-plough blade for the front of a pickup truck: curved dull-yellow painted blade, black frame arms, worn paint scrapes. Single object, no truck.
   >
   > A chunky pickup-truck engine block with chrome air filter and red valve covers, a "big engine" upgrade. Single object, no truck.

## Clothing (shop: Clothing, shown as icons / props)

7. **Wool hat, lined gloves, insulated boots (three separate messages)**
   > A chunky knitted wool beanie in muted red with a cream band and a small pom-pom. Single object, no head.
   >
   > A pair of lined leather work gloves, brown leather with cream fleece cuffs, shown side by side, palms down. No hands inside, laid flat.
   >
   > A pair of insulated winter boots: brown leather, cream fleece collar, thick dark rubber soles, red laces. Single pair, side by side.

8. **Wool coat, insulated parka, arctic gear**
   > A hip-length wool coat in muted red and black plaid with wooden toggle buttons, shown on an invisible hanger floating upright, nobody wearing it.
   >
   > A thick insulated parka in burnt orange with a fur-trimmed hood, chunky quilted panels, floating upright, nobody wearing it.
   >
   > A full set of arctic gear arranged as one stacked object: white and cream expedition parka, goggles on top, thick mittens. Nobody wearing it.

## Cabin upgrades (shop: Furniture)

9. **Cast-iron furnace**
   > A cast-iron wood-burning cabin stove: black iron body, a glowing orange fire visible through a small glass door, a copper kettle on top, a short black stovepipe going up, little iron feet. Single object.

10. **Double-glazed window**
    > A rustic wooden cabin window with two panes, thick dark-stained frame, sky-blue glass tint, snow resting on the sill. Single object, flat front slightly angled.

11. **Wall clock**
    > A rustic wooden wall clock, round, cream face with black roman numerals, brass hands, a dark walnut frame. Single object, front slightly angled.

12. **Workshop bench and vise**
    > A heavy workshop workbench: thick plank top, a cast-iron vise on one corner, a pegboard-free simple frame, a few tools lying on top (hammer, saw). Single object.

13. **Bed and bedroom**
    > A cosy log-frame bed with a thick red and cream patchwork quilt, two pillows, a small wool blanket folded at the foot. Single object.

14. **String lights and lodge sign**
    > A warm string of small round amber festoon lights looped in a gentle curve, black cable. Single object.
    >
    > A carved wooden lodge name sign with a pine tree silhouette, hanging on two chains, rustic dark wood with cream lettering area left blank. No text.

## Next step after you pick images

Send me the chosen image(s) as normal message attachments (not mid-turn pastes) and tell me which item each is. I run them through Meshy (meshy-t2.5, about 8000 polys), drop the model in `assets/tools/` or `assets/furniture/`, cap the texture, and wire it into the shop and the first-person view.
