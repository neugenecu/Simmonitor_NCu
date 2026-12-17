-- Levels
-- The themed worlds of Kaiju Dash. Shared by the server (which builds each course with these colors
-- and materials) and the client (lighting, weather, music, kaiju colors and the level menu).
--
-- Each level is built at its own stretch of the lane: level N starts at x = (N - 1) * SPACING.
-- The course layouts themselves live in ServerScriptService/KaijuDashServer/LevelBuilder.

local Levels = {}

Levels.SPACING = 2000 -- studs between the start of one level and the next
Levels.GOAL_OFFSET = 905 -- where the goal shelter sits, measured from the level's start

local rgb = Color3.fromRGB

export type Palette = {
	grass: Color3,
	grassMat: Enum.Material,
	dirt: Color3,
	dirtMat: Enum.Material,
	brick: Color3,
	brickMat: Enum.Material,
	stone: Color3,
	stoneMat: Enum.Material,
	stoneDark: Color3,
	stoneDarkMat: Enum.Material,
	hazard: Color3,
	hazardMat: Enum.Material,
	hazardTransparency: number,
	hazardMessage: string,
	street: Color3,
	streetMat: Enum.Material,
	backGround: Color3,
	backGroundMat: Enum.Material,
	platform: Color3,
	platformMat: Enum.Material,
	crumbly: Color3,
	crumblyMat: Enum.Material,
	crumblyTransparency: number,
	enemy: Color3,
	enemyName: string,
	enemyMessage: string,
	spike: Color3,
	spikeMat: Enum.Material,
	spikeMessage: string,
	bar1: Color3,
	bar2: Color3,
	barMessage: string,
	barBlock: Color3,
	barBlockMat: Enum.Material,
	springPad: Color3,
	wood: Color3,
}

Levels.list = {
	----------------------------------------------------------------------------- 1
	{
		key = "City",
		name = "Downtown Dash",
		emoji = "🏙️",
		goalName = "your house",
		goalSign = "HOME",
		goalIcon = "🏠",
		music = "Music",
		kaijuSpeed = 1.0, -- multiplies the kaiju's speeds
		fireRate = 1.0, -- multiplies the time between fireballs (lower = more fireballs)
		hitText = "SCORCHED!",
		palette = {
			grass = rgb(96, 186, 72),
			grassMat = Enum.Material.Grass,
			dirt = rgb(138, 92, 56),
			dirtMat = Enum.Material.Ground,
			brick = rgb(184, 92, 52),
			brickMat = Enum.Material.Brick,
			stone = rgb(156, 156, 168),
			stoneMat = Enum.Material.Cobblestone,
			stoneDark = rgb(110, 110, 124),
			stoneDarkMat = Enum.Material.Slate,
			hazard = rgb(255, 96, 24),
			hazardMat = Enum.Material.Neon,
			hazardTransparency = 0,
			hazardMessage = "You fell into the lava!",
			street = rgb(58, 60, 68),
			streetMat = Enum.Material.Asphalt,
			backGround = rgb(150, 150, 150),
			backGroundMat = Enum.Material.Concrete,
			platform = rgb(110, 90, 220),
			platformMat = Enum.Material.SmoothPlastic,
			crumbly = rgb(196, 150, 96),
			crumblyMat = Enum.Material.Sandstone,
			crumblyTransparency = 0,
			enemy = rgb(232, 78, 52),
			enemyName = "Crab",
			enemyMessage = "A crab pinched you!",
			spike = rgb(90, 92, 100),
			spikeMat = Enum.Material.Metal,
			spikeMessage = "Ouch! Spikes!",
			bar1 = rgb(255, 120, 30),
			bar2 = rgb(255, 200, 60),
			barMessage = "Burned by a fire bar!",
			barBlock = rgb(110, 110, 124),
			barBlockMat = Enum.Material.Basalt,
			springPad = rgb(235, 60, 70),
			wood = rgb(150, 100, 60),
		},
		kaiju = {
			skin = rgb(58, 82, 64),
			dark = rgb(38, 56, 44),
			belly = rgb(132, 140, 104),
			plate = rgb(214, 206, 180),
			glow = rgb(255, 150, 40),
			eye = rgb(255, 220, 60),
			fire = rgb(255, 110, 30),
		},
		lighting = {
			ClockTime = 15.2,
			Brightness = 2.4,
			Ambient = rgb(95, 95, 110),
			OutdoorAmbient = rgb(150, 150, 165),
			atmosphere = {
				Density = 0.2,
				Offset = 0.05,
				Color = rgb(205, 220, 240),
				Decay = rgb(130, 150, 180),
				Glare = 0.15,
				Haze = 1,
			},
			color = { Saturation = 0.18, Contrast = 0.06, TintColor = rgb(255, 255, 255) },
		},
		weather = nil,
	},
	----------------------------------------------------------------------------- 2
	{
		key = "Jungle",
		name = "Jungle Stampede",
		emoji = "🌴",
		goalName = "the treehouse",
		goalSign = "TREEHOUSE",
		goalIcon = "🛖",
		music = "MusicJungle",
		kaijuSpeed = 1.06,
		fireRate = 0.92,
		hitText = "SLIMED!",
		palette = {
			grass = rgb(58, 150, 48),
			grassMat = Enum.Material.LeafyGrass,
			dirt = rgb(92, 64, 40),
			dirtMat = Enum.Material.Mud,
			brick = rgb(176, 124, 72),
			brickMat = Enum.Material.WoodPlanks,
			stone = rgb(122, 88, 60),
			stoneMat = Enum.Material.Wood,
			stoneDark = rgb(76, 130, 58),
			stoneDarkMat = Enum.Material.Grass,
			hazard = rgb(66, 112, 64),
			hazardMat = Enum.Material.Glass,
			hazardTransparency = 0.1,
			hazardMessage = "You sank in the swamp!",
			street = rgb(112, 82, 52),
			streetMat = Enum.Material.Ground,
			backGround = rgb(70, 122, 52),
			backGroundMat = Enum.Material.Grass,
			platform = rgb(124, 82, 46),
			platformMat = Enum.Material.Wood,
			crumbly = rgb(112, 156, 70),
			crumblyMat = Enum.Material.Grass,
			crumblyTransparency = 0,
			enemy = rgb(96, 46, 150),
			enemyName = "Beetle",
			enemyMessage = "A beetle bit you!",
			spike = rgb(48, 92, 40),
			spikeMat = Enum.Material.Wood,
			spikeMessage = "Ouch! Thorns!",
			bar1 = rgb(70, 170, 60),
			bar2 = rgb(170, 220, 70),
			barMessage = "Spinning thorns got you!",
			barBlock = rgb(100, 70, 45),
			barBlockMat = Enum.Material.Wood,
			springPad = rgb(220, 50, 60),
			wood = rgb(120, 80, 45),
		},
		kaiju = {
			skin = rgb(72, 104, 50),
			dark = rgb(46, 72, 36),
			belly = rgb(152, 144, 92),
			plate = rgb(196, 188, 140),
			glow = rgb(160, 255, 80),
			eye = rgb(255, 140, 40),
			fire = rgb(140, 240, 70),
		},
		lighting = {
			ClockTime = 16.8,
			Brightness = 2.2,
			Ambient = rgb(80, 100, 70),
			OutdoorAmbient = rgb(130, 160, 120),
			atmosphere = {
				Density = 0.32,
				Offset = 0.1,
				Color = rgb(190, 220, 170),
				Decay = rgb(90, 130, 80),
				Glare = 0.3,
				Haze = 1.6,
			},
			color = { Saturation = 0.25, Contrast = 0.05, TintColor = rgb(240, 255, 230) },
		},
		-- Fireflies drifting in the air
		weather = {
			mode = "air",
			color = rgb(210, 255, 120),
			lightEmission = 1,
			size = { 0.15, 0.3 },
			rate = 20,
			speed = { 0.5, 2 },
			lifetime = { 3, 6 },
			acceleration = Vector3.new(0, 0.3, 0),
			spread = 180,
		},
	},
	----------------------------------------------------------------------------- 3
	{
		key = "Volcano",
		name = "Volcano Valley",
		emoji = "🌋",
		goalName = "the bunker",
		goalSign = "BUNKER",
		goalIcon = "🛡️",
		music = "MusicVolcano",
		kaijuSpeed = 1.12,
		fireRate = 0.84,
		hitText = "SCORCHED!",
		palette = {
			grass = rgb(66, 60, 60),
			grassMat = Enum.Material.Basalt,
			dirt = rgb(96, 44, 32),
			dirtMat = Enum.Material.CrackedLava,
			brick = rgb(40, 34, 46),
			brickMat = Enum.Material.Basalt,
			stone = rgb(84, 74, 72),
			stoneMat = Enum.Material.Basalt,
			stoneDark = rgb(52, 46, 46),
			stoneDarkMat = Enum.Material.Slate,
			hazard = rgb(255, 90, 20),
			hazardMat = Enum.Material.Neon,
			hazardTransparency = 0,
			hazardMessage = "You fell into the lava!",
			street = rgb(52, 46, 46),
			streetMat = Enum.Material.Basalt,
			backGround = rgb(72, 56, 50),
			backGroundMat = Enum.Material.Rock,
			platform = rgb(64, 58, 64),
			platformMat = Enum.Material.Basalt,
			crumbly = rgb(112, 82, 62),
			crumblyMat = Enum.Material.Rock,
			crumblyTransparency = 0,
			enemy = rgb(230, 104, 32),
			enemyName = "Magma Crab",
			enemyMessage = "A magma crab pinched you!",
			spike = rgb(34, 28, 40),
			spikeMat = Enum.Material.Basalt,
			spikeMessage = "Ouch! Obsidian spikes!",
			bar1 = rgb(255, 120, 30),
			bar2 = rgb(255, 200, 60),
			barMessage = "Burned by a fire bar!",
			barBlock = rgb(52, 46, 46),
			barBlockMat = Enum.Material.Basalt,
			springPad = rgb(255, 150, 40),
			wood = rgb(90, 60, 40),
		},
		kaiju = {
			skin = rgb(52, 46, 50),
			dark = rgb(30, 28, 30),
			belly = rgb(112, 72, 60),
			plate = rgb(120, 100, 92),
			glow = rgb(255, 110, 20),
			eye = rgb(255, 60, 30),
			fire = rgb(255, 90, 20),
		},
		lighting = {
			ClockTime = 18.1,
			Brightness = 1.6,
			Ambient = rgb(110, 60, 50),
			OutdoorAmbient = rgb(160, 90, 70),
			atmosphere = {
				Density = 0.38,
				Offset = 0.2,
				Color = rgb(255, 150, 100),
				Decay = rgb(120, 50, 40),
				Glare = 0.6,
				Haze = 2.2,
			},
			color = { Saturation = 0.2, Contrast = 0.12, TintColor = rgb(255, 225, 210) },
		},
		-- Embers rising from the ground
		weather = {
			mode = "ground",
			color = rgb(255, 140, 40),
			lightEmission = 1,
			size = { 0.15, 0.35 },
			rate = 50,
			speed = { 6, 14 },
			lifetime = { 3, 5 },
			acceleration = Vector3.new(0, 2, 0),
			spread = 25,
		},
	},
	----------------------------------------------------------------------------- 4
	{
		key = "Snow",
		name = "Frozen Peaks",
		emoji = "❄️",
		goalName = "the cabin",
		goalSign = "CABIN",
		goalIcon = "🏡",
		music = "MusicSnow",
		kaijuSpeed = 1.18,
		fireRate = 0.76,
		hitText = "FROZEN!",
		palette = {
			grass = rgb(240, 245, 255),
			grassMat = Enum.Material.Snow,
			dirt = rgb(150, 176, 204),
			dirtMat = Enum.Material.Glacier,
			brick = rgb(170, 212, 240),
			brickMat = Enum.Material.Ice,
			stone = rgb(190, 200, 216),
			stoneMat = Enum.Material.Rock,
			stoneDark = rgb(232, 240, 250),
			stoneDarkMat = Enum.Material.Snow,
			hazard = rgb(70, 150, 225),
			hazardMat = Enum.Material.Glass,
			hazardTransparency = 0.15,
			hazardMessage = "You fell into the freezing water!",
			street = rgb(226, 232, 242),
			streetMat = Enum.Material.Snow,
			backGround = rgb(236, 242, 250),
			backGroundMat = Enum.Material.Snow,
			platform = rgb(150, 202, 240),
			platformMat = Enum.Material.Ice,
			crumbly = rgb(196, 228, 250),
			crumblyMat = Enum.Material.Ice,
			crumblyTransparency = 0.25,
			enemy = rgb(240, 244, 255),
			enemyName = "Snow Crab",
			enemyMessage = "A snow crab pinched you!",
			spike = rgb(180, 222, 250),
			spikeMat = Enum.Material.Ice,
			spikeMessage = "Ouch! Ice spikes!",
			bar1 = rgb(120, 200, 255),
			bar2 = rgb(220, 240, 255),
			barMessage = "Frozen by an ice bar!",
			barBlock = rgb(150, 170, 190),
			barBlockMat = Enum.Material.Rock,
			springPad = rgb(90, 170, 255),
			wood = rgb(120, 84, 56),
		},
		kaiju = {
			skin = rgb(200, 214, 230),
			dark = rgb(150, 170, 192),
			belly = rgb(236, 240, 246),
			plate = rgb(176, 216, 250),
			glow = rgb(90, 200, 255),
			eye = rgb(80, 220, 255),
			fire = rgb(120, 210, 255),
		},
		lighting = {
			ClockTime = 10.5,
			Brightness = 2.8,
			Ambient = rgb(120, 130, 150),
			OutdoorAmbient = rgb(170, 185, 210),
			atmosphere = {
				Density = 0.3,
				Offset = 0.1,
				Color = rgb(220, 235, 255),
				Decay = rgb(170, 190, 220),
				Glare = 0.2,
				Haze = 1.4,
			},
			color = { Saturation = -0.05, Contrast = 0.05, TintColor = rgb(235, 245, 255) },
		},
		-- Falling snow
		weather = {
			mode = "sky",
			color = rgb(255, 255, 255),
			lightEmission = 0.4,
			size = { 0.25, 0.5 },
			rate = 140,
			speed = { 6, 12 },
			lifetime = { 6, 9 },
			acceleration = Vector3.new(1.5, -1, 0),
			spread = 15,
		},
	},
}

function Levels.get(index: number)
	return Levels.list[math.clamp(index, 1, #Levels.list)]
end

function Levels.origin(index: number): number
	return (index - 1) * Levels.SPACING
end

-- Which level a world x position belongs to
function Levels.indexAt(x: number): number
	return math.clamp(math.floor(x / Levels.SPACING) + 1, 1, #Levels.list)
end

-- Sets the sky, fog and color grading for a level. Runs on the server for the default look and on
-- each client when that player changes level (lighting changes made on a client stay on that client).
function Levels.applyLighting(def)
	local Lighting = game:GetService("Lighting")
	local light = def.lighting
	Lighting.ClockTime = light.ClockTime
	Lighting.Brightness = light.Brightness
	Lighting.Ambient = light.Ambient
	Lighting.OutdoorAmbient = light.OutdoorAmbient
	Lighting.GlobalShadows = true

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	for key, value in light.atmosphere do
		(atmosphere :: any)[key] = value
	end

	local cc = Lighting:FindFirstChild("KaijuDashColor") :: ColorCorrectionEffect?
	if not cc then
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "KaijuDashColor"
		effect.Parent = Lighting
		cc = effect
	end
	for key, value in light.color do
		(cc :: any)[key] = value
	end
end

return Levels
