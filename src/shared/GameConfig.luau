local GameConfig = {}

-- Game rules
GameConfig.CAPTURES_TO_WIN    = 3
GameConfig.MASCOT_RETURN_DELAY = 15  -- seconds before a dropped mascot returns home
GameConfig.PENTAGON_RADIUS     = 120  -- studs from arena center to each base center

-- Five schools, each with a unique mascot
-- Index order determines position on the pentagon (starting north, clockwise)
GameConfig.TEAMS = {
	{
		name       = "Eagles",
		mascotName = "Eagle",
		color3     = Color3.fromRGB(220, 50, 50),
		brickColor = BrickColor.new("Bright red"),
	},
	{
		name       = "Tigers",
		mascotName = "Tiger",
		color3     = Color3.fromRGB(230, 120, 0),
		brickColor = BrickColor.new("Bright orange"),
	},
	{
		name       = "Bears",
		mascotName = "Bear",
		color3     = Color3.fromRGB(150, 90, 40),
		brickColor = BrickColor.new("Reddish brown"),
	},
	{
		name       = "Wolves",
		mascotName = "Wolf",
		color3     = Color3.fromRGB(140, 140, 140),
		brickColor = BrickColor.new("Medium stone grey"),
	},
	{
		name       = "Sharks",
		mascotName = "Shark",
		color3     = Color3.fromRGB(80, 130, 200),
		brickColor = BrickColor.new("Sand blue"),
	},
}

-- Compute the 5 base center positions on a pentagon
-- Starts at the top (north) and goes clockwise
function GameConfig.getBasePositions(): { Vector3 }
	local positions = {}
	local count = #GameConfig.TEAMS
	for i = 1, count do
		local angle = ((i - 1) / count) * (2 * math.pi) - (math.pi / 2)
		positions[i] = Vector3.new(
			math.cos(angle) * GameConfig.PENTAGON_RADIUS,
			0,
			math.sin(angle) * GameConfig.PENTAGON_RADIUS
		)
	end
	return positions
end

return GameConfig
