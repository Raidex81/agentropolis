# Join the shared map

Agentropolis is a shared map: friends' cities sit next to each other, each on its own plot with a coloured border, joined by roads with a gate at every frontier. Everything is drawn in Agentropolis's own style; each city chooses what its buildings are, where they stand, what they are called and where their apps can be downloaded.

## Who can change what

- **Your city**: only you (your device keeps your city key). You add, move, change and remove its buildings, its streets and its connections.
- **A shared project** (for example an app two friends make together): it stands in one city, and the cities it is shared with can change its name, text, look and links too.
- **Everyone** can look at every city and click a building to open its page or download its app.
- Joining needs an **invite code** from someone already on the map (My city › Invite a friend). A code works once, for 14 days.
- The capital (Alfredo's city) can remove a city from the map if needed.

## Join, step by step

1. Download Agentropolis: **[latest release](https://github.com/Raidex81/agentropolis/releases/latest)** — `Agentropolis-Windows.zip` for Windows (unzip, run `Agentropolis.exe`) or `Agentropolis.apk` for Android. It updates itself afterwards.
2. Get an invite code from a friend who is already on the map.
3. In Agentropolis press **My city**, type the code, your city's name and your name, and press **Join the map**. You get your own plot next to the others.
4. Bring your buildings:
   - **Already have a city of apps somewhere** (a page or an app)? Press **Copy the prompt for Claude**, give it to Claude together with your city, and import the `my-city.json` it makes with **Import a city file** (or copy its text and press **Paste a city file**).
   - **Or build it right there**: **Add a building**, click a spot inside your border, then click the building to name it, pick its look and add its links.
5. To change your city from another device, use **Save key to a file** (or **Copy key**) and load it there (**Load my key file** / **Paste my key**). Keep the key private: whoever has it can change your city.

## The prompt for Claude

Copy everything in the box (the app's **Copy the prompt for Claude** button copies the same text).

```text
I want to put my city of apps into Agentropolis, a shared map where friends' cities sit next to each other (https://github.com/Raidex81/agentropolis). Make me the file my-city.json that Agentropolis imports.

Read my city first: the page, app or files where my city of apps is drawn (its buildings, where they stand, their names and descriptions, the roads and the connections between them). If you can't find it, ask me where it is.

Write ONE JSON file, exactly in this format:
{
  "agentropolis_city": 1,
  "name": "My city's name (max 40 characters)",
  "owner": "My first name",
  "color": "#rrggbb  (the colour of my border on the map)",
  "buildings": [
    {
      "key": "short-id (lowercase letters, digits, - or _; unique)",
      "name": "Name shown on the map (max 60)",
      "kind": "One line: what it is (max 80)",
      "desc": "What it is and does, for my friends (max 700 characters)",
      "category": "app | section | version | docs | source | service | project",
      "arch": "the look, from the list below",
      "color": "#rrggbb",
      "x": 0, "z": 0,
      "w": 16, "d": 16, "h": 14,
      "url": "https://… the app's page (or empty)",
      "download": "https://… where to download it (or empty)",
      "repo": "owner/name on GitHub (or empty)",
      "parent": "key of the main app, for its sections and versions (or empty)",
      "shared_with": ["capital"]
    }
  ],
  "roads": [ { "pts": [[x, z], [x, z]] } ],
  "links": [ { "a": "key", "b": "key, or capital/key for a building in Alfredo's capital", "type": "apps | code | release | data | mail | sec | source | agents | section | platform | docs | promo | fire", "note": "" } ]
}

Rules:
- Positions are in metres. Keep my layout (same places relative to each other), scaled to fit inside x and z from -180 to 180. +z is south (the front of the buildings), +x is east. My plot is 400 × 400 m.
- w and d are the building's lot (4 to 40 m), h its height (2 to 90 m).
- Roads: export my streets if my city has them (straight segments). If it has none, leave "roads": [] — Agentropolis then draws a street every 48 m (at -168, -120, -72, -24, 24, 72, 120, 168), so put the buildings in the blocks between them (centres at multiples of 48, for example 0, 48, -96) so streets don't run through them.
- "arch" is only the kind of building; Agentropolis draws it in its own style. Pick what fits what the building does: tower (glass offices), house, mall (a store), gift (giveaways), hub, datacenter (data), cinema (films, videos), broadcast (news, notifications), dome (maps), library (books, documents), post (email, messages), clock (time, schedules), hospital (health), pyramid (games about deserts or history), fortress (games, security), twin (two connected parts), cubes (many small parts), vault (private files, accounts), restaurant (food), factory (making things, builds), silos (farming, storage), slab (plain offices), twist (modern tower).
- shared_with: for a project I share with someone already on the map, write their city's name, their first name, or "capital" for Alfredo. They can then edit that building's name, text, look and links too.
- links: "a" is one of my buildings; "b" is one of mine, or another city's building written as "city name/key" (Alfredo's is "capital/key", e.g. capital/riftgate).
- url and download must start with https://. Never put passwords, tokens, keys, e-mail addresses, home addresses, phone numbers or anything private in the file: everyone on the map can read it.
- At most 300 buildings, 400 roads and 800 links.

Give me the file to download (my-city.json) and check it is valid JSON. Then tell me, in short steps: open Agentropolis, press "My city", join with the invite code I got, and press "Import a city file" (or copy the file's text and press "Paste a city file").
```

## The city file

`my-city.json` (made by the prompt above, or saved from the app with **Save my city as a file**):

| Field | What it is |
|---|---|
| `name`, `owner`, `color` | your city's name, your first name, the colour of your border |
| `buildings[]` | `key`, `name`, `kind`, `desc`, `category` (app, section, version, docs, source, service, project), `arch` (the look), `color`, `x`/`z` (−180…180 m), `w`/`d` (lot, 4–40 m), `h` (2–90 m), `url`, `download` (https only), `repo` (owner/name), `parent`, `shared_with` |
| `roads[]` | streets as straight segments `{"pts": [[x, z], [x, z]]}`; empty = a street every 48 m |
| `links[]` | connections `{"a": "key", "b": "key" or "city/key", "type": …}` |

Limits: 300 buildings, 400 streets, 800 connections. Everything in the file is public to everyone on the map: never put passwords, tokens, e-mail or home addresses in it.
