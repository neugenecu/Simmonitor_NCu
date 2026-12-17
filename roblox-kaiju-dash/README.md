# Kaiju Dash: Run Home! 🦖🏃🏠

A Roblox side-scrolling platformer. A giant kaiju named **GRONK** is stomping along behind you.
Run, jump and stomp your way through four themed worlds and reach shelter before it catches you.

| # | Level | Reach | What's new there |
| --- | --- | --- | --- |
| 1 | 🏙️ **Downtown Dash** | your house 🏠 | The city course: lava pits, crabs, a spring, moving platforms, a crumbling bridge, fire bars |
| 2 | 🌴 **Jungle Stampede** | the treehouse 🛖 | Swamp water, log rafts, beetles, bouncy mushrooms, logs that sink, spinning thorns, fireflies |
| 3 | 🌋 **Volcano Valley** | the bunker 🛡️ | **Lava geysers** that bubble and then erupt, rocky islands, lifts, falling rocks, drifting embers |
| 4 | ❄️ **Frozen Peaks** | the cabin 🏡 | **Falling icicles** (keep running!), thin ice, ice floes, an ice pyramid, frost bars, snowfall |

Each world has its own colors and materials, backdrop, sky and fog, weather, music track, enemy and goal
building. GRONK changes color to match (swampy green, molten red, frosty blue) and gets a bit faster and
spits fireballs a bit more often in each world. Beating a level unlocks the next one, and a level menu lets
you replay any level you've unlocked.

- Side-view camera; you can only run left and right, like a classic platformer
- Jump over gaps, climb staircases, and bonk **"!" blocks** from below for coins or **Speed Boots**
- Stomp **crabs** from above (touching them from the side gets you pinched)
- Ride **moving platforms** over lava, sprint across a **crumbling bridge**, dodge spinning **fire bars** and **spikes**
- Launch off a **spring** over a wall that's too tall to jump
- GRONK speeds up the longer it chases you, sprints if you get far ahead, and spits **fireballs**
  (its back plates glow orange first; a hit slows you down)
- **Checkpoint flags** save your progress. If you're caught you respawn there with a short head start
- Timer, coin counter, level name, progress bar (you vs. GRONK vs. the goal), a danger meter, and a
  level-complete screen with **Next level**, **Replay** and **Levels** buttons
- **Level menu** (🗺️ button or **L**): shows every level, your best time on each, and which are still locked
- Leaderboard: highest Level unlocked, Wins and Coins. Unlocked levels and best times are saved once the
  game is published
- Multiplayer: every player gets their own kaiju chasing them
- **Sound and music**: chase music that speeds up as GRONK closes in, a heartbeat when it's right behind you,
  3D roars, stomps and fireball whooshes coming from the monster, coin pickups that rise in pitch in combos,
  springs, crab squishes, block bonks, power-ups, checkpoint chimes, countdown beeps, a death sting
  (the music goes muffled while you're down) and a victory fanfare. Each world has its own music track,
  plus geyser bursts and cracking icicles. Toggle music with the button or **M**.

Everything is built from code. There is no hand-made map, so the whole game is these scripts.

## Play it in Roblox Studio

### Option A: open the ready-made place file (easiest)

1. Download `KaijuDash.rbxlx` from this folder.
2. Open it in **Roblox Studio** (File → Open from File…).
3. Press **Play** (F5).

### Option B: sync with Rojo (for editing the code in VS Code)

```bash
rojo serve          # then connect from the Rojo plugin in Studio
# or build a fresh place file:
rojo build default.project.json -o KaijuDash.rbxlx
```

### Option C: copy the scripts by hand

In a new **Baseplate** place, create these objects and paste in each file's contents:

| Studio location | Type | Name | File |
| --- | --- | --- | --- |
| ReplicatedStorage | Folder | `KaijuDash` | |
| ReplicatedStorage › KaijuDash | ModuleScript | `Config` | `src/shared/Config.luau` |
| ReplicatedStorage › KaijuDash | ModuleScript | `Levels` | `src/shared/Levels.luau` |
| ServerScriptService | Folder | `KaijuDashServer` | |
| ServerScriptService › KaijuDashServer | Script | `GameServer` | `src/server/GameServer.server.luau` |
| ServerScriptService › KaijuDashServer | ModuleScript | `LevelBuilder` | `src/server/LevelBuilder.luau` |
| ServerScriptService › KaijuDashServer | Script | `AudioFinder` | `src/server/AudioFinder.server.luau` |
| StarterPlayer › StarterPlayerScripts | Folder | `KaijuDashClient` | |
| StarterPlayerScripts › KaijuDashClient | LocalScript | `ClientMain` | `src/client/ClientMain.client.luau` |
| StarterPlayerScripts › KaijuDashClient | ModuleScript | `Kaiju` | `src/client/Kaiju.luau` |
| StarterPlayerScripts › KaijuDashClient | ModuleScript | `Hud` | `src/client/Hud.luau` |
| StarterPlayerScripts › KaijuDashClient | ModuleScript | `Obstacles` | `src/client/Obstacles.luau` |
| StarterPlayerScripts › KaijuDashClient | ModuleScript | `Audio` | `src/client/Audio.luau` |

Then select **Workspace** and turn **StreamingEnabled** off. The script removes the template's Baseplate and SpawnLocation by itself.

## Controls

| | Keyboard | Gamepad | Touch |
| --- | --- | --- | --- |
| Run | A / D or ← / → | Left stick | Thumbstick |
| Jump | Space (hold to jump higher) | A | Jump button |
| Level menu | L | | 🗺️ button (bottom right) |
| Music on/off | M | | 🎵 button (bottom right) |

## The first course (Downtown Dash)

| Section | What's there |
| --- | --- |
| Start | GRONK wakes up after a 3-2-1 countdown |
| 1. Blocks | "!" blocks (coins and Speed Boots) and stone pillars |
| 2. Gaps | Three jumps over lava, each wider than the last |
| 3. Staircases | Up a brick staircase, leap the gap, down the other side |
| 🚩 Checkpoint | |
| 4. Crabs & spikes | Two patrolling crabs and a spike pit |
| 5. Spring | Bounce over a 22-stud wall |
| 6. Moving platforms | Three platforms over a lava lake |
| 7. Crumbling bridge | Platforms fall a moment after you land, so keep moving |
| 🚩 Checkpoint | |
| 8. Fire bars | Two spinning fire bars and more spikes |
| 9. Final sprint | Speed Boots, hurdles, one last gap, and home 🏠 |

## Tuning

All the numbers are in `src/shared/Config.luau`:

- **Too hard?** Lower `KAIJU_BASE_SPEED` / `KAIJU_MAX_SPEED`, or raise `KAIJU_START_GAP` and `KAIJU_GRACE_TIME`.
- **Too easy?** Raise those speeds, or lower `FIREBALL_MIN_INTERVAL` / `FIREBALL_MAX_INTERVAL`.
- **Bigger monster:** `KAIJU_SCALE`.
- **Per-level difficulty:** `kaijuSpeed` and `fireRate` on each level in `src/shared/Levels.luau`
  (1 = normal; a lower `fireRate` means fireballs come more often).
- **Testing a later level:** set `UNLOCK_ALL_LEVELS = true` in Config to open every level right away.
- **Volume:** `MUSIC_VOLUME` and `SFX_VOLUME`, plus a `volume` on each sound in `Config.AUDIO`.

## Sound and music

The game does not ship with fixed audio ids. When the server starts, `AudioFinder` looks up each sound in
`Config.AUDIO` in the **Creator Store audio library** with keywords ("monster roar", "giant footstep",
"coin pickup", "chase" music, …), using `AssetService:SearchAudioAsync`. The **Output** window lists
what it picked:

```
[KaijuDash] Music -> "Some Chase Track" (rbxassetid://123..., search: "chase")
[KaijuDash] Roar -> "Monster Roar 3" (rbxassetid://456..., search: "monster roar")
```

**To pick a sound yourself** (recommended once you've heard the defaults), find one in the Creator Store
(Toolbox → Audio in Studio), copy its id, and paste it into that sound's `id` in `src/shared/Config.luau`:

```lua
Roar = { id = "rbxassetid://1234567", search = { ... } },
```

A sound with an `id` always uses it and skips the search. To turn searching off entirely, set
`AUDIO_AUTO_SEARCH = false`.

If nothing plays and Output says the audio search failed, turn on
**Game Settings → Security → Enable Studio Access to API Services**. Searching uses Roblox's web services.
You can also paste in ids by hand.

## Editing the levels

**Themes** (colors, materials, enemy names, death messages, lighting, weather, music, GRONK's colors) are
in `src/shared/Levels.luau`. **Layouts** are the `Layouts.City`, `Layouts.Jungle`, `Layouts.Volcano` and
`Layouts.Snow` functions at the bottom of `src/server/LevelBuilder.luau`. Each section is a few lines such as
`b:ground(150, 170)`, `b:crab(310, 340)`, `b:geyser(100, 3, 1.2, 0)` or `b:icicle(120, 17)`, so you can
rearrange them or add sections. X is the distance along that level's course (the goal is at 905). Y is
height, and the ground is at 0. Any builder piece can be used in any world, and it picks up that world's
colors.

All levels share the same lane, placed one after another 2000 studs apart (level N starts at
x = (N − 1) × 2000). The camera only ever shows the one you're on.

**To add a fifth level:** copy one of the entries in `Levels.list`, give it a new `key`, and add a
`Layouts.<key>` function. Without a layout it gets the city course in the new colors. If it needs its own
music, add a `Music<Something>` entry to `Config.AUDIO` and name it in the level's `music` field.

## Saving progress

Unlocked levels and best times use a DataStore (`Config.DATASTORE_NAME`). They save only when the game is
**published** and **Game Settings → Security → Enable Studio Access to API Services** is on. Otherwise the
game still works, and progress lasts only for the session.

## How it's built

```
src/
  shared/Config.luau            tuning numbers and sounds (ReplicatedStorage.KaijuDash)
  shared/Levels.luau            the four worlds: palettes, lighting, weather, music, monster colors
  server/GameServer.server.luau spawning, checkpoints, coins, goals, unlocking levels, leaderstats, saving
  server/LevelBuilder.luau      builds every level, backdrop and goal building out of Parts
  server/AudioFinder.server.luau picks an audio id for every sound (Config id, or Creator Store search)
  client/ClientMain.client.luau camera and controls, game loop, death/win, switching level look and music
  client/Kaiju.luau             the kaiju: built from parts, animated walk/roar/chomp, fireballs
  client/Obstacles.luau         coins, "!" blocks, springs, platforms, fire bars, critters, geysers, icicles
  client/Hud.luau               timer, coins, progress bar, danger meter, banners, win screen, level menu
  client/Audio.luau             sound effects, 3D kaiju sounds, per-level adaptive music, heartbeat
```

The kaiju and the moving obstacles run on each player's own client, timed by the shared server clock.
Every player gets a smooth personal chase even with lag, and players can be on different levels at the same
time. The server handles checkpoints, coins, wins and unlocks.
