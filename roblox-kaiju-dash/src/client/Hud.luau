-- Hud
-- All on-screen UI, built in code: timer, coins, level name, a progress bar showing you, the kaiju
-- and the goal, a danger meter with a red screen edge, pop-up banners, the level-complete screen and
-- the level select menu.

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Hud = {}
Hud.__index = Hud

local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)

local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className) :: any
	for key, value in props do
		inst[key] = value
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function stroke(parent: Instance, thickness: number?, color: Color3?)
	return create("UIStroke", {
		Thickness = thickness or 2.5,
		Color = color or Color3.fromRGB(30, 20, 40),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	}, parent)
end

local function corner(parent: Instance, radius: number?)
	return create("UICorner", { CornerRadius = UDim.new(0, radius or 10) }, parent)
end

local function label(props: { [string]: any }, parent: Instance)
	local l = create("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT,
		TextColor3 = WHITE,
		TextScaled = true,
	}, parent)
	for key, value in props do
		l[key] = value
	end
	stroke(l)
	return l
end

export type WinInfo = {
	time: number,
	best: number?,
	newBest: boolean,
	coins: number,
	deaths: number,
	goalName: string?,
	goalIcon: string?,
	isLast: boolean?,
	unlockedNext: boolean?,
}

export type WinButton = { text: string, color: Color3?, callback: () -> () }

export type LevelEntry = {
	name: string,
	emoji: string,
	unlocked: boolean,
	best: number?,
	current: boolean,
}

local function button(props: { [string]: any }, parent: Instance): TextButton
	local b = create("TextButton", {
		BackgroundColor3 = Color3.fromRGB(90, 200, 100),
		Font = FONT,
		TextColor3 = WHITE,
		TextScaled = true,
		AutoButtonColor = true,
	}, parent)
	for key, value in props do
		b[key] = value
	end
	corner(b, 12)
	stroke(b, 3)
	create("UIPadding", {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, b)
	return b
end

function Hud.formatTime(seconds: number): string
	local minutes = math.floor(seconds / 60)
	return string.format("%d:%05.2f", minutes, seconds - minutes * 60)
end

function Hud.new(player: Player)
	local self = setmetatable({}, Hud)
	local playerGui = player:WaitForChild("PlayerGui")

	local old = playerGui:FindFirstChild("KaijuDashHud")
	if old then
		old:Destroy()
	end

	local gui = create("ScreenGui", {
		Name = "KaijuDashHud",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)
	self.gui = gui

	-- Red danger edge (drawn first so everything else sits on top). A UIStroke is drawn outside its
	-- frame, so the frame is inset by the stroke thickness to keep the glow on screen.
	local vignette = create("Frame", {
		Name = "Danger",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(50, 50),
		Size = UDim2.new(1, -100, 1, -100),
	}, gui)
	self.vignetteStroke = create("UIStroke", {
		Color = Color3.fromRGB(255, 30, 30),
		Thickness = 50,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, vignette)

	-- Full screen flash (hits, catches)
	self.flashFrame = create("Frame", {
		Name = "Flash",
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, gui)

	-- Top centre: timer + progress bar
	local top = create("Frame", {
		Name = "Top",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 46),
		Size = UDim2.new(0.5, 0, 0, 80),
	}, gui)
	create("UISizeConstraint", { MaxSize = Vector2.new(620, 80), MinSize = Vector2.new(260, 0) }, top)
	self.timerLabel = label({
		Name = "Timer",
		Size = UDim2.new(1, 0, 0, 34),
		Text = "0:00.00",
	}, top)

	local bar = create("Frame", {
		Name = "Progress",
		BackgroundColor3 = Color3.fromRGB(30, 30, 45),
		BackgroundTransparency = 0.25,
		Position = UDim2.new(0, 0, 0, 46),
		Size = UDim2.new(1, -30, 0, 14),
	}, top)
	corner(bar, 7)
	stroke(bar, 2)
	self.progressFill = create("Frame", {
		BackgroundColor3 = Color3.fromRGB(110, 220, 120),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
	}, bar)
	corner(self.progressFill, 7)
	self.kaijuFill = create("Frame", {
		BackgroundColor3 = Color3.fromRGB(230, 60, 50),
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 2,
	}, bar)
	corner(self.kaijuFill, 7)
	self.playerMarker = label({
		Text = "🏃",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(26, 26),
		Position = UDim2.fromScale(0, 0.2),
		ZIndex = 3,
	}, bar)
	self.kaijuMarker = label({
		Text = "🦖",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(28, 28),
		Position = UDim2.fromScale(0, 0.2),
		ZIndex = 3,
	}, bar)
	self.goalMarker = label({
		Text = "🏠",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 4, 0.5, 0),
		Size = UDim2.fromOffset(26, 26),
	}, bar)

	-- Top left: coins
	local coinBox = create("Frame", {
		Name = "Coins",
		BackgroundColor3 = Color3.fromRGB(30, 30, 45),
		BackgroundTransparency = 0.35,
		Position = UDim2.new(0, 16, 0, 56),
		Size = UDim2.fromOffset(120, 40),
	}, gui)
	corner(coinBox, 12)
	self.coinLabel = label({
		Text = "🪙 0",
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.fromOffset(8, 4),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 220, 80),
	}, coinBox)

	-- Top left, under the coins: which level is this?
	self.levelLabel = label({
		Name = "LevelName",
		Position = UDim2.new(0, 16, 0, 102),
		Size = UDim2.fromOffset(300, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}, gui)

	-- Bottom centre: how close is the kaiju?
	self.dangerLabel = label({
		Name = "DangerText",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(360, 36),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 230, 230),
	}, gui)

	-- Bottom left: controls help
	local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	self.helpLabel = label({
		Name = "Help",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(340, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTransparency = 0.15,
		Text = isTouch and "Stick: run   •   Button: jump"
			or "A / D or ← / →: run   •   Space: jump (hold = higher)   •   L: levels",
	}, gui)

	-- Top right: power-up and announcements
	self.boostLabel = label({
		Name = "Boost",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 56),
		Size = UDim2.fromOffset(220, 30),
		Text = "",
		TextColor3 = Color3.fromRGB(120, 230, 255),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, gui)
	-- Bottom right: music on/off
	self.musicButton = create("TextButton", {
		Name = "MusicToggle",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(150, 36),
		BackgroundColor3 = Color3.fromRGB(30, 30, 45),
		BackgroundTransparency = 0.35,
		Font = FONT,
		Text = "🎵 Music: ON",
		TextColor3 = WHITE,
		TextScaled = true,
	}, gui)
	corner(self.musicButton, 10)
	create("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
	}, self.musicButton)
	self.onMusicToggle = nil :: (() -> ())?
	self.musicButton.Activated:Connect(function()
		if self.onMusicToggle then
			self.onMusicToggle()
		end
	end)

	-- Bottom right, above music: level select
	self.levelsButton = create("TextButton", {
		Name = "LevelsButton",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -60),
		Size = UDim2.fromOffset(150, 36),
		BackgroundColor3 = Color3.fromRGB(30, 30, 45),
		BackgroundTransparency = 0.35,
		Font = FONT,
		Text = "🗺️ Levels",
		TextColor3 = WHITE,
		TextScaled = true,
	}, gui)
	corner(self.levelsButton, 10)
	create("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
	}, self.levelsButton)
	self.onLevelsButton = nil :: (() -> ())?
	self.levelsButton.Activated:Connect(function()
		if self.onLevelsButton then
			self.onLevelsButton()
		end
	end)

	self.announceLabel = label({
		Name = "Announce",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 92),
		Size = UDim2.fromOffset(360, 24),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1,
	}, gui)

	-- Centre banner
	self.banner = label({
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromScale(0.7, 0.13),
		Text = "",
		TextTransparency = 1,
	}, gui)
	self.bannerStroke = self.banner:FindFirstChildOfClass("UIStroke")
	self.bannerStroke.Thickness = 4
	self.bannerStroke.Transparency = 1
	self.bannerScale = create("UIScale", { Scale = 1 }, self.banner)
	self.subBanner = label({
		Name = "SubBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(0.6, 0.05),
		Text = "",
		TextTransparency = 1,
	}, gui)
	self.subStroke = self.subBanner:FindFirstChildOfClass("UIStroke")
	self.subStroke.Transparency = 1
	self.bannerToken = 0

	-- Level complete screen
	local win = create("Frame", {
		Name = "WinScreen",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(460, 370),
		BackgroundColor3 = Color3.fromRGB(40, 36, 70),
		BackgroundTransparency = 0.1,
		Visible = false,
		ZIndex = 5,
	}, gui)
	corner(win, 20)
	stroke(win, 4, Color3.fromRGB(255, 210, 80))
	create("UIScale", { Name = "Scale", Scale = 1 }, win)
	self.winTitle = label({
		Text = "🏠 YOU MADE IT HOME! 🏠",
		Position = UDim2.fromOffset(20, 18),
		Size = UDim2.new(1, -40, 0, 44),
		TextColor3 = Color3.fromRGB(255, 220, 90),
	}, win)
	self.winTime = label({
		Text = "",
		Position = UDim2.fromOffset(20, 72),
		Size = UDim2.new(1, -40, 0, 38),
	}, win)
	self.winBest = label({
		Text = "",
		Position = UDim2.fromOffset(20, 114),
		Size = UDim2.new(1, -40, 0, 26),
		TextColor3 = Color3.fromRGB(150, 230, 255),
	}, win)
	self.winStats = label({
		Text = "",
		Position = UDim2.fromOffset(20, 146),
		Size = UDim2.new(1, -40, 0, 24),
		TextColor3 = Color3.fromRGB(230, 230, 230),
	}, win)
	self.winNote = label({
		Text = "",
		Position = UDim2.fromOffset(20, 176),
		Size = UDim2.new(1, -40, 0, 24),
		TextColor3 = Color3.fromRGB(140, 255, 150),
	}, win)
	self.winPrimary = button({
		Name = "Primary",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -84),
		Size = UDim2.fromOffset(280, 62),
		Text = "NEXT LEVEL ▶",
	}, win)
	self.winSecondary = {
		button({
			Name = "Secondary1",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(0.5, -8, 1, -20),
			Size = UDim2.fromOffset(170, 48),
			BackgroundColor3 = Color3.fromRGB(80, 120, 210),
		}, win),
		button({
			Name = "Secondary2",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0.5, 8, 1, -20),
			Size = UDim2.fromOffset(170, 48),
			BackgroundColor3 = Color3.fromRGB(80, 120, 210),
		}, win),
	}
	self.winFrame = win
	self.winCallbacks = {} :: { [TextButton]: () -> () }
	for _, b in { self.winPrimary, self.winSecondary[1], self.winSecondary[2] } do
		b.Activated:Connect(function()
			local callback = self.winCallbacks[b]
			if callback then
				table.clear(self.winCallbacks) -- one press only
				callback()
			end
		end)
	end

	-- Level select menu
	local menu = create("Frame", {
		Name = "LevelSelect",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromOffset(480, 420),
		BackgroundColor3 = Color3.fromRGB(32, 30, 58),
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 10,
	}, gui)
	corner(menu, 20)
	stroke(menu, 4, Color3.fromRGB(120, 200, 255))
	create("UIScale", { Name = "Scale", Scale = 1 }, menu)
	label({
		Text = "🗺️ CHOOSE A LEVEL",
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.new(1, -90, 0, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(150, 220, 255),
	}, menu)
	local close = button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(44, 40),
		BackgroundColor3 = Color3.fromRGB(200, 70, 70),
		Text = "✕",
	}, menu)
	self.onLevelSelectClosed = nil :: (() -> ())?
	close.Activated:Connect(function()
		self:hideLevelSelect()
		if self.onLevelSelectClosed then
			self.onLevelSelectClosed()
		end
	end)
	self.levelList = create("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 66),
		Size = UDim2.new(1, -40, 1, -86),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
	}, menu)
	create("UIListLayout", {
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, self.levelList)
	self.levelMenu = menu

	return self
end

function Hud:setTimer(seconds: number)
	self.timerLabel.Text = Hud.formatTime(math.max(0, seconds))
end

function Hud:setCoins(count: number)
	self.coinLabel.Text = "🪙 " .. tostring(count)
end

-- Fractions of the way from start (0) to home (1).
function Hud:setProgress(playerFrac: number, kaijuFrac: number)
	playerFrac = math.clamp(playerFrac, 0, 1)
	kaijuFrac = math.clamp(kaijuFrac, 0, 1)
	self.progressFill.Size = UDim2.fromScale(playerFrac, 1)
	self.kaijuFill.Size = UDim2.fromScale(kaijuFrac, 1)
	self.playerMarker.Position = UDim2.fromScale(playerFrac, 0.2)
	self.kaijuMarker.Position = UDim2.fromScale(kaijuFrac, 0.2)
end

-- gap = studs between the kaiju's jaws and the player (nil hides the meter).
function Hud:setDanger(gap: number?, dangerGap: number)
	if not gap then
		self.dangerLabel.Text = ""
		self.vignetteStroke.Transparency = 1
		return
	end
	local studs = math.max(0, math.floor(gap))
	local danger = math.clamp(1 - (gap - 4) / (dangerGap * 1.6), 0, 1)
	if gap < dangerGap then
		self.dangerLabel.Text = string.format("⚠️ KAIJU IS %d STUDS BEHIND YOU! ⚠️", studs)
		self.dangerLabel.TextColor3 = Color3.fromRGB(255, 110, 110)
	else
		self.dangerLabel.Text = string.format("🦖 Kaiju: %d studs behind", studs)
		self.dangerLabel.TextColor3 = Color3.fromRGB(255, 235, 235)
	end
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * (6 + danger * 10))
	self.vignetteStroke.Transparency = 1 - danger * (0.55 + 0.3 * pulse)
end

function Hud:banner(text: string, color: Color3?, duration: number?, sub: string?)
	self.bannerToken += 1
	local token = self.bannerToken
	self.banner.Text = text
	self.banner.TextColor3 = color or WHITE
	self.banner.TextTransparency = 0
	self.bannerStroke.Transparency = 0
	self.subBanner.Text = sub or ""
	self.subBanner.TextTransparency = sub and 0 or 1
	self.subStroke.Transparency = sub and 0 or 1
	self.bannerScale.Scale = 1.6
	TweenService
		:Create(self.bannerScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()

	task.delay(duration or 1.6, function()
		if self.bannerToken ~= token then
			return
		end
		local info = TweenInfo.new(0.4)
		TweenService:Create(self.banner, info, { TextTransparency = 1 }):Play()
		TweenService:Create(self.bannerStroke, info, { Transparency = 1 }):Play()
		TweenService:Create(self.subBanner, info, { TextTransparency = 1 }):Play()
		TweenService:Create(self.subStroke, info, { Transparency = 1 }):Play()
	end)
end

-- Shows 3, 2, 1, RUN! over `seconds`.
-- onTick(i) is called as each number appears (used for the countdown beeps).
-- firstSub = text under the first number (defaults to "Get a head start!").
function Hud:countdown(seconds: number, onTick: ((number) -> ())?, firstSub: string?)
	self.countdownToken = (self.countdownToken or 0) + 1
	local token = self.countdownToken
	local steps = math.max(1, math.floor(seconds))
	local step = seconds / steps
	for i = steps, 1, -1 do
		task.delay((steps - i) * step, function()
			if self.countdownToken ~= token then
				return -- a newer countdown replaced this one
			end
			if onTick then
				onTick(i)
			end
			self:banner(
				tostring(i),
				Color3.fromRGB(255, 230, 120),
				step * 0.8,
				i == steps and (firstSub or "Get a head start!") or nil
			)
		end)
	end
end

function Hud:flash(color: Color3, strength: number?)
	self.flashFrame.BackgroundColor3 = color
	self.flashFrame.BackgroundTransparency = 1 - (strength or 0.5)
	TweenService:Create(self.flashFrame, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
end

function Hud:setLevel(index: number, name: string, emoji: string, goalIcon: string)
	self.levelLabel.Text = string.format("%s Level %d: %s", emoji, index, name)
	self.goalMarker.Text = goalIcon
end

function Hud:setMusicButton(on: boolean)
	self.musicButton.Text = on and "🎵 Music: ON" or "🔇 Music: OFF"
end

function Hud:setBoost(text: string)
	self.boostLabel.Text = text
end

function Hud:announce(text: string)
	self.announceLabel.Text = text
	self.announceLabel.TextTransparency = 0
	TweenService:Create(
		self.announceLabel,
		TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 4),
		{ TextTransparency = 1 }
	):Play()
end

-- primary = the big button; secondary = up to two small buttons underneath.
function Hud:showWin(info: WinInfo, primary: WinButton, secondary: { WinButton })
	local icon = info.goalIcon or "🏠"
	if info.goalName then
		self.winTitle.Text = string.format("%s YOU REACHED %s! %s", icon, info.goalName:upper(), icon)
	else
		self.winTitle.Text = "🏠 YOU MADE IT HOME! 🏠"
	end
	self.winTime.Text = "Time: " .. Hud.formatTime(info.time)
	if info.newBest then
		self.winBest.Text = "⭐ NEW BEST TIME! ⭐"
	else
		self.winBest.Text = "Best: " .. (info.best and Hud.formatTime(info.best) or "--")
	end
	self.winStats.Text = string.format("🪙 %d coins   •   💀 %d tries", info.coins, info.deaths)
	if info.isLast then
		self.winNote.Text = "🏆 You escaped the kaiju in every world! 🏆"
	elseif info.unlockedNext then
		self.winNote.Text = "🔓 Next level unlocked!"
	else
		self.winNote.Text = ""
	end

	table.clear(self.winCallbacks)
	self.winPrimary.Text = primary.text
	self.winPrimary.BackgroundColor3 = primary.color or Color3.fromRGB(90, 200, 100)
	self.winCallbacks[self.winPrimary] = primary.callback
	for i, b in self.winSecondary do
		local entry = secondary[i]
		b.Visible = entry ~= nil
		if entry then
			b.Text = entry.text
			b.BackgroundColor3 = entry.color or Color3.fromRGB(80, 120, 210)
			self.winCallbacks[b] = entry.callback
		end
	end

	self.winFrame.Visible = true
	local scale = self.winFrame:FindFirstChild("Scale") :: UIScale
	scale.Scale = 0.3
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
end

function Hud:hideWin()
	self.winFrame.Visible = false
	table.clear(self.winCallbacks)
end

function Hud:isLevelSelectOpen(): boolean
	return self.levelMenu.Visible
end

-- Shows the level menu. onPick(index) is called when an unlocked level is clicked.
function Hud:showLevelSelect(entries: { LevelEntry }, onPick: (number) -> ())
	for _, child in self.levelList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for index, entry in entries do
		local text
		if entry.unlocked then
			text = string.format(
				"%s  %d. %s%s\nBest: %s",
				entry.emoji,
				index,
				entry.name,
				entry.current and "  (playing)" or "",
				entry.best and Hud.formatTime(entry.best) or "--"
			)
		else
			text = string.format("🔒  %d. %s\nBeat level %d to unlock", index, entry.name, index - 1)
		end
		local card = button({
			Name = "Level" .. index,
			LayoutOrder = index,
			Size = UDim2.new(1, -10, 0, 72),
			Text = text,
			TextXAlignment = Enum.TextXAlignment.Left,
			BackgroundColor3 = if not entry.unlocked
				then Color3.fromRGB(70, 70, 80)
				elseif entry.current then Color3.fromRGB(70, 160, 220)
				else Color3.fromRGB(90, 190, 110),
			AutoButtonColor = entry.unlocked,
		}, self.levelList)
		if entry.unlocked then
			card.Activated:Connect(function()
				self:hideLevelSelect()
				onPick(index)
			end)
		end
	end
	self.levelMenu.Visible = true
	local scale = self.levelMenu:FindFirstChild("Scale") :: UIScale
	scale.Scale = 0.5
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
end

function Hud:hideLevelSelect()
	self.levelMenu.Visible = false
end

return Hud
