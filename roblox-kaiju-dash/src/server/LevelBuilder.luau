-- LevelBuilder
-- Builds every level out of plain Parts, so the game needs no hand-made map.
--
-- Each course runs along +X. Players run on the Z = 0 "lane"; scenery sits behind it (negative Z)
-- and the camera looks at it from +Z. Level N is built starting at x = (N - 1) * Levels.SPACING,
-- and its colors and materials come from its theme in ReplicatedStorage/KaijuDash/Levels.
--
-- Interactive pieces are marked with CollectionService tags and attributes. The client script
-- (KaijuDashClient/Obstacles) finds them by tag and brings them to life for each player.
--
-- All coordinates passed to the Builder methods are LOCAL to the level (0 = level start,
-- 905 = the goal), so layouts can be written without caring where the level ends up.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Levels = require(ReplicatedStorage:WaitForChild("KaijuDash"):WaitForChild("Levels"))

local LevelBuilder = {}

local LANE_DEPTH = 10 -- how deep (along Z) the walkable lane is
local LEVEL_MIN_X = -200
local LEVEL_MAX_X = 1100
local GOAL_X = Levels.GOAL_OFFSET

local C = {
	Mystery = Color3.fromRGB(255, 198, 44),
	Coin = Color3.fromRGB(255, 208, 48),
	Metal = Color3.fromRGB(90, 92, 100),
	White = Color3.fromRGB(250, 250, 250),
	Black = Color3.fromRGB(20, 20, 24),
	HouseWall = Color3.fromRGB(250, 232, 196),
	Roof = Color3.fromRGB(196, 64, 52),
	Door = Color3.fromRGB(120, 72, 40),
	Window = Color3.fromRGB(255, 236, 150),
	Wood = Color3.fromRGB(150, 100, 60),
	Brick = Color3.fromRGB(184, 92, 52),
	Leaves = Color3.fromRGB(62, 150, 64),
	Cloud = Color3.fromRGB(255, 255, 255),
	Line = Color3.fromRGB(240, 210, 70),
}

--------------------------------------------------------------------------------
-- Generic helpers (absolute coordinates)
--------------------------------------------------------------------------------

local function newPart(parent: Instance, props: { [string]: any }, className: string?): BasePart
	local p = Instance.new(className or "Part") :: any
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		p[key] = value
	end
	p.Parent = parent
	return p
end

local function addLabel(part: BasePart, text: string, textColor: Color3, strokeColor: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- the +Z face, which the camera sees
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = textColor
	label.TextStrokeColor3 = strokeColor or Color3.new(0, 0, 0)
	label.TextStrokeTransparency = strokeColor and 0 or 1
	label.Parent = gui
	return gui
end

local function addSphereMesh(part: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
end

local function tag(inst: Instance, tagName: string, attributes: { [string]: any }?)
	CollectionService:AddTag(inst, tagName)
	if attributes then
		for key, value in attributes do
			inst:SetAttribute(key, value)
		end
	end
end

--------------------------------------------------------------------------------
-- Builder: one per level. Methods take LOCAL x (0 = level start).
--------------------------------------------------------------------------------

local Builder = {}
Builder.__index = Builder

function Builder.new(root: Folder, index: number, def: any, counters: { coins: number })
	local self = setmetatable({}, Builder)
	self.index = index
	self.def = def
	self.t = def.palette
	self.ox = Levels.origin(index)
	self.counters = counters
	self.rng = Random.new(20261217 + index * 101)
	self.root = root
	self.folders = {}
	for _, name in { "Ground", "Blocks", "Coins", "Hazards", "Movers", "Enemies", "Checkpoints", "Scenery", "Home" } do
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = root
		self.folders[name] = f
	end
	self.checkpoints = {} :: { SpawnLocation }
	return self
end

function Builder:P(x: number, y: number, z: number?): Vector3
	return Vector3.new(x + self.ox, y, z or 0)
end

-- A box spanning local x0..x1 and y0..y1, centred on the lane (or on zCenter) with the given depth.
function Builder:box(
	folder: string,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	color: Color3,
	material: Enum.Material?,
	depth: number?,
	zCenter: number?
): BasePart
	return newPart(self.folders[folder], {
		Name = name,
		Size = Vector3.new(x1 - x0, y1 - y0, depth or LANE_DEPTH),
		Position = self:P((x0 + x1) / 2, (y0 + y1) / 2, zCenter or 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- A decorative ellipsoid (no collision). pos is local.
function Builder:ball(
	folder: string,
	name: string,
	size: Vector3,
	pos: Vector3,
	color: Color3,
	material: Enum.Material?
): BasePart
	local p = newPart(self.folders[folder], {
		Name = name,
		Size = size,
		CFrame = CFrame.new(self:P(pos.X, pos.Y, pos.Z)),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CastShadow = folder ~= "Scenery",
	})
	addSphereMesh(p)
	return p
end

-- A triangle seen from the camera, made of two wedges back to back (tip in the middle, at y1).
function Builder:triangle(
	folder: string,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	depth: number,
	zCenter: number,
	color: Color3,
	material: Enum.Material?
): (BasePart, BasePart)
	local halfW = (x1 - x0) / 2
	local h = y1 - y0
	local yMid = y0 + h / 2
	local peakX = x0 + halfW
	-- A WedgePart's tall face is its +Z side. Turning it -90/+90 degrees about Y points that
	-- tall face at the peak, so the slope runs down toward the outside on both halves.
	local left = newPart(self.folders[folder], {
		Name = name,
		Size = Vector3.new(depth, h, halfW),
		CFrame = CFrame.new(self:P(peakX - halfW / 2, yMid, zCenter)) * CFrame.Angles(0, math.rad(90), 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}, "WedgePart")
	local right = newPart(self.folders[folder], {
		Name = name,
		Size = Vector3.new(depth, h, halfW),
		CFrame = CFrame.new(self:P(peakX + halfW / 2, yMid, zCenter)) * CFrame.Angles(0, math.rad(-90), 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}, "WedgePart")
	return left, right
end

--------------------------------------------------------------------------------
-- Course pieces
--------------------------------------------------------------------------------

-- Walkable ground from x0 to x1, top surface at height `top` (normally 0).
function Builder:ground(x0: number, x1: number, top: number?)
	local t = top or 0
	self:box("Ground", "Top", x0, x1, t - 1.5, t, self.t.grass, self.t.grassMat)
	self:box("Ground", "Body", x0, x1, -40, t - 1.5, self.t.dirt, self.t.dirtMat)
end

function Builder:brick(x: number, y: number)
	return newPart(self.folders.Blocks, {
		Name = "Brick",
		Size = Vector3.new(4, 4, 4),
		Position = self:P(x, y),
		Color = self.t.brick,
		Material = self.t.brickMat,
	})
end

-- A "!" block. Bonk it from below for a reward ("Coin" or "Speed").
function Builder:mystery(x: number, y: number, reward: string)
	local p = newPart(self.folders.Blocks, {
		Name = "MysteryBlock",
		Size = Vector3.new(4, 4, 4),
		Position = self:P(x, y),
		Color = C.Mystery,
	})
	addLabel(p, "!", C.White, Color3.fromRGB(160, 90, 0))
	tag(p, "MysteryBlock", { Reward = reward })
	return p
end

function Builder:coin(x: number, y: number)
	self.counters.coins += 1
	local id = self.counters.coins
	local p = newPart(self.folders.Coins, {
		Name = "Coin" .. id,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 2.2, 2.2),
		CFrame = CFrame.new(self:P(x, y)) * CFrame.Angles(0, math.rad(90), 0),
		Color = C.Coin,
		Material = Enum.Material.Metal,
		Reflectance = 0.15,
		CanCollide = false,
		CanTouch = false,
		CastShadow = false,
	})
	tag(p, "Coin", { CoinId = id })
	return p
end

function Builder:coinRow(x0: number, x1: number, y: number, step: number?)
	for x = x0, x1, step or 3 do
		self:coin(x, y)
	end
end

-- An arc of coins (good for showing the path of a jump).
function Builder:coinArc(x0: number, x1: number, y: number, height: number, count: number)
	for i = 0, count - 1 do
		local a = i / (count - 1)
		self:coin(x0 + (x1 - x0) * a, y + math.sin(a * math.pi) * height)
	end
end

-- A chunky column to hop over (stone pillar, tree stump, basalt column or ice pillar).
function Builder:pillar(x: number, height: number, width: number?)
	local w = width or 5
	self:box("Blocks", "Pillar", x - w / 2, x + w / 2, 0, height - 1, self.t.stone, self.t.stoneMat, 7)
	self:box(
		"Blocks",
		"PillarCap",
		x - w / 2 - 0.5,
		x + w / 2 + 0.5,
		height - 1,
		height,
		self.t.stoneDark,
		self.t.stoneDarkMat,
		8
	)
end

-- Staircase of `steps` steps starting at x0. dir = 1 goes up to the right, -1 goes down.
function Builder:stairs(x0: number, steps: number, dir: number, stepW: number, stepH: number)
	for i = 0, steps - 1 do
		local h = dir == 1 and (i + 1) * stepH or (steps - i) * stepH
		self:box("Blocks", "Step", x0 + i * stepW, x0 + (i + 1) * stepW, 0, h, self.t.brick, self.t.brickMat)
	end
end

-- A solid wall too tall to jump (use a spring).
function Builder:wall(x0: number, x1: number, height: number)
	self:box("Blocks", "TallWall", x0, x1, 0, height, self.t.stone, self.t.stoneMat, 8)
	self:box("Blocks", "TallWallCap", x0 - 0.5, x1 + 0.5, height, height + 1, self.t.stoneDark, self.t.stoneDarkMat, 9)
end

function Builder:spring(x: number, groundY: number?)
	local y = groundY or 0
	self:box("Movers", "SpringBase", x - 2.2, x + 2.2, y, y + 0.6, C.Metal, Enum.Material.DiamondPlate, 4.4)
	newPart(self.folders.Movers, {
		Name = "SpringCoil",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 2, 2),
		CFrame = CFrame.new(self:P(x, y + 1.2)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(200, 200, 210),
		Material = Enum.Material.Metal,
		CanCollide = false,
	})
	local pad = self:box(
		"Movers",
		"SpringPad",
		x - 2,
		x + 2,
		y + 1.8,
		y + 2.4,
		self.t.springPad,
		Enum.Material.SmoothPlastic,
		4
	)
	tag(pad, "Spring")
	return pad
end

-- A row of spikes on the ground between x0 and x1. Touching them sends you back to the checkpoint.
function Builder:spikes(x0: number, x1: number, y: number?)
	local base = y or 0
	local count = math.max(1, math.floor((x1 - x0) / 2))
	local w = (x1 - x0) / count
	for i = 0, count - 1 do
		local a, b = self:triangle(
			"Hazards",
			"Spike",
			x0 + i * w,
			x0 + (i + 1) * w,
			base,
			base + 2.2,
			4,
			0,
			self.t.spike,
			self.t.spikeMat
		)
		a.CanCollide = false
		b.CanCollide = false
	end
	local hitbox = self:box("Hazards", "SpikeHitbox", x0 + 0.4, x1 - 0.4, base, base + 1.4, C.Metal, nil, 4)
	hitbox.Transparency = 1
	hitbox.CanCollide = false
	tag(hitbox, "Hazard", { DeathMessage = self.t.spikeMessage })
end

function Builder:movingPlatform(
	x: number,
	y: number,
	width: number,
	axis: string,
	distance: number,
	period: number,
	phase: number?
)
	local p = newPart(self.folders.Movers, {
		Name = "MovingPlatform",
		Size = Vector3.new(width, 1.5, 8),
		Position = self:P(x, y - 0.75),
		Color = self.t.platform,
		Material = self.t.platformMat,
	})
	addLabel(p, axis == "X" and "<   >" or "^", Color3.fromRGB(255, 230, 90))
	tag(p, "MovingPlatform", {
		Origin = p.Position,
		Axis = axis,
		Distance = distance,
		Period = period,
		Phase = phase or 0,
	})
	return p
end

-- Crumbles and falls a moment after you land on it.
function Builder:fallingPlatform(x: number, y: number, width: number)
	local p = newPart(self.folders.Movers, {
		Name = "FallingPlatform",
		Size = Vector3.new(width, 1.6, 8),
		Position = self:P(x, y - 0.8),
		Color = self.t.crumbly,
		Material = self.t.crumblyMat,
		Transparency = self.t.crumblyTransparency,
	})
	tag(p, "FallingPlatform")
	return p
end

-- A block with a spinning arm of fireballs (or thorns, or ice) around it.
function Builder:fireBar(x: number, y: number, balls: number, speed: number, startAngle: number)
	local p = newPart(self.folders.Hazards, {
		Name = "FireBarBlock",
		Size = Vector3.new(4, 4, 4),
		Position = self:P(x, y),
		Color = self.t.barBlock,
		Material = self.t.barBlockMat,
	})
	tag(p, "FireBar", {
		Balls = balls,
		Speed = speed,
		StartAngle = startAngle,
		Color1 = self.t.bar1,
		Color2 = self.t.bar2,
		DeathMessage = self.t.barMessage,
	})
	return p
end

-- A grumpy critter that scuttles between minX and maxX. Stomp it from above!
function Builder:crab(minX: number, maxX: number, groundY: number?, speed: number?)
	local y = (groundY or 0) + 1.3
	local model = Instance.new("Model")
	model.Name = self.t.enemyName
	local color = self.t.enemy
	local legColor = color:Lerp(Color3.new(0, 0, 0), 0.25)

	local function piece(name: string, size: Vector3, offset: Vector3, pieceColor: Color3, round: boolean?)
		local p = newPart(model, {
			Name = name,
			Size = size,
			Position = self:P(minX, y) + offset,
			Color = pieceColor,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		})
		if round then
			addSphereMesh(p)
		end
		return p
	end

	local body = piece("Body", Vector3.new(4.2, 2.4, 3), Vector3.zero, color, true)
	piece("ClawL", Vector3.new(1.6, 1.3, 1.2), Vector3.new(-2.5, 0.5, 0.6), color, true)
	piece("ClawR", Vector3.new(1.6, 1.3, 1.2), Vector3.new(2.5, 0.5, 0.6), color, true)
	piece("StalkL", Vector3.new(0.25, 1, 0.25), Vector3.new(-0.8, 1.4, 0.6), color)
	piece("StalkR", Vector3.new(0.25, 1, 0.25), Vector3.new(0.8, 1.4, 0.6), color)
	piece("EyeL", Vector3.new(0.9, 0.9, 0.9), Vector3.new(-0.8, 2.1, 0.6), C.White, true)
	piece("EyeR", Vector3.new(0.9, 0.9, 0.9), Vector3.new(0.8, 2.1, 0.6), C.White, true)
	piece("PupilL", Vector3.new(0.45, 0.45, 0.45), Vector3.new(-0.8, 2.1, 1.0), C.Black, true)
	piece("PupilR", Vector3.new(0.45, 0.45, 0.45), Vector3.new(0.8, 2.1, 1.0), C.Black, true)
	for i, lx in { -1.5, -0.6, 0.6, 1.5 } do
		piece("Leg" .. i, Vector3.new(0.3, 1, 0.3), Vector3.new(lx, -1.1, 0.4), legColor)
	end

	model.PrimaryPart = body
	model.Parent = self.folders.Enemies
	tag(model, "Crab", {
		MinX = minX + self.ox,
		MaxX = maxX + self.ox,
		Speed = speed or 7,
		BaseY = y,
		HalfWidth = 2.1,
		HalfHeight = 1.2,
		DeathMessage = self.t.enemyMessage,
	})
	return model
end

-- A vent that erupts in a column of lava every few seconds (Volcano).
-- period = seconds per cycle, active = seconds it erupts for, phase = offset in seconds.
function Builder:geyser(x: number, period: number, active: number, phase: number, height: number?)
	local vent =
		self:box("Hazards", "GeyserVent", x - 2, x + 2, -0.2, 0.35, Color3.fromRGB(40, 34, 34), Enum.Material.Basalt, 4)
	newPart(self.folders.Hazards, {
		Name = "GeyserGlow",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 2.6, 2.6),
		CFrame = CFrame.new(self:P(x, 0.4)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 110, 30),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CanQuery = false,
	})
	tag(vent, "Geyser", {
		Period = period,
		Active = active,
		Phase = phase,
		Height = height or 16,
		DeathMessage = "A lava geyser got you!",
	})
	return vent
end

-- An icy ledge over the lane, with posts behind the lane (Snow). Hang icicles under it.
function Builder:overhang(x0: number, x1: number, bottom: number)
	self:box("Blocks", "Ledge", x0, x1, bottom, bottom + 2, self.t.stone, self.t.stoneMat, 9)
	self:box(
		"Blocks",
		"LedgeSnow",
		x0 - 0.3,
		x1 + 0.3,
		bottom + 2,
		bottom + 2.8,
		self.t.stoneDark,
		self.t.stoneDarkMat,
		9.4
	)
	for _, px in { x0 + 1, x1 - 1 } do
		self:box("Scenery", "LedgePost", px - 1, px + 1, 0, bottom, self.t.brick, self.t.brickMat, 1.5, -5.6).CanCollide =
			false
	end
end

-- An icicle hanging from a ledge. It shakes and drops when you run underneath (Snow).
function Builder:icicle(x: number, ledgeBottom: number)
	local p = newPart(self.folders.Hazards, {
		Name = "Icicle",
		Size = Vector3.new(1.4, 4.4, 1.4),
		Position = self:P(x, ledgeBottom - 2),
		Color = Color3.fromRGB(190, 230, 255),
		Material = Enum.Material.Ice,
		Transparency = 0.1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	addSphereMesh(p)
	tag(p, "Icicle", { DeathMessage = "An icicle fell on you!" })
	return p
end

function Builder:sign(x: number, text: string, y: number?, width: number?)
	local w = width or 14
	local top = y or 9
	self:box("Scenery", "SignPost", x - 0.4, x + 0.4, 0, top - 3, self.t.wood, Enum.Material.Wood, 0.8, -4.2)
	local board = self:box(
		"Scenery",
		"SignBoard",
		x - w / 2,
		x + w / 2,
		top - 4,
		top,
		self.t.wood,
		Enum.Material.WoodPlanks,
		0.6,
		-3.8
	)
	board.CanCollide = false
	addLabel(board, text, C.White, Color3.fromRGB(60, 30, 10))
end

-- A checkpoint flag. Reaching it moves your respawn point here. The first one is the level start.
function Builder:checkpoint(x: number)
	local index = #self.checkpoints + 1
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Checkpoint" .. index
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 0.4, 6)
	spawn.Position = self:P(x, 0)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = index == 1 and Color3.fromRGB(80, 200, 255) or Color3.fromRGB(200, 200, 200)
	spawn.Material = Enum.Material.Neon
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = self.folders.Checkpoints
	for _, child in spawn:GetChildren() do
		if child:IsA("Decal") then
			child:Destroy()
		end
	end
	table.insert(self.checkpoints, spawn)

	if index > 1 then
		newPart(self.folders.Checkpoints, {
			Name = "FlagPole",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(16, 0.6, 0.6),
			CFrame = CFrame.new(self:P(x, 8, -3.5)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = C.White,
			Material = Enum.Material.Metal,
		})
		local flag = newPart(self.folders.Checkpoints, {
			Name = "Flag" .. index,
			Size = Vector3.new(5, 3.2, 0.2),
			Position = self:P(x + 2.8, 14, -3.5),
			Color = Color3.fromRGB(220, 60, 60),
			Material = Enum.Material.Fabric,
			CanCollide = false,
		})
		addLabel(flag, "CP", C.White)

		local trigger = self:box("Checkpoints", "CheckpointTrigger", x - 2, x + 2, -10, 60, C.White, nil, 12)
		trigger.Transparency = 1
		trigger.CanCollide = false
		tag(trigger, "CheckpointTrigger", { Index = index, Level = self.index })
	end
	return spawn
end

--------------------------------------------------------------------------------
-- Goal shelters. Each makes a part named "Door" (opened by the client when you win).
--------------------------------------------------------------------------------

function Builder:_goalCommon(x: number): BasePart
	local mat =
		self:box("Home", "WelcomeMat", x - 3, x + 3, 0, 0.12, Color3.fromRGB(60, 160, 80), Enum.Material.Fabric, 6)
	mat.CanCollide = false
	local sparkle = Instance.new("Sparkles")
	sparkle.SparkleColor = C.Window
	sparkle.Parent = mat
	local goal = self:box("Home", "GoalTrigger", x - 5, x + 5, -5, 40, C.White, nil, 12)
	goal.Transparency = 1
	goal.CanCollide = false
	tag(goal, "Goal", { Level = self.index })
	return goal
end

function Builder:_door(x: number, z: number, height: number, color: Color3, material: Enum.Material)
	local door = self:box("Home", "Door", x - 2.5, x + 2.5, 0, height, color, material, 0.4, z)
	door.CanCollide = false
	newPart(self.folders.Home, {
		Name = "DoorKnob",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.6, 0.6, 0.6),
		Position = self:P(x + 1.6, height / 2, z + 0.3),
		Color = C.Mystery,
		Material = Enum.Material.Metal,
		CanCollide = false,
	})
	return door
end

function Builder:_window(x: number, y: number, z: number, w: number, h: number)
	local frame = self:box(
		"Home",
		"WindowFrame",
		x - w / 2 - 0.5,
		x + w / 2 + 0.5,
		y - h / 2 - 0.5,
		y + h / 2 + 0.5,
		C.White,
		nil,
		0.3,
		z
	)
	frame.CanCollide = false
	local glass = self:box(
		"Home",
		"Window",
		x - w / 2,
		x + w / 2,
		y - h / 2,
		y + h / 2,
		C.Window,
		Enum.Material.Neon,
		0.3,
		z + 0.1
	)
	glass.CanCollide = false
end

function Builder:_goalSign(x: number, y: number, z: number, width: number)
	local sign = self:box(
		"Home",
		"GoalSign",
		x - width / 2,
		x + width / 2,
		y,
		y + 3,
		self.t.wood,
		Enum.Material.WoodPlanks,
		0.3,
		z
	)
	sign.CanCollide = false
	addLabel(sign, self.def.goalSign, C.White, Color3.fromRGB(80, 40, 10))
end

local function noCollide(...: BasePart)
	for _, p in { ... } do
		p.CanCollide = false
	end
end

-- City: your house, with a picket fence and a mailbox.
function Builder:goalHouse(x: number)
	local z0, z1 = -26, -6
	local zc, depth = (z0 + z1) / 2, z1 - z0
	self:box("Home", "HouseWalls", x - 15, x + 15, 0, 18, C.HouseWall, Enum.Material.SmoothPlastic, depth, zc)
	self:triangle("Home", "Roof", x - 17, x + 17, 18, 30, depth + 2, zc, C.Roof, Enum.Material.Slate)
	self:box("Home", "Chimney", x + 7, x + 10, 22, 33, C.Brick, Enum.Material.Brick, 3, zc - 3)
	self:_door(x, z1 + 0.2, 8.5, C.Door, Enum.Material.Wood)
	self:_window(x - 9, 11, z1 + 0.15, 4.2, 4.2)
	self:_window(x + 9, 11, z1 + 0.15, 4.2, 4.2)
	self:_goalSign(x, 10, z1 + 0.2, 10)
	for fx = x - 30, x - 18, 2 do
		noCollide(self:box("Home", "Picket", fx - 0.4, fx + 0.4, 0, 3, C.White, Enum.Material.Wood, 0.4, -5.5))
	end
	noCollide(
		self:box("Home", "FenceRail", x - 30.4, x - 17.6, 1.6, 2.2, C.White, Enum.Material.Wood, 0.3, -5.7),
		self:box("Home", "MailboxPost", x - 23.3, x - 22.7, 0, 3.5, C.Wood, Enum.Material.Wood, 0.6, -4.5),
		self:box("Home", "Mailbox", x - 24, x - 22, 3.5, 5, Color3.fromRGB(40, 90, 200), Enum.Material.Metal, 1.4, -4.5)
	)
	return self:_goalCommon(x)
end

-- Jungle: a treehouse in a giant tree, with a door in the trunk and a rope ladder.
function Builder:goalTreehouse(x: number)
	local trunk = newPart(self.folders.Home, {
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(28, 13, 13),
		CFrame = CFrame.new(self:P(x, 13, -16.5)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(110, 74, 44),
		Material = Enum.Material.Wood,
		CanCollide = false,
	})
	trunk.CastShadow = true
	self:_door(x, -9.8, 8.5, Color3.fromRGB(70, 44, 24), Enum.Material.WoodPlanks)
	noCollide(
		self:box(
			"Home",
			"Deck",
			x - 15,
			x + 15,
			26,
			27.5,
			Color3.fromRGB(150, 104, 62),
			Enum.Material.WoodPlanks,
			20,
			-16
		),
		self:box("Home", "Hut", x - 9, x + 9, 27.5, 38, Color3.fromRGB(176, 124, 72), Enum.Material.WoodPlanks, 12, -16)
	)
	noCollide(
		self:triangle(
			"Home",
			"Thatch",
			x - 11,
			x + 11,
			38,
			46,
			14,
			-16,
			Color3.fromRGB(206, 176, 92),
			Enum.Material.Grass
		)
	)
	self:_window(x - 4.5, 33, -9.85, 3, 3)
	self:_window(x + 4.5, 33, -9.85, 3, 3)
	self:_goalSign(x, 28.5, -9.7, 12)
	-- Rope ladder
	for _, rx in { x + 6, x + 8.4 } do
		noCollide(
			self:box(
				"Home",
				"Rope",
				rx - 0.15,
				rx + 0.15,
				0,
				27,
				Color3.fromRGB(200, 170, 110),
				Enum.Material.Fabric,
				0.3,
				-9
			)
		)
	end
	for ry = 2, 25, 3 do
		noCollide(
			self:box(
				"Home",
				"Rung",
				x + 6,
				x + 8.4,
				ry - 0.2,
				ry + 0.2,
				Color3.fromRGB(150, 104, 62),
				Enum.Material.Wood,
				0.4,
				-9
			)
		)
	end
	-- Leafy canopy
	for _, c in { { -14, 47, 30 }, { 10, 50, 34 }, { -2, 54, 28 }, { 20, 44, 20 }, { -24, 42, 18 } } do
		self:ball(
			"Home",
			"Canopy",
			Vector3.new(c[3], c[3] * 0.5, 22),
			Vector3.new(x + c[1], c[2], -22),
			C.Leaves,
			Enum.Material.Grass
		)
	end
	return self:_goalCommon(x)
end

-- Volcano: a heavy-duty bunker dome with a blast door and warning lights.
function Builder:goalBunker(x: number)
	local dome = self:ball(
		"Home",
		"Dome",
		Vector3.new(36, 28, 30),
		Vector3.new(x, 0, -19),
		Color3.fromRGB(120, 120, 128),
		Enum.Material.Concrete
	)
	dome.CastShadow = true
	noCollide(
		self:box("Home", "DoorFrame", x - 4, x + 4, 0, 10, Color3.fromRGB(230, 190, 40), Enum.Material.Metal, 0.4, -4.6)
	)
	self:_door(x, -4.2, 8.5, Color3.fromRGB(70, 74, 80), Enum.Material.DiamondPlate)
	self:_goalSign(x, 10.5, -4.4, 10)
	for _, lx in { x - 6, x + 6 } do
		self:ball(
			"Home",
			"WarningLight",
			Vector3.new(1.2, 1.2, 1.2),
			Vector3.new(lx, 9, -4.6),
			Color3.fromRGB(255, 40, 40),
			Enum.Material.Neon
		)
	end
	noCollide(self:box("Home", "Antenna", x + 8, x + 8.4, 12, 22, C.Metal, Enum.Material.Metal, 0.4, -14))
	self:ball(
		"Home",
		"AntennaTip",
		Vector3.new(1, 1, 1),
		Vector3.new(x + 8.2, 22.5, -14),
		Color3.fromRGB(255, 60, 60),
		Enum.Material.Neon
	)
	return self:_goalCommon(x)
end

-- Snow: a log cabin with a snowy roof, a smoking chimney and a snowman.
function Builder:goalCabin(x: number)
	local z0, z1 = -26, -6
	local zc, depth = (z0 + z1) / 2, z1 - z0
	local logColor = Color3.fromRGB(120, 80, 50)
	self:box("Home", "CabinWalls", x - 15, x + 15, 0, 16, logColor, Enum.Material.WoodPlanks, depth, zc)
	for ly = 1, 15, 2 do
		newPart(self.folders.Home, {
			Name = "Log",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(31, 1.9, 1.9),
			Position = self:P(x, ly, z1 + 0.2),
			Color = (ly % 4 == 1) and logColor:Lerp(Color3.new(0, 0, 0), 0.1) or logColor,
			Material = Enum.Material.Wood,
			CanCollide = false,
		})
	end
	self:triangle(
		"Home",
		"Roof",
		x - 17,
		x + 17,
		16,
		28,
		depth + 2,
		zc,
		Color3.fromRGB(240, 246, 255),
		Enum.Material.Snow
	)
	local chimney = self:box(
		"Home",
		"Chimney",
		x + 7,
		x + 10,
		20,
		31,
		Color3.fromRGB(130, 130, 140),
		Enum.Material.Cobblestone,
		3,
		zc - 3
	)
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(220, 220, 230)
	smoke.Opacity = 0.15
	smoke.RiseVelocity = 4
	smoke.Size = 3
	smoke.Parent = chimney
	self:_door(x, z1 + 1.3, 8.5, Color3.fromRGB(90, 56, 30), Enum.Material.WoodPlanks)
	self:_window(x - 9, 10, z1 + 1.25, 4.2, 4.2)
	self:_window(x + 9, 10, z1 + 1.25, 4.2, 4.2)
	self:_goalSign(x, 12.5, z1 + 1.3, 10)
	-- Snowman
	local sx = x - 24
	self:ball("Home", "Snowman", Vector3.new(4.4, 4.4, 4.4), Vector3.new(sx, 2.2, -5), C.White, Enum.Material.Snow)
	self:ball("Home", "Snowman", Vector3.new(3.2, 3.2, 3.2), Vector3.new(sx, 5.6, -5), C.White, Enum.Material.Snow)
	self:ball("Home", "Snowman", Vector3.new(2.3, 2.3, 2.3), Vector3.new(sx, 8.1, -5), C.White, Enum.Material.Snow)
	self:ball("Home", "Nose", Vector3.new(0.4, 0.4, 1.4), Vector3.new(sx, 8.1, -3.6), Color3.fromRGB(255, 140, 30))
	for _, ex in { -0.45, 0.45 } do
		self:ball("Home", "Coal", Vector3.new(0.3, 0.3, 0.3), Vector3.new(sx + ex, 8.6, -3.95), C.Black)
	end
	return self:_goalCommon(x)
end

--------------------------------------------------------------------------------
-- Backdrops
--------------------------------------------------------------------------------

function Builder:cloud(x: number, y: number, z: number, color: Color3?)
	for i = 1, 4 do
		local s = self.rng:NextNumber(6, 11)
		self:ball(
			"Scenery",
			"Cloud",
			Vector3.new(s * 1.6, s, s),
			Vector3.new(x + (i - 2.5) * 6, y + self.rng:NextNumber(-2, 2), z),
			color or C.Cloud
		)
	end
end

function Builder:roundTree(x: number, z: number, scale: number)
	noCollide(
		self:box(
			"Scenery",
			"Trunk",
			x - 0.7 * scale,
			x + 0.7 * scale,
			-1,
			-1 + 6 * scale,
			C.Wood,
			Enum.Material.Wood,
			1.4 * scale,
			z
		)
	)
	self:ball(
		"Scenery",
		"Leaves",
		Vector3.new(7, 6, 7) * scale,
		Vector3.new(x, -1 + 8 * scale, z),
		C.Leaves,
		Enum.Material.Grass
	)
end

function Builder:building(x: number, z: number, w: number, h: number, d: number, color: Color3, tilt: number?)
	local b = newPart(self.folders.Scenery, {
		Name = "Building",
		Size = Vector3.new(w, h, d),
		CFrame = CFrame.new(self:P(x, h / 2 - 1, z)) * CFrame.Angles(0, 0, math.rad(tilt or 0)),
		Color = color,
		Material = Enum.Material.Concrete,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 8
	gui.LightInfluence = 0.6
	gui.Parent = b
	local cols = math.max(1, math.floor(w / 5))
	local rows = math.max(1, math.floor((h - 4) / 6))
	for r = 0, rows - 1 do
		for c = 0, cols - 1 do
			local win = Instance.new("Frame")
			win.BorderSizePixel = 0
			win.Size = UDim2.fromScale(0.55 / cols, 0.55 / rows)
			win.Position = UDim2.fromScale((c + 0.225) / cols, (r + 0.225) / rows * ((h - 4) / h) + 2 / h)
			win.BackgroundColor3 = self.rng:NextNumber() < 0.35 and C.Window or Color3.fromRGB(70, 90, 120)
			win.Parent = gui
		end
	end
	return b
end

function Builder:backdropCity()
	local palette = {
		Color3.fromRGB(150, 160, 180),
		Color3.fromRGB(120, 130, 155),
		Color3.fromRGB(175, 165, 150),
		Color3.fromRGB(110, 115, 130),
		Color3.fromRGB(160, 140, 130),
	}
	local rng = self.rng
	local x = LEVEL_MIN_X + 10
	while x < LEVEL_MAX_X - 120 do
		local w = rng:NextInteger(14, 26)
		local h = rng:NextInteger(26, 80)
		local wrecked = x < -10 -- the kaiju has already wrecked a few blocks near the start
		local z = -66 - rng:NextInteger(0, 30)
		if math.abs(x - GOAL_X) > 60 then
			local tilt = wrecked and rng:NextNumber(-12, 12) or 0
			self:building(x + w / 2, z, w, wrecked and h * 0.55 or h, 16, palette[rng:NextInteger(1, #palette)], tilt)
		end
		x += w + rng:NextInteger(3, 10)
	end
	for _ = 1, 14 do
		local s = rng:NextNumber(2, 6)
		newPart(self.folders.Scenery, {
			Name = "Rubble",
			Size = Vector3.new(s, s * 0.7, s),
			CFrame = CFrame.new(self:P(rng:NextNumber(-180, -20), -1 + s * 0.3, rng:NextNumber(-60, -44)))
				* CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), rng:NextNumber(0, 1)),
			Color = Color3.fromRGB(130, 130, 140),
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CanQuery = false,
		})
	end
	for tx = -100, 980, 34 do
		self:roundTree(tx + rng:NextNumber(-6, 6), -46 - rng:NextNumber(0, 4), rng:NextNumber(0.9, 1.4))
	end
	for cx = -150, 1050, 85 do
		self:cloud(cx + rng:NextNumber(-20, 20), rng:NextNumber(62, 80), -110)
	end
	for lx = LEVEL_MIN_X + 6, LEVEL_MAX_X - 6, 14 do
		noCollide(
			self:box("Scenery", "RoadLine", lx - 3, lx + 3, -1, -0.92, C.Line, Enum.Material.SmoothPlastic, 0.6, -36)
		)
	end
end

function Builder:backdropJungle()
	local rng = self.rng
	local leafColors = { Color3.fromRGB(46, 120, 46), Color3.fromRGB(70, 150, 50), Color3.fromRGB(34, 100, 60) }
	-- Giant jungle trees with hanging vines
	for tx = -160, 1060, 38 do
		local x = tx + rng:NextNumber(-10, 10)
		local z = -64 - rng:NextNumber(0, 26)
		local h = rng:NextNumber(40, 75)
		local w = rng:NextNumber(4, 7)
		noCollide(
			self:box(
				"Scenery",
				"JungleTrunk",
				x - w / 2,
				x + w / 2,
				-1,
				h,
				Color3.fromRGB(96, 70, 46),
				Enum.Material.Wood,
				w,
				z
			)
		)
		for k = 1, 3 do
			local s = rng:NextNumber(16, 26)
			local pos = Vector3.new(x + rng:NextNumber(-8, 8), h + rng:NextNumber(-4, 6), z)
			self:ball("Scenery", "Canopy", Vector3.new(s * 1.4, s * 0.6, s), pos, leafColors[k], Enum.Material.Grass)
		end
		local vineTop = h - 2
		local vineBottom = vineTop - rng:NextNumber(12, 24)
		noCollide(
			self:box(
				"Scenery",
				"Vine",
				x + 3,
				x + 3.3,
				vineBottom,
				vineTop,
				Color3.fromRGB(60, 130, 50),
				Enum.Material.Grass,
				0.3,
				z + 4
			)
		)
	end
	-- Bushes along the path
	for bx = -120, 1000, 18 do
		local s = rng:NextNumber(4, 8)
		local pos = Vector3.new(bx + rng:NextNumber(-5, 5), -0.5, -44 - rng:NextNumber(0, 6))
		self:ball(
			"Scenery",
			"Bush",
			Vector3.new(s * 1.5, s, s),
			pos,
			leafColors[rng:NextInteger(1, 3)],
			Enum.Material.Grass
		)
	end
	-- Rolling hills far away
	for hx = -200, 1100, 140 do
		self:ball(
			"Scenery",
			"Hill",
			Vector3.new(220, 90, 60),
			Vector3.new(hx, -10, -170),
			Color3.fromRGB(60, 120, 60),
			Enum.Material.Grass
		)
	end
	-- Waterfalls down rocky cliffs
	for _, wx in { 180, 620 } do
		noCollide(
			self:box(
				"Scenery",
				"Cliff",
				wx - 20,
				wx + 20,
				-1,
				70,
				Color3.fromRGB(90, 100, 90),
				Enum.Material.Rock,
				20,
				-112
			),
			self:box(
				"Scenery",
				"Waterfall",
				wx - 5,
				wx + 5,
				-1,
				68,
				Color3.fromRGB(150, 210, 240),
				Enum.Material.Glass,
				1,
				-101.5
			)
		)
	end
	for cx = -150, 1050, 120 do
		self:cloud(cx + rng:NextNumber(-30, 30), rng:NextNumber(85, 100), -120)
	end
end

function Builder:backdropVolcano()
	local rng = self.rng
	-- The big volcano, glowing at the top and puffing smoke
	self:triangle("Scenery", "Volcano", 200, 700, -1, 150, 80, -260, Color3.fromRGB(70, 50, 46), Enum.Material.Rock)
	local crater =
		self:box("Scenery", "Crater", 430, 470, 140, 146, Color3.fromRGB(255, 100, 20), Enum.Material.Neon, 30, -240)
	crater.CanCollide = false
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(60, 50, 50)
	smoke.Opacity = 0.35
	smoke.RiseVelocity = 12
	smoke.Size = 40
	smoke.Parent = crater
	local fire = Instance.new("Fire")
	fire.Size = 30
	fire.Heat = 25
	fire.Parent = crater
	-- Lava streams down its side
	for _, lx in { 400, 480 } do
		newPart(self.folders.Scenery, {
			Name = "LavaStream",
			Size = Vector3.new(5, 120, 1),
			CFrame = CFrame.new(self:P(lx, 75, -219)) * CFrame.Angles(0, 0, math.rad(lx < 450 and 28 or -28)),
			Color = Color3.fromRGB(255, 110, 30),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end
	-- Rock spires
	for sx = -160, 1060, 26 do
		local x = sx + rng:NextNumber(-8, 8)
		local h = rng:NextNumber(20, 60)
		local w = rng:NextNumber(6, 14)
		local z = -60 - rng:NextNumber(0, 40)
		newPart(self.folders.Scenery, {
			Name = "Spire",
			Size = Vector3.new(w, h, w),
			CFrame = CFrame.new(self:P(x, h / 2 - 2, z))
				* CFrame.Angles(0, rng:NextNumber(0, 1), math.rad(rng:NextNumber(-8, 8))),
			Color = Color3.fromRGB(60, 50, 50):Lerp(Color3.fromRGB(100, 70, 60), rng:NextNumber()),
			Material = Enum.Material.Basalt,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end
	-- Dead trees
	for tx = -100, 980, 45 do
		local x = tx + rng:NextNumber(-8, 8)
		local z = -46 - rng:NextNumber(0, 4)
		noCollide(
			self:box(
				"Scenery",
				"DeadTree",
				x - 0.5,
				x + 0.5,
				-1,
				10,
				Color3.fromRGB(40, 32, 30),
				Enum.Material.Wood,
				1,
				z
			)
		)
		newPart(self.folders.Scenery, {
			Name = "DeadBranch",
			Size = Vector3.new(0.6, 5, 0.6),
			CFrame = CFrame.new(self:P(x + 1.5, 8, z)) * CFrame.Angles(0, 0, math.rad(-40)),
			Color = Color3.fromRGB(40, 32, 30),
			Material = Enum.Material.Wood,
			CanCollide = false,
			CanQuery = false,
		})
	end
	-- Ash clouds
	for cx = -150, 1050, 90 do
		self:cloud(cx + rng:NextNumber(-20, 20), rng:NextNumber(70, 90), -120, Color3.fromRGB(80, 70, 70))
	end
end

function Builder:pineTree(x: number, z: number, scale: number)
	noCollide(
		self:box(
			"Scenery",
			"PineTrunk",
			x - 0.6 * scale,
			x + 0.6 * scale,
			-1,
			3 * scale,
			C.Wood,
			Enum.Material.Wood,
			1.2 * scale,
			z
		)
	)
	for k = 0, 2 do
		local s = (8 - k * 2.2) * scale
		local y = -1 + (4 + k * 3.6) * scale
		self:ball(
			"Scenery",
			"PineLeaves",
			Vector3.new(s, 4.5 * scale, s),
			Vector3.new(x, y, z),
			Color3.fromRGB(30, 90, 60),
			Enum.Material.Grass
		)
		self:ball(
			"Scenery",
			"PineSnow",
			Vector3.new(s * 0.7, 1.4 * scale, s * 0.7),
			Vector3.new(x, y + 1.8 * scale, z),
			C.White,
			Enum.Material.Snow
		)
	end
end

function Builder:backdropSnow()
	local rng = self.rng
	-- Mountain range with snowy caps
	for mx = -220, 1120, 110 do
		local x = mx + rng:NextNumber(-20, 20)
		local h = rng:NextNumber(90, 170)
		local w = h * rng:NextNumber(1.3, 1.8)
		local z = -190 - rng:NextNumber(0, 50)
		self:triangle(
			"Scenery",
			"Mountain",
			x - w / 2,
			x + w / 2,
			-1,
			h,
			60,
			z,
			Color3.fromRGB(120, 130, 150),
			Enum.Material.Rock
		)
		self:triangle(
			"Scenery",
			"MountainSnow",
			x - w * 0.18,
			x + w * 0.18,
			h * 0.64,
			h + 0.5,
			62,
			z,
			C.White,
			Enum.Material.Snow
		)
	end
	-- Pine forest
	for tx = -140, 1040, 16 do
		self:pineTree(tx + rng:NextNumber(-5, 5), -48 - rng:NextNumber(0, 30), rng:NextNumber(1.2, 2.2))
	end
	-- Snow drifts
	for dx = -150, 1050, 40 do
		local s = rng:NextNumber(6, 14)
		self:ball(
			"Scenery",
			"Drift",
			Vector3.new(s * 2, s * 0.6, s),
			Vector3.new(dx, -1, -44),
			C.White,
			Enum.Material.Snow
		)
	end
	for cx = -150, 1050, 80 do
		self:cloud(cx + rng:NextNumber(-20, 20), rng:NextNumber(70, 90), -130)
	end
end

--------------------------------------------------------------------------------
-- The parts every level shares: hazard pit, kaiju walkway, start, finish and backdrop.
--------------------------------------------------------------------------------

function Builder:shell(): BasePart
	local t = self.t
	local key = self.def.key
	local hazard = self:box("Hazards", "Pit", LEVEL_MIN_X, LEVEL_MAX_X, -14, -10, t.hazard, t.hazardMat, LANE_DEPTH + 1)
	hazard.Transparency = t.hazardTransparency
	tag(hazard, "Hazard", { DeathMessage = t.hazardMessage })
	self:box("Ground", "Walkway", LEVEL_MIN_X, LEVEL_MAX_X, -40, -1, t.street, t.streetMat, 40, -26)
	self:box("Ground", "BackGround", LEVEL_MIN_X, LEVEL_MAX_X, -40, -1, t.backGround, t.backGroundMat, 100, -96)
	for _, wx in { -126, 1001 } do
		self:box("Ground", "BoundaryWall", wx - 1, wx + 1, -10, 160, C.White, nil, 30).Transparency = 1
	end

	-- Start
	self:ground(-125, 70)
	self:checkpoint(0)
	self:sign(-14, string.format("LEVEL %d", self.index), 10, 12)
	self:sign(16, self.def.name:upper(), 9, 16)

	-- Finish
	self:ground(850, 1000)
	local goal
	if key == "Jungle" then
		goal = self:goalTreehouse(GOAL_X)
		self:backdropJungle()
	elseif key == "Volcano" then
		goal = self:goalBunker(GOAL_X)
		self:backdropVolcano()
	elseif key == "Snow" then
		goal = self:goalCabin(GOAL_X)
		self:backdropSnow()
	else
		goal = self:goalHouse(GOAL_X)
		self:backdropCity()
	end
	return goal
end

--------------------------------------------------------------------------------
-- Course layouts (local x: start at 0, goal at 905, end ground from 850)
-- Max jump: ~12 studs high, ~18 studs across at full speed. A spring launches ~34 studs high.
--------------------------------------------------------------------------------

local Layouts = {}

-- Level 1: the original city course
function Layouts.City(b)
	b:coinRow(30, 54, 3)

	-- Blocks
	b:ground(70, 150)
	b:mystery(85, 9, "Coin")
	b:brick(89, 9)
	b:mystery(93, 9, "Speed")
	b:brick(97, 9)
	b:mystery(93, 20, "Coin")
	b:coinRow(86, 96, 14, 5)
	b:pillar(116, 5)
	b:pillar(136, 8)
	b:coinArc(119, 133, 9, 4, 5)

	-- Pits
	b:ground(150, 170)
	b:coinArc(168, 178, 3, 5, 4)
	b:ground(176, 196)
	b:coinArc(193, 207, 3, 6, 5)
	b:ground(204, 222)
	b:coinArc(219, 235, 3, 7, 5)
	b:sign(210, "MIND THE GAPS", 9, 12)

	-- Staircases over a pit
	b:ground(232, 260)
	b:stairs(236, 5, 1, 4, 2.5)
	b:box("Blocks", "StairTop", 256, 260, 0, 12.5, b.t.brick, b.t.brickMat)
	b:coinArc(258, 270, 14, 4, 4)
	b:ground(268, 470)
	b:stairs(268, 5, -1, 4, 2.5)

	-- Crabs and spikes
	b:checkpoint(300)
	b:crab(310, 340, 0, 7)
	b:crab(352, 384, 0, 9)
	b:brick(358, 12)
	b:brick(362, 12)
	b:mystery(366, 12, "Coin")
	b:brick(370, 12)
	b:brick(374, 12)
	b:coinRow(358, 374, 5, 4)
	b:spikes(395, 403)
	b:coinArc(392, 406, 4, 6, 5)

	-- Spring over a tall wall
	b:sign(420, "BOING!", 8, 8)
	b:spring(430)
	b:wall(440, 446, 22)
	b:coin(431, 12)
	b:coin(431, 20)
	b:coinRow(435, 445, 30, 5)

	-- Moving platforms over lava
	b:movingPlatform(482, 2, 8, "X", 6, 3.2, 0)
	b:movingPlatform(506, 4, 8, "Y", 4, 2.6, 1.5)
	b:movingPlatform(530, 3, 8, "X", 6, 3.0, 3)
	b:coin(482, 6)
	b:coin(506, 12)
	b:coin(530, 7)
	b:ground(548, 575)

	-- Crumbling bridge
	b:sign(560, "DON'T STOP!", 9, 12)
	for _, px in { 582, 594, 606, 618, 630 } do
		b:fallingPlatform(px, 0, 6)
		b:coin(px, 4)
	end
	b:ground(638, 840)

	-- Fire bars
	b:checkpoint(650)
	b:fireBar(682, 2, 5, 1.7, 0)
	b:fireBar(722, 13, 6, -1.5, math.pi)
	b:coinRow(700, 712, 3)
	b:spikes(742, 750)
	b:coinArc(739, 753, 4, 6, 5)

	-- Final sprint home
	b:mystery(772, 9, "Speed")
	b:pillar(792, 4, 4)
	b:pillar(814, 6, 4)
	b:coinArc(833, 857, 3, 8, 6)
	b:sign(870, "ALMOST HOME!", 9, 12)
end

-- Level 2: log rafts on a river, beetles, a chain of bouncy mushrooms over the swamp, thorn bars
function Layouts.Jungle(b)
	b:coinRow(30, 54, 3)

	-- Crates and stumps
	b:ground(70, 160)
	b:mystery(88, 9, "Coin")
	b:brick(92, 9)
	b:mystery(96, 9, "Speed")
	b:brick(100, 9)
	b:coinRow(88, 100, 14, 4)
	b:pillar(122, 6, 6)
	b:pillar(142, 9, 6)
	b:coinArc(125, 139, 10, 4, 5)

	-- Log rafts across the river
	b:sign(150, "LOGS AHEAD", 9, 12)
	b:movingPlatform(172, 1.5, 10, "X", 5, 3.4, 0)
	b:movingPlatform(194, 3, 8, "Y", 3, 2.8, 1)
	b:movingPlatform(216, 1.5, 10, "X", 5, 3.0, 2.5)
	b:coin(172, 5)
	b:coin(194, 9)
	b:coin(216, 5)
	b:ground(232, 360)

	-- Beetles and thorns
	b:checkpoint(250)
	b:crab(264, 292, 0, 8)
	b:crab(302, 328, 0, 10)
	b:mystery(315, 12, "Coin")
	b:spikes(338, 346)
	b:coinArc(335, 349, 4, 6, 5)

	-- Bouncy mushrooms on little islands in the swamp
	b:sign(352, "BOUNCE!", 9, 10)
	for _, ix in { 376, 408, 440 } do
		b:ground(ix - 5, ix + 5)
		b:spring(ix)
		b:coinArc(ix + 4, ix + 28, 14, 16, 5)
	end
	b:ground(466, 560)

	-- A giant stump: bounce over it
	b:spring(486)
	b:wall(496, 504, 16)
	b:coin(487, 14)
	b:coin(487, 22)
	b:mystery(530, 9, "Speed")

	-- Mossy logs that sink when you land
	for _, px in { 572, 584, 596, 608, 620 } do
		b:fallingPlatform(px, 0, 6)
		b:coin(px, 4)
	end
	b:ground(632, 840)

	-- Spinning thorns
	b:checkpoint(650)
	b:fireBar(690, 2, 5, 1.8, 0)
	b:fireBar(740, 12, 6, -1.6, math.pi)
	b:coinRow(710, 724, 3)
	b:crab(770, 800, 0, 10)
	b:spikes(815, 823)
	b:coinArc(812, 826, 4, 6, 5)
	b:coinArc(833, 857, 3, 8, 6)
	b:sign(870, "TREEHOUSE AHEAD!", 9, 14)
end

-- Level 3: lava geysers, rocky islands in a lava lake, lifts and falling rocks
function Layouts.Volcano(b)
	b:coinRow(30, 54, 3)

	-- First geysers: wait for the eruption to stop, then run
	b:ground(70, 150)
	b:sign(78, "WATCH THE VENTS", 9, 14)
	b:geyser(100, 3, 1.2, 0)
	b:geyser(124, 3, 1.2, 1.5)
	b:coinRow(108, 116, 3, 4)
	b:mystery(140, 9, "Coin")

	-- Rocky islands in the lava lake
	b:ground(150, 166)
	b:ground(176, 186)
	b:ground(196, 204)
	b:ground(214, 226)
	b:coinArc(164, 178, 3, 5, 4)
	b:coinArc(184, 198, 3, 5, 4)
	b:coinArc(202, 216, 3, 5, 4)
	b:ground(236, 330)

	-- Magma crabs and a double geyser
	b:checkpoint(250)
	b:crab(262, 290, 0, 9)
	b:geyser(305, 2.6, 1.0, 0)
	b:geyser(318, 2.6, 1.0, 1.3)
	b:coinRow(300, 322, 8, 4)

	-- Lifts over the lava
	b:movingPlatform(342, 2, 8, "Y", 4, 2.8, 0)
	b:movingPlatform(366, 3, 8, "X", 6, 3.0, 1.5)
	b:movingPlatform(392, 6, 8, "Y", 5, 2.6, 3)
	b:coin(342, 8)
	b:coin(366, 7)
	b:coin(392, 14)

	-- Obsidian staircases with a lava gap between them, then more vents
	b:ground(406, 436)
	b:stairs(420, 4, 1, 4, 3)
	b:coinArc(434, 450, 15, 4, 4)
	b:ground(446, 560)
	b:stairs(446, 4, -1, 4, 3)
	b:geyser(480, 3.2, 1.3, 0.4)
	b:geyser(494, 3.2, 1.3, 2)
	b:mystery(520, 9, "Speed")

	-- Falling rocks over lava
	for _, px in { 572, 584, 596, 608, 620 } do
		b:fallingPlatform(px, 0, 6)
		b:coin(px, 4)
	end
	b:ground(632, 840)

	-- Fire bars and a wave of geysers
	b:checkpoint(650)
	b:fireBar(680, 2, 5, 2.0, 0)
	b:geyser(708, 2.4, 0.9, 0)
	b:geyser(720, 2.4, 0.9, 0.4)
	b:geyser(732, 2.4, 0.9, 0.8)
	b:fireBar(770, 13, 6, -1.8, math.pi)
	b:crab(795, 830, 0, 11)
	b:coinArc(833, 857, 3, 8, 6)
	b:sign(870, "BUNKER AHEAD!", 9, 12)
end

-- Level 4: falling icicles, thin ice, snow crabs, an ice wall, sliding floes and frost bars
function Layouts.Snow(b)
	b:coinRow(30, 54, 3)

	-- Icicles under an icy ledge: keep running!
	b:ground(70, 170)
	b:sign(78, "FALLING ICE!", 9, 12)
	b:overhang(90, 154, 17)
	for ix = 98, 146, 8 do
		b:icicle(ix, 17)
	end
	b:coinRow(96, 148, 3, 4)

	-- Thin ice over freezing water
	for _, px in { 182, 194, 206, 218, 230 } do
		b:fallingPlatform(px, 0, 6)
		b:coin(px, 4)
	end
	b:ground(242, 430)

	-- Snow crabs and ice spikes
	b:checkpoint(255)
	b:crab(270, 300, 0, 10)
	b:crab(310, 336, 0, 12)
	b:brick(318, 12)
	b:mystery(322, 12, "Coin")
	b:brick(326, 12)
	b:spikes(345, 353)
	b:coinArc(342, 356, 4, 6, 5)

	-- Spring over the ice wall
	b:spring(392)
	b:wall(402, 408, 22)
	b:coin(393, 12)
	b:coin(393, 20)
	b:coinRow(397, 407, 30, 5)

	-- Sliding ice floes
	b:movingPlatform(442, 2, 8, "X", 6, 3.0, 0)
	b:movingPlatform(466, 4, 8, "Y", 4, 2.4, 1.2)
	b:movingPlatform(490, 3, 8, "X", 6, 2.8, 2.6)
	b:coin(442, 6)
	b:coin(466, 12)
	b:coin(490, 7)
	b:ground(508, 840)

	-- More icicles, then an ice pyramid
	b:mystery(520, 9, "Speed")
	b:overhang(530, 594, 17)
	for ix = 536, 588, 8 do
		b:icicle(ix, 17)
	end
	b:stairs(604, 4, 1, 4, 3)
	b:stairs(620, 4, -1, 4, 3)
	b:coinArc(612, 628, 15, 4, 5)

	-- Frost bars
	b:checkpoint(650)
	b:fireBar(690, 2, 5, 1.9, 0)
	b:fireBar(735, 13, 6, -1.7, math.pi)
	b:crab(760, 800, 0, 12)
	b:spikes(812, 820)
	b:coinArc(809, 823, 4, 6, 5)
	b:coinArc(833, 857, 3, 8, 6)
	b:sign(870, "CABIN AHEAD!", 9, 12)
end

--------------------------------------------------------------------------------
-- Build them all
--------------------------------------------------------------------------------

export type BuiltLevel = {
	index: number,
	def: any,
	folder: Folder,
	checkpoints: { SpawnLocation },
	goal: BasePart,
	startX: number,
	goalX: number,
}

function LevelBuilder.build(): { BuiltLevel }
	for _, name in { "KaijuDashLevels", "KaijuDashLevel" } do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local root = Instance.new("Folder")
	root.Name = "KaijuDashLevels"

	local counters = { coins = 0 }
	local built = {}
	for index, def in Levels.list do
		local folder = Instance.new("Folder")
		folder.Name = "Level" .. index
		folder.Parent = root

		local b = Builder.new(folder, index, def, counters)
		local coinsBefore = counters.coins
		local goal = b:shell()
		local layout = Layouts[def.key] or Layouts.City
		layout(b)

		local startX = Levels.origin(index)
		folder:SetAttribute("Index", index)
		folder:SetAttribute("Key", def.key)
		folder:SetAttribute("Name", def.name)
		folder:SetAttribute("StartX", startX)
		folder:SetAttribute("GoalX", startX + GOAL_X)
		folder:SetAttribute("CoinCount", counters.coins - coinsBefore)

		table.insert(built, {
			index = index,
			def = def,
			folder = folder,
			checkpoints = b.checkpoints,
			goal = goal,
			startX = startX,
			goalX = startX + GOAL_X,
		})
	end
	root.Parent = Workspace
	return built
end

return LevelBuilder
