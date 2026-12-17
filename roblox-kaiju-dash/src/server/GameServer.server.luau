-- GameServer
-- Builds the level, spawns players at their checkpoint, counts coins, and decides who made it home.
-- The kaiju itself runs on each player's own client (every player gets a personal kaiju chasing them),
-- which keeps the chase smooth even with lag.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

-- We spawn characters ourselves so they always appear at their own checkpoint.
Players.CharacterAutoLoads = false

local Shared = ReplicatedStorage:WaitForChild("KaijuDash")
local Config = require(Shared:WaitForChild("Config"))
local LevelBuilder = require(script.Parent:WaitForChild("LevelBuilder"))

--------------------------------------------------------------------------------
-- World setup
--------------------------------------------------------------------------------

Workspace.Gravity = Config.GRAVITY

-- If this was pasted into the default Baseplate template, clear the template's floor and spawn.
for _, name in { "Baseplate", "SpawnLocation" } do
	local leftover = Workspace:FindFirstChild(name)
	if leftover and leftover:IsA("BasePart") then
		leftover:Destroy()
	end
end

Lighting.ClockTime = 15.2
Lighting.Brightness = 2.4
Lighting.Ambient = Color3.fromRGB(95, 95, 110)
Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 165)
Lighting.GlobalShadows = true
if not Lighting:FindFirstChildOfClass("Atmosphere") then
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.2
	atmosphere.Offset = 0.05
	atmosphere.Color = Color3.fromRGB(205, 220, 240)
	atmosphere.Decay = Color3.fromRGB(130, 150, 180)
	atmosphere.Glare = 0.15
	atmosphere.Haze = 1
	atmosphere.Parent = Lighting
end
if not Lighting:FindFirstChild("KaijuDashColor") then
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "KaijuDashColor"
	cc.Saturation = 0.18
	cc.Contrast = 0.06
	cc.Parent = Lighting
end

local level = LevelBuilder.build()

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

local remotes = Instance.new("Folder")
remotes.Name = "KaijuDashRemotes"
local function newRemote(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local RunEvent = newRemote("RunEvent") -- server -> client: "Checkpoint", "Win", "RunReset", "Announce"
local RequestDeath = newRemote("RequestDeath") -- client -> server: caught by the kaiju, spikes, lava...
local Collected = newRemote("Collected") -- client -> server: ("Coin" | "Block", id)
local RequestRestart = newRemote("RequestRestart") -- client -> server: start a fresh run
remotes.Parent = ReplicatedStorage

--------------------------------------------------------------------------------
-- Lookups for coins / blocks so the server can sanity-check pickups
--------------------------------------------------------------------------------

local coinsById: { [number]: BasePart } = {}
for _, coin in CollectionService:GetTagged("Coin") do
	coinsById[coin:GetAttribute("CoinId")] = coin
end
local blocksById: { [number]: BasePart } = {}
for i, block in CollectionService:GetTagged("MysteryBlock") do
	block:SetAttribute("BlockId", i)
	blocksById[i] = block
end

--------------------------------------------------------------------------------
-- Player state
--------------------------------------------------------------------------------

type RunState = {
	checkpoint: number,
	runStart: number,
	coins: { [number]: boolean },
	blocks: { [number]: boolean },
	runCoins: number,
	deaths: number,
	won: boolean,
	bestTime: number?,
}

local states: { [Player]: RunState } = {}

local bestStore: OrderedDataStore? = nil
if Config.USE_DATASTORE then
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.DATASTORE_NAME)
	end)
	if ok then
		bestStore = store
	end
end

local function formatTime(seconds: number): string
	local minutes = math.floor(seconds / 60)
	return string.format("%d:%05.2f", minutes, seconds - minutes * 60)
end

local function getStat(player: Player, name: string): ValueBase?
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild(name) :: ValueBase?
end

local function setBestDisplay(player: Player, best: number?)
	local stat = getStat(player, "Best") :: StringValue?
	if stat then
		stat.Value = best and formatTime(best) or "--"
	end
end

local function spawnPlayer(player: Player)
	local state = states[player]
	if not state or not player.Parent then
		return
	end
	local spawn = level.checkpoints[state.checkpoint] or level.checkpoints[1]
	player.RespawnLocation = spawn
	player:SetAttribute("Checkpoint", state.checkpoint)
	player:SetAttribute("CheckpointX", spawn.Position.X)
	player:LoadCharacter()
end

local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.UseJumpPower = true
	humanoid.JumpPower = Config.JUMP_POWER
	humanoid.WalkSpeed = Config.WALK_SPEED

	humanoid.Died:Connect(function()
		local state = states[player]
		if state then
			state.deaths += 1
		end
		task.delay(Config.RESPAWN_TIME, function()
			if player.Parent and player.Character == character then
				spawnPlayer(player)
			end
		end)
	end)
end

local function startRun(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.checkpoint = 1
	state.runStart = Workspace:GetServerTimeNow()
	state.coins = {}
	state.blocks = {}
	state.runCoins = 0
	state.deaths = 0
	state.won = false
	player:SetAttribute("RunStart", state.runStart)
	player:SetAttribute("Won", false)
	RunEvent:FireClient(player, "RunReset")
	spawnPlayer(player)
end

local function loadBest(player: Player)
	if not bestStore then
		return
	end
	local store = bestStore :: OrderedDataStore
	local ok, value = pcall(function()
		return store:GetAsync(tostring(player.UserId))
	end)
	local state = states[player]
	if ok and typeof(value) == "number" and state then
		state.bestTime = value / 1000
		setBestDisplay(player, state.bestTime)
	end
end

local function saveBest(player: Player, seconds: number)
	if not bestStore then
		return
	end
	local store = bestStore :: OrderedDataStore
	local ms = math.floor(seconds * 1000)
	task.spawn(function()
		local ok, err = pcall(function()
			store:UpdateAsync(tostring(player.UserId), function(old)
				if typeof(old) == "number" and old <= ms then
					return nil
				end
				return ms
			end)
		end)
		if not ok then
			warn("[KaijuDash] Could not save best time (publish the game and enable Studio API access to save):", err)
		end
	end)
end

local function onPlayerAdded(player: Player)
	if states[player] then
		return
	end
	states[player] = {
		checkpoint = 1,
		runStart = Workspace:GetServerTimeNow(),
		coins = {},
		blocks = {},
		runCoins = 0,
		deaths = 0,
		won = false,
		bestTime = nil,
	}

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Parent = stats
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = stats
	local best = Instance.new("StringValue")
	best.Name = "Best"
	best.Value = "--"
	best.Parent = stats
	stats.Parent = player
	player.DevEnableMouseLock = false -- shift-lock would spin the character away from the side view

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	task.spawn(loadBest, player)
	startRun(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)

--------------------------------------------------------------------------------
-- Touch triggers: checkpoints and the front door of home
--------------------------------------------------------------------------------

local function playerFromHit(hit: BasePart): (Player?, Humanoid?)
	local model = hit:FindFirstAncestorOfClass("Model")
	if not model then
		return nil, nil
	end
	local player = Players:GetPlayerFromCharacter(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not player or not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return player, humanoid
end

for _, trigger in CollectionService:GetTagged("CheckpointTrigger") do
	local index = trigger:GetAttribute("Index") :: number
	trigger.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		local state = player and states[player]
		if not player or not state or state.won or index <= state.checkpoint then
			return
		end
		state.checkpoint = index
		local spawn = level.checkpoints[index]
		player.RespawnLocation = spawn
		player:SetAttribute("Checkpoint", index)
		player:SetAttribute("CheckpointX", spawn.Position.X)
		RunEvent:FireClient(player, "Checkpoint", index)
	end)
end

level.goal.Touched:Connect(function(hit)
	local player = playerFromHit(hit)
	local state = player and states[player]
	if not player or not state or state.won then
		return
	end
	state.won = true
	player:SetAttribute("Won", true)
	local elapsed = Workspace:GetServerTimeNow() - state.runStart

	local wins = getStat(player, "Wins") :: IntValue?
	if wins then
		wins.Value += 1
	end
	local isNewBest = state.bestTime == nil or elapsed < (state.bestTime :: number)
	if isNewBest then
		state.bestTime = elapsed
		setBestDisplay(player, elapsed)
		saveBest(player, elapsed)
	end

	RunEvent:FireClient(player, "Win", {
		time = elapsed,
		best = state.bestTime,
		newBest = isNewBest,
		coins = state.runCoins,
		deaths = state.deaths,
	})
	for _, other in Players:GetPlayers() do
		if other ~= player then
			RunEvent:FireClient(
				other,
				"Announce",
				string.format("%s made it home in %s!", player.DisplayName, formatTime(elapsed))
			)
		end
	end
end)

--------------------------------------------------------------------------------
-- Client requests
--------------------------------------------------------------------------------

RequestDeath.OnServerEvent:Connect(function(player)
	local state = states[player]
	if not state or state.won then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = 0
	end
end)

Collected.OnServerEvent:Connect(function(player, kind, id)
	local state = states[player]
	if not state or typeof(id) ~= "number" then
		return
	end
	local part: BasePart?
	if kind == "Coin" then
		if state.coins[id] then
			return
		end
		part = coinsById[id]
	elseif kind == "Block" then
		if state.blocks[id] then
			return
		end
		part = blocksById[id]
		if part and part:GetAttribute("Reward") ~= "Coin" then
			part = nil
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not part or not root or (root.Position - part.Position).Magnitude > 16 then
		return
	end
	if kind == "Coin" then
		state.coins[id] = true
	else
		state.blocks[id] = true
	end
	state.runCoins += 1
	local coins = getStat(player, "Coins") :: IntValue?
	if coins then
		coins.Value += 1
	end
end)

local lastRestart: { [Player]: number } = {}
RequestRestart.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if lastRestart[player] and now - lastRestart[player] < 1.5 then
		return
	end
	lastRestart[player] = now
	startRun(player)
end)
Players.PlayerRemoving:Connect(function(player)
	lastRestart[player] = nil
end)
