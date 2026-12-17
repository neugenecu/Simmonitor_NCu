-- LevelBuilder
-- Builds the whole side-scrolling course out of plain Parts, so the game needs no hand-made map.
-- The course runs along +X. Players run on the Z = 0 "lane"; scenery sits behind it (negative Z),
-- and the camera looks at it from +Z.
--
-- Interactive pieces are marked with CollectionService tags and attributes. The client script
-- (KaijuDashClient/Obstacles) finds them by tag and brings them to life for each player.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local LevelBuilder = {}

local LANE_DEPTH = 10 -- how deep (along Z) the walkable lane is
local LEVEL_MIN_X = -200
local LEVEL_MAX_X = 1100
local HOUSE_X = 905

local C = {
	Grass = Color3.fromRGB(96, 186, 72),
	Dirt = Color3.fromRGB(138, 92, 56),
	Brick = Color3.fromRGB(184, 92, 52),
	Mystery = Color3.fromRGB(255, 198, 44),
	Stone = Color3.fromRGB(156, 156, 168),
	StoneDark = Color3.fromRGB(110, 110, 124),
	Lava = Color3.fromRGB(255, 96, 24),
	Street = Color3.fromRGB(58, 60, 68),
	Line = Color3.fromRGB(240, 210, 70),
	Coin = Color3.fromRGB(255, 208, 48),
	SpringPad = Color3.fromRGB(235, 60, 70),
	Metal = Color3.fromRGB(90, 92, 100),
	Platform = Color3.fromRGB(110, 90, 220),
	Crumbly = Color3.fromRGB(196, 150, 96),
	Crab = Color3.fromRGB(232, 78, 52),
	White = Color3.fromRGB(250, 250, 250),
	Black = Color3.fromRGB(20, 20, 24),
	HouseWall = Color3.fromRGB(250, 232, 196),
	Roof = Color3.fromRGB(196, 64, 52),
	Door = Color3.fromRGB(120, 72, 40),
	Window = Color3.fromRGB(255, 236, 150),
	Wood = Color3.fromRGB(150, 100, 60),
	Leaves = Color3.fromRGB(62, 150, 64),
	Cloud = Color3.fromRGB(255, 255, 255),
}

--------------------------------------------------------------------------------
-- Generic helpers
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

-- A box spanning x0..x1 and y0..y1, centred on the lane (or on zCenter) with the given depth.
local function box(
	parent: Instance,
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
	local d = depth or LANE_DEPTH
	return newPart(parent, {
		Name = name,
		Size = Vector3.new(x1 - x0, y1 - y0, d),
		Position = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, zCenter or 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

local function ellipsoid(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	local p = newPart(parent, {
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- Puts text on the face of a part that the camera sees (+Z, which Roblox calls "Back").
local function addLabel(part: BasePart, text: string, textColor: Color3, strokeColor: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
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

-- A triangle seen from the camera, made of two wedges back to back.
-- peakX is the tip, (x0..x1) the base, y0 the base height, y1 the tip height.
local function triangle(
	parent: Instance,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	depth: number,
	zCenter: number,
	color: Color3,
	material: Enum.Material?
)
	local halfW = (x1 - x0) / 2
	local h = y1 - y0
	local yMid = y0 + h / 2
	local peakX = x0 + halfW
	-- A WedgePart's tall face is its +Z side. Turning it -90/+90 degrees about Y points that
	-- tall face at the peak, so the slope runs down toward the outside on both halves.
	local left = newPart(parent, {
		Name = name,
		Size = Vector3.new(depth, h, halfW),
		CFrame = CFrame.new(peakX - halfW / 2, yMid, zCenter) * CFrame.Angles(0, math.rad(90), 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}, "WedgePart")
	local right = newPart(parent, {
		Name = name,
		Size = Vector3.new(depth, h, halfW),
		CFrame = CFrame.new(peakX + halfW / 2, yMid, zCenter) * CFrame.Angles(0, math.rad(-90), 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}, "WedgePart")
	return left, right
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
-- Course pieces
--------------------------------------------------------------------------------

local Builder = {}
Builder.__index = Builder

function Builder.new(root: Folder)
	local self = setmetatable({}, Builder)
	self.root = root
	self.folders = {}
	for _, name in { "Ground", "Blocks", "Coins", "Hazards", "Movers", "Enemies", "Checkpoints", "Scenery", "Home" } do
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = root
		self.folders[name] = f
	end
	self.coinCount = 0
	self.checkpoints = {} :: { SpawnLocation }
	return self
end

-- Walkable ground from x0 to x1, top surface at height `top` (normally 0).
function Builder:ground(x0: number, x1: number, top: number?)
	local t = top or 0
	box(self.folders.Ground, "Grass", x0, x1, t - 1.5, t, C.Grass, Enum.Material.Grass)
	box(self.folders.Ground, "Dirt", x0, x1, -40, t - 1.5, C.Dirt, Enum.Material.Ground)
end

function Builder:brick(x: number, y: number)
	local p = newPart(self.folders.Blocks, {
		Name = "Brick",
		Size = Vector3.new(4, 4, 4),
		Position = Vector3.new(x, y, 0),
		Color = C.Brick,
		Material = Enum.Material.Brick,
	})
	return p
end

-- A "!" block. Bonk it from below for a reward ("Coin" or "Speed").
function Builder:mystery(x: number, y: number, reward: string)
	local p = newPart(self.folders.Blocks, {
		Name = "MysteryBlock",
		Size = Vector3.new(4, 4, 4),
		Position = Vector3.new(x, y, 0),
		Color = C.Mystery,
		Material = Enum.Material.SmoothPlastic,
	})
	addLabel(p, "!", C.White, Color3.fromRGB(160, 90, 0))
	tag(p, "MysteryBlock", { Reward = reward })
	return p
end

function Builder:coin(x: number, y: number)
	self.coinCount += 1
	local p = newPart(self.folders.Coins, {
		Name = "Coin" .. self.coinCount,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 2.2, 2.2),
		CFrame = CFrame.new(x, y, 0) * CFrame.Angles(0, math.rad(90), 0),
		Color = C.Coin,
		Material = Enum.Material.Metal,
		Reflectance = 0.15,
		CanCollide = false,
		CanTouch = false,
		CastShadow = false,
	})
	tag(p, "Coin", { CoinId = self.coinCount })
	return p
end

function Builder:coinRow(x0: number, x1: number, y: number, step: number?)
	local s = step or 3
	for x = x0, x1, s do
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

-- A chunky stone tower to hop over.
function Builder:pillar(x: number, height: number, width: number?)
	local w = width or 5
	box(self.folders.Blocks, "Pillar", x - w / 2, x + w / 2, 0, height - 1, C.Stone, Enum.Material.Cobblestone, 7)
	box(
		self.folders.Blocks,
		"PillarCap",
		x - w / 2 - 0.5,
		x + w / 2 + 0.5,
		height - 1,
		height,
		C.StoneDark,
		Enum.Material.Slate,
		8
	)
end

-- Staircase of `steps` steps starting at x0. dir = 1 goes up to the right, -1 goes down.
function Builder:stairs(x0: number, steps: number, dir: number, stepW: number, stepH: number)
	for i = 0, steps - 1 do
		local h = dir == 1 and (i + 1) * stepH or (steps - i) * stepH
		box(self.folders.Blocks, "Step", x0 + i * stepW, x0 + (i + 1) * stepW, 0, h, C.Brick, Enum.Material.Brick)
	end
end

function Builder:spring(x: number, groundY: number?)
	local y = groundY or 0
	box(self.folders.Movers, "SpringBase", x - 2.2, x + 2.2, y, y + 0.6, C.Metal, Enum.Material.DiamondPlate, 4.4)
	newPart(self.folders.Movers, {
		Name = "SpringCoil",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 2, 2),
		CFrame = CFrame.new(x, y + 1.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(200, 200, 210),
		Material = Enum.Material.Metal,
		CanCollide = false,
	})
	local pad = box(
		self.folders.Movers,
		"SpringPad",
		x - 2,
		x + 2,
		y + 1.8,
		y + 2.4,
		C.SpringPad,
		Enum.Material.SmoothPlastic,
		4
	)
	tag(pad, "Spring", { Power = 0 }) -- 0 = use Config.SPRING_POWER
	return pad
end

-- A row of spikes on the ground between x0 and x1. Touching them sends you back to the checkpoint.
function Builder:spikes(x0: number, x1: number, y: number?)
	local base = y or 0
	local count = math.max(1, math.floor((x1 - x0) / 2))
	local w = (x1 - x0) / count
	for i = 0, count - 1 do
		local a, b = triangle(
			self.folders.Hazards,
			"Spike",
			x0 + i * w,
			x0 + (i + 1) * w,
			base,
			base + 2.2,
			4,
			0,
			C.Metal,
			Enum.Material.Metal
		)
		a.CanCollide = false
		b.CanCollide = false
	end
	local hitbox = box(self.folders.Hazards, "SpikeHitbox", x0 + 0.4, x1 - 0.4, base, base + 1.4, C.Metal, nil, 4)
	hitbox.Transparency = 1
	hitbox.CanCollide = false
	tag(hitbox, "Hazard", { DeathMessage = "Ouch! Spikes!" })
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
		Position = Vector3.new(x, y - 0.75, 0),
		Color = C.Platform,
		Material = Enum.Material.SmoothPlastic,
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
		Position = Vector3.new(x, y - 0.8, 0),
		Color = C.Crumbly,
		Material = Enum.Material.Sandstone,
	})
	tag(p, "FallingPlatform")
	return p
end

-- A block with a spinning arm of fireballs around it.
function Builder:fireBar(x: number, y: number, balls: number, speed: number, startAngle: number)
	local p = newPart(self.folders.Hazards, {
		Name = "FireBarBlock",
		Size = Vector3.new(4, 4, 4),
		Position = Vector3.new(x, y, 0),
		Color = C.StoneDark,
		Material = Enum.Material.Basalt,
	})
	tag(p, "FireBar", { Balls = balls, Speed = speed, StartAngle = startAngle })
	return p
end

-- A grumpy crab that scuttles between minX and maxX. Stomp it from above!
function Builder:crab(minX: number, maxX: number, groundY: number?, speed: number?)
	local y = (groundY or 0) + 1.3
	local model = Instance.new("Model")
	model.Name = "Crab"

	local function piece(name: string, size: Vector3, offset: Vector3, color: Color3, ball: boolean?)
		local p = newPart(model, {
			Name = name,
			Size = size,
			Position = Vector3.new(minX, y, 0) + offset,
			Color = color,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		})
		if ball then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = p
		end
		return p
	end

	local body = piece("Body", Vector3.new(4.2, 2.4, 3), Vector3.zero, C.Crab, true)
	piece("ClawL", Vector3.new(1.6, 1.3, 1.2), Vector3.new(-2.5, 0.5, 0.6), C.Crab, true)
	piece("ClawR", Vector3.new(1.6, 1.3, 1.2), Vector3.new(2.5, 0.5, 0.6), C.Crab, true)
	piece("StalkL", Vector3.new(0.25, 1, 0.25), Vector3.new(-0.8, 1.4, 0.6), C.Crab)
	piece("StalkR", Vector3.new(0.25, 1, 0.25), Vector3.new(0.8, 1.4, 0.6), C.Crab)
	piece("EyeL", Vector3.new(0.9, 0.9, 0.9), Vector3.new(-0.8, 2.1, 0.6), C.White, true)
	piece("EyeR", Vector3.new(0.9, 0.9, 0.9), Vector3.new(0.8, 2.1, 0.6), C.White, true)
	piece("PupilL", Vector3.new(0.45, 0.45, 0.45), Vector3.new(-0.8, 2.1, 1.0), C.Black, true)
	piece("PupilR", Vector3.new(0.45, 0.45, 0.45), Vector3.new(0.8, 2.1, 1.0), C.Black, true)
	for i, lx in { -1.5, -0.6, 0.6, 1.5 } do
		piece("Leg" .. i, Vector3.new(0.3, 1, 0.3), Vector3.new(lx, -1.1, 0.4), Color3.fromRGB(190, 60, 40))
	end

	model.PrimaryPart = body
	model.Parent = self.folders.Enemies
	tag(model, "Crab", {
		MinX = minX,
		MaxX = maxX,
		Speed = speed or 7,
		BaseY = y,
		HalfWidth = 2.1,
		HalfHeight = 1.2,
	})
	return model
end

function Builder:sign(x: number, text: string, y: number?, width: number?)
	local w = width or 14
	local top = y or 9
	box(self.folders.Scenery, "SignPost", x - 0.4, x + 0.4, 0, top - 3, C.Wood, Enum.Material.Wood, 0.8, -4.2)
	local board = box(
		self.folders.Scenery,
		"SignBoard",
		x - w / 2,
		x + w / 2,
		top - 4,
		top,
		C.Wood,
		Enum.Material.WoodPlanks,
		0.6,
		-3.8
	)
	board.CanCollide = false
	addLabel(board, text, C.White, Color3.fromRGB(60, 30, 10))
end

-- A checkpoint flag. Reaching it moves your respawn point here.
function Builder:checkpoint(x: number)
	local index = #self.checkpoints + 1
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Checkpoint" .. index
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 0.4, 6)
	spawn.Position = Vector3.new(x, 0, 0)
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
			CFrame = CFrame.new(x, 8, -3.5) * CFrame.Angles(0, 0, math.rad(90)),
			Color = C.White,
			Material = Enum.Material.Metal,
		})
		local flag = newPart(self.folders.Checkpoints, {
			Name = "Flag" .. index,
			Size = Vector3.new(5, 3.2, 0.2),
			Position = Vector3.new(x + 2.8, 14, -3.5),
			Color = Color3.fromRGB(220, 60, 60),
			Material = Enum.Material.Fabric,
			CanCollide = false,
		})
		addLabel(flag, "CP", C.White)
		spawn:SetAttribute("Flag", flag.Name)

		local trigger = box(self.folders.Checkpoints, "CheckpointTrigger", x - 2, x + 2, -10, 60, C.White, nil, 12)
		trigger.Transparency = 1
		trigger.CanCollide = false
		tag(trigger, "CheckpointTrigger", { Index = index })
	end
	return spawn
end

--------------------------------------------------------------------------------
-- Scenery
--------------------------------------------------------------------------------

function Builder:building(
	x: number,
	z: number,
	w: number,
	h: number,
	d: number,
	color: Color3,
	rng: Random,
	tilt: number?
)
	local cf = CFrame.new(x, h / 2 - 1, z) * CFrame.Angles(0, 0, math.rad(tilt or 0))
	local b = newPart(self.folders.Scenery, {
		Name = "Building",
		Size = Vector3.new(w, h, d),
		CFrame = cf,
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
			local lit = rng:NextNumber() < 0.35
			win.BackgroundColor3 = lit and C.Window or Color3.fromRGB(70, 90, 120)
			win.Parent = gui
		end
	end
	return b
end

function Builder:tree(x: number, z: number, scale: number)
	newPart(self.folders.Scenery, {
		Name = "Trunk",
		Size = Vector3.new(1.4, 6, 1.4) * scale,
		Position = Vector3.new(x, -1 + 3 * scale, z),
		Color = C.Wood,
		Material = Enum.Material.Wood,
		CanCollide = false,
		CanQuery = false,
	})
	ellipsoid(
		self.folders.Scenery,
		"Leaves",
		Vector3.new(7, 6, 7) * scale,
		CFrame.new(x, -1 + 8 * scale, z),
		C.Leaves,
		Enum.Material.Grass
	)
end

function Builder:cloud(x: number, y: number, z: number, rng: Random)
	for i = 1, 4 do
		local s = rng:NextNumber(6, 11)
		ellipsoid(
			self.folders.Scenery,
			"Cloud",
			Vector3.new(s * 1.6, s, s),
			CFrame.new(x + (i - 2.5) * 6, y + rng:NextNumber(-2, 2), z),
			C.Cloud
		)
	end
end

function Builder:house(x: number)
	local f = self.folders.Home
	local z0, z1 = -26, -6
	local zc = (z0 + z1) / 2
	local depth = z1 - z0

	box(f, "HouseWalls", x - 15, x + 15, 0, 18, C.HouseWall, Enum.Material.SmoothPlastic, depth, zc)
	triangle(f, "Roof", x - 17, x + 17, 18, 30, depth + 2, zc, C.Roof, Enum.Material.Slate)
	box(f, "Chimney", x + 7, x + 10, 22, 33, C.Brick, Enum.Material.Brick, 3, zc - 3)

	local door = box(f, "Door", x - 2.5, x + 2.5, 0, 8.5, C.Door, Enum.Material.Wood, 0.4, z1 + 0.2)
	door.CanCollide = false
	newPart(f, {
		Name = "DoorKnob",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.6, 0.6, 0.6),
		Position = Vector3.new(x + 1.6, 4.2, z1 + 0.5),
		Color = C.Mystery,
		Material = Enum.Material.Metal,
		CanCollide = false,
	})
	for _, wx in { x - 9, x + 9 } do
		box(f, "WindowFrame", wx - 2.6, wx + 2.6, 8.4, 13.6, C.White, Enum.Material.SmoothPlastic, 0.3, z1 + 0.15)
		local win = box(f, "Window", wx - 2.1, wx + 2.1, 8.9, 13.1, C.Window, Enum.Material.Neon, 0.3, z1 + 0.25)
		win.CanCollide = false
	end
	local homeSign = box(f, "HomeSign", x - 5, x + 5, 10, 13, C.Wood, Enum.Material.WoodPlanks, 0.3, z1 + 0.2)
	addLabel(homeSign, "HOME", C.White, Color3.fromRGB(80, 40, 10))

	-- Welcome mat in the lane, and the invisible finish trigger
	local mat = box(f, "WelcomeMat", x - 3, x + 3, 0, 0.12, Color3.fromRGB(60, 160, 80), Enum.Material.Fabric, 6)
	mat.CanCollide = false
	local goal = box(f, "GoalTrigger", x - 5, x + 5, -5, 40, C.White, nil, 12)
	goal.Transparency = 1
	goal.CanCollide = false
	tag(goal, "Goal")

	-- Picket fence behind the lane
	for fx = x - 30, x - 18, 2 do
		box(f, "Picket", fx - 0.4, fx + 0.4, 0, 3, C.White, Enum.Material.Wood, 0.4, -5.5).CanCollide = false
	end
	box(f, "FenceRail", x - 30.4, x - 17.6, 1.6, 2.2, C.White, Enum.Material.Wood, 0.3, -5.7).CanCollide = false

	-- Mailbox
	box(f, "MailboxPost", x - 23.3, x - 22.7, 0, 3.5, C.Wood, Enum.Material.Wood, 0.6, -4.5).CanCollide = false
	box(f, "Mailbox", x - 24, x - 22, 3.5, 5, Color3.fromRGB(40, 90, 200), Enum.Material.Metal, 1.4, -4.5).CanCollide =
		false

	-- Sparkles so the finish is easy to spot
	local sparkle = Instance.new("Sparkles")
	sparkle.SparkleColor = C.Window
	sparkle.Parent = mat
	return door
end

--------------------------------------------------------------------------------
-- The course
--------------------------------------------------------------------------------

function LevelBuilder.build(): {
	root: Folder,
	checkpoints: { SpawnLocation },
	goal: BasePart,
	startX: number,
	goalX: number,
}
	local old = Workspace:FindFirstChild("KaijuDashLevel")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "KaijuDashLevel"

	local b = Builder.new(root)
	local rng = Random.new(20261217)

	-- Lava under the whole lane, and the street the kaiju stomps along behind it
	local lava =
		box(b.folders.Hazards, "Lava", LEVEL_MIN_X, LEVEL_MAX_X, -14, -10, C.Lava, Enum.Material.Neon, LANE_DEPTH + 1)
	tag(lava, "Hazard", { DeathMessage = "You fell into the lava!" })
	box(b.folders.Ground, "Street", LEVEL_MIN_X, LEVEL_MAX_X, -40, -1, C.Street, Enum.Material.Asphalt, 40, -26)
	box(
		b.folders.Ground,
		"CityGround",
		LEVEL_MIN_X,
		LEVEL_MAX_X,
		-40,
		-1,
		Color3.fromRGB(150, 150, 150),
		Enum.Material.Concrete,
		100,
		-96
	)
	for x = LEVEL_MIN_X + 6, LEVEL_MAX_X - 6, 14 do
		local line =
			box(b.folders.Scenery, "RoadLine", x - 3, x + 3, -1, -0.92, C.Line, Enum.Material.SmoothPlastic, 0.6, -36)
		line.CanCollide = false
	end
	-- Invisible walls at both ends
	for _, wx in { -126, 1001 } do
		local wall = box(b.folders.Ground, "BoundaryWall", wx - 1, wx + 1, -10, 120, C.White, nil, 30)
		wall.Transparency = 1
	end

	---------------------------------------------------------------- 0) Start
	b:ground(-125, 70)
	b:checkpoint(0) -- checkpoint 1 = the start
	b:sign(-14, "A KAIJU IS LOOSE!", 10, 16)
	b:sign(16, "RUN HOME  >>>", 9, 14)
	b:coinRow(30, 54, 3)

	---------------------------------------------------------------- 1) Blocks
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

	---------------------------------------------------------------- 2) Pits
	b:ground(150, 170)
	b:coinArc(168, 178, 3, 5, 4)
	b:ground(176, 196)
	b:coinArc(193, 207, 3, 6, 5)
	b:ground(204, 222)
	b:coinArc(219, 235, 3, 7, 5)
	b:sign(210, "MIND THE GAPS", 9, 12)

	---------------------------------------------------------------- 3) Staircases over a pit
	b:ground(232, 260)
	b:stairs(236, 5, 1, 4, 2.5)
	box(b.folders.Blocks, "StairTop", 256, 260, 0, 12.5, C.Brick, Enum.Material.Brick)
	b:coinArc(258, 270, 14, 4, 4)
	b:ground(268, 470)
	b:stairs(268, 5, -1, 4, 2.5)

	---------------------------------------------------------------- 4) Crabs and spikes
	b:checkpoint(300)
	b:crab(310, 340, 0, 7)
	b:crab(352, 384, 0, 9)
	-- A high brick ceiling with a "!" block: you can still jump over the crab underneath it
	b:brick(358, 12)
	b:brick(362, 12)
	b:mystery(366, 12, "Coin")
	b:brick(370, 12)
	b:brick(374, 12)
	b:coinRow(358, 374, 5, 4)
	b:spikes(395, 403)
	b:coinArc(392, 406, 4, 6, 5)

	---------------------------------------------------------------- 5) Spring over a tall wall
	b:sign(420, "BOING!", 8, 8)
	b:spring(430)
	box(b.folders.Blocks, "TallWall", 440, 446, 0, 22, C.Stone, Enum.Material.Cobblestone, 8)
	box(b.folders.Blocks, "TallWallCap", 439.5, 446.5, 22, 23, C.StoneDark, Enum.Material.Slate, 9)
	b:coinRow(431, 431, 12)
	b:coinRow(431, 431, 20)
	b:coinRow(435, 445, 30, 5)

	---------------------------------------------------------------- 6) Moving platforms over lava
	b:movingPlatform(482, 2, 8, "X", 6, 3.2, 0)
	b:movingPlatform(506, 4, 8, "Y", 4, 2.6, 1.5)
	b:movingPlatform(530, 3, 8, "X", 6, 3.0, 3)
	b:coinRow(482, 482, 6)
	b:coinRow(506, 506, 12)
	b:coinRow(530, 530, 7)
	b:ground(548, 575)

	---------------------------------------------------------------- 7) Crumbling bridge
	b:sign(560, "DON'T STOP!", 9, 12)
	for _, px in { 582, 594, 606, 618, 630 } do
		b:fallingPlatform(px, 0, 6)
		b:coin(px, 4)
	end
	b:ground(638, 840)

	---------------------------------------------------------------- 8) Fire bars
	b:checkpoint(650)
	b:fireBar(682, 2, 5, 1.7, 0)
	b:fireBar(722, 13, 6, -1.5, math.pi)
	b:coinRow(700, 712, 3)
	b:spikes(742, 750)
	b:coinArc(739, 753, 4, 6, 5)

	---------------------------------------------------------------- 9) Final sprint home
	b:mystery(772, 9, "Speed")
	b:pillar(792, 4, 4)
	b:pillar(814, 6, 4)
	b:coinArc(833, 857, 3, 8, 6)
	b:ground(850, 1000)
	b:sign(870, "ALMOST HOME!", 9, 12)
	b:house(HOUSE_X)

	---------------------------------------------------------------- Scenery
	-- City skyline behind the street. Near the start the kaiju has already wrecked a few blocks.
	local palette = {
		Color3.fromRGB(150, 160, 180),
		Color3.fromRGB(120, 130, 155),
		Color3.fromRGB(175, 165, 150),
		Color3.fromRGB(110, 115, 130),
		Color3.fromRGB(160, 140, 130),
	}
	local x = LEVEL_MIN_X + 10
	while x < LEVEL_MAX_X - 120 do
		local w = rng:NextInteger(14, 26)
		local h = rng:NextInteger(26, 80)
		local wrecked = x < -10
		local z = -66 - rng:NextInteger(0, 30)
		if x < HOUSE_X - 60 or x > HOUSE_X + 60 then
			b:building(
				x + w / 2,
				z,
				w,
				wrecked and h * 0.55 or h,
				16,
				palette[rng:NextInteger(1, #palette)],
				rng,
				wrecked and rng:NextNumber(-12, 12) or 0
			)
		end
		x += w + rng:NextInteger(3, 10)
	end
	-- Rubble from the kaiju's rampage
	for _ = 1, 14 do
		local s = rng:NextNumber(2, 6)
		newPart(b.folders.Scenery, {
			Name = "Rubble",
			Size = Vector3.new(s, s * 0.7, s),
			CFrame = CFrame.new(rng:NextNumber(-180, -20), -1 + s * 0.3, rng:NextNumber(-60, -44))
				* CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), rng:NextNumber(0, 1)),
			Color = Color3.fromRGB(130, 130, 140),
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CanQuery = false,
		})
	end
	for tx = -100, 980, 34 do
		b:tree(tx + rng:NextNumber(-6, 6), -46 - rng:NextNumber(0, 4), rng:NextNumber(0.9, 1.4))
	end
	for cx = -150, 1050, 85 do
		b:cloud(cx + rng:NextNumber(-20, 20), rng:NextNumber(62, 80), -110, rng)
	end

	root:SetAttribute("StartX", 0)
	root:SetAttribute("GoalX", HOUSE_X)
	root:SetAttribute("CoinCount", b.coinCount)
	root.Parent = Workspace

	local goal = b.folders.Home:FindFirstChild("GoalTrigger") :: BasePart
	return {
		root = root,
		checkpoints = b.checkpoints,
		goal = goal,
		startX = 0,
		goalX = HOUSE_X,
	}
end

return LevelBuilder
