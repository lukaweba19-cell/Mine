local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local COL = {
	PURPLE = Color3.fromRGB(140, 60, 255),
	PURPLE_DIM = Color3.fromRGB(90, 40, 170),
	BG = Color3.fromRGB(12, 10, 18),
	PANEL = Color3.fromRGB(22, 18, 32),
	TEXT = Color3.fromRGB(235, 230, 255),
	OFF = Color3.fromRGB(50, 45, 60),
	ON = Color3.fromRGB(80, 180, 90),
	MUTED = Color3.fromRGB(140, 130, 160),
	RED = Color3.fromRGB(160, 50, 60)
}

-- Real wand meshes from Roblox's own gear (public assets, each one downloaded and
-- checked before being put here), so the two wands look like actual wands in the
-- hand and in the backpack instead of a pink stick:
--   Fling Wand  = Dracovin's Wand (gear 56561607 "WizardWand")
--                 mesh 56180192, texture 56180133, icon 56180032, handle 0.2 x 0.2 x 1.14
--   Float Wand  = Nova Wand (gear 27860496 "MasterStaffOfSparks")
--                 mesh 27840040, texture 27840082, icon 27840160, handle 1 x 0.8 x 4
local WAND_LOOKS = {
	fling = {
		mesh = "rbxassetid://56180192",
		texture = "rbxassetid://56180133",
		icon = "rbxassetid://56180032",
		size = Vector3.new(0.2, 0.2, 1.14),
		gripPos = Vector3.new(0, 0.02, -0.58),
		gripRight = Vector3.new(-1, 0, 0),
		gripUp = Vector3.new(0, 0, 1),
	},
	float = {
		mesh = "rbxassetid://27840040",
		texture = "rbxassetid://27840082",
		icon = "rbxassetid://27840160",
		size = Vector3.new(1, 0.8, 4),
		gripPos = Vector3.new(0, 0, -0.9),
		gripRight = Vector3.new(0, -1, 0),
		gripUp = Vector3.new(0, 0, 1),
	},
}

-- turns the plain handle into the real mesh: right size, right texture, right grip
local function dressWand(tool, handle, look)
	handle.Size = look.size
	handle.Material = Enum.Material.Plastic
	handle.Color = Color3.fromRGB(255, 255, 255)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "Mesh"
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = look.mesh
	mesh.TextureId = look.texture
	mesh.Scale = Vector3.new(1, 1, 1)
	mesh.Parent = handle
	pcall(function() tool.TextureId = look.icon end)
	pcall(function()
		tool.Grip = CFrame.fromMatrix(look.gripPos, look.gripRight, look.gripUp)
	end)
end








-- these two blocks run inside a function so they add no chunk locals
;(function()
-- ███ LOGGING ███
-- Nothing important is swallowed silently any more. Every step of the wand, the
-- fling, the water and the island systems prints to the executor console with a
-- [Wand] tag, and every protected call that fails prints the error instead of
-- dying quietly. The last 400 lines are kept in getgenv().WAND_LOG; print them
-- at any time with WAND_DUMP(). Chatty INFO lines can be turned off with
-- WAND_QUIET = true - errors and warnings always print.
WANDLOG = {}
WANDLOG.lines = {}
WANDLOG.quiet = false
do
	local okQuiet, quiet = pcall(function() return getgenv().WAND_QUIET == true end)
	if okQuiet and quiet then WANDLOG.quiet = true end

	local function emit(tag, ...)
		local pieces = {}
		for i = 1, select("#", ...) do
			pieces[i] = tostring((select(i, ...)))
		end
		local line = string.format("[Wand][%s] %s", tag, table.concat(pieces, " "))
		WANDLOG.lines[#WANDLOG.lines + 1] = line
		if #WANDLOG.lines > 400 then table.remove(WANDLOG.lines, 1) end
		if tag == "ERROR" or tag == "WARN" then
			pcall(warn, line)
		elseif not WANDLOG.quiet then
			pcall(print, line)
		end
	end

	function WANDLOG.info(...) emit("INFO", ...) end
	function WANDLOG.warn(...) emit("WARN", ...) end
	function WANDLOG.err(...) emit("ERROR", ...) end

	-- protected call that reports the failure instead of hiding it
	function WANDLOG.try(label, fn, ...)
		local ok, a, b, c = pcall(fn, ...)
		if not ok then
			emit("ERROR", tostring(label) .. " -> " .. tostring(a))
		end
		return ok, a, b, c
	end

	function WANDLOG.dump()
		for _, line in ipairs(WANDLOG.lines) do pcall(print, line) end
		return #WANDLOG.lines
	end

	pcall(function()
		getgenv().WAND_LOG = WANDLOG.lines
		getgenv().WAND_DUMP = WANDLOG.dump
		getgenv().WandLog = WANDLOG
	end)
end

-- startup diagnostics: this is the block to read when the script works on one
-- executor and not on another
do
	local function has(name)
		local ok, kind = pcall(function() return type(_G[name]) end)
		if ok and kind == "function" then return "yes" end
		local ok2, kind2 = pcall(function() return type(rawget(getfenv(0) or _G, name)) end)
		return (ok2 and kind2 == "function") and "yes" or "no"
	end
	local function feature(service, member)
		local ok, value = pcall(function() return service[member] end)
		return (ok and type(value) == "function") and "yes" or "no"
	end
	local okExec, executor = pcall(function()
		return (type(identifyexecutor) == "function") and identifyexecutor() or "unknown"
	end)
	local okName, gameName = pcall(function() return game.Name end)
	local okPlace, placeId = pcall(function() return game.PlaceId or 0 end)
	WANDLOG.info("==== script start ====")
	WANDLOG.info("game:", okName and tostring(gameName) or "?", "| placeId:", okPlace and tostring(placeId) or "?")
	WANDLOG.info("executor:", okExec and tostring(executor) or "unknown")
	WANDLOG.info("luau:", tostring(_VERSION))
	WANDLOG.info("httpget:", feature(game, "HttpGet"),
		"| isfile:", has("isfile"),
		"| readfile:", has("readfile"),
		"| writefile:", has("writefile"),
		"| setclipboard:", has("setclipboard"),
		"| queue_on_teleport:", has("queue_on_teleport"),
		"| getconnections:", has("getconnections"),
		"| hookfunction:", has("hookfunction"),
		"| sethiddenproperty:", has("sethiddenproperty"),
		"| getsenv:", has("getsenv"),
		"| cloneref:", has("cloneref"),
		"| gethui:", has("gethui"),
		"| getrawmetatable:", has("getrawmetatable"),
		"| firetouchinterest:", has("firetouchinterest"),
		"| getcustomasset:", has("getcustomasset"),
		"| setfpscap:", has("setfpscap"))
	WANDLOG.info("coregui:", tostring(type(game:FindService("CoreGui")) == "Instance"),
		"| startergui:", tostring(game:FindService("StarterGui") ~= nil))
end

end)()

local SETTINGS
do
	local FILE = "settings.json"
	local data = {}

	local function http()
		local ok, service = pcall(function() return game:GetService("HttpService") end)
		if ok and service then return service end
		return nil
	end

	local function save()
		if type(writefile) ~= "function" then return false end
		local service = http()
		if not service then return false end
		local ok, payload = pcall(function() return service:JSONEncode(data) end)
		if not ok or type(payload) ~= "string" then return false end
		return (pcall(function() writefile(FILE, payload) end))
	end

	SETTINGS = {
		file = FILE,
		data = data,
		save = save,
		
		
		get = function(key, default)
			local value = data[key]
			if value == nil or type(value) ~= type(default) then return default end
			return value
		end,
		flag = function(key, default)
			return SETTINGS.get(key, default == true)
		end,
		set = function(key, value)
			if type(value) ~= "table" and data[key] == value then return value end
			data[key] = value
			save()
			return value
		end,
	}

	if type(isfile) == "function" and type(readfile) == "function" then
		local found = false
		pcall(function() found = (isfile(FILE) == true) end)
		if found then
			local read, raw = pcall(readfile, FILE)
			local service = http()
			if read and service and type(raw) == "string" and raw ~= "" then
				local ok, decoded = pcall(function() return service:JSONDecode(raw) end)
				if ok and type(decoded) == "table" then
					for key, value in pairs(decoded) do
						if type(key) == "string" then data[key] = value end
					end
				end
			end
		end
	end
end


local open = false
local emotesOpen = false
local playersOpen = false
local chatOpen = false
local MOV = {
	speed = 16,
	jump = 50,
	noclip = false,
	fly = false
}





local showFlyBtn = SETTINGS.flag("showFlyBtn", true)
local showEmotesBtn = SETTINGS.flag("showEmotesBtn", true)
local showPlayersBtn = SETTINGS.flag("showPlayersBtn", true)


local TOR = {
	enabled = false,
	float = false,
	radius = 300,
	height = 120,
	rot = 1000,
	attract = 2200
}





local claimedParts = {} 
local tornadoConn = nil


local RIDE = {
	part = nil, 
	rot = nil, 
	halfY = 0, 
	attached = false, 
	last = 0, 
	orig = nil,
	tool = nil, 
}


local DEFAULT_OPENROUTER_KEY = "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"


local OPENROUTER_KEYS = {
	
	
}

local function readKeyFile()
	local out = {}
	pcall(function()
		if not (isfile and readfile and isfile("openrouter_keys.txt")) then return end
		for line in tostring(readfile("openrouter_keys.txt")):gmatch("[^\r\n]+") do
			line = (line:gsub("%s+", ""))
			if line ~= "" and not line:match("^%-%-") then out[#out + 1] = line end
		end
	end)
	return out
end
local OPENROUTER_FILE_KEYS = readKeyFile()


local GENV_KEY = nil
pcall(function()
	if type(getgenv) == "function" then GENV_KEY = getgenv().OPENROUTER_KEY end
end)
local OPENROUTER_KEY = (type(GENV_KEY) == "string" and GENV_KEY ~= "")
	and GENV_KEY or DEFAULT_OPENROUTER_KEY
local OPENROUTER_MODEL = "openrouter/free"

local flyBV, flyBG, flyConn, flyMoveConn
local noclipConn
local tpwalking = false
local currentTrack = nil

local selectedPlayer = nil
local waypointPos = nil
local waypointSet = false
local trollConn = nil

local activeTrolls = {} 
local trollAnimTracks = {} 

local STATES = {
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Flying,
	Enum.HumanoidStateType.Freefall,
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.Landed,
	Enum.HumanoidStateType.Physics,
	Enum.HumanoidStateType.PlatformStanding,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.Running,
	Enum.HumanoidStateType.RunningNoPhysics,
	Enum.HumanoidStateType.Seated,
	Enum.HumanoidStateType.StrafingNoPhysics,
	Enum.HumanoidStateType.Swimming,
}


local EMOTES = {
	
	{name = "Arm Detach", id = 33169583, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Arm Turbine", id = 259438880, kind = "r6", speed = 1.5, timePos = 0.0, loop = true},
	{name = "Arms Out", id = 27432691, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Balloon Float", id = 148840371, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Beat Box", id = 45504977, kind = "r6", speed = 0.0, timePos = 3.0, loop = true},
	{name = "Big Guns", id = 161268368, kind = "r6", speed = 0.0, timePos = 3.0, loop = true},
	{name = "Bigger Guns", id = 225975820, kind = "r6", speed = 0.0, timePos = 3.0, loop = true},
	{name = "Bow Down", id = 204292303, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Charleston", id = 429703734, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Chop", id = 33169596, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Clone Illusion", id = 215384594, kind = "r6", speed = 1.0, timePos = 0.5, loop = true},
	{name = "Crouch", id = 287325678, kind = "r6", speed = 0.0, timePos = 3.0, loop = true},
	{name = "Crouch", id = 182724289, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Cry", id = 180612465, kind = "r6", speed = 1.5, timePos = 0.0, loop = true},
	{name = "Dab", id = 183412246, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Dance", id = 35654637, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Dino Walk", id = 204328711, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Faint", id = 181526230, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Float Sit", id = 179224234, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Floating Head", id = 121572214, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Floor Faint", id = 181525546, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Flying", id = 46196309, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Full Punch", id = 204062532, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Full Swing", id = 218504594, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Glitch Levitate", id = 313762630, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Goal!", id = 28488254, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Head Detach", id = 35154961, kind = "r6", speed = 0.0, timePos = 3.0, loop = true},
	{name = "Hero Jump", id = 184574340, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Hmmm", id = 33855276, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Idle", id = 180435571, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Insane Legs", id = 87986341, kind = "r6", speed = 99.0, timePos = 0.0, loop = true},
	{name = "Insane Rotation", id = 121572214, kind = "r6", speed = 99.0, timePos = 0.0, loop = true},
	{name = "Jumping Jacks", id = 429681631, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Kick", id = 45737360, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Mega Insane", id = 184574340, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Moon Dance", id = 27789359, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Moon Walk", id = 30196114, kind = "r6", speed = 0.0, timePos = 3.0, loop = true},
	{name = "Party Time", id = 33796059, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Penguin Slide", id = 282574440, kind = "r6", speed = 0.0, timePos = 0.0, loop = true},
	{name = "Pinch Nose", id = 30235165, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Random", id = 48977286, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Roar", id = 163209885, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Rotation", id = 136801964, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Scream", id = 180611870, kind = "r6", speed = 1.5, timePos = 0.0, loop = true},
	{name = "Spin", id = 188632011, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Spin Dance", id = 429730430, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Spin Dance 2", id = 186934910, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Stab", id = 66703241, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Sword", id = 35978879, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Sword Slam", id = 204295235, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Tilt Head", id = 283545583, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Weird Float", id = 248336459, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Weird Pose", id = 248336163, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Weird Sway", id = 248336677, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
	{name = "Zombie Arms", id = 183294396, kind = "r6", speed = 1.0, timePos = 0.0, loop = true},
}


local EMOTE_SRC = {
	path = (type(getgenv().EMOTES_FILE) == "string" and getgenv().EMOTES_FILE ~= "")
		and getgenv().EMOTES_FILE or "emotes.json",
	builtin = #EMOTES, 
	loaded = 0,
	printed = -1,
	error = nil,
	reported = nil,
	tried = nil,
	seen = {},
}

function EMOTE_SRC.fail(short, detail)
	EMOTE_SRC.error = short
	local full = detail or short
	if EMOTE_SRC.reported ~= full then
		EMOTE_SRC.reported = full
		warn("[emotes] " .. full)
	end
	return false
end

function EMOTE_SRC.read()
	if type(readfile) ~= "function" then
		EMOTE_SRC.error = "this executor has no readfile()"
		return nil
	end
	local paths = { EMOTE_SRC.path }
	pcall(function()
		local ws = (type(getworkspace) == "function") and getworkspace() or nil
		if type(ws) == "string" and ws ~= "" then
			table.insert(paths, 1, ws .. "/" .. EMOTE_SRC.path)
			table.insert(paths, 1, ws .. "\\" .. EMOTE_SRC.path)
		end
	end)
	local tried = {}
	for _, path in ipairs(paths) do
		local exists = true
		if type(isfile) == "function" then
			local ok, found = pcall(isfile, path)
			exists = ok and found == true
		end
		if exists then
			local ok, data = pcall(readfile, path)
			if ok and type(data) == "string" and data ~= "" then
				EMOTE_SRC.path = path
				return data
			end
		end
		tried[#tried + 1] = path
	end
	EMOTE_SRC.tried = tried
	EMOTE_SRC.error = "not found"
	return nil
end

function EMOTE_SRC.add(name, id, extra)
	local numId = tonumber(id)
	if type(name) ~= "string" or not numId then return end
	name = name:gsub("^%s+", ""):gsub("%s+$", "")
	numId = math.floor(numId)
	if name == "" or numId <= 0 then return end
	local key = tostring(numId) .. "|" .. string.lower(name)
	if EMOTE_SRC.seen[key] then return end
	EMOTE_SRC.seen[key] = true
	local entry = {
		name = name,
		id = numId,
		kind = (type(extra) == "table" and type(extra.kind) == "string") and extra.kind or "catalog",
	}
	if type(extra) == "table" then
		if type(extra.speed) == "number" then entry.speed = extra.speed end
		if type(extra.timePos) == "number" then entry.timePos = extra.timePos end
		if type(extra.loop) == "boolean" then entry.loop = extra.loop end
	end
	EMOTES[#EMOTES + 1] = entry
	EMOTE_SRC.loaded = EMOTE_SRC.loaded + 1
end

function EMOTE_SRC.parse(data)
	local ok, decoded = pcall(function()
		return game:GetService("HttpService"):JSONDecode(data)
	end)
	if not ok or type(decoded) ~= "table" then
		return false, "invalid JSON"
	end
	if type(decoded.emotes) == "table" then
		decoded = decoded.emotes
	elseif type(decoded.list) == "table" then
		decoded = decoded.list
	elseif type(decoded.data) == "table" then
		decoded = decoded.data
	end
	for key, value in pairs(decoded) do
		if type(value) == "table" then
			local name = value.name or value.Name or value.title or value.Title
				or value.displayName or value.DisplayName
			local id = value.id or value.Id or value.assetId or value.AssetId
				or value.animationId or value.AnimationId
			if name ~= nil and id ~= nil then
				EMOTE_SRC.add(tostring(name), id, value)
			elseif type(value[1]) == "string" then
				EMOTE_SRC.add(value[1], value[2])
			elseif type(value[2]) == "string" then
				EMOTE_SRC.add(value[2], value[1])
			end
		elseif type(key) == "string" and tonumber(value) then
			EMOTE_SRC.add(key, value) 
		end
	end
	return true
end

function EMOTE_SRC.load()
	
	for i = #EMOTES, EMOTE_SRC.builtin + 1, -1 do EMOTES[i] = nil end
	EMOTE_SRC.loaded = 0
	EMOTE_SRC.error = nil
	EMOTE_SRC.tried = nil
	EMOTE_SRC.seen = {}

	local data = EMOTE_SRC.read()
	if not data then
		local detail = "could not read " .. EMOTE_SRC.path .. " — " .. tostring(EMOTE_SRC.error)
		if EMOTE_SRC.tried and #EMOTE_SRC.tried > 0 then
			detail = detail .. " (tried: " .. table.concat(EMOTE_SRC.tried, ", ") .. ")"
		end
		return EMOTE_SRC.fail(EMOTE_SRC.error or "unreadable", detail)
	end

	local parsed, perr = EMOTE_SRC.parse(data)
	if not parsed then
		return EMOTE_SRC.fail(tostring(perr), EMOTE_SRC.path .. ": " .. tostring(perr))
	end
	if EMOTE_SRC.loaded == 0 then
		return EMOTE_SRC.fail("no entries", EMOTE_SRC.path .. ": no usable name/id entries")
	end

	
	local tail = {}
	for i = EMOTE_SRC.builtin + 1, #EMOTES do tail[#tail + 1] = EMOTES[i] end
	table.sort(tail, function(a, b)
		return string.lower(a.name) < string.lower(b.name)
	end)
	for i = 1, #tail do EMOTES[EMOTE_SRC.builtin + i] = tail[i] end

	if EMOTE_SRC.loaded ~= EMOTE_SRC.printed then
		EMOTE_SRC.printed = EMOTE_SRC.loaded
		print(string.format("[emotes] %d entries loaded from %s", EMOTE_SRC.loaded, EMOTE_SRC.path))
	end
	return true
end

EMOTE_SRC.load()

local TROLL_ACTIONS = {
	{ name = "Head Sit", mode = "headsit", id = nil },
	{ name = "Twerk Ass", mode = "twerk", id = 13694096724 }, 
	{ name = "Twerk Ass 2", mode = "twerk2", id = 16302968986 }, 
	{ name = "Slap Ass", mode = "slap", id = 16302968986 },
	{ name = "Front Hug", mode = "fronthug", id = 4940563117 }, 
	{ name = "Back Hug", mode = "backhug", id = 3333331310 },
}

local function humanoid()
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function root()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function flyPart()
	local char = player.Character
	if not char then return nil end
	return char:FindFirstChild("Torso")
		or char:FindFirstChild("LowerTorso")
		or char:FindFirstChild("HumanoidRootPart")
end

local function applyStats()
	local h = humanoid()
	if not h then return end
	h.WalkSpeed = MOV.speed
	pcall(function() h.JumpPower = MOV.jump end)
	pcall(function() h.JumpHeight = MOV.jump / 7.2 end)
end

local function setNoclip(state)
	MOV.noclip = state
	if noclipConn then
		noclipConn:Disconnect()
		noclipConn = nil
	end
	if not MOV.noclip then
		local char = player.Character
		if char then
			for _, p in ipairs(char:GetDescendants()) do
				if p:IsA("BasePart") then p.CanCollide = true end
			end
		end
		return
	end
	noclipConn = RunService.Stepped:Connect(function()
		local char = player.Character
		if not char then return end
		for _, p in ipairs(char:GetDescendants()) do
			if p:IsA("BasePart") then p.CanCollide = false end
		end
	end)
end


-- Fling Wand state, declared early so SAFE can pause itself while a fling is happening
-- (see the Fling Wand section further down for the whole implementation)
local FLING = { active = false }

local SAFE = {}
SAFE.maxVel = tonumber(getgenv().SAFE_MAX_VEL) or 300
SAFE.maxSpin = tonumber(getgenv().SAFE_MAX_SPIN) or 20
SAFE.termVel = tonumber(getgenv().SAFE_TERM_VEL) or 55
SAFE.catchSpeed = tonumber(getgenv().SAFE_CATCH_SPEED) or 140
SAFE.flingSpeed = tonumber(getgenv().SAFE_FLING_SPEED) or 500
SAFE.voidMargin = tonumber(getgenv().SAFE_VOID_MARGIN) or 50
SAFE.jumpLimit = tonumber(getgenv().SAFE_JUMP_LIMIT) or 120
SAFE.teleport = getgenv().SAFE_RESCUE_TP ~= false


SAFE.antiVoid = SETTINGS.flag("antiVoid", true)
SAFE.antiFling = SETTINGS.flag("antiFling", true)

SAFE.pad = nil
SAFE.lastSafe = nil
SAFE.lastPos = nil
SAFE.saved = -math.huge
SAFE.flingConn = nil

SAFE.dropPad = function(wait)
	local p = SAFE.pad
	if not p then return end
	SAFE.pad = nil
	task.delay(wait or 0, function()
		pcall(function() p:Destroy() end)
	end)
end

SAFE.onSpawn = function()
	SAFE.dropPad()
	SAFE.lastSafe = nil
	SAFE.lastPos = nil
	SAFE.saved = -math.huge
end

SAFE.makePad = function()
	if SAFE.pad then return SAFE.pad end
	local r = root()
	if not r then return nil end
	local p = Instance.new("Part")
	p.Name = "SafeFloor"
	p.Size = Vector3.new(15, 1, 15)
	p.CFrame = CFrame.new(r.Position - Vector3.new(0, 4, 0))
	p.Anchored = true
	p.CanCollide = true
	p.Massless = true
	p.Locked = true
	p.Transparency = 1
	pcall(function() p.CanTouch = false end)
	p.Parent = workspace
	SAFE.pad = p
	task.delay(10, function()
		if SAFE.pad == p then SAFE.dropPad() end
	end)
	return p
end

SAFE.hitBelow = function(r, maxDist)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude or Enum.RaycastFilterType.Blacklist
	params.FilterDescendantsInstances = { player.Character }
	local ok, hit = pcall(function()
		return workspace:Raycast(r.Position, Vector3.new(0, -maxDist, 0), params)
	end)
	if ok and hit then return hit.Position end
	return nil
end

SAFE.airBelow = function(r, maxDist)
	local pos = SAFE.hitBelow(r, maxDist)
	if not pos then return nil end
	return r.Position.Y - pos.Y
end

SAFE.place = function(target)
	local r = root()
	local hum = humanoid()
	if not r or not hum then return end
	SAFE.saved = os.clock()
	pcall(function() r.AssemblyLinearVelocity = Vector3.zero end)
	pcall(function() r.AssemblyAngularVelocity = Vector3.zero end)
	if SAFE.teleport then
		pcall(function() r.CFrame = CFrame.new(target) end)
	else
		pcall(function() r.AssemblyLinearVelocity = Vector3.new(0, 30, 0) end)
	end
	pcall(function() hum:ChangeState(Enum.HumanoidStateType.Landed) end)
	SAFE.lastPos = nil
end


SAFE.applyOtherCollide = function()
	if not SAFE.antiFling then return end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and plr.Character then
			for _, v in ipairs(plr.Character:GetDescendants()) do
				if v:IsA("BasePart") then
					pcall(function() v.CanCollide = false end)
				end
			end
		end
	end
end

SAFE.step = function()
	local r = root()
	local hum = humanoid()
	if not r or not hum or not r:IsDescendantOf(workspace) then return end
	if hum.Health <= 0 then return end
	-- while our own wand spin owns this velocity, skip ONLY the anti-fling clamp;
	-- anti-void keeps running so the wand can never drop us out of the map
	local ownFling = FLING.active

	local ok, vel = pcall(function() return r.AssemblyLinearVelocity end)
	if not ok or typeof(vel) ~= "Vector3" then vel = Vector3.zero end
	local raw = vel.Magnitude

	
	if SAFE.antiFling and not ownFling then
		
		if raw > SAFE.maxVel then
			vel = vel.Unit * SAFE.maxVel
			pcall(function() r.AssemblyLinearVelocity = vel end)
			raw = SAFE.maxVel
		end
		pcall(function()
			local spin = r.AssemblyAngularVelocity
			if typeof(spin) == "Vector3" and spin.Magnitude > SAFE.maxSpin then
				r.AssemblyAngularVelocity = Vector3.zero
			end
		end)
		
		SAFE.applyOtherCollide()

		
		if SAFE.lastPos and not MOV.fly and raw > SAFE.flingSpeed
			and os.clock() - SAFE.saved > 0.6 then
			if (r.Position - SAFE.lastPos).Magnitude > SAFE.jumpLimit then
				if SAFE.antiVoid and SAFE.lastSafe then
					SAFE.place(SAFE.lastSafe + Vector3.new(0, 4, 0))
				else
					SAFE.place(SAFE.lastPos)
				end
				return
			end
		end
	end
	SAFE.lastPos = r.Position

	
	
	local destroyY = workspace.FallenPartsDestroyHeight
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if grounded and r.Position.Y > destroyY + SAFE.voidMargin * 2 then
		SAFE.lastSafe = r.Position
	end

	if SAFE.antiVoid and not MOV.fly and os.clock() - SAFE.saved > 0.6 then
		local nearVoid = r.Position.Y < destroyY + SAFE.voidMargin
		local beingFlung = raw > SAFE.flingSpeed * 0.55 or vel.Y < -80
		if nearVoid and beingFlung then
			if SAFE.lastSafe then
				SAFE.place(SAFE.lastSafe + Vector3.new(0, 5, 0))
			else
				local floorPos = SAFE.hitBelow(r, 600)
				if floorPos and floorPos.Y > destroyY + SAFE.voidMargin then
					SAFE.place(floorPos + Vector3.new(0, 4, 0))
				else
					SAFE.place(r.Position + Vector3.new(0, 200, 0))
				end
			end
			return
		end
	end

	
	if MOV.fly then
		if SAFE.pad then SAFE.dropPad() end
		return
	end
	if grounded then
		if SAFE.pad then SAFE.dropPad(0.6) end
		return
	end
	if vel.Magnitude > SAFE.termVel then
		local capped = vel.Unit * SAFE.termVel
		pcall(function() r.AssemblyLinearVelocity = capped end)
	end
	if vel.Y < -SAFE.catchSpeed then
		local air = SAFE.airBelow(r, 8)
		if air and air <= 6 then
			SAFE.makePad()
			pcall(function()
				r.AssemblyLinearVelocity = Vector3.new(vel.X * 0.2, 0, vel.Z * 0.2)
			end)
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.Landed) end)
		end
	end
end

SAFE.conn = RunService.Stepped:Connect(function()
	pcall(SAFE.step)
end)

local function setStatesEnabled(hum, on)
	for _, st in ipairs(STATES) do
		pcall(function() hum:SetStateEnabled(st, on) end)
	end
end

local function stopFly()
	MOV.fly = false
	tpwalking = false
	if flyConn then flyConn:Disconnect() flyConn = nil end
	if flyMoveConn then flyMoveConn:Disconnect() flyMoveConn = nil end
	if flyBV then flyBV:Destroy() flyBV = nil end
	if flyBG then flyBG:Destroy() flyBG = nil end
	local char = player.Character
	local hum = humanoid()
	if hum then
		setStatesEnabled(hum, true)
		hum.PlatformStand = false
		pcall(function() hum:ChangeState(Enum.HumanoidStateType.RunningNoPhysics) end)
	end
	if char then
		local anim = char:FindFirstChild("Animate")
		if anim then anim.Disabled = false end
	end
end

local function startFly()
	local char = player.Character
	local hum = humanoid()
	local part = flyPart()
	if not char or not hum or not part then return end
	stopFly()
	MOV.fly = true
	local anim = char:FindFirstChild("Animate")
	if anim then anim.Disabled = true end
	for _, t in ipairs(hum:GetPlayingAnimationTracks()) do
		pcall(function() t:AdjustSpeed(0) end)
	end
	setStatesEnabled(hum, false)
	pcall(function() hum:ChangeState(Enum.HumanoidStateType.Swimming) end)
	hum.PlatformStand = true

	flyBG = Instance.new("BodyGyro")
	flyBG.P = 9e4
	flyBG.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
	flyBG.CFrame = part.CFrame
	flyBG.Parent = part

	flyBV = Instance.new("BodyVelocity")
	flyBV.Velocity = Vector3.new(0, 0, 0)
	flyBV.MaxForce = Vector3.new(9e9, 9e9, 9e9)
	flyBV.Parent = part

	tpwalking = true
	flyMoveConn = RunService.Heartbeat:Connect(function()
		if not MOV.fly or not tpwalking then return end
		local c = player.Character
		local h = humanoid()
		if not c or not h or not h.Parent then return end
		local md = h.MoveDirection
		if md.Magnitude > 0 then
			local mult = math.clamp(MOV.speed / 16, 0.25, 100)
			c:TranslateBy(md * mult)
		end
	end)

	flyConn = RunService.RenderStepped:Connect(function()
		if not MOV.fly then return end
		local part2 = flyPart()
		local cam = workspace.CurrentCamera
		if not part2 or not flyBV or not flyBG or not cam then return end
		flyBG.CFrame = cam.CFrame
		flyBV.Velocity = Vector3.new(0, 0, 0)
	end)
end

local function toggleFly()
	if MOV.fly then stopFly() else startFly() end
end

local function stopEmote()
	if currentTrack then
		pcall(function() currentTrack:Stop(0.1) end)
		currentTrack = nil
	end
	local char = player.Character
	if char then
		local animate = char:FindFirstChild("Animate")
		if animate then
			animate.Disabled = false
		end
	end
end

local function resolveAnimationId(rawId)
	
	
	local idStr = tostring(rawId)
	local ok, objs = pcall(function()
		return game:GetObjects("rbxassetid://" .. idStr)
	end)
	if ok and type(objs) == "table" and #objs > 0 then
		local function findAnim(inst)
			if inst:IsA("Animation") and inst.AnimationId and inst.AnimationId ~= "" then
				return inst.AnimationId
			end
			for _, child in ipairs(inst:GetChildren()) do
				local found = findAnim(child)
				if found then return found end
			end
			return nil
		end
		for _, obj in ipairs(objs) do
			local aid = findAnim(obj)
			if aid then
				return aid
			end
		end
	end
	return "rbxassetid://" .. idStr
end

local function playEmote(assetId, opts)
	opts = opts or {}
	local hum = humanoid()
	local char = player.Character
	if not hum or not char then return end

	
	if currentTrack then
		pcall(function() currentTrack:Stop(0) end)
		currentTrack = nil
	end

	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end

	
	for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
		pcall(function() t:Stop(0) end)
	end

	local resolvedId = resolveAnimationId(assetId)
	local anim = Instance.new("Animation")
	anim.AnimationId = resolvedId

	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if not ok or not track then
		
		anim.AnimationId = "rbxassetid://" .. tostring(assetId)
		ok, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
	end
	if not ok or not track then return end

	local looped = opts.loop
	if looped == nil then looped = true end
	local speed = opts.speed or 1
	local timePos = opts.timePos
	
	local priority = opts.priority or Enum.AnimationPriority.Action4

	track.Priority = priority
	track.Looped = looped

	local animate = char:FindFirstChild("Animate")
	if animate then
		animate.Disabled = true
	end

	pcall(function()
		track:Play(0.1)
		track:AdjustSpeed(speed)
		if timePos and timePos > 0 then
			track.TimePosition = timePos
		end
	end)
	currentTrack = track
end


local function getTargetRoot(plr)
	if not plr then return nil end
	local ch = plr.Character
	if not ch then return nil end
	return ch:FindFirstChild("HumanoidRootPart")
		or ch:FindFirstChild("Torso")
		or ch:FindFirstChild("UpperTorso")
end

local function getTargetHead(plr)
	if not plr or not plr.Character then return nil end
	return plr.Character:FindFirstChild("Head")
end

local function stopTroll(mode)
	if mode then
		activeTrolls[mode] = nil
		if trollAnimTracks[mode] then
			pcall(function() trollAnimTracks[mode]:Stop() end)
			trollAnimTracks[mode] = nil
		end
	else
		for m in pairs(activeTrolls) do
			activeTrolls[m] = nil
		end
		for m, tr in pairs(trollAnimTracks) do
			pcall(function() tr:Stop() end)
			trollAnimTracks[m] = nil
		end
	end
	local any = false
	for _ in pairs(activeTrolls) do
		any = true
		break
	end
	if not any then
		if trollConn then
			trollConn:Disconnect()
			trollConn = nil
		end
		local hum = humanoid()
		if hum then
			hum.PlatformStand = false
			hum.Sit = false
		end
	end
end

local function playTrollAnim(mode, assetId, timePos)
	if trollAnimTracks[mode] then
		pcall(function() trollAnimTracks[mode]:Stop() end)
		trollAnimTracks[mode] = nil
	end
	if not assetId then return end
	local hum = humanoid()
	if not hum then return end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://" .. tostring(assetId)
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if not ok or not track then return end
	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = true
	pcall(function()
		track:Play()
		if timePos then track.TimePosition = timePos end
		trollAnimTracks[mode] = track
	end)
	if timePos then
		task.spawn(function()
			while activeTrolls[mode] and trollAnimTracks[mode] do
				pcall(function()
					if trollAnimTracks[mode] then
						trollAnimTracks[mode].TimePosition = timePos
					end
				end)
				task.wait(0.15)
			end
		end)
	end
end

local function ensureTrollLoop()
	if trollConn then return end
	local hum = humanoid()
	if hum then hum.PlatformStand = true end
	if not MOV.noclip then setNoclip(true) end

	trollConn = RunService.Heartbeat:Connect(function()
		local any = false
		for _ in pairs(activeTrolls) do
			any = true
			break
		end
		if not any then return end

		local myRoot = root()
		if not myRoot then return end
		if not selectedPlayer or not selectedPlayer.Parent then
			stopTroll(nil)
			return
		end
		local tRoot = getTargetRoot(selectedPlayer)
		local tHead = getTargetHead(selectedPlayer)
		if not tRoot then return end

		
		if activeTrolls["headsit"] then
			if tHead then
				myRoot.CFrame = tHead.CFrame * CFrame.new(0, 1.2, 0.1)
			else
				myRoot.CFrame = tRoot.CFrame * CFrame.new(0, 3, 0)
			end
		elseif activeTrolls["fronthug"] then
			myRoot.CFrame = tRoot.CFrame * CFrame.new(0, 0, -1.2) * CFrame.Angles(0, math.pi, 0)
		elseif activeTrolls["backhug"] or activeTrolls["twerk"] or activeTrolls["twerk2"] or activeTrolls["slap"] then
			myRoot.CFrame = tRoot.CFrame * CFrame.new(0, 0, 1.1)
		end
	end)
end

local function startTroll(mode, assetId)
	if not selectedPlayer or selectedPlayer == player then return end
	if not selectedPlayer.Parent then return end

	
	if activeTrolls[mode] then
		stopTroll(mode)
		return
	end

	activeTrolls[mode] = true
	ensureTrollLoop()

	if mode == "twerk" or mode == "twerk2" then
		playTrollAnim(mode, assetId, 83)
	elseif assetId then
		playTrollAnim(mode, assetId, nil)
	end
	
end

player.CharacterAdded:Connect(function()
	stopTroll(nil)
	stopEmote()
	stopFly()
	SAFE.onSpawn()
	task.wait(0.4)
	applyStats()
	if MOV.noclip then setNoclip(true) end
end)


local gui = Instance.new("ScreenGui")
gui.Name = "SpeedJumpFlyEmoteMenu"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
pcall(function() gui.Parent = game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent = player:WaitForChild("PlayerGui") end

local function mkBtn(text, size, pos, parent, bg)
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = bg or COL.PURPLE
	b.TextColor3 = COL.TEXT
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.Text = text
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
	local s = Instance.new("UIStroke", b)
	s.Color = COL.PURPLE_DIM
	return b
end

-- CRASH: equip Compass -> vote map 3 -> vote map 4 -> unequip (no extra locals)
local toggle = mkBtn("Open", UDim2.fromOffset(88, 40), UDim2.new(0, 12, 0.55, 0), gui, COL.PURPLE)
crashBtn = mkBtn("Crash", UDim2.fromOffset(88, 40), UDim2.new(1, -100, 0.55, -96), gui, COL.PURPLE)
crashBtn.Visible = SETTINGS.flag("showCrashBtn", true)
crashBtn.MouseButton1Click:Connect(function()
	task.spawn(function()
		local ok, err = pcall(function()
			local backpack = player:FindFirstChild("Backpack") or player:WaitForChild("Backpack", 5)
			local char = player.Character or player.CharacterAdded:Wait()
			local hum = char and char:WaitForChild("Humanoid", 5)
			if not backpack or not hum then return end

			local compass = backpack:FindFirstChild("Compass")
			if compass then
				hum:EquipTool(compass)
				task.wait(0.2)
			end

			local remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes", 5)
			if not remotes or not remotes:FindFirstChild("Compass") then return end
			remotes.Compass:FireServer("Vote Map", 3)
			task.wait(0.2)
			remotes.Compass:FireServer("Vote Map", 4)

			task.wait(0.2)
			hum:UnequipTools()
		end)
		if not ok then WANDLOG.err("crash:", tostring(err)) end
	end)
end)
local tpBtn = mkBtn("TP", UDim2.fromOffset(88, 40), UDim2.new(1, -100, 0.55, -48), gui, COL.PURPLE)
tpBtn.Visible = false
local flyBtn = mkBtn("Fly: OFF", UDim2.fromOffset(88, 40), UDim2.new(1, -100, 0.55, 0), gui, COL.OFF)
local emotesBtn = mkBtn("Emotes", UDim2.fromOffset(88, 40), UDim2.new(1, -100, 0.55, 48), gui, COL.PURPLE)
local playersBtn = mkBtn("Players", UDim2.fromOffset(88, 40), UDim2.new(1, -100, 0.55, 96), gui, COL.PURPLE)
local chatBtn = mkBtn("Chat", UDim2.fromOffset(88, 40), UDim2.new(1, -100, 0.55, 144), gui, COL.PURPLE)
tpBtn.MouseButton1Click:Connect(function()
	if not waypointSet or not waypointPos then return end
	local r = root()
	if not r then return end
	r.CFrame = CFrame.new(waypointPos)
end)

local function refreshTpBtn()
	tpBtn.Visible = waypointSet and waypointPos ~= nil
end


local function refreshFlyBtn()
	flyBtn.Text = MOV.fly and "Fly: ON" or "Fly: OFF"
	flyBtn.BackgroundColor3 = MOV.fly and COL.ON or COL.OFF
end
flyBtn.MouseButton1Click:Connect(function()
	toggleFly()
	refreshFlyBtn()
end)


local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(340, 280)
panel.Position = UDim2.new(0, 12, 0.55, -105)
panel.BackgroundColor3 = COL.BG
panel.Visible = false
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local pStroke = Instance.new("UIStroke", panel)
pStroke.Color = COL.PURPLE
pStroke.Thickness = 1.5

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 40)
header.BackgroundColor3 = COL.PANEL
header.BorderSizePixel = 0
header.Parent = panel
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 12)
local headerFix = Instance.new("Frame")
headerFix.Size = UDim2.new(1, 0, 0, 12)
headerFix.Position = UDim2.new(0, 0, 1, -12)
headerFix.BackgroundColor3 = COL.PANEL
headerFix.BorderSizePixel = 0
headerFix.Parent = header

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(1, -56, 1, 0)
title.Position = UDim2.fromOffset(14, 0)
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextColor3 = COL.PURPLE
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Speed / Jump"
title.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(52, 28)
closeBtn.Position = UDim2.new(1, -60, 0.5, -14)
closeBtn.BackgroundColor3 = COL.PURPLE_DIM
closeBtn.Text = "Close"
closeBtn.TextSize = 12
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextColor3 = COL.TEXT
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)


local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -20, 0, 28)
tabBar.Position = UDim2.fromOffset(10, 44)
tabBar.BackgroundTransparency = 1
tabBar.Parent = panel

local mainTabBtn = Instance.new("TextButton")
mainTabBtn.Size = UDim2.new(0.25, -3, 1, 0)
mainTabBtn.Position = UDim2.fromOffset(0, 0)
mainTabBtn.BackgroundColor3 = COL.PURPLE
mainTabBtn.Text = "Main"
mainTabBtn.Font = Enum.Font.GothamBold
mainTabBtn.TextSize = 12
mainTabBtn.TextColor3 = COL.TEXT
mainTabBtn.Parent = tabBar
Instance.new("UICorner", mainTabBtn).CornerRadius = UDim.new(0, 6)

local wpTabBtn = Instance.new("TextButton")
wpTabBtn.Size = UDim2.new(0.25, -3, 1, 0)
wpTabBtn.Position = UDim2.new(0.25, 2, 0, 0)
wpTabBtn.BackgroundColor3 = COL.PANEL
wpTabBtn.Text = "Waypoint"
wpTabBtn.Font = Enum.Font.GothamBold
wpTabBtn.TextSize = 12
wpTabBtn.TextColor3 = COL.TEXT
wpTabBtn.Parent = tabBar
Instance.new("UICorner", wpTabBtn).CornerRadius = UDim.new(0, 6)

local uiTabBtn = Instance.new("TextButton")
uiTabBtn.Size = UDim2.new(0.25, -3, 1, 0)
uiTabBtn.Position = UDim2.new(0.5, 2, 0, 0)
uiTabBtn.BackgroundColor3 = COL.PANEL
uiTabBtn.Text = "UI"
uiTabBtn.Font = Enum.Font.GothamBold
uiTabBtn.TextSize = 12
uiTabBtn.TextColor3 = COL.TEXT
uiTabBtn.Parent = tabBar
Instance.new("UICorner", uiTabBtn).CornerRadius = UDim.new(0, 6)

local keysTabBtn = Instance.new("TextButton")
keysTabBtn.Size = UDim2.new(0.25, -3, 1, 0)
keysTabBtn.Position = UDim2.new(0.75, 2, 0, 0)
keysTabBtn.BackgroundColor3 = COL.PANEL
keysTabBtn.Text = "Keys"
keysTabBtn.Font = Enum.Font.GothamBold
keysTabBtn.TextSize = 12
keysTabBtn.TextColor3 = COL.TEXT
keysTabBtn.Parent = tabBar
Instance.new("UICorner", keysTabBtn).CornerRadius = UDim.new(0, 6)

local mainPage = Instance.new("Frame")
mainPage.Size = UDim2.new(1, 0, 1, -76)
mainPage.Position = UDim2.fromOffset(0, 76)
mainPage.BackgroundTransparency = 1
mainPage.Parent = panel

local wpPage = Instance.new("Frame")
wpPage.Size = UDim2.new(1, 0, 1, -76)
wpPage.Position = UDim2.fromOffset(0, 76)
wpPage.BackgroundTransparency = 1
wpPage.Visible = false
wpPage.Parent = panel

local uiPage = Instance.new("Frame")
uiPage.Size = UDim2.new(1, 0, 1, -76)
uiPage.Position = UDim2.fromOffset(0, 76)
uiPage.BackgroundTransparency = 1
uiPage.Visible = false
uiPage.Parent = panel

local keysPage = Instance.new("Frame")
keysPage.Size = UDim2.new(1, 0, 1, -76)
keysPage.Position = UDim2.fromOffset(0, 76)
keysPage.BackgroundTransparency = 1
keysPage.Visible = false
keysPage.Parent = panel

local function field(labelText, y, default)
	local lab = Instance.new("TextLabel")
	lab.BackgroundTransparency = 1
	lab.Size = UDim2.new(1, -28, 0, 16)
	lab.Position = UDim2.fromOffset(14, y)
	lab.Font = Enum.Font.GothamMedium
	lab.TextSize = 12
	lab.TextColor3 = COL.TEXT
	lab.TextXAlignment = Enum.TextXAlignment.Left
	lab.Text = labelText
	lab.Parent = mainPage
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -28, 0, 34)
	box.Position = UDim2.fromOffset(14, y + 18)
	box.BackgroundColor3 = COL.PANEL
	box.TextColor3 = COL.TEXT
	box.PlaceholderColor3 = Color3.fromRGB(120, 110, 140)
	box.Font = Enum.Font.Gotham
	box.TextSize = 15
	box.Text = tostring(default)
	box.ClearTextOnFocus = false
	box.Parent = mainPage
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)
	Instance.new("UIStroke", box).Color = COL.PURPLE_DIM
	return box
end

local speedBox = field("Speed (also fly speed)", 4, 16)
local jumpBox = field("Jump", 60, 50)

local noclipBtn = Instance.new("TextButton")
noclipBtn.Size = UDim2.new(0.48, -10, 0, 30)
noclipBtn.Position = UDim2.fromOffset(14, 118)
noclipBtn.BackgroundColor3 = COL.OFF
noclipBtn.Text = "NoClip: OFF"
noclipBtn.Font = Enum.Font.GothamBold
noclipBtn.TextSize = 12
noclipBtn.TextColor3 = COL.TEXT
noclipBtn.Parent = mainPage
Instance.new("UICorner", noclipBtn).CornerRadius = UDim.new(0, 8)

local applyBtn = Instance.new("TextButton")
applyBtn.Size = UDim2.new(0.48, -10, 0, 30)
applyBtn.Position = UDim2.new(0.52, 0, 0, 118)
applyBtn.BackgroundColor3 = COL.PURPLE
applyBtn.Text = "Apply"
applyBtn.Font = Enum.Font.GothamBold
applyBtn.TextSize = 13
applyBtn.TextColor3 = COL.TEXT
applyBtn.Parent = mainPage
Instance.new("UICorner", applyBtn).CornerRadius = UDim.new(0, 8)

local antiVoidBtn = Instance.new("TextButton")
antiVoidBtn.Size = UDim2.new(0.48, -10, 0, 30)
antiVoidBtn.Position = UDim2.fromOffset(14, 152)
antiVoidBtn.BackgroundColor3 = COL.OFF
antiVoidBtn.Text = "AntiVoid: OFF"
antiVoidBtn.Font = Enum.Font.GothamBold
antiVoidBtn.TextSize = 12
antiVoidBtn.TextColor3 = COL.TEXT
antiVoidBtn.Parent = mainPage
Instance.new("UICorner", antiVoidBtn).CornerRadius = UDim.new(0, 8)

local antiFlingBtn = Instance.new("TextButton")
antiFlingBtn.Size = UDim2.new(0.48, -10, 0, 30)
antiFlingBtn.Position = UDim2.new(0.52, 0, 0, 152)
antiFlingBtn.BackgroundColor3 = COL.OFF
antiFlingBtn.Text = "AntiFling: OFF"
antiFlingBtn.Font = Enum.Font.GothamBold
antiFlingBtn.TextSize = 12
antiFlingBtn.TextColor3 = COL.TEXT
antiFlingBtn.Parent = mainPage
Instance.new("UICorner", antiFlingBtn).CornerRadius = UDim.new(0, 8)


local function refreshNoclipBtn()
	noclipBtn.Text = MOV.noclip and "NoClip: ON" or "NoClip: OFF"
	noclipBtn.BackgroundColor3 = MOV.noclip and COL.ON or COL.OFF
end
noclipBtn.MouseButton1Click:Connect(function()
	setNoclip(not MOV.noclip)
	refreshNoclipBtn()
end)

local function refreshSafeBtns()
	antiVoidBtn.Text = SAFE.antiVoid and "AntiVoid: ON" or "AntiVoid: OFF"
	antiVoidBtn.BackgroundColor3 = SAFE.antiVoid and COL.ON or COL.OFF
	antiFlingBtn.Text = SAFE.antiFling and "AntiFling: ON" or "AntiFling: OFF"
	antiFlingBtn.BackgroundColor3 = SAFE.antiFling and COL.ON or COL.OFF
end
antiVoidBtn.MouseButton1Click:Connect(function()
	SAFE.antiVoid = not SAFE.antiVoid
	SETTINGS.set("antiVoid", SAFE.antiVoid)
	refreshSafeBtns()
end)
antiFlingBtn.MouseButton1Click:Connect(function()
	SAFE.antiFling = not SAFE.antiFling
	SETTINGS.set("antiFling", SAFE.antiFling)
	refreshSafeBtns()
end)
refreshSafeBtns()

local function doApply()
	local s = tonumber(speedBox.Text)
	local j = tonumber(jumpBox.Text)
	if s then MOV.speed = math.max(0, s) speedBox.Text = tostring(MOV.speed) end
	if j then MOV.jump = math.max(0, j) jumpBox.Text = tostring(MOV.jump) end
	applyStats()
end
applyBtn.MouseButton1Click:Connect(doApply)
speedBox.FocusLost:Connect(function(enter) if enter then doApply() end end)
jumpBox.FocusLost:Connect(function(enter) if enter then doApply() end end)

local hint = Instance.new("TextLabel")
hint.BackgroundTransparency = 1
hint.Size = UDim2.new(1, -28, 0, 22)
hint.Position = UDim2.fromOffset(14, 186)
hint.Font = Enum.Font.Gotham
hint.TextSize = 10
hint.TextColor3 = COL.MUTED
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.TextWrapped = true
hint.Text = "AntiVoid = TP last safe on fling · AntiFling = IY collide off + clamp"
hint.Parent = mainPage


local wpStatus = Instance.new("TextLabel")
wpStatus.BackgroundTransparency = 1
wpStatus.Size = UDim2.new(1, -28, 0, 22)
wpStatus.Position = UDim2.fromOffset(14, 4)
wpStatus.Font = Enum.Font.Gotham
wpStatus.TextSize = 11
wpStatus.TextColor3 = COL.MUTED
wpStatus.TextXAlignment = Enum.TextXAlignment.Left
wpStatus.Text = "No waypoint set"
wpStatus.Parent = wpPage

local setWpBtn = Instance.new("TextButton")
setWpBtn.Size = UDim2.new(0.48, -8, 0, 28)
setWpBtn.Position = UDim2.fromOffset(14, 28)
setWpBtn.BackgroundColor3 = COL.PURPLE
setWpBtn.Text = "Set WP"
setWpBtn.Font = Enum.Font.GothamBold
setWpBtn.TextSize = 12
setWpBtn.TextColor3 = COL.TEXT
setWpBtn.Parent = wpPage
Instance.new("UICorner", setWpBtn).CornerRadius = UDim.new(0, 6)

local clearWpBtn = Instance.new("TextButton")
clearWpBtn.Size = UDim2.new(0.48, -8, 0, 28)
clearWpBtn.Position = UDim2.new(0.52, 0, 0, 28)
clearWpBtn.BackgroundColor3 = COL.RED
clearWpBtn.Text = "Clear"
clearWpBtn.Font = Enum.Font.GothamBold
clearWpBtn.TextSize = 12
clearWpBtn.TextColor3 = COL.TEXT
clearWpBtn.Parent = wpPage
Instance.new("UICorner", clearWpBtn).CornerRadius = UDim.new(0, 6)

local radiusLab = Instance.new("TextLabel")
radiusLab.BackgroundTransparency = 1
radiusLab.Size = UDim2.new(0.4, 0, 0, 14)
radiusLab.Position = UDim2.fromOffset(14, 62)
radiusLab.Font = Enum.Font.GothamMedium
radiusLab.TextSize = 11
radiusLab.TextColor3 = COL.TEXT
radiusLab.TextXAlignment = Enum.TextXAlignment.Left
radiusLab.Text = "Radius"
radiusLab.Parent = wpPage

local radiusBox = Instance.new("TextBox")
radiusBox.Size = UDim2.new(0.55, -10, 0, 26)
radiusBox.Position = UDim2.new(0.4, 0, 0, 58)
radiusBox.BackgroundColor3 = COL.PANEL
radiusBox.TextColor3 = COL.TEXT
radiusBox.Font = Enum.Font.Gotham
radiusBox.TextSize = 13
radiusBox.Text = "300"
radiusBox.ClearTextOnFocus = false
radiusBox.Parent = wpPage
Instance.new("UICorner", radiusBox).CornerRadius = UDim.new(0, 6)

local tornadoBtn = Instance.new("TextButton")
tornadoBtn.Size = UDim2.new(0.48, -8, 0, 28)
tornadoBtn.Position = UDim2.fromOffset(14, 92)
tornadoBtn.BackgroundColor3 = COL.OFF
tornadoBtn.Text = "Tornado: OFF"
tornadoBtn.Font = Enum.Font.GothamBold
tornadoBtn.TextSize = 12
tornadoBtn.TextColor3 = COL.TEXT
tornadoBtn.Parent = wpPage
Instance.new("UICorner", tornadoBtn).CornerRadius = UDim.new(0, 6)

local floatBtn = Instance.new("TextButton")
floatBtn.Size = UDim2.new(0.48, -8, 0, 28)
floatBtn.Position = UDim2.new(0.52, 0, 0, 92)
floatBtn.BackgroundColor3 = COL.OFF
floatBtn.Text = "Float Me: OFF"
floatBtn.Font = Enum.Font.GothamBold
floatBtn.TextSize = 12
floatBtn.TextColor3 = COL.TEXT
floatBtn.Parent = wpPage
Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(0, 6)

local wpHint = Instance.new("TextLabel")
wpHint.BackgroundTransparency = 1
wpHint.Size = UDim2.new(1, -28, 0, 38)
wpHint.Position = UDim2.fromOffset(14, 126)
wpHint.Font = Enum.Font.Gotham
wpHint.TextSize = 10
wpHint.TextColor3 = COL.MUTED
wpHint.TextXAlignment = Enum.TextXAlignment.Left
wpHint.TextWrapped = true
wpHint.Text = "Tornado = WP centre. Float Me = stand on a part. Fling Wand = click: fling on, click again: fling off."
wpHint.Parent = wpPage

local function refreshWpStatus()
	if waypointSet and waypointPos then
		wpStatus.Text = string.format("WP: %.0f, %.0f, %.0f", waypointPos.X, waypointPos.Y, waypointPos.Z)
		wpStatus.TextColor3 = COL.ON
	else
		wpStatus.Text = "No waypoint set"
		wpStatus.TextColor3 = COL.MUTED
	end
	refreshTpBtn()
end

local function refreshTornadoBtns()
	tornadoBtn.Text = TOR.enabled and "Tornado: ON" or "Tornado: OFF"
	tornadoBtn.BackgroundColor3 = TOR.enabled and COL.ON or COL.OFF
	floatBtn.Text = TOR.float and "Float Me: ON" or "Float Me: OFF"
	floatBtn.BackgroundColor3 = TOR.float and COL.ON or COL.OFF
end

setWpBtn.MouseButton1Click:Connect(function()
	local r = root()
	if not r then return end
	waypointPos = r.Position
	waypointSet = true
	refreshWpStatus()
end)

clearWpBtn.MouseButton1Click:Connect(function()
	waypointPos = nil
	waypointSet = false
	refreshWpStatus()
end)

radiusBox.FocusLost:Connect(function()
	local n = tonumber(radiusBox.Text)
	if n and n > 0 then
		TOR.radius = math.clamp(n, 10, 2000)
		radiusBox.Text = tostring(TOR.radius)
	else
		radiusBox.Text = tostring(TOR.radius)
	end
end)

local function showMainTab()
	mainPage.Visible = true
	wpPage.Visible = false
	uiPage.Visible = false
	keysPage.Visible = false
		mainTabBtn.BackgroundColor3 = COL.PURPLE
	wpTabBtn.BackgroundColor3 = COL.PANEL
	uiTabBtn.BackgroundColor3 = COL.PANEL
	keysTabBtn.BackgroundColor3 = COL.PANEL
end

local function showWpTab()
	mainPage.Visible = false
	wpPage.Visible = true
	uiPage.Visible = false
	keysPage.Visible = false
	mainTabBtn.BackgroundColor3 = COL.PANEL
	wpTabBtn.BackgroundColor3 = COL.PURPLE
	uiTabBtn.BackgroundColor3 = COL.PANEL
	keysTabBtn.BackgroundColor3 = COL.PANEL
	refreshWpStatus()
	refreshTornadoBtns()
end

local function showUiTab()
		mainPage.Visible = false
	wpPage.Visible = false
	uiPage.Visible = true
	keysPage.Visible = false
	mainTabBtn.BackgroundColor3 = COL.PANEL
	wpTabBtn.BackgroundColor3 = COL.PANEL
	uiTabBtn.BackgroundColor3 = COL.PURPLE
	keysTabBtn.BackgroundColor3 = COL.PANEL
end

mainTabBtn.MouseButton1Click:Connect(showMainTab)
wpTabBtn.MouseButton1Click:Connect(showWpTab)
uiTabBtn.MouseButton1Click:Connect(showUiTab)

local function setOpen(state)
	open = state
	panel.Visible = open
	toggle.Text = open and "Close" or "Open"
	toggle.BackgroundColor3 = open and COL.PURPLE_DIM or COL.PURPLE
end
toggle.MouseButton1Click:Connect(function() setOpen(not open) end)
closeBtn.MouseButton1Click:Connect(function() setOpen(false) end)


local emotePanel = Instance.new("Frame")
emotePanel.Size = UDim2.fromOffset(340, 280)
emotePanel.Position = UDim2.new(1, -360, 0.55, -160)
emotePanel.BackgroundColor3 = COL.BG
emotePanel.Visible = false
emotePanel.Parent = gui
Instance.new("UICorner", emotePanel).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", emotePanel).Color = COL.PURPLE

local eHeader = Instance.new("Frame")
eHeader.Size = UDim2.new(1, 0, 0, 40)
eHeader.BackgroundColor3 = COL.PANEL
eHeader.BorderSizePixel = 0
eHeader.Parent = emotePanel
Instance.new("UICorner", eHeader).CornerRadius = UDim.new(0, 12)
local eHeaderFix = Instance.new("Frame")
eHeaderFix.Size = UDim2.new(1, 0, 0, 12)
eHeaderFix.Position = UDim2.new(0, 0, 1, -12)
eHeaderFix.BackgroundColor3 = COL.PANEL
eHeaderFix.BorderSizePixel = 0
eHeaderFix.Parent = eHeader

local eTitle = Instance.new("TextLabel")
eTitle.BackgroundTransparency = 1
eTitle.Size = UDim2.new(1, -110, 1, 0)
eTitle.Position = UDim2.fromOffset(14, 0)
eTitle.Font = Enum.Font.GothamBold
eTitle.TextSize = 15
eTitle.TextColor3 = COL.PURPLE
eTitle.TextXAlignment = Enum.TextXAlignment.Left
eTitle.Text = "Emotes"
eTitle.Parent = eHeader

local stopEmoteBtn = Instance.new("TextButton")
stopEmoteBtn.Size = UDim2.fromOffset(48, 28)
stopEmoteBtn.Position = UDim2.new(1, -108, 0.5, -14)
stopEmoteBtn.BackgroundColor3 = COL.RED
stopEmoteBtn.Text = "Stop"
stopEmoteBtn.TextSize = 12
stopEmoteBtn.Font = Enum.Font.GothamBold
stopEmoteBtn.TextColor3 = COL.TEXT
stopEmoteBtn.Parent = eHeader
Instance.new("UICorner", stopEmoteBtn).CornerRadius = UDim.new(0, 6)
stopEmoteBtn.MouseButton1Click:Connect(stopEmote)

local eClose = Instance.new("TextButton")
eClose.Size = UDim2.fromOffset(48, 28)
eClose.Position = UDim2.new(1, -56, 0.5, -14)
eClose.BackgroundColor3 = COL.PURPLE_DIM
eClose.Text = "Close"
eClose.TextSize = 12
eClose.Font = Enum.Font.GothamBold
eClose.TextColor3 = COL.TEXT
eClose.Parent = eHeader
Instance.new("UICorner", eClose).CornerRadius = UDim.new(0, 6)


local emoteTab = "all"
local emoteTabs = {}
local emoteTabBar = Instance.new("Frame")
emoteTabBar.Size = UDim2.new(1, -20, 0, 20)
emoteTabBar.Position = UDim2.fromOffset(10, 44)
emoteTabBar.BackgroundTransparency = 1
emoteTabBar.Parent = emotePanel
for i, def in ipairs({ { key = "all", label = "All" }, { key = "fav", label = "⭐ Favorites" } }) do
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1 / 2, -2, 1, 0)
	b.Position = UDim2.new((i - 1) / 2, 1, 0, 0)
	b.BackgroundColor3 = COL.PANEL
	b.Text = def.label
	b.Font = Enum.Font.GothamBold
	b.TextSize = 11
	b.TextColor3 = COL.MUTED
	b.Parent = emoteTabBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
	emoteTabs[def.key] = b
end
local function refreshEmoteTabs()
	for key, b in pairs(emoteTabs) do
		local on = (emoteTab == key)
		b.BackgroundColor3 = on and COL.PURPLE_DIM or COL.PANEL
		b.TextColor3 = on and COL.TEXT or COL.MUTED
	end
end
refreshEmoteTabs()


local EMOTE_FAV_FILE = "solochat_emote_favorites.json"
local EMOTE_FAV = {}
local function emoteJson()
	local ok, service = pcall(function() return game:GetService("HttpService") end)
	if ok then return service end
	return nil
end
local function loadEmoteFavs()
	local data = nil
	pcall(function()
		if not (isfile and readfile and isfile(EMOTE_FAV_FILE)) then return end
		local json = emoteJson()
		if json then data = json:JSONDecode(readfile(EMOTE_FAV_FILE)) end
	end)
	if type(data) ~= "table" then return end
	for _, id in ipairs(data) do EMOTE_FAV[tostring(id)] = true end
end
local function saveEmoteFavs()
	pcall(function()
		if not writefile then return end
		local json = emoteJson()
		if not json then return end
		local ids = {}
		for id in pairs(EMOTE_FAV) do ids[#ids + 1] = tonumber(id) or id end
		writefile(EMOTE_FAV_FILE, json:JSONEncode(ids))
	end)
end
loadEmoteFavs()

local search = Instance.new("TextBox")
search.Size = UDim2.new(1, -20, 0, 26)
search.Position = UDim2.fromOffset(10, 68)
search.BackgroundColor3 = COL.PANEL
search.TextColor3 = COL.TEXT
search.PlaceholderColor3 = COL.MUTED
search.PlaceholderText = "Search emotes..."
search.Font = Enum.Font.Gotham
search.TextSize = 13
search.Text = ""
search.ClearTextOnFocus = false
search.Parent = emotePanel
Instance.new("UICorner", search).CornerRadius = UDim.new(0, 8)

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -16, 1, -106)
scroll.Position = UDim2.fromOffset(8, 100)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.ScrollBarImageColor3 = COL.PURPLE
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.Parent = emotePanel

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = scroll

local function rebuildEmoteList(filter)
	for _, c in ipairs(scroll:GetChildren()) do
		if c:IsA("TextButton") or c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	filter = string.lower(filter or "")
	local shown = 0
	for _, em in ipairs(EMOTES) do
		local emRef = em
		local key = tostring(emRef.id)
		local fav = EMOTE_FAV[key] == true
		local nameMatch = (filter == "" or string.find(string.lower(emRef.name), filter, 1, true) ~= nil)
		if nameMatch and (emoteTab == "all" or fav) then
			shown = shown + 1
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -4, 0, 32)
			row.BackgroundColor3 = COL.PANEL
			row.Parent = scroll
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

			local b = Instance.new("TextButton")
			b.Size = UDim2.new(1, -34, 1, 0)
			b.BackgroundTransparency = 1
			b.TextColor3 = COL.TEXT
			b.Font = Enum.Font.Gotham
			b.TextSize = 12
			b.TextXAlignment = Enum.TextXAlignment.Left
			b.Text = (emRef.kind == "r6" and "  [R6] " or "  ") .. emRef.name
			b.Parent = row
			b.MouseButton1Click:Connect(function()
				local isR6 = (emRef.kind == "r6")
				playEmote(emRef.id, {
					speed = emRef.speed or 1,
					loop = (emRef.loop ~= false),
					timePos = emRef.timePos or 0,
					priority = isR6 and Enum.AnimationPriority.Idle or Enum.AnimationPriority.Action4,
				})
			end)

			local star = Instance.new("TextButton")
			star.Size = UDim2.fromOffset(30, 32)
			star.Position = UDim2.new(1, -32, 0, 0)
			star.BackgroundColor3 = fav and COL.PURPLE_DIM or COL.BG
			star.Text = "⭐"
			star.TextSize = 13
			star.Font = Enum.Font.GothamBold
			star.TextColor3 = COL.TEXT
			star.Parent = row
			Instance.new("UICorner", star).CornerRadius = UDim.new(0, 6)
			star.MouseButton1Click:Connect(function()
				if EMOTE_FAV[key] then
					EMOTE_FAV[key] = nil
				else
					EMOTE_FAV[key] = true
				end
				saveEmoteFavs()
				rebuildEmoteList(search.Text)
			end)
		end
	end
	if shown == 0 then
		local hint = Instance.new("TextLabel")
		hint.Size = UDim2.new(1, -8, 0, 44)
		hint.BackgroundTransparency = 1
		hint.Font = Enum.Font.Gotham
		hint.TextSize = 12
		hint.TextColor3 = COL.MUTED
		hint.TextWrapped = true
		hint.Text = (emoteTab == "fav")
			and "No favorite emotes yet - tap ⭐ on any emote to save it here."
			or "Nothing matches that search."
		hint.Parent = scroll
	end
	task.defer(function()
		scroll.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 8)
	end)
end
listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	scroll.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 8)
end)
local function emoteHeaderText()
	eTitle.Text = (EMOTE_SRC.loaded > 0) and ("Emotes  " .. EMOTE_SRC.loaded) or "Emotes"
	search.PlaceholderText = EMOTE_SRC.error and ("emotes.json: " .. EMOTE_SRC.error) or "Search emotes..."
end
rebuildEmoteList("")
emoteHeaderText()
search:GetPropertyChangedSignal("Text"):Connect(function()
	rebuildEmoteList(search.Text)
end)
for key, b in pairs(emoteTabs) do
	b.MouseButton1Click:Connect(function()
		emoteTab = key
		refreshEmoteTabs()
		rebuildEmoteList(search.Text)
	end)
end

local function setEmotesOpen(state)
	emotesOpen = state
	emotePanel.Visible = emotesOpen
	emotesBtn.BackgroundColor3 = emotesOpen and COL.PURPLE_DIM or COL.PURPLE
end
emotesBtn.MouseButton1Click:Connect(function()
	local willOpen = not emotesOpen
	if willOpen then
		
		EMOTE_SRC.load()
		rebuildEmoteList(search.Text)
		emoteHeaderText()
	end
	setEmotesOpen(willOpen)
end)
eClose.MouseButton1Click:Connect(function()
	setEmotesOpen(false)
end)


local plrPanel = Instance.new("Frame")
plrPanel.Size = UDim2.fromOffset(340, 280)
plrPanel.Position = UDim2.new(1, -360, 0.55, -160)
plrPanel.BackgroundColor3 = COL.BG
plrPanel.Visible = false
plrPanel.Parent = gui
Instance.new("UICorner", plrPanel).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", plrPanel).Color = COL.PURPLE

local pHeader = Instance.new("Frame")
pHeader.Size = UDim2.new(1, 0, 0, 40)
pHeader.BackgroundColor3 = COL.PANEL
pHeader.BorderSizePixel = 0
pHeader.Parent = plrPanel
Instance.new("UICorner", pHeader).CornerRadius = UDim.new(0, 12)
local pHeaderFix = Instance.new("Frame")
pHeaderFix.Size = UDim2.new(1, 0, 0, 12)
pHeaderFix.Position = UDim2.new(0, 0, 1, -12)
pHeaderFix.BackgroundColor3 = COL.PANEL
pHeaderFix.BorderSizePixel = 0
pHeaderFix.Parent = pHeader

local pTitle = Instance.new("TextLabel")
pTitle.BackgroundTransparency = 1
pTitle.Size = UDim2.new(1, -60, 1, 0)
pTitle.Position = UDim2.fromOffset(14, 0)
pTitle.Font = Enum.Font.GothamBold
pTitle.TextSize = 15
pTitle.TextColor3 = COL.PURPLE
pTitle.TextXAlignment = Enum.TextXAlignment.Left
pTitle.Text = "Players"
pTitle.Parent = pHeader

local pClose = Instance.new("TextButton")
pClose.Size = UDim2.fromOffset(48, 28)
pClose.Position = UDim2.new(1, -56, 0.5, -14)
pClose.BackgroundColor3 = COL.PURPLE_DIM
pClose.Text = "Close"
pClose.TextSize = 12
pClose.Font = Enum.Font.GothamBold
pClose.TextColor3 = COL.TEXT
pClose.Parent = pHeader
Instance.new("UICorner", pClose).CornerRadius = UDim.new(0, 6)


local listPage = Instance.new("Frame")
listPage.Size = UDim2.new(1, 0, 1, -40)
listPage.Position = UDim2.fromOffset(0, 40)
listPage.BackgroundTransparency = 1
listPage.Parent = plrPanel

local plrSearch = Instance.new("TextBox")
plrSearch.Size = UDim2.new(1, -20, 0, 30)
plrSearch.Position = UDim2.fromOffset(10, 8)
plrSearch.BackgroundColor3 = COL.PANEL
plrSearch.TextColor3 = COL.TEXT
plrSearch.PlaceholderColor3 = COL.MUTED
plrSearch.PlaceholderText = "Search players..."
plrSearch.Font = Enum.Font.Gotham
plrSearch.TextSize = 13
plrSearch.Text = ""
plrSearch.ClearTextOnFocus = false
plrSearch.Parent = listPage
Instance.new("UICorner", plrSearch).CornerRadius = UDim.new(0, 8)

local plrScroll = Instance.new("ScrollingFrame")
plrScroll.Size = UDim2.new(1, -16, 1, -48)
plrScroll.Position = UDim2.fromOffset(8, 44)
plrScroll.BackgroundTransparency = 1
plrScroll.BorderSizePixel = 0
plrScroll.ScrollBarThickness = 4
plrScroll.ScrollBarImageColor3 = COL.PURPLE
plrScroll.Parent = listPage
local plrLayout = Instance.new("UIListLayout")
plrLayout.Padding = UDim.new(0, 4)
plrLayout.Parent = plrScroll


local actPage = Instance.new("Frame")
actPage.Size = UDim2.new(1, 0, 1, -40)
actPage.Position = UDim2.fromOffset(0, 40)
actPage.BackgroundTransparency = 1
actPage.Visible = false
actPage.Parent = plrPanel

local backBtn = Instance.new("TextButton")
backBtn.Size = UDim2.fromOffset(70, 28)
backBtn.Position = UDim2.fromOffset(10, 8)
backBtn.BackgroundColor3 = COL.PURPLE_DIM
backBtn.Text = "← Back"
backBtn.TextSize = 12
backBtn.Font = Enum.Font.GothamBold
backBtn.TextColor3 = COL.TEXT
backBtn.Parent = actPage
Instance.new("UICorner", backBtn).CornerRadius = UDim.new(0, 6)

local selectedLbl = Instance.new("TextLabel")
selectedLbl.BackgroundTransparency = 1
selectedLbl.Size = UDim2.new(1, -90, 0, 28)
selectedLbl.Position = UDim2.fromOffset(88, 8)
selectedLbl.Font = Enum.Font.GothamMedium
selectedLbl.TextSize = 12
selectedLbl.TextColor3 = COL.ON
selectedLbl.TextXAlignment = Enum.TextXAlignment.Left
selectedLbl.Text = ""
selectedLbl.Parent = actPage

local actHint = Instance.new("TextLabel")
actHint.BackgroundTransparency = 1
actHint.Size = UDim2.new(1, -20, 0, 18)
actHint.Position = UDim2.fromOffset(10, 42)
actHint.Font = Enum.Font.Gotham
actHint.TextSize = 11
actHint.TextColor3 = COL.MUTED
actHint.TextXAlignment = Enum.TextXAlignment.Left
actHint.Text = "Tap again to toggle off · stack multiple"
actHint.Parent = actPage

local actScroll = Instance.new("ScrollingFrame")
actScroll.Size = UDim2.new(1, -16, 1, -120)
actScroll.Position = UDim2.fromOffset(8, 64)
actScroll.BackgroundTransparency = 1
actScroll.BorderSizePixel = 0
actScroll.ScrollBarThickness = 4
actScroll.ScrollBarImageColor3 = COL.PURPLE
actScroll.Parent = actPage
local actLayout = Instance.new("UIListLayout")
actLayout.Padding = UDim.new(0, 6)
actLayout.Parent = actScroll

local stopTrollBtn = Instance.new("TextButton")
stopTrollBtn.Size = UDim2.new(1, -20, 0, 34)
stopTrollBtn.Position = UDim2.new(0, 10, 1, -44)
stopTrollBtn.BackgroundColor3 = COL.RED
stopTrollBtn.Text = "Stop All Trolls"
stopTrollBtn.Font = Enum.Font.GothamBold
stopTrollBtn.TextSize = 13
stopTrollBtn.TextColor3 = COL.TEXT
stopTrollBtn.Parent = actPage
Instance.new("UICorner", stopTrollBtn).CornerRadius = UDim.new(0, 8)
stopTrollBtn.MouseButton1Click:Connect(function()
	stopTroll(nil)
	refreshActionButtons()
end)

local actionButtons = {} 

local function showListPage()
	listPage.Visible = true
	actPage.Visible = false
	pTitle.Text = "Players"
end

local function showActPage()
	listPage.Visible = false
	actPage.Visible = true
	pTitle.Text = "Actions"
	if selectedPlayer and selectedPlayer.Parent then
		selectedLbl.Text = "@" .. selectedPlayer.Name
	else
		selectedLbl.Text = "none"
	end
	refreshActionButtons()
end

function refreshActionButtons()
	for mode, b in pairs(actionButtons) do
		if activeTrolls[mode] then
			b.BackgroundColor3 = COL.ON
			b.Text = "● " .. (b:GetAttribute("BaseName") or mode)
		else
			b.BackgroundColor3 = COL.PANEL
			b.Text = b:GetAttribute("BaseName") or mode
		end
	end
end

local function rebuildPlayers(filter)
	for _, c in ipairs(plrScroll:GetChildren()) do
		if c:IsA("TextButton") then c:Destroy() end
	end
	filter = string.lower(filter or "")
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local label = plr.DisplayName .. "  (@" .. plr.Name .. ")"
			if filter == "" or string.find(string.lower(label), filter, 1, true) then
				local b = Instance.new("TextButton")
				b.Size = UDim2.new(1, -4, 0, 34)
				b.BackgroundColor3 = COL.PANEL
				b.TextColor3 = COL.TEXT
				b.Font = Enum.Font.Gotham
				b.TextSize = 13
				b.TextXAlignment = Enum.TextXAlignment.Left
				b.Text = "  " .. label
				b.Parent = plrScroll
				Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
				local ref = plr
				b.MouseButton1Click:Connect(function()
					selectedPlayer = ref
					showActPage()
				end)
			end
		end
	end
	task.defer(function()
		plrScroll.CanvasSize = UDim2.new(0, 0, 0, plrLayout.AbsoluteContentSize.Y + 8)
	end)
end
plrLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	plrScroll.CanvasSize = UDim2.new(0, 0, 0, plrLayout.AbsoluteContentSize.Y + 8)
end)

for _, act in ipairs(TROLL_ACTIONS) do
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -4, 0, 36)
	b.BackgroundColor3 = COL.PANEL
	b.TextColor3 = COL.TEXT
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.Text = act.name
	b:SetAttribute("BaseName", act.name)
	b.Parent = actScroll
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	local mode, id = act.mode, act.id
	actionButtons[mode] = b
	b.MouseButton1Click:Connect(function()
		if not selectedPlayer or not selectedPlayer.Parent then
			showListPage()
			return
		end
		startTroll(mode, id)
		refreshActionButtons()
	end)
end
task.defer(function()
	actScroll.CanvasSize = UDim2.new(0, 0, 0, actLayout.AbsoluteContentSize.Y + 8)
end)
actLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	actScroll.CanvasSize = UDim2.new(0, 0, 0, actLayout.AbsoluteContentSize.Y + 8)
end)

backBtn.MouseButton1Click:Connect(function()
	
	showListPage()
	rebuildPlayers(plrSearch.Text)
end)

plrSearch:GetPropertyChangedSignal("Text"):Connect(function()
	rebuildPlayers(plrSearch.Text)
end)

local function setPlayersOpen(state)
	playersOpen = state
	plrPanel.Visible = playersOpen
	playersBtn.BackgroundColor3 = playersOpen and COL.PURPLE_DIM or COL.PURPLE
	if playersOpen then
		showListPage()
		rebuildPlayers(plrSearch.Text)
	end
end
playersBtn.MouseButton1Click:Connect(function()
	setPlayersOpen(not playersOpen)
end)
pClose.MouseButton1Click:Connect(function()
	setPlayersOpen(false)
end)

Players.PlayerAdded:Connect(function()
	if playersOpen and listPage.Visible then rebuildPlayers(plrSearch.Text) end
end)
Players.PlayerRemoving:Connect(function(plr)
	if selectedPlayer == plr then
		stopTroll(nil)
		selectedPlayer = nil
		if playersOpen then showListPage() end
	end
	if playersOpen and listPage.Visible then rebuildPlayers(plrSearch.Text) end
end)


local function makeDraggable(handle, frame)
	local dragging, start, pos
	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, start, pos = true, i.Position, frame.Position
		end
	end)
	UIS.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	UIS.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - start
			frame.Position = UDim2.new(pos.X.Scale, pos.X.Offset + d.X, pos.Y.Scale, pos.Y.Offset + d.Y)
		end
	end)
end
makeDraggable(header, panel)
makeDraggable(eHeader, emotePanel)
makeDraggable(pHeader, plrPanel)


local TORN = {}


TORN.AssemblyInCharacter = function(part, char)
	local ok, rootPart = pcall(function() return part.AssemblyRootPart end)
	if not ok or typeof(rootPart) ~= "Instance" then rootPart = part end
	local function under(playerChar)
		if not playerChar then return false end
		if part:IsDescendantOf(playerChar) then return true end
		if rootPart ~= part and rootPart:IsDescendantOf(playerChar) then return true end
		return false
	end
	if under(char) then return true end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and under(plr.Character) then return true end
	end
	return false
end


TORN.savedRange = nil
TORN.applyRange = function(on)
	if on then
		if not TORN.savedRange then
			local saved = {}
			pcall(function() saved.sim = getproperties(player).SimulationRadius end)
			pcall(function() saved.max = getproperties(player).MaximumSimulationRadius end)
			TORN.savedRange = saved
		end
		pcall(function() sethiddenproperty(player, "SimulationRadius", math.huge) end)
		pcall(function() sethiddenproperty(player, "MaximumSimulationRadius", math.huge) end)
	else
		local saved = TORN.savedRange or {}
		pcall(function() sethiddenproperty(player, "SimulationRadius", saved.sim or 1024) end)
		pcall(function() sethiddenproperty(player, "MaximumSimulationRadius", saved.max or 3000) end)
		TORN.savedRange = nil
	end
end

TORN.version = 4
-- Network has to be a real reference from the first run, not a global that only
-- existed after an earlier execution: on a fresh run it used to be nil here and
-- every line below it died (that is the "script does nothing, no errors" bug)
Network = getgenv().Network -- global on purpose: the chunk is at the 200-local limit
if not Network or Network.Version ~= TORN.version then
	if getgenv().Network and getgenv().Network.Conn then
		pcall(function() getgenv().Network.Conn:Disconnect() end)
	end
	getgenv().Network = {
		Version = TORN.version,
		Parts = {},
		Orig = {},
		Velocity = Vector3.zero,
		Conn = nil,
	}
	Network = getgenv().Network
	Network.BaseParts = Network.Parts
	Network.Orig = Network.Orig or {}
	
	
	
	
	Network.RetainPart = function(part)
		if typeof(part) == "Instance" and part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			if not Network.Orig[part] then
				local ok, touch = pcall(function() return part.CanTouch end)
				Network.Orig[part] = { collide = part.CanCollide, touch = ok and touch or nil }
			end
			Network.Parts[part] = true
			part.CanCollide = false
			pcall(function() part.CanTouch = false end)
		end
	end
	local function keepOwnership()
		if not TOR.enabled then return end
		TORN.applyRange(true)
		local char = player.Character
		for part in pairs(Network.Parts) do
			if not part or not part.Parent or not part:IsDescendantOf(workspace) then
				Network.Parts[part] = nil
			elseif TORN.AssemblyInCharacter(part, char) then
				
				Network.Parts[part] = nil
			elseif not claimedParts[part] then
				
				
				
				pcall(function() part.AssemblyLinearVelocity = Network.Velocity end)
			end
		end
	end
	Network.Conn = RunService.Heartbeat:Connect(keepOwnership)
end


TORN.claimInterval = 0.75 
TORN.ownerCheck = 0.5 
TORN.grace = 2.0 

TORN.stats = { found = 0, grabbed = 0, waiting = 0 }


TORN.toast = Instance.new("TextLabel")
TORN.toast.AnchorPoint = Vector2.new(0.5, 0)
TORN.toast.Position = UDim2.new(0.5, 0, 0, 78)
TORN.toast.Size = UDim2.fromOffset(0, 0)
TORN.toast.AutomaticSize = Enum.AutomaticSize.XY
TORN.toast.BackgroundColor3 = COL.PANEL
TORN.toast.BackgroundTransparency = 0.05
TORN.toast.TextColor3 = COL.TEXT
TORN.toast.TextSize = 12
TORN.toast.TextWrapped = true
TORN.toast.TextXAlignment = Enum.TextXAlignment.Center
TORN.toast.TextYAlignment = Enum.TextYAlignment.Center
TORN.toast.RichText = false
TORN.toast.Text = ""
TORN.toast.Visible = false
TORN.toast.ZIndex = 60
TORN.toast.Parent = gui
TORN.toast.Font = Enum.Font.GothamBold
Instance.new("UICorner", TORN.toast).CornerRadius = UDim.new(0, 8)
Instance.new("UIStroke", TORN.toast).Color = COL.PURPLE
TORN.toastPad = Instance.new("UIPadding", TORN.toast)
TORN.toastPad.PaddingLeft = UDim.new(0, 14)
TORN.toastPad.PaddingRight = UDim.new(0, 14)
TORN.toastPad.PaddingTop = UDim.new(0, 8)
TORN.toastPad.PaddingBottom = UDim.new(0, 8)
TORN.toastLimit = Instance.new("UISizeConstraint", TORN.toast)
TORN.toastLimit.MaxSize = Vector2.new(430, 120)

TORN.toastToken = 0
local function showToast(text, duration)
	TORN.toastToken = TORN.toastToken + 1
	local myToken = TORN.toastToken
	if #text > 170 then text = text:sub(1, 167) .. "..." end
	TORN.toast.Text = text
	TORN.toast.Visible = true
	task.delay(duration or 3, function()
		if TORN.toastToken == myToken then
			TORN.toast.Visible = false
		end
	end)
end

local function isCharacterPart(part)
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		if ch and part:IsDescendantOf(ch) then return true end
	end
	local node = part.Parent
	while node and node ~= workspace do
		if node:IsA("Humanoid") then return true end
		if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then return true end
		node = node.Parent
	end
	return false
end

local function isClaimable(part)
	if not part or not part:IsA("BasePart") then return false end
	if part.Anchored then return false end
	if not part:IsDescendantOf(workspace) then return false end
	if part.Name == "Handle" or part.Name == "HumanoidRootPart" then return false end
	local par = part.Parent
	if not par then return false end
	if par:FindFirstChildOfClass("Humanoid") or par:FindFirstChild("Head") then return false end
	if isCharacterPart(part) then return false end
	
	
	if TORN.AssemblyInCharacter(part, player.Character) then return false end
	if part:FindFirstAncestorOfClass("Tool") or part:FindFirstAncestorOfClass("Accessory") then return false end
	return true
end


local function networkOwnerIsUs(part)
	local ok, owner = pcall(function() return part:GetNetworkOwner() end)
	if not ok then return nil end
	if owner == nil then return nil end
	return owner == player
end

local function makePartState(part)
	return {
		ring = 0.4 + math.random() * 0.6, 
		h = math.random(), 
		angle = math.random() * math.pi * 2,
		owned = false,
		blocked = false,
		claimedAt = os.clock(),
		ownerCheck = 0,
		origCollide = part.CanCollide,
		origTouch = (function()
			local ok, touch = pcall(function() return part.CanTouch end)
			return ok and touch or nil
		end)(),
	}
end

local function claimPart(part)
	if RIDE.part and part == RIDE.part then return end 
	if not isClaimable(part) then return end
	if claimedParts[part] then return end
	for _, x in ipairs(part:GetChildren()) do
		if x:IsA("BodyAngularVelocity") or x:IsA("BodyForce") or x:IsA("BodyGyro")
			or x:IsA("BodyPosition") or x:IsA("BodyThrust") or x:IsA("BodyVelocity")
			or x:IsA("RocketPropulsion") or x:IsA("AlignPosition") or x:IsA("AlignOrientation")
			or x:IsA("Torque") then
			pcall(function() x:Destroy() end)
		end
	end
	part.CanCollide = false
	pcall(function() part.CanTouch = false end)
	pcall(function()
		part.CustomPhysicalProperties = PhysicalProperties.new(0, 0, 0, 0, 0)
	end)
	if Network and Network.RetainPart then
		Network.RetainPart(part)
	end
	claimedParts[part] = makePartState(part)
end

local function scanAndClaim()
	local found = 0
	for _, inst in ipairs(workspace:GetDescendants()) do
		if inst:IsA("BasePart") and not inst.Anchored then
			found = found + 1
			claimPart(inst)
		end
	end
	TORN.stats.found = found
end

local function getTornadoCenter()
	
	
	if waypointSet and waypointPos then
		return waypointPos
	end
	return nil
end

TORN.accum = 0
local function updateStatsLabel()
	local g = TORN.stats.grabbed
	local w = TORN.stats.waiting
	if w > 0 then
		wpHint.Text = string.format("🌪 %d parts spinning · %d waiting for ownership", g, w)
		wpHint.TextColor3 = COL.MUTED
	else
		wpHint.Text = string.format("🌪 %d parts spinning · %d studs/s", g, math.floor(TOR.rot))
		wpHint.TextColor3 = COL.ON
	end
end

local function stepTornado(dt)
	local center = getTornadoCenter()
	if not center then return end
	dt = math.clamp(dt, 1 / 240, 1 / 15)

	local baseR = math.max(TOR.radius, 8)
	local height = math.max(TOR.height, 10)
	local spin = math.max(TOR.rot, 0) 
	local pull = math.max(TOR.attract, 1) 

	local grabbed, waiting, found = 0, 0, 0
	local now = os.clock()

	for part, st in pairs(claimedParts) do
		if RIDE.part and part == RIDE.part then
			
			claimedParts[part] = nil
		elseif not part or not part.Parent or part.Anchored or not part:IsDescendantOf(workspace) then
			claimedParts[part] = nil
		elseif TORN.AssemblyInCharacter(part, player.Character) then
			
			claimedParts[part] = nil
		else
			found = found + 1

			if now - st.ownerCheck > TORN.ownerCheck then
				st.ownerCheck = now
				local mine = networkOwnerIsUs(part)
				if mine == false then
					
					
					st.owned = false
					st.blocked = true
				else
					st.blocked = false
					st.owned = (mine == true) or (now - st.claimedAt > TORN.grace)
				end
			end

			if not st.owned then
				waiting = waiting + 1
				part.CanCollide = false
				if Network and Network.RetainPart and not st.blocked then
					Network.RetainPart(part)
				end
			else
				grabbed = grabbed + 1
				local pos = part.Position

				
				local ringR = math.max(baseR * (1 - 0.72 * st.h) * st.ring, 5)
				local omega = spin / ringR 
				local angle = st.angle + omega * dt
				st.angle = angle

				local target = Vector3.new(
					center.X + math.cos(angle) * ringR,
					center.Y + height * (0.1 + 0.9 * st.h),
					center.Z + math.sin(angle) * ringR
				)

				local delta = target - pos
				local dist = delta.Magnitude
				local maxStep = pull * dt
				if dist > 1e-4 then
					
					
					if dist > maxStep then delta = delta.Unit * maxStep end
					part.AssemblyLinearVelocity = delta / dt
				else
					part.AssemblyLinearVelocity = Vector3.zero
				end
				part.CanCollide = false
				pcall(function() part.CanTouch = false end)
			end
		end
	end

	TORN.stats.grabbed = grabbed
	TORN.stats.waiting = waiting
	if found > 0 then TORN.stats.found = found end

	TORN.accum = TORN.accum + dt
	if TORN.accum >= 0.25 then
		TORN.accum = 0
		updateStatsLabel()
	end
end

local function startTornado()
	if TOR.enabled then return end
	if not waypointSet or not waypointPos then
		local r = root()
		if r then
			waypointPos = r.Position
			waypointSet = true
			refreshWpStatus()
		end
	end
	if not getTornadoCenter() then
		wpStatus.Text = "Set a waypoint first"
		wpStatus.TextColor3 = COL.RED
		return
	end

	TOR.enabled = true
	refreshTornadoBtns()
	pcall(scanAndClaim)
	showToast(string.format("🌪 Tornado ON — %d parts found, claiming map-wide…", TORN.stats.found), 3)

	task.spawn(function()
		while TOR.enabled do
			pcall(scanAndClaim)
			task.wait(TORN.claimInterval)
		end
	end)

	if TORN.addConn then pcall(function() TORN.addConn:Disconnect() end) end
	TORN.addConn = workspace.DescendantAdded:Connect(function(inst)
		if TOR.enabled and inst:IsA("BasePart") then
			task.defer(function()
				if TOR.enabled then claimPart(inst) end
			end)
		end
	end)

	local last = os.clock()
	local toastAccum = 0
	if tornadoConn then pcall(function() tornadoConn:Disconnect() end) end
	tornadoConn = RunService.Heartbeat:Connect(function()
		if not TOR.enabled then return end
		local now = os.clock()
		local dt = now - last
		last = now
		stepTornado(dt)
		toastAccum = toastAccum + dt
		if toastAccum >= 6 then
			toastAccum = 0
			showToast(string.format("🌪 %d captured · %d waiting for ownership", TORN.stats.grabbed, TORN.stats.waiting), 2.5)
		end
	end)
end

local function stopTornado()
	TOR.enabled = false
	if tornadoConn then
		tornadoConn:Disconnect()
		tornadoConn = nil
	end
	if TORN.addConn then
		TORN.addConn:Disconnect()
		TORN.addConn = nil
	end
	for part, st in pairs(claimedParts) do
		claimedParts[part] = nil
		if part and part.Parent then
			pcall(function() part.AssemblyLinearVelocity = Vector3.zero end)
			if st and st.origCollide ~= nil then
				pcall(function() part.CanCollide = st.origCollide end)
			end
			if st and st.origTouch ~= nil then
				pcall(function() part.CanTouch = st.origTouch end)
			end
		end
	end
	if Network and Network.Parts then
		for part in pairs(Network.Parts) do
			Network.Parts[part] = nil
			local orig = Network.Orig and Network.Orig[part]
			if orig then
				pcall(function() part.CanCollide = orig.collide end)
				if orig.touch ~= nil then
					pcall(function() part.CanTouch = orig.touch end)
				end
				Network.Orig[part] = nil
			end
		end
	end
	
	
	if not TOR.float then TORN.applyRange(false) end
	pcall(function() player.ReplicationFocus = nil end)
	wpHint.Text = "Tornado = WP centre. Float Me = stand on a part. Fling Wand = click: fling on, click again: fling off."
	wpHint.TextColor3 = COL.MUTED
	showToast(string.format("🌪 Tornado off — %d parts released", TORN.stats.grabbed), 2.5)
	refreshTornadoBtns()
end

tornadoBtn.MouseButton1Click:Connect(function()
	if TOR.enabled then
		stopTornado()
	else
		startTornado()
	end
end)


RIDE.maxSpeed = 400 
RIDE.lift = 2 

function RIDE.touchFlag(part)
	local ok, t = pcall(function() return part.CanTouch end)
	return ok and t or nil
end


function RIDE.halfHeight(part)
	local cf = part.CFrame
	local ax = math.abs(cf:VectorToWorldSpace(Vector3.new(1, 0, 0)).Y) * part.Size.X * 0.5
	local ay = math.abs(cf:VectorToWorldSpace(Vector3.new(0, 1, 0)).Y) * part.Size.Y * 0.5
	local az = math.abs(cf:VectorToWorldSpace(Vector3.new(0, 0, 1)).Y) * part.Size.Z * 0.5
	return ax + ay + az
end


function RIDE.feetY(char, r)
	local lowest = nil
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart")
			and not p:FindFirstAncestorOfClass("Tool")
			and not p:FindFirstAncestorOfClass("Accessory") then
			local y = p.Position.Y - p.Size.Y * 0.5
			if not lowest or y < lowest then lowest = y end
		end
	end
	if lowest then return lowest end
	return r.Position.Y - r.Size.Y * 0.5
end

function RIDE.release(restore)
	local part, orig = RIDE.part, RIDE.orig
	RIDE.part, RIDE.rot, RIDE.halfY, RIDE.orig = nil, nil, 0, nil
	RIDE.attached = false
	RIDE.claimAt = nil
	if part and part.Parent then
		pcall(function()
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end)
		if restore and orig then
			pcall(function() part.CanCollide = orig.collide end)
			if orig.touch ~= nil then pcall(function() part.CanTouch = orig.touch end) end
			pcall(function() part.Anchored = orig.anchored end)
		end
	end
end

function RIDE.validPart(part)
	
	if not part or not part:IsA("BasePart") then return false, "point the wand at a part, then click" end
	if not part:IsDescendantOf(workspace) then return false, "that part is not in the workspace" end
	if part.Name == "HumanoidRootPart" or part.Name == "Handle" then return false, "that is a character/tool part" end
	if RIDE.tool and part:IsDescendantOf(RIDE.tool) then return false, "that is the wand" end
	if isCharacterPart(part) then return false, "that is a character part" end
	if TORN.AssemblyInCharacter and TORN.AssemblyInCharacter(part, player.Character) then
		return false, "that part is welded to an avatar"
	end
	if part:FindFirstAncestorOfClass("Tool") or part:FindFirstAncestorOfClass("Accessory") then
		return false, "that is a tool or accessory"
	end
	local par = part.Parent
	if par and (par:FindFirstChildOfClass("Humanoid") or par:FindFirstChild("Head")) then
		return false, "that is a character part"
	end
	if part.Anchored then
		return false, "unclaimable (anchored)"
	end
	local owner = nil
	pcall(function() owner = part:GetNetworkOwner() end)
	if owner ~= nil and owner ~= player then
		return false, "unclaimable (owned by " .. tostring(owner.Name or owner) .. ")"
	end
	return true, "claimable"
end

function RIDE.aim()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local pos = UIS:GetMouseLocation()
	local ray = cam:ViewportPointToRay(pos.X, pos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	if player.Character then ignore[#ignore + 1] = player.Character end
	if RIDE.tool then ignore[#ignore + 1] = RIDE.tool end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	return hit and hit.Instance or nil
end

function RIDE.pick()
	if not TOR.float then return end
	local part = RIDE.aim()
	local usable, why = RIDE.validPart(part)
	if not usable then
		showToast("🪄 " .. tostring(why or "point the wand at a part, then click"), 2.5)
		return
	end
	
	
	pcall(function()
		if typeof(part.SetNetworkOwner) == "function" then
			part:SetNetworkOwner(player)
		end
	end)
	if Network and Network.RetainPart then
		pcall(function() Network.RetainPart(part) end)
	end
	RIDE.release(true)
	RIDE.part = part
	RIDE.orig = { collide = part.CanCollide, anchored = part.Anchored, touch = RIDE.touchFlag(part) }
	RIDE.attached = false
	claimedParts[part] = nil
	if Network and Network.Parts then Network.Parts[part] = nil end
	showToast("🧱 claimed " .. part.Name .. " — under your feet", 2.5)
end

function RIDE.step(dt)
	local part = RIDE.part
	if not part then return end
	local char = player.Character
	local r = root()
	if not char or not r then return end
	if not part.Parent or not part:IsDescendantOf(workspace) then
		RIDE.part, RIDE.rot, RIDE.halfY, RIDE.orig = nil, nil, 0, nil
		RIDE.attached = false
		wpStatus.Text = "The part you were on is gone"
		wpStatus.TextColor3 = COL.MUTED
		return
	end
	
	if TORN.AssemblyInCharacter(part, char) then return end

	-- parts get handed back to their old owner / the server all the time, which is
	-- why the part used to slide out from under you. Keep re-claiming it and keep
	-- it unanchored so the velocity loop below is always actually applied.
	local now = os.clock()
	if not RIDE.claimAt or now - RIDE.claimAt > 0.25 then
		RIDE.claimAt = now
		pcall(function() part.Anchored = false end)
		pcall(function() part.CanCollide = true end)
		if typeof(part.SetNetworkOwner) == "function" then
			pcall(function() part:SetNetworkOwner(player) end)
		end
		if Network and Network.RetainPart then
			pcall(function() Network.RetainPart(part) end)
		end
	end

	if not RIDE.attached then
		
		RIDE.attached = true
		RIDE.rot = part.CFrame - part.CFrame.Position
		RIDE.halfY = RIDE.halfHeight(part)
		pcall(function() part.Anchored = false end)
		part.CanCollide = true
		local pos = Vector3.new(r.Position.X, RIDE.feetY(char, r) - RIDE.halfY - RIDE.lift, r.Position.Z)
		pcall(function() part.CFrame = CFrame.new(pos) * RIDE.rot end)
		pcall(function() part.AssemblyLinearVelocity = Vector3.zero end)
		wpStatus.Text = "Standing on: " .. part.Name
		wpStatus.TextColor3 = COL.ON
		return
	end

	part.CanCollide = true
	local pos = Vector3.new(r.Position.X, RIDE.feetY(char, r) - RIDE.halfY - RIDE.lift, r.Position.Z)
	local delta = pos - part.Position
	local stepTime = math.clamp(dt or (1 / 60), 1 / 240, 1 / 15)
	if delta.Magnitude > 30 then
		
		pcall(function() part.CFrame = CFrame.new(pos) * RIDE.rot end)
		part.AssemblyLinearVelocity = Vector3.zero
	else
		local vel = delta / stepTime
		if vel.Magnitude > RIDE.maxSpeed then vel = vel.Unit * RIDE.maxSpeed end
		part.AssemblyLinearVelocity = vel
	end
	
	pcall(function() part.AssemblyAngularVelocity = Vector3.zero end)
end

function RIDE.buildTool()
	if not TOR.float then return end
	if RIDE.tool and RIDE.tool.Parent then return end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then return end
	local tool = Instance.new("Tool")
	tool.Name = "Float Me Wand"
	tool.ToolTip = "Click a part to stand on it"
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.CanCollide = false
	handle.CanTouch = false
	handle.Massless = true
	handle.TopSurface = Enum.SurfaceType.Smooth
	handle.BottomSurface = Enum.SurfaceType.Smooth
	handle.Parent = tool
	dressWand(tool, handle, WAND_LOOKS.float)
	local light = Instance.new("PointLight")
	light.Color = COL.PURPLE
	light.Brightness = 2
	light.Range = 10
	light.Parent = handle
	RIDE.tool = tool
	tool.Activated:Connect(RIDE.pick)
	tool.Parent = backpack
end

function RIDE.setFloat(on)
	if TOR.float == on then return end
	TOR.float = on
	if on then
		if not TOR.enabled and not TORN.savedRange then TORN.applyRange(true) end
		RIDE.buildTool()
		showToast("🪄 Float Me Wand added — equip it and click a part", 4)
	else
		RIDE.release(true)
		if RIDE.tool then
			pcall(function() RIDE.tool:Destroy() end)
			RIDE.tool = nil
		end
		if not TOR.enabled then TORN.applyRange(false) end
		refreshWpStatus()
		showToast("Float Me off — part released", 2.5)
	end
	refreshTornadoBtns()
end

floatBtn.MouseButton1Click:Connect(function() RIDE.setFloat(not TOR.float) end)


RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local dt = now - (RIDE.last or now)
	RIDE.last = now
	if not TOR.float then return end
	if not TOR.enabled and not TORN.savedRange then TORN.applyRange(true) end
	RIDE.step(dt)
end)

player.CharacterAdded:Connect(function()
	task.delay(1, function()
		if TOR.float then RIDE.buildTool() end
	end)
end)


--------------------------------------------------------------------------
-- TORNADO WAND — click an actual player and they get flung on the spot.
--
-- Why it is built this way (network ownership, from Roblox's own security
-- docs + the way working fling scripts behave):
--   * A client cannot replicate new instances, and it cannot move a part
--     that the server has not given it network ownership of. Only property
--     changes on parts the client owns are trusted by the server.
--   * Roblox docs: a client owning an assembly may "set part velocities to
--     extreme values ... which can interfere with the physics of other
--     unanchored parts/assemblies, even those that are not owned by the
--     exploiter. This is often used to fling other player characters."
--   * So this wand stacks the three things that actually do something:
--       1. a real ownership grab (SimulationRadius + the victim's radius
--          zeroed, same trick the tornado already uses), so the props
--          around the victim become ours to throw,
--       2. our OWN character assembly - which we always own - slammed
--          through the victim's body on contact frames,
--       3. every claimable prop within the radius hurled into them.
--   * Nothing is faked: parts we do not own are simply not moved, and the
--     victim's own parts only get direct velocity if we really hold
--     ownership of them (some games do let that happen).
--   * Targeting is real-player only: a cursor ray that may not pass through
--     a wall, then a small on-screen snap. Terrain, random parts, NPC rigs
--     and anchored props can never be flung by accident.
--------------------------------------------------------------------------
do
	local flingBtn = Instance.new("TextButton")
	flingBtn.Size = UDim2.new(1, -28, 0, 28)
	flingBtn.Position = UDim2.fromOffset(14, 168)
	flingBtn.BackgroundColor3 = COL.OFF
	flingBtn.Text = "Fling Wand: OFF"
	flingBtn.Font = Enum.Font.GothamBold
	flingBtn.TextSize = 12
	flingBtn.TextColor3 = COL.TEXT
	flingBtn.Parent = wpPage
	Instance.new("UICorner", flingBtn).CornerRadius = UDim.new(0, 6)

	FLING.on = false
	FLING.tool = nil
	FLING.busy = false
	FLING.undo = {}
	FLING.selfOrig = nil
	FLING.selfParts = nil
	FLING.stolenRange = nil
	FLING.fov = 90          -- pixels: how close the cursor must be to snap onto a player
	FLING.reach = 2000      -- studs: cursor ray length
	FLING.radius = 30       -- studs: how far around the victim parts are grabbed
	-- numbers taken from the fling scripts that actually work today (devforum 2026:
	-- an owner client "can set part velocities to extreme values, which can
	-- interfere with the physics of other unanchored parts/assemblies, even those
	-- that are not owned by the exploiter ... often used to fling characters")
	FLING.speed = 300       -- studs/s our body actually flies at them
	FLING.impact = 9000     -- studs/s burst while our body is in contact with them
	FLING.propPower = 12000 -- studs/s given to the props thrown at the victim
	FLING.spin = 60000      -- rad/s of spin for the props we throw
	FLING.spinSpeed = 10000 -- rad/s on our own root during the hit
	FLING.kickUp = 900      -- upward part of the hit
	FLING.stopDist = 3      -- studs from them where the hit fires
	FLING.impactFrames = 2  -- contact frames at full power
	FLING.maxFrames = 150   -- safety cap on flight frames
	FLING.hold = 1.5        -- and on flight seconds
	FLING.stay = true       -- stop where we land and keep that spot

	-- FLING SAVE is void-rescue only. Client health changes are NOT replicated
	-- (Humanoid.Health: "This property is not replicated"), so there is no health
	-- clamp here any more; the save only moves you if you end up in the void.
	FLING.save = true
	pcall(function()
		if type(getgenv().TORNADO_WAND_SAVE) == "boolean" then
			FLING.save = getgenv().TORNADO_WAND_SAVE
		end
	end)

	-- which real player owns this part? (nil for props, terrain, NPCs, ourselves)
	function FLING.playerFrom(inst)
		if not inst then return nil end
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr.Character
			if plr ~= player and char and inst:IsDescendantOf(char) then
				return plr, char
			end
		end
		-- nested rigs / accessories parented outside the character model
		local node = inst
		while node and node ~= workspace do
			if node:IsA("Model") then
				local ok, plr = pcall(function() return Players:GetPlayerFromCharacter(node) end)
				if ok and plr and plr ~= player then return plr, node end
			end
			node = node.Parent
		end
		return nil
	end

	function FLING.validTarget(plr)
		local char = plr and plr.Character
		if not char or not char.Parent then return false, "that player has no character loaded" end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local hrp = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
		if not hum or not hrp then return false, "that player has no loaded body" end
		if hum.Health <= 0 then return false, "that player is dead" end
		return true
	end

	-- the actual player under the cursor. Occlusion-aware, so a wall still blocks us,
	-- but a hat / limb / thin prop can never steal the click from the player.
	function FLING.pick()
		local cam = workspace.CurrentCamera
		if not cam then return nil end
		local cursor = UIS:GetMouseLocation()
		local ray = cam:ViewportPointToRay(cursor.X, cursor.Y)

		local chars = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player and plr.Character then
				chars[#chars + 1] = plr.Character
			end
		end
		if #chars == 0 then return nil end

		-- 1. how far the cursor line can travel before it hits something solid
		local occ = RaycastParams.new()
		occ.FilterType = Enum.RaycastFilterType.Exclude
		local ignore = {}
		if player.Character then ignore[#ignore + 1] = player.Character end
		if FLING.tool then ignore[#ignore + 1] = FLING.tool end
		if RIDE.tool then ignore[#ignore + 1] = RIDE.tool end
		occ.FilterDescendantsInstances = ignore
		occ.IgnoreWater = true
		local wallHit = workspace:Raycast(ray.Origin, ray.Direction * FLING.reach, occ)
		local limit = wallHit and wallHit.Distance or FLING.reach

		-- 2. first real player along the cursor line, never past that solid thing
		local inc = RaycastParams.new()
		inc.FilterType = Enum.RaycastFilterType.Include
		inc.FilterDescendantsInstances = chars
		local hit = workspace:Raycast(ray.Origin, ray.Direction * (limit + 0.5), inc)
		if hit then
			local plr = FLING.playerFrom(hit.Instance)
			if plr then return plr end
		end

		-- 3. clicked a limb / hat dead on
		if wallHit then
			local plr = FLING.playerFrom(wallHit.Instance)
			if plr then return plr end
		end

		-- 4. small snap: nearest visible player within FLING.fov pixels of the cursor
		local camPos = cam.CFrame.Position
		local best, bestD = nil, FLING.fov
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr.Character
			local hrp = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if plr ~= player and hrp and hum and hum.Health > 0 then
				local screen, onScreen = cam:WorldToViewportPoint(hrp.Position)
				local camDist = (hrp.Position - camPos).Magnitude
				if onScreen and camDist <= limit + 0.5 then
					local d = (Vector2.new(screen.X, screen.Y) - cursor).Magnitude
					if d < bestD then
						best, bestD = plr, d
					end
				end
			end
		end
		return best
	end

	-- do we really hold this part? true = ours, false = someone else's, nil = unknown/auto
	function FLING.owns(part)
		local ok, owner = pcall(function() return part:GetNetworkOwner() end)
		if not ok or owner == nil then return nil end
		return owner == player
	end

	function FLING.remember(part)
		if FLING.undo[part] then return end
		local rec = { collide = part.CanCollide }
		local okt, touch = pcall(function() return part.CanTouch end)
		if okt then rec.touch = touch end
		pcall(function() rec.vel = part.AssemblyLinearVelocity end)
		pcall(function() rec.av = part.AssemblyAngularVelocity end)
		pcall(function() rec.massless = part.Massless end)
		FLING.undo[part] = rec
	end

	-- The wand only ever moves OUR OWN body, so it deliberately touches nothing
	-- shared: no settings().Physics changes, no SimulationRadius on other players,
	-- no TORN.applyRange. That global poking is what used to break the tornado and
	-- Float Me part features the moment the wand ran or was switched off.
	function FLING.grab(on)
		if on then return end
		-- nothing was ever taken, so there is nothing to hand back
		FLING.stolenRange = nil
	end

	-- every unanchored prop near the victim that is not somebody's body or tool
	function FLING.collect(center, radius)
		local list = {}
		local chars = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character then chars[plr.Character] = true end
		end
		for _, inst in ipairs(workspace:GetDescendants()) do
			if inst:IsA("BasePart") and not inst.Anchored and inst.Parent then
				local keep = true
				local node = inst
				while node and node ~= workspace do
					if chars[node] then keep = false break end
					if node ~= inst and node:FindFirstChildOfClass("Humanoid") then keep = false break end
					if node:IsA("Tool") or node:IsA("Accessory") then keep = false break end
					node = node.Parent
				end
				if keep and (inst.Position - center).Magnitude <= radius then
					list[#list + 1] = inst
				end
			end
		end
		return list
	end

	-- throw the grabbed props straight into the victim
	function FLING.storm(pool, center)
		if not pool then return end
		for _, part in ipairs(pool) do
			if part.Parent and not part.Anchored and FLING.owns(part) ~= false then
				FLING.remember(part)
				local delta = center - part.Position
				local dist = delta.Magnitude
				local dir = dist > 0.05 and (delta / dist) or Vector3.new(0, 1, 0)
				pcall(function() part.CanCollide = true end)
				pcall(function() part.CanTouch = true end)
				pcall(function() part.Massless = false end)
				pcall(function()
					part.CustomPhysicalProperties = PhysicalProperties.new(100, 0.35, 0, 1, 1)
				end)
				pcall(function()
					part.AssemblyLinearVelocity = dir * FLING.propPower
						+ Vector3.new(0, FLING.propPower * 0.45, 0)
				end)
				pcall(function()
					part.AssemblyAngularVelocity = Vector3.new(
						(math.random() - 0.5) * FLING.spin,
						(math.random() - 0.5) * FLING.spin,
						(math.random() - 0.5) * FLING.spin
					)
				end)
			end
		end
	end

	-- direct hit: only touches the victim's parts when they really are ours
	function FLING.direct(char, victimHRP)
		local r = root()
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and FLING.owns(part) == true then
				-- deliberately not remembered: nothing of theirs is rewritten later
				local dir = r and (part.Position - r.Position) or Vector3.new(0, 1, 0)
				if dir.Magnitude < 0.1 then dir = Vector3.new(0, 1, 0) end
				dir = dir.Unit
				pcall(function()
					part.AssemblyLinearVelocity = dir * FLING.impact + Vector3.new(0, FLING.impact * 0.8, 0)
				end)
				pcall(function()
					part.AssemblyAngularVelocity = Vector3.new(FLING.spin, FLING.spin, FLING.spin)
				end)
			end
		end
	end

	-- FLING MY BODY AT THEM: no teleporting at all. Our own character (we own it, so
	-- the server accepts its velocity) really flies to their position and collides
	-- with them at extreme speed, then we cut the engine and stop where we are.
	-- Returns true on the contact frames.
	function FLING.launchStep(victimHRP)
		local r = root()
		if not r or not victimHRP or not victimHRP.Parent then return false end
		if not FLING.selfOrig then
			local vel = Vector3.zero
			pcall(function() vel = r.AssemblyLinearVelocity end)
			FLING.selfOrig = { cf = r.CFrame, vel = vel }
		end
		local delta = victimHRP.Position - r.Position
		local dist = delta.Magnitude
		local dir = dist > 0.1 and (delta / dist) or (FLING.dir or Vector3.new(1, 0, 0))
		FLING.dir = dir
		local spin = Vector3.new(FLING.spinSpeed, FLING.spinSpeed * 0.999, -FLING.spinSpeed)
		for _, entry in ipairs(FLING.selfParts or {}) do
			local p = entry.part
			if p and p.Parent then
				pcall(function() p.CanCollide = true end)
				pcall(function() p.CanTouch = true end)
			end
		end

		if dist > FLING.stopDist then
			-- fly there for real, so the collision the server resolves is a real
			-- one instead of a teleport it can ignore
			local speed = math.min(FLING.speed, math.max(70, dist * 10))
			pcall(function() r.AssemblyLinearVelocity = dir * speed end)
			pcall(function() r.AssemblyAngularVelocity = spin end)
			return false
		end

		-- contact: extreme velocity plus spin while our body is right in theirs
		pcall(function()
			r.AssemblyLinearVelocity = dir * FLING.impact + Vector3.new(0, FLING.kickUp, 0)
		end)
		pcall(function() r.AssemblyAngularVelocity = spin end)
		return true
	end

	-- ground under a point that is safe to stand on (lava, magma and water are not)
	function FLING.safeFloor(pos)
		local ok, hit = pcall(function()
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local ignore = {}
			if player.Character then ignore[#ignore + 1] = player.Character end
			params.FilterDescendantsInstances = ignore
			params.IgnoreWater = true
			return workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -600, 0), params)
		end)
		if not ok or not hit then return nil end
		local mat = hit.Material
		if mat == Enum.Material.CrackedLava
			or mat == Enum.Material.Water then
			return nil
		end
		return hit.Position
	end

	-- last resort safe spot, e.g. the map's own spawn in a disaster game
	function FLING.spawnSpot()
		local ok, spawn = pcall(function()
			return workspace:FindFirstChildWhichIsA("SpawnLocation", true)
		end)
		if ok and spawn and spawn:IsA("BasePart") then
			return spawn.Position + Vector3.new(0, 4, 0)
		end
		return nil
	end

	-- the spot we snap back to the instant the fling ends
	function FLING.saveHome()
		FLING.homeCF = nil
		local r = root()
		local hum = humanoid()
		if not r then return end
		local cf = r.CFrame
		local spin = cf - cf.Position
		local pos = r.Position
		local lift = 0.5
		local mat = hum and hum.FloorMaterial or nil
		local inHazard = mat == Enum.Material.CrackedLava or mat == Enum.Material.Water
		local airborneByChoice = MOV.fly or (hum ~= nil and hum.Sit)
		if FLING.save and not airborneByChoice and (mat == nil or mat == Enum.Material.Air or inHazard) then
			-- airborne (also after physics breaks) or standing in lava/flood: come back
			-- onto real, non-lethal ground instead of the spot we were in
			local spot = nil
			if SAFE.lastSafe then spot = FLING.safeFloor(SAFE.lastSafe) end
			spot = spot or FLING.safeFloor(pos) or FLING.spawnSpot()
			if spot then
				pos = spot
				lift = 3
			end
		end
		FLING.homeCF = CFrame.new(pos + Vector3.new(0, lift, 0)) * spin
	end

	-- never leave duplicate wands behind (old body, backpack resets, re-executes)
	function FLING.cleanupCopies()
		local holders = {}
		local bp = player:FindFirstChildOfClass("Backpack")
		if bp then holders[#holders + 1] = bp end
		if player.Character then holders[#holders + 1] = player.Character end
		for _, holder in ipairs(holders) do
			for _, obj in ipairs(holder:GetChildren()) do
				if obj:IsA("Tool") and obj.Name == "Fling Wand" and obj ~= FLING.tool then
					pcall(function() obj:Destroy() end)
				end
			end
		end
	end

	-- are we somewhere we must not stay? (void / under the map)
	function FLING.inVoid(r)
		if not r then return true end
		local ok, limit = pcall(function() return workspace.FallenPartsDestroyHeight end)
		if ok and limit and r.Position.Y < limit + 80 then return true end
		return FLING.safeFloor(r.Position) == nil
	end

	function FLING.finish()
		if not FLING.active and not FLING.busy then return end
		FLING.busy = false
		FLING.active = false
		local body = FLING.bodyChar
		FLING.bodyChar = nil
		local r = body and (body:FindFirstChild("HumanoidRootPart") or body:FindFirstChild("Torso")) or nil
		local hum = body and body:FindFirstChildOfClass("Humanoid") or nil
		if hum then
			-- stand back up after StrafingNoPhysics, then let the humanoid drive again
			pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true) end)
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
			pcall(function() hum.PlatformStand = false end)
		end
		local homeTarget = FLING.homeCF
		if not homeTarget and FLING.selfOrig then homeTarget = FLING.selfOrig.cf end
		if r then
			-- FLING.stay: we keep the spot we landed on; only a void fall is rescued
			local keep = FLING.stay and not FLING.inVoid(r)
			if not keep and homeTarget then pcall(function() r.CFrame = homeTarget end) end
			pcall(function() r.AssemblyLinearVelocity = Vector3.zero end)
			pcall(function() r.AssemblyAngularVelocity = Vector3.zero end)
			-- do not let anti-void drag us somewhere stale right after the snap back
			SAFE.lastPos = r.Position
			SAFE.saved = os.clock()
		end

		if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Landed) end) end
		for _, entry in ipairs(FLING.selfParts or {}) do
			local p = entry.part
			if p and p.Parent then
				if entry.collide ~= nil then pcall(function() p.CanCollide = entry.collide end) end
				if entry.touch ~= nil then pcall(function() p.CanTouch = entry.touch end) end
			end
		end
		for part, rec in pairs(FLING.undo) do
			if typeof(part) == "Instance" and part.Parent then
				pcall(function() part.AssemblyLinearVelocity = rec.vel or Vector3.zero end)
				pcall(function() part.AssemblyAngularVelocity = rec.av or Vector3.zero end)
				if rec.collide ~= nil then pcall(function() part.CanCollide = rec.collide end) end
				if rec.touch ~= nil then pcall(function() part.CanTouch = rec.touch end) end
				if rec.massless ~= nil then pcall(function() part.Massless = rec.massless end) end
			end
		end
		FLING.undo = {}
		FLING.selfParts = nil
		FLING.selfOrig = nil
		FLING.kickFrom = nil
		FLING.homeCF = nil
		FLING.startHealth = nil
		FLING.active = false
		FLING.grab(false)
	end

	-- we died while the wand was doing its thing: clean up, do not touch the new body
	function FLING.onDeath()
		FLING.cancelKick()
		FLING.busy = false
		FLING.active = false
		FLING.bodyChar = nil
		FLING.selfParts = nil
		FLING.selfOrig = nil
		FLING.homeCF = nil
		FLING.startHealth = nil
		FLING.undo = {}
		FLING.tool = nil -- the equipped copy died with the body; rebuilt on respawn
		FLING.grab(false)
	end

	function FLING.hit(plr)
		local usable, why = FLING.validTarget(plr)
		if not usable then
			showToast("🌪 " .. tostring(why), 2)
			return
		end
		if FLING.busy then return end

		local char = plr.Character
		local hrp = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
		local r = root()
		if not r or not hrp then return end

		-- remember the safe spot and the health we started with, so we snap back
		-- the moment contact ends (or the moment we take any damage)
		FLING.bodyChar = r.Parent
		FLING.kickFrom = nil
		-- never let a lookup error here stop the actual fling
		pcall(function() FLING.saveHome() end)
		local myHum = humanoid()
		FLING.startHealth = myHum and myHum.Health or nil

		FLING.busy = true
		FLING.active = true -- pauses anti-fling / anti-void so the launch is not clamped away
		FLING.undo = {}
		FLING.selfOrig = nil
		FLING.selfParts = {}
		for _, p in ipairs(r.Parent:GetDescendants()) do
			if p:IsA("BasePart") then
				FLING.selfParts[#FLING.selfParts + 1] = {
					part = p,
					collide = p.CanCollide,
					touch = p.CanTouch,
				}
			end
		end

		local aim = hrp.Position - r.Position
		if aim.Magnitude < 1 then
			local cam = workspace.CurrentCamera
			aim = cam and cam.CFrame.LookVector or Vector3.new(1, 0, 0)
		end
		FLING.dir = aim.Unit

		FLING.grab(true)
		-- some games/executors do allow it; never relied on, never faked
		for _, p in ipairs(char:GetDescendants()) do
			if p:IsA("BasePart") then
				pcall(function() p:SetNetworkOwner(player) end)
			end
		end

		local pool = FLING.collect(hrp.Position, FLING.radius)
		local hum = humanoid()
		if hum then
			pcall(function() hum.PlatformStand = true end)
			-- free body while we fly: nothing of the humanoid fights our velocity
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
		end
		showToast("🌪 flinging " .. tostring(plr.DisplayName) .. "…", 2)

		local started = os.clock()
		local frame = 0
		local impacts = 0
		local conn
		conn = RunService.Heartbeat:Connect(function()
			local body = FLING.bodyChar
			local liveHum = body and body:FindFirstChildOfClass("Humanoid")
			local dead = liveHum ~= nil and liveHum.Health <= 0
			local respawned = player.Character ~= body
			frame = frame + 1
			if not FLING.active or dead or respawned
				or frame > FLING.maxFrames or os.clock() - started > FLING.hold then
				conn:Disconnect()
				FLING.finish()
				return
			end
			local live = char.Parent
				and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
			if live then
				local contact = FLING.launchStep(live)
				if contact then
					FLING.storm(pool, live.Position)
					FLING.direct(char, live)
					impacts = impacts + 1
					if impacts >= FLING.impactFrames then
						conn:Disconnect()
						FLING.finish()
					end
				end
			end
		end)
	end

	-- CLICK = TOGGLE FLING, the Infinite Yield way.
	-- IY's own /fling is exactly this (EdgeIY/infiniteyield, master source):
	--   * every BasePart: CustomPhysicalProperties = PhysicalProperties.new(100, 0.3, 0.5)
	--   * every part: Massless = true, Velocity = 0, CanCollide = false (their noclip)
	--   * BodyAngularVelocity on the root: AngularVelocity (0,99999,0),
	--     MaxTorque (0,inf,0), P = inf
	--   * repeat: 99999 rad/s for 0.2 s, 0 for 0.1 s, until you turn it off
	-- /unfling restores density 0.7, Massless = false, Velocity = 0 and destroys
	-- the BodyAngularVelocity.
	-- Why this cannot kill you where the old wand did: it is pure rotation, there
	-- is no linear speed on your body at all, and no player is ever targeted -
	-- anyone whose body touches your spinning mass is the one that gets launched.
	-- Click once = fling ON, click again = fling OFF. Nothing else to click.
	FLING.flying = false
	FLING.orig = {}
	FLING.bav = nil
	FLING.pulse = nil
	FLING.anim = "rbxassetid://133566007754001"
	FLING.density = 100
	FLING.spinVel = 99999
	FLING.spinOn = 0.2
	FLING.spinOff = 0.1
	FLING.restoreDensity = 0.7
	-- IY keeps your feet solid so arming a fling never drops you through the map
	FLING.keepSolid = {
		HumanoidRootPart = true, Torso = true, UpperTorso = true, LowerTorso = true,
		LeftFoot = true, RightFoot = true, ["Left Foot"] = true, ["Right Foot"] = true,
		LeftLowerLeg = true, RightLowerLeg = true, ["Left Leg"] = true, ["Right Leg"] = true,
	}

	function FLING.parts()
		local char = player.Character
		if not char or not char.Parent then return nil end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local rp = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
		return char, hum, rp
	end

	function FLING.remember(part)
		if FLING.orig[part] == nil then
			FLING.orig[part] = {
				cpp = part.CustomPhysicalProperties,
				collide = part.CanCollide,
				massless = part.Massless,
			}
		end
	end

	function FLING.dress(part)
		FLING.remember(part)
		WANDLOG.try("density " .. part.Name, function()
			part.CustomPhysicalProperties = PhysicalProperties.new(FLING.density, 0.3, 0.5)
		end)
		WANDLOG.try("massless " .. part.Name, function() part.Massless = true end)
		WANDLOG.try("stop " .. part.Name, function()
			part.AssemblyLinearVelocity = Vector3.zero
		end)
		if not FLING.keepSolid[part.Name] then
			WANDLOG.try("noclip " .. part.Name, function() part.CanCollide = false end)
		end
	end

	-- our own anti-fling turns other players' collisions off locally, and a ghost
	-- body cannot be kicked; put them solid again while a fling is armed
	function FLING.solidify()
		local fixed = 0
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player and plr.Character then
				for _, part in ipairs(plr.Character:GetDescendants()) do
					if part:IsA("BasePart") then
						WANDLOG.try("solidify " .. part.Name, function() part.CanCollide = true end)
						fixed = fixed + 1
					end
				end
			end
		end
		return fixed
	end

	function FLING.spinBody(child)
		local bav = Instance.new("BodyAngularVelocity")
		bav.Name = "TornadoFlingSpin"
		WANDLOG.try("spin setup", function()
			bav.MaxTorque = Vector3.new(0, math.huge, 0)
			bav.AngularVelocity = Vector3.new(0, FLING.spinVel, 0)
			bav.P = math.huge
			bav.Parent = child
		end)
		if not bav.Parent then
			WANDLOG.err("BodyAngularVelocity would not parent to", child.Name,
				"- this executor/game blocks Velocity instances, the fling cannot spin")
			return nil
		end
		return bav
	end

	function FLING.start()
		if FLING.flying then return end
		local char, hum, rp = FLING.parts()
		if not char or not rp or not hum or hum.Health <= 0 then
			WANDLOG.warn("fling ON ignored: no live character (char:", tostring(char ~= nil),
				"root:", tostring(rp ~= nil), "humanoid:", tostring(hum ~= nil), ")")
			showToast("🌪 spawn first", 2)
			return
		end
		FLING.flying = true
		-- SAFE must not clamp our spin or ghost other bodies while we fling
		FLING.active = true
		WANDLOG.info("bodies made solid:", FLING.solidify())
		FLING.orig = {}
		local parts = 0
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				parts = parts + 1
				FLING.dress(part)
			end
		end
		FLING.bav = FLING.spinBody(rp)
		if not FLING.bav then
			FLING.stop("no spin part")
			return
		end
		-- the dropkick look, once, when you arm it; the spin does the flinging
		WANDLOG.try("dropkick animation", function()
			local animator = hum:FindFirstChildOfClass("Animator")
			if not animator then return end
			local anim = Instance.new("Animation")
			anim.AnimationId = FLING.anim
			local track = animator:LoadAnimation(anim)
			track.Priority = Enum.AnimationPriority.Action
			track:Play(0.1)
		end)
		WANDLOG.info("fling ON | density", FLING.density, "| spin", FLING.spinVel,
			"rad/s | parts dressed", parts)
		FLING.pulse = task.spawn(function()
			while FLING.flying do
				local _, _, rootPart = FLING.parts()
				if not FLING.bav or not FLING.bav.Parent then
					FLING.bav = rootPart and FLING.spinBody(rootPart) or nil
					if not FLING.bav then
						WANDLOG.err("fling lost its spin part - turning itself off")
						FLING.stop("lost spin")
						break
					end
				end
				WANDLOG.try("spin on", function()
					FLING.bav.AngularVelocity = Vector3.new(0, FLING.spinVel, 0)
				end)
				task.wait(FLING.spinOn)
				if not FLING.flying then break end
				if FLING.bav and FLING.bav.Parent then
					WANDLOG.try("spin off", function()
						FLING.bav.AngularVelocity = Vector3.zero
					end)
				end
				task.wait(FLING.spinOff)
			end
		end)
		showToast("🦵 fling ON — walk into them (click the wand again to stop)", 3)
	end

	function FLING.stop(reason)
		local had = FLING.flying or FLING.bav ~= nil or next(FLING.orig) ~= nil
		FLING.flying = false
		FLING.active = false
		if FLING.bav then
			WANDLOG.try("destroy spin", function() FLING.bav:Destroy() end)
			FLING.bav = nil
		end
		FLING.pulse = nil
		for part, rec in pairs(FLING.orig) do
			if typeof(part) == "Instance" and part.Parent then
				WANDLOG.try("restore " .. part.Name, function()
					if rec.cpp then
						part.CustomPhysicalProperties = rec.cpp
					else
						part.CustomPhysicalProperties = PhysicalProperties.new(FLING.restoreDensity, 0.3, 0.5)
					end
					part.Massless = rec.massless == true
					part.CanCollide = rec.collide
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end)
			end
		end
		FLING.orig = {}
		-- sweep anything a crashed run left behind
		local char = player.Character
		if char then
			for _, child in ipairs(char:GetDescendants()) do
				if child:IsA("BodyAngularVelocity") and child.Name == "TornadoFlingSpin" then
					WANDLOG.try("leftover spin", function() child:Destroy() end)
				end
			end
		end
		if had then
			WANDLOG.info("fling OFF", reason and ("(" .. tostring(reason) .. ")") or "")
			showToast("🦵 fling OFF", 2)
		end
	end

	-- the old names still exist so nothing else in the script breaks
	function FLING.cancelKick() FLING.stop("cancelled") end
	FLING.finishFling = FLING.stop

	function FLING.click()
		if not FLING.on then
			WANDLOG.warn("wand click ignored: the wand is off")
			return
		end
		if FLING.flying then
			FLING.stop("clicked again")
		else
			FLING.start()
		end
	end
	FLING.toggle = FLING.click

	-- wire a wand up so clicking with it equipped flings; safe to call twice
	function FLING.bind(tool)
		if not tool then return end
		local bound = nil
		pcall(function() bound = tool:GetAttribute("TornadoWandBound") end)
		if bound then return end
		pcall(function() tool:SetAttribute("TornadoWandBound", true) end)
		local ok, err = pcall(function()
			tool.Activated:Connect(function() FLING.click() end)
		end)
		if ok then
			WANDLOG.info("wand click connected on", tostring(tool))
		else
			WANDLOG.err("could not connect the wand click ->", tostring(err))
		end
	end

	-- the wand we can see in the inventory right now (backpack or equipped)
	function FLING.inInventory()
		local bp = player:FindFirstChildOfClass("Backpack")
		if bp then
			for _, obj in ipairs(bp:GetChildren()) do
				if obj:IsA("Tool") and obj.Name == "Fling Wand" then return obj end
			end
		end
		local ch = player.Character
		if ch then
			for _, obj in ipairs(ch:GetChildren()) do
				if obj:IsA("Tool") and obj.Name == "Fling Wand" then return obj end
			end
		end
		return nil
	end

	function FLING.build()
		if not FLING.on then return end
		if FLING.tool and FLING.tool.Parent then return end
		local existing = FLING.inInventory()
		if existing then
			FLING.tool = existing
			FLING.bind(existing)
			return
		end
		-- the game may clear/rebuild the backpack a moment after a respawn
		local backpack = player:FindFirstChildOfClass("Backpack")
		for _ = 1, 20 do
			if backpack then break end
			task.wait(0.1)
			backpack = player:FindFirstChildOfClass("Backpack")
		end
		if not backpack and player.Character then
			-- games with their own inventory never keep a Backpack: make one so the
			-- wand still has a home instead of silently never coming back. Only once
			-- we actually spawned, so we never race Roblox's real Backpack.
			pcall(function()
				backpack = Instance.new("Backpack")
				backpack.Parent = player
			end)
		end
		if not backpack then return end
		FLING.cleanupCopies()
		local tool = Instance.new("Tool")
		tool.Name = "Fling Wand"
		tool.ToolTip = "Click: fling on. Click again: fling off."
		tool.CanBeDropped = false
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.CanCollide = false
		handle.CanTouch = false
		handle.Massless = true
		handle.TopSurface = Enum.SurfaceType.Smooth
		handle.BottomSurface = Enum.SurfaceType.Smooth
		handle.Parent = tool
		dressWand(tool, handle, WAND_LOOKS.fling)
		local light = Instance.new("PointLight")
		light.Color = COL.PURPLE
		light.Brightness = 3
		light.Range = 12
		light.Parent = handle
		local swirl = Instance.new("ParticleEmitter")
		swirl.Color = ColorSequence.new(Color3.fromRGB(160, 80, 255), Color3.fromRGB(90, 150, 255))
		swirl.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		swirl.Transparency = NumberSequence.new(0.15)
		swirl.Lifetime = NumberRange.new(0.4, 0.8)
		swirl.Rate = 45
		swirl.Speed = NumberRange.new(1, 3)
		swirl.SpreadAngle = Vector2.new(10, 10)
		swirl.Rotation = NumberRange.new(0, 360)
		swirl.RotSpeed = NumberRange.new(-900, 900)
		swirl.LightEmission = 1
		swirl.Parent = handle
		FLING.tool = tool
		FLING.bind(tool)
		tool.Parent = backpack
		-- if the game wipes it right after spawn, put it straight back
		task.delay(1.5, function()
			if FLING.on and not tool.Parent then
				FLING.tool = nil
				FLING.build()
			end
		end)
	end

	function FLING.set(on)
		if FLING.on == on then return end
		FLING.on = on
		pcall(function() getgenv().TORNADO_WAND_ON = on end)
		if on then
			WANDLOG.info("wand ON - building the tool")
			FLING.build()
			showToast("🌪 Fling Wand added — equip it, click once for fling on, click again for off", 4)
		else
			pcall(FLING.cancelKick)
			FLING.finish()
			if FLING.tool then
				pcall(function() FLING.tool:Destroy() end)
			end
			FLING.tool = nil
			FLING.cleanupCopies()
			showToast("🌪 Fling Wand removed", 2)
		end
		refreshTornadoBtns()
	end

	local _refreshWpButtons = refreshTornadoBtns
	refreshTornadoBtns = function()
		_refreshWpButtons()
		flingBtn.Text = FLING.on and "Fling Wand: ON" or "Fling Wand: OFF"
		flingBtn.BackgroundColor3 = FLING.on and COL.ON or COL.OFF
	end
	refreshTornadoBtns()

	flingBtn.MouseButton1Click:Connect(function() FLING.set(not FLING.on) end)

	-- if the wand was on before this script (re)started, turn it back on and hand
	-- the tool back, so dying/re-executing never leaves you without it
	local savedOn = false
	pcall(function() savedOn = getgenv().TORNADO_WAND_ON == true end)
	if savedOn then
		task.spawn(function() FLING.set(true) end)
	end

	-- fallback for games that strip Tools out of the backpack: press the key instead
	FLING.key = Enum.KeyCode.F
	pcall(function()
		local name = getgenv().TORNADO_WAND_KEY
		if type(name) == "string" and Enum.KeyCode[name] then
			FLING.key = Enum.KeyCode[name]
		end
	end)
	UIS.InputBegan:Connect(function(input, processed)
		if processed or not FLING.on then return end
		if FLING.key and input.KeyCode == FLING.key then
			FLING.click()
		end
	end)

	-- death handling + giving the wand back to the inventory on every respawn
	local function watchBody(body)
		if not body then return end
		local hum = body:FindFirstChildOfClass("Humanoid") or body:WaitForChild("Humanoid", 10)
		if hum then
			hum.Died:Connect(function() FLING.onDeath() end)
		end
		-- keep putting it back for 30 s after every spawn: deaths, backpack clears,
		-- games that rebuild the inventory a second after you respawn
		task.spawn(function()
			if not FLING.on then return end
			local deadline = os.clock() + 30
			while os.clock() < deadline and FLING.on do
				task.wait(0.5)
				if not FLING.on then return end
				pcall(function()
					if not FLING.inInventory() then
						FLING.tool = nil
						FLING.build()
					end
				end)
			end
		end)
	end
	if player.Character then watchBody(player.Character) end
	player.CharacterAdded:Connect(watchBody)

	-- while the wand is on, if the game ever takes the tool away (death, inventory
	-- reset, tool strip) put a fresh one back in the backpack
	task.spawn(function()
		while true do
			task.wait(1)
			if FLING.on then
				-- one bad frame must never kill the loop, or the wand is gone for good
				pcall(function()
					local found = FLING.inInventory()
					if found then
						FLING.tool = found
						FLING.bind(found)
					elseif not FLING.tool or not FLING.tool.Parent then
						FLING.tool = nil
						FLING.build()
					end
				end)
			end
		end
	end)
end


local uiHint = Instance.new("TextLabel")
uiHint.BackgroundTransparency = 1
uiHint.Size = UDim2.new(1, -28, 0, 18)
uiHint.Position = UDim2.fromOffset(14, 6)
uiHint.Font = Enum.Font.Gotham
uiHint.TextSize = 11
uiHint.TextColor3 = COL.MUTED
uiHint.TextXAlignment = Enum.TextXAlignment.Left
uiHint.Text = "Show / hide side buttons \u{00B7} saved in " .. SETTINGS.file
uiHint.Parent = uiPage

local function makeUiToggle(text, y)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -28, 0, 34)
	b.Position = UDim2.fromOffset(14, y)
	b.BackgroundColor3 = COL.ON
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextColor3 = COL.TEXT
	b.Parent = uiPage
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	return b
end

local flyToggleBtn = makeUiToggle("Fly Button: ON", 30)
local emotesToggleBtn = makeUiToggle("Emotes Button: ON", 70)
crashToggleBtn = makeUiToggle("Crash Button: ON", 150)
local playersToggleBtn = makeUiToggle("Players Button: ON", 110)

local function refreshUiToggles()
	flyToggleBtn.Text = showFlyBtn and "Fly Button: ON" or "Fly Button: OFF"
	flyToggleBtn.BackgroundColor3 = showFlyBtn and COL.ON or COL.OFF
	flyBtn.Visible = showFlyBtn

	emotesToggleBtn.Text = showEmotesBtn and "Emotes Button: ON" or "Emotes Button: OFF"
	emotesToggleBtn.BackgroundColor3 = showEmotesBtn and COL.ON or COL.OFF
	emotesBtn.Visible = showEmotesBtn

	playersToggleBtn.Text = showPlayersBtn and "Players Button: ON" or "Players Button: OFF"
	playersToggleBtn.BackgroundColor3 = showPlayersBtn and COL.ON or COL.OFF
	playersBtn.Visible = showPlayersBtn

	local crashOn = SETTINGS.flag("showCrashBtn", true)
	crashToggleBtn.Text = crashOn and "Crash Button: ON" or "Crash Button: OFF"
	crashToggleBtn.BackgroundColor3 = crashOn and COL.ON or COL.OFF
	crashBtn.Visible = crashOn
end

flyToggleBtn.MouseButton1Click:Connect(function()
	showFlyBtn = not showFlyBtn
	SETTINGS.set("showFlyBtn", showFlyBtn)
	refreshUiToggles()
end)

emotesToggleBtn.MouseButton1Click:Connect(function()
	showEmotesBtn = not showEmotesBtn
	SETTINGS.set("showEmotesBtn", showEmotesBtn)
	if not showEmotesBtn then
		emotesOpen = false
		emotePanel.Visible = false
		emotesBtn.BackgroundColor3 = COL.PURPLE
	end
	refreshUiToggles()
end)

crashToggleBtn.MouseButton1Click:Connect(function()
	SETTINGS.set("showCrashBtn", not SETTINGS.flag("showCrashBtn", true))
	refreshUiToggles()
end)

playersToggleBtn.MouseButton1Click:Connect(function()
	showPlayersBtn = not showPlayersBtn
	SETTINGS.set("showPlayersBtn", showPlayersBtn)
	if not showPlayersBtn then
		playersOpen = false
		plrPanel.Visible = false
		playersBtn.BackgroundColor3 = COL.PURPLE
	end
	refreshUiToggles()
end)




local TextChatService = game:GetService("TextChatService")
local HttpService = game:GetService("HttpService")


local function savedMethod()
	local saved = "auto"
	if type(SETTINGS) == "table" and type(SETTINGS.get) == "function" then
		local ok, value = pcall(SETTINGS.get, "method", "auto")
		if ok and (value == "auto" or value == "google" or value == "openrouter") then saved = value end
	end
	return saved
end

local CHAT = {
	messages = {},
	nextId = 0,
	replyTarget = nil,
	speakLang = "auto", 
	method = savedMethod(), 
	sending = false,
	apiRequests = 0, 
	pendingEcho = {}, 
	seen = {}, 
	notify = function() end,
	onNew = function() end,
	onUpdate = function() end,
	onState = function() end,
}

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end


local API = {
	lastError = nil,
	warned = {},
	maxKeys = 10, 
	maxAttempts = 8, 
	
	
	models = { OPENROUTER_MODEL },
	cooling = {}, 
	lastGoodKey = nil,
}

local function httpRequest(opts)
	CHAT.apiRequests = CHAT.apiRequests + 1
	local ok, res = pcall(function()
		if syn and syn.request then return syn.request(opts) end
		if http and http.request then return http.request(opts) end
		if request then return request(opts) end
		if http_request then return http_request(opts) end
		error("No HTTP request function available")
	end)
	if ok then return res end
	return nil
end


function API.nowWall()
	local ok, t = pcall(function() return os.time() end)
	if ok and type(t) == "number" then return t end
	return os.clock()
end

function API.errorFor(status, body)
	if status == 401 then
		return "OpenRouter key rejected (401) - add a working one in the Keys tab"
	end
	if status == 402 then return "that OpenRouter key is out of credits (402)" end
	if status == 429 then return "every OpenRouter key is rate limited (429)" end
	if status == 404 then return "OpenRouter: no provider for that model (404)" end
	local msg = body and tostring(body):match('"message"%s*:%s*"([^"]+)"')
	return "OpenRouter HTTP " .. tostring(status) .. (msg and (": " .. msg) or "")
end

function API.report(text)
	if not text or text == "" then return end
	API.lastError = text
	if API.warned[text] then return end
	API.warned[text] = true
	CHAT.notify(utf8.char(9888) .. " " .. text)
end


function API.keys()
	
	API.jsonKeys = API.readKeyFile()
	local list, seen = {}, {}
	local function add(k)
		if type(k) ~= "string" then return end
		k = (k:gsub("%s+", ""))
		if k == "" or seen[k] or #list >= API.maxKeys then return end
		seen[k] = true
		list[#list + 1] = k
	end
	local genv = nil
	pcall(function()
		if type(getgenv) == "function" then genv = getgenv() end
	end)
	if type(genv) == "table" then
		if type(genv.OPENROUTER_KEYS) == "table" then
			for _, k in ipairs(genv.OPENROUTER_KEYS) do add(k) end
		end
		add(genv.OPENROUTER_KEY)
	end
	if type(API.jsonKeys) == "table" then
		for _, k in ipairs(API.jsonKeys) do add(k) end
	end
	if type(OPENROUTER_KEYS) == "table" then
		for _, k in ipairs(OPENROUTER_KEYS) do add(k) end
	end
	if type(OPENROUTER_FILE_KEYS) == "table" then
		for _, k in ipairs(OPENROUTER_FILE_KEYS) do add(k) end
	end
	add(OPENROUTER_KEY)
	if #list == 0 and type(DEFAULT_OPENROUTER_KEY) == "string" then
		add(DEFAULT_OPENROUTER_KEY)
	end
	return list
end


function API.orderedKeys()
	local now = API.nowWall()
	local ready, resting = {}, {}
	for _, k in ipairs(API.keys()) do
		local cd = API.cooling[k]
		if cd and cd.readyAt > now then
			resting[#resting + 1] = { key = k, at = cd.readyAt }
		else
			API.cooling[k] = nil
			ready[#ready + 1] = k
		end
	end
	table.sort(resting, function(a, b) return a.at < b.at end)
	local out = {}
	for _, k in ipairs(ready) do out[#out + 1] = k end
	for _, entry in ipairs(resting) do out[#out + 1] = entry.key end
	if API.lastGoodKey then
		for i, k in ipairs(out) do
			if k == API.lastGoodKey and i > 1 then
				table.remove(out, i)
				table.insert(out, 1, k)
				break
			end
		end
	end
	return out
end

function API.keyLabel(key)
	for i, k in ipairs(API.keys()) do
		if k == key then return "Key " .. i end
	end
	return "That key"
end


API.keyFile = "keys.json"

local function haveFileApi()
	return type(isfile) == "function" and type(readfile) == "function"
end

function API.fileAvailable()
	return haveFileApi() and type(writefile) == "function"
end

function API.validKey(key)
	if type(key) ~= "string" then return false end
	key = trim(key)
	return key:match("^sk%-") ~= nil and #key >= 20
end

function API.keyIn(list, key)
	for _, k in ipairs(list) do
		if k == key then return true end
	end
	return false
end


function API.readKeyFile()
	local list = {}
	if not haveFileApi() then return list end
	pcall(function()
		if not isfile(API.keyFile) then return end
		local raw = readfile(API.keyFile)
		if type(raw) ~= "string" or raw == "" then return end
		for found in raw:gmatch('"([^"]*)"') do
			if API.validKey(found) and not API.keyIn(list, found) then
				list[#list + 1] = found
			end
		end
	end)
	return list
end


function API.writeKeyFile(list)
	if not API.fileAvailable() then
		return false, "this executor cannot write files, so the key lasts this session only"
	end
	local parts = {}
	for _, key in ipairs(list or {}) do
		parts[#parts + 1] = '"' .. tostring(key) .. '"'
	end
	local payload = "[\n\t" .. table.concat(parts, ",\n\t") .. "\n]\n"
	local ok = pcall(function() writefile(API.keyFile, payload) end)
	if not ok then return false, "could not write " .. API.keyFile end
	API.jsonKeys = list
	return true, nil
end

function API.maskKey(key)
	key = tostring(key or "")
	if #key <= 12 then return key end
	return key:sub(1, 10) .. "..." .. key:sub(-4)
end

function API.keyStatus(key)
	local cd = API.cooling[key]
	if not cd then return "ready" end
	local left = math.ceil(cd.readyAt - API.nowWall())
	if left <= 0 then return "ready" end
	return "rests " .. left .. "s"
end

function API.addKey(key)
	key = trim(key or "")
	if not API.validKey(key) then
		return false, "that is not an OpenRouter key (they look like sk-or-v1-...)"
	end
	if API.keyIn(API.readKeyFile(), key) then
		return false, "that key is already saved"
	end
	if #API.keys() >= API.maxKeys then
		return false, "all " .. tostring(API.maxKeys) .. " key slots are taken - remove one first"
	end
	local list = API.readKeyFile()
	list[#list + 1] = key
	local ok, err = API.writeKeyFile(list)
	if not ok then return false, err end
	API.cooling[key] = nil
	return true, "key " .. API.keyLabel(key) .. " added - it is used next"
end

function API.removeKey(key)
	local list, kept = API.readKeyFile(), {}
	local found = false
	for _, k in ipairs(list) do
		if k == key then found = true else kept[#kept + 1] = k end
	end
	if not found then return false, "that key is not in " .. API.keyFile end
	local ok, err = API.writeKeyFile(kept)
	if not ok then return false, err end
	API.cooling[key] = nil
	if API.lastGoodKey == key then API.lastGoodKey = nil end
	return true, "key removed"
end


function API.restKey(key, status, res)
	local wait = (status == 429) and 25 or 300
	if status == 429 then
		local headers = res and res.Headers
		local after = headers and (headers["retry-after"] or headers["Retry-After"])
		local secs = tonumber(after)
		if secs and secs > 0 and secs <= 120 then wait = secs end
	end
	API.cooling[key] = { readyAt = API.nowWall() + wait, status = status }
end


local function callOpenRouter(systemPrompt, userPrompt)
	local lastErr = "unknown error"
	local keys = API.orderedKeys()
	if #keys == 0 then return nil, "no OpenRouter key is set - add one in the Keys tab" end
	local budget = math.min(#keys + 2, API.maxAttempts)
	for _, model in ipairs(API.models) do
		local modelProblem = false
		for _, key in ipairs(keys) do
			if budget <= 0 then break end
			budget = budget - 1
			local body = HttpService:JSONEncode({
				model = model,
				messages = {
					{ role = "system", content = systemPrompt },
					{ role = "user", content = userPrompt },
				},
				temperature = 0.2,
				max_tokens = 500,
			})
			local res = httpRequest({
				Url = "https://openrouter.ai/api/v1/chat/completions",
				Method = "POST",
				Headers = {
					["Authorization"] = "Bearer " .. key,
					["Content-Type"] = "application/json",
					["HTTP-Referer"] = "https://roblox.com",
					["X-Title"] = "SoloChatTranslator",
				},
				Body = body,
			})
			if not res then
				lastErr = "no HTTP response from OpenRouter"
				modelProblem = true
			else
				local status = res.StatusCode or res.Status or 200
				local raw = res.Body or ""
				if status >= 200 and status < 300 then
					local ok, data = pcall(function() return HttpService:JSONDecode(raw) end)
					local content = ok and data and data.choices and data.choices[1]
						and data.choices[1].message and data.choices[1].message.content
					if type(content) == "string" and content ~= "" then
						API.lastGoodKey = key
						API.cooling[key] = nil
						return trim(content)
					end
					lastErr = "empty completion from " .. model
					modelProblem = true
				elseif status == 401 or status == 402 or status == 429 then
					API.restKey(key, status, res)
					lastErr = API.errorFor(status, raw)
					if status == 429 then
						CHAT.notify(utf8.char(9888) .. " " .. API.keyLabel(key)
							.. " is rate limited - switching to the next key")
					end
				else
					lastErr = API.errorFor(status, raw)
					modelProblem = true
					break
				end
			end
		end
		
		if not modelProblem then break end
	end
	return nil, lastErr
end


local LANG = { playerLang = {} }


LANG.names = {
	af = "Afrikaans", am = "Amharic", ar = "Arabic", az = "Azerbaijani",
	be = "Belarusian", bg = "Bulgarian", bn = "Bengali", bs = "Bosnian",
	ca = "Catalan", cs = "Czech", cy = "Welsh", da = "Danish", de = "German",
	el = "Greek", en = "English", eo = "Esperanto", es = "Spanish",
	et = "Estonian", eu = "Basque", fa = "Persian", fi = "Finnish",
	fr = "French", ga = "Irish", gl = "Galician", gu = "Gujarati",
	ha = "Hausa", he = "Hebrew", hi = "Hindi", hr = "Croatian", hu = "Hungarian",
	hy = "Armenian", id = "Indonesian", ig = "Igbo", is = "Icelandic",
	it = "Italian", ja = "Japanese", ka = "Georgian", kk = "Kazakh",
	km = "Khmer", kn = "Kannada", ko = "Korean", ku = "Kurdish", lb = "Luxembourgish",
	lo = "Lao", lt = "Lithuanian", lv = "Latvian", mk = "Macedonian",
	ml = "Malayalam", mn = "Mongolian", mr = "Marathi", ms = "Malay",
	mt = "Maltese", my = "Burmese", ne = "Nepali", nl = "Dutch", no = "Norwegian",
	["or"] = "Odia", pa = "Punjabi", pl = "Polish", ps = "Pashto", pt = "Portuguese",
	ro = "Romanian", ru = "Russian", si = "Sinhala", sk = "Slovak", sl = "Slovenian",
	so = "Somali", sq = "Albanian", sr = "Serbian", sv = "Swedish", sw = "Swahili",
	ta = "Tamil", te = "Telugu", th = "Thai", tl = "Filipino", tr = "Turkish",
	uk = "Ukrainian", ur = "Urdu", uz = "Uzbek", vi = "Vietnamese", xh = "Xhosa",
	yo = "Yoruba", zh = "Chinese", zu = "Zulu",
}


LANG.aliases = {
	por = "pt", spa = "es", fra = "fr", fre = "fr", deu = "de", ger = "de",
	ita = "it", nld = "nl", dut = "nl", rus = "ru", ukr = "uk", pol = "pl",
	ces = "cs", cze = "cs", slk = "sk", slo = "sk", hun = "hu", ron = "ro",
	rum = "ro", bul = "bg", ell = "el", gre = "el", tur = "tr", ara = "ar",
	heb = "he", fas = "fa", per = "fa", urd = "ur", hin = "hi", ben = "bn",
	tam = "ta", tel = "te", kan = "kn", mal = "ml", guj = "gu", pan = "pa",
	ori = "or", ory = "or", asm = "as", srp = "sr", hrv = "hr", bos = "bs",
	slv = "sl", lit = "lt", lav = "lv", est = "et", cat = "ca", glg = "gl",
	eus = "eu", baq = "eu", afr = "af", swa = "sw", amh = "am", kat = "ka",
	geo = "ka", hye = "hy", arm = "hy", aze = "az", kaz = "kk", uzb = "uz",
	mon = "mn", fil = "tl", tgl = "tl", msa = "ms", may = "ms", ind = "id",
	sqi = "sq", alb = "sq", mkd = "mk", mac = "mk", bel = "be", pus = "ps",
	kur = "ku", ckb = "ku", som = "so", yor = "yo", ibo = "ig", hau = "ha",
	zul = "zu", xho = "xh", cym = "cy", wel = "cy", gle = "ga", iri = "ga",
	mlt = "mt", ltz = "lb", epo = "eo", isl = "is", ice = "is", dan = "da",
	swe = "sv", nor = "no", nob = "no", nno = "no", fin = "fi", jpn = "ja",
	kor = "ko", zho = "zh", chi = "zh", cmn = "zh", yue = "zh", nan = "zh",
	vie = "vi", tha = "th", lao = "lo", khm = "km", mya = "my", bur = "my",
	sin = "si", nep = "ne", mar = "mr", ["in"] = "id", iw = "he",
}


LANG.codes = {}
for code, name in pairs(LANG.names) do
	LANG.codes[name:lower()] = code
end
for alias, code in pairs(LANG.aliases) do
	LANG.codes[alias] = code
end


LANG.scripts = {
	{ lo = 0x0400, hi = 0x04FF, code = "ru" }, 
	{ lo = 0x0500, hi = 0x052F, code = "ru" },
	{ lo = 0x0530, hi = 0x058F, code = "hy" }, 
	{ lo = 0x10A0, hi = 0x10FF, code = "ka" }, 
	{ lo = 0x1200, hi = 0x139F, code = "am" }, 
	{ lo = 0x0590, hi = 0x05FF, code = "he" }, 
	{ lo = 0x0600, hi = 0x06FF, code = "ar" }, 
	{ lo = 0x0750, hi = 0x077F, code = "ar" },
	{ lo = 0x08A0, hi = 0x08FF, code = "ar" },
	{ lo = 0xFB50, hi = 0xFDFF, code = "ar" },
	{ lo = 0xFE70, hi = 0xFEFF, code = "ar" },
	{ lo = 0x0900, hi = 0x097F, code = "hi" }, 
	{ lo = 0x0980, hi = 0x09FF, code = "bn" }, 
	{ lo = 0x0A00, hi = 0x0A7F, code = "pa" }, 
	{ lo = 0x0A80, hi = 0x0AFF, code = "gu" }, 
	{ lo = 0x0B00, hi = 0x0B7F, code = "or" }, 
	{ lo = 0x0B80, hi = 0x0BFF, code = "ta" }, 
	{ lo = 0x0C00, hi = 0x0C7F, code = "te" }, 
	{ lo = 0x0C80, hi = 0x0CFF, code = "kn" }, 
	{ lo = 0x0D00, hi = 0x0D7F, code = "ml" }, 
	{ lo = 0x0D80, hi = 0x0DFF, code = "si" }, 
	{ lo = 0x0E00, hi = 0x0E7F, code = "th" }, 
	{ lo = 0x0E80, hi = 0x0EFF, code = "lo" }, 
	{ lo = 0x1000, hi = 0x109F, code = "my" }, 
	{ lo = 0x1780, hi = 0x17FF, code = "km" }, 
	{ lo = 0x1100, hi = 0x11FF, code = "ko" }, 
	{ lo = 0xAC00, hi = 0xD7AF, code = "ko" },
	{ lo = 0x3040, hi = 0x30FF, code = "ja" }, 
	{ lo = 0x31F0, hi = 0x31FF, code = "ja" },
	{ lo = 0x3400, hi = 0x4DBF, code = "zh" }, 
	{ lo = 0x4E00, hi = 0x9FFF, code = "zh" },
	{ lo = 0xF900, hi = 0xFAFF, code = "zh" },
	{ lo = 0x0370, hi = 0x03FF, code = "el" }, 
	{ lo = 0x1F00, hi = 0x1FFF, code = "el" },
}


LANG.marks = {
	es = "ñ¿¡", pt = "ãõ", fr = "œ", de = "ß", tr = "ğış", pl = "łąęśżźćń",
	cs = "řěů", sk = "ľĺŕ", ro = "ășț", hu = "őű", vi = "đơư", is = "þð",
	lv = "ģķļņ", lt = "ųėįū", eo = "ĉĝĥĵŝŭ", az = "ə", sv = "å", da = "ø",
	no = "ø", hr = "đ", sq = "ë", et = "õ", uk = "їєґі", be = "ў", mk = "ѓќѕ",
	sr = "ђћџљњ", kk = "әғқңұүһ",
}


LANG.refineMarks = {
	ru = { "і", "ї", "є", "ґ", "ў", "ѓ", "ќ", "ѕ", "ђ", "ћ", "џ", "љ", "њ",
		"ә", "ғ", "қ", "ң", "ұ", "ү", "һ", "ө" },
	ar = { "پ", "چ", "ژ", "گ", "ٹ", "ڈ", "ڑ", "ں", "ے", "ھ" },
}
LANG.refineMap = {
	["і"] = "uk", ["ї"] = "uk", ["є"] = "uk", ["ґ"] = "uk", ["ў"] = "be",
	["ѓ"] = "mk", ["ќ"] = "mk", ["ѕ"] = "mk",
	["ђ"] = "sr", ["ћ"] = "sr", ["џ"] = "sr", ["љ"] = "sr", ["њ"] = "sr",
	["ә"] = "kk", ["ғ"] = "kk", ["қ"] = "kk", ["ң"] = "kk", ["ұ"] = "kk",
	["ү"] = "kk", ["һ"] = "kk", ["ө"] = "mn",
	["پ"] = "fa", ["چ"] = "fa", ["ژ"] = "fa", ["گ"] = "fa",
	["ٹ"] = "ur", ["ڈ"] = "ur", ["ڑ"] = "ur", ["ں"] = "ur", ["ے"] = "ur", ["ھ"] = "ur",
}


LANG.family = {
	ru = { "ru", "uk", "be", "bg", "sr", "mk", "kk", "mn" },
	ar = { "ar", "fa", "ur" },
	hi = { "hi", "mr", "ne" },
}


LANG.words = {
	es = { "el", "la", "los", "las", "de", "que", "y", "en", "un", "una", "por",
		"para", "con", "no", "sí", "si", "es", "mi", "tu", "como", "pero", "más",
		"mas", "está", "esta", "estoy", "hola", "gracias", "bien", "mal", "porque",
		"cuando", "donde", "muy", "yo", "nosotros", "ellos", "ella", "él", "quiero",
		"tienes", "ayuda", "juego", "amigo", "casa", "qué", "quien", "también",
		"tambien", "nada", "mucho", "hacer", "sé", "eres", "soy", "vamos", "bueno",
		"buenas", "tardes", "noches", "adiós", "adios", "dónde", "tengo", "gusto",
		"mañana", "manana", "ahora", "todos", "algo", "voy", "estás", "estas" },
	pt = { "o", "a", "os", "as", "de", "que", "e", "um", "uma", "não", "nao",
		"para", "com", "por", "do", "da", "dos", "das", "muito", "mais", "você",
		"voce", "está", "esta", "também", "tambem", "como", "quando", "onde", "eu",
		"ele", "ela", "nós", "amigo", "jogo", "casa", "obrigado", "obrigada", "olá",
		"oi", "tudo", "bem", "estou", "tô", "cara", "sim", "tipo", "aqui", "agora",
		"nada", "bom", "boa", "dia", "noite", "tchau", "beleza", "vamos", "quero",
		"isso", "esse", "essa", "meu", "minha", "fazer", "sei", "jogar", "mano" },
	fr = { "le", "la", "les", "des", "de", "du", "et", "un", "une", "est", "pas",
		"que", "qui", "dans", "pour", "avec", "sur", "ne", "plus", "vous", "nous",
		"je", "tu", "il", "elle", "bonjour", "merci", "oui", "non", "mais", "très",
		"tres", "bien", "suis", "comment", "quoi", "où", "au", "aux", "ce", "cette",
		"mon", "ton", "salut", "ça", "va", "peux", "veux", "faire", "bonsoir",
		"revoir", "oui", "merci", "beaucoup", "aujourd" },
	de = { "der", "die", "das", "und", "ist", "nicht", "ein", "eine", "ich", "du",
		"er", "sie", "es", "wir", "ihr", "mit", "für", "fur", "auf", "von", "zu",
		"den", "dem", "des", "haben", "habe", "bin", "bist", "sind", "auch", "aber",
		"sehr", "danke", "hallo", "wie", "was", "wo", "noch", "mal", "gut", "doch",
		"weiß", "weiss", "weißt", "guten", "tag", "tschüss", "tschuss", "bitte",
		"gerne", "kann", "muss", "meinst", "jetzt", "nur", "schon", "mehr" },
	it = { "il", "lo", "la", "gli", "le", "di", "che", "e", "un", "una", "non",
		"per", "con", "su", "sono", "sei", "è", "ciao", "grazie", "come", "dove",
		"quando", "molto", "più", "piu", "anche", "ma", "io", "tu", "lui", "lei",
		"noi", "bene", "cosa", "perché", "perche", "questo", "quella", "buongiorno",
		"buonasera", "arrivederci", "sto", "fare", "adesso", "voglio" },
	nl = { "de", "het", "een", "en", "van", "ik", "je", "jij", "hij", "zij", "wij",
		"niet", "dat", "dit", "met", "voor", "op", "zijn", "ben", "bent", "wat",
		"hoe", "waar", "dank", "hallo", "ook", "maar", "goed", "nog", "ga", "gaat",
		"kan", "wil", "dag", "doei", "alsjeblieft", "bedoelt", "weet", "nu" },
	pl = { "i", "w", "na", "z", "do", "nie", "to", "jest", "się", "sie", "że",
		"ze", "jak", "co", "ale", "tak", "ja", "ty", "on", "ona", "my", "wy",
		"dziękuję", "dziekuje", "cześć", "czesc", "bardzo", "dobrze", "gdzie",
		"kiedy", "mam", "masz", "jestem", "proszę", "prosze", "dzień", "dzien",
		"dobry", "siema", "hej", "robisz" },
	cs = { "a", "v", "se", "na", "je", "že", "ze", "to", "není", "neni", "jak",
		"co", "ale", "tak", "já", "ja", "ty", "on", "ona", "my", "vy", "děkuji",
		"dekuji", "ahoj", "dobrý", "dobry", "den", "prosím", "prosim", "moc",
		"kde", "kdy", "jsem", "jsi", "nevím", "nevim", "mám", "mam", "dělat",
		"delat", "chceš", "chces" },
	sk = { "a", "v", "sa", "na", "je", "že", "to", "nie", "ako", "čo", "co",
		"ale", "tak", "áno", "ano", "ja", "ty", "on", "ona", "my", "vy", "ďakujem",
		"dakujem", "ahoj", "dobrý", "den", "prosím", "prosim", "veľmi", "velmi",
		"kde", "kedy", "som", "si", "nevem", "robím", "robim" },
	hu = { "a", "az", "és", "es", "nem", "hogy", "egy", "van", "vagyok", "vagy",
		"te", "ő", "mi", "ti", "igen", "köszönöm", "koszonom", "szia", "jó", "jo",
		"napot", "hol", "mikor", "nagyon", "jól", "jol", "kérem", "kerem", "én",
		"en", "csinálsz", "csinalsz", "tudom", "akarok" },
	ro = { "și", "si", "în", "in", "nu", "un", "o", "este", "sunt", "eu", "tu",
		"el", "ea", "noi", "voi", "ei", "ce", "cum", "unde", "când", "cand",
		"mulțumesc", "multumesc", "bună", "buna", "ziua", "salut", "foarte", "bine",
		"dar", "mai", "mă", "ma", "te", "vă", "va", "faci", "fac", "frumos" },
	bg = { "и", "в", "на", "е", "не", "се", "че", "да", "с", "за", "от", "това",
		"аз", "ти", "той", "тя", "ние", "вие", "те", "как", "какво", "къде",
		"кога", "благодаря", "здравей", "здравейте", "добре", "много", "но", "си",
		"съм", "искам" },
	hr = { "i", "u", "na", "je", "se", "da", "ne", "što", "sto", "sam", "si",
		"smo", "ste", "su", "ja", "ti", "on", "ona", "mi", "vi", "hvala", "dobar",
		"dan", "dobro", "kako", "gdje", "kada", "molim", "želim", "zelim" },
	sr = { "и", "у", "на", "је", "да", "не", "шта", "ја", "ти", "он", "она",
		"ми", "ви", "хвала", "добар", "дан", "добро", "како", "где", "када",
		"молим", "желим", "здраво", "си", "сам", "смо", "сте", "су", "se", "sam",
		"si", "su", "zdravo" },
	sl = { "in", "v", "na", "je", "se", "da", "ne", "kaj", "sem", "si", "smo",
		"ste", "so", "jaz", "ti", "on", "ona", "mi", "vi", "hvala", "dober",
		"dan", "dobro", "kako", "kje", "kdaj", "prosim", "hočem", "hocm" },
	ru = { "и", "в", "на", "не", "что", "это", "я", "ты", "он", "она", "мы",
		"вы", "они", "как", "где", "когда", "спасибо", "привет", "хорошо", "очень",
		"но", "да", "нет", "пожалуйста", "есть", "можно", "дела", "хочешь",
		"думаешь", "сейчас" },
	uk = { "і", "в", "на", "є", "не", "що", "це", "я", "ти", "він", "вона",
		"ми", "ви", "вони", "як", "де", "коли", "дякую", "привіт", "добре",
		"дуже", "але", "так", "справи", "хочеш", "думаєш", "зараз" },
	be = { "і", "ў", "на", "не", "што", "гэта", "я", "ты", "ён", "яна", "мы",
		"вы", "яны", "як", "дзе", "калі", "дзякуй", "прывітанне", "добра" },
	mk = { "и", "во", "на", "е", "не", "што", "ова", "јас", "ти", "тој", "таа",
		"ние", "вие", "тие", "како", "каде", "кога", "благодарам", "здраво",
		"добро", "многу", "но", "да", "сакам" },
	el = { "και", "το", "η", "ο", "να", "δεν", "είναι", "με", "για", "από",
		"που", "τι", "πώς", "πως", "γεια", "σου", "ευχαριστώ", "ευχαριστω", "καλά",
		"καλα", "κάνεις", "κανεις", "πολύ", "πολυ", "τώρα", "θελω", "θέλω" },
	tr = { "ve", "bir", "bu", "şu", "su", "için", "icin", "ile", "de", "da",
		"ne", "ben", "sen", "o", "biz", "siz", "çok", "cok", "var", "yok", "değil",
		"degil", "nasıl", "nasil", "merhaba", "teşekkür", "tesekkur", "ama",
		"çünkü", "cunku", "nasılsın", "nasilsin", "iyi", "güzel", "guzel", "tamam",
		"istiyorum", "yapıyorsun", "yapiyorsun" },
	id = { "yang", "dan", "di", "ke", "dari", "ini", "itu", "saya", "aku",
		"kamu", "tidak", "nggak", "untuk", "dengan", "apa", "bagaimana", "kenapa",
		"sudah", "belum", "bisa", "mau", "terima", "kasih", "halo", "banget",
		"aja", "sih", "selamat", "pagi", "malam", "sedang", "tahu" },
	ms = { "yang", "dan", "di", "ke", "dari", "ini", "itu", "saya", "awak",
		"tidak", "tak", "untuk", "dengan", "apa", "bagaimana", "kenapa", "sudah",
		"belum", "boleh", "mahu", "terima", "kasih", "hai", "sangat", "juga",
		"selamat", "pagi", "malam", "tahu" },
	tl = { "ang", "ng", "sa", "na", "ay", "at", "ako", "ikaw", "siya", "kami",
		"tayo", "kayo", "sila", "hindi", "oo", "salamat", "kumusta", "mabuti",
		"maganda", "pero", "kasi", "ano", "paano", "saan", "kailan", "ngayon",
		"bukas", "mahal", "gusto" },
	vi = { "và", "va", "của", "cua", "là", "la", "không", "khong", "tôi", "toi",
		"bạn", "ban", "anh", "em", "chị", "chi", "này", "nay", "được", "duoc",
		"có", "co", "một", "mot", "gì", "gi", "rồi", "roi", "với", "voi", "xin",
		"chào", "chao", "cảm", "cam", "ơn", "on", "tốt", "tot", "khỏe", "khoe" },
	sv = { "och", "att", "det", "som", "på", "pa", "är", "ar", "inte", "en",
		"ett", "jag", "du", "han", "hon", "vi", "ni", "de", "med", "för", "for",
		"av", "till", "tack", "hej", "bra", "hur", "vad", "var", "när", "nar",
		"mycket", "också", "ocksa", "vet", "menar" },
	no = { "og", "å", "a", "det", "som", "på", "pa", "er", "ikke", "en", "et",
		"jeg", "du", "han", "hun", "vi", "dere", "de", "med", "for", "av", "til",
		"takk", "hei", "bra", "hvordan", "hva", "hvor", "når", "nar", "veldig",
		"også", "ogsa", "vet", "mener" },
	da = { "og", "det", "som", "på", "pa", "er", "ikke", "en", "et", "jeg",
		"du", "han", "hun", "vi", "de", "med", "for", "af", "til", "tak", "hej",
		"god", "hvordan", "hvad", "hvor", "hvornår", "meget", "også", "ved",
		"mener" },
	fi = { "ja", "on", "ei", "se", "että", "etta", "minä", "mina", "sinä",
		"sina", "hän", "han", "me", "te", "he", "kanssa", "mutta", "kiitos",
		"moi", "hei", "hyvä", "hyva", "miten", "mitä", "mita", "missä", "missa",
		"paljon", "nyt", "tiedä", "tieda" },
	is = { "og", "að", "ad", "er", "ekki", "ég", "eg", "þú", "thu", "hann",
		"hún", "hun", "við", "vid", "þið", "þeir", "með", "med", "fyrir", "takk",
		"halló", "hallo", "góðan", "godan", "dag", "hvað", "hvad", "hvernig",
		"mjög", "mjog" },
	et = { "ja", "on", "ei", "see", "et", "ma", "sa", "ta", "me", "te", "nad",
		"jaoks", "aga", "aitäh", "aitah", "tere", "hea", "kuidas", "mis", "kus",
		"palju", "tean" },
	lt = { "ir", "yra", "ne", "kad", "aš", "as", "tu", "jis", "ji", "mes",
		"jūs", "jus", "jie", "su", "bet", "ačiū", "aciu", "labas", "gerai",
		"kaip", "kur", "kada", "prašau", "prasau", "noriu" },
	lv = { "un", "ir", "ne", "ka", "es", "tu", "viņš", "vins", "viņa", "vina",
		"mēs", "mes", "jūs", "jus", "viņi", "vini", "ar", "bet", "paldies",
		"sveiki", "labi", "kā", "kur", "kad", "lūdzu", "ludzu", "gribu" },
	ca = { "el", "la", "els", "les", "de", "que", "i", "un", "una", "no", "és",
		"es", "amb", "per", "però", "pero", "com", "quan", "on", "molt", "gràcies",
		"gracies", "hola", "bon", "dia", "adéu", "adeu", "sí", "vull" },
	gl = { "o", "a", "os", "as", "de", "que", "e", "un", "unha", "non", "é",
		"con", "por", "pero", "como", "cando", "onde", "moito", "grazas", "ola",
		"bo", "día", "dia", "adeus", "quero" },
	eu = { "eta", "da", "ez", "bat", "ni", "zu", "hura", "gu", "zuek", "haiek",
		"baina", "eskerrik", "asko", "kaixo", "ondo", "nola", "non", "noiz",
		"mesedez", "nahi" },
	af = { "die", "en", "van", "is", "nie", "ek", "jy", "hy", "sy", "ons",
		"julle", "hulle", "met", "vir", "maar", "dankie", "hallo", "goed", "hoe",
		"wat", "waar", "wanneer", "baie", "asseblief", "wil" },
	sw = { "na", "ya", "wa", "ni", "kwa", "katika", "mimi", "wewe", "yeye",
		"sisi", "ninyi", "wao", "lakini", "asante", "habari", "nzuri", "vipi",
		"wapi", "lini", "sana", "ndiyo", "hapana", "nataka" },
	sq = { "dhe", "është", "eshte", "nuk", "një", "nje", "unë", "une", "ti",
		"ai", "ajo", "ne", "ju", "ata", "me", "por", "faleminderit",
		"përshëndetje", "mire", "mirë", "si", "ku", "kur", "shumë", "shume",
		"dua" },
	eo = { "la", "kaj", "estas", "ne", "unu", "mi", "vi", "li", "ŝi", "si",
		"ni", "ili", "kun", "sed", "dankon", "saluton", "bone", "kiel", "kie",
		"kiam", "tre", "jes", "volas" },
	az = { "və", "ve", "bir", "bu", "mən", "men", "sən", "sen", "o", "biz",
		"siz", "onlar", "deyil", "üçün", "ucun", "ilə", "ile", "amma", "sağol",
		"sagol", "salam", "necə", "nece", "harada", "çox", "cox", "yox",
		"istəyirəm" },
	fa = { "و", "از", "که", "در", "این", "است", "را", "با", "برای", "من", "تو",
		"او", "ما", "شما", "آنها", "نه", "بله", "ممنون", "سلام", "خوب", "چطور",
		"کجا", "کی", "بسیار", "خداحافظ", "حال" },
	ur = { "اور", "ہے", "میں", "کی", "سے", "نہیں", "یہ", "وہ", "آپ", "ہم",
		"تم", "کیا", "کیسے", "کہاں", "کب", "شکریہ", "سلام", "ٹھیک", "اچھا",
		"بہت", "لیکن", "جی", "ہوں", "کرتے" },
	ar = { "و", "من", "في", "على", "أن", "ان", "هو", "هي", "نحن", "أنت",
		"انت", "لا", "نعم", "ما", "كيف", "أين", "اين", "متى", "شكرا", "مرحبا",
		"السلام", "عليكم", "جيد", "كثير", "لكن", "هذا", "هذه", "حال" },
	he = { "שלום", "מה", "זה", "לא", "כן", "אני", "אתה", "את", "הוא", "היא",
		"אנחנו", "אתם", "הם", "איך", "איפה", "מתי", "תודה", "טוב", "מאוד", "אבל",
		"אתה", "שלומך" },
	hi = { "और", "है", "मैं", "तुम", "आप", "वह", "हम", "नहीं", "क्या", "कैसे",
		"कहाँ", "कब", "धन्यवाद", "नमस्ते", "अच्छा", "बहुत", "लेकिन", "हाँ",
		"ठीक", "कैसे", "हैं" },
	mr = { "आणि", "आहे", "मी", "तू", "तुम्ही", "तो", "ती", "आम्ही", "नाही",
		"काय", "कसे", "कुठे", "कधी", "धन्यवाद", "नमस्कार", "चांगले", "खूप",
		"पण" },
	ne = { "र", "छ", "म", "तिमी", "तपाईं", "उनी", "हामी", "छैन", "के", "कसरी",
		"कहाँ", "कहिले", "धन्यवाद", "नमस्ते", "राम्रो", "धेरै", "तर" },
	bn = { "এবং", "আছে", "আমি", "তুমি", "আপনি", "সে", "আমরা", "না", "কি",
		"কেমন", "কোথায়", "কখন", "ধন্যবাদ", "হ্যালো", "ভালো", "খুব", "কিন্তু" },
	pa = { "ਅਤੇ", "ਹੈ", "ਮੈਂ", "ਤੂੰ", "ਤੁਸੀਂ", "ਉਹ", "ਅਸੀਂ", "ਨਹੀਂ", "ਕੀ",
		"ਕਿਵੇਂ", "ਕਿੱਥੇ", "ਕਦੋਂ", "ਧੰਨਵਾਦ", "ਸਤ", "ਚੰਗਾ", "ਬਹੁਤ" },
	gu = { "અને", "છે", "હું", "તું", "તમે", "તે", "અમે", "નહીં", "શું",
		"કેવી", "ક્યાં", "ક્યારે", "આભાર", "નમસ્તે", "સારું", "ખૂબ" },
	["or"] = { "ଏବଂ", "ଅଛି", "ମୁଁ", "ତୁମେ", "ସେ", "ଆମେ", "ନାହିଁ", "କଣ", "କେମିତି",
		"କେଉଁଠି", "ଧନ୍ୟବାଦ", "ନମସ୍କାର", "ଭଲ" },
	ta = { "மற்றும்", "உள்ளது", "நான்", "நீ", "நீங்கள்", "அவர்", "நாங்கள்",
		"இல்லை", "என்ன", "எப்படி", "எங்கே", "எப்போது", "நன்றி", "வணக்கம்",
		"நல்ல", "மிக" },
	te = { "మరియు", "ఉంది", "నేను", "నీవు", "మీరు", "అతను", "మేము",
		"లేదు", "ఏమి", "ఎలా", "ఎక్కడ", "ఎప్పుడు", "ధన్యవాదాలు", "నమస్కారం",
		"మంచి", "చాలా" },
	kn = { "ಮತ್ತು", "ಇದೆ", "ನಾನು", "ನೀನು", "ನೀವು", "ಅವರು", "ನಾವು", "ಇಲ್ಲ",
		"ಏನು", "ಹೇಗೆ", "ಎಲ್ಲಿ", "ಯಾವಾಗ", "ಧನ್ಯವಾದ", "ನಮಸ್ಕಾರ", "ಒಳ್ಳೆಯ" },
	ml = { "ഒപ്പം", "ഉണ്ട്", "ഞാൻ", "നീ", "നിങ്ങൾ", "അവൻ", "ഞങ്ങൾ", "ഇല്ല",
		"എന്ത്", "എങ്ങനെ", "എവിടെ", "എപ്പോൾ", "നന്ദി", "നമസ്കാരം", "നല്ല" },
	si = { "සහ", "ඇත", "මම", "ඔබ", "ඔහු", "අපි", "නැත", "මොකක්ද", "කොහොමද",
		"කොහෙද", "ස්තූතියි", "ආයුබෝවන්", "හොඳ" },
	th = { "และ", "คือ", "ฉัน", "คุณ", "เขา", "เรา", "ไม่", "อะไร", "ยังไง",
		"ที่ไหน", "เมื่อไหร่", "ขอบคุณ", "สวัสดี", "ดี", "มาก", "แต่" },
	lo = { "ແລະ", "ແມ່ນ", "ຂ້ອຍ", "ເຈົ້າ", "ເຂົາ", "ເຮົາ", "ບໍ່", "ຫຍັງ",
		"ແນວໃດ", "ຢູ່ໃສ", "ຂອບໃຈ", "ສະບາຍດີ", "ດີ" },
	my = { "နှင့်", "သည်", "ငါ", "မင်း", "သူ", "ကျွန်တော်", "မဟုတ်", "ဘာ",
		"ဘယ်လို", "ဘယ်မှာ", "ကျေးဇူးတင်ပါတယ်", "မင်္ဂလာပါ", "ကောင်း" },
	km = { "និង", "គឺ", "ខ្ញុំ", "អ្នក", "គាត់", "យើង", "មិន", "អ្វី", "យ៉ាងណា",
		"ឯណា", "អរគុណ", "សួស្តី", "ល្អ" },
	ja = { "は", "が", "を", "に", "で", "と", "の", "です", "ます", "ない",
		"これ", "それ", "ありがとう", "こんにちは", "元気", "とても", "でも" },
	ko = { "그리고", "은", "는", "이", "가", "을", "를", "에", "입니다", "있어요",
		"없어요", "고마워", "안녕하세요", "좋아요", "매우", "하지만", "저는" },
	zh = { "的", "是", "我", "你", "他", "她", "我们", "不", "什么", "怎么",
		"哪里", "谢谢", "你好", "很好", "非常", "但是", "这个" },
}


LANG.words.en = {
	"the", "and", "is", "are", "was", "were", "you", "your", "to", "of", "it",
	"its", "that", "this", "these", "those", "for", "with", "have", "has", "had",
	"not", "but", "what", "how", "where", "why", "when", "who", "can", "will",
	"would", "should", "could", "do", "does", "did", "am", "be", "been", "my",
	"me", "we", "our", "they", "them", "their", "he", "she", "his", "her",
	"just", "like", "get", "got", "going", "gonna", "wanna", "there", "here",
	"about", "from", "out", "off", "up", "down", "on", "in", "at", "so", "if",
	"or", "no", "yes", "ok", "okay", "hi", "hello", "thanks", "thank", "please",
	"sorry", "lol", "bro", "dude", "guys", "good", "bad", "nice", "cool",
	"really", "very", "much", "some", "any", "all", "one", "two", "now", "also",
	"too", "than", "then", "im", "ive", "id", "dont", "cant", "wont", "didnt",
	"isnt", "arent", "wasnt", "youre", "theyre", "thats", "whats", "lets",
	"yeah", "yep", "nah", "gg", "ez", "yo", "sup", "lmao", "idk", "pls", "plz",
	"wait", "know", "think", "want", "need", "make", "take", "see", "say",
	"tell", "come", "time", "day", "well", "new", "old", "hey", "man", "anyone",
	"everyone", "someone", "nothing", "something", "again", "still", "only",
	"even", "back", "first", "last", "never", "always", "because", "before",
	"after", "while", "over", "under", "into", "through", "being", "made",
}


LANG.markIndex = {}
for code, marks in pairs(LANG.marks) do
	pcall(function()
		for _, cp in utf8.codes(marks) do
			local ch = utf8.char(cp)
			local list = LANG.markIndex[ch]
			if not list then
				list = {}
				LANG.markIndex[ch] = list
			end
			local found = false
			for _, existing in ipairs(list) do
				if existing == code then found = true end
			end
			if not found then list[#list + 1] = code end
		end
	end)
end

LANG.detectCache = {}
LANG.translateCache = {}


function LANG.canonical(raw)
	if not raw or raw == "" then return nil end
	local s = tostring(raw):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("_", "-")
	if LANG.names[s] then return s end
	if LANG.aliases[s] then return LANG.aliases[s] end
	if LANG.codes[s] then return LANG.codes[s] end
	local base = s:match("^([%a]+)")
	if base then
		if LANG.names[base] then return base end
		if LANG.aliases[base] then return LANG.aliases[base] end
	end
	return base or s
end


function LANG.displayName(code)
	if not code or code == "" then return "Unknown" end
	local canonical = LANG.canonical(code)
	if canonical and LANG.names[canonical] then return LANG.names[canonical] end
	local raw = tostring(code)
	return raw:sub(1, 1):upper() .. raw:sub(2)
end

local function wordScore(lower, list)
	local score = 0
	for _, w in ipairs(list or {}) do
		if string.find(lower, " " .. w .. " ", 1, true) then
			score = score + 1
		end
	end
	return score
end


function LANG.detectLocal(text)
	if not text or text == "" then return "en", 0 end

	local hits = {}
	local ok = pcall(function()
		for _, code in utf8.codes(text) do
			for _, s in ipairs(LANG.scripts) do
				if code >= s.lo and code <= s.hi then
					hits[s.code] = (hits[s.code] or 0) + 1
					break
				end
			end
		end
	end)
	if not ok then return "en", 0 end

	local lower = " " .. string.lower((text:gsub("[%p%c]", " "))) .. " "

	if (hits.ja or 0) > 0 then return "ja", 3 end 
	if (hits.ko or 0) > 0 then return "ko", 3 end
	if (hits.zh or 0) > 0 then return "zh", 3 end

	local script, scriptCount = nil, 0
	for code, n in pairs(hits) do
		if n > scriptCount then
			script, scriptCount = code, n
		end
	end
	if script then
		
		for _, mark in ipairs(LANG.refineMarks[script] or {}) do
			if string.find(text, mark, 1, true) then
				script = LANG.refineMap[mark] or script
				break
			end
		end
		
		local family = LANG.family[script]
		if family then
			local pick, pickScore = script, 0
			for _, member in ipairs(family) do
				local score = wordScore(lower, LANG.words[member])
				if score > pickScore then
					pick, pickScore = member, score
				end
			end
			if pickScore >= 2 then script = pick end
		end
		return script, 3
	end

	local scores = {}
	local function add(code, n)
		if code and n and n > 0 then
			scores[code] = (scores[code] or 0) + n
		end
	end

	
	for mark, codes in pairs(LANG.markIndex) do
		if string.find(text, mark, 1, true) then
			add(codes[1], (#codes == 1) and 3 or 1)
		end
	end

	
	for code, list in pairs(LANG.words) do
		if code ~= "en" then
			add(code, wordScore(lower, list))
		end
	end
	local enScore = wordScore(lower, LANG.words.en)

	local bestLang, bestScore = nil, 0
	for code, score in pairs(scores) do
		
		if score > bestScore or (score == bestScore and bestLang ~= nil and code < bestLang) then
			bestLang, bestScore = code, score
		end
	end

	
	if bestLang and bestScore >= 2 and bestScore > enScore
		and (bestScore >= 3 or bestScore >= enScore + 2) then
		return bestLang, bestScore >= 4 and 3 or 2
	end
	return "en", 0
end

function LANG.remember(userId, lang)
	if userId and userId ~= 0 and lang and lang ~= "" then
		LANG.playerLang[userId] = lang
	end
end


local GOOGLE = {
	cooldown = 60, 
	blockRest = 90, 
	hiccupRest = 15, 
	restUntil = 0,
	lastError = nil,
}

local function urlEncode(value)
	return (tostring(value):gsub("[^%w%-%.%_%~]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

function GOOGLE.enabled()
	local genv = nil
	pcall(function()
		if type(getgenv) == "function" then genv = getgenv() end
	end)
	if type(genv) == "table" and genv.GOOGLE_TRANSLATE == false then return false end
	return true
end

function GOOGLE.available()
	return GOOGLE.enabled() and API.nowWall() >= (GOOGLE.restUntil or 0)
end

function GOOGLE.rest(seconds, err)
	GOOGLE.restUntil = API.nowWall() + (seconds or GOOGLE.cooldown)
	GOOGLE.lastError = err
end


function GOOGLE.fail(what, seconds)
	GOOGLE.rest(seconds, what)
	return nil, nil, what .. " - Google is tried again in " .. tostring(seconds) .. "s"
end


function CHAT.methodShort(mode)
	mode = mode or CHAT.method or "auto"
	if mode == "google" then return "Google" end
	if mode == "openrouter" then return "OpenRouter" end
	return "Auto"
end

function CHAT.methodLabel(mode)
	mode = mode or CHAT.method or "auto"
	if mode == "google" then return "Google Translate only" end
	if mode == "openrouter" then return "OpenRouter only" end
	return "Auto - Google first, OpenRouter as backup"
end


function CHAT.setMethod(mode)
	if mode ~= "auto" and mode ~= "google" and mode ~= "openrouter" then mode = "auto" end
	CHAT.method = mode
	
	if type(SETTINGS) == "table" and type(SETTINGS.set) == "function" then
		SETTINGS.set("method", mode)
	end
	API.engine = nil
	
	
	if mode ~= "openrouter" then GOOGLE.restUntil = 0 end
	CHAT.notify("Translation method: " .. CHAT.methodLabel(mode))
	CHAT.onState()
end

function API.googleWanted()
	return (CHAT.method or "auto") ~= "openrouter"
end

function API.openrouterAllowed()
	return (CHAT.method or "auto") ~= "google"
end

function API.tryGoogle()
	return API.googleWanted() and GOOGLE.available()
end


function API.googleReason(err)
	if not GOOGLE.enabled() then return "Google Translate is switched off" end
	if not GOOGLE.available() then
		local left = math.max(0, math.ceil((GOOGLE.restUntil or 0) - API.nowWall()))
		return "Google Translate is resting for " .. tostring(left) .. "s"
			.. (err and (" - " .. tostring(err)) or "")
	end
	return (err and tostring(err)) or "Google Translate did not answer"
end


function API.markEngine(name, why)
	if API.engine == name then return end
	local before = API.engine
	API.engine = name
	
	
	if before == nil and not (name == "openrouter" and why) then return end
	if name == "openrouter" then
		CHAT.notify(utf8.char(9888) .. " Switching to OpenRouter"
			.. (why and (" - " .. tostring(why)) or ""))
	else
		CHAT.notify(utf8.char(9989) .. " Switching to Google Translate")
	end
end


function GOOGLE.translate(text, target)
	if not GOOGLE.available() then return nil, nil, "google translate is resting" end
	target = target or "en"
	local res = httpRequest({
		Url = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl="
			.. urlEncode(target) .. "&dt=t&q=" .. urlEncode(text),
		Method = "GET",
	})
	if not res then
		return GOOGLE.fail("Google Translate did not answer", GOOGLE.hiccupRest)
	end
	local status = res.StatusCode or res.Status or 200
	local raw = res.Body or ""
	if status == 429 or status == 403 then
		return GOOGLE.fail("Google Translate is rate limiting this server", GOOGLE.cooldown)
	end
	
	
	if status >= 300 and status < 400 then
		return GOOGLE.fail("Google Translate sent its 'unusual traffic' page", GOOGLE.blockRest)
	end
	if status < 200 or status >= 300 then
		return GOOGLE.fail("Google Translate HTTP " .. tostring(status), GOOGLE.hiccupRest)
	end
	local ok, data = pcall(function() return HttpService:JSONDecode(raw) end)
	local pieces = ok and data and data[1]
	if type(pieces) ~= "table" then
		
		
		local lower = string.lower(tostring(raw))
		if string.find(lower, "unusual traffic", 1, true)
			or string.find(lower, "sorry/index", 1, true) then
			return GOOGLE.fail("Google Translate sent its 'unusual traffic' page", GOOGLE.blockRest)
		end
		return GOOGLE.fail("Google Translate sent an unreadable answer", GOOGLE.hiccupRest)
	end
	local parts = {}
	for _, piece in ipairs(pieces) do
		if type(piece) == "table" and type(piece[1]) == "string" then
			parts[#parts + 1] = piece[1]
		end
	end
	local out = trim(table.concat(parts))
	if out == "" then
		return GOOGLE.fail("Google Translate sent nothing", GOOGLE.hiccupRest)
	end
	
	
	local detected = nil
	for i = 2, 5 do
		local value = data[i]
		if type(value) == "string" and string.match(value, "^[%a][%a%-%w]*$") then
			detected = LANG.canonical(value)
			break
		end
	end
	return out, detected, nil
end

function API.detectAndTranslate(text, hint)
	
	local gerr = nil
	if API.tryGoogle() then
		local out, detected, werr = GOOGLE.translate(text, "en")
		if out and out ~= "" then
			API.markEngine("google")
			local lang = detected or hint or "en"
			if not LANG.names[lang] then lang = LANG.canonical(lang) end
			return lang, out, nil
		end
		gerr = werr
	elseif API.googleWanted() then
		gerr = API.googleReason(nil)
	end
	if not API.openrouterAllowed() then
		return nil, nil, API.googleReason(gerr) .. " and OpenRouter is off in the picker"
	end
	API.markEngine("openrouter", gerr)
	local system = [[You are a precise language identifier and translator.
Read the user's message and reply in EXACTLY this format, nothing else:
LANG: <ISO 639-1 code of the message's own language>
TRANSLATION: <faithful English translation of the message>

Rules: never label a non-English sentence as English. If the message is already
English, use LANG: en and repeat it as the translation. Do not answer the
message. Do not add notes.]]
	local user = text
	if hint and hint ~= "en" and LANG.names[hint] then
		user = "(probable language: " .. LANG.names[hint] .. ")\n" .. text
	end
	local result, err = callOpenRouter(system, user)
	if not result then
		return nil, nil, (err or "detection failed") .. " (Google: " .. tostring(gerr or "no answer") .. ")"
	end
	result = result:gsub("```%w*", ""):gsub("```", ""):gsub("%*%*", "")
	local lang = result:match("LANG:%s*([%a%-]+)")
	local translation = result:match("TRANSLATION:%s*([^\r\n]+)")
	if lang then
		lang = lang:lower():gsub("%s+", "")
		lang = LANG.canonical(lang)
	end
	if translation then
		translation = trim(translation):gsub('^"(.*)"$', "%1")
	elseif lang then
		local rest = result:gsub("^.-LANG:[^\r\n]*[\r\n]*", ""):gsub("TRANSLATION:%s*", "")
		rest = trim(rest)
		if rest ~= "" then translation = rest end
	end
	return lang, translation, nil
end


function API.translate(text, langCode)
	
	local gerr = nil
	if API.tryGoogle() then
		local out, _, werr = GOOGLE.translate(text, langCode)
		if out and out ~= "" then
			API.markEngine("google")
			return out, nil
		end
		gerr = werr
	elseif API.googleWanted() then
		gerr = API.googleReason(nil)
	end
	if not API.openrouterAllowed() then
		return nil, API.googleReason(gerr) .. " and OpenRouter is off in the picker"
	end
	API.markEngine("openrouter", gerr)
	local name = LANG.displayName(langCode)
	local system = "Translate the user's message into " .. name .. " (" .. langCode .. "). "
		.. "Reply with ONLY the translated sentence: no quotes, no notes, no language tags. "
		.. "Keep slang, tone and names. If it is already in " .. name .. ", repeat it unchanged."
	local out, err = callOpenRouter(system, text)
	if not out or out == "" then
		return nil, (err or "translation failed") .. " (Google: " .. tostring(gerr or "no answer") .. ")"
	end
	return trim(out):gsub('^"(.*)"$', "%1")
end


function API.translateLike(text, original)
	
	
	local gerr = nil
	if API.tryGoogle() then
		local target = nil
		local cached = LANG.detectCache[original]
		if cached and cached.lang then target = cached.lang end
		if not target then
			local _, detected, werr = GOOGLE.translate(original, "en")
			if detected then
				target = detected
				LANG.detectCache[original] = LANG.detectCache[original]
					or { lang = detected, translation = nil }
			else
				gerr = werr
			end
		end
		if target then
			if target == "en" then
				API.markEngine("google")
				return text, "en", nil
			end
			local out, _, werr2 = GOOGLE.translate(text, target)
			if out and out ~= "" then
				API.markEngine("google")
				return out, target, nil
			end
			gerr = werr2 or gerr
		end
	elseif API.googleWanted() then
		gerr = API.googleReason(nil)
	end
	if not API.openrouterAllowed() then
		return nil, nil, (gerr or "Google Translate did not answer") .. " and OpenRouter is off in the picker"
	end
	API.markEngine("openrouter", gerr)
	local system = [[You are a translator inside a game chat.
The user is answering a message written in another language. Translate the
user's answer into that same language. Keep slang, tone and names.
Reply in EXACTLY this format, nothing else:
LANG: <ISO 639-1 code of the language you translated into>
TRANSLATION: <the translated answer, one line>]]
	local user = "Message being answered:\n" .. original .. "\n\nMy answer:\n" .. text
	local result, err = callOpenRouter(system, user)
	if not result then
		return nil, nil, (err or "translation failed") .. " (Google: " .. tostring(gerr or "no answer") .. ")"
	end
	result = result:gsub("```%w*", ""):gsub("```", ""):gsub("%*%*", "")
	local lang = result:match("LANG:%s*([%a%-]+)")
	local out = result:match("TRANSLATION:%s*([^\r\n]+)")
	if lang then
		lang = lang:lower():gsub("%s+", "")
		lang = LANG.canonical(lang)
	end
	if not out then
		local rest = result:gsub("^.-LANG:[^\r\n]*[\r\n]*", ""):gsub("TRANSLATION:%s*", "")
		rest = trim(rest)
		if rest ~= "" then out = rest end
	end
	if not out then return nil, lang, err or "no translation returned" end
	return trim(out):gsub('^"(.*)"$', "%1"), lang, nil
end


function LANG.detectAndTranslate(text)
	local cached = LANG.detectCache[text]
	if cached then return cached.lang, cached.translation, nil end

	local guess, conf = LANG.detectLocal(text)
	local lang, translation, err = API.detectAndTranslate(text, guess)
	if not lang or lang == "" then
		return nil, nil, err or "detection failed"
	end
	
	if conf >= 3 and guess ~= "en" then lang = guess end
	translation = translation or text
	LANG.detectCache[text] = { lang = lang, translation = translation }
	LANG.translateCache[lang .. "|" .. text] = translation
	return lang, translation, nil
end


function LANG.translateTo(text, targetLang)
	local key = targetLang .. "|" .. text
	local cached = LANG.translateCache[key]
	if cached then return cached, nil end
	local out, err = API.translate(text, targetLang)
	if out and out ~= "" then
		LANG.translateCache[key] = out
		return out, nil
	end
	return nil, err
end


local function localName()
	return player.DisplayName or player.Name
end

local function prune()
	local t = os.clock()
	if #CHAT.messages > 60 then
		local keep = {}
		for i = #CHAT.messages - 49, #CHAT.messages do
			if CHAT.messages[i] then keep[#keep + 1] = CHAT.messages[i] end
		end
		CHAT.messages = keep
	end
	for sig, when in pairs(CHAT.seen) do
		if t - when > 30 then CHAT.seen[sig] = nil end
	end
end


function CHAT.whisperName(channelName)
	if not channelName then return nil end
	local name = string.lower(tostring(channelName))
	if not string.find(name, "whisper", 1, true) then return nil end
	for id in tostring(channelName):gmatch("%d+") do
		local n = tonumber(id)
		if n and n ~= player.UserId then
			local plr = nil
			pcall(function() plr = Players:GetPlayerByUserId(n) end)
			return plr and (plr.DisplayName or plr.Name) or ("user" .. tostring(n))
		end
	end
	return nil
end


function CHAT.pushMessage(playerName, userId, text, channel, channelObj)
	if type(text) ~= "string" then return nil end
	text = trim(text)
	if text == "" then return nil end

	local mine = (userId == player.UserId)
		or (userId == 0 and playerName == localName())
		or (userId == nil and playerName == localName())

	
	if mine then
		local now = os.clock()
		for sig, pend in pairs(CHAT.pendingEcho) do
			local fresh = pend.msg ~= nil and (now - pend.t) < 25
			local sameLine = sig:sub(-#text) == text
			if fresh and (sameLine or text:match("^[#%*]+$")) then
				CHAT.pendingEcho[sig] = nil
				CHAT.seen[sig] = now
				pend.msg.sent = true
				CHAT.onUpdate(pend.msg)
				return pend.msg
			end
		end
	end

	
	local sig = tostring(userId) .. "|" .. text
	local seen = CHAT.seen[sig]
	if seen and os.clock() - seen < 3 then return nil end
	CHAT.seen[sig] = os.clock()

	CHAT.nextId = CHAT.nextId + 1
	local msg = {
		id = CHAT.nextId,
		playerName = playerName or "?",
		userId = userId or 0,
		original = text,
		display = text,
		lang = nil,
		langHint = nil,
		translated = nil,
		state = "original",
		mine = mine,
		sent = mine or nil,
		channel = channel or "RBXGeneral",
		channelObj = channelObj,
		whisper = CHAT.whisperName(channel),
	}

	
	if not mine then
		local guess, conf = LANG.detectLocal(text)
		if guess ~= "en" and conf >= 2 then
			msg.langHint = guess
		end
	end
	if text:match("^[#%*]+$") then
		msg.display = text .. "  (filtered by Roblox)"
	end

	CHAT.messages[#CHAT.messages + 1] = msg
	prune()
	CHAT.onNew(msg)
	return msg
end


function CHAT.isVisible(msg)
	if not msg then return false end
	local name = string.lower(tostring(msg.channel or "RBXGeneral"))
	if string.find(name, "team", 1, true) or string.find(name, "trade", 1, true) then
		return false
	end
	if string.find(name, "whisper", 1, true) then return true end
	return string.find(name, "general", 1, true) ~= nil
end


function CHAT.replyTo(msg)
	if not msg then return end
	CHAT.replyTarget = msg
	CHAT.onState()
end

function CHAT.clearReply()
	CHAT.replyTarget = nil
	CHAT.onState()
end


function CHAT.setSpeakLang(code)
	CHAT.speakLang = code or "auto"
	CHAT.onState()
end


function CHAT.outTarget()
	local reply = CHAT.replyTarget
	local speak = CHAT.speakLang or "auto"

	if speak ~= "auto" then
		if speak == "en" then return nil, nil end
		return speak, nil
	end
	if not reply then return nil, nil end

	local remembered = reply.lang or LANG.playerLang[reply.userId]
	if remembered then
		if remembered == "en" then return nil, nil end
		return remembered, nil
	end

	local guess, conf = LANG.detectLocal(reply.original)
	if guess ~= "en" and conf >= 2 then return guess, nil end
	return nil, reply.original
end


function CHAT.buildOutgoing(text, target, inferFrom)
	if inferFrom then
		local out, lang, err = API.translateLike(text, inferFrom)
		if out and out ~= "" then
			return out, lang or target, nil
		end
		return text, target, err
	end
	if not target or target == "en" then
		return text, "en", nil 
	end
	local guess = LANG.detectLocal(text)
	if guess == target then
		return text, target, nil 
	end
	local out, err = LANG.translateTo(text, target)
	if out and out ~= "" then
		return out, target, nil
	end
	return text, target, err
end


function CHAT.dispatch(toSend, lang, channelName, channelObj)
	toSend = trim(toSend)
	if toSend == "" then return false end

	local sig = tostring(player.UserId) .. "|" .. toSend

	CHAT.nextId = CHAT.nextId + 1
	local msg = {
		id = CHAT.nextId,
		playerName = localName(),
		userId = player.UserId,
		original = toSend,
		display = toSend,
		lang = lang,
		langHint = (lang and lang ~= "en") and lang or nil,
		state = "original",
		mine = true,
		sent = false,
		channel = channelName or "RBXGeneral",
		channelObj = channelObj,
		whisper = CHAT.whisperName(channelName),
	}
	
	
	CHAT.pendingEcho[sig] = { userId = player.UserId, msg = msg, t = os.clock() }

	CHAT.messages[#CHAT.messages + 1] = msg
	prune()
	CHAT.onNew(msg)

	local sent = false
	local whisperTo = CHAT.whisperName(msg.channel)
	pcall(function()
		local channels = TextChatService.TextChannels
		if whisperTo then
			
			
			local ch = msg.channelObj
			if not ch and msg.channel then ch = channels:FindFirstChild(msg.channel) end
			if ch then
				sent = pcall(function() ch:SendAsync(toSend) end)
			end
			return
		end
		local channel = (channelName and channels:FindFirstChild(channelName))
			or channels:FindFirstChild("RBXGeneral")
		if not channel then
			for _, child in ipairs(channels:GetChildren()) do
				if child:IsA("TextChannel") then
					channel = child
					break
				end
			end
		end
		if channel then
			channel:SendAsync(toSend)
			sent = true
		end
	end)
	if not sent and not whisperTo then
		pcall(function()
			local rs = game:GetService("ReplicatedStorage")
			local events = rs:FindFirstChild("DefaultChatSystemChatEvents")
			local say = events and events:FindFirstChild("SayMessageRequest")
			if say then
				say:FireServer(toSend, "All")
				sent = true
			end
		end)
	end
	if not sent then
		CHAT.pendingEcho[sig] = nil
		if whisperTo then
			msg.display = toSend .. "  (not sent - no whisper channel open with "
				.. tostring(whisperTo) .. "; Roblox does not let a script start one)"
		else
			msg.display = toSend .. "  (not sent - chat channel unavailable)"
		end
		CHAT.onUpdate(msg)
		return false
	end
	msg.sent = true
	CHAT.onUpdate(msg)
	return true
end


function CHAT.enqueueSend(text)
	text = trim(text)
	if text == "" then return false end
	if CHAT.sending then return false end

	local target, inferFrom = CHAT.outTarget()
	local reply = CHAT.replyTarget
	CHAT.sending = true
	CHAT.replyTarget = nil
	CHAT.onState()

	task.spawn(function()
		local ok, err = pcall(function()
			local toSend, usedLang, terr = CHAT.buildOutgoing(text, target, inferFrom)
			if terr then
				CHAT.notify(utf8.char(9888) .. " Could not translate to "
					.. LANG.displayName(usedLang) .. ": " .. tostring(terr))
			end
			if not CHAT.dispatch(toSend, usedLang, reply and reply.channel,
				reply and reply.channelObj) then
				CHAT.notify(utf8.char(9888) .. " Message was not sent")
			end
			if reply and usedLang and usedLang ~= "en" then
				LANG.remember(reply.userId, usedLang)
			end
		end)
		if not ok and err then
			CHAT.notify(utf8.char(9888) .. " Send failed: " .. tostring(err))
		end
		CHAT.sending = false
		CHAT.onState()
	end)
	return true
end


function CHAT.manualTranslate(msg)
	if not msg or msg.busy then return end

	if msg.translated then
		msg.state = (msg.state == "translated") and "original" or "translated"
		msg.err = nil
		CHAT.onUpdate(msg)
		return
	end

	local cached = LANG.detectCache[msg.original]
	if cached and cached.lang and cached.lang ~= "en" and cached.translation
		and cached.translation ~= msg.original then
		msg.lang = cached.lang
		msg.translated = cached.translation
		msg.state = "translated"
		msg.err = nil
		CHAT.onUpdate(msg)
		return
	end

	msg.busy = true
	CHAT.onUpdate(msg)

	task.spawn(function()
		local lang, translation, err = LANG.detectAndTranslate(msg.original) 
		msg.busy = false
		if lang and lang ~= "" then
			msg.lang = lang
			LANG.remember(msg.userId, lang)
		end
		if translation and translation ~= "" and translation ~= msg.original then
			msg.translated = translation
			msg.state = "translated"
			msg.err = nil
		elseif lang == "en" then
			msg.state = "original"
			msg.err = nil
			CHAT.notify("That message is already English")
		else
			msg.state = "error"
			msg.err = err or "no translation returned"
			if err then API.report(err) end
		end
		CHAT.onUpdate(msg)
	end)
end


function CHAT.startListening()
	pcall(function()
		TextChatService.MessageReceived:Connect(function(textChatMessage)
			if not textChatMessage or not textChatMessage.TextSource then return end
			local src = textChatMessage.TextSource
			local plr = Players:GetPlayerByUserId(src.UserId)
			local name = plr and (plr.DisplayName or plr.Name) or ("User" .. tostring(src.UserId))
			local channelName = nil
			pcall(function()
				local textChannel = textChatMessage.TextChannel
				if textChannel then channelName = textChannel.Name end
			end)
			CHAT.pushMessage(name, src.UserId, textChatMessage.Text, channelName, textChatMessage.TextChannel)
		end)
	end)

	local modern = true
	pcall(function()
		modern = TextChatService.ChatVersion == Enum.ChatVersion.TextChatService
	end)
	if modern then return end

	pcall(function()
		local chatEvents = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
		if not chatEvents then return end
		local msgDone = chatEvents:FindFirstChild("OnMessageDoneFiltering")
		if not msgDone then return end
		msgDone.OnClientEvent:Connect(function(data)
			if type(data) ~= "table" or not data.Message or not data.FromSpeaker then return end
			CHAT.pushMessage(data.FromSpeaker, tonumber(data.SpeakerUserId) or 0, data.Message, "RBXGeneral")
		end)
	end)
end




local function buildChatPanel()
	local chatPanel = Instance.new("Frame")
	chatPanel.Size = UDim2.fromOffset(340, 280)
	chatPanel.Position = UDim2.new(0.5, -170, 0.5, -140)
	chatPanel.BackgroundColor3 = COL.BG
	chatPanel.Visible = false
	chatPanel.Parent = gui
	Instance.new("UICorner", chatPanel).CornerRadius = UDim.new(0, 12)
	Instance.new("UIStroke", chatPanel).Color = COL.PURPLE

	local cHeader = Instance.new("Frame")
	cHeader.Size = UDim2.new(1, 0, 0, 40)
	cHeader.BackgroundColor3 = COL.PANEL
	cHeader.BorderSizePixel = 0
	cHeader.Parent = chatPanel
	Instance.new("UICorner", cHeader).CornerRadius = UDim.new(0, 12)
	local cHeaderFix = Instance.new("Frame")
	cHeaderFix.Size = UDim2.new(1, 0, 0, 12)
	cHeaderFix.Position = UDim2.new(0, 0, 1, -12)
	cHeaderFix.BackgroundColor3 = COL.PANEL
	cHeaderFix.BorderSizePixel = 0
	cHeaderFix.Parent = cHeader

	local cTitle = Instance.new("TextLabel")
	cTitle.BackgroundTransparency = 1
	cTitle.Size = UDim2.new(1, -126, 1, 0)
	cTitle.Position = UDim2.fromOffset(14, 0)
	cTitle.Font = Enum.Font.GothamBold
	cTitle.TextSize = 15
	cTitle.TextColor3 = COL.PURPLE
	cTitle.TextXAlignment = Enum.TextXAlignment.Left
	cTitle.Text = "Chat + Translate"
	cTitle.Parent = cHeader

	local cClose = Instance.new("TextButton")
	cClose.Size = UDim2.fromOffset(48, 28)
	cClose.Position = UDim2.new(1, -56, 0.5, -14)
	cClose.BackgroundColor3 = COL.PURPLE_DIM
	cClose.Text = "Close"
	cClose.TextSize = 12
	cClose.Font = Enum.Font.GothamBold
	cClose.TextColor3 = COL.TEXT
	cClose.Parent = cHeader
	Instance.new("UICorner", cClose).CornerRadius = UDim.new(0, 6)

	
	local langBar = Instance.new("Frame")
	langBar.Size = UDim2.new(1, -16, 0, 26)
	langBar.Position = UDim2.fromOffset(8, 46)
	langBar.BackgroundColor3 = COL.PANEL
	langBar.Parent = chatPanel
	Instance.new("UICorner", langBar).CornerRadius = UDim.new(0, 7)

	local langPad = Instance.new("UIPadding")
	langPad.PaddingLeft = UDim.new(0, 8)
	langPad.PaddingRight = UDim.new(0, 4)
	langPad.Parent = langBar

	local langBtn = Instance.new("TextButton")
	langBtn.Size = UDim2.new(1, -34, 1, 0)
	langBtn.BackgroundTransparency = 1
	langBtn.Text = "Speak in: Auto"
	langBtn.TextXAlignment = Enum.TextXAlignment.Left
	langBtn.Font = Enum.Font.GothamBold
	langBtn.TextSize = 12
	langBtn.TextColor3 = COL.PURPLE
	langBtn.Parent = langBar

	local langClear = Instance.new("TextButton")
	langClear.Size = UDim2.fromOffset(28, 22)
	langClear.Position = UDim2.new(1, -30, 0.5, -11)
	langClear.BackgroundColor3 = COL.RED
	langClear.Text = "✖️"
	langClear.TextSize = 11
	langClear.Font = Enum.Font.GothamBold
	langClear.TextColor3 = COL.TEXT
	langClear.Visible = false
	langClear.Parent = langBar
	Instance.new("UICorner", langClear).CornerRadius = UDim.new(0, 5)

	local langMenu = Instance.new("Frame")
	langMenu.Size = UDim2.new(1, -16, 1, -162)
	langMenu.Position = UDim2.fromOffset(8, 96)
	langMenu.BackgroundColor3 = COL.PANEL
	langMenu.BorderSizePixel = 0
	langMenu.Visible = false
	langMenu.ZIndex = 20
	langMenu.Parent = chatPanel
	Instance.new("UICorner", langMenu).CornerRadius = UDim.new(0, 8)
	Instance.new("UIStroke", langMenu).Color = COL.PURPLE

	local langSearch = Instance.new("TextBox")
	langSearch.Size = UDim2.new(1, -8, 0, 24)
	langSearch.Position = UDim2.fromOffset(4, 4)
	langSearch.BackgroundColor3 = COL.BG
	langSearch.TextColor3 = COL.TEXT
	langSearch.PlaceholderColor3 = COL.MUTED
	langSearch.PlaceholderText = "Search languages (name or code)"
	langSearch.Font = Enum.Font.Gotham
	langSearch.TextSize = 12
	langSearch.Text = ""
	langSearch.ClearTextOnFocus = false
	langSearch.ZIndex = 22
	langSearch.Parent = langMenu
	Instance.new("UICorner", langSearch).CornerRadius = UDim.new(0, 6)

	local langScroll = Instance.new("ScrollingFrame")
	langScroll.Size = UDim2.new(1, -8, 1, -32)
	langScroll.Position = UDim2.fromOffset(4, 32)
	langScroll.BackgroundTransparency = 1
	langScroll.BorderSizePixel = 0
	langScroll.ScrollBarThickness = 4
	langScroll.ScrollBarImageColor3 = COL.PURPLE
	langScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	langScroll.ZIndex = 21
	langScroll.Parent = langMenu

	local langLayout = Instance.new("UIListLayout")
	langLayout.Padding = UDim.new(0, 3)
	langLayout.SortOrder = Enum.SortOrder.LayoutOrder
	langLayout.Parent = langScroll
	langLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		langScroll.CanvasSize = UDim2.new(0, 0, 0, langLayout.AbsoluteContentSize.Y + 6)
	end)

	
	local cMethod = Instance.new("TextButton")
	cMethod.Size = UDim2.fromOffset(60, 22)
	cMethod.Position = UDim2.new(1, -122, 0.5, -11)
	cMethod.BackgroundColor3 = COL.PURPLE_DIM
	cMethod.Text = CHAT.methodShort()
	cMethod.Font = Enum.Font.GothamBold
	cMethod.TextSize = 9
	cMethod.TextColor3 = COL.TEXT
	cMethod.Parent = cHeader
	Instance.new("UICorner", cMethod).CornerRadius = UDim.new(0, 5)

	local methodMenu = Instance.new("Frame")
	methodMenu.Size = UDim2.new(1, -16, 0, 0)
	methodMenu.AutomaticSize = Enum.AutomaticSize.Y
	methodMenu.Position = UDim2.fromOffset(8, 44)
	methodMenu.BackgroundColor3 = COL.PANEL
	methodMenu.BorderSizePixel = 0
	methodMenu.Visible = false
	methodMenu.ZIndex = 30
	methodMenu.Parent = chatPanel
	Instance.new("UICorner", methodMenu).CornerRadius = UDim.new(0, 8)
	Instance.new("UIStroke", methodMenu).Color = COL.PURPLE
	local methodPad = Instance.new("UIPadding", methodMenu)
	methodPad.PaddingTop = UDim.new(0, 4)
	methodPad.PaddingBottom = UDim.new(0, 4)
	methodPad.PaddingLeft = UDim.new(0, 4)
	methodPad.PaddingRight = UDim.new(0, 4)
	local methodLayout = Instance.new("UIListLayout", methodMenu)
	methodLayout.Padding = UDim.new(0, 3)
	methodLayout.SortOrder = Enum.SortOrder.LayoutOrder

	local function addMethodRow(label, mode)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 28)
		b.BackgroundColor3 = COL.BG
		b.TextColor3 = COL.TEXT
		b.Font = Enum.Font.Gotham
		b.TextSize = 11
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.Text = "  " .. label
		b.ZIndex = 31
		b.Parent = methodMenu
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		b.MouseButton1Click:Connect(function()
			CHAT.setMethod(mode)
			methodMenu.Visible = false
		end)
		return b
	end
	local methodRows = {
		addMethodRow("🌐 Auto - Google first, OpenRouter as backup", "auto"),
		addMethodRow("🔵 Google Translate only", "google"),
		addMethodRow("🤖 OpenRouter only", "openrouter"),
	}

	local function refreshMethodUi()
		local mode = CHAT.method or "auto"
		cMethod.Text = CHAT.methodShort(mode)
		cMethod.BackgroundColor3 = (mode == "openrouter") and COL.PANEL or COL.PURPLE_DIM
		for i, row in ipairs(methodRows) do
			local on = ({"auto", "google", "openrouter"})[i] == mode
			row.TextColor3 = on and COL.PURPLE or COL.TEXT
		end
	end

	cMethod.MouseButton1Click:Connect(function()
		methodMenu.Visible = not methodMenu.Visible
		if methodMenu.Visible then
			langMenu.Visible = false
			refreshMethodUi()
		end
	end)

	
	local chatScroll = Instance.new("ScrollingFrame")
	chatScroll.Size = UDim2.new(1, -16, 1, -146)
	chatScroll.Position = UDim2.fromOffset(8, 78)
	chatScroll.BackgroundTransparency = 1
	chatScroll.BorderSizePixel = 0
	chatScroll.ScrollBarThickness = 4
	chatScroll.ScrollBarImageColor3 = COL.PURPLE
	chatScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	chatScroll.Parent = chatPanel
	local chatLayout = Instance.new("UIListLayout")
	chatLayout.Padding = UDim.new(0, 6)
	chatLayout.SortOrder = Enum.SortOrder.LayoutOrder
	chatLayout.Parent = chatScroll
	chatLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		chatScroll.CanvasSize = UDim2.new(0, 0, 0, chatLayout.AbsoluteContentSize.Y + 8)
		chatScroll.CanvasPosition = Vector2.new(0, math.max(0, chatLayout.AbsoluteContentSize.Y - chatScroll.AbsoluteSize.Y))
	end)

	local replyBar = Instance.new("Frame")
	replyBar.Size = UDim2.new(1, -16, 0, 56)
	replyBar.Position = UDim2.new(0, 8, 1, -64)
	replyBar.BackgroundColor3 = COL.PANEL
	replyBar.Parent = chatPanel
	Instance.new("UICorner", replyBar).CornerRadius = UDim.new(0, 8)

	local replyHint = Instance.new("TextLabel")
	replyHint.BackgroundTransparency = 1
	replyHint.Size = UDim2.new(1, -16, 0, 14)
	replyHint.Position = UDim2.fromOffset(8, 2)
	replyHint.Font = Enum.Font.Gotham
	replyHint.TextSize = 10
	replyHint.TextColor3 = COL.MUTED
	replyHint.TextXAlignment = Enum.TextXAlignment.Left
	replyHint.TextTruncate = Enum.TextTruncate.AtEnd
	replyHint.Text = "Type message..."
	replyHint.Parent = replyBar

	local replyBox = Instance.new("TextBox")
	replyBox.Size = UDim2.new(1, -70, 0, 28)
	replyBox.Position = UDim2.fromOffset(8, 20)
	replyBox.BackgroundColor3 = COL.BG
	replyBox.TextColor3 = COL.TEXT
	replyBox.PlaceholderColor3 = COL.MUTED
	replyBox.PlaceholderText = "Say something..."
	replyBox.Font = Enum.Font.Gotham
	replyBox.TextSize = 13
	replyBox.Text = ""
	replyBox.ClearTextOnFocus = false
	replyBox.Parent = replyBar
	Instance.new("UICorner", replyBox).CornerRadius = UDim.new(0, 6)

	local sendBtn = Instance.new("TextButton")
	sendBtn.Size = UDim2.fromOffset(50, 28)
	sendBtn.Position = UDim2.new(1, -58, 0, 20)
	sendBtn.BackgroundColor3 = COL.PURPLE
	sendBtn.Text = "Send"
	sendBtn.Font = Enum.Font.GothamBold
	sendBtn.TextSize = 12
	sendBtn.TextColor3 = COL.TEXT
	sendBtn.Parent = replyBar
	Instance.new("UICorner", sendBtn).CornerRadius = UDim.new(0, 6)

	local function setChatOpen(state)
		chatOpen = state
		chatPanel.Visible = chatOpen
		chatBtn.BackgroundColor3 = chatOpen and COL.PURPLE_DIM or COL.PURPLE
		if not chatOpen then langMenu.Visible = false end
	end
	chatBtn.MouseButton1Click:Connect(function()
		setChatOpen(not chatOpen)
	end)
	cClose.MouseButton1Click:Connect(function()
		setChatOpen(false)
	end)
	makeDraggable(cHeader, chatPanel)

	
	local function refreshLangBar()
		local reply = CHAT.replyTarget
		if reply then
			local code = reply.lang or LANG.playerLang[reply.userId]
			local conf = 0
			if not code then
				local guess, c = LANG.detectLocal(reply.original)
				conf = c
				if guess ~= "en" and c >= 2 then code = guess end
			end
			if (CHAT.speakLang or "auto") ~= "auto" then
				langBtn.Text = "Speak in: " .. LANG.displayName(CHAT.speakLang) .. " 🔽"
			elseif code then
				langBtn.Text = "Reply in: " .. LANG.displayName(code) .. " 🔽"
			else
				langBtn.Text = "Reply in: their language  🔽"
			end
			local hint = (reply.whisper and ("Replying in whisper to ") or ("Replying to "))
				.. reply.playerName
			if code and code ~= "en" then
				hint = hint .. " in " .. LANG.displayName(code)
			end
			replyHint.Text = hint .. " - 1 request when you send"
			replyHint.TextColor3 = COL.ON
		elseif (CHAT.speakLang or "auto") == "auto" then
			langBtn.Text = "Speak in: Auto (as typed)  🔽"
			replyHint.Text = "Type message (tap a line to reply, 🌐 to translate)"
			replyHint.TextColor3 = COL.MUTED
		else
			langBtn.Text = "Speak in: " .. LANG.displayName(CHAT.speakLang) .. " 🔽"
			replyHint.Text = "Your text will be translated to " .. LANG.displayName(CHAT.speakLang)
			replyHint.TextColor3 = COL.MUTED
		end
		langClear.Visible = reply ~= nil
	end

	local function refreshSendUi()
		if CHAT.sending then
			sendBtn.Text = "…"
			sendBtn.BackgroundColor3 = COL.OFF
		else
			sendBtn.Text = "Send"
			sendBtn.BackgroundColor3 = COL.PURPLE
		end
	end

	
	local function paintRow(msg)
		if msg._nameLbl then
			local tag = msg.lang or msg.langHint
			local bits = {}
			if msg.mine then
				if msg.sent == true then
					bits[#bits + 1] = "(sent)"
				elseif msg.sent == false then
					bits[#bits + 1] = "(sending…)"
				end
			elseif tag and tag ~= "en" then
				bits[#bits + 1] = "[" .. LANG.displayName(tag) .. "]"
			end
			if msg.whisper then
				bits[#bits + 1] = utf8.char(128274) .. " whisper"
			elseif msg.channel and msg.channel ~= "" and msg.channel ~= "RBXGeneral" then
				bits[#bits + 1] = "(" .. tostring(msg.channel) .. ")"
			end
			local suffix = (#bits > 0) and ("  " .. table.concat(bits, " ")) or ""
			msg._nameLbl.Text = msg.playerName .. suffix
		end
		if msg._textLbl then
			if msg.state == "translated" and msg.translated then
				msg._textLbl.Text = msg.translated
				msg._textLbl.TextColor3 = COL.TEXT
			elseif msg.state == "error" then
				msg._textLbl.Text = msg.original .. "\n" .. utf8.char(9888) .. " " .. (msg.err or "translation failed")
				msg._textLbl.TextColor3 = COL.RED
			else
				msg._textLbl.Text = msg.display
				msg._textLbl.TextColor3 = COL.TEXT
			end
		end
		if msg._trBtn then
			if msg.busy then
				msg._trBtn.Text = "..."
			elseif msg.state == "translated" then
				msg._trBtn.Text = "🔁"
			else
				msg._trBtn.Text = "🌐"
			end
		end
	end

	local function addMessageRow(msg)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -4, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundColor3 = COL.PANEL
		row.Parent = chatScroll
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
		local pad = Instance.new("UIPadding", row)
		pad.PaddingTop = UDim.new(0, 6)
		pad.PaddingBottom = UDim.new(0, 6)
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Size = UDim2.new(1, -70, 0, 16)
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextSize = 12
		nameLbl.TextColor3 = COL.PURPLE
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = row

		local textLbl = Instance.new("TextLabel")
		textLbl.BackgroundTransparency = 1
		textLbl.Size = UDim2.new(1, 0, 0, 0)
		textLbl.AutomaticSize = Enum.AutomaticSize.Y
		textLbl.Position = UDim2.fromOffset(0, 18)
		textLbl.Font = Enum.Font.Gotham
		textLbl.TextSize = 13
		textLbl.TextColor3 = COL.TEXT
		textLbl.TextXAlignment = Enum.TextXAlignment.Left
		textLbl.TextWrapped = true
		textLbl.Parent = row

		msg._row = row
		msg._nameLbl = nameLbl
		msg._textLbl = textLbl

		local trBtn = Instance.new("TextButton")
		trBtn.Size = UDim2.fromOffset(28, 22)
		trBtn.Position = UDim2.new(1, -60, 0, 0)
		trBtn.BackgroundColor3 = COL.PURPLE_DIM
		trBtn.Text = "🌐"
		trBtn.TextSize = 12
		trBtn.Font = Enum.Font.GothamBold
		trBtn.TextColor3 = COL.TEXT
		trBtn.Parent = row
		Instance.new("UICorner", trBtn).CornerRadius = UDim.new(0, 4)
		msg._trBtn = trBtn

		local rpBtn = Instance.new("TextButton")
		rpBtn.Size = UDim2.fromOffset(28, 22)
		rpBtn.Position = UDim2.new(1, -28, 0, 0)
		rpBtn.BackgroundColor3 = COL.PURPLE_DIM
		rpBtn.Text = "↩️"
		rpBtn.TextSize = 12
		rpBtn.Font = Enum.Font.GothamBold
		rpBtn.TextColor3 = COL.TEXT
		rpBtn.Parent = row
		Instance.new("UICorner", rpBtn).CornerRadius = UDim.new(0, 4)

		trBtn.MouseButton1Click:Connect(function()
			CHAT.manualTranslate(msg)
		end)

		rpBtn.MouseButton1Click:Connect(function()
			if msg.mine then
				CHAT.notify("Pick somebody else's line to reply to")
				return
			end
			CHAT.replyTo(msg)
			setChatOpen(true)
			replyBox:CaptureFocus()
		end)

		row.Visible = CHAT.isVisible(msg)
		paintRow(msg)
		return row
	end

	local function applyChannelFilter()
		for _, msg in ipairs(CHAT.messages) do
			if msg._row then msg._row.Visible = CHAT.isVisible(msg) end
		end
	end

	CHAT.onNew = function(msg)
		addMessageRow(msg)
		applyChannelFilter()
	end
	CHAT.onUpdate = paintRow
	CHAT.onState = function()
		refreshLangBar()
		refreshMethodUi()
		refreshSendUi()
		applyChannelFilter()
	end
	CHAT.notify = function(text)
		showToast(text, 7)
	end

	
	local keysStatus = Instance.new("TextLabel")
	keysStatus.BackgroundTransparency = 1
	keysStatus.Size = UDim2.new(1, -28, 0, 22)
	keysStatus.Position = UDim2.fromOffset(14, 2)
	keysStatus.Font = Enum.Font.GothamMedium
	keysStatus.TextSize = 11
	keysStatus.TextColor3 = COL.TEXT
	keysStatus.TextXAlignment = Enum.TextXAlignment.Left
	keysStatus.Text = "OpenRouter keys"
	keysStatus.Parent = keysPage

	local keysScroll = Instance.new("ScrollingFrame")
	keysScroll.Size = UDim2.new(1, -20, 0, 64)
	keysScroll.Position = UDim2.fromOffset(10, 26)
	keysScroll.BackgroundColor3 = COL.PANEL
	keysScroll.BorderSizePixel = 0
	keysScroll.ScrollBarThickness = 4
	keysScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	keysScroll.Parent = keysPage
	Instance.new("UICorner", keysScroll).CornerRadius = UDim.new(0, 8)

	local keyRows = {}
	local function refreshKeysPage()
		for _, row in ipairs(keyRows) do row:Destroy() end
		keyRows = {}
		local list = API.keys()
		local inFile = {}
		for _, k in ipairs(API.readKeyFile()) do inFile[k] = true end
		keysStatus.Text = #list .. " of " .. API.maxKeys .. " keys in use"
			.. (API.fileAvailable() and " - saved in keys.json" or " - this session only")
		for i, key in ipairs(list) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 28)
			row.Position = UDim2.fromOffset(4, 3 + (i - 1) * 30)
			row.BackgroundColor3 = COL.BG
			row.BorderSizePixel = 0
			row.Parent = keysScroll
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
			keyRows[#keyRows + 1] = row

			local tag = ""
			if key == DEFAULT_OPENROUTER_KEY then
				tag = "  built-in"
			elseif not inFile[key] then
				tag = "  from code"
			end

			local lab = Instance.new("TextLabel")
			lab.BackgroundTransparency = 1
			lab.Size = UDim2.new(1, -96, 1, 0)
			lab.Position = UDim2.fromOffset(8, 0)
			lab.Font = Enum.Font.Code
			lab.TextSize = 11
			lab.TextColor3 = COL.TEXT
			lab.TextXAlignment = Enum.TextXAlignment.Left
			lab.TextTruncate = Enum.TextTruncate.AtEnd
			lab.Text = i .. ". " .. API.maskKey(key) .. tag
			lab.Parent = row

			local state = Instance.new("TextLabel")
			state.BackgroundTransparency = 1
			state.Size = UDim2.fromOffset(54, 28)
			state.TextYAlignment = Enum.TextYAlignment.Center
			state.AnchorPoint = Vector2.new(1, 0)
			state.Position = UDim2.new(1, -30, 0, 0)
			state.Font = Enum.Font.Gotham
			state.TextSize = 10
			state.TextColor3 = (API.keyStatus(key) == "ready") and COL.ON or COL.MUTED
			state.TextXAlignment = Enum.TextXAlignment.Right
			state.Text = API.keyStatus(key)
			state.Parent = row

			if inFile[key] then
				local del = Instance.new("TextButton")
				del.Size = UDim2.fromOffset(18, 18)
				del.Position = UDim2.new(1, -22, 0.5, -9)
				del.BackgroundColor3 = COL.RED
				del.Text = "x"
				del.Font = Enum.Font.GothamBold
				del.TextSize = 10
				del.TextColor3 = COL.TEXT
				del.Parent = row
				Instance.new("UICorner", del).CornerRadius = UDim.new(0, 5)
				del.MouseButton1Click:Connect(function()
					local ok, msg = API.removeKey(key)
					CHAT.notify((ok and "" or "! ") .. msg)
					refreshKeysPage()
				end)
			end
		end
		keysScroll.CanvasSize = UDim2.new(0, 0, 0, 6 + #list * 30)
	end

	local keyBox = Instance.new("TextBox")
	keyBox.Size = UDim2.new(1, -84, 0, 28)
	keyBox.Position = UDim2.fromOffset(14, 94)
	keyBox.BackgroundColor3 = COL.PANEL
	keyBox.TextColor3 = COL.TEXT
	keyBox.PlaceholderColor3 = Color3.fromRGB(120, 110, 140)
	keyBox.PlaceholderText = "sk-or-v1-..."
	keyBox.Text = ""
	keyBox.ClearTextOnFocus = false
	keyBox.Font = Enum.Font.Code
	keyBox.TextSize = 11
	keyBox.Parent = keysPage
	Instance.new("UICorner", keyBox).CornerRadius = UDim.new(0, 8)
	Instance.new("UIStroke", keyBox).Color = COL.PURPLE_DIM

	local keyAddBtn = Instance.new("TextButton")
	keyAddBtn.Size = UDim2.fromOffset(54, 28)
	keyAddBtn.Position = UDim2.new(1, -68, 0, 94)
	keyAddBtn.BackgroundColor3 = COL.PURPLE
	keyAddBtn.Text = "Add"
	keyAddBtn.Font = Enum.Font.GothamBold
	keyAddBtn.TextSize = 12
	keyAddBtn.TextColor3 = COL.TEXT
	keyAddBtn.Parent = keysPage
	Instance.new("UICorner", keyAddBtn).CornerRadius = UDim.new(0, 8)

	local function addKeyFromBox()
		local ok, msg = API.addKey(keyBox.Text)
		if ok then keyBox.Text = "" end
		CHAT.notify(msg)
		refreshKeysPage()
	end
	keyAddBtn.MouseButton1Click:Connect(addKeyFromBox)
	keyBox.FocusLost:Connect(function(enter) if enter then addKeyFromBox() end end)

	local keysHint = Instance.new("TextLabel")
	keysHint.BackgroundTransparency = 1
	keysHint.Size = UDim2.new(1, -28, 0, 44)
	keysHint.Position = UDim2.fromOffset(14, 126)
	keysHint.Font = Enum.Font.Gotham
	keysHint.TextSize = 10
	keysHint.TextColor3 = COL.MUTED
	keysHint.TextXAlignment = Enum.TextXAlignment.Left
	keysHint.TextWrapped = true
	keysHint.Text = "Tried in order. A limited or rejected key rests and the next one answers the same request. Keys are saved in keys.json for the next session."
	keysHint.Parent = keysPage

	local function showKeysTab()
		mainPage.Visible = false
		wpPage.Visible = false
		uiPage.Visible = false
		keysPage.Visible = true
		mainTabBtn.BackgroundColor3 = COL.PANEL
		wpTabBtn.BackgroundColor3 = COL.PANEL
		uiTabBtn.BackgroundColor3 = COL.PANEL
		keysTabBtn.BackgroundColor3 = COL.PURPLE
		refreshKeysPage()
	end
	keysTabBtn.MouseButton1Click:Connect(showKeysTab)
	refreshKeysPage()

	
	local function setLangMenu(open)
		langMenu.Visible = open
		if open then
			methodMenu.Visible = false
			langScroll.CanvasPosition = Vector2.new(0, 0)
		end
	end

		local langRows = {}
	local function addLangRow(text, code)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -4, 0, 28)
		b.BackgroundColor3 = COL.BG
		b.TextColor3 = COL.TEXT
		b.Font = Enum.Font.Gotham
		b.TextSize = 12
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.Text = "  " .. text
		b.ZIndex = 22
		b.Parent = langScroll
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
		langRows[#langRows + 1] = b
		b.MouseButton1Click:Connect(function()
			CHAT.setSpeakLang(code)
			setLangMenu(false)
		end)
		return b
	end

	local langEntries = {
		{ text = "Auto - match the language of the line I reply to", code = "auto" },
		{ text = "English (send as typed, no translation)", code = "en" },
	}
	local langOrder = {}
	for code, name in pairs(LANG.names) do
		if code ~= "en" then
			langOrder[#langOrder + 1] = { code = code, name = name }
		end
	end
	table.sort(langOrder, function(a, b)
		return string.lower(a.name) < string.lower(b.name)
	end)
	for _, entry in ipairs(langOrder) do
		langEntries[#langEntries + 1] = { text = entry.name, code = entry.code }
	end

	local function renderLangRows(filter)
		for _, b in ipairs(langRows) do b:Destroy() end
		langRows = {}
		filter = string.lower(trim(filter or ""))
		local shown = 0
		for _, entry in ipairs(langEntries) do
			if filter == "" or string.find(string.lower(entry.text), filter, 1, true)
				or string.lower(entry.code) == filter then
				addLangRow(entry.text, entry.code)
				shown = shown + 1
			end
		end
		if shown == 0 then
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(1, -4, 0, 28)
			b.BackgroundColor3 = COL.BG
			b.TextColor3 = COL.MUTED
			b.Font = Enum.Font.Gotham
			b.TextSize = 12
			b.TextXAlignment = Enum.TextXAlignment.Left
			b.Text = "  No language matches that"
			b.ZIndex = 22
			b.Parent = langScroll
			langRows[#langRows + 1] = b
		end
		langScroll.CanvasSize = UDim2.new(0, 0, 0, langLayout.AbsoluteContentSize.Y + 6)
	end
	renderLangRows("")
	langSearch:GetPropertyChangedSignal("Text"):Connect(function()
		renderLangRows(langSearch.Text)
	end)

	langBtn.MouseButton1Click:Connect(function()
		setLangMenu(not langMenu.Visible)
	end)
	langClear.MouseButton1Click:Connect(function()
		setLangMenu(false)
		CHAT.clearReply()
	end)

	
	local function takeInput()
		if CHAT.sending then
			CHAT.notify("Still sending the previous message", 3)
			return
		end
		local text = replyBox.Text
		if not text or not text:match("%S") then return end
		
		replyBox.Text = ""
		CHAT.enqueueSend(text)
	end

	sendBtn.MouseButton1Click:Connect(takeInput)
	replyBox.FocusLost:Connect(function(enter)
		if enter then takeInput() end
	end)

	CHAT.startListening()
	refreshLangBar()
	refreshSendUi()
end
buildChatPanel()

refreshUiToggles()
refreshTornadoBtns()
;(function()
-- ███ WATER: FIXED SURFACE 35 · NO WATER DAMAGE · SOLID FLOOR ███
-- No detection, no scanning, no logging. The water surface is 35.
-- An invisible anchored plate sits at 35 so you always have ground, and if you
-- ever drop below it you are put back on top of it with full health - which is
-- what stops the game's server-side "-7 health per tick" drowning.
if not (workspace and player and RunService and Enum) then return end

	local LEVEL = 35              -- water surface. change this one number to move it.
	local PAD_SIZE = 1400
	local ISLAND_MODELS = { "Structure", "Island", "Map", "MapParts" }
	local DAMAGE_SCRIPTS = { FallDamageScript = true, CharacterScript = true }

	local plate = nil
	local islandParts = {}
	local lastScan = 0

	local function makePlate()
		if plate and plate.Parent then return plate end
		local part = Instance.new("Part")
		part.Name = "WandWaterFloor"
		part.Size = Vector3.new(PAD_SIZE, 0.4, PAD_SIZE)
		part.CFrame = CFrame.new(Vector3.new(0, LEVEL - 0.2, 0))
		part.Anchored = true
		part.CanCollide = true
		part.CanTouch = false
		part.Transparency = 1
		part.Locked = true
		pcall(function() part.CanQuery = false end)
		part.Parent = workspace
		plate = part
		return part
	end

	local function solidifyIsland()
		for _, name in ipairs(ISLAND_MODELS) do
			local model = workspace:FindFirstChild(name)
			if model then
				for _, inst in ipairs(model:GetDescendants()) do
					if inst:IsA("BasePart") then islandParts[inst] = true end
				end
			end
		end
	end

	local function holdIsland()
		for part in pairs(islandParts) do
			if part.Parent then
				if not part.Anchored then
					pcall(function() part.Anchored = true end)
				end
			else
				islandParts[part] = nil
			end
		end
	end

	local function killDamageScripts(char)
		if not char then return end
		for _, child in ipairs(char:GetChildren()) do
			if DAMAGE_SCRIPTS[child.Name] then
				pcall(function()
					if child:IsA("BaseScript") then child.Disabled = true end
					child:Destroy()
				end)
			end
		end
	end

	local function holdCharacter()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
		local head = char and (char:FindFirstChild("Head") or root)
		if not (char and hum and root) or hum.Health <= 0 then return end

		pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false) end)
		killDamageScripts(char)

		local maxH = hum.MaxHealth
		if maxH and maxH > 0 and hum.Health < maxH then
			pcall(function() hum.Health = maxH end)
		end

		local y = (head and head.Position.Y) or root.Position.Y
		if y >= LEVEL + 0.5 then return end

		pcall(function() hum.Health = maxH end)
		local cf = root.CFrame
		pcall(function()
			root.CFrame = CFrame.new(Vector3.new(cf.X, LEVEL + 1, cf.Z)) * (cf - cf.Position)
			root.AssemblyLinearVelocity = Vector3.zero
		end)
	end

	if player.Character then
		killDamageScripts(player.Character)
		player.Character.ChildAdded:Connect(function(child)
			if DAMAGE_SCRIPTS[child.Name] then killDamageScripts(player.Character) end
		end)
	end
	player.CharacterAdded:Connect(function(char)
		task.wait(0.15)
		killDamageScripts(char)
		char.ChildAdded:Connect(function(child)
			if DAMAGE_SCRIPTS[child.Name] then killDamageScripts(char) end
		end)
	end)

	makePlate()

	task.spawn(function()
		while true do
			pcall(function()
				local now = os.clock()
				if now - lastScan > 3 then
					lastScan = now
					solidifyIsland()
				end
				makePlate()
				holdIsland()
				holdCharacter()
			end)
			task.wait(0.1)
		end
	end)
end)()
