# Snag-a-Mascot — Roblox Game

## Overview
A 5-team "Capture the Mascot" Roblox game. Each team has a mascot sitting on a pedestal in their base. Players steal rival mascots and return them to their own capture zone to score. First team to **3 captures** wins, then a new round begins after 8 seconds.

## Toolchain
- **Language:** Luau (`.luau` files)
- **Build tool:** [Rojo](https://rojo.space/) v7.7.0-rc.1 — managed via [Aftman](https://github.com/LPGhatguy/aftman)
- **Build:** `rojo build -o "snag-a-mascot.rbxlx"`
- **Serve (live sync to Studio):** `rojo serve`
- **Place file:** `snag-a-mascot.rbxl`

## Project Structure
```
src/
  shared/
    GameConfig.luau      -- Constants, team definitions, pentagon math
    RemoteEvents.luau    -- Event registry (server creates, both sides consume)
  server/
    init.server.luau     -- Bootstrap: init order matters (see below)
    MapBuilder.luau      -- Builds all Workspace geometry (floor, bases, walls, pedestals, capture zones, spawns)
    TeamManager.luau     -- Roblox Team creation, player assignment (smallest team), death/leave handling
    MascotManager.luau   -- Mascot state machine + 5 mascot model builders + ProximityPrompt wiring
    GameManager.luau     -- Score tracking, win condition, round reset
  client/
    init.client.luau     -- HUD only (scoreboard, team indicator, announcement banner, game-over screen)
```

Rojo maps:
- `src/shared` → `ReplicatedStorage.Shared`
- `src/server` → `ServerScriptService.Server`
- `src/client` → `StarterPlayer.StarterPlayerScripts.Client`

## Server Init Order (init.server.luau)
1. `RemoteEvents.createAll()` — must be first so clients can WaitForChild
2. `MapBuilder.buildAll()` — creates Workspace geometry, returns `BaseData[]`
3. `TeamManager.setupTeams()` — creates Team instances
4. `MascotManager.init(baseDatas, onCapture)` — spawns mascots, wires ProximityPrompts + Heartbeat loop
5. `GameManager.init(onMascotReset)` — starts score tracking
6. `TeamManager.connectPlayerEvents(onCarrierLeft)` — player lifecycle hooks

## Game Config (GameConfig.luau)
| Constant | Value |
|---|---|
| `CAPTURES_TO_WIN` | 3 |
| `MASCOT_RETURN_DELAY` | 15 seconds |
| `PENTAGON_RADIUS` | 200 studs |

### Teams (pentagon order, starting north, clockwise)
| # | Team | Mascot | Color |
|---|---|---|---|
| 1 | Eagles | Eagle | Bright red |
| 2 | Tigers | Tiger | Bright orange |
| 3 | Bears | Bear | Reddish brown |
| 4 | Wolves | Wolf | Medium stone grey |
| 5 | Sharks | Shark | Sand blue |

## RemoteEvents
All server → client (no client → server events):
- `PlayerTeamAssigned` — sent to specific client on join
- `UpdateScores` — broadcast when any score changes
- `UpdateMascotState` — broadcast on every mascot state transition
- `Announce` — broadcast text banner messages
- `GameOver` — broadcast with winner index, name, final scores

## Mascot State Machine
States: `home → carried → dropped → home`
- **Pickup:** ProximityPrompt (0.4s hold, 10 stud range). Only enemies can steal. Mascot welds above carrier's head (+7Y).
- **Drop:** Carrier dies or leaves → mascot drops, starts 15s timer to auto-return.
- **Teammate rescue:** Teammate interacts with own dropped mascot → immediate return.
- **Capture:** Heartbeat checks if carrier enters their own team's capture zone → `returnToBase()` + `onCapture()`.
- **Reset:** `MascotManager.resetAll()` called on new round.

## Map Layout
- Terrain: 840×840 stud `workspace.Terrain` generated with 3-octave Perlin noise (8-stud column grid)
  - Materials: `Grass` (low), `LeafyGrass` (mid-slope >16 studs), `Rock` (peaks >26 studs)
  - Smooth flat zones carved around each base (65-stud radius) and map center (40-stud radius)
  - Yields every row during generation to keep server responsive
- 5 bases at `PENTAGON_RADIUS` (200 studs) from center
- Each base: 50×50 colored platform + 3-sided perimeter walls (arena-facing side open)
- **Pedestal:** 8×3×8 Neon part, pushed 18 studs toward back of base
- **Capture zone:** 12×4×12 semi-transparent Neon part, 15 studs toward arena center from base center
- 4 SpawnLocations per base, spread at 14 stud radius

## Client HUD (init.client.luau)
Pure display — no game logic. Reacts to RemoteEvents:
- Top-left scoreboard with per-team rows (gold color when 1 capture away from win)
- Top-right team indicator
- Center-top announcement banner (auto-hides after 4s)
- Fullscreen game-over overlay (auto-hides after 8s matching server reset)
