-- Builds all Workspace geometry: hilly SF terrain, team bases, spawn locations,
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
	p.Anchored      = true
	p.CanCollide    = true
	p.TopSurface    = Enum.SurfaceType.Smooth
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
	lbl.Size                   = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text                   = text
	lbl.TextColor3             = textColor
	lbl.TextScaled             = true
	lbl.Font                   = Enum.Font.GothamBold
	lbl.TextStrokeTransparency = 0
	lbl.TextStrokeColor3       = Color3.new(0, 0, 0)
	lbl.Parent                 = bb
end

-- ── Terrain Generation ───────────────────────────────────────────────────────
-- Fills workspace.Terrain with San Francisco-style hills using three octaves
-- of Perlin noise. School bases and the map centre are smoothly flattened so
-- Part structures sit cleanly on level ground.

local TERRAIN_EXTENT = 420   -- half-width of generated area in studs
local TERRAIN_STEP   = 8     -- column grid spacing; aligns with terrain voxel LOD
local TERRAIN_MIN_Y  = -50   -- bottom of each filled terrain column

local function generateTerrain(basePositions: { Vector3 })
	local terrain = workspace.Terrain
	terrain:Clear()

	local cols = math.floor(TERRAIN_EXTENT * 2 / TERRAIN_STEP)

	for xi = 0, cols do
		for zi = 0, cols do
			local wx = -TERRAIN_EXTENT + xi * TERRAIN_STEP
			local wz = -TERRAIN_EXTENT + zi * TERRAIN_STEP

			-- Three Perlin octaves → layered SF-style topography
			--   h1: broad hill masses (Twin Peaks / Nob Hill scale)
			--   h2: neighbourhood-level rolls
			--   h3: fine surface texture
			local h1 = math.noise(wx * 0.0038, wz * 0.0038, 11)
			local h2 = math.noise(wx * 0.011,  wz * 0.011,  4)
			local h3 = math.noise(wx * 0.029,  wz * 0.029,  7)
			local rawH = h1 * 36 + h2 * 14 + h3 * 5

			-- Quadratic falloff flattens terrain around each school base
			local flatT = 1.0
			for _, bp in basePositions do
				local d = math.sqrt((wx - bp.X) ^ 2 + (wz - bp.Z) ^ 2)
				if d < 65 then
					local t = d / 65
					flatT = math.min(flatT, t * t)
				end
			end

			-- Smaller flat clearing at the map centre
			local cd = math.sqrt(wx * wx + wz * wz)
			if cd < 40 then
				local t = cd / 40
				flatT = math.min(flatT, t * t)
			end

			local surfH = rawH * flatT

			-- Material varies by elevation: grass → leafy grass → rock at peaks
			local mat = Enum.Material.Grass
			if surfH > 26 then
				mat = Enum.Material.Rock
			elseif surfH > 16 then
				mat = Enum.Material.LeafyGrass
			end

			-- Fill one column from TERRAIN_MIN_Y up to surfH
			local colH   = math.max(TERRAIN_STEP, surfH - TERRAIN_MIN_Y)
			local centerY = TERRAIN_MIN_Y + colH * 0.5

			terrain:FillBlock(
				CFrame.new(wx, centerY, wz),
				Vector3.new(TERRAIN_STEP, colH, TERRAIN_STEP),
				mat
			)
		end

		-- Yield each row to keep the server responsive during startup
		task.wait()
	end
end

-- ── Main build function ──────────────────────────────────────────────────────

function MapBuilder.buildAll(): { BaseData }
	local workspace  = game:GetService("Workspace")
	local positions  = GameConfig.getBasePositions()
	local mapFolder  = Instance.new("Folder")
	mapFolder.Name   = "Map"
	mapFolder.Parent = workspace

	-- Generate hilly SF terrain (replaces the old flat ArenaFloor Part)
	generateTerrain(positions)

	local baseDatas: { BaseData } = {}

	for i, teamData in GameConfig.TEAMS do
		local pos = positions[i]
		local teamFolder = Instance.new("Folder")
		teamFolder.Name   = teamData.name .. "_Base"
		teamFolder.Parent = mapFolder

		-- Base platform (colored, sits on the flattened terrain zone)
		local platform = makePart({
			Name       = "Platform",
			Size       = Vector3.new(50, 1, 50),
			CFrame     = CFrame.new(pos.X, 0, pos.Z),
			BrickColor = teamData.brickColor,
			Material   = Enum.Material.SmoothPlastic,
			Parent     = teamFolder,
		})
		addBillboard(platform, teamData.name .. " Base", teamData.color3)

		-- Low perimeter walls (4 sides); the face toward the arena is left open
		local wallDefs = {
			{ offset = Vector3.new(0,  3,  26), size = Vector3.new(50, 6, 2) },
			{ offset = Vector3.new(0,  3, -26), size = Vector3.new(50, 6, 2) },
			{ offset = Vector3.new( 26, 3, 0),  size = Vector3.new(2, 6, 50) },
			{ offset = Vector3.new(-26, 3, 0),  size = Vector3.new(2, 6, 50) },
		}
		for _, def in wallDefs do
			local wallPos      = pos + def.offset
			local distToCenter = Vector3.new(wallPos.X, 0, wallPos.Z).Magnitude
			if distToCenter > (pos.Magnitude - 5) then
				makePart({
					Size       = def.size,
					Position   = pos + def.offset,
					BrickColor = teamData.brickColor,
					Material   = Enum.Material.SmoothPlastic,
					Parent     = teamFolder,
				})
			end
		end

		-- Mascot pedestal (elevated neon platform at the back of the base)
		local toCenter   = (Vector3.new(0, 0, 0) - pos).Unit
		local pedestalPos = pos - toCenter * 18
		local pedestal = makePart({
			Name       = "MascotPedestal",
			Size       = Vector3.new(8, 3, 8),
			CFrame     = CFrame.new(pedestalPos.X, 1.5, pedestalPos.Z),
			BrickColor = teamData.brickColor,
			Material   = Enum.Material.Neon,
			Parent     = teamFolder,
		})

		-- Capture zone (semi-transparent neon box near the base entrance)
		local capturePos  = pos + toCenter * 15
		local captureZone = makePart({
			Name         = "CaptureZone",
			Size         = Vector3.new(12, 4, 12),
			CFrame       = CFrame.new(capturePos.X, 2, capturePos.Z),
			BrickColor   = teamData.brickColor,
			Material     = Enum.Material.Neon,
			Transparency = 0.6,
			CanCollide   = false,
			Parent       = teamFolder,
		})
		captureZone:SetAttribute("TeamName", teamData.name)

		-- SpawnLocations (4 per base, evenly spread around the platform)
		for s = 1, 4 do
			local spawnAngle  = ((s - 1) / 4) * (2 * math.pi)
			local spawnOffset = Vector3.new(math.cos(spawnAngle) * 14, 1, math.sin(spawnAngle) * 14)
			local spawn = Instance.new("SpawnLocation")
			spawn.Name                   = teamData.name .. "Spawn" .. s
			spawn.Size                   = Vector3.new(5, 1, 5)
			spawn.CFrame                 = CFrame.new(pos + spawnOffset)
			spawn.BrickColor             = teamData.brickColor
			spawn.Anchored               = true
			spawn.Neutral                = false
			spawn.TeamColor              = teamData.brickColor
			spawn.AllowTeamChangeOnTouch = false
			spawn.Duration               = 0
			spawn.Parent                 = teamFolder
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
