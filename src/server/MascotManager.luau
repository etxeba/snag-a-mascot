-- Builds mascot models and manages the mascot state machine:
-- home → carried → dropped → home
-- Exposes a capture detection Heartbeat loop and a callback for scoring.

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local GameConfig   = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GameConfig"))
local RemoteEvents = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RemoteEvents"))

local MapBuilder   = require(script.Parent.MapBuilder)

export type MascotState = {
	model       : Model,
	teamIndex   : number,
	homePos     : CFrame,
	state       : "home" | "carried" | "dropped",
	carrier     : Player?,
	weld        : WeldConstraint?,
	dropThread  : thread?,
}

local MascotManager = {}

local allStates: { [number]: MascotState } = {}
-- tracks which mascot (by teamIndex) each player is carrying
local carrierMap: { [Player]: number } = {}

-- ──────────────────────────────────────────────────
-- Mascot model builders (one per school, same API)
-- Each returns a Model with PrimaryPart = "Body"
-- All decorative parts are welded to Body and CanCollide = false
-- ──────────────────────────────────────────────────

local function weld(body: BasePart, part: BasePart, offset: CFrame)
	part.CanCollide = false
	part.Anchored   = false
	part.CFrame     = body.CFrame * offset
	local w  = Instance.new("WeldConstraint")
	w.Part0  = body
	w.Part1  = part
	w.Parent = body
end

local function newPart(color: BrickColor, size: Vector3, shape: Enum.PartType?): Part
	local p          = Instance.new("Part")
	p.BrickColor     = color
	p.Size           = size
	p.Material       = Enum.Material.SmoothPlastic
	p.TopSurface     = Enum.SurfaceType.Smooth
	p.BottomSurface  = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	return p
end

local function newWedge(color: BrickColor, size: Vector3): WedgePart
	local p         = Instance.new("WedgePart")
	p.BrickColor    = color
	p.Size          = size
	p.Material      = Enum.Material.SmoothPlastic
	p.TopSurface    = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- Eagle: white body + brown wings + yellow beak
local function buildEagle(bc: BrickColor): Model
	local model   = Instance.new("Model")
	model.Name    = "Eagle"
	local white   = BrickColor.new("White")
	local brown   = BrickColor.new("Dark orange")
	local yellow  = BrickColor.new("Bright yellow")

	local body = newPart(white, Vector3.new(3, 2, 3.5), Enum.PartType.Ball)
	body.Name   = "Body"
	body.Parent = model

	local head = newPart(white, Vector3.new(2, 2, 2), Enum.PartType.Ball)
	head.Parent = model
	weld(body, head, CFrame.new(0, 1.5, -1.5))

	local beak = newWedge(yellow, Vector3.new(0.6, 0.6, 1.2))
	beak.Parent = model
	weld(body, beak, CFrame.new(0, 1.3, -2.8))

	local wingL = newPart(brown, Vector3.new(4.5, 0.4, 2.5))
	wingL.Parent = model
	weld(body, wingL, CFrame.new(-3.5, 0.3, 0) * CFrame.Angles(0, 0, math.rad(15)))

	local wingR = newPart(brown, Vector3.new(4.5, 0.4, 2.5))
	wingR.Parent = model
	weld(body, wingR, CFrame.new(3.5, 0.3, 0) * CFrame.Angles(0, 0, math.rad(-15)))

	local tail = newWedge(brown, Vector3.new(2, 0.4, 2))
	tail.Parent = model
	weld(body, tail, CFrame.new(0, -0.3, 2) * CFrame.Angles(0, math.rad(180), 0))

	model.PrimaryPart = body
	return model
end

-- Tiger: orange body + black stripes + round head + ears
local function buildTiger(bc: BrickColor): Model
	local model    = Instance.new("Model")
	model.Name     = "Tiger"
	local orange   = BrickColor.new("Bright orange")
	local black    = BrickColor.new("Really black")

	local body = newPart(orange, Vector3.new(3, 2.5, 4.5))
	body.Name   = "Body"
	body.Parent = model

	local head = newPart(orange, Vector3.new(2.5, 2.5, 2.5), Enum.PartType.Ball)
	head.Parent = model
	weld(body, head, CFrame.new(0, 0.5, -2.8))

	local earL = newPart(orange, Vector3.new(0.8, 1, 0.4))
	earL.Parent = model
	weld(body, earL, CFrame.new(-0.9, 2.2, -2.8) * CFrame.Angles(0, 0, math.rad(-15)))

	local earR = newPart(orange, Vector3.new(0.8, 1, 0.4))
	earR.Parent = model
	weld(body, earR, CFrame.new(0.9, 2.2, -2.8) * CFrame.Angles(0, 0, math.rad(15)))

	for i = 1, 3 do
		local stripe = newPart(black, Vector3.new(3.1, 0.5, 0.5))
		stripe.Parent = model
		weld(body, stripe, CFrame.new(0, 0.8 - (i - 1) * 0.8, (i - 2) * 1))
	end

	local tail = newPart(orange, Vector3.new(0.7, 0.7, 3))
	tail.Parent = model
	weld(body, tail, CFrame.new(0, 1, 3.2) * CFrame.Angles(math.rad(-40), 0, 0))

	model.PrimaryPart = body
	return model
end

-- Bear: round brown body + round head + snout + ears
local function buildBear(bc: BrickColor): Model
	local model  = Instance.new("Model")
	model.Name   = "Bear"
	local brown  = BrickColor.new("Reddish brown")
	local tan    = BrickColor.new("Pastel brown")

	local body = newPart(brown, Vector3.new(4, 4, 4), Enum.PartType.Ball)
	body.Name   = "Body"
	body.Parent = model

	local head = newPart(brown, Vector3.new(2.8, 2.8, 2.8), Enum.PartType.Ball)
	head.Parent = model
	weld(body, head, CFrame.new(0, 2.5, -1.5))

	local snout = newPart(tan, Vector3.new(1.4, 1, 1), Enum.PartType.Ball)
	snout.Parent = model
	weld(body, snout, CFrame.new(0, 2.2, -3))

	local earL = newPart(brown, Vector3.new(1.2, 1.2, 0.6), Enum.PartType.Ball)
	earL.Parent = model
	weld(body, earL, CFrame.new(-1.2, 4.2, -1.2))

	local earR = newPart(brown, Vector3.new(1.2, 1.2, 0.6), Enum.PartType.Ball)
	earR.Parent = model
	weld(body, earR, CFrame.new(1.2, 4.2, -1.2))

	model.PrimaryPart = body
	return model
end

-- Wolf: grey elongated body + wedge snout + pointed ears + tail
local function buildWolf(bc: BrickColor): Model
	local model = Instance.new("Model")
	model.Name  = "Wolf"
	local grey  = BrickColor.new("Medium stone grey")
	local dark  = BrickColor.new("Dark stone grey")
	local light = BrickColor.new("Light stone grey")

	local body = newPart(grey, Vector3.new(3, 2.5, 4.5))
	body.Name   = "Body"
	body.Parent = model

	local head = newPart(grey, Vector3.new(2.2, 2, 2.5))
	head.Parent = model
	weld(body, head, CFrame.new(0, 0.5, -3))

	local snout = newWedge(light, Vector3.new(1.2, 0.8, 2.2))
	snout.Parent = model
	weld(body, snout, CFrame.new(0, 0, -4.5) * CFrame.Angles(0, math.rad(180), 0))

	local earL = newWedge(dark, Vector3.new(0.7, 1.8, 0.5))
	earL.Parent = model
	weld(body, earL, CFrame.new(-0.9, 2.5, -2.8))

	local earR = newWedge(dark, Vector3.new(0.7, 1.8, 0.5))
	earR.Parent = model
	weld(body, earR, CFrame.new(0.9, 2.5, -2.8))

	local tail = newPart(grey, Vector3.new(0.8, 0.8, 3.5))
	tail.Parent = model
	weld(body, tail, CFrame.new(0, 2, 3) * CFrame.Angles(math.rad(-50), 0, 0))

	model.PrimaryPart = body
	return model
end

-- Shark: blue-grey torpedo body + dorsal fin + belly + tail fin
local function buildShark(bc: BrickColor): Model
	local model  = Instance.new("Model")
	model.Name   = "Shark"
	local blue   = BrickColor.new("Sand blue")
	local white  = BrickColor.new("White")

	local body = newPart(blue, Vector3.new(3, 2.5, 6.5))
	body.Name   = "Body"
	body.Parent = model

	-- Nose cone
	local nose = newWedge(blue, Vector3.new(2.5, 2, 2))
	nose.Parent = model
	weld(body, nose, CFrame.new(0, 0, -4.2) * CFrame.Angles(0, math.rad(180), 0))

	-- Dorsal fin
	local fin = newWedge(blue, Vector3.new(0.5, 2.5, 2))
	fin.Parent = model
	weld(body, fin, CFrame.new(0, 2.5, -0.5))

	-- Pectoral fins
	local finL = newPart(blue, Vector3.new(3, 0.4, 2))
	finL.Parent = model
	weld(body, finL, CFrame.new(-2.5, -0.5, 0) * CFrame.Angles(0, 0, math.rad(20)))

	local finR = newPart(blue, Vector3.new(3, 0.4, 2))
	finR.Parent = model
	weld(body, finR, CFrame.new(2.5, -0.5, 0) * CFrame.Angles(0, 0, math.rad(-20)))

	-- White belly
	local belly = newPart(white, Vector3.new(2.2, 1, 5.5))
	belly.Parent = model
	weld(body, belly, CFrame.new(0, -1.2, -0.3))

	-- Tail fin
	local tailFin = newWedge(blue, Vector3.new(0.5, 2, 2.5))
	tailFin.Parent = model
	weld(body, tailFin, CFrame.new(0, 0.5, 4) * CFrame.Angles(0, 0, 0))

	model.PrimaryPart = body
	return model
end

local BUILDERS = { buildEagle, buildTiger, buildBear, buildWolf, buildShark }

-- ──────────────────────────────────────────────────
-- BillboardGui label on each mascot
-- ──────────────────────────────────────────────────

local function addMascotLabel(body: BasePart, teamData: any)
	local bb              = Instance.new("BillboardGui")
	bb.Name               = "MascotLabel"
	bb.Size               = UDim2.new(0, 160, 0, 52)
	bb.StudsOffset        = Vector3.new(0, 6, 0)
	bb.AlwaysOnTop        = false
	bb.Parent             = body

	local nameLbl                   = Instance.new("TextLabel")
	nameLbl.Name                    = "NameLabel"
	nameLbl.Size                    = UDim2.fromScale(1, 0.55)
	nameLbl.BackgroundTransparency  = 1
	nameLbl.Text                    = teamData.name .. " " .. teamData.mascotName
	nameLbl.TextColor3              = Color3.new(1, 1, 1)
	nameLbl.TextScaled              = true
	nameLbl.Font                    = Enum.Font.GothamBold
	nameLbl.TextStrokeTransparency  = 0
	nameLbl.TextStrokeColor3        = Color3.new(0, 0, 0)
	nameLbl.Parent                  = bb

	local statusLbl                  = Instance.new("TextLabel")
	statusLbl.Name                   = "StatusLabel"
	statusLbl.Size                   = UDim2.fromScale(1, 0.45)
	statusLbl.Position               = UDim2.fromScale(0, 0.55)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Text                   = "AT BASE"
	statusLbl.TextColor3             = Color3.fromRGB(80, 255, 80)
	statusLbl.TextScaled             = true
	statusLbl.Font                   = Enum.Font.Gotham
	statusLbl.TextStrokeTransparency = 0
	statusLbl.TextStrokeColor3       = Color3.new(0, 0, 0)
	statusLbl.Parent                 = bb
end

local function setMascotLabelStatus(body: BasePart, text: string, color: Color3)
	local bb  = body:FindFirstChild("MascotLabel")
	if not bb then return end
	local lbl = bb:FindFirstChild("StatusLabel")
	if not lbl then return end
	;(lbl :: TextLabel).Text      = text
	;(lbl :: TextLabel).TextColor3 = color
end

-- ──────────────────────────────────────────────────
-- Broadcast helpers
-- ──────────────────────────────────────────────────

local function broadcastState(ms: MascotState)
	RemoteEvents.get(RemoteEvents.NAMES.UPDATE_MASCOT_STATE):FireAllClients(
		ms.teamIndex, ms.state, ms.carrier and ms.carrier.Name or nil
	)
end

local function announce(msg: string)
	RemoteEvents.get(RemoteEvents.NAMES.ANNOUNCE):FireAllClients(msg)
end

-- ──────────────────────────────────────────────────
-- State machine transitions
-- ──────────────────────────────────────────────────

local function returnToBase(ms: MascotState)
	if ms.dropThread then
		task.cancel(ms.dropThread)
		ms.dropThread = nil
	end
	if ms.weld then
		ms.weld:Destroy()
		ms.weld = nil
	end
	if ms.carrier then
		carrierMap[ms.carrier] = nil
		ms.carrier = nil
	end

	local body = ms.model.PrimaryPart :: BasePart
	body.Anchored = true
	ms.model:PivotTo(ms.homePos)

	ms.state = "home"

	local teamData = GameConfig.TEAMS[ms.teamIndex]
	-- Re-enable ProximityPrompt
	local prompt = body:FindFirstChildOfClass("ProximityPrompt")
	if prompt then prompt.Enabled = true end

	setMascotLabelStatus(body, "AT BASE", Color3.fromRGB(80, 255, 80))
	broadcastState(ms)
	announce(teamData.mascotName .. " returned to " .. teamData.name .. " base!")
end

local function dropMascot(ms: MascotState)
	if ms.state ~= "carried" then return end

	if ms.weld then
		ms.weld:Destroy()
		ms.weld = nil
	end
	if ms.carrier then
		carrierMap[ms.carrier] = nil
	end
	ms.carrier = nil

	local body = ms.model.PrimaryPart :: BasePart
	body.Anchored = false  -- let physics settle it where it falls
	ms.state      = "dropped"

	-- Re-enable the ProximityPrompt so someone can pick it up or a teammate returns it
	local prompt = body:FindFirstChildOfClass("ProximityPrompt")
	if prompt then prompt.Enabled = true end

	setMascotLabelStatus(body, "DROPPED!", Color3.fromRGB(255, 200, 0))
	broadcastState(ms)
	announce(GameConfig.TEAMS[ms.teamIndex].mascotName .. " was dropped! Returns in " .. GameConfig.MASCOT_RETURN_DELAY .. "s…")

	ms.dropThread = task.delay(GameConfig.MASCOT_RETURN_DELAY, function()
		if ms.state == "dropped" then
			returnToBase(ms)
		end
	end)
end

local function pickupMascot(ms: MascotState, player: Player)
	if ms.state == "carried" then return end
	if carrierMap[player] then return end  -- already carrying something

	-- Cancel any pending return timer
	if ms.dropThread then
		task.cancel(ms.dropThread)
		ms.dropThread = nil
	end

	local character = player.Character
	if not character then return end
	local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart
	if not hrp then return end
	local humanoid = character:FindFirstChild("Humanoid") :: Humanoid
	if not humanoid or humanoid.Health <= 0 then return end

	local body = ms.model.PrimaryPart :: BasePart
	body.Anchored = false

	-- Position mascot above player's head BEFORE welding (WeldConstraint locks current offset)
	ms.model:PivotTo(hrp.CFrame + Vector3.new(0, 7, 0))

	local w    = Instance.new("WeldConstraint")
	w.Part0    = body
	w.Part1    = hrp
	w.Parent   = body

	ms.weld    = w
	ms.carrier = player
	ms.state   = "carried"
	carrierMap[player] = ms.teamIndex

	-- Disable prompt while in the air
	local prompt = body:FindFirstChildOfClass("ProximityPrompt")
	if prompt then prompt.Enabled = false end

	local teamData = GameConfig.TEAMS[ms.teamIndex]
	setMascotLabelStatus(body, "STOLEN!", Color3.fromRGB(255, 60, 60))
	broadcastState(ms)
	announce(player.Name .. " stole the " .. teamData.name .. " " .. teamData.mascotName .. "!")
end

-- ──────────────────────────────────────────────────
-- Public API
-- ──────────────────────────────────────────────────

-- onCapture(capturingTeamIndex, stolenFromTeamIndex) is called when a mascot is captured
function MascotManager.init(baseDatas: { MapBuilder.BaseData }, onCapture: (number, number) -> ())
	local positions = GameConfig.getBasePositions()

	for i, teamData in GameConfig.TEAMS do
		local builder = BUILDERS[i]
		local model   = builder(teamData.brickColor)
		model.Name    = teamData.name .. "_Mascot"
		model.Parent  = game:GetService("Workspace")

		local baseData = baseDatas[i]
		-- Home position: sitting on the pedestal
		local pedestalCF = baseData.pedestalPart.CFrame + Vector3.new(0, baseData.pedestalPart.Size.Y / 2 + 1, 0)
		local homePos    = CFrame.new(pedestalCF.Position)

		local body = model.PrimaryPart :: BasePart
		body.Anchored = true
		model:PivotTo(homePos)

		addMascotLabel(body, teamData)

		-- ProximityPrompt for interaction
		local prompt               = Instance.new("ProximityPrompt")
		prompt.ActionText          = "Steal"
		prompt.ObjectText          = teamData.name .. " " .. teamData.mascotName
		prompt.HoldDuration        = 0.4
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent              = body

		local ms: MascotState = {
			model      = model,
			teamIndex  = i,
			homePos    = homePos,
			state      = "home",
			carrier    = nil,
			weld       = nil,
			dropThread = nil,
		}
		allStates[i] = ms

		-- Wire up interaction
		local capturedI = i
		prompt.Triggered:Connect(function(triggeringPlayer: Player)
			local pState = allStates[capturedI]
			if pState.state ~= "home" and pState.state ~= "dropped" then return end

			local playerTeamIndex = nil
			for j, teamD in GameConfig.TEAMS do
				if triggeringPlayer.Team and triggeringPlayer.Team.Name == teamD.name then
					playerTeamIndex = j
					break
				end
			end
			if not playerTeamIndex then return end

			-- Teammate touching own dropped mascot → return it
			if playerTeamIndex == capturedI and pState.state == "dropped" then
				returnToBase(pState)
				return
			end

			-- Same team can't steal own mascot
			if playerTeamIndex == capturedI then return end

			pickupMascot(pState, triggeringPlayer)
		end)
	end

	-- Heartbeat: check if a carrier has entered their own capture zone
	RunService.Heartbeat:Connect(function()
		for mascotTeamIndex, ms in allStates do
			if ms.state ~= "carried" then continue end

			local carrier = ms.carrier
			if not carrier then continue end
			local char = carrier.Character
			if not char then continue end
			local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart
			if not hrp then continue end

			-- Determine carrier's team index
			local carrierTeamIndex: number? = nil
			for j, teamD in GameConfig.TEAMS do
				if carrier.Team and carrier.Team.Name == teamD.name then
					carrierTeamIndex = j
					break
				end
			end
			if not carrierTeamIndex then continue end
			-- Can't capture your own mascot (it won't be "carried" by your team normally,
			-- but guard against edge cases)
			if carrierTeamIndex == mascotTeamIndex then continue end

			local zone = baseDatas[carrierTeamIndex].captureZonePart
			local rel  = zone.CFrame:PointToObjectSpace(hrp.Position)
			local half = zone.Size / 2
			if math.abs(rel.X) < half.X
				and math.abs(rel.Z) < half.Z
				and rel.Y > -half.Y - 4
				and rel.Y < half.Y + 6
			then
				-- Capture!
				local capturingIndex = carrierTeamIndex
				local stolenFromIndex = mascotTeamIndex
				returnToBase(ms)
				onCapture(capturingIndex, stolenFromIndex)
			end
		end
	end)
end

-- Called when a player's carrier character dies or they leave
function MascotManager.handleCarrierLeft(player: Player)
	local mascotIndex = carrierMap[player]
	if not mascotIndex then return end
	local ms = allStates[mascotIndex]
	if ms then
		dropMascot(ms)
	end
end

-- Force all mascots home (used on game reset)
function MascotManager.resetAll()
	for _, ms in allStates do
		returnToBase(ms)
	end
end

return MascotManager
