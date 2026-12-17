-- Audio
-- Plays every sound effect and the background music for the local player.
--
-- Sound ids come from ReplicatedStorage.KaijuDashAudio (filled in by the server's AudioFinder, which
-- uses Config.AUDIO ids or searches the Creator Store). Ids can arrive a few seconds after the game
-- starts; sounds simply start working as soon as their id is known.
--
-- Extras on top of "play a sound":
--   * random pitch variation so repeated sounds don't feel robotic
--   * 3D sounds attached to parts (the kaiju's roar comes from its head, stomps from its feet)
--   * music that speeds up a little and gets louder as the kaiju closes in
--   * a heartbeat loop when the kaiju is very close
--   * music muffles when you die and ducks under the victory fanfare
--   * a music on/off switch
--   * one music track per level (falls back to the main "Music" track if a level's is missing)

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("KaijuDash"):WaitForChild("Config"))

export type PlayOptions = {
	volume: number?, -- multiplier on the sound's base volume
	pitch: number?, -- playback speed (1 = normal)
	vary: number?, -- random pitch spread, e.g. 0.08 = +/- 8%
	parent: Instance?, -- a BasePart makes the sound 3D, coming from that part
	rollOff: number?, -- for 3D sounds: distance at which it starts to fade
	maxLength: number?, -- fade the sound out after this many seconds
}

local Audio = {}
Audio.__index = Audio

local function newGroup(name: string, volume: number): SoundGroup
	local group = SoundService:FindFirstChild(name)
	if not (group and group:IsA("SoundGroup")) then
		group = Instance.new("SoundGroup")
		group.Name = name
		group.Parent = SoundService
	end
	group.Volume = volume
	return group :: SoundGroup
end

function Audio.new()
	local self = setmetatable({}, Audio)
	self.templates = {} :: { [string]: Sound }
	self.musicGroup = newGroup("KaijuDashMusic", Config.MUSIC_VOLUME)
	self.sfxGroup = newGroup("KaijuDashEffects", Config.SFX_VOLUME)

	self.musicEq = self.musicGroup:FindFirstChildOfClass("EqualizerSoundEffect") or Instance.new("EqualizerSoundEffect")
	self.musicEq.HighGain = 0
	self.musicEq.MidGain = 0
	self.musicEq.LowGain = 0
	self.musicEq.Parent = self.musicGroup

	self.music = nil :: Sound?
	self.musicName = nil :: string? -- which template the music loop was made from
	self.track = "Music" -- the track the current level wants
	self.heartbeat = nil :: Sound?
	self.musicOn = true
	self.intensity = 0
	self.danger = 0
	self.duck = 1 -- 1 = full music volume, lower while the fanfare plays
	self.duckTarget = 1

	task.spawn(function()
		self:_watchIds(ReplicatedStorage:WaitForChild("KaijuDashAudio", 15))
	end)
	return self
end

function Audio:_watchIds(folder: Instance?)
	if folder then
		for _, value in folder:GetChildren() do
			if value:IsA("StringValue") then
				self:_setId(value.Name, value.Value)
				value.Changed:Connect(function()
					self:_setId(value.Name, value.Value)
				end)
			end
		end
	else
		-- No server finder (e.g. scripts pasted without it): use ids typed into Config directly.
		for name, entry in Config.AUDIO do
			local id = entry.id
			if typeof(id) == "number" or (typeof(id) == "string" and id:match("^%d+$")) then
				id = "rbxassetid://" .. tostring(id)
			end
			self:_setId(name, id)
		end
	end
end

function Audio:_setId(name: string, soundId: string)
	local entry = Config.AUDIO[name]
	if not entry or typeof(soundId) ~= "string" or soundId == "" then
		return
	end
	local old = self.templates[name]
	if old then
		if old.SoundId == soundId then
			return
		end
		old:Destroy()
	end

	local template = Instance.new("Sound")
	template.Name = "KaijuDash_" .. name
	template.SoundId = soundId
	template.Volume = entry.volume or 0.6
	template.SoundGroup = entry.music and self.musicGroup or self.sfxGroup
	template.Parent = SoundService
	self.templates[name] = template
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ template })
		end)
	end)

	if entry.music then
		if name == self.track or name == "Music" or name == self.musicName then
			self:_startMusic(true)
		end
	elseif name == "Heartbeat" then
		if self.heartbeat then
			self.heartbeat:Destroy()
		end
		local beat = template:Clone()
		beat.Name = "KaijuDash_HeartbeatLoop"
		beat.Looped = true
		beat.Volume = 0
		beat.Parent = SoundService
		self.heartbeat = beat
		beat:Play()
	end
end

-- (Re)starts the music loop with the current level's track, or "Music" if it has no id yet.
function Audio:_startMusic(force: boolean?)
	local name = if self.templates[self.track] then self.track else "Music"
	local template = self.templates[name]
	if not template or (not force and name == self.musicName and self.music) then
		return
	end
	if self.music then
		if self.musicName == name and self.music.SoundId == template.SoundId then
			return
		end
		self.music:Destroy()
		self.music = nil
	end
	local music = template:Clone()
	music.Name = "KaijuDash_MusicLoop"
	music.Looped = true
	music.Parent = SoundService
	self.music = music
	self.musicName = name
	if self.musicOn then
		music:Play()
	end
end

-- Switches the background music, e.g. setTrack("MusicJungle") when entering the jungle.
function Audio:setTrack(name: string)
	if not Config.AUDIO[name] then
		name = "Music"
	end
	if self.track == name and self.music then
		return
	end
	self.track = name
	self:_startMusic()
end

function Audio:has(name: string): boolean
	return self.templates[name] ~= nil
end

-- Plays a one-shot sound. Returns the Sound (or nil if that sound has no id yet).
function Audio:play(name: string, options: PlayOptions?): Sound?
	local template = self.templates[name]
	if not template then
		return nil
	end
	local opts = options or {}
	local sound = template:Clone()
	local vary = opts.vary or 0
	sound.PlaybackSpeed = (opts.pitch or 1) * (1 + (math.random() * 2 - 1) * vary)
	sound.Volume = template.Volume * (opts.volume or 1)

	local parent = opts.parent
	if parent and parent:IsA("BasePart") then
		local near = opts.rollOff or 40
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = near
		sound.RollOffMaxDistance = near * 10
		sound.Parent = parent
	else
		sound.Parent = SoundService
	end
	sound:Play()

	if opts.maxLength then
		task.delay(opts.maxLength, function()
			if sound.Parent then
				TweenService:Create(sound, TweenInfo.new(0.25), { Volume = 0 }):Play()
			end
		end)
	end
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	Debris:AddItem(sound, math.max(12, (opts.maxLength or 0) + 1))
	return sound
end

-- 0 = calm, 1 = the kaiju is right behind you.
function Audio:setDanger(danger: number)
	self.danger = math.clamp(danger, 0, 1)
end

-- Music muffled (true) e.g. while you are dead.
function Audio:muffle(on: boolean)
	local info = TweenInfo.new(on and 0.25 or 0.8)
	TweenService:Create(self.musicEq, info, {
		HighGain = on and -30 or 0,
		MidGain = on and -12 or 0,
	}):Play()
end

-- Lowers the music for a while (under the victory fanfare). Call with 1 to restore.
function Audio:duckMusic(level: number)
	self.duckTarget = level
end

function Audio:setMusicEnabled(on: boolean)
	self.musicOn = on
	local music = self.music
	if music then
		if on then
			music:Resume()
			if not music.IsPlaying then
				music:Play()
			end
		else
			music:Pause()
		end
	end
end

function Audio:isMusicEnabled(): boolean
	return self.musicOn
end

-- Call every frame.
function Audio:update(dt: number)
	local blend = 1 - math.exp(-dt * 2.5)
	self.intensity += (self.danger - self.intensity) * blend
	self.duck += (self.duckTarget - self.duck) * (1 - math.exp(-dt * 3))

	local music = self.music
	local template = self.musicName and self.templates[self.musicName]
	if music and template then
		music.PlaybackSpeed = 1 + 0.08 * self.intensity
		music.Volume = template.Volume * (0.75 + 0.35 * self.intensity) * self.duck
	end

	local beat = self.heartbeat
	local beatTemplate = self.templates.Heartbeat
	if beat and beatTemplate then
		local level = math.clamp((self.intensity - 0.45) / 0.55, 0, 1)
		beat.Volume = beatTemplate.Volume * level * level
		beat.PlaybackSpeed = 1 + 0.35 * level
	end
end

return Audio
