-- GameServer
-- Builds every level, spawns players at their checkpoint, counts coins, unlocks the next level when
-- a player reaches the goal, and saves progress. The kaiju itself runs on each player's own client
-- (every player gets a personal kaiju chasing them), which keeps the chase smooth even with lag.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

-- We spawn characters ourselves so they always appear at their own checkpoint.
Players.CharacterAutoLoads = false

local Shared = ReplicatedStorage:WaitForChild("KaijuDash")
local Config = require(Shared:WaitForChild("Config"))
local Levels = require(Shared:WaitForChild("Levels"))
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

-- Default look (each client switches the lighting to match the level its player is on)
Levels.applyLighting(Levels.list[1])

local levels = LevelBuilder.build()
local LEVEL_COUNT = #levels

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
-- server -> client: "Checkpoint", "Win", "RunReset", "Announce", "Progress"
local RunEvent = newRemote("RunEvent")
local RequestDeath = newRemote("RequestDeath") -- client -> server: caught by the kaiju, spikes, lava...
local Collected = newRemote("Collected") -- client -> server: ("Coin" | "Block", id)
local RequestRestart = newRemote("RequestRestart") -- client -> server: (levelIndex?) start a fresh run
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
	level: number,
	unlocked: number,
	bests: { [number]: number },
	checkpoint: number,
	runStart: number,
	coins: { [number]: boolean },
	blocks: { [number]: boolean },
	runCoins: number,
	deaths: number,
	won: boolean,
}

local states: { [Player]: RunState } = {}

local progressStore: DataStore? = nil
if Config.USE_DATASTORE then
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if ok then
		progressStore = store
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

-- Tells the client which levels are open and its best times (for the level menu)
local function sendProgress(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local bests = {}
	for i = 1, LEVEL_COUNT do
		bests[i] = state.bests[i] or false -- false keeps the array without holes over the network
	end
	player:SetAttribute("Unlocked", state.unlocked)
	local stat = getStat(player, "Level") :: IntValue?
	if stat then
		stat.Value = state.unlocked
	end
	RunEvent:FireClient(player, "Progress", { unlocked = state.unlocked, bests = bests, count = LEVEL_COUNT })
end

local function loadProgress(player: Player)
	local store = progressStore
	if not store then
		return
	end
	local ok, data = pcall(function()
		return (store :: DataStore):GetAsync("u" .. player.UserId)
	end)
	local state = states[player]
	if not state or not player.Parent then
		return
	end
	if not ok then
		warn("[KaijuDash] Could not load progress (publish the game and enable Studio API access to save):", data)
		return
	end
	if typeof(data) ~= "table" then
		return
	end
	if typeof(data.unlocked) == "number" then
		state.unlocked = math.clamp(math.max(state.unlocked, math.floor(data.unlocked)), 1, LEVEL_COUNT)
	end
	if typeof(data.bests) == "table" then
		for key, ms in data.bests do
			local index = tonumber(key)
			if index and typeof(ms) == "number" and index >= 1 and index <= LEVEL_COUNT then
				local seconds = ms / 1000
				if not state.bests[index] or seconds < state.bests[index] then
					state.bests[index] = seconds
				end
			end
		end
	end
	sendProgress(player)
end

local function saveProgress(player: Player)
	local store = progressStore
	local state = states[player]
	if not store or not state then
		return
	end
	local unlocked = state.unlocked
	local bests = {}
	for index, seconds in state.bests do
		bests[tostring(index)] = math.floor(seconds * 1000)
	end
	task.spawn(function()
		local ok, err = pcall(function()
			(store :: DataStore):UpdateAsync("u" .. player.UserId, function(old)
				local merged = { unlocked = unlocked, bests = {} }
				if typeof(old) == "table" then
					if typeof(old.unlocked) == "number" then
						merged.unlocked = math.max(merged.unlocked, old.unlocked)
					end
					if typeof(old.bests) == "table" then
						for key, ms in old.bests do
							if typeof(ms) == "number" then
								merged.bests[key] = ms
							end
						end
					end
				end
				for key, ms in bests do
					local previous = merged.bests[key]
					if not previous or ms < previous then
						merged.bests[key] = ms
					end
				end
				return merged
			end)
		end)
		if not ok then
			warn("[KaijuDash] Could not save progress (publish the game and enable Studio API access to save):", err)
		end
	end)
end

local function spawnPlayer(player: Player)
	local state = states[player]
	if not state or not player.Parent then
		return
	end
	local level = levels[state.level]
	local spawn = level.checkpoints[state.checkpoint] or level.checkpoints[1]
	player.RespawnLocation = spawn
	player:SetAttribute("Level", state.level)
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

local function startRun(player: Player, levelIndex: number?)
	local state = states[player]
	if not state then
		return
	end
	if levelIndex then
		state.level = math.clamp(levelIndex, 1, state.unlocked)
	end
	state.checkpoint = 1
	state.runStart = Workspace:GetServerTimeNow()
	state.coins = {}
	state.blocks = {}
	state.runCoins = 0
	state.deaths = 0
	state.won = false
	player:SetAttribute("Level", state.level)
	player:SetAttribute("RunStart", state.runStart)
	player:SetAttribute("Won", false)
	RunEvent:FireClient(player, "RunReset", { level = state.level })
	spawnPlayer(player)
end

local function onPlayerAdded(player: Player)
	if states[player] then
		return
	end
	states[player] = {
		level = 1,
		unlocked = if Config.UNLOCK_ALL_LEVELS then LEVEL_COUNT else 1,
		bests = {},
		checkpoint = 1,
		runStart = Workspace:GetServerTimeNow(),
		coins = {},
		blocks = {},
		runCoins = 0,
		deaths = 0,
		won = false,
	}

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local level = Instance.new("IntValue")
	level.Name = "Level"
	level.Value = 1
	level.Parent = stats
	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Parent = stats
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = stats
	stats.Parent = player
	player.DevEnableMouseLock = false -- shift-lock would spin the character away from the side view

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	startRun(player, 1)
	sendProgress(player)
	task.spawn(loadProgress, player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

--------------------------------------------------------------------------------
-- Touch triggers: checkpoints and each level's goal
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
	local levelIndex = trigger:GetAttribute("Level") :: number
	trigger.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		local state = player and states[player]
		if not player or not state or state.won or state.level ~= levelIndex or index <= state.checkpoint then
			return
		end
		local spawn = levels[levelIndex].checkpoints[index]
		if not spawn then
			return
		end
		state.checkpoint = index
		player.RespawnLocation = spawn
		player:SetAttribute("Checkpoint", index)
		player:SetAttribute("CheckpointX", spawn.Position.X)
		RunEvent:FireClient(player, "Checkpoint", index)
	end)
end

local function onGoal(player: Player, levelIndex: number)
	local state = states[player]
	if not state or state.won or state.level ~= levelIndex then
		return
	end
	state.won = true
	player:SetAttribute("Won", true)
	local elapsed = Workspace:GetServerTimeNow() - state.runStart
	local def = levels[levelIndex].def

	local wins = getStat(player, "Wins") :: IntValue?
	if wins then
		wins.Value += 1
	end
	local previousBest = state.bests[levelIndex]
	local isNewBest = previousBest == nil or elapsed < previousBest
	if isNewBest then
		state.bests[levelIndex] = elapsed
	end
	local isLast = levelIndex >= LEVEL_COUNT
	local newlyUnlocked = false
	if not isLast and state.unlocked < levelIndex + 1 then
		state.unlocked = levelIndex + 1
		newlyUnlocked = true
	end
	if isNewBest or newlyUnlocked then
		saveProgress(player)
	end
	sendProgress(player)

	RunEvent:FireClient(player, "Win", {
		level = levelIndex,
		levelName = def.name,
		goalName = def.goalName,
		isLast = isLast,
		unlockedNext = newlyUnlocked,
		time = elapsed,
		best = state.bests[levelIndex],
		newBest = isNewBest,
		coins = state.runCoins,
		deaths = state.deaths,
	})
	for _, other in Players:GetPlayers() do
		if other ~= player then
			RunEvent:FireClient(
				other,
				"Announce",
				string.format(
					"%s reached %s (level %d) in %s!",
					player.DisplayName,
					def.goalName,
					levelIndex,
					formatTime(elapsed)
				)
			)
		end
	end
end

for _, level in levels do
	local levelIndex = level.index
	level.goal.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if player then
			onGoal(player, levelIndex)
		end
	end)
end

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
RequestRestart.OnServerEvent:Connect(function(player, levelIndex)
	local now = os.clock()
	if lastRestart[player] and now - lastRestart[player] < 1 then
		return
	end
	lastRestart[player] = now
	local state = states[player]
	if not state then
		return
	end
	local target: number? = nil
	if typeof(levelIndex) == "number" and levelIndex == levelIndex then -- (rejects NaN)
		target = math.floor(levelIndex)
		if target < 1 or target > state.unlocked then
			return
		end
	end
	startRun(player, target)
end)

Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
	lastRestart[player] = nil
end)
