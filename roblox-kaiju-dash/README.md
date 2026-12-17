# Kaiju Dash: Run Home! 🦖🏃🏠

A Roblox side-scrolling platformer. A giant kaiju named **GRONK** is stomping through the city behind you.
Run, jump and stomp your way through the obstacle course and reach your **house** before it catches you.

- Side-view camera; you can only run left and right, like a classic platformer
- Jump over gaps, climb staircases, and bonk **"!" blocks** from below for coins or **Speed Boots**
- Stomp **crabs** from above (touching them from the side gets you pinched)
- Ride **moving platforms** over lava, sprint across a **crumbling bridge**, dodge spinning **fire bars** and **spikes**
- Launch off a **spring** over a wall that's too tall to jump
- GRONK speeds up the longer it chases you, sprints if you get far ahead, and spits **fireballs**
  (its back plates glow orange first; a hit slows you down)
- **Checkpoint flags** save your progress. If you're caught you respawn there with a short head start
- Timer, coin counter, progress bar (you vs. GRONK vs. home), a danger meter, and a "You made it home!" screen
- Leaderboard: Wins, Coins and Best time (best times are saved once the game is published)
- Multiplayer: every player gets their own kaiju chasing them
- **Sound and music**: chase music that speeds up as GRONK closes in, a heartbeat when it's right behind you,
  3D roars, stomps and fireball whooshes coming from the monster, coin pickups that rise in pitch in combos,
  springs, crab squishes, block bonks, power-ups, checkpoint chimes, countdown beeps, a death sting
  (the music goes muffled while you're down) and a victory fanfare. Toggle music with the button or **M**.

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
| Music on/off | M | | 🎵 button (bottom right) |

## The course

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

The level layout is in `LevelBuilder.build()` in `src/server/LevelBuilder.luau`. Each section is a few lines such as
`b:ground(150, 170)`, `b:crab(310, 340)` or `b:movingPlatform(...)`, so you can rearrange it or add sections.
X is the distance along the course (the house is at 905). Y is height, and the ground is at 0.

## Saving best times

Best times use an OrderedDataStore. They save only when the game is **published** and
**Game Settings → Security → Enable Studio Access to API Services** is on. Otherwise the game still works,
and best times last only for the session.

## How it's built

```
src/
  shared/Config.luau            tuning numbers (ReplicatedStorage.KaijuDash)
  server/GameServer.server.luau spawning, checkpoints, coins, win detection, leaderstats, saving
  server/LevelBuilder.luau      builds the entire course, city backdrop and house out of Parts
  server/AudioFinder.server.luau picks an audio id for every sound (Config id, or Creator Store search)
  client/ClientMain.client.luau side-scroll camera and controls, game loop, death and win sequence
  client/Kaiju.luau             the kaiju: built from parts, animated walk/roar/chomp, fireballs
  client/Obstacles.luau         coins, "!" blocks, springs, platforms, fire bars, crabs, hazards
  client/Hud.luau               timer, coins, progress bar, danger meter, banners, win screen
  client/Audio.luau             sound effects, 3D kaiju sounds, adaptive music, heartbeat, muffle/duck
```

The kaiju and the moving obstacles run on each player's own client, timed by the shared server clock.
Every player gets a smooth personal chase even with lag. The server handles checkpoints, coins and wins.
