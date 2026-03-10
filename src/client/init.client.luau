-- Client HUD: scoreboard, team indicator, announcement banner, game-over screen.
-- All game logic lives on the server; this script only renders state received via RemoteEvents.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")

local Shared       = ReplicatedStorage:WaitForChild("Shared")
local RemoteEvents = require(Shared:WaitForChild("RemoteEvents"))
local GameConfig   = require(Shared:WaitForChild("GameConfig"))

local localPlayer = Players.LocalPlayer
local playerGui   = localPlayer:WaitForChild("PlayerGui")

-- ──────────────────────────────────────────────────
-- Helper constructors
-- ──────────────────────────────────────────────────

local function makeFrame(props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	for k, v in props do (f :: any)[k] = v end
	return f
end

local function makeLabel(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextScaled             = true
	l.Font                   = Enum.Font.GothamBold
	l.TextColor3             = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.4
	l.TextStrokeColor3       = Color3.new(0, 0, 0)
	for k, v in props do (l :: any)[k] = v end
	return l
end

local function addCorner(parent: Instance, radius: number)
	local c            = Instance.new("UICorner")
	c.CornerRadius     = UDim.new(0, radius)
	c.Parent           = parent
end

local function addPadding(parent: Instance, px: number)
	local p          = Instance.new("UIPadding")
	p.PaddingLeft    = UDim.new(0, px)
	p.PaddingRight   = UDim.new(0, px)
	p.PaddingTop     = UDim.new(0, px)
	p.PaddingBottom  = UDim.new(0, px)
	p.Parent         = parent
end

-- ──────────────────────────────────────────────────
-- Build the HUD ScreenGui
-- ──────────────────────────────────────────────────

local screen = Instance.new("ScreenGui")
screen.Name            = "GameHUD"
screen.ResetOnSpawn    = false
screen.IgnoreGuiInset  = true
screen.Parent          = playerGui

-- ── Scoreboard (top-left) ──────────────────────────

local scoreBoard = makeFrame({
	Name                   = "Scoreboard",
	Size                   = UDim2.new(0, 230, 0, 30 + #GameConfig.TEAMS * 32),
	Position               = UDim2.new(0, 10, 0, 10),
	BackgroundColor3       = Color3.fromRGB(10, 10, 10),
	BackgroundTransparency = 0.35,
	BorderSizePixel        = 0,
	Parent                 = screen,
})
addCorner(scoreBoard, 10)
addPadding(scoreBoard, 6)

local scoreTitle = makeLabel({
	Size     = UDim2.new(1, 0, 0, 26),
	Text     = "SCORES  (First to " .. GameConfig.CAPTURES_TO_WIN .. ")",
	Font     = Enum.Font.GothamBold,
	Parent   = scoreBoard,
})

local scoreList = makeFrame({
	Name                   = "List",
	Size                   = UDim2.new(1, 0, 1, -32),
	Position               = UDim2.new(0, 0, 0, 30),
	BackgroundTransparency = 1,
	Parent                 = scoreBoard,
})

local listLayout          = Instance.new("UIListLayout")
listLayout.Padding        = UDim.new(0, 4)
listLayout.Parent         = scoreList

-- One row per team
local scoreLabels: { [number]: TextLabel } = {}

for i, teamData in GameConfig.TEAMS do
	local row = makeFrame({
		Name                   = teamData.name .. "_Row",
		Size                   = UDim2.new(1, 0, 0, 28),
		BackgroundColor3       = teamData.color3,
		BackgroundTransparency = 0.45,
		BorderSizePixel        = 0,
		Parent                 = scoreList,
	})
	addCorner(row, 5)

	local lbl = makeLabel({
		Size                 = UDim2.fromScale(1, 1),
		Text                 = teamData.name .. " " .. teamData.mascotName .. ":  0",
		Font                 = Enum.Font.Gotham,
		TextXAlignment       = Enum.TextXAlignment.Left,
		Parent               = row,
	})
	addPadding(lbl, 6)
	scoreLabels[i] = lbl
end

-- ── Team indicator (top-right) ─────────────────────

local teamFrame = makeFrame({
	Size                   = UDim2.new(0, 200, 0, 46),
	Position               = UDim2.new(1, -210, 0, 10),
	BackgroundColor3       = Color3.fromRGB(10, 10, 10),
	BackgroundTransparency = 0.35,
	BorderSizePixel        = 0,
	Parent                 = screen,
})
addCorner(teamFrame, 10)

local teamLabel = makeLabel({
	Name   = "TeamLabel",
	Size   = UDim2.fromScale(1, 1),
	Text   = "Joining team…",
	Parent = teamFrame,
})

-- ── Announcement banner (center-top, hidden by default) ──

local announceBg = makeFrame({
	Name                   = "AnnounceBg",
	Size                   = UDim2.new(0, 540, 0, 56),
	Position               = UDim2.new(0.5, -270, 0, 70),
	BackgroundColor3       = Color3.fromRGB(0, 0, 0),
	BackgroundTransparency = 0.4,
	BorderSizePixel        = 0,
	Visible                = false,
	ZIndex                 = 5,
	Parent                 = screen,
})
addCorner(announceBg, 10)

local announceLabel = makeLabel({
	Size    = UDim2.fromScale(1, 1),
	Text    = "",
	ZIndex  = 5,
	Parent  = announceBg,
})

local announcementTask: thread? = nil

local function showAnnouncement(msg: string, color: Color3?)
	announceLabel.Text       = msg
	announceLabel.TextColor3 = color or Color3.new(1, 1, 1)
	announceBg.Visible       = true

	if announcementTask then task.cancel(announcementTask) end
	announcementTask = task.delay(4, function()
		announceBg.Visible = false
	end)
end

-- ── Game-over screen (fullscreen overlay, hidden by default) ──

local gameOverBg = makeFrame({
	Size                   = UDim2.new(0, 440, 0, 280),
	Position               = UDim2.new(0.5, -220, 0.5, -140),
	BackgroundColor3       = Color3.fromRGB(10, 10, 10),
	BackgroundTransparency = 0.15,
	BorderSizePixel        = 0,
	Visible                = false,
	ZIndex                 = 10,
	Parent                 = screen,
})
addCorner(gameOverBg, 16)
addPadding(gameOverBg, 14)

local goTitle = makeLabel({
	Size       = UDim2.new(1, 0, 0, 50),
	Text       = "GAME OVER",
	TextColor3 = Color3.fromRGB(255, 215, 0),
	Font       = Enum.Font.GothamBlack,
	ZIndex     = 10,
	Parent     = gameOverBg,
})

local goWinner = makeLabel({
	Size     = UDim2.new(1, 0, 0, 60),
	Position = UDim2.new(0, 0, 0, 55),
	Text     = "",
	ZIndex   = 10,
	Parent   = gameOverBg,
})

local goScoreTitle = makeLabel({
	Size     = UDim2.new(1, 0, 0, 24),
	Position = UDim2.new(0, 0, 0, 122),
	Text     = "Final Scores",
	Font     = Enum.Font.Gotham,
	ZIndex   = 10,
	Parent   = gameOverBg,
})

local goScoreList = makeFrame({
	Size                   = UDim2.new(1, 0, 0, 110),
	Position               = UDim2.new(0, 0, 0, 150),
	BackgroundTransparency = 1,
	ZIndex                 = 10,
	Parent                 = gameOverBg,
})
local goLayout      = Instance.new("UIListLayout")
goLayout.Padding    = UDim.new(0, 3)
goLayout.Parent     = goScoreList

local goScoreLabels: { [number]: TextLabel } = {}
for i, teamData in GameConfig.TEAMS do
	local lbl = makeLabel({
		Size       = UDim2.new(1, 0, 0, 20),
		Text       = teamData.name .. ": 0",
		TextColor3 = teamData.color3,
		Font       = Enum.Font.Gotham,
		ZIndex     = 10,
		Parent     = goScoreList,
	})
	goScoreLabels[i] = lbl
end

local resetNote = makeLabel({
	Size     = UDim2.new(1, 0, 0, 20),
	Position = UDim2.new(0, 0, 1, -24),
	Text     = "New round starting…",
	Font     = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(180, 180, 180),
	ZIndex   = 10,
	Parent   = gameOverBg,
})

-- ──────────────────────────────────────────────────
-- RemoteEvent handlers
-- ──────────────────────────────────────────────────

RemoteEvents.get(RemoteEvents.NAMES.PLAYER_TEAM_ASSIGNED):OnClientEvent:Connect(function(teamName: string, teamColor: Color3)
	teamLabel.Text      = "Team: " .. teamName
	teamLabel.TextColor3 = teamColor
end)

RemoteEvents.get(RemoteEvents.NAMES.UPDATE_SCORES):OnClientEvent:Connect(function(newScores: { [number]: number })
	for i, lbl in scoreLabels do
		local teamData = GameConfig.TEAMS[i]
		local score    = newScores[i] or 0
		lbl.Text       = teamData.name .. " " .. teamData.mascotName .. ":  " .. score
		-- Gold colour when one capture away from winning
		lbl.TextColor3 = (score >= GameConfig.CAPTURES_TO_WIN - 1 and score > 0)
			and Color3.fromRGB(255, 215, 0)
			or  Color3.new(1, 1, 1)
	end
end)

RemoteEvents.get(RemoteEvents.NAMES.ANNOUNCE):OnClientEvent:Connect(function(msg: string, color: Color3?)
	showAnnouncement(msg, color)
end)

RemoteEvents.get(RemoteEvents.NAMES.GAME_OVER):OnClientEvent:Connect(function(
	winnerIndex: number, winnerName: string, finalScores: { [number]: number }
)
	local teamData    = GameConfig.TEAMS[winnerIndex]
	goWinner.Text      = winnerName .. " Win!"
	goWinner.TextColor3 = teamData.color3

	for i, lbl in goScoreLabels do
		lbl.Text = GameConfig.TEAMS[i].name .. ": " .. (finalScores[i] or 0)
	end

	gameOverBg.Visible = true
	-- Auto-hide after the server resets (8s delay matches server reset)
	task.delay(8, function()
		gameOverBg.Visible = false
	end)
end)

print("[Client] Capture the Mascot HUD loaded!")
