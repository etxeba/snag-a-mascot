-- Builds all Workspace geometry: arena floor, team bases, spawn locations,
-- capture zones, and mascot pedestals. Returns base data for other managers.

local GameConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GameConfig"))

export type BaseData = {
	teamIndex       : number,
	teamName        : string,
	centerPos       : Vector3,
	captureZonePart : BasePart,
	pedestalPart    : BasePart,
}

local MapBuilder = {}

local function makePart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored    = true
	p.CanCollide  = true
	p.TopSurface  = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function addBillboard(parent: BasePart, text: string, textColor: Color3)
	local bb = Instance.new("BillboardGui")
	bb.Size          = UDim2.new(0, 180, 0, 40)
	bb.StudsOffset   = Vector3.new(0, 4, 0)
	bb.AlwaysOnTop   = false
	bb.Parent        = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size                  = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text                  = text
	lbl.TextColor3            = textColor
	lbl.TextScaled            = true
	lbl.Font                  = Enum.Font.GothamBold
	lbl.TextStrokeTransparency = 0
	lbl.TextStrokeColor3      = Color3.new(0, 0, 0)
	lbl.Parent                = bb
end

function MapBuilder.buildAll(): { BaseData }
	local workspace   = game:GetService("Workspace")
	local positions   = GameConfig.getBasePositions()
	local mapFolder   = Instance.new("Folder")
	mapFolder.Name    = "Map"
	mapFolder.Parent  = workspace

	-- Central arena floor
	makePart({
		Name        = "ArenaFloor",
		Size        = Vector3.new(320, 1, 320),
		Position    = Vector3.new(0, -0.5, 0),
		BrickColor  = BrickColor.new("Medium green"),
		Material    = Enum.Material.Grass,
		Parent      = mapFolder,
	})

	local baseDatas: { BaseData } = {}

	for i, teamData in GameConfig.TEAMS do
		local pos = positions[i]
		local teamFolder = Instance.new("Folder")
		teamFolder.Name  = teamData.name .. "_Base"
		teamFolder.Parent = mapFolder

		-- Base platform (colored)
		local platform = makePart({
			Name       = "Platform",
			Size       = Vector3.new(50, 1, 50),
			CFrame     = CFrame.new(pos.X, 0, pos.Z),
			BrickColor = teamData.brickColor,
			Material   = Enum.Material.SmoothPlastic,
			Parent     = teamFolder,
		})
		addBillboard(platform, teamData.name .. " Base", teamData.color3)

		-- Low perimeter walls (4 sides)
		local wallDefs = {
			{ offset = Vector3.new(0, 3, 26),   size = Vector3.new(50, 6, 2) },
			{ offset = Vector3.new(0, 3, -26),  size = Vector3.new(50, 6, 2) },
			{ offset = Vector3.new(26, 3, 0),   size = Vector3.new(2, 6, 50) },
			{ offset = Vector3.new(-26, 3, 0),  size = Vector3.new(2, 6, 50) },
		}
		for _, def in wallDefs do
			-- Leave the wall facing the arena open (the one closest to center)
			local wallPos = pos + def.offset
			local distToCenter = Vector3.new(wallPos.X, 0, wallPos.Z).Magnitude
			if distToCenter > (pos.Magnitude - 5) then
				-- This wall faces AWAY from center — keep it (back/side walls only)
				makePart({
					Size      = def.size,
					Position  = pos + def.offset,
					BrickColor = teamData.brickColor,
					Material  = Enum.Material.SmoothPlastic,
					Parent    = teamFolder,
				})
			end
		end

		-- Mascot pedestal (elevated platform at back of base)
		local toCenter   = (Vector3.new(0, 0, 0) - pos).Unit
		local pedestalPos = pos - toCenter * 18  -- push toward back of base
		local pedestal = makePart({
			Name      = "MascotPedestal",
			Size      = Vector3.new(8, 3, 8),
			CFrame    = CFrame.new(pedestalPos.X, 1.5, pedestalPos.Z),
			BrickColor = teamData.brickColor,
			Material  = Enum.Material.Neon,
			Parent    = teamFolder,
		})

		-- Capture zone (semi-transparent region at the front of the base)
		local capturePos = pos + toCenter * 15  -- near base entrance
		local captureZone = makePart({
			Name             = "CaptureZone",
			Size             = Vector3.new(12, 4, 12),
			CFrame           = CFrame.new(capturePos.X, 2, capturePos.Z),
			BrickColor       = teamData.brickColor,
			Material         = Enum.Material.Neon,
			Transparency     = 0.6,
			CanCollide       = false,
			Parent           = teamFolder,
		})
		captureZone:SetAttribute("TeamName", teamData.name)

		-- SpawnLocations (4 per base, spread around the platform)
		for s = 1, 4 do
			local spawnAngle = ((s - 1) / 4) * (2 * math.pi)
			local spawnOffset = Vector3.new(math.cos(spawnAngle) * 14, 1, math.sin(spawnAngle) * 14)
			local spawn = Instance.new("SpawnLocation")
			spawn.Name               = teamData.name .. "Spawn" .. s
			spawn.Size               = Vector3.new(5, 1, 5)
			spawn.CFrame             = CFrame.new(pos + spawnOffset)
			spawn.BrickColor         = teamData.brickColor
			spawn.Anchored           = true
			spawn.Neutral            = false
			spawn.TeamColor          = teamData.brickColor
			spawn.AllowTeamChangeOnTouch = false
			spawn.Duration           = 0
			spawn.Parent             = teamFolder
		end

		baseDatas[i] = {
			teamIndex       = i,
			teamName        = teamData.name,
			centerPos       = pos,
			captureZonePart = captureZone,
			pedestalPart    = pedestal,
		}
	end

	return baseDatas
end

return MapBuilder
