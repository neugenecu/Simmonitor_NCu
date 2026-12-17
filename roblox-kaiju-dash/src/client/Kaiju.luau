-- Kaiju
-- GRONK, the giant lizard that wants to eat you. Built from plain Parts on the client and animated
-- with simple "bones" (body, head, jaw, two legs, six tail segments).
--
-- It walks along the street behind the lane (Config.KAIJU_Z), speeds up over time, sprints if you
-- get too far ahead, and every few seconds its back plates glow and it spits a fireball at you.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("KaijuDash"):WaitForChild("Config"))

local S = Config.KAIJU_SCALE

local SKIN = Color3.fromRGB(58, 82, 64)
local SKIN_DARK = Color3.fromRGB(38, 56, 44)
local BELLY = Color3.fromRGB(132, 140, 104)
local PLATE_IDLE = Color3.fromRGB(214, 206, 180)
local PLATE_GLOW = Color3.fromRGB(255, 150, 40)
local EYE = Color3.fromRGB(255, 220, 60)
local TOOTH = Color3.fromRGB(246, 242, 228)
local FIRE = Color3.fromRGB(255, 110, 30)

local TAIL = {
	{ len = 7, h = 7 },
	{ len = 6.5, h = 6 },
	{ len = 6, h = 5 },
	{ len = 5.5, h = 4 },
	{ len = 5, h = 3.2 },
	{ len = 4.5, h = 2.4 },
}

type Callbacks = {
	onStomp: ((strength: number, foot: BasePart?) -> ())?,
	onRoar: (() -> ())?,
	onFire: ((fireball: BasePart) -> ())?,
	onCaught: (() -> ())?,
	onFireballHit: (() -> ())?,
}

export type Target = {
	x: number,
	y: number,
	velX: number,
	alive: boolean,
	root: BasePart?,
}

local Kaiju = {}
Kaiju.__index = Kaiju

local function newPiece(
	parent: Instance,
	shape: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): BasePart
	local p: BasePart
	if shape == "wedge" then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape == "ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end

function Kaiju.new(parent: Instance, callbacks: Callbacks)
	local self = setmetatable({}, Kaiju)
	self.callbacks = callbacks
	self.model = Instance.new("Model")
	self.model.Name = "GRONK_the_Kaiju"
	self.pieces = {} :: { { part: BasePart, bone: string, offset: CFrame } }
	self.partList = {} :: { BasePart }
	self.cfBuffer = {} :: { CFrame }
	self.plates = {} :: { BasePart }
	self.feet = {} :: { [string]: BasePart }
	self.headPart = nil :: BasePart?
	self.fireballs = {} :: { { part: BasePart, vel: Vector3, life: number } }
	self.parent = parent
	self.roles = {} :: { [BasePart]: string } -- which theme color each part takes
	self.plateIdle = PLATE_IDLE
	self.plateGlow = PLATE_GLOW
	self.fireColor = FIRE
	self.speedScale = 1 -- per-level multipliers (see Levels)
	self.fireScale = 1

	self.x = -100
	self.speed = Config.KAIJU_BASE_SPEED
	self.state = "Sleep" -- Sleep | Chase | Chomp | Idle | Defeated
	self.stateTime = 0
	self.chaseTime = 0
	self.clock = 0
	self.phase = 0
	self.walkBlend = 0
	self.bob = 0
	self.lean = -0.22
	self.headPitch = 0.12
	self.jawOpen = 0.1
	self.roarTime = 0
	self.windup = 0
	self.fireTimer = 0
	self.caughtFired = false
	self.goalX = math.huge
	self.mouthPosition = Vector3.zero
	self.mouthOffset = 24

	self:_build()
	self.model.Parent = parent
	return self
end

-- Adds one body part. `pos` is in kaiju units (scaled by KAIJU_SCALE) relative to the bone pivot.
function Kaiju:_add(
	bone: string,
	shape: string,
	size: Vector3,
	pos: Vector3,
	color: Color3,
	rot: CFrame?,
	material: Enum.Material?
): BasePart
	local part = newPiece(self.model, shape, size * S, color, material)
	part.Name = bone
	if color == SKIN then
		self.roles[part] = "skin"
	elseif color == SKIN_DARK then
		self.roles[part] = "dark"
	elseif color == BELLY then
		self.roles[part] = "belly"
	elseif color == EYE then
		self.roles[part] = "eye"
	end
	table.insert(self.pieces, { part = part, bone = bone, offset = CFrame.new(pos * S) * (rot or CFrame.identity) })
	table.insert(self.partList, part)
	return part
end

function Kaiju:_build()
	local V = Vector3.new
	local skin = Enum.Material.Slate

	-- Body (pivot at the hips)
	self:_add("body", "ball", V(16, 22, 13), V(0, 9, 0), SKIN, nil, skin)
	self:_add("body", "ball", V(8, 17, 10.5), V(4.6, 7, 0), BELLY)
	self:_add("body", "ball", V(10, 9, 12), V(-3, 0, 0), SKIN_DARK, nil, skin) -- haunches
	for _, side in { 1, -1 } do
		self:_add("body", "ball", V(3.2, 7, 3.2), V(6.5, 12, 5.2 * side), SKIN, CFrame.Angles(0, 0, -0.7), skin)
		self:_add("body", "ball", V(2.8, 2.2, 2.8), V(9.4, 9.6, 5.2 * side), SKIN_DARK)
		for c = -1, 1 do
			self:_add(
				"body",
				"block",
				V(1.4, 0.5, 0.5),
				V(10.9, 9.2, 5.2 * side + c * 0.8),
				TOOTH,
				CFrame.Angles(0, 0, -0.5)
			)
		end
	end

	-- Dorsal plates following the curve of the back (they glow before a fireball)
	for i = 0, 7 do
		local theta = math.rad(70 + i * 18)
		local nx, ny = math.cos(theta), math.sin(theta)
		local plateH = 6.2 - math.abs(i - 3) * 0.55
		local pos = V(nx * 7.2 + nx * plateH * 0.25, 9 + ny * 10 + ny * plateH * 0.25, 0)
		local plate =
			self:_add("body", "ball", V(3.4, plateH, 1.1), pos, PLATE_IDLE, CFrame.Angles(0, 0, theta - math.pi / 2))
		table.insert(self.plates, plate)
	end

	-- Head (pivot at the base of the neck)
	self:_add("head", "ball", V(7.5, 9, 7.5), V(0.5, -1, 0), SKIN, nil, skin)
	self.headPart = self:_add("head", "ball", V(9.5, 6.5, 7.2), V(5.5, 1.5, 0), SKIN, nil, skin)
	self:_add("head", "ball", V(7.5, 4.2, 5.8), V(10.5, 0.6, 0), SKIN, nil, skin)
	self:_add("head", "block", V(5.5, 1.4, 7.4), V(6.5, 3.9, 0), SKIN_DARK, CFrame.Angles(0, 0, -0.12), skin)
	for _, side in { 1, -1 } do
		self:_add("head", "ball", V(1.5, 1.3, 1.2), V(8, 3, 3.3 * side), EYE, nil, Enum.Material.Neon)
		self:_add("head", "ball", V(0.6, 1.0, 0.4), V(8.2, 3, 3.85 * side), Color3.new(0, 0, 0))
		for k = 0, 3 do
			self:_add(
				"head",
				"wedge",
				V(0.5, 1.3, 0.7),
				V(8.4 + k * 1.3, -1.3, 2.3 * side),
				TOOTH,
				CFrame.Angles(math.pi, 0, 0)
			)
		end
	end

	-- Lower jaw (pivot at the hinge)
	self:_add("jaw", "ball", V(10, 2.6, 5.4), V(5, -1.1, 0), BELLY)
	for _, side in { 1, -1 } do
		for k = 0, 3 do
			self:_add("jaw", "wedge", V(0.5, 1.1, 0.7), V(4.6 + k * 1.4, 0.3, 2.0 * side), TOOTH)
		end
	end

	-- Legs (pivot at the hip joint)
	for _, leg in { "legNear", "legFar" } do
		self:_add(leg, "ball", V(8, 10.5, 6.2), V(0.5, -3, 0), SKIN, nil, skin)
		self:_add(leg, "ball", V(5.2, 8.5, 5.2), V(1, -9, 0), SKIN_DARK, nil, skin)
		self.feet[leg] = self:_add(leg, "ball", V(8.5, 3.2, 6), V(2.6, -12.4, 0), SKIN_DARK, nil, skin)
		for c = -1, 1 do
			self:_add(leg, "wedge", V(1, 1.2, 1.4), V(6.8, -13.4, c * 1.9), TOOTH, CFrame.Angles(0, math.rad(-90), 0))
		end
	end

	-- Tail
	for i, seg in TAIL do
		local bone = "tail" .. i
		self:_add(
			bone,
			"ball",
			V(seg.len + 2.2, seg.h, seg.h),
			Vector3.zero,
			i % 2 == 0 and SKIN_DARK or SKIN,
			nil,
			skin
		)
		local plate = self:_add(
			bone,
			"ball",
			V(seg.len * 0.45, seg.h * 0.7, 0.8),
			V(0, seg.h * 0.55, 0),
			PLATE_IDLE,
			CFrame.Angles(0, 0, -0.25)
		)
		table.insert(self.plates, plate)
	end

	for i = 1, #self.partList do
		self.cfBuffer[i] = CFrame.identity
	end
end

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * math.min(1, rate * dt)
end

function Kaiju:_pose()
	local root = CFrame.new(self.x, Config.KAIJU_GROUND_Y + self.bob, Config.KAIJU_Z)
	local body = root * CFrame.new(0, 14 * S, 0) * CFrame.Angles(0, 0, self.lean)
	local shake = self.roarTime > 0 and math.sin(self.clock * 40) * 0.04 or 0
	local head = body * CFrame.new(6 * S, 18 * S, 0) * CFrame.Angles(0, shake, self.headPitch)
	local jaw = head * CFrame.new(4 * S, -1 * S, 0) * CFrame.Angles(0, 0, -self.jawOpen)
	local swing = math.sin(self.phase) * 0.45 * self.walkBlend

	local bones: { [string]: CFrame } = {
		body = body,
		head = head,
		jaw = jaw,
		legNear = root * CFrame.new(-1 * S, 14 * S, 5.6 * S) * CFrame.Angles(0, 0, swing),
		legFar = root * CFrame.new(-1 * S, 14 * S, -5.6 * S) * CFrame.Angles(0, 0, -swing),
	}

	local tail = body * CFrame.new(-6 * S, 2 * S, 0) * CFrame.Angles(0, 0, 0.45)
	for i, seg in TAIL do
		local curl = (i == 1 and 0 or 0.07) + math.sin(self.clock * 2.2 - i * 0.7) * 0.07
		tail = tail * CFrame.Angles(0, 0, curl)
		bones["tail" .. i] = tail * CFrame.new(-seg.len / 2 * S, 0, 0)
		tail = tail * CFrame.new(-seg.len * S, 0, 0)
	end

	for i, piece in self.pieces do
		self.cfBuffer[i] = bones[piece.bone] * piece.offset
	end
	Workspace:BulkMoveTo(self.partList, self.cfBuffer, Enum.BulkMoveMode.FireCFrameChanged)
	self.mouthPosition = (head * CFrame.new(13 * S, -0.6 * S, 0)).Position
end

-- Recolors the monster for a level. `def` is a level from Levels.list.
function Kaiju:setTheme(def)
	local colors = def.kaiju
	for part, role in self.roles do
		local color = colors[role]
		if color then
			part.Color = color
		end
	end
	self.plateIdle = colors.plate or PLATE_IDLE
	self.plateGlow = colors.glow or PLATE_GLOW
	self.fireColor = colors.fire or FIRE
	self.speedScale = def.kaijuSpeed or 1
	self.fireScale = def.fireRate or 1
	self:_setGlow(0)
end

function Kaiju:_setGlow(amount: number)
	local color = self.plateIdle:Lerp(self.plateGlow, amount)
	local material = amount > 0.05 and Enum.Material.Neon or Enum.Material.SmoothPlastic
	for _, plate in self.plates do
		plate.Color = color
		plate.Material = material
	end
end

function Kaiju:_clearFireballs()
	for _, fb in self.fireballs do
		fb.part:Destroy()
	end
	table.clear(self.fireballs)
end

-- Put the kaiju to sleep so that its jaws sit at `mouthX`. It wakes after Config.KAIJU_GRACE_TIME.
function Kaiju:reset(mouthX: number)
	self.state = "Sleep"
	self.stateTime = 0
	self.chaseTime = 0
	self.speed = Config.KAIJU_BASE_SPEED * self.speedScale
	self.walkBlend = 0
	self.lean = -0.22
	self.headPitch = 0.12
	self.jawOpen = 0.1
	self.roarTime = 0
	self.windup = 0
	self.caughtFired = false
	self.fireTimer = Config.FIREBALL_MIN_INTERVAL
	self:_setGlow(0)
	self:_clearFireballs()

	self.x = 0
	self:_pose()
	self.mouthOffset = self.mouthPosition.X - self.x
	self.x = mouthX - self.mouthOffset
	self:_pose()
end

function Kaiju:setGoalX(goalX: number)
	self.goalX = goalX
end

function Kaiju:roar()
	self.roarTime = 1.4
	if self.callbacks.onRoar then
		self.callbacks.onRoar()
	end
end

-- The player died some other way: stand there looking smug.
function Kaiju:idle()
	if self.state ~= "Defeated" then
		self.state = "Idle"
		self.stateTime = 0
		self.windup = 0
		self:_setGlow(0)
	end
end

-- The player made it home.
function Kaiju:defeated()
	self.state = "Defeated"
	self.stateTime = 0
	self.windup = 0
	self:_setGlow(0)
	self:roar()
end

function Kaiju:isChasing(): boolean
	return self.state == "Chase"
end

function Kaiju:getGap(playerX: number): number
	return playerX - self.mouthPosition.X
end

function Kaiju:_spitFireball(target: Target)
	local from = self.mouthPosition
	local lead = math.clamp(target.velX, -30, 30) * 0.55
	local aim = Vector3.new(target.x + lead, target.y, Config.LANE_Z)
	local dir = (aim - from).Unit

	local fireColor = self.fireColor
	local ball = newPiece(self.parent, "ball", Vector3.new(3.4, 3.4, 3.4), fireColor, Enum.Material.Neon)
	ball.Name = "Fireball"
	ball.CastShadow = false
	ball.Position = from
	local core = newPiece(
		ball,
		"ball",
		Vector3.new(1.8, 1.8, 1.8),
		fireColor:Lerp(Color3.new(1, 1, 1), 0.65),
		Enum.Material.Neon
	)
	core.Position = from
	core.Name = "Core"
	local fire = Instance.new("Fire")
	fire.Size = 7
	fire.Heat = 2
	fire.Color = fireColor
	fire.SecondaryColor = fireColor:Lerp(Color3.new(1, 1, 1), 0.6)
	fire.Parent = ball
	local light = Instance.new("PointLight")
	light.Color = fireColor
	light.Range = 16
	light.Brightness = 3
	light.Parent = ball

	table.insert(self.fireballs, { part = ball, vel = dir * Config.FIREBALL_SPEED, life = 3.5 })
	if self.callbacks.onFire then
		self.callbacks.onFire(ball)
	end
end

function Kaiju:_updateFireballs(dt: number, target: Target)
	for i = #self.fireballs, 1, -1 do
		local fb = self.fireballs[i]
		fb.life -= dt
		local pos = fb.part.Position + fb.vel * dt
		fb.part.Position = pos
		local core = fb.part:FindFirstChild("Core") :: BasePart?
		if core then
			core.Position = pos
		end

		local hit = false
		if target.alive and target.root then
			hit = (target.root.Position - pos).Magnitude < Config.FIREBALL_HIT_RADIUS
		end
		if hit or fb.life <= 0 or pos.Z > Config.LANE_Z + 30 or pos.Y < -12 then
			fb.part:Destroy()
			table.remove(self.fireballs, i)
			if hit and self.callbacks.onFireballHit then
				self.callbacks.onFireballHit()
			end
		end
	end
end

function Kaiju:update(dt: number, target: Target)
	self.clock += dt
	self.stateTime += dt
	if self.roarTime > 0 then
		self.roarTime -= dt
	end

	local moving = false
	local leanTarget, pitchTarget, jawTarget = -0.22, 0.12, 0.15

	if self.state == "Sleep" then
		-- Breathing, waiting for the countdown
		leanTarget, pitchTarget = -0.12, 0.05 + math.sin(self.clock * 2) * 0.04
		jawTarget = 0.05
		if self.stateTime >= Config.KAIJU_GRACE_TIME then
			self.state = "Chase"
			self.stateTime = 0
			self:roar()
		end
	elseif self.state == "Chase" then
		self.chaseTime += dt
		local gap = target.x - self.mouthPosition.X
		local wanted = math.min(Config.KAIJU_MAX_SPEED, Config.KAIJU_BASE_SPEED + Config.KAIJU_ACCEL * self.chaseTime)
			* self.speedScale
		if gap > Config.KAIJU_CATCHUP_GAP then
			wanted = Config.KAIJU_CATCHUP_SPEED
		end
		self.speed = approach(self.speed, wanted, 1.5, dt)

		local maxX = self.goalX - Config.KAIJU_STOP_BEFORE_HOME - self.mouthOffset
		self.x = math.min(self.x + self.speed * dt, maxX)
		moving = self.x < maxX

		-- Fire breath
		if self.windup > 0 then
			self.windup += dt / Config.FIREBALL_WINDUP
			pitchTarget, jawTarget = 0.35, 0.6
			self:_setGlow(math.min(1, self.windup))
			if self.windup >= 1 then
				self.windup = 0
				self:_setGlow(0)
				self:_spitFireball(target)
				self.jawOpen = 1.1
			end
		else
			self.fireTimer -= dt
			if self.fireTimer <= 0 and target.alive and gap > 12 and gap < 110 then
				self.windup = 0.001
				self.fireTimer = (
					Config.FIREBALL_MIN_INTERVAL
					+ math.random() * (Config.FIREBALL_MAX_INTERVAL - Config.FIREBALL_MIN_INTERVAL)
				) * self.fireScale
			end
		end

		if target.alive and gap <= Config.KAIJU_CATCH_GAP then
			self.state = "Chomp"
			self.stateTime = 0
			self.windup = 0
			self:_setGlow(0)
		elseif gap < Config.KAIJU_DANGER_GAP then
			jawTarget = math.max(jawTarget, 0.5 + math.sin(self.clock * 9) * 0.25) -- snapping
		end
	elseif self.state == "Chomp" then
		local t = self.stateTime
		leanTarget = -0.6
		pitchTarget = -0.7
		jawTarget = t < 0.22 and 1.2 or 0
		if t > 0.38 and not self.caughtFired then
			self.caughtFired = true
			if self.callbacks.onCaught then
				self.callbacks.onCaught()
			end
		end
		if t > 1.2 then
			self.state = "Idle"
			self.stateTime = 0
			self:roar()
		end
	elseif self.state == "Idle" then
		leanTarget, pitchTarget = -0.1, 0.2
		jawTarget = 0.1
	elseif self.state == "Defeated" then
		leanTarget, pitchTarget = -0.05, 0.1
		jawTarget = 0.2
	end

	if self.roarTime > 0 and self.state ~= "Chomp" then
		leanTarget, pitchTarget, jawTarget = -0.02, 0.75, 1.15
	end

	-- Walk cycle; a footfall happens each time the legs reach the end of a stride.
	self.walkBlend = approach(self.walkBlend, moving and 1 or 0, 4, dt)
	if moving then
		local before = math.cos(self.phase)
		self.phase += dt * self.speed / (4.5 * S)
		local after = math.cos(self.phase)
		if (before > 0) ~= (after > 0) and self.callbacks.onStomp then
			-- The leg swung forward (sin > 0 = near leg) is the one landing
			local foot = math.sin(self.phase) > 0 and self.feet.legNear or self.feet.legFar
			self.callbacks.onStomp(math.clamp(1 - math.abs(target.x - self.mouthPosition.X) / 140, 0.15, 1), foot)
		end
	end
	self.bob = (1 - math.abs(math.sin(self.phase))) * 0.9 * S * self.walkBlend

	self.lean = approach(self.lean, leanTarget, 6, dt)
	self.headPitch = approach(self.headPitch, pitchTarget, 8, dt)
	self.jawOpen = approach(self.jawOpen, jawTarget, 14, dt)

	self:_pose()
	self:_updateFireballs(dt, target)
end

function Kaiju:destroy()
	self:_clearFireballs()
	self.model:Destroy()
end

return Kaiju
