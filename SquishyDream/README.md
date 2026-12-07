# Squishy Dream – project guide

A cosy Japanese-style squishy workshop for Roblox. `..\project.rbxl` is the
compiled place; this folder is its source (Rojo layout).

## Open & play
1. Open `roblox_game\project.rbxl` in Roblox Studio → press **Play** (F5).
2. Optional, to test saving in Studio: publish the place to *your own*
   experience (File → Publish to Roblox, keep it private), then
   Game Settings → Security → **Enable Studio Access to API Services**.
   Without this the game runs normally but shows "progress not saving".

## Where things are (in Studio)
| What | Where |
|---|---|
| Map (generated from map.jpg) | Workspace › Map (Plots.Plot1–Plot10 each have Workbench, PCDesk, PlayerShelf; Café and Rewards sit by the plaza) |
| Squishy & tool models (custom low-poly, made in Blender) | ReplicatedStorage › AssetLibrary › Squishies / Tools |
| Nature props (sakura, bonsai, bamboo, bush, moss) | ReplicatedStorage › NatureLibrary; scattered on Workspace › Map › Nature as sakura_1, moss_2, … |
| Server logic | ServerScriptService › Server (Main, DataService, OrderService, ShopService, MonetizationService, CafeService, RemoteGuard) |
| Shared data/rules | ReplicatedStorage › Shared (Config, Catalog, OrderRules, SquishyBuilder, SquishyMaps, Sounds, Assets, Net) |
| Client | StarterPlayer › StarterPlayerScripts › Client (Crafting, UI, Camera, Café, Graphics, Audio…) |
| Loading + welcome screen | ReplicatedFirst › LoadingScreen |

## Gameplay summary
* **Orders** are random. Each customer has 2+ ⭐ wishes (shape, colour, base,
  texture, scent, coating, face, topper, wrapping). Nothing is locked or
  pre-picked – you choose everything; ⭐ only marks the wish. Full pay when all
  wishes are followed, −15 % per skipped wish (never below 40 %). The exact
  amount is on the Ship button (confirmed by the server).
* **New unlock → featured order**: buying (coins) or unlocking (premium) an
  item puts a new order that wishes for it at the top of the PC list.
* **Crafting stages**: Base (choose base/texture/colour/scent → measure the
  pour → 3 colour drops → scent drop → pour into bowl) → Mix (stir, pop
  bubbles) → Mold (pick with live preview → pour → press → peel the mold) →
  Trim (turntable, cut each excess piece off) → Coat (preview → pour while it
  turns → polish to shine) → Decorate (face – every mold takes one – and topper) → Pack
  (wrap + ribbon preview → squeeze → ship).
* **Previews**: every option can be previewed even if it is locked; using a
  locked one shows why ("unlock it in the Workshop shop for N coins" / "part
  of <pack>").
* **Workshop upgrades** (Lv 2–5) change the Main Shop interior; the shop has a
  "👀 Preview / Show me" button that flies the camera to the new decor.
* **Shops**: up to 10 players each get a Squishy Dream shop along the road and name it after the tutorial. The café, rewards and plaza games stay in the middle.
* **Hearts**: every 5 perfect ships in a row gives 1 heart. 10 hearts buy a shelf in your shop. You can keep a squishy, pick it up, squeeze it, walk around, and put it back.
* **Collection**: the first time you ship a new shape you get 5 coins. The book is on the HUD.
* **Café**: an NPC sells free mochi and matcha and thanks you. A jar asks "Help our little store" — a 15 Robux donation — and a board lists top donators.
* **Plaza games**: one of Sky Climb, Guess Who, or Sudoku is free each hour. A one-time Robux unlock opens any of them with no time limit. The sky climb pays 5 hearts once.
* **Café snacks**: hold E at the counter for a Mochi and a Matcha Tea; click while holding one to take a slow bite / sip.
* **Mobile**: hold buttons (POUR / PRESS / STIR / …) only appear for touch
  players; desktop uses the mouse or Space.
* **Graphics (Settings → Graphics: Auto / Low / High)**: Low turns off global
  shadows, bloom and sun rays, map lights, most petals/sparkles and the hidden
  inner blossoms of the sakura trees. Auto starts phones/tablets in Low and
  switches any device to Low if it runs under ~40 FPS. Saved per player.

## Manual setup still needed
* **Images** – done: the six loading/welcome images (`ui_images\`) are uploaded
  to your account and their IDs are in `ReplicatedStorage.Shared.Assets`.
* **Audio** – no audio was provided. `Shared.Sounds` uses re-pitched sound
  files that ship with Roblox as clearly marked placeholders, and has an empty
  `Music.id` slot. Replace IDs there with your own uploaded/licensed audio.
* **Robux items** – create on the Creator Dashboard and put the IDs into
  `Shared.Config`:
  * game passes `GAME_PASSES.PremiumMolds` ("Sakura Dream Molds": Sakura
    Blossom, Custard Pudding, Teddy molds), `GAME_PASSES.DreamyCoatings`
    (Holo Pearl, Sakura Petal Glaze), `GAME_PASSES.RoyalDecor` (Crown + Halo
    toppers, Starry Eyes face, Golden Gift wrap);
  * developer product `DEV_PRODUCTS.StarlightCoating` (Starlight Galaxy
    coating, permanent, de-duplicated by purchase id).

  While an ID is 0 the live game shows "Coming soon" and never prompts a
  purchase. **In Studio only**, the button says "Test in Studio (free)" and
  unlocks the pack for that session so you can try the content – this is
  never saved and never happens in a live server.

## Models (custom, low-poly)
All 25 squishy shapes and 16 tools/props are original low-poly models made with
Blender (repo-root `models/`; that folder is canonical — do not keep a second
copy under `SquishyDream/models/`):

* `sd_models.py` – the Blender script that builds every model. Open Blender →
  Scripting tab → Python console and run (set `SD_OUT` to your checkout’s
  `models` folder):
  `SD_OUT = r"<path-to-repo>/models"; exec(open(SD_OUT + r"/sd_models.py", encoding="utf-8").read())`
  Or `blender --background --python sd_models.py` from that folder.
  It saves `SquishyDream_Models.blend`, `SD_Squishies.fbx`, `SD_Tools.fbx` and
  `SquishyMaps.luau` (exact face/topper/trim surface data – copy it to
  `SquishyDream/src/shared/` if you change a squishy's shape).
* `sd_nature.py` – nature props FBX. Same `SD_OUT` pattern, or
  `blender --background --python sd_nature.py`.
* Each model = a colourable Body mesh + small Detail meshes (no built-in
  faces – the player adds one in the Decorate step). No textures, ~30,000 triangles for all 41 models together
  (squishies 324–2,020 each, tools 108–1,504).
* To re-import after editing: Studio → Home → Import (scale factor 0.01, enable
  "Insert Using Scene Position"), then run the post-import steps described in
  `models/README_import.txt`.
* Molds: Bear, Mochi, Jelly Bean, Heart, Strawberry, Goo Ball (free) · Star 150 ·
  Birdie 200 · Toast 200 · Butter Block 250 · Bunny 300 · Banana 300 · Kitty 350
  · Peach 350 · Donut 400 · Cloud 450 · Choco Bar 450 · Chick 500 · Seal Pup 550
  · Avocado 600 · Hanami Dango 650 · Cat Paw 700 · premium pack: Sakura
  Blossom, Custard Pudding, Teddy.

## Rebuilding from source (optional)
Install Rojo 7.6+ and Lune 0.10+, then from this folder:
```
lune run tools/build_nature_library.luau  # Part silhouettes → assets/NatureLibrary.rbxm
lune run tools/build_map.luau             # regenerates assets/Map.rbxm (clones NatureLibrary)
lune run tests/run_tests.luau             # offline rule tests
rojo build default.project.json -o ../project.rbxl
```
Nature MeshPart import from `models/SD_Nature.fbx` is documented in `models/README_import.txt`.
Or `rojo serve` + the Rojo Studio plugin for live editing.
