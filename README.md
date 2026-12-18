# Agentropolis

The city of your projects and of Claude's agents at work, as a real 3D game made with the free
[Godot 4](https://godotengine.org) engine. It runs on your own computer (Windows) and phone
(Android) with real lighting, shadows, reflections and fog.

- **Every app is a district.** Its main building stands in the middle; its sections stand around it,
  each built to look like what it does (a cinema for films, a library for books, a vault for private
  files...). Its web, Android and Mac versions stand right beside it.
- **Outside sources live in the industrial park**, across the river (cross it on the bridges). The
  more parts of your apps use a source, the bigger its office.
- **See what each building is:** hover for a card, click for its panel, press **Info view** to colour
  the whole city by kind of building, use the list at the bottom left to show only one kind, search
  any building with **Ctrl+F**, and jump around with the minimap.
- **Claude at work:** agents record their state in the city feed, so you see vans driving to the
  building they work on, a fire truck when Claude is fixing a bug, and smoke from the Claude Code
  factory while anything is running. Friends' requests show up in their own cities too: the truck leaves
  that city's own fire station, and only the sender sees what the request is. Each app has a **Docs** building (documentation on demand) and
  the **Promo Studio** makes promo videos.
- **Ask Claude from any building:** write what you want and press *Send to Claude*: Claude opens with
  the request ready. No API key is needed.
- **Releases:** when one of your apps publishes a new version, a plane with its name takes off.
- **Updates itself:** new versions download in the background and install on the next start.
- **A shared map with friends:** friends' cities sit next to this one, each on its own plot with a
  coloured border, flag posts and a gate with its name wherever a road crosses into it. Everyone can
  click any building to open its page or download its app; each friend changes only their own city
  (and the projects others share with them). Press **My city** to join with an invite code, build
  your city, import it from a file Claude makes for you, or invite a friend. See
  **[docs/JOIN.md](docs/JOIN.md)**.

## Controls

| | Computer | Phone |
|---|---|---|
| Move | drag, or W A S D | one finger |
| Zoom | mouse wheel | pinch |
| Turn and tilt | right or middle drag, or arrow keys | two fingers |
| Open a building | click | tap |

## Build

Godot 4.8. `godot --headless --path . --import`, then export with the *Windows Desktop* or *Android*
preset. The **Release** workflow builds both and publishes `Agentropolis-Windows.zip`,
`Agentropolis.apk` and the update packs (`agentropolis.pck`, `agentropolis-android.pck`).

The city's layout is in `data/city.json`. The agent feed is the Supabase table
`public.city_agent_events` (it holds no request text). Friends' cities write to it only through the
server function `ag_task`, with their own city key, and only for their own buildings or projects shared with them.
