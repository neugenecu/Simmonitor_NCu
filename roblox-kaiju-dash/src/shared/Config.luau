--!strict
-- Kaiju Dash: Run Home!
-- Every tuning number for the game lives here. Tweak freely.

local Config = {}

Config.GAME_NAME = "KAIJU DASH: RUN HOME!"

-- The whole course is a side-scroller: players run toward +X and are locked to Z = LANE_Z.
Config.LANE_Z = 0

-- Player movement (a bit floatier and faster than default Roblox, for platformer feel)
Config.WALK_SPEED = 24
Config.JUMP_POWER = 62 -- with GRAVITY 160: ~12 studs high, ~18 studs long at full speed
Config.GRAVITY = 160
Config.JUMP_CUT_MULTIPLIER = 0.5 -- releasing jump early cuts upward speed (short hops)
Config.RESPAWN_TIME = 2

-- Camera
Config.CAMERA_DISTANCE = 52
Config.CAMERA_HEIGHT = 10 -- camera sits this far above the player...
Config.CAMERA_FOCUS_HEIGHT = 6 -- ...and looks at this point above them (leaves room to see the kaiju)
Config.CAMERA_FOV = 55
Config.CAMERA_LOOK_AHEAD = 7

-- The kaiju
Config.KAIJU_SCALE = 1.1
Config.KAIJU_Z = -24 -- it stomps along the street behind the lane
Config.KAIJU_GROUND_Y = -1
Config.KAIJU_START_GAP = 70 -- studs between its jaws and you when you (re)spawn
Config.KAIJU_GRACE_TIME = 3 -- seconds of head start
Config.KAIJU_BASE_SPEED = 13
Config.KAIJU_MAX_SPEED = 19.5
Config.KAIJU_ACCEL = 0.1 -- speed gained per second of chasing
Config.KAIJU_CATCHUP_GAP = 85 -- get further ahead than this and...
Config.KAIJU_CATCHUP_SPEED = 30 -- ...it sprints to close the gap
Config.KAIJU_CATCH_GAP = 4 -- jaws this close = caught
Config.KAIJU_DANGER_GAP = 30 -- screen starts glowing red below this
Config.KAIJU_STOP_BEFORE_HOME = 45 -- it never walks closer than this to your house

-- Atomic-ish fire breath
Config.FIREBALL_MIN_INTERVAL = 6
Config.FIREBALL_MAX_INTERVAL = 10
Config.FIREBALL_WINDUP = 1.1 -- back plates glow this long before it fires
Config.FIREBALL_SPEED = 55
Config.FIREBALL_HIT_RADIUS = 3.2
Config.FIREBALL_SLOW_SPEED = 11
Config.FIREBALL_SLOW_TIME = 1.6

-- Course objects
Config.SPRING_POWER = 105
Config.STOMP_BOUNCE = 48
Config.SPEED_BOOST_SPEED = 34
Config.SPEED_BOOST_TIME = 6
Config.FALLING_PLATFORM_DELAY = 0.6

--------------------------------------------------------------------------------
-- Audio
--
-- Every sound has two ways to get an audio file:
--   id     = an audio asset id you choose, e.g. "rbxassetid://1234567" or just 1234567.
--            If set, it is always used.
--   search = keywords. If `id` is empty and AUDIO_AUTO_SEARCH is on, the server searches the
--            Creator Store audio library (AssetService:SearchAudioAsync) when the game starts and
--            uses the best match. Check the Output window to see what was picked; if you don't
--            like one, find a better sound in the Creator Store and paste its id into `id`.
--
-- min / max = allowed length in seconds for search results. volume = base loudness (0 to 1).
--------------------------------------------------------------------------------

Config.AUDIO_AUTO_SEARCH = true
Config.MUSIC_VOLUME = 0.5 -- master volume for music
Config.SFX_VOLUME = 0.8 -- master volume for sound effects

Config.AUDIO = {
	-- Background music: loops all game, speeds up as the kaiju gets close
	Music = {
		id = "",
		music = true,
		search = { "chase", "action chase", "8 bit action", "intense action", "epic action" },
		min = 45,
		max = 600,
		volume = 0.45,
	},
	-- One track per world (the city uses "Music" above). If a world's track isn't found, "Music" plays.
	MusicJungle = {
		id = "",
		music = true,
		search = { "jungle adventure", "jungle drums", "tribal drums", "jungle" },
		min = 45,
		max = 600,
		volume = 0.45,
	},
	MusicVolcano = {
		id = "",
		music = true,
		search = { "volcano", "dark action", "boss battle", "intense drums" },
		min = 45,
		max = 600,
		volume = 0.45,
	},
	MusicSnow = {
		id = "",
		music = true,
		search = { "winter adventure", "snow", "ice level", "winter" },
		min = 45,
		max = 600,
		volume = 0.45,
	},
	-- Fanfare when you get home
	Win = { id = "", search = { "victory fanfare", "level complete", "fanfare", "victory" }, max = 10, volume = 0.8 },

	-- The kaiju
	Roar = {
		id = "",
		search = { "monster roar", "dinosaur roar", "creature roar", "roar" },
		min = 1,
		max = 6,
		volume = 1,
	},
	Stomp = { id = "", search = { "giant footstep", "heavy footstep", "stomp", "thud" }, max = 3, volume = 0.9 },
	Fireball = { id = "", search = { "fireball", "fire whoosh", "flame whoosh" }, max = 4, volume = 0.8 },
	Burn = { id = "", search = { "fire hit", "sizzle", "burn" }, max = 4, volume = 0.6 },
	Heartbeat = { id = "", search = { "heartbeat", "heart beat" }, min = 1, max = 8, volume = 0.7 },

	-- The player and the course
	Jump = { id = "", search = { "cartoon jump", "jump" }, max = 2, volume = 0.3 },
	Coin = { id = "", search = { "coin pickup", "coin collect", "coin" }, max = 2, volume = 0.45 },
	Bonk = { id = "", search = { "cartoon bonk", "bonk", "wood knock" }, max = 2, volume = 0.6 },
	PowerUp = { id = "", search = { "power up", "powerup", "level up" }, max = 4, volume = 0.7 },
	Spring = { id = "", search = { "boing", "spring boing", "cartoon spring" }, max = 3, volume = 0.7 },
	Squish = { id = "", search = { "squish", "cartoon splat", "splat" }, max = 2, volume = 0.7 },
	Crumble = { id = "", search = { "rock crumble", "crumble", "rubble" }, max = 4, volume = 0.5 },
	Checkpoint = { id = "", search = { "checkpoint", "success chime", "chime" }, max = 4, volume = 0.7 },
	Countdown = { id = "", search = { "countdown beep", "beep", "timer beep" }, max = 2, volume = 0.5 },
	Death = { id = "", search = { "game over", "fail sound", "lose" }, max = 5, volume = 0.7 },
	Geyser = { id = "", search = { "fire burst", "flame burst", "lava burst", "steam burst" }, max = 4, volume = 0.6 },
	Icicle = { id = "", search = { "ice crack", "ice break", "glass shatter" }, max = 3, volume = 0.6 },
}

-- The order the server looks sounds up in (most important first)
Config.AUDIO_ORDER = {
	"Music",
	"Roar",
	"Stomp",
	"Coin",
	"Fireball",
	"Win",
	"Jump",
	"Spring",
	"Squish",
	"Bonk",
	"PowerUp",
	"Checkpoint",
	"Death",
	"Burn",
	"Countdown",
	"Crumble",
	"Heartbeat",
	"MusicJungle",
	"MusicVolcano",
	"MusicSnow",
	"Geyser",
	"Icicle",
}

-- Save unlocked levels and best times between sessions
-- (needs a published game with Studio API access turned on)
Config.USE_DATASTORE = true
Config.DATASTORE_NAME = "KaijuDashProgress_v1"

-- Testing helper: set to true to open every level without beating the ones before it
Config.UNLOCK_ALL_LEVELS = false

return Config
