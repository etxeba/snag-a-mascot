-- Shared RemoteEvent registry.
-- The SERVER creates all events; the client uses WaitForChild to find them.
-- Import this module from both server and client to get event references.

local RemoteEvents = {}

RemoteEvents.NAMES = {
	PLAYER_TEAM_ASSIGNED = "PlayerTeamAssigned",  -- server → specific client
	UPDATE_SCORES        = "UpdateScores",          -- server → all clients
	UPDATE_MASCOT_STATE  = "UpdateMascotState",     -- server → all clients
	ANNOUNCE             = "Announce",              -- server → all clients
	GAME_OVER            = "GameOver",              -- server → all clients
}

-- Called once by the server at startup to create all RemoteEvents
function RemoteEvents.createAll()
	local folder = Instance.new("Folder")
	folder.Name = "RemoteEvents"
	for _, name in RemoteEvents.NAMES do
		local re = Instance.new("RemoteEvent")
		re.Name = name
		re.Parent = folder
	end
	folder.Parent = game:GetService("ReplicatedStorage")
end

-- Called by server or client to get a specific event reference
-- Uses WaitForChild so the client safely waits for server creation
function RemoteEvents.get(name: string): RemoteEvent
	local folder = game:GetService("ReplicatedStorage"):WaitForChild("RemoteEvents", 10)
	return folder:WaitForChild(name, 10) :: RemoteEvent
end

return RemoteEvents
