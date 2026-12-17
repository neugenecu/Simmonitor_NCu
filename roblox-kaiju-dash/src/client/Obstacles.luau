-- Obstacles
-- Brings the tagged course pieces to life for this player: spinning coins, "!" blocks, springs,
-- moving and crumbling platforms, fire bars, patrolling critters, lava geysers, falling icicles and
-- deadly hazards.
--
-- Everything here runs on the client, so each player has their own critters to stomp and their own
-- platforms to crumble. Moving things are driven by the shared server clock so they stay in sync.
-- Only things near the player are animated, so the levels you are not playing cost nothing.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("KaijuDash"):WaitForChild("Config"))

local USED_BLOCK = Color3.fromRGB(130, 96, 64)
local FIRE = Color3.fromRGB(255, 120, 30)
local FIRE_LIGHT = Color3.fromRGB(255, 200, 60)
local LAVA = Color3.fromRGB(255, 110, 30)

-- Only things this close to the player (in studs along the lane) are animated and checked
local ACTIVE_RANGE = 260

local GEYSER_WARN = 0.8 -- seconds of bubbling before a geyser erupts
local ICICLE_TRIGGER = 6 -- an icicle lets go when the player gets this close
local ICICLE_SHAKE = 0.35 -- seconds it wobbles before dropping
local ICICLE_GRAVITY = 170

export type Callbacks = {
	onDeath: (reason: string) -> (),
	onCoin: (kind: string, id: number) -> (),
	onBoost: () -> (),
	onSpring: () -> (),
	onStomp: () -> (),
	onBonk: ((block: BasePart) -> ())?,
	onCrumble: ((platform: BasePart) -> ())?,
	onGeyser: ((vent: BasePart) -> ())?,
	onIcicle: ((icicle: BasePart, landed: boolean) -> ())?,
}

export type PlayerInfo = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	alive: boolean,
}

local Obstacles = {}
Obstacles.__index = Obstacles

local function watchTag(tagName: string, callback: (Instance) -> ())
	for _, inst in CollectionService:GetTagged(tagName) do
		task.spawn(callback, inst)
	end
	CollectionService:GetInstanceAddedSignal(tagName):Connect(callback)
end

function Obstacles.new(localFolder: Instance, callbacks: Callbacks)
	local self = setmetatable({}, Obstacles)
	self.callbacks = callbacks
	self.localFolder = localFolder
	self.coins = {} :: { any }
	self.coinByPart = {} :: { [BasePart]: any }
	self.blocks = {} :: { any }
	self.springs = {} :: { [BasePart]: boolean }
	self.platforms = {} :: { any }
	self.platformByPart = {} :: { [BasePart]: any }
	self.falling = {} :: { any }
	self.fallingByPart = {} :: { [BasePart]: any }
	self.fireBars = {} :: { any }
	self.crabs = {} :: { any }
	self.geysers = {} :: { any }
	self.icicles = {} :: { any }
	self.touchables = {} :: { BasePart }
	self.overlapParams = OverlapParams.new()
	self.overlapParams.FilterType = Enum.RaycastFilterType.Include
	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.springCooldown = 0
	self.focusX = 0

	local function addTouchable(part: BasePart)
		table.insert(self.touchables, part)
		self.overlapParams.FilterDescendantsInstances = self.touchables
	end

	watchTag("Coin", function(inst)
		local part = inst :: BasePart
		local coin = {
			part = part,
			id = part:GetAttribute("CoinId"),
			position = part.Position,
			x = part.Position.X,
			collected = false,
			phase = part.Position.X * 0.15,
		}
		table.insert(self.coins, coin)
		self.coinByPart[part] = coin
		addTouchable(part)
	end)

	watchTag("Hazard", function(inst)
		addTouchable(inst :: BasePart)
	end)

	watchTag("MysteryBlock", function(inst)
		local part = inst :: BasePart
		table.insert(self.blocks, {
			part = part,
			color = part.Color,
			origin = part.CFrame,
			used = false,
		})
	end)

	watchTag("Spring", function(inst)
		self.springs[inst :: BasePart] = true
	end)

	watchTag("MovingPlatform", function(inst)
		local part = inst :: BasePart
		local info = {
			part = part,
			origin = part:GetAttribute("Origin") or part.Position,
			axis = part:GetAttribute("Axis") == "Y" and Vector3.yAxis or Vector3.xAxis,
			distance = part:GetAttribute("Distance") or 6,
			period = part:GetAttribute("Period") or 3,
			phase = part:GetAttribute("Phase") or 0,
			delta = Vector3.zero,
		}
		table.insert(self.platforms, info)
		self.platformByPart[part] = info
	end)

	watchTag("FallingPlatform", function(inst)
		local part = inst :: BasePart
		local info = {
			part = part,
			origin = part.CFrame,
			transparency = part.Transparency,
			state = "Idle",
			timer = 0,
			fallSpeed = 0,
		}
		table.insert(self.falling, info)
		self.fallingByPart[part] = info
	end)

	watchTag("FireBar", function(inst)
		local block = inst :: BasePart
		local count = block:GetAttribute("Balls") or 5
		local color1 = block:GetAttribute("Color1") or FIRE_LIGHT
		local color2 = block:GetAttribute("Color2") or FIRE
		local balls = {}
		for i = 1, count do
			local ball = Instance.new("Part")
			ball.Name = "FireBarBall"
			ball.Shape = Enum.PartType.Ball
			ball.Size = Vector3.new(1.7, 1.7, 1.7)
			ball.Anchored = true
			ball.CanCollide = false
			ball.CanQuery = false
			ball.CanTouch = false
			ball.CastShadow = false
			ball.Material = Enum.Material.Neon
			ball.Color = i % 2 == 0 and color2 or color1
			ball.Parent = localFolder
			if i == count then
				local light = Instance.new("PointLight")
				light.Color = color2
				light.Range = 10
				light.Parent = ball
			end
			table.insert(balls, ball)
		end
		table.insert(self.fireBars, {
			block = block,
			balls = balls,
			speed = block:GetAttribute("Speed") or 1.5,
			start = block:GetAttribute("StartAngle") or 0,
			spacing = 1.7,
			cframes = table.create(count, CFrame.identity),
			message = block:GetAttribute("DeathMessage") or "Burned by a fire bar!",
		})
	end)

	watchTag("Crab", function(inst)
		local model = inst :: Model
		local parts = {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		local body = model.PrimaryPart or parts[1]
		table.insert(self.crabs, {
			model = model,
			parts = parts,
			color = body and body.Color or Color3.fromRGB(232, 78, 52),
			message = model:GetAttribute("DeathMessage") or "A crab pinched you!",
			minX = model:GetAttribute("MinX"),
			maxX = model:GetAttribute("MaxX"),
			speed = model:GetAttribute("Speed") or 7,
			baseY = model:GetAttribute("BaseY") or 1.3,
			halfW = model:GetAttribute("HalfWidth") or 2.1,
			halfH = model:GetAttribute("HalfHeight") or 1.2,
			alive = true,
			x = model:GetAttribute("MinX"),
		})
	end)

	watchTag("Geyser", function(inst)
		local vent = inst :: BasePart
		local baseY = vent.Position.Y + vent.Size.Y / 2
		-- The lava column only exists on this client and is resized every frame
		local column = Instance.new("Part")
		column.Name = "GeyserColumn"
		column.Shape = Enum.PartType.Cylinder
		column.Size = Vector3.new(0.2, 2.8, 2.8)
		column.CFrame = CFrame.new(vent.Position.X, baseY, vent.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		column.Anchored = true
		column.CanCollide = false
		column.CanQuery = false
		column.CanTouch = false
		column.CastShadow = false
		column.Material = Enum.Material.Neon
		column.Color = LAVA
		column.Transparency = 1
		column.Parent = localFolder
		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 80, 20))
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new(0.6, 0)
		sparks.Speed = NumberRange.new(8, 16)
		sparks.Lifetime = NumberRange.new(0.4, 0.9)
		sparks.SpreadAngle = Vector2.new(25, 25)
		sparks.Acceleration = Vector3.new(0, -40, 0)
		sparks.EmissionDirection = Enum.NormalId.Right -- the column's +X axis points up
		sparks.Rate = 0
		sparks.Parent = column
		table.insert(self.geysers, {
			vent = vent,
			x = vent.Position.X,
			z = vent.Position.Z,
			baseY = baseY,
			period = vent:GetAttribute("Period") or 3,
			active = vent:GetAttribute("Active") or 1.2,
			phase = vent:GetAttribute("Phase") or 0,
			height = vent:GetAttribute("Height") or 16,
			message = vent:GetAttribute("DeathMessage") or "A lava geyser got you!",
			column = column,
			sparks = sparks,
			top = baseY, -- current top of the lava, for the hit test
			erupting = false,
			visible = false,
		})
	end)

	watchTag("Icicle", function(inst)
		local part = inst :: BasePart
		table.insert(self.icicles, {
			part = part,
			origin = part.CFrame,
			transparency = part.Transparency,
			x = part.Position.X,
			state = "Idle",
			timer = 0,
			speed = 0,
			floorY = -20,
			message = part:GetAttribute("DeathMessage") or "An icicle fell on you!",
		})
	end)

	return self
end

--------------------------------------------------------------------------------
-- Resets
--------------------------------------------------------------------------------

local function setCrabVisible(crab: any, visible: boolean)
	for _, p in crab.parts do
		p.Transparency = visible and 0 or 1
	end
end

-- Called every time the player (re)spawns.
function Obstacles:resetLife()
	for _, crab in self.crabs do
		crab.alive = true
		setCrabVisible(crab, true)
	end
	for _, info in self.falling do
		info.state = "Idle"
		info.timer = 0
		info.fallSpeed = 0
		info.part.CFrame = info.origin
		info.part.Transparency = info.transparency
		info.part.CanCollide = true
	end
	for _, icicle in self.icicles do
		icicle.state = "Idle"
		icicle.timer = 0
		icicle.speed = 0
		icicle.part.CFrame = icicle.origin
		icicle.part.Transparency = icicle.transparency
	end
end

-- Called when a brand new run starts.
function Obstacles:resetRun()
	self:resetLife()
	for _, coin in self.coins do
		coin.collected = false
		coin.part.Transparency = 0
	end
	for _, block in self.blocks do
		block.used = false
		block.part.Color = block.color
		block.part.CFrame = block.origin
		local gui = block.part:FindFirstChildOfClass("SurfaceGui")
		if gui then
			gui.Enabled = true
		end
	end
end

local function checkpointFolder(levelIndex: number): Instance?
	local levels = Workspace:FindFirstChild("KaijuDashLevels")
	local level = levels and levels:FindFirstChild("Level" .. levelIndex)
	return level and level:FindFirstChild("Checkpoints")
end

function Obstacles:markCheckpoint(levelIndex: number, index: number)
	local folder = checkpointFolder(levelIndex)
	if not folder then
		return
	end
	local flag = folder:FindFirstChild("Flag" .. index)
	if flag and flag:IsA("BasePart") then
		flag.Color = Color3.fromRGB(80, 220, 100)
	end
	local spawn = folder:FindFirstChild("Checkpoint" .. index)
	if spawn and spawn:IsA("BasePart") then
		spawn.Color = Color3.fromRGB(80, 200, 255)
	end
end

function Obstacles:resetCheckpointColors()
	local levels = Workspace:FindFirstChild("KaijuDashLevels")
	if not levels then
		return
	end
	for _, level in levels:GetChildren() do
		local folder = level:FindFirstChild("Checkpoints")
		if folder then
			for _, child in folder:GetChildren() do
				if child:IsA("BasePart") then
					if child.Name:match("^Flag") then
						child.Color = Color3.fromRGB(220, 60, 60)
					elseif child.Name:match("^Checkpoint%d") and child.Name ~= "Checkpoint1" then
						child.Color = Color3.fromRGB(200, 200, 200)
					end
				end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Little effects
--------------------------------------------------------------------------------

function Obstacles:_popCoin(position: Vector3)
	local coin = Instance.new("Part")
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = Vector3.new(0.4, 2.2, 2.2)
	coin.Anchored = true
	coin.CanCollide = false
	coin.CanQuery = false
	coin.CanTouch = false
	coin.Color = Color3.fromRGB(255, 208, 48)
	coin.Material = Enum.Material.Metal
	coin.CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(90), 0)
	coin.Parent = self.localFolder
	local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(coin, info, {
		CFrame = CFrame.new(position + Vector3.new(0, 5, 0)) * CFrame.Angles(0, math.rad(90 + 720), 0),
		Transparency = 1,
	}):Play()
	task.delay(0.6, function()
		coin:Destroy()
	end)
end

function Obstacles:_poof(position: Vector3, color: Color3)
	for _ = 1, 6 do
		local bit = Instance.new("Part")
		bit.Size = Vector3.new(0.6, 0.6, 0.6)
		bit.Anchored = true
		bit.CanCollide = false
		bit.CanQuery = false
		bit.CanTouch = false
		bit.Color = color
		bit.Material = Enum.Material.SmoothPlastic
		bit.Position = position
		bit.Parent = self.localFolder
		local dir = Vector3.new(math.random() * 2 - 1, math.random() * 1.5, math.random() * 2 - 1).Unit
		TweenService:Create(
			bit,
			TweenInfo.new(0.45),
			{ Position = position + dir * 3, Transparency = 1, Size = Vector3.new(0.1, 0.1, 0.1) }
		):Play()
		task.delay(0.5, function()
			bit:Destroy()
		end)
	end
end

--------------------------------------------------------------------------------
-- Per-frame update
--------------------------------------------------------------------------------

function Obstacles:_near(x: number): boolean
	return math.abs(x - self.focusX) < ACTIVE_RANGE
end

-- Animates everything that moves near focusX (normally the player). Runs before physics every frame.
function Obstacles:animate(dt: number, serverTime: number, info: PlayerInfo?, focusX: number?)
	if focusX then
		self.focusX = focusX
	end

	-- Spinning coins
	local coinParts, coinCFrames = {}, {}
	for _, coin in self.coins do
		if not coin.collected and self:_near(coin.x) then
			table.insert(coinParts, coin.part)
			table.insert(
				coinCFrames,
				CFrame.new(coin.position + Vector3.new(0, math.sin(serverTime * 3 + coin.phase) * 0.25, 0))
					* CFrame.Angles(0, serverTime * 3 + coin.phase, 0)
					* CFrame.Angles(0, math.rad(90), 0)
			)
		end
	end
	if #coinParts > 0 then
		Workspace:BulkMoveTo(coinParts, coinCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	-- Moving platforms
	for _, p in self.platforms do
		if not self:_near(p.origin.X) then
			p.delta = Vector3.zero
			continue
		end
		local w = 2 * math.pi / p.period
		local offset = math.sin(serverTime * w + p.phase) * p.distance
		local newPos = p.origin + p.axis * offset
		p.delta = newPos - p.part.Position
		p.part.CFrame = CFrame.new(newPos)
	end

	-- Fire bars
	for _, bar in self.fireBars do
		if not self:_near(bar.block.Position.X) then
			bar.dir = nil
			continue
		end
		local angle = bar.start + serverTime * bar.speed
		local dir = Vector3.new(math.cos(angle), math.sin(angle), 0)
		local pivot = bar.block.Position
		for i = 1, #bar.balls do
			bar.cframes[i] = CFrame.new(pivot + dir * (i * bar.spacing) + Vector3.new(0, 0, 2.2))
		end
		bar.dir = dir
		Workspace:BulkMoveTo(bar.balls, bar.cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	-- Critters scuttle back and forth
	for _, crab in self.crabs do
		if not self:_near(crab.minX) then
			continue
		end
		local range = math.max(0.1, crab.maxX - crab.minX)
		local travel = (serverTime * crab.speed) % (2 * range)
		crab.x = crab.minX + (travel <= range and travel or 2 * range - travel)
		if crab.alive then
			local wobble = math.sin(serverTime * 14) * 0.06
			crab.model:PivotTo(
				CFrame.new(crab.x, crab.baseY + math.abs(math.sin(serverTime * 14)) * 0.15, 0)
					* CFrame.Angles(0, 0, wobble)
			)
		end
	end

	-- Crumbling platforms
	for _, f in self.falling do
		if f.state == "Shaking" then
			f.timer += dt
			local jiggle = Vector3.new((math.random() - 0.5) * 0.3, (math.random() - 0.5) * 0.15, 0)
			f.part.CFrame = f.origin + jiggle
			if f.timer >= Config.FALLING_PLATFORM_DELAY then
				f.state = "Falling"
				f.timer = 0
				f.part.CanCollide = false
			end
		elseif f.state == "Falling" then
			f.timer += dt
			f.fallSpeed += 80 * dt
			f.part.CFrame = f.part.CFrame - Vector3.new(0, f.fallSpeed * dt, 0)
			f.part.Transparency = math.min(1, f.transparency + f.timer / 1.2)
			if f.timer > 1.2 then
				f.state = "Gone"
			end
		end
	end

	-- Lava geysers: bubble, erupt, sink back down
	for _, g in self.geysers do
		if not self:_near(g.x) then
			if g.visible then
				g.visible = false
				g.erupting = false
				g.top = g.baseY
				g.column.Transparency = 1
				g.sparks.Rate = 0
			end
			continue
		end
		local t = (serverTime + g.phase) % g.period
		local erupting = t < g.active
		local h = 0
		if erupting then
			-- shoot up fast, hold, then drop back in the last 0.2s
			local rise = math.clamp(t / 0.15, 0, 1)
			local fall = math.clamp((g.active - t) / 0.2, 0, 1)
			h = g.height * math.min(rise, fall) + math.sin(serverTime * 30) * 0.3
		elseif t > g.period - GEYSER_WARN then
			h = 0.6 + math.abs(math.sin(serverTime * 18)) * 0.8 -- warning bubbles
		end
		if erupting and not g.erupting and self.callbacks.onGeyser then
			self.callbacks.onGeyser(g.vent)
		end
		g.erupting = erupting
		g.top = g.baseY + math.max(h, 0)
		if h > 0.05 then
			local width = erupting and 2.8 or 2.2
			g.column.Size = Vector3.new(h, width, width)
			g.column.CFrame = CFrame.new(g.x, g.baseY + h / 2, g.z) * CFrame.Angles(0, 0, math.rad(90))
			g.column.Transparency = erupting and 0.05 or 0.25
			g.visible = true
		else
			g.column.Transparency = 1
		end
		g.sparks.Rate = erupting and 45 or 0
	end

	-- Icicles: shake, then drop and shatter
	for _, icicle in self.icicles do
		if icicle.state == "Shaking" then
			icicle.timer += dt
			icicle.part.CFrame = icicle.origin + Vector3.new((math.random() - 0.5) * 0.25, 0, 0)
			if icicle.timer >= ICICLE_SHAKE then
				icicle.state = "Falling"
				icicle.part.CFrame = icicle.origin
				icicle.speed = 0
			end
		elseif icicle.state == "Falling" then
			icicle.speed += ICICLE_GRAVITY * dt
			local nextCFrame = icicle.part.CFrame - Vector3.new(0, icicle.speed * dt, 0)
			if nextCFrame.Position.Y - icicle.part.Size.Y / 2 <= icicle.floorY then
				icicle.state = "Gone"
				icicle.part.Transparency = 1
				self:_poof(Vector3.new(icicle.x, icicle.floorY + 0.5, icicle.origin.Position.Z), icicle.part.Color)
				if self.callbacks.onIcicle then
					self.callbacks.onIcicle(icicle.part, true)
				end
			else
				icicle.part.CFrame = nextCFrame
			end
		end
	end

	-- Carry the player along with the platform they stand on
	if info and info.alive then
		local floor = self:_floorPart(info)
		local platform = floor and self.platformByPart[floor]
		if platform and platform.delta.Magnitude < 2 then
			info.root.CFrame = info.root.CFrame + platform.delta
		end
	end
end

function Obstacles:_floorPart(info: PlayerInfo): BasePart?
	self.rayParams.FilterDescendantsInstances = { info.character, self.localFolder }
	local reach = info.humanoid.HipHeight + info.root.Size.Y / 2 + 0.7
	for _, dx in { 0, -0.8, 0.8 } do
		local result =
			Workspace:Raycast(info.root.Position + Vector3.new(dx, 0, 0), Vector3.new(0, -reach, 0), self.rayParams)
		if result and result.Instance:IsA("BasePart") then
			return result.Instance
		end
	end
	return nil
end

-- The y of the first solid thing below a point (where an icicle smashes)
function Obstacles:_groundBelow(from: Vector3, character: Model): number
	self.rayParams.FilterDescendantsInstances = { character, self.localFolder }
	local result = Workspace:Raycast(from, Vector3.new(0, -200, 0), self.rayParams)
	return result and result.Position.Y or -20
end

-- Checks what the player is touching. Runs every frame while they are alive.
function Obstacles:checkPlayer(dt: number, info: PlayerInfo)
	local root = info.root
	local pos = root.Position
	local vel = root.AssemblyLinearVelocity
	local feetY = pos.Y - (info.humanoid.HipHeight + root.Size.Y / 2)
	local headY = pos.Y + 2.4
	self.springCooldown -= dt

	-- Coins and hazards (overlap test around the character)
	local touching = Workspace:GetPartBoundsInBox(
		CFrame.new(pos + Vector3.new(0, -0.4, 0)),
		Vector3.new(2.6, 5.6, 3),
		self.overlapParams
	)
	for _, part in touching do
		local coin = self.coinByPart[part]
		if coin then
			if not coin.collected then
				coin.collected = true
				part.Transparency = 1
				self:_poof(coin.position, Color3.fromRGB(255, 220, 60))
				self.callbacks.onCoin("Coin", coin.id)
			end
		elseif CollectionService:HasTag(part, "Hazard") then
			self.callbacks.onDeath(part:GetAttribute("DeathMessage") or "Ouch!")
			return
		end
	end

	-- What are we standing on?
	local floor = self:_floorPart(info)
	if floor then
		if self.springs[floor] and self.springCooldown <= 0 then
			self.springCooldown = 0.3
			info.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			root.AssemblyLinearVelocity = Vector3.new(vel.X, Config.SPRING_POWER, 0)
			local origin = floor.CFrame
			floor.CFrame = origin - Vector3.new(0, 0.5, 0)
			task.delay(0.12, function()
				floor.CFrame = origin
			end)
			self.callbacks.onSpring()
		end
		local f = self.fallingByPart[floor]
		if f and f.state == "Idle" then
			f.state = "Shaking"
			f.timer = 0
			if self.callbacks.onCrumble then
				self.callbacks.onCrumble(floor)
			end
		end
	end

	-- Bonk "!" blocks from underneath
	if vel.Y > -2 and info.humanoid.FloorMaterial == Enum.Material.Air then
		for _, block in self.blocks do
			if not block.used then
				local bp = block.part.Position
				local half = block.part.Size.X / 2
				local bottom = bp.Y - block.part.Size.Y / 2
				if math.abs(pos.X - bp.X) < half + 0.6 and headY >= bottom - 0.7 and pos.Y < bottom then
					self:_bonk(block)
				end
			end
		end
	end

	-- Fire bars
	for _, bar in self.fireBars do
		if bar.dir then
			local pivot = bar.block.Position
			local length = #bar.balls * bar.spacing
			if math.abs(pos.X - pivot.X) < length + 3 then
				for _, py in { feetY + 0.8, pos.Y, headY - 0.6 } do
					local rel = Vector3.new(pos.X - pivot.X, py - pivot.Y, 0)
					local along = math.clamp(rel:Dot(bar.dir), bar.spacing * 0.5, length + 0.5)
					local closest = bar.dir * along
					if (rel - closest).Magnitude < 1.8 then
						self.callbacks.onDeath(bar.message)
						return
					end
				end
			end
		end
	end

	-- Critters: stomp from above, or get pinched
	for _, crab in self.crabs do
		if crab.alive and math.abs(pos.X - crab.x) < crab.halfW + 1.1 then
			local top = crab.baseY + crab.halfH
			local bottom = crab.baseY - crab.halfH
			if feetY < top + 0.4 and headY > bottom then
				if vel.Y < -1 and feetY > crab.baseY - 0.3 then
					crab.alive = false
					self:_poof(Vector3.new(crab.x, crab.baseY, 0), crab.color)
					setCrabVisible(crab, false)
					root.AssemblyLinearVelocity = Vector3.new(vel.X, Config.STOMP_BOUNCE, 0)
					self.callbacks.onStomp()
				else
					self.callbacks.onDeath(crab.message)
					return
				end
			end
		end
	end

	-- Lava geysers
	for _, g in self.geysers do
		if g.erupting and math.abs(pos.X - g.x) < 2.3 and feetY < g.top - 0.3 and headY > g.baseY then
			self.callbacks.onDeath(g.message)
			return
		end
	end

	-- Icicles: let go when the player comes near, hurt if they land on a head
	for _, icicle in self.icicles do
		if icicle.state == "Idle" then
			if pos.X > icicle.x - ICICLE_TRIGGER and pos.X < icicle.x + 2 then
				icicle.state = "Shaking"
				icicle.timer = 0
				icicle.floorY = self:_groundBelow(icicle.origin.Position, info.character)
				if self.callbacks.onIcicle then
					self.callbacks.onIcicle(icicle.part, false)
				end
			end
		elseif icicle.state == "Falling" then
			local ip = icicle.part.Position
			local halfY = icicle.part.Size.Y / 2
			if math.abs(pos.X - ip.X) < 1.5 and ip.Y - halfY < headY and ip.Y + halfY > feetY then
				icicle.state = "Gone"
				icicle.part.Transparency = 1
				self:_poof(ip, icicle.part.Color)
				self.callbacks.onDeath(icicle.message)
				return
			end
		end
	end
end

function Obstacles:_bonk(block: any)
	block.used = true
	local part = block.part :: BasePart
	part.Color = USED_BLOCK
	local gui = part:FindFirstChildOfClass("SurfaceGui")
	if gui then
		gui.Enabled = false
	end
	if self.callbacks.onBonk then
		self.callbacks.onBonk(part)
	end
	local origin = block.origin :: CFrame
	TweenService:Create(part, TweenInfo.new(0.08), { CFrame = origin + Vector3.new(0, 0.8, 0) }):Play()
	task.delay(0.09, function()
		TweenService:Create(part, TweenInfo.new(0.12), { CFrame = origin }):Play()
	end)

	if part:GetAttribute("Reward") == "Speed" then
		self:_poof(part.Position + Vector3.new(0, 3, 0), Color3.fromRGB(120, 230, 255))
		self.callbacks.onBoost()
	else
		self:_popCoin(part.Position + Vector3.new(0, 3, 0))
		local id = part:GetAttribute("BlockId")
		if typeof(id) == "number" then
			self.callbacks.onCoin("Block", id)
		end
	end
end

return Obstacles
