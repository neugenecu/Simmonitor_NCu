-- KaijuDashClient
-- Runs the game for the local player: side-scrolling camera and controls, the kaiju chase,
-- obstacles, deaths, the walk into the shelter when you win, and switching between the themed
-- levels (lighting, weather, music and monster colors).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("KaijuDash")
local Config = require(Shared:WaitForChild("Config"))
local Levels = require(Shared:WaitForChild("Levels"))
local remotes = ReplicatedStorage:WaitForChild("KaijuDashRemotes")
local RunEvent = remotes:WaitForChild("RunEvent") :: RemoteEvent
local RequestDeath = remotes:WaitForChild("RequestDeath") :: RemoteEvent
local Collected = remotes:WaitForChild("Collected") :: RemoteEvent
local RequestRestart = remotes:WaitForChild("RequestRestart") :: RemoteEvent
local levelsFolder = Workspace:WaitForChild("KaijuDashLevels")

local Hud = require(script.Parent:WaitForChild("Hud"))
local Kaiju = require(script.Parent:WaitForChild("Kaiju"))
local Obstacles = require(script.Parent:WaitForChild("Obstacles"))
local Audio = require(script.Parent:WaitForChild("Audio"))

local LANE_Z = Config.LANE_Z

-- The level being played (set by applyLevel)
local currentLevel = 0
local levelDef = Levels.list[1]
local START_X = 0
local GOAL_X = Levels.GOAL_OFFSET

local localFolder = Instance.new("Folder")
localFolder.Name = "KaijuDashLocal"
localFolder.Parent = Workspace

--------------------------------------------------------------------------------
-- Audio (see Audio.luau and Config.AUDIO)
--------------------------------------------------------------------------------

local audio = Audio.new()
local coinCombo = 0
local lastCoinTime = 0

--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------

local hud = Hud.new(player)
local character: Model? = nil
local humanoid: Humanoid? = nil
local root: BasePart? = nil
local alive = false
local won = false
local finalTime: number? = nil
local runCoins = 0
local lifeId = 0
local boostUntil = 0
local slowUntil = 0
local jumpCutAllowed = false
local noJumpCutUntil = 0

local camX, camY = START_X, 3
local lookAhead = 0
local zoom = Config.CAMERA_DISTANCE
local shake = 0
local snapCamera = true

local door: BasePart? = nil
local doorColor: Color3? = nil
local newRun = true -- true until the first spawn of a run (shows the level name)
local progress = { unlocked = 1, bests = {} :: { any } }
local lastWin: any = nil

local kaiju -- assigned below (callbacks refer to it)

--------------------------------------------------------------------------------
-- Controls: only left/right matter in a side-scroller
--------------------------------------------------------------------------------

local controls = nil
do
	local ok, playerModule = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10) :: ModuleScript)
	end)
	if ok and playerModule then
		controls = playerModule:GetControls()
	end
end

local function getMoveX(): number
	if controls then
		return controls:GetMoveVector().X
	end
	local x = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		x += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		x -= 1
	end
	return x
end

local function jumpHeld(): boolean
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return true -- touch jump button: always full jumps
	end
	return UserInputService:IsKeyDown(Enum.KeyCode.Space)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
end

-- The default control script moves you relative to the camera (W = away from the camera). We run
-- right after it and replace that with left/right only.
RunService:BindToRenderStep("KaijuDashSideScroll", Enum.RenderPriority.Input.Value + 1, function()
	if humanoid and alive and not won then
		humanoid:Move(Vector3.new(getMoveX(), 0, 0), false)
	end
end)

--------------------------------------------------------------------------------
-- Dying and winning
--------------------------------------------------------------------------------

local function die(reason: string)
	if not alive or won then
		return
	end
	alive = false
	hud:banner(reason, Color3.fromRGB(255, 90, 80), Config.RESPAWN_TIME, "Back to your last checkpoint...")
	hud:flash(Color3.fromRGB(255, 40, 40), 0.45)
	hud:setDanger(nil, Config.KAIJU_DANGER_GAP)
	shake = math.max(shake, 1)
	audio:play("Death")
	audio:muffle(true)
	audio:setDanger(0)
	if kaiju.state ~= "Chomp" then
		kaiju:idle()
	end
	if humanoid then
		humanoid.WalkSpeed = 0
	end
	RequestDeath:FireServer()
end

local function confetti(center: Vector3)
	local colors = {
		Color3.fromRGB(255, 90, 90),
		Color3.fromRGB(255, 210, 70),
		Color3.fromRGB(110, 220, 120),
		Color3.fromRGB(100, 180, 255),
		Color3.fromRGB(220, 120, 255),
	}
	for i = 1, 40 do
		local bit = Instance.new("Part")
		bit.Size = Vector3.new(0.5, 0.5, 0.1)
		bit.Color = colors[(i % #colors) + 1]
		bit.Material = Enum.Material.Neon
		bit.CanCollide = false
		bit.CanQuery = false
		bit.CanTouch = false
		bit.CFrame = CFrame.new(center + Vector3.new(math.random(-6, 6), math.random(0, 4), math.random(-2, 2)))
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		bit.Parent = localFolder
		bit.AssemblyLinearVelocity = Vector3.new(math.random(-25, 25), math.random(45, 80), math.random(-10, 10))
		bit.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
		Debris:AddItem(bit, 4)
	end
end

local openLevelSelect -- defined below

local function restartAt(index: number)
	hud:hideWin()
	hud:hideLevelSelect()
	RequestRestart:FireServer(index)
end

local function showWinScreen(info: any)
	lastWin = info
	local index = info.level or currentLevel
	local levelsButton = {
		text = "🗺️ Levels",
		callback = function()
			hud:hideWin()
			openLevelSelect()
		end,
	}
	if info.isLast then
		hud:showWin(info, {
			text = "↻ RUN AGAIN",
			callback = function()
				restartAt(index)
			end,
		}, {
			{
				text = "▶ Level 1",
				callback = function()
					restartAt(1)
				end,
			},
			levelsButton,
		})
	else
		hud:showWin(info, {
			text = "NEXT LEVEL ▶",
			callback = function()
				restartAt(index + 1)
			end,
		}, {
			{
				text = "↻ Replay",
				callback = function()
					restartAt(index)
				end,
			},
			levelsButton,
		})
	end
end

local function celebrate(info: Hud.WinInfo)
	won = true
	finalTime = info.time
	kaiju:defeated()
	hud:setDanger(nil, Config.KAIJU_DANGER_GAP)
	local cheer = levelDef.key == "City" and "HOME SWEET HOME!"
		or string.format("SAFE IN %s!", string.upper(levelDef.goalName))
	hud:banner(cheer, Color3.fromRGB(255, 220, 90), 2.5, "GRONK can't get you here!")
	audio:setDanger(0)
	audio:duckMusic(0.25)
	audio:play("Win")
	if controls then
		controls:Disable()
	end
	if door then
		door.Color = Color3.fromRGB(25, 18, 12) -- the door swings open
	end

	local myCharacter, myHumanoid, myRoot = character, humanoid, root
	if myHumanoid and myRoot then
		myHumanoid.WalkSpeed = Config.WALK_SPEED * 0.6
		local doorZ = door and math.max(door.Position.Z + 1, -5.2) or -5.2
		myHumanoid:MoveTo(Vector3.new(GOAL_X, myRoot.Position.Y, doorZ))
		confetti(myRoot.Position + Vector3.new(0, 6, 0))
	end

	task.delay(1.4, function()
		if not won then
			return
		end
		-- Step inside: hide the character locally.
		if myCharacter then
			for _, d in myCharacter:GetDescendants() do
				if d:IsA("BasePart") or d:IsA("Decal") then
					d.LocalTransparencyModifier = 1
				end
			end
		end
		showWinScreen(info)
	end)
end

--------------------------------------------------------------------------------
-- The kaiju and the obstacles
--------------------------------------------------------------------------------

kaiju = Kaiju.new(localFolder, {
	onStomp = function(strength: number, foot: BasePart?)
		shake = math.max(shake, strength * 0.75)
		audio:play("Stomp", { parent = foot, rollOff = 70, volume = 0.5 + 0.5 * strength, vary = 0.08, maxLength = 2 })
	end,
	onRoar = function()
		audio:play("Roar", { parent = kaiju.headPart, rollOff = 90, vary = 0.05, maxLength = 4 })
		shake = math.max(shake, 0.6)
		if alive and not won and kaiju.state == "Chase" then
			hud:banner("RUN!!", Color3.fromRGB(255, 150, 60), 1.1, "GRONK is awake!")
		end
	end,
	onFire = function(fireball: BasePart)
		-- Attached to the fireball, so you hear it fly past (and it stops when the fireball is gone)
		audio:play("Fireball", { parent = fireball, rollOff = 30, vary = 0.1 })
	end,
	onCaught = function()
		shake = 1.6
		die("GRONK caught you!")
	end,
	onFireballHit = function()
		if not alive or won then
			return
		end
		slowUntil = os.clock() + Config.FIREBALL_SLOW_TIME
		shake = math.max(shake, 0.8)
		audio:play("Burn", { vary = 0.1, maxLength = 2 })
		local fireColor = levelDef.kaiju.fire
		hud:flash(fireColor, 0.55)
		hud:banner(levelDef.hitText, fireColor, 0.9, "Fireball hit! You're slowed down!")
		if root then
			local fire = Instance.new("Fire")
			fire.Size = 4
			fire.Color = fireColor
			fire.SecondaryColor = fireColor:Lerp(Color3.new(1, 1, 1), 0.5)
			fire.Parent = root
			Debris:AddItem(fire, Config.FIREBALL_SLOW_TIME)
		end
	end,
})

local obstacles = Obstacles.new(localFolder, {
	onDeath = function(reason: string)
		die(reason)
	end,
	onCoin = function(kind: string, id: number)
		runCoins += 1
		hud:setCoins(runCoins)
		Collected:FireServer(kind, id)
		-- Coins grabbed in quick succession climb in pitch
		local now = os.clock()
		coinCombo = (now - lastCoinTime < 0.9) and math.min(coinCombo + 1, 10) or 0
		lastCoinTime = now
		audio:play("Coin", { pitch = 1 + coinCombo * 0.06 })
	end,
	onBoost = function()
		boostUntil = os.clock() + Config.SPEED_BOOST_TIME
		hud:banner("SPEED BOOTS!", Color3.fromRGB(120, 230, 255), 1.2, "Run, run, run!")
		audio:play("PowerUp")
		if root then
			local sparkles = Instance.new("Sparkles")
			sparkles.SparkleColor = Color3.fromRGB(120, 230, 255)
			sparkles.Parent = root
			Debris:AddItem(sparkles, Config.SPEED_BOOST_TIME)
		end
	end,
	onSpring = function()
		noJumpCutUntil = os.clock() + 0.4
		jumpCutAllowed = false
		audio:play("Spring", { vary = 0.05 })
	end,
	onStomp = function()
		noJumpCutUntil = os.clock() + 0.4
		jumpCutAllowed = false
		audio:play("Squish", { vary = 0.12 })
	end,
	onBonk = function()
		audio:play("Bonk", { vary = 0.08 })
	end,
	onCrumble = function(platform: BasePart)
		audio:play("Crumble", { parent = platform, rollOff = 40, vary = 0.12, maxLength = 1.5 })
	end,
	onGeyser = function(vent: BasePart)
		audio:play("Geyser", { parent = vent, rollOff = 25, vary = 0.1, maxLength = 2 })
	end,
	onIcicle = function(icicle: BasePart, landed: boolean)
		if landed then
			audio:play("Icicle", { parent = icicle, rollOff = 30, vary = 0.1 })
		else
			audio:play("Icicle", { parent = icicle, rollOff = 20, volume = 0.35, pitch = 1.5, maxLength = 0.4 })
		end
	end,
})

--------------------------------------------------------------------------------
-- Levels: lighting, weather, music and the monster's colors
--------------------------------------------------------------------------------

local weatherPart = Instance.new("Part")
weatherPart.Name = "Weather"
weatherPart.Anchored = true
weatherPart.CanCollide = false
weatherPart.CanQuery = false
weatherPart.CanTouch = false
weatherPart.Transparency = 1
weatherPart.Parent = localFolder
local weatherEmitter = Instance.new("ParticleEmitter")
weatherEmitter.Enabled = false
weatherEmitter.Shape = Enum.ParticleEmitterShape.Box
weatherEmitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
weatherEmitter.Parent = weatherPart
local weatherMode: string? = nil

local function setWeather(def: any)
	local w = def.weather
	weatherMode = w and w.mode or nil
	if not w then
		weatherEmitter.Enabled = false
		return
	end
	weatherEmitter.Color = ColorSequence.new(w.color)
	weatherEmitter.LightEmission = w.lightEmission or 0
	weatherEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, w.size[1]),
		NumberSequenceKeypoint.new(0.5, w.size[2]),
		NumberSequenceKeypoint.new(1, 0),
	})
	weatherEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.1),
		NumberSequenceKeypoint.new(0.85, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	weatherEmitter.Rate = w.rate
	weatherEmitter.Speed = NumberRange.new(w.speed[1], w.speed[2])
	weatherEmitter.Lifetime = NumberRange.new(w.lifetime[1], w.lifetime[2])
	weatherEmitter.Acceleration = w.acceleration or Vector3.zero
	weatherEmitter.SpreadAngle = Vector2.new(w.spread or 0, w.spread or 0)
	weatherEmitter.RotSpeed = NumberRange.new(-60, 60)
	if w.mode == "sky" then
		weatherPart.Size = Vector3.new(170, 1, 70)
		weatherEmitter.EmissionDirection = Enum.NormalId.Bottom
	elseif w.mode == "ground" then
		weatherPart.Size = Vector3.new(150, 1, 50)
		weatherEmitter.EmissionDirection = Enum.NormalId.Top
	else
		weatherPart.Size = Vector3.new(130, 26, 40)
		weatherEmitter.EmissionDirection = Enum.NormalId.Top
	end
	weatherEmitter.Enabled = true
	weatherEmitter:Clear()
end

local function applyLevel(index: number)
	index = math.clamp(index, 1, #Levels.list)
	if index == currentLevel then
		return
	end
	currentLevel = index
	levelDef = Levels.list[index]
	local folder = levelsFolder:FindFirstChild("Level" .. index)
	START_X = folder and folder:GetAttribute("StartX") or Levels.origin(index)
	GOAL_X = folder and folder:GetAttribute("GoalX") or (Levels.origin(index) + Levels.GOAL_OFFSET)

	if door and doorColor then
		door.Color = doorColor
	end
	local home = folder and folder:FindFirstChild("Home")
	door = home and home:FindFirstChild("Door") :: BasePart?
	doorColor = door and door.Color

	kaiju:setTheme(levelDef)
	kaiju:setGoalX(GOAL_X)
	Levels.applyLighting(levelDef)
	setWeather(levelDef)
	audio:setTrack(levelDef.music)
	hud:setLevel(index, levelDef.name, levelDef.emoji, levelDef.goalIcon or "🏠")
end

applyLevel(player:GetAttribute("Level") or 1)

local function levelEntries()
	local entries = {}
	for i, def in Levels.list do
		local best = progress.bests[i]
		table.insert(entries, {
			name = def.name,
			emoji = def.emoji,
			unlocked = i <= progress.unlocked,
			best = typeof(best) == "number" and best or nil,
			current = i == currentLevel,
		})
	end
	return entries
end

function openLevelSelect()
	hud:showLevelSelect(levelEntries(), function(index: number)
		restartAt(index)
	end)
end

hud.onLevelsButton = function()
	if hud:isLevelSelectOpen() then
		hud:hideLevelSelect()
		if hud.onLevelSelectClosed then
			hud.onLevelSelectClosed()
		end
	else
		hud:hideWin()
		openLevelSelect()
	end
end
hud.onLevelSelectClosed = function()
	-- Closed the menu while standing in the shelter: bring back the level-complete screen
	if won and lastWin then
		showWinScreen(lastWin)
	end
end

--------------------------------------------------------------------------------
-- Character lifecycle
--------------------------------------------------------------------------------

local function onCharacterAdded(newCharacter: Model)
	lifeId += 1
	local myLife = lifeId
	local hum = newCharacter:WaitForChild("Humanoid") :: Humanoid
	local hrp = newCharacter:WaitForChild("HumanoidRootPart") :: BasePart
	if myLife ~= lifeId then
		return
	end

	applyLevel(player:GetAttribute("Level") or currentLevel)
	character, humanoid, root = newCharacter, hum, hrp
	alive = true
	won = player:GetAttribute("Won") == true
	boostUntil, slowUntil = 0, 0
	hum.UseJumpPower = true
	hum.JumpPower = Config.JUMP_POWER
	hum.WalkSpeed = Config.WALK_SPEED
	if controls then
		controls:Enable()
	end
	snapCamera = true

	obstacles:resetLife()
	local checkpointX = player:GetAttribute("CheckpointX") or START_X
	kaiju:reset(checkpointX - Config.KAIJU_START_GAP)
	audio:muffle(false)
	local intro = nil
	if newRun then
		newRun = false
		intro = string.format(
			"%s Level %d: %s — run to %s!",
			levelDef.emoji,
			currentLevel,
			levelDef.name,
			levelDef.goalName
		)
	end
	hud:countdown(Config.KAIJU_GRACE_TIME, function()
		audio:play("Countdown")
	end, intro)

	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			jumpCutAllowed = os.clock() > noJumpCutUntil
			audio:play("Jump", { vary = 0.06 })
		end
	end)
	hum.Died:Connect(function()
		if myLife == lifeId and alive then
			-- Died some other way (e.g. reset from the menu)
			alive = false
			hud:banner("Ouch!", Color3.fromRGB(255, 90, 80), Config.RESPAWN_TIME)
			kaiju:idle()
		end
	end)
end

-- Music on/off: button in the corner, or press M. Level menu: button, or press L.
local function toggleMusic()
	audio:setMusicEnabled(not audio:isMusicEnabled())
	hud:setMusicButton(audio:isMusicEnabled())
end
hud.onMusicToggle = toggleMusic
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.M then
		toggleMusic()
	elseif input.KeyCode == Enum.KeyCode.L then
		hud.onLevelsButton()
	end
end)

player.CharacterAdded:Connect(onCharacterAdded)
if player.Character then
	task.spawn(onCharacterAdded, player.Character)
end

RunEvent.OnClientEvent:Connect(function(kind: string, data: any)
	if kind == "Checkpoint" then
		hud:banner("CHECKPOINT!", Color3.fromRGB(110, 230, 120), 1.4, "You'll come back here if you get caught")
		obstacles:markCheckpoint(currentLevel, data)
		audio:play("Checkpoint")
	elseif kind == "Win" then
		data.goalIcon = levelDef.goalIcon
		celebrate(data)
	elseif kind == "RunReset" then
		won = false
		finalTime = nil
		lastWin = nil
		runCoins = 0
		newRun = true
		hud:setCoins(0)
		hud:hideWin()
		obstacles:resetRun()
		obstacles:resetCheckpointColors()
		audio:duckMusic(1)
		if door and doorColor then
			door.Color = doorColor
		end
		if typeof(data) == "table" and typeof(data.level) == "number" then
			applyLevel(data.level)
		end
	elseif kind == "Progress" then
		if typeof(data) == "table" then
			local before = progress.unlocked
			progress.unlocked = data.unlocked or progress.unlocked
			progress.bests = data.bests or progress.bests
			if hud:isLevelSelectOpen() then
				openLevelSelect() -- refresh
			elseif progress.unlocked > before and before == 1 and not won then
				hud:announce("🗺️ Saved progress loaded: press L to pick a level")
			end
		end
	elseif kind == "Announce" then
		hud:announce(data)
	end
end)

--------------------------------------------------------------------------------
-- Game loop
--------------------------------------------------------------------------------

-- Before physics: move platforms, keep the player on the lane, check hits, move the kaiju.
RunService.Stepped:Connect(function(_, dt)
	local serverTime = Workspace:GetServerTimeNow()
	local info = nil
	if character and humanoid and root and root.Parent then
		info = { character = character, root = root, humanoid = humanoid, alive = alive }
	end
	obstacles:animate(dt, serverTime, info, info and info.root.Position.X or camX)

	if not info then
		kaiju:update(dt, { x = camX, y = 0, velX = 0, alive = false, root = nil })
		return
	end

	local hrp = info.root
	local hum = info.humanoid
	local pos = hrp.Position
	local vel = hrp.AssemblyLinearVelocity

	if alive and not won then
		-- Stay on the lane
		if math.abs(pos.Z - LANE_Z) > 0.01 then
			hrp.CFrame = hrp.CFrame + Vector3.new(0, 0, LANE_Z - pos.Z)
		end
		if math.abs(vel.Z) > 0.01 then
			vel = Vector3.new(vel.X, vel.Y, 0)
			hrp.AssemblyLinearVelocity = vel
		end

		-- Let go of jump early for a short hop
		if jumpCutAllowed then
			if vel.Y <= 0 then
				jumpCutAllowed = false
			elseif not jumpHeld() then
				jumpCutAllowed = false
				hrp.AssemblyLinearVelocity = Vector3.new(vel.X, vel.Y * Config.JUMP_CUT_MULTIPLIER, 0)
			end
		end

		-- Power-ups, fireball slowdown, and freezing in the kaiju's jaws
		local now = os.clock()
		local speed = Config.WALK_SPEED
		if now < slowUntil then
			speed = Config.FIREBALL_SLOW_SPEED
		elseif now < boostUntil then
			speed = Config.SPEED_BOOST_SPEED
		end
		if kaiju.state == "Chomp" then
			speed = 0
		end
		hum.WalkSpeed = speed

		obstacles:checkPlayer(dt, info)
		if pos.Y < -30 then
			die("You fell!")
		end
	end

	kaiju:update(dt, { x = pos.X, y = pos.Y, velX = vel.X, alive = alive and not won, root = hrp })
end)

-- Camera and HUD
local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

RunService:BindToRenderStep("KaijuDashCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable

	local targetX, targetY = camX, camY
	if root and root.Parent then
		local p = root.Position
		local v = root.AssemblyLinearVelocity
		lookAhead =
			approach(lookAhead, math.clamp(v.X * 0.35, -Config.CAMERA_LOOK_AHEAD, Config.CAMERA_LOOK_AHEAD), 2, dt)
		targetX = p.X + lookAhead
		targetY = math.max(p.Y, 3)
	end
	if snapCamera and root then
		camX, camY = targetX, targetY
		snapCamera = false
	else
		camX = approach(camX, targetX, 7, dt)
		camY = approach(camY, targetY, 3.5, dt)
	end

	local gap = kaiju:getGap(root and root.Position.X or camX)
	local chasing = alive and not won and (kaiju.state == "Chase" or kaiju.state == "Chomp")
	local danger = chasing and math.clamp(1 - (gap - 5) / 60, 0, 1) or 0
	zoom = approach(zoom, Config.CAMERA_DISTANCE + danger * 10, 2, dt)
	audio:setDanger(danger)
	audio:update(dt)

	shake = math.max(0, shake - dt * 2.2)
	local amount = shake * shake * 1.3
	local jitter = Vector3.new((math.random() - 0.5) * amount, (math.random() - 0.5) * amount, 0)
	local eye = Vector3.new(camX, camY + Config.CAMERA_HEIGHT, LANE_Z + zoom) + jitter
	local focus = Vector3.new(camX, camY + Config.CAMERA_FOCUS_HEIGHT, LANE_Z) + jitter * 0.5
	camera.CFrame = CFrame.lookAt(eye, focus)
	camera.FieldOfView = Config.CAMERA_FOV

	-- Weather follows the camera
	if weatherMode == "sky" then
		weatherPart.CFrame = CFrame.new(camX + 10, camY + 45, -8)
	elseif weatherMode == "ground" then
		weatherPart.CFrame = CFrame.new(camX + 10, -4, -10)
	elseif weatherMode then
		weatherPart.CFrame = CFrame.new(camX + 8, camY + 8, -6)
	end

	-- HUD
	if finalTime then
		hud:setTimer(finalTime)
	else
		local start = player:GetAttribute("RunStart")
		if typeof(start) == "number" then
			hud:setTimer(Workspace:GetServerTimeNow() - start)
		end
	end
	local span = GOAL_X - START_X
	local playerX = root and root.Position.X or camX
	hud:setProgress((playerX - START_X) / span, (kaiju.mouthPosition.X - START_X) / span)
	if chasing then
		hud:setDanger(gap, Config.KAIJU_DANGER_GAP)
	else
		hud:setDanger(nil, Config.KAIJU_DANGER_GAP)
	end

	local now = os.clock()
	if alive and now < slowUntil then
		hud:setBoost("🔥 " .. levelDef.hitText)
	elseif alive and now < boostUntil then
		hud:setBoost(string.format("⚡ SPEED BOOTS %ds", math.ceil(boostUntil - now)))
	else
		hud:setBoost("")
	end
end)
