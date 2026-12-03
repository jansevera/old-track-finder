# Old Track Finder

A small mod for **Transport Fever 2** that finds the last leftover standard tracks on your map, to help with the **"No country for old trains"** achievement (all tracks electrified and high-speed, at least 100 km of track).

![Old Track Finder](docs/preview.png)

## What it does

Adds an **Old tracks** button to the top bar. Press **Scan** and it lists every connected stretch of track that is:

- not high speed (still `standard.lua`), and/or
- not electrified (no catenary).

For each stretch you get its length, the problem, the track type, whether it is open track or part of a construction (depot/station), and its map coordinates. Click a row to jump the camera to it.

The mod only reads game data. It never changes your savegame.

## Install

Copy the `nocountry_finder_1` folder into the game's `mods` folder, for example:

- `Steam\steamapps\common\Transport Fever 2\mods\`
- or `Steam\userdata\<your id>\1066780\local\mods\`

Then enable **Old Track Finder** in the game's Mods menu **before** loading your save.

## Use

1. Load your save and click **Old tracks** in the top bar.
2. Press **Scan**.
3. Click a row to jump to that stretch, upgrade it to high-speed and electrify it, then scan again.

Depots and stations come with a few metres of standard track that cannot be upgraded. If a row says it is part of a depot, remove that depot and rebuild it on track that is already high-speed.

## How it works

`nocountry_finder_1/res/config/game_script/old_track_finder.lua` runs in the GUI state. It walks all entities via `api.engine`, reads each track edge's `BASE_EDGE_TRACK` component (track type and catenary), groups touching problem edges into stretches, and reports each stretch's centre position.

## Status

Tested in-game by the author on one savegame. Other game versions or heavily modded setups may differ. Issues and pull requests are welcome.

## License

MIT, see [LICENSE](LICENSE).
