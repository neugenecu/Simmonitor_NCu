-- AudioFinder
-- Works out which audio asset to use for each sound in Config.AUDIO and shares the result with every
-- player through ReplicatedStorage.KaijuDashAudio (one StringValue per sound, holding a SoundId).
--
-- Sounds with an `id` in Config use that. The rest are looked up in the Creator Store audio library
-- with AssetService:SearchAudioAsync, using each sound's keywords, when the server starts.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("KaijuDash"):WaitForChild("Config"))

local folder = Instance.new("Folder")
folder.Name = "KaijuDashAudio"

-- Accepts 1234567, "1234567", "rbxassetid://1234567" or any other content URL.
local function toSoundId(id: any): string
	if typeof(id) == "number" then
		return "rbxassetid://" .. tostring(math.floor(id))
	elseif typeof(id) == "string" and id ~= "" then
		if id:match("^%d+$") then
			return "rbxassetid://" .. id
		end
		return id
	end
	return ""
end

local values: { [string]: StringValue } = {}
for name, entry in Config.AUDIO do
	local value = Instance.new("StringValue")
	value.Name = name
	value.Value = toSoundId(entry.id)
	value:SetAttribute("Source", value.Value ~= "" and "Config" or "None")
	value.Parent = folder
	values[name] = value
end
folder.Parent = ReplicatedStorage

if not Config.AUDIO_AUTO_SEARCH then
	return
end

local function readId(item: any): number?
	if typeof(item) ~= "table" then
		return nil
	end
	local id = item.Id or item.AssetId or item.id or item.assetId
	return tonumber(id)
end

local warned = false
local function search(entry: any, keyword: string): (number?, string?)
	local params = Instance.new("AudioSearchParams")
	params.SearchKeyword = keyword
	params.AudioSubType = entry.music and Enum.AudioSubType.Music or Enum.AudioSubType.SoundEffect
	params.SortType = Enum.AudioSortType.Relevance
	params.MaxPageSize = 10
	if entry.min then
		params.MinDuration = entry.min
	end
	if entry.max then
		params.MaxDuration = entry.max
	end

	for attempt = 1, 3 do
		local ok, result = pcall(function()
			local pages = AssetService:SearchAudioAsync(params)
			return pages:GetCurrentPage()
		end)
		if ok then
			for _, item in result do
				local id = readId(item)
				if id then
					return id, tostring(item.Title or item.Name or "?")
				end
			end
			return nil, nil
		end
		if not warned then
			warned = true
			warn("[KaijuDash] Audio search failed (will retry):", result)
		end
		task.wait(2 * attempt) -- probably throttled; back off
	end
	return nil, nil
end

local found, missing = 0, {}
for _, name in Config.AUDIO_ORDER do
	local entry = Config.AUDIO[name]
	local value = values[name]
	if entry and value and value.Value == "" then
		for _, keyword in entry.search or {} do
			local id, title = search(entry, keyword)
			if id then
				value.Value = "rbxassetid://" .. tostring(id)
				value:SetAttribute("Source", "Search")
				value:SetAttribute("Title", title)
				print(
					string.format(
						'[KaijuDash] %s -> "%s" (rbxassetid://%d, search: %q)',
						name,
						title or "?",
						id,
						keyword
					)
				)
				found += 1
				break
			end
			task.wait(0.15)
		end
		if value.Value == "" then
			table.insert(missing, name)
		end
	end
end

if #missing > 0 then
	warn(
		"[KaijuDash] No audio found for: "
			.. table.concat(missing, ", ")
			.. ". Paste audio ids into Config.AUDIO to fill them in. (Audio search needs Roblox's web services;"
			.. " in Studio, try turning on Game Settings > Security > Enable Studio Access to API Services.)"
	)
else
	print(string.format("[KaijuDash] Audio ready (%d sounds found by search).", found))
end
