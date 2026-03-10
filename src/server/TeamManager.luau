-- Manages Roblox Teams, assigns players to the smallest team on join,
-- and forwards character death events to MascotManager.

local Players    = game:GetService("Players")
local Teams      = game:GetService("Teams")
local GameConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GameConfig"))
local RemoteEvents = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RemoteEvents"))

local TeamManager = {}

local robloxTeams: { [number]: Team } = {}

function TeamManager.setupTeams()
	for i, teamData in GameConfig.TEAMS do
		local team            = Instance.new("Team")
		team.Name             = teamData.name
		team.TeamColor        = teamData.brickColor
		team.AutoAssignable   = false  -- we assign manually for balance
		team.Parent           = Teams
		robloxTeams[i]        = team
	end
end

-- Returns the team with the fewest current members
local function getSmallestTeam(): (number, Team)
	local counts: { [number]: number } = {}
	for i = 1, #GameConfig.TEAMS do
		counts[i] = 0
	end
	for _, player in Players:GetPlayers() do
		if player.Team then
			for i, team in robloxTeams do
				if player.Team == team then
					counts[i] += 1
				end
			end
		end
	end
	local minIndex = 1
	local minCount = math.huge
	for i, count in counts do
		if count < minCount then
			minCount = count
			minIndex = i
		end
	end
	return minIndex, robloxTeams[minIndex]
end

function TeamManager.assignPlayer(player: Player)
	local teamIndex, team = getSmallestTeam()
	player.Team      = team
	player.TeamColor = team.TeamColor
	RemoteEvents.get(RemoteEvents.NAMES.PLAYER_TEAM_ASSIGNED):FireClient(
		player,
		GameConfig.TEAMS[teamIndex].name,
		GameConfig.TEAMS[teamIndex].color3
	)
end

function TeamManager.getTeamIndex(player: Player): number?
	if not player.Team then return nil end
	for i, team in robloxTeams do
		if player.Team == team then
			return i
		end
	end
	return nil
end

-- Connect player lifecycle events; mascotDropCallback is called when a carrier dies.
function TeamManager.connectPlayerEvents(mascotDropCallback: (player: Player) -> ())
	local function onCharacterAdded(player: Player, character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			mascotDropCallback(player)
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		TeamManager.assignPlayer(player)
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
		-- Handle case where character already exists (Studio test)
		if player.Character then
			onCharacterAdded(player, player.Character)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		mascotDropCallback(player)
	end)

	-- Handle players already in-game (Studio playtest edge case)
	for _, player in Players:GetPlayers() do
		TeamManager.assignPlayer(player)
		if player.Character then
			onCharacterAdded(player, player.Character)
		end
	end
end

return TeamManager
