# Join the shared map

Agentropolis is a shared map: friends' cities sit next to each other, each on its own plot with a coloured border, joined by roads with a gate at every frontier. Everything is drawn in Agentropolis's own style; each city chooses what its buildings are, where they stand, what they are called and where their apps can be downloaded.

## Who can change what

- **Claude's agents work only for a city's owner**: you can send Claude requests about your own city's buildings, and about projects shared with you (with a consent box, since they are someone else's). Other people's apps are never touched, and a shared app is not covered by your automatic security checks: open its building and press **Security check** to have Claude review it by hand.
- **Claude at work in your city**: when you press **Send to Claude** on one of your buildings, the map shows it to everyone: an agent at that building or, for a bug, a **fire truck** that leaves your city's fire station (the building with the key `bombeiros` or `fire`, or the one with the most **Bug fixes** connections), drives to the app and stays there while Claude works. Only you see what the request is; everyone else just sees the truck. Open your fire station to pick the app with the bug. When Claude is done, press **Claude finished** on the building and the truck goes back (a request nobody closes is taken off the map after 6 hours).
- **Animations**: every city has its own cars, buses and people. Connections (roads of light) run between cities too: from a shared project to each city it is shared with, and from any building to any other city's building.
- **A project that moves to its owner's city** (like the D&D app, which is Ivo's) leaves the capital: its connections go to its new place, and a sign on its old lot says where it went.

- **Your city**: only you (your device keeps your city key). You add, move, change and remove its buildings, its streets and its connections.
- **A shared project** (for example an app two friends make together): it stands in one city, and the cities it is shared with can change its name, text, look and links too.
- **Everyone** can look at every city and click a building to open its page or download its app.
- Joining needs an **invite code** from someone already on the map (My city › Invite a friend). A code works once, for 14 days.
- The capital (Alfredo's city) can remove a city from the map if needed.

## Join, step by step

1. Install Agentropolis from the **[latest release](https://github.com/Raidex81/agentropolis/releases/latest)**:
   - **Windows:** download `Agentropolis-Windows.zip`, unzip it anywhere and run `Agentropolis.exe`. If Windows SmartScreen warns (the app is not signed), press **More info › Run anyway**.
   - **Android:** open the release page on the phone, download `Agentropolis.apk` and open it; allow installing apps from your browser when asked.
   - It updates itself afterwards: new versions download in the background and install on the next start.
2. Get an invite code from a friend who is already on the map.
3. In Agentropolis press **My city**, type the code, your city's name and your name, and press **Join the map**. You get your own plot next to the others.
4. Bring your buildings:
   - **Already have a city of apps somewhere** (a page or an app)? Press **Copy the prompt for Claude**, give it to Claude together with your city, and import the `my-city.json` it makes with **Import a city file** (or copy its text and press **Paste a city file**).
   - **Or start from zero** (no city yet): press **Edit** at the top, then **Add a building**, click a spot inside your border, then click the building to name it, pick its look and add its links — or write what you want in **Ask Claude to change my city** (for example "make my city with my apps X and Y") and Claude makes the file for you.
5. **Changing your city later:** do it yourself in the app (press **Edit**, then drag or click your buildings), or write what you want in **My city › Ask Claude to change my city** and press **Send to Claude**. Claude gets your city as it is now and gives back the whole file changed; copy its text and press **Paste a city file**. The keys stay the same, so every connection stays.
6. To change your city from another device, use **Save key to a file** (or **Copy key**) and load it there (**Load my key file** / **Paste my key**). Keep the key private: whoever has it can change your city.

## The prompt for Claude

Copy everything in the box (the app's **Copy the prompt for Claude** button copies the same text).

```text
I want to put my city of apps into Agentropolis, a shared map where friends' cities sit next to each other (https://github.com/Raidex81/agentropolis). Make me the file my-city.json that Agentropolis imports. I have full freedom: every building and object can look exactly the way I want, and the streets and the land can have any shape.

Read my city first: the page, app or files where my city of apps is drawn — its buildings (their shapes, colours and animations), where they stand, their names and descriptions, the roads, the landscape, and EVERY connection between them (to my apps' sections and versions, to GitHub, Supabase, outside sources, and to anything of my friends'). If my city is a claude.ai artifact (a page made with Claude), read it with your artifact tools; if it is in a repository or a file, read it there. If you can't find it, ask me where it is.

Write ONE JSON file, exactly in this format:
{
  "agentropolis_city": 3,
  "model_rules": 2,
  "name": "My city's name (max 40 characters)",
  "owner": "My first name",
  "color": "#rrggbb  (the colour of my border on the map)",
  "ground": "grass | sand | paving | plaza | concrete | asphalt | snow | water  (my land's ground)",
  "areas": [ { "type": "grass | water | plaza | paving | sand | concrete | asphalt | brick | wood | snow", "points": [[x, z], [x, z], [x, z]] } ],
  "trees": [ { "x": 0, "z": 0, "type": "broad | pine | cyp | palm | birch | bush | flowers", "scale": 1 } ],
  "buildings": [
    {
      "key": "short-id (lowercase letters, digits, - or _; unique)",
      "name": "Name shown on the map (max 60)",
      "kind": "One line: what it is (max 80)",
      "desc": "What it is and does, for my friends (max 700 characters)",
      "category": "app | section | version | docs | source | service | project | decor",
      "x": 0, "z": 0, "rot": 0,
      "w": 16, "d": 16, "h": 14,
      "lot": true,
      "color": "#rrggbb",
      "arch": "a ready-made look, used only when there is no model (see below)",
      "model": { "parts": [ … ], "groups": { … } },
      "url": "https://… the app's page (or empty)",
      "download": "https://… where to download it (or empty)",
      "repo": "owner/name on GitHub (or empty) — when it publishes a new release, a plane with the app's name takes off from my city's airport (a building with the key "aeroporto" or "airport"), or from the capital's",
      "version_url": "https://… a small public JSON file with a \"version\" field, for an app that updates itself outside GitHub (or empty); everyone's Agentropolis reads it every 30 minutes",
      "parent": "key of the main app, for its sections and versions (or empty)",
      "shared_with": ["capital"]
    }
  ],
  "roads": [ { "pts": [[x, z], [x, z], …], "width": 7, "kind": "road | path" } ],
  "links": [ { "a": "key", "b": "key, or capital/key for a building in Alfredo's capital", "type": "apps | code | release | data | mail | sec | source | agents | section | platform | docs | promo | fire", "note": "" } ]
}

The land
- Metres. +x is east, +z is south (the front of a building faces +z), y is up. My land is a plot of 600 × 400 m (the same as everyone's): put my city inside x -185…185 and z -185…185; the rest of the plot is room to grow. If I add more land in the app, it continues the same coordinates (for example the next plot to the east starts 600 m further east).
- Keep my layout (same places relative to each other), scaled to fit.
- "ground", "areas" (water, plazas, sand… as outlines) and "trees" shape the landscape. At most 400 areas and 4000 trees.

Streets
- Any shape: a curved street is many short straight pieces ("pts" up to 200 points; a circle of 24 points looks round). "width" 1–30 m (cars drive on roads 4.5 m wide or more). "kind": "road" (asphalt, pavements, traffic) or "path" (paving, for people). At most 800 streets.
- With no streets at all, Agentropolis draws a street every 48 m (at -168, -120, …, 168): then put the buildings between them.

Buildings and objects
- Everything in my city is a building in the list: apps, services, and also objects (statues, fountains, benches, signs, bridges…) with "category": "decor" (no name floats above them and they can't be clicked by others).
- x, z: where it stands; rot: turn in degrees; w, d: its lot (1–80 m), h: its height (1–300 m). "lot": false = no grey lot under it.
- "model" makes it look EXACTLY as I want. If my city's buildings are drawn with code (for example three.js), rebuild each one as a model with the same shapes, sizes, colours, materials and animations. Without a model, "arch" picks a ready-made look: tower, house, mall, gift, hub, datacenter, cinema, broadcast, dome, library, post, clock, hospital, pyramid, fortress, twin, cubes, vault, restaurant, factory, silos, slab, twist.

The model
- "parts": the pieces, each one:
  { "shape": "box | cylinder | cone | sphere | hemisphere | torus | capsule | plane | quad | prism | lathe | mesh | tower | text | light",
    "pos": [x, y, z], "rot": [x, y, z] (degrees), "scale": [x, y, z] or a number,
    "color": "#rrggbb", "mat": "plain | glass | windows | brick | stone | plaster | metal | wood | concrete | paving | plaza | grass | sand | asphalt | water | light",
    "emit": 0–8 (glow), "opacity": 0.05–1, "two_sided": true/false, "group": "name of a group (to move together)" }
  Sizes by shape: box "size": [w, h, d]; cylinder "radius", "radius_top", "height", "sides"; cone "radius", "height"; sphere/hemisphere "radius" ("sides": 5 gives a faceted gem or a die); torus "radius", "tube"; capsule "radius", "height"; plane "size": [w, d] (lying flat); quad "size": [w, h] (standing, facing +z: banners, signs, screens); prism "points": [[x, z], …] (an outline pushed up) and "height"; lathe "profile": [[radius, y], …] (turned around the vertical axis: domes, vases, columns, towers) and "sides"; mesh "vertices": [x, y, z, x, y, z, …] and "triangles": [i, j, k, …] (any shape at all); tower "width", "depth", "height", "style" 0–3, "twist", "taper", "round" (an office tower with lit windows); text "text", "size", "billboard"; light "color", "energy", "range" (a lamp; at most 4 per building).
  Positions are in the building's own space: (0, 0, 0) is the middle of its lot, on the ground. Conventions are three.js's: rotations are applied in X, Y, Z order; a torus stands up facing +z (rot [90, 0, 0] lays it flat); mesh triangles go counter-clockwise seen from outside.
  For realistic buildings like the rest of the map: "mat": "windows" on a box gives real lit windows; brick, stone, plaster, concrete, metal, wood, paving and sand are photo textures (tinted by "color"); big "plain" walls get a fine plaster surface in their colour. Use "emit" only for things that really glow (signs, neon, lamps).
- "groups": parts that move together, each { "pivot": [x, y, z], "parent": "another group (optional)", "rot": [x, y, z], "anim": { "type": "spin | swing | bob | orbit | pulse | blink", "axis": "x | y | z", "speed": …, "amount": …, "radius": …, "phase": … } }.
  spin: turns all the time ("speed" degrees per second). swing: goes back and forth ("amount" degrees, "speed" swings per second). bob: up and down ("amount" metres). orbit: goes round its pivot ("radius" m, "speed" degrees per second). pulse: grows and shrinks ("amount" 0.1 = 10 %). blink: on and off ("speed" per second). Groups inside groups move together (an arm that swings on a body that bobs on a tower that turns).
- Limits per building: 4000 parts and 400 KB. A whole city: 3 MB. Keep models reasonable so phones run them smoothly.

Rules
- Keep EVERY building and EVERY connection my city already has: one building per building, one link per connection (a road of light between two buildings), with the same names. Services such as GitHub, Supabase or an outside data source are buildings too (category service or source), so their connections are kept.
- Keys: make them from the names (for example "riftgate", "github", "dnd"). If I already have a city in Agentropolis, keep the same keys, so the connections my friends made to my buildings stay.
- shared_with: for a project I share with someone already on the map, write their city's name, their first name, or "capital" for Alfredo. They can then edit that building's name, text, look and links too.
- links: "a" is one of my buildings; "b" is one of mine, or another city's building written as "city name/key" (Alfredo's is "capital/key", e.g. capital/riftgate).
- url and download must start with https://. Never put passwords, tokens, keys, e-mail addresses, home addresses, phone numbers or anything private in the file: everyone on the map can read it.
- At most 400 buildings, 800 streets and 1500 links. If my city is bigger, keep the main apps, their connections and services first, and tell me what you left out.

Give me the file to download (my-city.json) and check it is valid JSON. Then list what is in it (how many buildings, models and connections) and tell me, in short steps:
1. Install Agentropolis if I don't have it: https://github.com/Raidex81/agentropolis/releases/latest — on Windows download Agentropolis-Windows.zip, unzip it and run Agentropolis.exe (if Windows SmartScreen warns, press "More info" › "Run anyway"); on Android download Agentropolis.apk on the phone and open it (allow installing apps from the browser when asked). It updates itself after that.
2. In Agentropolis press "My city", type the invite code my friend gave me, my city's name and my name, and press "Join the map".
3. Still in "My city", press "Paste a city file" after copying the whole text of my-city.json (or "Import a city file" and pick the file). My city appears on my land. To move things by hand later, press "Edit" at the top and drag them.
```

## The city file

`my-city.json` is made by the prompt above (its full format is in the prompt), or saved from the app with **My city › Save my city as a file**. Every city has full freedom: each building or object can carry its own 3D **model** (boxes, cylinders, domes, any mesh, materials like glass, brick or water, glowing parts, lamps, texts, and moving groups that spin, swing, bob, orbit, pulse or blink), streets can be curved and of any width, and the land can have water, plazas, sand and trees. Agentropolis only draws what the file describes — nothing in it is ever run as code — and it caps sizes so the map stays smooth on phones.

## Land

Every city has the same land as the capital: one plot of 600 × 400 m (north and south of the capital the river runs through it, as it does through the capital; streets that cross it get a bridge). With **Edit** on, **My city › Land** lets you, by yourself:
- add **one** more plot of the same size next to yours;
- move your whole city **once** to a free place right next to another player (your buildings, streets and connections move with it).

After that, more land or another move is a request: Alfredo gets it in **Requests** and accepts or refuses it, and you get his answer in a popup.

## Requests and suggestions

Press **Requests** at the top to send a suggestion to anyone on the map (number the points if there are several: 1. … 2. …). Only you and the person you send it to can read it. They can **Accept and apply**, **Refuse** (with a short reason), or **Analyse first** — Claude splits it into points and says what each costs and risks — and they can tick single points or several requests and apply only those. Their Claude does the work. When they answer, a message pops up in your Agentropolis: accepted, which points, or refused and why.

## Your numbers, and theirs

The line at the top shows your own city. You can see that someone else's agents are at work (how many), but not what they are doing.

## Planes for new versions

When one of your apps publishes a new release on GitHub (the building's `repo`), everyone's Agentropolis sees it and a plane with the app's name and colour takes off from your city's airport — a building with the key `aeroporto` or `airport` — or from the capital's if you have none. Each app checks one repository every 75 seconds, so GitHub's free limit is never reached. For an app that updates itself outside GitHub, put a small public JSON file with a `"version"` field in `version_url`: every Agentropolis reads it every 30 minutes (so your site sees the internet address of the people who have Agentropolis open).

## Editing on the map

Press **Edit** at the top. Then drag your buildings and objects to move them (**R** turns the one you are dragging; on a phone, hold it a moment before dragging), click one to change its name, look, links or connections, **Add a building**, or **My city › Land** to add land or move your city. Press **Edit** again when you are done. Nothing on the map moves or changes outside edit mode.

Everything in the file is public to everyone on the map: never put passwords, tokens, e-mail or home addresses in it.
