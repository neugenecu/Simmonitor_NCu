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

-- Optional sounds. Paste any audio asset id you own or that is public, e.g. "rbxassetid://123456".
-- Left empty, the game simply plays no sound for that event.
Config.SOUNDS = {
	Roar = "",
	Stomp = "",
	Fireball = "",
	Coin = "",
	Jump = "",
	Spring = "",
	Win = "",
	Music = "",
}

-- Save best times between sessions (needs a published game with Studio API access turned on)
Config.USE_DATASTORE = true
Config.DATASTORE_NAME = "KaijuDashBestTimes_v1"

return Config
