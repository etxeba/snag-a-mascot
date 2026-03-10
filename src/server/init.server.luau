-- Server bootstrap. Order matters:
-- 1. RemoteEvents (must exist before any client joins)
-- 2. MapBuilder (creates Workspace geometry + SpawnLocations)
-- 3. TeamManager (creates Team instances, needs SpawnLocations already in Workspace)
-- 4. MascotManager (places mascots on pedestals, wires ProximityPrompts)
-- 5. GameManager (starts game loop)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared            = ReplicatedStorage:WaitForChild("Shared")

local RemoteEvents  = require(Shared:WaitForChild("RemoteEvents"))
local MapBuilder    = require(script:WaitForChild("MapBuilder"))
local TeamManager   = require(script:WaitForChild("TeamManager"))
local MascotManager = require(script:WaitForChild("MascotManager"))
local GameManager   = require(script:WaitForChild("GameManager"))

-- 1. Create all RemoteEvents so clients can WaitForChild immediately
RemoteEvents.createAll()

-- 2. Build the arena and get base data (capture zones, pedestals, etc.)
local baseDatas = MapBuilder.buildAll()

-- 3. Set up Teams and SpawnLocations
TeamManager.setupTeams()

-- 4. Spawn mascots and wire the capture detection loop
MascotManager.init(baseDatas, function(capturingTeamIndex: number, stolenFromTeamIndex: number)
	GameManager.onCapture(capturingTeamIndex, stolenFromTeamIndex)
end)

-- 5. Start game state (score tracking, win condition)
GameManager.init(function()
	MascotManager.resetAll()
end)

-- 6. Connect player lifecycle (team assignment, death → drop mascot)
TeamManager.connectPlayerEvents(function(player: Player)
	MascotManager.handleCarrierLeft(player)
end)

print("[Server] Capture the Mascot initialized!")
