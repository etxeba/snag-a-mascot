-- Tracks scores, enforces the win condition, and orchestrates game resets.

local Players      = game:GetService("Players")
local GameConfig   = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GameConfig"))
local RemoteEvents = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RemoteEvents"))

local GameManager = {}

local scores: { [number]: number } = {}
local gameActive = false
local mascotResetCallback: (() -> ())? = nil

local function broadcastScores()
	RemoteEvents.get(RemoteEvents.NAMES.UPDATE_SCORES):FireAllClients(scores)
end

local function announce(msg: string)
	RemoteEvents.get(RemoteEvents.NAMES.ANNOUNCE):FireAllClients(msg)
end

local function resetGame()
	for i = 1, #GameConfig.TEAMS do
		scores[i] = 0
	end
	gameActive = true
	if mascotResetCallback then
		mascotResetCallback()
	end
	-- Respawn all players
	for _, player in Players:GetPlayers() do
		player:LoadCharacter()
	end
	broadcastScores()
	announce("New round! First to " .. GameConfig.CAPTURES_TO_WIN .. " captures wins!")
end

local function onGameOver(winnerIndex: number)
	gameActive = false
	local teamData = GameConfig.TEAMS[winnerIndex]

	RemoteEvents.get(RemoteEvents.NAMES.GAME_OVER):FireAllClients(winnerIndex, teamData.name, scores)
	announce(teamData.name .. " win the game!")

	task.delay(8, resetGame)
end

-- capturingTeamIndex scored; stolenFromTeamIndex lost their mascot
function GameManager.onCapture(capturingTeamIndex: number, stolenFromTeamIndex: number)
	if not gameActive then return end

	scores[capturingTeamIndex] = (scores[capturingTeamIndex] or 0) + 1
	broadcastScores()

	local capturer  = GameConfig.TEAMS[capturingTeamIndex]
	local victim    = GameConfig.TEAMS[stolenFromTeamIndex]
	announce(capturer.name .. " captured the " .. victim.mascotName .. "! (" .. scores[capturingTeamIndex] .. "/" .. GameConfig.CAPTURES_TO_WIN .. ")")

	if scores[capturingTeamIndex] >= GameConfig.CAPTURES_TO_WIN then
		onGameOver(capturingTeamIndex)
	end
end

function GameManager.init(onMascotReset: () -> ())
	mascotResetCallback = onMascotReset
	for i = 1, #GameConfig.TEAMS do
		scores[i] = 0
	end
	gameActive = true
	broadcastScores()
end

return GameManager
