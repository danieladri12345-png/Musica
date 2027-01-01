repeat task.wait() until game:IsLoaded()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TS = game:GetService("TweenService")
local HS = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stats = game:GetService("Stats")
local SoundService = game:GetService("SoundService")

local LP = Players.LocalPlayer

-- ============================================================
-- AUTO SAVE / LOAD CONFIG
-- ============================================================
local CONFIG_FILE = "FluxDuelsHub_Config.json"

local Config = {
    mode = "V3", -- V1 (90%) | V2 (80%) | V3 (90%, <=14 studs)
    guiScale = 1.0,
    antiBatMode = "V2", -- V1 | V2
    pingEnabled = true,
    showTrail = true,
    showBillboard = true,
    isLocked = true,
    showHelpCombo = true,
    showHelpNine = true,
    -- La desconexión requiere elegir "Salida auto." en Ajustes.
    antiLogger = {enabled = true, mode = 1, autoExit = false},
    hubKeybind = "RightShift",
    antiBatKeybind = "B",
    musicMuteKeybind = "M",
    pos = nil
}

local function keyNameToEnum(name, fallback)
    if type(name) == "string" then
        local ok, key = pcall(function() return Enum.KeyCode[name] end)
        if ok and key then return key end
    end
    return fallback
end

local function loadConfig()
    pcall(function()
        if isfile and readfile and isfile(CONFIG_FILE) then
            local raw = readfile(CONFIG_FILE)
            local decoded = HS:JSONDecode(raw)
            if type(decoded) == "table" then
                if decoded.mode == "V1" or decoded.mode == "V2" or decoded.mode == "V3" then
                    Config.mode = decoded.mode
                end
                if type(decoded.guiScale) == "number" then
                    Config.guiScale = math.clamp(decoded.guiScale, 0.5, 1.0)
                end
                if decoded.antiBatMode == "V1" or decoded.antiBatMode == "V2" then
                    Config.antiBatMode = decoded.antiBatMode
                end
                if type(decoded.pingEnabled) == "boolean" then Config.pingEnabled = decoded.pingEnabled end
                if type(decoded.showTrail) == "boolean" then Config.showTrail = decoded.showTrail end
                if type(decoded.showBillboard) == "boolean" then Config.showBillboard = decoded.showBillboard end
                if type(decoded.isLocked) == "boolean" then Config.isLocked = decoded.isLocked end
                if type(decoded.showHelpCombo) == "boolean" then Config.showHelpCombo = decoded.showHelpCombo end
                if type(decoded.showHelpNine) == "boolean" then Config.showHelpNine = decoded.showHelpNine end
                local al = decoded.antiLogger
                if type(al) == "table" then
                    if type(al.enabled) == "boolean" then Config.antiLogger.enabled = al.enabled end
                    if type(al.autoExit) == "boolean" then Config.antiLogger.autoExit = al.autoExit end
                    if al.mode == 1 or al.mode == 2 or al.mode == 3 then Config.antiLogger.mode = al.mode end
                end
                if type(decoded.hubKeybind) == "string" and keyNameToEnum(decoded.hubKeybind, nil) then
                    Config.hubKeybind = decoded.hubKeybind
                end
                if type(decoded.antiBatKeybind) == "string" and keyNameToEnum(decoded.antiBatKeybind, nil) then
                    Config.antiBatKeybind = decoded.antiBatKeybind
                end
                if type(decoded.musicMuteKeybind) == "string" and keyNameToEnum(decoded.musicMuteKeybind, nil) then
                    Config.musicMuteKeybind = decoded.musicMuteKeybind
                end
                local function validCoord(n) return type(n) == "number" and math.abs(n) < 100000 end
                if type(decoded.pos) == "table" and validCoord(decoded.pos.xs) and validCoord(decoded.pos.xo)
                    and validCoord(decoded.pos.ys) and validCoord(decoded.pos.yo) then
                    Config.pos = decoded.pos
                end
            end
        end
    end)
end

local function saveConfig()
    if type(writefile) ~= "function" then return false end
    local ok, result = pcall(function()
        return writefile(CONFIG_FILE, HS:JSONEncode(Config))
    end)
    return ok and result ~= false
end

loadConfig()

-- ============================================================
-- PALETA DE COLORES + SONIDOS UI
-- ============================================================
local COLORS = {
    Bg = Color3.fromRGB(11, 8, 20),
    BgPanel = Color3.fromRGB(15, 10, 28),
    BgSecondary = Color3.fromRGB(24, 16, 44),
    BgCard = Color3.fromRGB(21, 14, 38),
    Accent = Color3.fromRGB(170, 75, 245),
    AccentBright = Color3.fromRGB(215, 160, 255),
    AccentDark = Color3.fromRGB(88, 38, 138),
    TextMain = Color3.fromRGB(250, 244, 255),
    TextMuted = Color3.fromRGB(172, 150, 210),
    Off = Color3.fromRGB(34, 24, 54),
    On = Color3.fromRGB(155, 65, 235),
    Success = Color3.fromRGB(120, 255, 180)
}

local function tween(obj, info, props)
    local ok, t = pcall(function()
        local tw = TS:Create(obj, info, props)
        tw:Play()
        return tw
    end)
    return ok and t or nil
end

local function playUISound(soundId, volume, pitch)
    pcall(function()
        local s = Instance.new("Sound")
        s.SoundId = soundId
        s.Volume = volume or 0.45
        s.PlaybackSpeed = pitch or 1
        s.Parent = SoundService
        s:Play()
        s.Ended:Connect(function() s:Destroy() end)
        task.delay(2, function() if s and s.Parent then s:Destroy() end end)
    end)
end

local function playOpenSound() playUISound("rbxassetid://6895079853", 0.45, 1.15) end
local function playCloseSound() playUISound("rbxassetid://6895079853", 0.35, 0.85) end
local function playClickSound() playUISound("rbxassetid://6895079853", 0.25, 1.45) end

-- ============================================================
-- VARIABLES PRINCIPALES (AUTO STEAL V1 / V2 / V3)
-- ============================================================
local Steal = {
    AutoStealEnabled = false,
    StealRadius = 61,
    V3TriggerRadius = 14,
    StealDuration = 1.3,
    Data = {}
}

local isStealing = false
local autoGrabStopRadius = 9
local autoGrabStopTime = 0.96
local V1_STOP_PERCENT = 90
local V2_STOP_RATIO = 0.80
local V3_STOP_RATIO = 0.90

local Conns = { autoSteal = nil, pingTracker = nil }

local progressFill = nil
local progressKnob = nil
local progressPct = nil
local statusLbl = nil

local currentMode = Config.mode
local onAutoStealChanged = nil

local function updateProgressVisuals(ratio, statusText)
    ratio = math.clamp(ratio or 0, 0, 1)
    if progressFill then progressFill.Size = UDim2.new(ratio, 0, 1, 0) end
    if progressKnob then progressKnob.Position = UDim2.new(ratio, 0, 0.5, 0) end
    if progressPct then progressPct.Text = math.floor(ratio * 100) .. "%" end
    if statusLbl and statusText then statusLbl.Text = statusText end
end

-- ============================================================
-- MÓDULO ANTI-BAT (V1 | V2)
-- ============================================================
local antiBatEnabled = false
local antiBatMode = Config.antiBatMode -- "V1" o "V2"
local AntiBat = { Connection = nil, RagdollConn = nil }
local onAntiBatChanged = nil

local function stopAntiRagdoll()
    if AntiBat.RagdollConn then
        AntiBat.RagdollConn:Disconnect()
        AntiBat.RagdollConn = nil
    end
end

local function startAntiRagdoll(isV2)
    stopAntiRagdoll()
    AntiBat.RagdollConn = RunService.Heartbeat:Connect(function()
        local char = LP.Character
        if not char then return end
        local hum2 = char:FindFirstChildOfClass("Humanoid")
        local root = char:FindFirstChild("HumanoidRootPart")
        if hum2 then
            local st = hum2:GetState()
            if st == Enum.HumanoidStateType.Physics or st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.FallingDown then
                hum2:ChangeState(Enum.HumanoidStateType.Running)
                if workspace.CurrentCamera then
                    workspace.CurrentCamera.CameraSubject = hum2
                end
                pcall(function()
                    local pm = LP.PlayerScripts:FindFirstChild("PlayerModule")
                    if pm then require(pm:FindFirstChild("ControlModule")):Enable() end
                end)
                if root then
                    root.Velocity = isV2 and Vector3.new(-30, 0, 0) or Vector3.new(0, 0, 0)
                    root.RotVelocity = Vector3.new(0, 0, 0)
                end
            end
        end
        for _, obj in ipairs(char:GetDescendants()) do
            if obj:IsA("Motor6D") and not obj.Enabled then
                obj.Enabled = true
            end
        end
    end)
end

local function stopAntiBat()
    antiBatEnabled = false
    if AntiBat.Connection then
        AntiBat.Connection:Disconnect()
        AntiBat.Connection = nil
    end
    stopAntiRagdoll()
end

local function startAntiBat()
    stopAntiBat()
    antiBatEnabled = true

    if antiBatMode == "V2" then
        startAntiRagdoll(true)
        AntiBat.Connection = RunService.Heartbeat:Connect(function()
            if not antiBatEnabled then return end
            local char = LP.Character
            if not char then return end
            local root = char:FindFirstChild("HumanoidRootPart")
            if not root or not root.Parent then return end

            local origXZ = Vector3.new(root.Velocity.X, 0, root.Velocity.Z)
            root.Velocity = Vector3.new(9999, root.Velocity.Y, 9999)
            RunService.RenderStepped:Wait()
            if root and root.Parent then
                root.Velocity = Vector3.new(origXZ.X, root.Velocity.Y, origXZ.Z)
            end
        end)
    else
        startAntiRagdoll(false)
        AntiBat.Connection = RunService.Heartbeat:Connect(function()
            if not antiBatEnabled then return end
            local char = LP.Character
            if not char then return end
            local root = char:FindFirstChild("HumanoidRootPart")
            if not root or not root.Parent then return end

            local origXZ = Vector3.new(root.Velocity.X, 0, root.Velocity.Z)
            root.Velocity = Vector3.new(1000, root.Velocity.Y, 1000)
            RunService.RenderStepped:Wait()
            if root and root.Parent then
                root.Velocity = Vector3.new(origXZ.X, root.Velocity.Y, origXZ.Z)
            end
        end)
    end
end

local function setAntiBatState(state)
    if state then startAntiBat() else stopAntiBat() end
    if onAntiBatChanged then onAntiBatChanged(antiBatEnabled) end
end

LP.CharacterAdded:Connect(function()
    task.wait(0.3)
    if antiBatEnabled then startAntiBat() end
end)

-- ============================================================
-- MÓDULO NINE DUELS (CARGA BAJO DEMANDA)
-- ============================================================
local nineDuelsLoaded = false
local nineDuelsActive = false
local onNineDuelsChanged = nil

local function executeNineDuels()
    nineDuelsLoaded = true
    nineDuelsActive = true
    if onNineDuelsChanged then onNineDuelsChanged(true) end
    task.spawn(function()
        local ok, err = pcall(function()
            loadstring(game:HttpGet("https://orrxl4-protector.com/api/raw?id=bxga5t16"))()
        end)
        if not ok then
            warn("[Nine DUELS] Error al ejecutar: " .. tostring(err))
        end
    end)
end

local function setNineDuelsEnabled(state)
    nineDuelsActive = state == true
    if onNineDuelsChanged then onNineDuelsChanged(nineDuelsActive) end
    if nineDuelsActive then
        executeNineDuels()
    end
end

-- ============================================================
-- MÓDULO REPRODUCTOR DE MÚSICA (CARGA BAJO DEMANDA + MUTE KEYBIND)
-- ============================================================
local MUSIC_PLAYER_SOURCE = [=====[--[[
    ⚡ FLUX MUSIC PLAYER // V7.2
    Rebranded & Polished Edition: FLUX MUSIC PLAYER
    Based on the full V2 source and original player code.
    Warning: volume >3 requests explicit confirmation, maximum 10.
    Custom playlists: ordered, editable, locally stored in PlaylistsV3.json.
    Run in a fresh Roblox session; not executable in plain Lua.
]]

getgenv().YMP = getgenv().YMP or false

if getgenv().YMP_V6_READY and getgenv().YMP_GUI and getgenv().YMP_GUI.Parent then
	getgenv().YMP_GUI.Enabled = true
	return
end
-- Remove an unfinished GUI when restarting after an earlier error.
if getgenv().YMP_GUI and getgenv().YMP_GUI.Parent then
	pcall(function() getgenv().YMP_GUI:Destroy() end)
end
getgenv().YMP_V6_READY = false

getgenv().YMP = true
task.wait(0.5)

local fn = cloneref or function(arg)
	return arg
end

local tweenInfo = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local tweenInfo2 = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local tbl = { Ordem = "relevance", Data = "any", Duracao = "any", Pagina = 1 }
local tweenInfo3 = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ordem = "relevance"
local data = "any"
local duracao = "any"
local tbl2 = { "relevance", "view" }
local tbl3 = { "any", "hours", "today", "week", "month", "year" }
local tbl4 = { "any", "short", "medium", "long" }
local tbl5 = {}
local tbl6 = {}
local tbl7 = {}
local tbl8 = {}
local tbl9 = {}
local tbl10 = {}
local tbl11 = {}
local v = fn(game:GetService("CoreGui"))
local v2 = fn(game:GetService("StarterGui"))
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "FLUX_MUSIC_PLAYER"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = v
getgenv().YMP_GUI = screenGui
HttpService = fn(game:GetService("HttpService"))
local v3 = fn(game:GetService("Lighting"))
local v4 = fn(game:GetService("Players"))
local userId = v4.LocalPlayer.UserId
local str = v4.LocalPlayer.LocaleId:lower()
local v5 = fn(game:GetService("LogService"))
local v6 = fn(game:GetService("TweenService"))
fn(Instance.new("Sound"))
local v7 = fn(game:GetService("SoundService"))
local v8 = fn(game:GetService("Workspace"))
fn(game:GetService("RunService"))
fn(game:GetService("TextService"))
local v9 = fn(game:GetService("UserInputService"))
local currentCamera = v8.CurrentCamera
local flag = false
local flag2 = false
local screenGui2 = nil
local n = 1
local str2 = "Todos"
local flag3 = false
local flag4 = false
local n2 = 0
local v10 = nil
local tweenInfo4 = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local tweenInfo5 = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local tweenInfo6 = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local flag5 = true
local flag6 = false
local str3 = "https://ymp-api.ddns.net"
local websocket_ = WebSocket or websocket or Websocket or syn and syn.websocket or nil
local flag7 = false
local flag8 = false
local str4 = "Auto"
local v11 = nil
local flag9 = false
local v12 = nil
local udim2 = nil
local flag10 = false
local flag11 = false
local flag12 = false
local flag13 = false
local tween = nil
local n3 = 0
local text = nil
local flag14 = false
local layoutOrder = 0
local udim22 = UDim2.new(0, 4, 0, 4)
local udim23 = UDim2.new(0, 4, 1, 4)
local flag15 = true
local tween2 = nil
local v13 = nil
local tween3 = nil
local flag16 = false
local flag17 = false
local request_ = request or http_request or syn_request or syn and syn.request or http and http.request or fluxus and fluxus.request or getgenv and getgenv().request
local requestAsync

if request_ then
	requestAsync = request_
else
	requestAsync = http and http.request_async
end

local writeClipboard = setclipboard or toclipboard or syn and syn.write_clipboard
local setclipboard_

if writeClipboard then
	setclipboard_ = writeClipboard
else
	setclipboard_ = fluxus and fluxus.setclipboard
end

local gethwid_ = gethwid and gethwid()

if not gethwid_ then
	gethwid_ = syn and syn.gethwid and syn.gethwid()
end

gethwid_ = gethwid_ or fluxus and fluxus.gethwid and fluxus.gethwid()
local hwid

if gethwid_ then
	hwid = gethwid_
else
	hwid = getgenv and getgenv().hwid
end

local v14 = hwid or userId
local flag18 = typeof(clonefunction) == "function" and clonefunction or nil
local v15 = flag18 and flag18(pcall) or pcall
local v16 = flag18 and flag18(typeof) or typeof

CheckRequest = function()
	local v17 = v15(function()
		return ishooked
	end) and ishooked or nil

	local v18 = v15(function()
		return restorefunction
	end) and restorefunction or nil

	if v16(v18) == "function" and v16(v17) == "function" then
		local v19, v20 = v15(v17, v17)

		if v19 and v20 then
			v15(v18, v17)
		end
	end

	if v16(v17) == "function" then
		local v19, v20 = v15(v17, requestAsync)
		if v19 and v20 then
			return false
		end
		local v21, v22 = v15(v17, game.HttpGet)
		if v21 and v22 then
			return false
		end
	end

	return true
end

if not CheckRequest() then
	return
end

local ok, result = pcall(game.HttpGet, game, "https://raw.githubusercontent.com/Dan41/Roblox-Scripts/refs/heads/main/Youtube%20Music%20Player/Versao")

-- YMP V3: Preserve local interface and playlists even when an upstream version is published.
-- Connection loss must not prevent the local GUI from opening.
if not CheckRequest() then
	getgenv().YMP = false
	return
end

local str5 = (ok and type(result) == "string" and result:gsub("%s+", ""):gsub("[^%w.]", "")) or "8.5"
if str5 == "off" then
	getgenv().YMP = false
	return
end
-- The upstream update redirect is intentionally disabled. All v8.5 features
-- still run from the complete local source beneath this header.

local ok2, result2 = pcall(function()
	return game:HttpGet("https://raw.githubusercontent.com/Dan41/Roblox-Scripts/refs/heads/main/Youtube%20Music%20Player/Notifications")
end)

if ok2 then
	local ok3, result3 = pcall(function()
		return HttpService:JSONDecode(result2)
	end)

	if ok3 and result3 then
		local str6 = (result3.title or ""):gsub("%s+", "")
		local str7 = (result3.text or ""):gsub("%s+", "")

		if str6 ~= "" or str7 ~= "" then
			v2:SetCore("SendNotification", {
				Title = result3.title or "Empty",
				Text = result3.text or "Empty",
				Icon = "rbxassetid://83758613781843",
				Duration = 10,
			})

			task.wait(5)
		end
	end
end

-- V6 intro: animated loading scene, preserving the original startup logic.
local v3SplashCard = nil
Carregar = function()
    if not flag then
        flag = true
        flag2 = true
        screenGui2 = Instance.new("ScreenGui")
        screenGui2.Name = "FluxMusicIntro"
        screenGui2.IgnoreGuiInset = true
        screenGui2.ResetOnSpawn = false
        screenGui2.DisplayOrder = 1000
        screenGui2.Parent = v
        local TS = game:GetService("TweenService")
        local function tween(obj, goal, duration, style)
            local t = TS:Create(obj, TweenInfo.new(duration, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), goal)
            t:Play()
            return t
        end
        local function corner(obj, radius)
            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(0, radius)
            c.Parent = obj
        end
        local backdrop = Instance.new("Frame")
        backdrop.Name = "DarkBackdrop"
        backdrop.Size = UDim2.fromScale(1, 1)
        backdrop.BackgroundColor3 = Color3.fromRGB(7, 9, 17)
        backdrop.BorderSizePixel = 0
        backdrop.Parent = screenGui2
        local bgGradient = Instance.new("UIGradient")
        bgGradient.Color = ColorSequence.new(Color3.fromRGB(6, 8, 18), Color3.fromRGB(29, 18, 45))
        bgGradient.Rotation = 33
        bgGradient.Parent = backdrop
        local glow = Instance.new("Frame")
        glow.Name = "AmbientGlow"
        glow.AnchorPoint = Vector2.new(0.5, 0.5)
        glow.Position = UDim2.fromScale(0.5, 0.46)
        glow.Size = UDim2.fromOffset(335, 260)
        glow.BackgroundColor3 = Color3.fromRGB(108, 55, 186)
        glow.BackgroundTransparency = 0.80
        glow.BorderSizePixel = 0
        glow.Parent = backdrop
        corner(glow, 120)
        local card = Instance.new("Frame")
        card.Name = "YMPV3IntroCard"
        card.AnchorPoint = Vector2.new(0.5, 0.5)
        card.Position = UDim2.fromScale(0.5, 0.56)
        card.Size = UDim2.fromOffset(300, 155)
        card.BackgroundColor3 = Color3.fromRGB(20, 23, 40)
        card.BorderSizePixel = 0
        card.Parent = backdrop
        corner(card, 20)
        local line = Instance.new("UIStroke")
        line.Color = Color3.fromRGB(132, 100, 231)
        line.Thickness = 1.5
        line.Transparency = 0.17
        line.Parent = card
        v3SplashCard = card
        local scale = Instance.new("UIScale")
        scale.Name = "ResponsiveSplash"
        scale.Scale = 1
        scale.Parent = card
        local function splashSize()
            local camera = workspace.CurrentCamera
            local vp = camera and camera.ViewportSize or Vector2.new(800, 600)
            scale.Scale = math.clamp(math.min((vp.X - 32) / 362, (vp.Y - 50) / 208), 0.55, 1)
        end
        splashSize()
        if workspace.CurrentCamera then
            workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(splashSize)
        end
        local brand = Instance.new("TextLabel")
        brand.Name = "Brand"
        brand.Position = UDim2.fromOffset(22, 16)
        brand.Size = UDim2.fromOffset(320, 26)
        brand.RichText = true
        brand.BackgroundTransparency = 1
        brand.Text = "⚡ <b>FLUX</b> <font color=\"rgb(0,212,255)\">MUSIC PLAYER</font>"
        brand.TextXAlignment = Enum.TextXAlignment.Left
        brand.TextColor3 = Color3.fromRGB(244, 242, 255)
        brand.Font = Enum.Font.GothamBold
        brand.TextSize = 20
        brand.Parent = card
        local subtitle = Instance.new("TextLabel")
        subtitle.Position = UDim2.fromOffset(22, 46)
        subtitle.Size = UDim2.fromOffset(305, 21)
        subtitle.BackgroundTransparency = 1
        subtitle.Text = "FLUX AUDIO STUDIO  •  V7.2"
        subtitle.TextColor3 = Color3.fromRGB(184, 172, 219)
        subtitle.TextXAlignment = Enum.TextXAlignment.Left
        subtitle.Font = Enum.Font.GothamSemibold
        subtitle.TextSize = 12
        subtitle.Parent = card
        local status = Instance.new("TextLabel")
        status.Position = UDim2.fromOffset(22, 111)
        status.Size = UDim2.fromOffset(310, 19)
        status.BackgroundTransparency = 1
        status.Text = "Preparando reproductor y biblioteca..."
        status.TextColor3 = Color3.fromRGB(174, 186, 210)
        status.Font = Enum.Font.Gotham
        status.TextSize = 11
        status.TextXAlignment = Enum.TextXAlignment.Left
        status.Parent = card
        local track = Instance.new("Frame")
        track.Position = UDim2.fromOffset(22, 146)
        track.Size = UDim2.fromOffset(318, 5)
        track.BackgroundColor3 = Color3.fromRGB(53, 55, 84)
        track.BorderSizePixel = 0
        track.ClipsDescendants = true
        track.Parent = card
        corner(track, 4)
        local activity = Instance.new("Frame")
        activity.Name = "MovingBeam"
        activity.Size = UDim2.fromScale(0.34, 1)
        activity.BackgroundColor3 = Color3.fromRGB(167, 108, 247)
        activity.BorderSizePixel = 0
        activity.Parent = track
        corner(activity, 4)
        local bars = {}
        for i=1,7 do
            local bar = Instance.new("Frame")
            bar.Name = "AudioBar"..i
            bar.Position = UDim2.fromOffset(24 + (i-1)*17, 91)
            bar.AnchorPoint = Vector2.new(0, 0.5)
            bar.Size = UDim2.fromOffset(8, 8 + (i%3)*8)
            bar.BackgroundColor3 = Color3.fromRGB(164, 105, 236)
            bar.BorderSizePixel = 0
            bar.Parent = card
            corner(bar, 4)
            bars[i] = bar
        end
        tween(card, {Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(362, 185)}, 0.48, Enum.EasingStyle.Back)
        tween(glow, {Size = UDim2.fromOffset(520, 390), BackgroundTransparency = 0.91}, 0.95)
        task.spawn(function()
            while flag2 and activity.Parent do
                activity.Position = UDim2.fromScale(-0.34, 0)
                local t = tween(activity, {Position = UDim2.fromScale(1, 0)}, 1.25, Enum.EasingStyle.Sine)
                t.Completed:Wait()
                task.wait(0.08)
            end
        end)
        task.spawn(function()
            while flag2 and card.Parent do
                for _, bar in ipairs(bars) do
                    tween(bar, {Size = UDim2.fromOffset(8, 7 + math.random(0, 21))}, 0.28, Enum.EasingStyle.Sine)
                end
                task.wait(0.31)
            end
        end)
    else
        flag = false
        flag2 = false
        if screenGui2 and screenGui2.Parent then
            local oldGui = screenGui2
            screenGui2 = nil
            local card = v3SplashCard
            if card and card.Parent then
                local endTween = v6:Create(card, TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
                    Position = UDim2.fromScale(0.5, -0.3), BackgroundTransparency = 1,
                })
                endTween:Play()
                endTween.Completed:Connect(function()
                    if oldGui and oldGui.Parent then oldGui:Destroy() end
                end)
            else
                oldGui:Destroy()
            end
            v3SplashCard = nil
        end
    end
end

Carregar()

Traducao = {
	Sucesso = "Success",
	Erro = "Error",
	Imcompativel = "Your executor does not have support",
	Navegacao = "Navigation",
	Player = "Media Player",
	Add = "Add New",
	Equalizador = "Audio adjustment",
	Welcome = "Welcome",
	Dev = "Creator",
	Hey = "Hey you!",
	Play = "Play a song for me",
	Volume = "Volume",
	Freque = "Sound frequencies",
	Efeitos = "Sound effects",
	Graves = "Bass",
	Medios = "Mids",
	Agudos = "Treble",
	Nenhum = "None",
	Todos = "All",
	Musicas = "Musics",
	Favoritos = "Favorites",
	Favoritado = "Added to favorites",
	Desfavoritado = "Removed from favorites",
	Excluido = "Content deleted",
	Vazio = "Empty",
	VazioTexto = "There is nothing in this category at the moment",
	Search = "Search",
	Pesquisar = "Search for a YouTube title or link",
	Pesquisar2 = "Search for a YouTube title or link, or a Roblox ID",
	PesquiseTitle = "Start a search",
	PesquiseText = "We'll do our best to find your video or music",
	PesquiseTextPL = "We'll search through your entire playlist",
	SemResutadoTitle = "No results",
	SemResutadoText = "We checked everywhere possible, but we couldn't find any results for that search",
	SemResutadoTextPL = "We didn't find any results for that search in your playlist",
	LocalTitle = "Local Audios",
	LocalText = "There's nothing here yet, Add new audio files to the 'Local Audio' folder of the script",
	EscolhaFor = "Select the desired format",
	Musica = "Music",
	Cancelar = "Cancel",
	De = "By",
	In = "In",
	ErroCrackTitle = "Request denied",
	ErroCrackText = "It appears you do not have a valid Premium key",
	ErroTitle = "Something went wrong",
	ErroText = "There was an instability on our servers or in your internet connection, Please try again",
	Aguarde = "Please wait",
	Dados = "We are obtaining data from your file",
	MaisUmPauco = "Almost ready",
	Baixando = "We are downloading your file to add it to your playlist",
	Baixado = "Download complete!",
	Terminou = "Everything went well, and it's already been added to your playlist",
	Priv1 = "Download and play videos",
	Priv2 = "Advanced search",
	PP = "Premium Privilege",
	SobrePri1 = "You will be able to download and watch any YouTube video",
	SobrePri2 = "Have an advanced search that includes search filters and more pages of results",
	SobrePri3 = "You can use MiniPlayer to watch videos or control music on a small floating window",
	SobrePri4 = "Add and listen to any audio from the Roblox library",
	SobrePri5 = "You will be able to interact in Global Chat and converse with other YouTube Music Player users in real time",
	SobrePri6 = "The floating button will have a stylish yellow look!",
	Key = "Enter the Premium key here",
	Link = "Get a free key",
	Robux = "Buy a key with Robux",
	KeyInvalida = "The key you provided is invalid or has expired!",
	KeyErro = "An error occurred while validating your key, Please try again in a few seconds",
	JaTemKey = "It seems to me that you already have a registered key",
	LinkCopiado = "Link copied!",
	Navegador = "Paste the link into your browser to get the key",
	TooMany = "Too many requests",
	RateLi = "You are making too many requests, Wait a few seconds and try again!",
	KeyError = "An error occurred in the key system, Please try again",
	OpcaoBloqueadaTitle = "Option blocked",
	OpcaoBloqueadaText = "Get a Premium key to use this!",
	NenhumaMidia = "No valid tracks found in your playlist's current category!",
	PlayMode = "Playback mode",
	Auto = "Auto-skip: The next track from the current category in your playlist will be selected automatically",
	Repetir = "Repeat: The current track you are listening to will be repeated on a loop",
	Random = "Random: The system will randomly select a track from the current category of your playlist",
	PlayModeRepetir = "No valid tracks found in your playlist's current category, Repeating...",
	DownloadFazendo = "Wait for the system to finish loading the images",
	RecursoTi = "Resource unavailable",
	RecursoTe = "The main equalizer options are not compatible with video",
	RsetadoEqua = "All the changes you made to the equalizer have been removed!",
	NaoPodePagina = "You cannot change pages at the moment",
	NaoPodeFiltro = "Do a search before applying filters!",
	Processando = "Processing...",
	Filter = "Search filters",
	Order = "Order:",
	UploaDate = "Upload Date:",
	Duration = "Duration:",
	AplicarF = "Apply filters",
	RemoverF = "Remove filters",
	Relevance = "Relevance",
	View = "Most viewed",
	Any = "Any",
	Hours = "Last hours",
	Today = "Today",
	Week = "This week",
	Month = "This month",
	Year = "This year",
	Short = "Short(less than 4 minutes)",
	Long = "Long(more than 20 minutes)",
	Medium = "Medium(4 to 20 minutes)",
	JaTemRoblox = "You already have this Roblox ID in your playlist!",
	JaTemMusica = "You already have this song in your playlist!",
	JaTemVideo = "You already have this video in your playlist!",
	FiltrosRemovidos = "All applied filters have been removed!",
	FiltrosJaPadrao = "All filters are already defined by default!",
	Privado = "This audio has been set to private or deleted, It cannot be played",
	VocePremium = "Validated Key",
	Keyless = "Global Chat keyless",
	KeylessOn = "Keyless mode is enabled, Global chat is now unlocked!",
	KeylessOff = "Keyless mode has been disabled, Global Chat is blocked!",
	VocePremiumTexto = "Your Premium has been successfully activated, Enjoy your privileges!",
	Respeito = "Follow the rules to avoid being banned",
	RegrasTi = "Chat Rules",
	Regras = "No insults, No racism, No inappropriate or malicious content, No spam, No suspicious links",
	Sistema = "System",
	EnvieGc = "Write something...",
	GcKey = "Get a premium key to send messages in global chat",
	GcBan = "You have been banned from Global Chat, You can appeal on Discord using your ID:",
	GcUnban = "You have been unbanned from global chat, Behave yourself to avoid being banned again!",
	Banido = "You have been banned",
	Desbanido = "You have been unbanned",
	ExploitIcomGC = "Your executor does not support Global Chat!",
	TraducaoSystem = "Translation",
	TraduOn = "The Global Chat translation system has been enabled",
	TraduOff = "The Global Chat translation system has been disabled",
	TextoCopiado = "Copied message",
	Mutado = "Sounds Removed",
	Desmutado = "Sounds Restored",
	SobreMute = "All game sounds have been removed",
	SobreUnmute = "All the game sounds have been restored",
	AvisoReport1 = "Report Notice — You are about to report the user",
	AvisoReport2 = "on Global Chat, Are you sure you want to continue? False reports that do not involve an actual rule violation may result in a ban.",
	ReportSucesso = "Report sent!",
	ReportSucesso2 = "Your report has been submitted to our staff team, We will review it and take the necessary actions",
	MotivoReport = "Enter the reason for the report here",
	ReportErro = "Report Error",
	ReportErro1 = "For security reasons, you must have a valid Premium key to submit reports",
	ReportErro2 = "The reported message could not be found, Are you attempting to submit a false report?",
	ReportErro3 = "An error occurred while processing the report, Please try again",
	ReportErro4 = "You can only submit new reports every 2 minutes",
	ReportErro5 = "Are you seriously trying to report yourself?",
	ReportErro6 = "You have already reported this message",
	ReportErro7 = "This message has already been reported by another user",
	ReportErro8 = "You are banned and cannot submit reports",
	ReportErro10 = "Write a reason in your report!",
	ReportErro11 = "The reason must be a minimum of 10 characters and a maximum of 200 characters",
	Aviso = "Warning",
	FecharAviso = "Close warn",
	MsgMod = "Message from the moderator:",
	Tutorial = "The link has been copied successfully — Paste it into your browser for instructions on how to resolve download errors",
	Tentando = "Trying Again",
	TentandoTexto = "We will try downloading again",
	GCmudo = "Global Chat muted",
	GCmudoTexto = "New messages will not be notified via the floating button",
	GCunmudo = "Global Chat unmuted",
	GCunmudoTexto = "You will be notified of each new message",
	MidiaErro = "Error loading media",
	MidiaErroMsg = "Could not load: Unsupported executor or corrupted file",
}

pcall(function()
	if str == "en-us" or not Traducao then
		return
	end
	local str6 = str:sub(1, 2)
	local tbl12 = {}
	local tbl13 = {}
	local n4 = 0

	for k, v17 in pairs(Traducao) do
		n4 += 1
		tbl12[n4] = k
		tbl13[n4] = v17
	end

	local str7 = table.concat(tbl13, " || ")

	local ok3, result3 = pcall(function()
		return game:HttpGet("https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=" .. str6 .. "&dt=t&q=" .. HttpService:UrlEncode(str7))
	end)

	if ok3 and result3 then
		local data2 = HttpService:JSONDecode(result3)
		local v17 = data2 and data2[1]
		local str8 = ""

		if v17 then
			for _, v18 in ipairs(data2[1]) do
				str8 ..= v18[1] or ""
			end
		end

		local parts = str8:split("||")

		for i = 1, n4 do
			local v18 = parts[i]

			if v18 then
				Traducao[tbl12[i]] = v18:match("^%s*(.-)%s*$")
			end
		end
	end
end)

TraduzirMsg = function(arg)
	local str6 = (str or "en"):sub(1, 2)

	local ok3, result3 = pcall(function()
		local response = game:HttpGet("https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=" .. str6 .. "&dt=t&q=" .. HttpService:UrlEncode(arg))
		local data2 = HttpService:JSONDecode(response)

		if data2 and data2[1] then
			if data2[2] == str6 then
				return arg
			end
			local tbl12 = {}

			for _, v17 in ipairs(data2[1]) do
				table.insert(tbl12, v17[1] or "")
			end

			return table.concat(tbl12):match("^%s*(.-)%s*$")
		end

		return arg
	end)

	arg = ok3 and result3 or arg
	return arg
end

local sound = Instance.new("Sound")
sound.Looped = false
sound.Parent = v7

local function fn2(arg)
	sound.SoundId = "rbxassetid://" .. arg
	sound:Play()
end

local function fn3(text2, text3, arg, arg2)
	if type(text2) ~= "string" then
		local v17 = tostring
		text2 = text2 or ""
		text2 = v17(text2)
	end

	if type(text3) ~= "string" then
		local v17 = tostring
		text3 = text3 or ""
		text3 = v17(text3)
	end

	if type(arg) ~= "number" then
		arg = 3
	end

	n2 += 1
	local v17 = n2
	fn2(arg2 ~= nil and type(arg2) == "number" and tostring(arg2) or "129485210015224")
	local notifGui = v4.LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("NotifGui")

	if not notifGui then
		notifGui = Instance.new("ScreenGui")
		notifGui.Name = "NotifGui"
		notifGui.ResetOnSpawn = false
		notifGui.Parent = v
	end

	if v10 and v10.Parent then
		v10:Destroy()
		v10 = nil
	end

	local imageButton = Instance.new("ImageButton")
	imageButton.Size = UDim2.new(0, 0, 0, 0)
	imageButton.Position = UDim2.new(0.5, 0, 0, 10)
	imageButton.AnchorPoint = Vector2.new(0.5, 0)
	imageButton.BackgroundColor3 = Color3.fromRGB(18, 18, 21)
	imageButton.BackgroundTransparency = 0.08
	imageButton.BorderSizePixel = 0
	imageButton.AutomaticSize = Enum.AutomaticSize.Y
	imageButton.ClipsDescendants = true
	imageButton.Parent = notifGui
	local uiCorner = Instance.new("UICorner")
	uiCorner.CornerRadius = UDim.new(0, 8)
	uiCorner.Parent = imageButton
	local uiStroke = Instance.new("UIStroke")
	uiStroke.Color = Color3.fromRGB(178, 34, 34)
	uiStroke.Thickness = 0
	uiStroke.Parent = imageButton
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(1, -10, 0, 25)
	textLabel.Position = UDim2.new(0, 5, 0, 5)
	textLabel.BackgroundTransparency = 1
	textLabel.Text = text2
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.TextScaled = true
	textLabel.TextXAlignment = Enum.TextXAlignment.Center
	textLabel.TextYAlignment = Enum.TextYAlignment.Center
	textLabel.Parent = imageButton
	local textLabel2 = Instance.new("TextLabel")
	textLabel2.Size = UDim2.new(1, -10, 0, -2)
	textLabel2.Position = UDim2.new(0, 5, 0, 35)
	textLabel2.BackgroundTransparency = 1
	textLabel2.TextColor3 = Color3.fromRGB(200, 200, 200)
	textLabel2.Font = Enum.Font.SourceSans
	textLabel2.Size = UDim2.new(1, -10, 0, 0)
	textLabel2.AutomaticSize = Enum.AutomaticSize.Y
	textLabel2.TextWrapped = true
	textLabel2.TextSize = 20
	textLabel2.Text = ""
	textLabel2.TextXAlignment = Enum.TextXAlignment.Center
	textLabel2.TextYAlignment = Enum.TextYAlignment.Center
	textLabel2.Parent = imageButton
	v10 = imageButton
	local tween4 = v6:Create(imageButton, TweenInfo.new(0.45, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Size = UDim2.new(0.45, 0, 0, 70) })
	imageButton.Size = UDim2.new(0, 0, 0, 70)
	tween4:Play()
	task.wait(0.1)
	uiStroke.Thickness = 2
	textLabel2.Text = text3
	local flag19 = false

	local function fn4()
		if flag19 then
			return
		end
		flag19 = true
		if not imageButton or not imageButton.Parent then
			return
		end
		textLabel.Text = ""
		textLabel2.Text = ""
		local uiStroke2 = imageButton:FindFirstChildOfClass("UIStroke")

		if uiStroke2 then
			uiStroke2:Destroy()
		end

		local tween5 = v6:Create(imageButton, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.new(0, 0, 0, imageButton.Size.Y.Offset) })
		tween5:Play()

		tween5.Completed:Connect(function()
			if not imageButton.Parent then
				return
			end
			local tween6 = v6:Create(imageButton, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Size = UDim2.new(0, 0, 0, 0) })
			tween6:Play()

			tween6.Completed:Connect(function()
				if imageButton then
					imageButton:Destroy()
				end

				if v10 == imageButton then
					v10 = nil
				end
			end)
		end)
	end

	imageButton.MouseButton1Click:Connect(fn4)

	task.delay(arg, function()
		if v17 ~= n2 then
			return
		end
		fn4()
	end)
end

for _, v17 in ipairs({
	"writefile",
	"readfile",
	"isfile",
	"delfile",
	"listfiles",
	"makefolder",
	"isfolder",
	"delfolder",
	"getcustomasset",
}) do
	if type(_G[v17] or getgenv()[v17]) ~= "function" then
		fn3(Traducao.Erro, Traducao.Imcompativel, 15)
		Carregar()
		getgenv().YMP = false
		return
	end
end

if not requestAsync then
	fn3(Traducao.Erro, Traducao.Imcompativel, 15)
	Carregar()
	getgenv().YMP = false
	return
end

if not isfolder("YouTube Music Player") then
	makefolder("YouTube Music Player")
end

if not isfolder("YouTube Music Player/Musics") then
	makefolder("YouTube Music Player/Musics")
end

if not isfolder("YouTube Music Player/Videos") then
	makefolder("YouTube Music Player/Videos")
end

if not isfolder("YouTube Music Player/Roblox IDS") then
	makefolder("YouTube Music Player/Roblox IDS")
end

if not isfolder("YouTube Music Player/Local Audios") then
	makefolder("YouTube Music Player/Local Audios")
end

if not isfolder("YouTube Music Player/Internal") then
	makefolder("YouTube Music Player/Internal")
end

if not isfolder("YouTube Music Player/Internal/Cache") then
	makefolder("YouTube Music Player/Internal/Cache")
end

if isfolder("YouTube Music Player/Cache") then
	delfolder("YouTube Music Player/Cache")
end

if not isfile("YouTube Music Player/Internal/Data.json") then
	writefile("YouTube Music Player/Internal/Data.json", "[{\"Key\":\"\",\"Favorites\":[]}]")
end

if not isfile("YouTube Music Player/[ IMPORTANT ] README.txt") then
	writefile("YouTube Music Player/[ IMPORTANT ] README.txt", [[[ YouTube Music Player ]

This script was developed by @Termux_404
I am deeply grateful for using my script! :D

[>] If you want to add audio files without downloading them using the script's search and download engine, place the MP3 file in the folder "Local Audios"
Make sure the file is not corrupted or too large, otherwise the audio will not play.

[ Social media ]

Discord server: https://discord.gg/kbh2dEdnYP

YouTube channel: https://youtube.com/@termux_404

Scriptblox: https://scriptblox.com/u/Termux_404

Have a good game and enjoy!]])
end

if not isfile("YouTube Music Player/Internal/Cache/ABOUT CACHE.txt") then
	writefile("YouTube Music Player/Internal/Cache/ABOUT CACHE.txt", [[[YouTube Music Player Cache]

This folder is used to temporarily store images to help things load faster.

All files here will be cleared the first time you execute the script.

You can ignore everything here without any problem! :D]])
end

if isfile("YouTube Music Player/[YMP] README.txt") then
	delfile("YouTube Music Player/[YMP] README.txt")
end

for _, v17 in ipairs(listfiles("YouTube Music Player/Internal/Cache")) do
	if not string.find(v17, "ABOUT CACHE.txt") then
		delfile(v17)
	end
end

if isfile("YouTube Music Player/Musics/TAn5b0_j64s.mp3") then
	delfile("YouTube Music Player/Musics/TAn5b0_j64s.mp3")
end

pcall(function()
	if not isfile("YouTube Music Player/Musics/LvvrO6JifEA.mp3") then
		writefile("YouTube Music Player/Musics/LvvrO6JifEA.mp3", game:HttpGet("https://github.com/Dan41/Roblox-Scripts/raw/refs/heads/main/Youtube%20Music%20Player/Welcome.mp3"))
	end
end)

Corner = function(parent, arg, arg2)
	local uiCorner = Instance.new("UICorner")

	if arg2 == nil then
		uiCorner.CornerRadius = UDim.new(0, arg)
	else
		uiCorner.CornerRadius = UDim.new(arg, arg2)
	end

	uiCorner.Parent = parent
end

Stroke = function(parent, arg, arg2, arg3, thickness, transparency)
	local uiStroke = parent:FindFirstChildOfClass("UIStroke")

	if not uiStroke then
		uiStroke = Instance.new("UIStroke")
		uiStroke.Parent = parent
	end

	uiStroke.Color = Color3.fromRGB(arg, arg2, arg3)
	uiStroke.Thickness = thickness

	if transparency ~= nil then
		uiStroke.Transparency = transparency
	end
end

Draggable = function(arg, arg2)
	if not arg or not arg:IsA("GuiObject") then
		return
	end
	local flag19 = false
	local v17 = nil
	local position = nil
	local position2 = nil
	local n4 = 2
	arg:SetAttribute("Blocked", false)
	arg:SetAttribute("Moved", false)

	local function fn4(arg3)
		local n5 = arg3.Position - position

		if not arg:GetAttribute("Moved") and n5.Magnitude > n4 then
			arg:SetAttribute("Moved", true)
		end

		local n6 = position2.X.Offset + n5.X
		local n7 = position2.Y.Offset + n5.Y

		if arg2 then
			local screenGui3 = arg:FindFirstAncestorWhichIsA("ScreenGui")

			if screenGui3 then
				local absoluteSize = screenGui3.AbsoluteSize
				local absoluteSize2 = arg.AbsoluteSize
				local anchorPoint = arg.AnchorPoint
				local uiStroke = arg:FindFirstChildWhichIsA("UIStroke")
				local enabled = uiStroke and uiStroke.Enabled
				local n8 = 0

				if enabled then
					n8 = uiStroke.Thickness
				end

				local n9 = -position2.Y.Scale * absoluteSize.Y + anchorPoint.Y * absoluteSize2.Y + n8
				local n10 = (1 - position2.Y.Scale) * absoluteSize.Y - (1 - anchorPoint.Y) * absoluteSize2.Y - n8
				n6 = math.clamp(n6, -position2.X.Scale * absoluteSize.X + anchorPoint.X * absoluteSize2.X + n8, (1 - position2.X.Scale) * absoluteSize.X - (1 - anchorPoint.X) * absoluteSize2.X - n8)
				n7 = math.clamp(n7, n9, n10)
			end
		end

		arg.Position = UDim2.new(position2.X.Scale, n6, position2.Y.Scale, n7)
	end

	arg.InputBegan:Connect(function(input)
		if flag19 then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			flag19 = true
			v17 = input
			position = input.Position
			position2 = arg.Position
			arg:SetAttribute("Blocked", true)
			arg:SetAttribute("Moved", false)
			local connection = nil

			connection = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					flag19 = false
					v17 = nil
					arg:SetAttribute("Blocked", false)
					connection:Disconnect()
				end
			end)
		end
	end)

	arg.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			if not v17 then
				v17 = input
			end
		end
	end)

	v9.InputChanged:Connect(function(input)
		if flag19 and input == v17 then
			fn4(input)
		end
	end)
end

local frame = Instance.new("Frame")
frame.AnchorPoint = Vector2.new(0.5, 0.5)
frame.Size = UDim2.new(0, 587, 0, 300)
frame.Position = UDim2.new(0.5, 0, 0.5, 0)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
frame.BackgroundTransparency = 0
frame.BorderSizePixel = 0
frame.Active = true
frame.Visible = false
frame.Parent = screenGui
local imageButton = Instance.new("ImageButton")
imageButton.Size = UDim2.new(0, 50, 0, 50)
imageButton.AnchorPoint = Vector2.new(0.5, 0)
imageButton.Position = UDim2.new(0.5, 0, 0, 20)
imageButton.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
imageButton.Image = "rbxassetid://83758613781843"
imageButton.Visible = false
imageButton.Parent = screenGui
ContadorJA = Instance.new("Frame")
ContadorJA.Size = UDim2.new(0, 17, 0, 17)
ContadorJA.Position = UDim2.new(0, 36, 0, -3)
ContadorJA.BackgroundColor3 = Color3.fromRGB(250, 92, 92)
ContadorJA.Visible = false
ContadorJA.Parent = imageButton
ContadorJANU = Instance.new("TextLabel")
ContadorJANU.Size = UDim2.new(0, 15, 0, 15)
ContadorJANU.Position = UDim2.new(0, 1, 0, 1)
ContadorJANU.BackgroundTransparency = 1
ContadorJANU.Text = "0"
ContadorJANU.TextColor3 = Color3.fromRGB(0, 0, 0)
ContadorJANU.TextScaled = true
ContadorJANU.Parent = ContadorJA
Draggable(imageButton, true)
-- V7.2: the main window uses the dedicated header drag below.
-- Do not attach the legacy Draggable(frame) handler here.
Mutar = Instance.new("ImageButton")
Mutar.Size = UDim2.new(0, 30, 0, 30)
Mutar.Position = UDim2.new(0, 6, 0, 6)
Mutar.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
Mutar.Image = "rbxassetid://109518972658686"
Mutar.Parent = frame
BotaoFechar = Instance.new("ImageButton")
BotaoFechar.Size = UDim2.new(0, 30, 0, 30)
BotaoFechar.Position = UDim2.new(1, -36, 0, 6)
BotaoFechar.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
BotaoFechar.Parent = frame
X = Instance.new("ImageLabel")
X.AnchorPoint = Vector2.new(0.5, 0.5)
X.Size = UDim2.new(0, 17, 0, 17)
X.Position = UDim2.new(0.5, 0, 0.5, 0)
X.BackgroundTransparency = 1
X.Image = "rbxassetid://119026663645791"
X.Parent = BotaoFechar
Titulo = Instance.new("Frame")
Titulo.Size = UDim2.new(0, 488, 0, 30)
Titulo.Position = UDim2.new(0, 50, 0, 6)
Titulo.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Titulo.Parent = frame
TextoTitulo = Instance.new("TextLabel")
TextoTitulo.Size = UDim2.new(1, 0, 1, -4)
TextoTitulo.Position = UDim2.new(0, 0, 0, 2)
TextoTitulo.BackgroundTransparency = 1
TextoTitulo.Text = "⚡ FLUX MUSIC PLAYER"
TextoTitulo.TextColor3 = Color3.fromRGB(255, 255, 255)
TextoTitulo.TextScaled = true
TextoTitulo.Font = Enum.Font.Highway
TextoTitulo.Parent = Titulo
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(1, 0, 0, 5)
Linha.Position = UDim2.new(0, 0, 0, 42)
Linha.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
Linha.BorderSizePixel = 0
Linha.Parent = frame
Navegacao = Instance.new("Frame")
Navegacao.Size = UDim2.new(0, 160, 1, -61)
Navegacao.Position = UDim2.new(0, 7, 0, 54)
Navegacao.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Navegacao.BorderSizePixel = 0
Navegacao.Visible = true
Navegacao.ClipsDescendants = true
Navegacao.Parent = frame
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(1, 0, 0, 2)
Linha.Position = UDim2.new(0, 0, 0, 42)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = Navegacao
TituloNave = Instance.new("Frame")
TituloNave.Size = UDim2.new(0, 150, 0, 32)
TituloNave.Position = UDim2.new(0, 5, 0, 5)
TituloNave.BackgroundColor3 = Color3.fromRGB(185, 34, 34)
TituloNave.Parent = Navegacao
FotoNave = Instance.new("ImageLabel")
FotoNave.Size = UDim2.new(0, 32, 0, 32)
FotoNave.Position = UDim2.new(0, 0, 0, 0)
FotoNave.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
FotoNave.BackgroundTransparency = 0.5
FotoNave.Image = "rbxassetid://123533799129853"
FotoNave.Parent = TituloNave
NomeNave = Instance.new("TextLabel")
NomeNave.Size = UDim2.new(0, 102, 1, 0)
NomeNave.Position = UDim2.new(0, 37, 0, 0)
NomeNave.BackgroundTransparency = 1
NomeNave.Text = Traducao.Navegacao
NomeNave.TextColor3 = Color3.fromRGB(255, 0, 0)
NomeNave.Font = Enum.Font.SourceSansBold
NomeNave.TextScaled = true
NomeNave.Parent = TituloNave
BaseSF = Instance.new("Frame")
BaseSF.Size = UDim2.new(0, 158, 0, 193)
BaseSF.Position = UDim2.new(0, 1, 0, 45)
BaseSF.BackgroundTransparency = 1
BaseSF.BorderSizePixel = 0
BaseSF.ClipsDescendants = true
BaseSF.Parent = Navegacao
ScrollNave = Instance.new("ScrollingFrame")
ScrollNave.Size = UDim2.new(1, 0, 1, 0)
ScrollNave.Position = UDim2.new(0, 0, 0, 0)
ScrollNave.BackgroundTransparency = 1
ScrollNave.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollNave.ScrollBarImageTransparency = 0.5
ScrollNave.BorderSizePixel = 0
ScrollNave.ScrollBarThickness = 1
ScrollNave.CanvasSize = UDim2.new(0, 0, 0, 271)
ScrollNave.ScrollingDirection = Enum.ScrollingDirection.Y
ScrollNave.ClipsDescendants = false
ScrollNave.Parent = BaseSF
Botao1 = Instance.new("ImageButton")
Botao1.Name = "Botao1"
Botao1.Size = UDim2.new(0, 148, 0, 35)
Botao1.Position = UDim2.new(0, 5, 0, 5)
Botao1.BackgroundColor3 = Color3.fromRGB(139, 0, 0)
Botao1.AutoButtonColor = false
Botao1.Parent = ScrollNave
Botao2 = Instance.new("ImageButton")
Botao2.Name = "Botao2"
Botao2.Size = UDim2.new(0, 148, 0, 35)
Botao2.Position = UDim2.new(0, 5, 0, 50)
Botao2.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Botao2.AutoButtonColor = false
Botao2.Parent = ScrollNave
Botao3 = Instance.new("ImageButton")
Botao3.Name = "Botao3"
Botao3.Size = UDim2.new(0, 148, 0, 35)
Botao3.Position = UDim2.new(0, 5, 0, 95)
Botao3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Botao3.AutoButtonColor = false
Botao3.Parent = ScrollNave
Botao4 = Instance.new("ImageButton")
Botao4.Name = "Botao4"
Botao4.Size = UDim2.new(0, 148, 0, 35)
Botao4.Position = UDim2.new(0, 5, 0, 140)
Botao4.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Botao4.AutoButtonColor = false
Botao4.Parent = ScrollNave
Botao5 = Instance.new("ImageButton")
Botao5.Name = "Botao5"
Botao5.Size = UDim2.new(0, 148, 0, 35)
Botao5.Position = UDim2.new(0, 5, 0, 185)
Botao5.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Botao5.BackgroundTransparency = 0.9
Botao5.AutoButtonColor = false
Botao5.Parent = ScrollNave
Botao6 = Instance.new("ImageButton")
Botao6.Name = "Botao6"
Botao6.Size = UDim2.new(0, 148, 0, 35)
Botao6.Position = UDim2.new(0, 5, 0, 230)
Botao6.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Botao6.AutoButtonColor = false
Botao6.Parent = ScrollNave
Icone1 = Instance.new("ImageLabel")
Icone1.Size = UDim2.new(0, 35, 0, 35)
Icone1.Position = UDim2.new(0, 0, 0, 0)
Icone1.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Icone1.Image = "rbxassetid://107770126918811"
Icone1.Parent = Botao1
Icone2 = Instance.new("ImageLabel")
Icone2.Size = UDim2.new(0, 35, 0, 35)
Icone2.Position = UDim2.new(0, 0, 0, 0)
Icone2.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Icone2.Image = "rbxassetid://79505391139157"
Icone2.Parent = Botao2
Icone3 = Instance.new("ImageLabel")
Icone3.Size = UDim2.new(0, 35, 0, 35)
Icone3.Position = UDim2.new(0, 0, 0, 0)
Icone3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Icone3.Image = "rbxassetid://116645068635461"
Icone3.Parent = Botao3
Icone4 = Instance.new("ImageLabel")
Icone4.Size = UDim2.new(0, 35, 0, 35)
Icone4.Position = UDim2.new(0, 0, 0, 0)
Icone4.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Icone4.Image = "rbxassetid://71048917954785"
Icone4.Parent = Botao4
Icone5 = Instance.new("ImageLabel")
Icone5.Size = UDim2.new(0, 35, 0, 35)
Icone5.Position = UDim2.new(0, 0, 0, 0)
Icone5.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Icone5.BackgroundTransparency = 0.9
Icone5.Image = "rbxassetid://140320771062475"
Icone5.ImageTransparency = 0.9
Icone5.Parent = Botao5
Icone6 = Instance.new("ImageLabel")
Icone6.Size = UDim2.new(0, 35, 0, 35)
Icone6.Position = UDim2.new(0, 0, 0, 0)
Icone6.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Icone6.Image = "rbxassetid://75536888881661"
Icone6.Parent = Botao6
Nome1 = Instance.new("TextLabel")
Nome1.Size = UDim2.new(0, 103, 1, 0)
Nome1.Position = UDim2.new(0, 41, 0, 0)
Nome1.BackgroundTransparency = 1
Nome1.Text = "Home"
Nome1.TextColor3 = Color3.fromRGB(255, 255, 255)
Nome1.Font = Enum.Font.SourceSansBold
Nome1.TextScaled = true
Nome1.Parent = Botao1
Nome2 = Instance.new("TextLabel")
Nome2.Size = UDim2.new(0, 103, 1, 0)
Nome2.Position = UDim2.new(0, 41, 0, 0)
Nome2.BackgroundTransparency = 1
Nome2.Text = Traducao.Player
Nome2.TextColor3 = Color3.fromRGB(255, 255, 255)
Nome2.Font = Enum.Font.SourceSansBold
Nome2.TextScaled = true
Nome2.Parent = Botao2
Nome3 = Instance.new("TextLabel")
Nome3.Size = UDim2.new(0, 103, 1, 0)
Nome3.Position = UDim2.new(0, 41, 0, 0)
Nome3.BackgroundTransparency = 1
Nome3.Text = Traducao.Equalizador
Nome3.TextColor3 = Color3.fromRGB(255, 255, 255)
Nome3.Font = Enum.Font.SourceSansBold
Nome3.TextScaled = true
Nome3.Parent = Botao3
Nome4 = Instance.new("TextLabel")
Nome4.Size = UDim2.new(0, 103, 1, 0)
Nome4.Position = UDim2.new(0, 41, 0, 0)
Nome4.BackgroundTransparency = 1
Nome4.Text = Traducao.Add
Nome4.TextColor3 = Color3.fromRGB(255, 255, 255)
Nome4.Font = Enum.Font.SourceSansBold
Nome4.TextScaled = true
Nome4.Parent = Botao4
Nome5 = Instance.new("TextLabel")
Nome5.Size = UDim2.new(0, 103, 1, 0)
Nome5.Position = UDim2.new(0, 41, 0, 0)
Nome5.BackgroundTransparency = 1
Nome5.Text = "Global Chat"
Nome5.TextColor3 = Color3.fromRGB(20, 20, 20)
Nome5.Font = Enum.Font.SourceSansBold
Nome5.TextScaled = true
Nome5.Parent = Botao5
Nome6 = Instance.new("TextLabel")
Nome6.Size = UDim2.new(0, 103, 1, 0)
Nome6.Position = UDim2.new(0, 41, 0, 0)
Nome6.BackgroundTransparency = 1
Nome6.Text = "Premium"
Nome6.TextColor3 = Color3.fromRGB(255, 255, 153)
Nome6.Font = Enum.Font.SourceSansBold
Nome6.TextScaled = true
Nome6.Parent = Botao6
ContadorJABO = Instance.new("Frame")
ContadorJABO.Size = UDim2.new(0, 15, 0, 15)
ContadorJABO.Position = UDim2.new(0, 0, 0, -3)
ContadorJABO.BackgroundColor3 = Color3.fromRGB(250, 92, 92)
ContadorJABO.Visible = false
ContadorJABO.Parent = Icone5
ContadorJANUBO = Instance.new("TextLabel")
ContadorJANUBO.Size = UDim2.new(0, 15, 0, 15)
ContadorJANUBO.Position = UDim2.new(0, 0, 0, 0)
ContadorJANUBO.BackgroundTransparency = 1
ContadorJANUBO.Text = "0"
ContadorJANUBO.TextColor3 = Color3.fromRGB(0, 0, 0)
ContadorJANUBO.TextScaled = true
ContadorJANUBO.Parent = ContadorJABO
Playlist = Instance.new("Frame")
Playlist.Size = UDim2.new(0, 160, 1, -61)
Playlist.Position = UDim2.new(0, 420, 0, 54)
Playlist.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Playlist.BorderSizePixel = 0
Playlist.Parent = frame
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(1, 0, 0, 2)
Linha.Position = UDim2.new(0, 0, 0, 42)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = Playlist
Linha2 = Instance.new("Frame")
Linha2.Size = UDim2.new(1, 0, 0, 2)
Linha2.Position = UDim2.new(0, 0, 0, 195)
Linha2.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha2.BorderSizePixel = 0
Linha2.Parent = Playlist
TituloPlayL = Instance.new("Frame")
TituloPlayL.Size = UDim2.new(0, 150, 0, 32)
TituloPlayL.Position = UDim2.new(0, 5, 0, 5)
TituloPlayL.BackgroundColor3 = Color3.fromRGB(185, 34, 34)
TituloPlayL.Parent = Playlist
FotoPlayL = Instance.new("ImageLabel")
FotoPlayL.Size = UDim2.new(0, 32, 0, 32)
FotoPlayL.Position = UDim2.new(0, 0, 0, 0)
FotoPlayL.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
FotoPlayL.BackgroundTransparency = 0.5
FotoPlayL.Image = "rbxassetid://96966806844504"
FotoPlayL.Parent = TituloPlayL
NomePlayL = Instance.new("TextLabel")
NomePlayL.Size = UDim2.new(0, 102, 1, 0)
NomePlayL.Position = UDim2.new(0, 37, 0, 0)
NomePlayL.BackgroundTransparency = 1
NomePlayL.Text = "Playlist"
NomePlayL.TextColor3 = Color3.fromRGB(255, 0, 0)
NomePlayL.Font = Enum.Font.SourceSansBold
NomePlayL.TextScaled = true
NomePlayL.Parent = TituloPlayL
EsquerdaPL = Instance.new("ImageButton")
EsquerdaPL.Size = UDim2.new(0, 32, 0, 32)
EsquerdaPL.Position = UDim2.new(0, 6, 0, 202)
EsquerdaPL.BackgroundColor3 = Color3.fromRGB(237, 76, 66)
EsquerdaPL.Image = "rbxassetid://121046797518772"
EsquerdaPL.Parent = Playlist
DireitaPL = Instance.new("ImageButton")
DireitaPL.Size = UDim2.new(0, 32, 0, 32)
DireitaPL.Position = UDim2.new(0, 122, 0, 202)
DireitaPL.BackgroundColor3 = Color3.fromRGB(237, 76, 66)
DireitaPL.Image = "rbxassetid://132437763424488"
DireitaPL.Parent = Playlist
Vazio = Instance.new("ImageLabel")
Vazio.Size = UDim2.new(0, 70, 0, 70)
Vazio.Position = UDim2.new(0, 45, 0, 63)
Vazio.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
Vazio.BackgroundTransparency = 1
Vazio.Image = "rbxassetid://123712679435265"
Vazio.Visible = false
Vazio.Parent = Playlist
VazioLocal = Instance.new("ImageLabel")
VazioLocal.Size = UDim2.new(0, 70, 0, 70)
VazioLocal.Position = UDim2.new(0, 45, 0, 63)
VazioLocal.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
VazioLocal.BackgroundTransparency = 1
VazioLocal.Image = "rbxassetid://103453753684654"
VazioLocal.Visible = false
VazioLocal.Parent = Playlist
AguardandoPL = Instance.new("ImageLabel")
AguardandoPL.Size = UDim2.new(0, 70, 0, 70)
AguardandoPL.Position = UDim2.new(0, 45, 0, 63)
AguardandoPL.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
AguardandoPL.BackgroundTransparency = 1
AguardandoPL.Image = "rbxassetid://128559285276409"
AguardandoPL.Visible = false
AguardandoPL.Parent = Playlist
SemResultadoPL = Instance.new("ImageLabel")
SemResultadoPL.Size = UDim2.new(0, 70, 0, 70)
SemResultadoPL.Position = UDim2.new(0, 45, 0, 63)
SemResultadoPL.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
SemResultadoPL.BackgroundTransparency = 1
SemResultadoPL.Image = "rbxassetid://109542040841239"
SemResultadoPL.Visible = false
SemResultadoPL.Parent = Playlist
ErroPL = Instance.new("TextLabel")
ErroPL.Size = UDim2.new(0, 150, 0, 42)
ErroPL.Position = UDim2.new(0, 5, 0, 149)
ErroPL.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
ErroPL.BackgroundTransparency = 0.5
ErroPL.RichText = true
ErroPL.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.Vazio .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.VazioTexto .. "</font>"
ErroPL.Font = Enum.Font.SourceSansBold
ErroPL.TextScaled = true
ErroPL.Visible = false
ErroPL.Parent = Playlist
FrameAbaPL = Instance.new("Frame")
FrameAbaPL.Size = UDim2.new(0, 70, 0, 32)
FrameAbaPL.Position = UDim2.new(0, 45, 0, 202)
FrameAbaPL.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
FrameAbaPL.BackgroundTransparency = 0.5
FrameAbaPL.Parent = Playlist
AbaPL = Instance.new("TextLabel")
AbaPL.Size = UDim2.new(1, -6, 1, -6)
AbaPL.Position = UDim2.new(0, 3, 0, 3)
AbaPL.BackgroundTransparency = 1
AbaPL.Text = Traducao.Todos
AbaPL.TextColor3 = Color3.fromRGB(255, 0, 0)
AbaPL.Font = Enum.Font.SourceSansBold
AbaPL.TextScaled = true
AbaPL.Visible = true
AbaPL.Parent = FrameAbaPL
PesquisaPL = Instance.new("TextBox")
PesquisaPL.Size = UDim2.new(1, -6, 1, -6)
PesquisaPL.Position = UDim2.new(0, 3, 0, 3)
PesquisaPL.BackgroundTransparency = 1
PesquisaPL.Text = ""
PesquisaPL.PlaceholderText = Traducao.Search
PesquisaPL.TextColor3 = Color3.fromRGB(255, 255, 255)
PesquisaPL.Font = Enum.Font.SourceSansBold
PesquisaPL.TextScaled = true
PesquisaPL.TextWrapped = true
PesquisaPL.Visible = false
PesquisaPL.Parent = FrameAbaPL
BaseSF = Instance.new("Frame")
BaseSF.Size = UDim2.new(0, 158, 0, 149)
BaseSF.Position = UDim2.new(0, 1, 0, 45)
BaseSF.BackgroundTransparency = 1
BaseSF.BorderSizePixel = 0
BaseSF.ClipsDescendants = true
BaseSF.Parent = Playlist
ScrollTodos = Instance.new("ScrollingFrame")
ScrollTodos.Name = "ScrollTodos"
ScrollTodos.Size = UDim2.new(1, 0, 1, 0)
ScrollTodos.Position = UDim2.new(0, 0, 0, 0)
ScrollTodos.BackgroundTransparency = 1
ScrollTodos.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollTodos.ScrollBarImageTransparency = 0.5
ScrollTodos.BorderSizePixel = 0
ScrollTodos.ScrollBarThickness = 1
ScrollTodos.CanvasSize = UDim2.new(0, 243, 0, 0)
ScrollTodos.CanvasPosition = Vector2.new(0, 0)
ScrollTodos.ElasticBehavior = Enum.ElasticBehavior.Never
ScrollTodos.ScrollingDirection = Enum.ScrollingDirection.XY
ScrollTodos.Visible = true
ScrollTodos.Parent = BaseSF
ScrollMusicas = Instance.new("ScrollingFrame")
ScrollMusicas.Name = "ScrollMusicas"
ScrollMusicas.Size = UDim2.new(1, 0, 1, 0)
ScrollMusicas.Position = UDim2.new(0, 0, 0, 0)
ScrollMusicas.BackgroundTransparency = 1
ScrollMusicas.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollMusicas.ScrollBarImageTransparency = 0.5
ScrollMusicas.BorderSizePixel = 0
ScrollMusicas.ScrollBarThickness = 1
ScrollMusicas.CanvasSize = UDim2.new(0, 243, 0, 0)
ScrollMusicas.CanvasPosition = Vector2.new(0, 0)
ScrollMusicas.ElasticBehavior = Enum.ElasticBehavior.Never
ScrollMusicas.ScrollingDirection = Enum.ScrollingDirection.XY
ScrollMusicas.Visible = false
ScrollMusicas.Parent = BaseSF
ScrollVideos = Instance.new("ScrollingFrame")
ScrollVideos.Name = "ScrollVideos"
ScrollVideos.Size = UDim2.new(1, 0, 1, 0)
ScrollVideos.Position = UDim2.new(0, 0, 0, 0)
ScrollVideos.BackgroundTransparency = 1
ScrollVideos.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollVideos.ScrollBarImageTransparency = 0.5
ScrollVideos.BorderSizePixel = 0
ScrollVideos.ScrollBarThickness = 1
ScrollVideos.CanvasSize = UDim2.new(0, 243, 0, 0)
ScrollVideos.CanvasPosition = Vector2.new(0, 0)
ScrollVideos.ElasticBehavior = Enum.ElasticBehavior.Never
ScrollVideos.ScrollingDirection = Enum.ScrollingDirection.XY
ScrollVideos.Visible = false
ScrollVideos.Parent = BaseSF
ScrollRoblox = Instance.new("ScrollingFrame")
ScrollRoblox.Name = "ScrollRoblox"
ScrollRoblox.Size = UDim2.new(1, 0, 1, 0)
ScrollRoblox.Position = UDim2.new(0, 0, 0, 0)
ScrollRoblox.BackgroundTransparency = 1
ScrollRoblox.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollRoblox.ScrollBarImageTransparency = 0.5
ScrollRoblox.BorderSizePixel = 0
ScrollRoblox.ScrollBarThickness = 1
ScrollRoblox.CanvasSize = UDim2.new(0, 243, 0, 0)
ScrollRoblox.CanvasPosition = Vector2.new(0, 0)
ScrollRoblox.ElasticBehavior = Enum.ElasticBehavior.Never
ScrollRoblox.ScrollingDirection = Enum.ScrollingDirection.XY
ScrollRoblox.Visible = false
ScrollRoblox.Parent = BaseSF
ScrollFav = Instance.new("ScrollingFrame")
ScrollFav.Name = "ScrollFav"
ScrollFav.Size = UDim2.new(1, 0, 1, 0)
ScrollFav.Position = UDim2.new(0, 0, 0, 0)
ScrollFav.BackgroundTransparency = 1
ScrollFav.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollFav.ScrollBarImageTransparency = 0.5
ScrollFav.BorderSizePixel = 0
ScrollFav.ScrollBarThickness = 1
ScrollFav.CanvasSize = UDim2.new(0, 243, 0, 0)
ScrollFav.CanvasPosition = Vector2.new(0, 0)
ScrollFav.ElasticBehavior = Enum.ElasticBehavior.Never
ScrollFav.ScrollingDirection = Enum.ScrollingDirection.XY
ScrollFav.Visible = false
ScrollFav.Parent = BaseSF
ScrollLocal = Instance.new("ScrollingFrame")
ScrollLocal.Name = "ScrollLocal"
ScrollLocal.Size = UDim2.new(1, 0, 1, 0)
ScrollLocal.Position = UDim2.new(0, 0, 0, 0)
ScrollLocal.BackgroundTransparency = 1
ScrollLocal.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollLocal.ScrollBarImageTransparency = 0.5
ScrollLocal.BorderSizePixel = 0
ScrollLocal.ScrollBarThickness = 1
ScrollLocal.CanvasSize = UDim2.new(0, 243, 0, 0)
ScrollLocal.CanvasPosition = Vector2.new(0, 0)
ScrollLocal.ElasticBehavior = Enum.ElasticBehavior.Never
ScrollLocal.ScrollingDirection = Enum.ScrollingDirection.XY
ScrollLocal.Visible = false
ScrollLocal.Parent = BaseSF
ScrollPesquisa = Instance.new("ScrollingFrame")
ScrollPesquisa.Name = "ScrollPesquisa"
ScrollPesquisa.Size = UDim2.new(1, 0, 1, 0)
ScrollPesquisa.Position = UDim2.new(0, 0, 0, 0)
ScrollPesquisa.BackgroundTransparency = 1
ScrollPesquisa.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollPesquisa.ScrollBarImageTransparency = 0.5
ScrollPesquisa.BorderSizePixel = 0
ScrollPesquisa.ScrollBarThickness = 1
ScrollPesquisa.CanvasSize = UDim2.new(0, 243, 0, 0)
ScrollPesquisa.CanvasPosition = Vector2.new(0, 0)
ScrollPesquisa.ElasticBehavior = Enum.ElasticBehavior.Never
ScrollPesquisa.ScrollingDirection = Enum.ScrollingDirection.XY
ScrollPesquisa.Visible = false
ScrollPesquisa.Parent = BaseSF
Tela1 = Instance.new("Frame")
Tela1.Size = UDim2.new(0, 247, 0, 251)
Tela1.Position = UDim2.new(0, 170, 0, 48)
Tela1.BackgroundTransparency = 1
Tela1.BorderSizePixel = 0
Tela1.Visible = true
Tela1.Parent = frame
Tela2 = Instance.new("Frame")
Tela2.Size = UDim2.new(0, 247, 0, 251)
Tela2.Position = UDim2.new(0, 170, 0, 48)
Tela2.BackgroundTransparency = 1
Tela2.BorderSizePixel = 0
Tela2.Visible = false
Tela2.Parent = frame
Tela3 = Instance.new("Frame")
Tela3.Size = UDim2.new(0, 247, 0, 251)
Tela3.Position = UDim2.new(0, 170, 0, 48)
Tela3.BackgroundTransparency = 1
Tela3.BorderSizePixel = 0
Tela3.Visible = false
Tela3.Parent = frame
Tela4 = Instance.new("Frame")
Tela4.Size = UDim2.new(0, 247, 0, 251)
Tela4.Position = UDim2.new(0, 170, 0, 48)
Tela4.BackgroundTransparency = 1
Tela4.BorderSizePixel = 0
Tela4.Visible = false
Tela4.Parent = frame
Tela5 = Instance.new("Frame")
Tela5.Size = UDim2.new(0, 247, 0, 251)
Tela5.Position = UDim2.new(0, 170, 0, 48)
Tela5.BackgroundTransparency = 1
Tela5.BorderSizePixel = 0
Tela5.Visible = false
Tela5.Parent = frame
Tela6 = Instance.new("Frame")
Tela6.Size = UDim2.new(0, 247, 0, 251)
Tela6.Position = UDim2.new(0, 170, 0, 48)
Tela6.BackgroundTransparency = 1
Tela6.BorderSizePixel = 0
Tela6.Visible = false
Tela6.Parent = frame
Welcome = Instance.new("Frame")
Welcome.Size = UDim2.new(0, 235, 0, 43)
Welcome.Position = UDim2.new(0, 6, 0, 6)
Welcome.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Welcome.BorderSizePixel = 0
Welcome.Parent = Tela1
NomeWelcome = Instance.new("TextLabel")
NomeWelcome.Size = UDim2.new(1, 0, 1, 0)
NomeWelcome.Position = UDim2.new(0, 0, 0, 0)
NomeWelcome.BackgroundTransparency = 1
NomeWelcome.Text = Traducao.Welcome
NomeWelcome.TextColor3 = Color3.fromRGB(255, 0, 0)
NomeWelcome.Font = Enum.Font.SourceSansBold
NomeWelcome.TextScaled = true
NomeWelcome.Parent = Welcome
Dev = Instance.new("Frame")
Dev.Size = UDim2.new(0, 235, 0, 61)
Dev.Position = UDim2.new(0, 6, 0, 58)
Dev.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Dev.BorderSizePixel = 0
Dev.Parent = Tela1
FotoDev = Instance.new("ImageLabel")
FotoDev.Size = UDim2.new(0, 47, 0, 46)
FotoDev.Position = UDim2.new(0, 7, 0, 8)
FotoDev.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
FotoDev.BackgroundTransparency = 0.5
FotoDev.Image = "rbxassetid://86887253295141"
FotoDev.Parent = Dev
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(0, 2, 1, 0)
Linha.Position = UDim2.new(0, 62, 0, 0)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = Dev
TextoDev = Instance.new("TextLabel")
TextoDev.Size = UDim2.new(1, -70, 1, 0)
TextoDev.Position = UDim2.new(0, 66, 0, 0)
TextoDev.BackgroundTransparency = 1
TextoDev.TextColor3 = Color3.fromRGB(255, 255, 255)
TextoDev.Font = Enum.Font.SourceSansBold
TextoDev.TextScaled = true
TextoDev.RichText = true
TextoDev.Text = "FLUX MUSIC PLAYER\nEdición Studio V7.2"
TextoDev.Parent = Dev
Social = Instance.new("Frame")
Social.Size = UDim2.new(0, 235, 0, 117)
Social.Position = UDim2.new(0, 6, 0, 128)
Social.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Social.BorderSizePixel = 0
Social.Parent = Tela1
SocialTitulo = Instance.new("Frame")
SocialTitulo.Size = UDim2.new(1, 0, 0, 30)
SocialTitulo.Position = UDim2.new(0, 0, 0, 0)
SocialTitulo.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
SocialTitulo.BorderSizePixel = 0
SocialTitulo.Parent = Social
SocialTexto = Instance.new("TextLabel")
SocialTexto.Size = UDim2.new(1, 0, 1, 0)
SocialTexto.Position = UDim2.new(0, 0, 0, 0)
SocialTexto.BackgroundTransparency = 1
SocialTexto.Text = "Social"
SocialTexto.TextColor3 = Color3.fromRGB(70, 130, 180)
SocialTexto.Font = Enum.Font.SourceSansBold
SocialTexto.TextScaled = true
SocialTexto.Parent = SocialTitulo
Discord = Instance.new("ImageButton")
Discord.Size = UDim2.new(0, 223, 0, 32)
Discord.Position = UDim2.new(0, 6, 0, 40)
Discord.BackgroundColor3 = Color3.fromRGB(143, 42, 234)
Discord.Parent = Social
UIScaleDis = Instance.new("UIScale")
UIScaleDis.Parent = Discord
IconeDiscord = Instance.new("ImageLabel")
IconeDiscord.Size = UDim2.new(0, 32, 0, 32)
IconeDiscord.Position = UDim2.new(0, 0, 0, 0)
IconeDiscord.BackgroundColor3 = Color3.fromRGB(40, 100, 240)
IconeDiscord.Image = "rbxassetid://90602349315916"
IconeDiscord.Parent = Discord
TextoDiscord = Instance.new("TextLabel")
TextoDiscord.Size = UDim2.new(1, -50, 1, 0)
TextoDiscord.Position = UDim2.new(0, 39, 0, 0)
TextoDiscord.BackgroundTransparency = 1
TextoDiscord.Text = "Discord"
TextoDiscord.TextColor3 = Color3.fromRGB(255, 255, 255)
TextoDiscord.Font = Enum.Font.Garamond
TextoDiscord.TextScaled = true
TextoDiscord.Parent = Discord
You = Instance.new("ImageButton")
You.Size = UDim2.new(0, 223, 0, 32)
You.Position = UDim2.new(0, 6, 0, 79)
You.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
You.Parent = Social
UIScaleYou = Instance.new("UIScale")
UIScaleYou.Parent = You
IconeYou = Instance.new("ImageLabel")
IconeYou.Size = UDim2.new(0, 32, 0, 32)
IconeYou.Position = UDim2.new(0, 0, 0, 0)
IconeYou.BackgroundColor3 = Color3.fromRGB(40, 100, 240)
IconeYou.Image = "rbxassetid://111196037573101"
IconeYou.Parent = You
TextoYou = Instance.new("TextLabel")
TextoYou.Size = UDim2.new(1, -50, 1, 0)
TextoYou.Position = UDim2.new(0, 39, 0, 0)
TextoYou.BackgroundTransparency = 1
TextoYou.Text = "YouTube"
TextoYou.TextColor3 = Color3.fromRGB(255, 255, 255)
TextoYou.Font = Enum.Font.Garamond
TextoYou.TextScaled = true
TextoYou.Parent = You
Musica = Instance.new("ImageLabel")
Musica.Size = UDim2.new(0, 235, 0, 120)
Musica.Position = UDim2.new(0, 6, 0, 6)
Musica.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Musica.BorderSizePixel = 0
Musica.Visible = true
Musica.ImageRectOffset = Vector2.new(0, 0)
Musica.ImageRectSize = Vector2.new(0, 0)
Musica.Image = "rbxassetid://120329190202259"
Musica.Parent = Tela2
Video = Instance.new("VideoFrame")
Video.Size = UDim2.new(0, 235, 0, 120)
Video.Position = UDim2.new(0, 6, 0, 6)
Video.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Video.BorderSizePixel = 0
Video.Visible = false
Video.Video = ""
Video.Volume = 1
Video.Looped = false
Video.Parent = nil
BotaoTela = Instance.new("ImageButton")
BotaoTela.Size = UDim2.new(0, 235, 0, 120)
BotaoTela.Position = UDim2.new(0, 6, 0, 6)
BotaoTela.BackgroundTransparency = 1
BotaoTela.ClipsDescendants = true
BotaoTela.Visible = true
BotaoTela.ZIndex = 2
BotaoTela.Parent = Tela2
TempoAtual = Instance.new("Frame")
TempoAtual.Size = UDim2.new(0, 55, 0, 20)
TempoAtual.Position = UDim2.new(0, 6, 0, 6)
TempoAtual.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
TempoAtual.BackgroundTransparency = 0.5
TempoAtual.ZIndex = 2
TempoAtual.Parent = BotaoTela
TempoTotal = Instance.new("Frame")
TempoTotal.Size = UDim2.new(0, 55, 0, 20)
TempoTotal.Position = UDim2.new(0, 174, 0, 6)
TempoTotal.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
TempoTotal.BackgroundTransparency = 0.5
TempoTotal.ZIndex = 2
TempoTotal.Parent = BotaoTela
TimerAtual = Instance.new("TextLabel")
TimerAtual.Size = UDim2.new(1, 0, 1, 0)
TimerAtual.Position = UDim2.new(0, 0, 0, 0)
TimerAtual.BackgroundTransparency = 1
TimerAtual.Text = "00:00"
TimerAtual.TextColor3 = Color3.fromRGB(255, 255, 255)
TimerAtual.TextScaled = true
TimerAtual.Font = Enum.Font.SourceSansBold
TimerAtual.ZIndex = 2
TimerAtual.Parent = TempoAtual
TimerTotal = Instance.new("TextLabel")
TimerTotal.Size = UDim2.new(1, 0, 1, 0)
TimerTotal.Position = UDim2.new(0, 0, 0, 0)
TimerTotal.BackgroundTransparency = 1
TimerTotal.Text = "00:00"
TimerTotal.TextColor3 = Color3.fromRGB(255, 255, 255)
TimerTotal.TextScaled = true
TimerTotal.Font = Enum.Font.SourceSansBold
TimerTotal.ZIndex = 2
TimerTotal.Parent = TempoTotal
Repetir = Instance.new("ImageButton")
Repetir.Size = UDim2.new(0, 30, 0, 30)
Repetir.Position = UDim2.new(0.5, -35, 0.5, -54)
Repetir.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
Repetir.BackgroundTransparency = 0.5
Repetir.BorderSizePixel = 0
Repetir.Image = "rbxassetid://72571947341676"
Repetir.ZIndex = 2
Repetir.Parent = BotaoTela
Miniplayer = Instance.new("ImageButton")
Miniplayer.Size = UDim2.new(0, 30, 0, 30)
Miniplayer.Position = UDim2.new(0.5, 5, 0.5, -54)
Miniplayer.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
Miniplayer.BackgroundTransparency = 0.5
Miniplayer.BorderSizePixel = 0
Miniplayer.Image = "rbxassetid://102723588572082"
Miniplayer.ZIndex = 2
Miniplayer.Parent = BotaoTela
BarraProgresso = Instance.new("ImageButton")
BarraProgresso.Size = UDim2.new(0, 223, 0, 10)
BarraProgresso.Position = UDim2.new(0, 6, 0, 103)
BarraProgresso.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
BarraProgresso.BorderSizePixel = 0
BarraProgresso.AutoButtonColor = false
BarraProgresso.ZIndex = 2
BarraProgresso.Parent = BotaoTela
Rastro = Instance.new("Frame")
Rastro.Size = UDim2.new(0, 0, 1, 0)
Rastro.Position = UDim2.new(0, 0, 0, 0)
Rastro.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
Rastro.BorderSizePixel = 0
Rastro.ZIndex = 2
Rastro.Parent = BarraProgresso
BolaProgresso = Instance.new("ImageButton")
BolaProgresso.Size = UDim2.new(0, 16, 0, 16)
BolaProgresso.Position = UDim2.new(0, 0, 0, -3)
BolaProgresso.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
BolaProgresso.BorderSizePixel = 0
BolaProgresso.AnchorPoint = Vector2.new(0, 0)
BolaProgresso.ZIndex = 2
BolaProgresso.Parent = BarraProgresso
MicroBola = Instance.new("Frame")
MicroBola.Size = UDim2.new(0, 6, 0, 6)
MicroBola.Position = UDim2.new(0, 5, 0, 5)
MicroBola.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
MicroBola.BorderSizePixel = 0
MicroBola.ZIndex = 2
MicroBola.Parent = BolaProgresso
PlayerInfo = Instance.new("VideoFrame")
PlayerInfo.Size = UDim2.new(0, 235, 0, 61)
PlayerInfo.Position = UDim2.new(0, 6, 0, 135)
PlayerInfo.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
PlayerInfo.BorderSizePixel = 0
PlayerInfo.Parent = Tela2
FotoAutor = Instance.new("ImageLabel")
FotoAutor.Size = UDim2.new(0, 50, 0, 49)
FotoAutor.Position = UDim2.new(0, 6, 0, 6)
FotoAutor.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
FotoAutor.BorderSizePixel = 0
FotoAutor.Visible = true
FotoAutor.Image = "rbxassetid://130243480255582"
FotoAutor.Parent = PlayerInfo
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(0, 2, 1, 0)
Linha.Position = UDim2.new(0, 63, 0, 0)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = PlayerInfo
Linhah = Instance.new("Frame")
Linhah.Size = UDim2.new(0, 2, 1, 0)
Linhah.Position = UDim2.new(0, 170, 0, 0)
Linhah.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linhah.BorderSizePixel = 0
Linhah.Parent = PlayerInfo
TituloMusica = Instance.new("TextLabel")
TituloMusica.Size = UDim2.new(1, -140, 1, -8)
TituloMusica.Position = UDim2.new(0, 70, 0, 4)
TituloMusica.BackgroundTransparency = 1
TituloMusica.TextColor3 = Color3.fromRGB(255, 255, 255)
TituloMusica.Font = Enum.Font.SourceSansBold
TituloMusica.TextScaled = true
TituloMusica.RichText = true
TituloMusica.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.Hey .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.Play .. "</font>"
TituloMusica.Parent = PlayerInfo
Disco = Instance.new("ImageLabel")
Disco.Size = UDim2.new(0, 50, 0, 49)
Disco.Position = UDim2.new(0, 179, 0, 6)
Disco.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Disco.BorderSizePixel = 0
Disco.Visible = true
Disco.Image = "rbxassetid://76801681748723"
Disco.ClipsDescendants = true
Disco.Parent = PlayerInfo
Controles = Instance.new("Frame")
Controles.Size = UDim2.new(0, 235, 0, 40)
Controles.Position = UDim2.new(0, 6, 0, 205)
Controles.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Controles.BorderSizePixel = 0
Controles.Parent = Tela2
Voltar = Instance.new("ImageButton")
Voltar.Size = UDim2.new(0, 30, 0, 30)
Voltar.Position = UDim2.new(0, 10, 0.5, -15)
Voltar.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
Voltar.BorderSizePixel = 0
Voltar.Image = "rbxassetid://88757150664292"
Voltar.Parent = Controles
Retroceder = Instance.new("ImageButton")
Retroceder.Size = UDim2.new(0, 30, 0, 30)
Retroceder.Position = UDim2.new(0, 55, 0.5, -15)
Retroceder.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
Retroceder.BorderSizePixel = 0
Retroceder.Image = "rbxassetid://122950454234379"
Retroceder.Parent = Controles
Play = Instance.new("ImageButton")
Play.Size = UDim2.new(0, 30, 0, 30)
Play.Position = UDim2.new(0.5, -15, 0.5, -15)
Play.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
Play.BorderSizePixel = 0
Play.Image = "rbxassetid://110560238983134"
Play.Parent = Controles
Adiantar = Instance.new("ImageButton")
Adiantar.Size = UDim2.new(0, 30, 0, 30)
Adiantar.Position = UDim2.new(1, -85, 0.5, -15)
Adiantar.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
Adiantar.BorderSizePixel = 0
Adiantar.Image = "rbxassetid://102857578902137"
Adiantar.Parent = Controles
Pular = Instance.new("ImageButton")
Pular.Size = UDim2.new(0, 30, 0, 30)
Pular.Position = UDim2.new(1, -40, 0.5, -15)
Pular.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
Pular.BorderSizePixel = 0
Pular.Image = "rbxassetid://82401540450034"
Pular.Parent = Controles
local imageButton2 = Instance.new("ImageButton")
imageButton2.Size = UDim2.new(0.27, 0, 0.37, 0)
imageButton2.AnchorPoint = Vector2.new(1, 1)
imageButton2.Position = UDim2.new(1, -20, 1, -20)
imageButton2.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
imageButton2.BorderSizePixel = 0
imageButton2.BackgroundTransparency = 1
imageButton2.AutoButtonColor = false
imageButton2.Active = true
imageButton2.Visible = false
imageButton2.ZIndex = 3
imageButton2.Parent = nil
Draggable(imageButton2, true)
MiniMusica = Instance.new("ImageLabel")
MiniMusica.Size = UDim2.new(1, 0, 1, 0)
MiniMusica.Position = UDim2.new(0, 0, 0, 0)
MiniMusica.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
MiniMusica.BorderSizePixel = 0
MiniMusica.Visible = true
MiniMusica.ImageRectOffset = Vector2.new(0, 0)
MiniMusica.ImageRectSize = Vector2.new(0, 0)
MiniMusica.Image = "rbxassetid://120329190202259"
MiniMusica.ZIndex = 3
MiniMusica.Parent = imageButton2
MiniVideo = Instance.new("VideoFrame")
MiniVideo.Size = UDim2.new(1, 0, 1, 0)
MiniVideo.Position = UDim2.new(0, 0, 0, 0)
MiniVideo.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
MiniVideo.BorderSizePixel = 0
MiniVideo.Visible = false
MiniVideo.Video = ""
MiniVideo.Volume = 1
MiniVideo.Looped = false
MiniVideo.ZIndex = 3
MiniVideo.Parent = imageButton2
MiniBack = Instance.new("ImageButton")
MiniBack.Size = UDim2.new(0.18, -8, 0.27, 0)
MiniBack.AnchorPoint = Vector2.new(0.5, 1)
MiniBack.Position = UDim2.new(0.105, 0, 0.94, 0)
MiniBack.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
MiniBack.BackgroundTransparency = 0.5
MiniBack.Image = "rbxassetid://122582556337724"
MiniBack.Visible = false
MiniBack.ZIndex = 3
MiniBack.Parent = imageButton2
MiniRetroceder = Instance.new("ImageButton")
MiniRetroceder.Size = UDim2.new(0.18, -8, 0.27, 0)
MiniRetroceder.AnchorPoint = Vector2.new(0.5, 1)
MiniRetroceder.Position = UDim2.new(0.3025, 0, 0.94, 0)
MiniRetroceder.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
MiniRetroceder.BackgroundTransparency = 0.5
MiniRetroceder.Image = "rbxassetid://95993997488260"
MiniRetroceder.Visible = false
MiniRetroceder.ZIndex = 3
MiniRetroceder.Parent = imageButton2
MiniPlay = Instance.new("ImageButton")
MiniPlay.Size = UDim2.new(0.18, -8, 0.27, 0)
MiniPlay.AnchorPoint = Vector2.new(0.5, 1)
MiniPlay.Position = UDim2.new(0.5, 0, 0.94, 0)
MiniPlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
MiniPlay.BackgroundTransparency = 0.5
MiniPlay.Image = "rbxassetid://119936293795425"
MiniPlay.Visible = false
MiniPlay.ZIndex = 3
MiniPlay.Parent = imageButton2
MiniAvancar = Instance.new("ImageButton")
MiniAvancar.Size = UDim2.new(0.18, -8, 0.27, 0)
MiniAvancar.AnchorPoint = Vector2.new(0.5, 1)
MiniAvancar.Position = UDim2.new(0.6975, 0, 0.94, 0)
MiniAvancar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
MiniAvancar.BackgroundTransparency = 0.5
MiniAvancar.Image = "rbxassetid://95582496868769"
MiniAvancar.Visible = false
MiniAvancar.ZIndex = 3
MiniAvancar.Parent = imageButton2
MiniSkip = Instance.new("ImageButton")
MiniSkip.Size = UDim2.new(0.18, -8, 0.27, 0)
MiniSkip.AnchorPoint = Vector2.new(0.5, 1)
MiniSkip.Position = UDim2.new(0.895, 0, 0.94, 0)
MiniSkip.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
MiniSkip.BackgroundTransparency = 0.5
MiniSkip.Image = "rbxassetid://101914600863480"
MiniSkip.Visible = false
MiniSkip.ZIndex = 3
MiniSkip.Parent = imageButton2
TelaCheia = Instance.new("ImageButton")
TelaCheia.Size = UDim2.new(0.18, -8, 0.27, 0)
TelaCheia.AnchorPoint = Vector2.new(0.5, 0)
TelaCheia.Position = UDim2.new(0.105, 0, 0.03, 0)
TelaCheia.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
TelaCheia.BackgroundTransparency = 0.5
TelaCheia.Image = "rbxassetid://73952228795506"
TelaCheia.Visible = false
TelaCheia.ZIndex = 3
TelaCheia.Parent = imageButton2
FecharMini = Instance.new("ImageButton")
FecharMini.Size = UDim2.new(0.18, -8, 0.27, 0)
FecharMini.AnchorPoint = Vector2.new(0.5, 0)
FecharMini.Position = UDim2.new(0.895, 0, 0.03, 0)
FecharMini.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
FecharMini.BackgroundTransparency = 0.5
FecharMini.Image = "rbxassetid://71780293592221"
FecharMini.Visible = false
FecharMini.ZIndex = 3
FecharMini.Parent = imageButton2
TituloEqua = Instance.new("Frame")
TituloEqua.Size = UDim2.new(0, 235, 0, 43)
TituloEqua.Position = UDim2.new(0, 6, 0, 6)
TituloEqua.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
TituloEqua.BorderSizePixel = 0
TituloEqua.Parent = Tela3
NomeEqua = Instance.new("TextLabel")
NomeEqua.Size = UDim2.new(1, 0, 1, 0)
NomeEqua.Position = UDim2.new(0, 0, 0, 0)
NomeEqua.BackgroundTransparency = 1
NomeEqua.Text = Traducao.Equalizador
NomeEqua.TextColor3 = Color3.fromRGB(255, 0, 0)
NomeEqua.Font = Enum.Font.SourceSansBold
NomeEqua.TextScaled = true
NomeEqua.Parent = TituloEqua
EquaFrame = Instance.new("Frame")
EquaFrame.Size = UDim2.new(0, 235, 0, 187)
EquaFrame.Position = UDim2.new(0, 6, 0, 58)
EquaFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
EquaFrame.BorderSizePixel = 0
EquaFrame.Parent = Tela3
NoEquaFrame = Instance.new("Frame")
NoEquaFrame.Size = UDim2.new(0, 235, 0, 129)
NoEquaFrame.Position = UDim2.new(0, 6, 0, 116)
NoEquaFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
NoEquaFrame.BorderSizePixel = 0
NoEquaFrame.Visible = false
NoEquaFrame.Parent = Tela3
Blockedicon = Instance.new("ImageLabel")
Blockedicon.Size = UDim2.new(0, 60, 0, 60)
Blockedicon.AnchorPoint = Vector2.new(0.5, 0.5)
Blockedicon.Position = UDim2.new(0.5, 0, 0.5, -23)
Blockedicon.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
Blockedicon.BackgroundTransparency = 1
Blockedicon.Image = "rbxassetid://140149151607570"
Blockedicon.Parent = NoEquaFrame
ErroEqua = Instance.new("TextLabel")
ErroEqua.Size = UDim2.new(0, 224, 0, 42)
ErroEqua.Position = UDim2.new(0, 5, 0, 82)
ErroEqua.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
ErroEqua.BackgroundTransparency = 0.5
ErroEqua.RichText = true
ErroEqua.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.RecursoTi .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.RecursoTe .. "</font>"
ErroEqua.Font = Enum.Font.SourceSansBold
ErroEqua.TextScaled = true
ErroEqua.Parent = NoEquaFrame
BaseSF = Instance.new("Frame")
BaseSF.Size = UDim2.new(1, 0, 1, -4)
BaseSF.Position = UDim2.new(0, 0, 0, 2)
BaseSF.BackgroundTransparency = 1
BaseSF.BorderSizePixel = 0
BaseSF.ClipsDescendants = true
BaseSF.Parent = EquaFrame
ScrollEqua = Instance.new("ScrollingFrame")
ScrollEqua.Size = UDim2.new(1, -1, 1, 0)
ScrollEqua.Position = UDim2.new(0, 0, 0, 0)
ScrollEqua.BackgroundTransparency = 1
ScrollEqua.BorderSizePixel = 0
ScrollEqua.ScrollBarThickness = 1
ScrollEqua.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollEqua.ScrollBarImageTransparency = 0.5
ScrollEqua.CanvasSize = UDim2.new(0, 0, 0, 1015)
ScrollEqua.CanvasPosition = Vector2.new(0, 0)
ScrollEqua.ScrollingDirection = Enum.ScrollingDirection.Y
ScrollEqua.ScrollingEnabled = true
ScrollEqua.ClipsDescendants = true
ScrollEqua.Parent = BaseSF
Volume = Instance.new("Frame")
Volume.Size = UDim2.new(0, 219, 0, 35)
Volume.Position = UDim2.new(0, 8, 0, 5)
Volume.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Volume.Parent = ScrollEqua
IconeVolume = Instance.new("ImageLabel")
IconeVolume.Size = UDim2.new(0, 35, 0, 35)
IconeVolume.Position = UDim2.new(0, 0, 0, 0)
IconeVolume.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeVolume.BackgroundTransparency = 0
IconeVolume.Image = "rbxassetid://89282663179812"
IconeVolume.Parent = Volume
VolumeBox = Instance.new("TextBox")
VolumeBox.Size = UDim2.new(0, 182, 1, 0)
VolumeBox.Position = UDim2.new(0, 39, 0, 0)
VolumeBox.BackgroundTransparency = 1
VolumeBox.Text = "1"
VolumeBox.PlaceholderText = Traducao.Volume
VolumeBox.TextWrapped = true
VolumeBox.TextColor3 = Color3.fromRGB(255, 255, 255)
VolumeBox.Font = Enum.Font.SourceSansBold
VolumeBox.TextScaled = true
VolumeBox.Parent = Volume
Pitch = Instance.new("Frame")
Pitch.Size = UDim2.new(0, 219, 0, 35)
Pitch.Position = UDim2.new(0, 8, 0, 50)
Pitch.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Pitch.Parent = ScrollEqua
IconePitch = Instance.new("ImageLabel")
IconePitch.Size = UDim2.new(0, 35, 0, 35)
IconePitch.Position = UDim2.new(0, 0, 0, 0)
IconePitch.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconePitch.BackgroundTransparency = 0
IconePitch.Image = "rbxassetid://102339134358611"
IconePitch.Parent = Pitch
PitchBox = Instance.new("TextBox")
PitchBox.Size = UDim2.new(0, 182, 1, 0)
PitchBox.Position = UDim2.new(0, 39, 0, 0)
PitchBox.BackgroundTransparency = 1
PitchBox.Text = "1"
PitchBox.PlaceholderText = "Pitch"
PitchBox.TextWrapped = true
PitchBox.TextColor3 = Color3.fromRGB(255, 255, 255)
PitchBox.Font = Enum.Font.SourceSansBold
PitchBox.TextScaled = true
PitchBox.Parent = Pitch
FrequenciaTitulo = Instance.new("Frame")
FrequenciaTitulo.Size = UDim2.new(0, 219, 0, 25)
FrequenciaTitulo.Position = UDim2.new(0, 8, 0, 105)
FrequenciaTitulo.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
FrequenciaTitulo.BackgroundTransparency = 0.6
FrequenciaTitulo.BorderSizePixel = 1
FrequenciaTitulo.Parent = ScrollEqua
TextoFrenquencia = Instance.new("TextLabel")
TextoFrenquencia.Size = UDim2.new(1, -70, 1, -4)
TextoFrenquencia.Position = UDim2.new(0, 35, 0, 2)
TextoFrenquencia.BackgroundTransparency = 1
TextoFrenquencia.Text = Traducao.Freque
TextoFrenquencia.Font = Enum.Font.Garamond
TextoFrenquencia.TextColor3 = Color3.fromRGB(255, 0, 0)
TextoFrenquencia.TextScaled = true
TextoFrenquencia.Parent = FrequenciaTitulo
Graves = Instance.new("Frame")
Graves.Size = UDim2.new(0, 219, 0, 35)
Graves.Position = UDim2.new(0, 8, 0, 150)
Graves.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Graves.Parent = ScrollEqua
IconeGraves = Instance.new("ImageLabel")
IconeGraves.Size = UDim2.new(0, 35, 0, 35)
IconeGraves.Position = UDim2.new(0, 0, 0, 0)
IconeGraves.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeGraves.BackgroundTransparency = 0
IconeGraves.Image = "rbxassetid://91932971942355"
IconeGraves.Parent = Graves
GravesBox = Instance.new("TextBox")
GravesBox.Size = UDim2.new(0, 182, 1, 0)
GravesBox.Position = UDim2.new(0, 39, 0, 0)
GravesBox.BackgroundTransparency = 1
GravesBox.Text = "1"
GravesBox.PlaceholderText = Traducao.Graves
GravesBox.TextWrapped = true
GravesBox.TextColor3 = Color3.fromRGB(255, 255, 255)
GravesBox.Font = Enum.Font.SourceSansBold
GravesBox.TextScaled = true
GravesBox.Parent = Graves
Medios = Instance.new("Frame")
Medios.Size = UDim2.new(0, 219, 0, 35)
Medios.Position = UDim2.new(0, 8, 0, 195)
Medios.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Medios.Parent = ScrollEqua
IconeMedios = Instance.new("ImageLabel")
IconeMedios.Size = UDim2.new(0, 35, 0, 35)
IconeMedios.Position = UDim2.new(0, 0, 0, 0)
IconeMedios.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeMedios.BackgroundTransparency = 0
IconeMedios.Image = "rbxassetid://91932971942355"
IconeMedios.Parent = Medios
MediosBox = Instance.new("TextBox")
MediosBox.Size = UDim2.new(0, 182, 1, 0)
MediosBox.Position = UDim2.new(0, 39, 0, 0)
MediosBox.BackgroundTransparency = 1
MediosBox.Text = "1"
MediosBox.PlaceholderText = Traducao.Medios
MediosBox.TextWrapped = true
MediosBox.TextColor3 = Color3.fromRGB(255, 255, 255)
MediosBox.Font = Enum.Font.SourceSansBold
MediosBox.TextScaled = true
MediosBox.Parent = Medios
Agudos = Instance.new("Frame")
Agudos.Size = UDim2.new(0, 219, 0, 35)
Agudos.Position = UDim2.new(0, 8, 0, 240)
Agudos.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Agudos.Parent = ScrollEqua
IconeAgudos = Instance.new("ImageLabel")
IconeAgudos.Size = UDim2.new(0, 35, 0, 35)
IconeAgudos.Position = UDim2.new(0, 0, 0, 0)
IconeAgudos.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeAgudos.BackgroundTransparency = 0
IconeAgudos.Image = "rbxassetid://91932971942355"
IconeAgudos.Parent = Agudos
AgudosBox = Instance.new("TextBox")
AgudosBox.Size = UDim2.new(0, 182, 1, 0)
AgudosBox.Position = UDim2.new(0, 39, 0, 0)
AgudosBox.BackgroundTransparency = 1
AgudosBox.Text = "1"
AgudosBox.PlaceholderText = Traducao.Agudos
AgudosBox.TextWrapped = true
AgudosBox.TextColor3 = Color3.fromRGB(255, 255, 255)
AgudosBox.Font = Enum.Font.SourceSansBold
AgudosBox.TextScaled = true
AgudosBox.Parent = Agudos
EfeitosTitulo = Instance.new("Frame")
EfeitosTitulo.Size = UDim2.new(0, 219, 0, 25)
EfeitosTitulo.Position = UDim2.new(0, 8, 0, 295)
EfeitosTitulo.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
EfeitosTitulo.BackgroundTransparency = 0.6
EfeitosTitulo.BorderSizePixel = 1
EfeitosTitulo.Parent = ScrollEqua
TextoEfeitos = Instance.new("TextLabel")
TextoEfeitos.Size = UDim2.new(1, -70, 1, -4)
TextoEfeitos.Position = UDim2.new(0, 35, 0, 2)
TextoEfeitos.BackgroundTransparency = 1
TextoEfeitos.Text = Traducao.Efeitos
TextoEfeitos.Font = Enum.Font.Garamond
TextoEfeitos.TextColor3 = Color3.fromRGB(255, 0, 0)
TextoEfeitos.TextScaled = true
TextoEfeitos.Parent = EfeitosTitulo
Nenhum = Instance.new("ImageButton")
Nenhum.Name = "Nenhum"
Nenhum.Size = UDim2.new(0, 219, 0, 35)
Nenhum.Position = UDim2.new(0, 8, 0, 340)
Nenhum.AutoButtonColor = false
Nenhum.BackgroundColor3 = Color3.fromRGB(139, 0, 0)
Nenhum.Parent = ScrollEqua
IconeNenhum = Instance.new("ImageLabel")
IconeNenhum.Size = UDim2.new(0, 35, 0, 35)
IconeNenhum.Position = UDim2.new(0, 0, 0, 0)
IconeNenhum.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeNenhum.BackgroundTransparency = 0
IconeNenhum.Image = "rbxassetid://130043384241999"
IconeNenhum.Parent = Nenhum
NenhumTexto = Instance.new("TextLabel")
NenhumTexto.Size = UDim2.new(0, 182, 1, 0)
NenhumTexto.Position = UDim2.new(0, 39, 0, 0)
NenhumTexto.BackgroundTransparency = 1
NenhumTexto.Text = Traducao.Nenhum
NenhumTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
NenhumTexto.Font = Enum.Font.SourceSansBold
NenhumTexto.TextScaled = true
NenhumTexto.Parent = Nenhum
Reverb = Instance.new("ImageButton")
Reverb.Name = "Reverb"
Reverb.Size = UDim2.new(0, 219, 0, 35)
Reverb.Position = UDim2.new(0, 8, 0, 385)
Reverb.AutoButtonColor = false
Reverb.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Reverb.Parent = ScrollEqua
IconeReverb = Instance.new("ImageLabel")
IconeReverb.Size = UDim2.new(0, 35, 0, 35)
IconeReverb.Position = UDim2.new(0, 0, 0, 0)
IconeReverb.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeReverb.BackgroundTransparency = 0
IconeReverb.Image = "rbxassetid://72645952367955"
IconeReverb.Parent = Reverb
ReverbTexto = Instance.new("TextLabel")
ReverbTexto.Size = UDim2.new(0, 182, 1, 0)
ReverbTexto.Position = UDim2.new(0, 39, 0, 0)
ReverbTexto.BackgroundTransparency = 1
ReverbTexto.Text = "Reverb"
ReverbTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
ReverbTexto.Font = Enum.Font.SourceSansBold
ReverbTexto.TextScaled = true
ReverbTexto.Parent = Reverb
Echo = Instance.new("ImageButton")
Echo.Name = "Echo"
Echo.Size = UDim2.new(0, 219, 0, 35)
Echo.Position = UDim2.new(0, 8, 0, 430)
Echo.AutoButtonColor = false
Echo.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Echo.Parent = ScrollEqua
IconeEcho = Instance.new("ImageLabel")
IconeEcho.Size = UDim2.new(0, 35, 0, 35)
IconeEcho.Position = UDim2.new(0, 0, 0, 0)
IconeEcho.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeEcho.BackgroundTransparency = 0
IconeEcho.Image = "rbxassetid://72645952367955"
IconeEcho.Parent = Echo
EchoTexto = Instance.new("TextLabel")
EchoTexto.Size = UDim2.new(0, 182, 1, 0)
EchoTexto.Position = UDim2.new(0, 39, 0, 0)
EchoTexto.BackgroundTransparency = 1
EchoTexto.Text = "Echo"
EchoTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
EchoTexto.Font = Enum.Font.SourceSansBold
EchoTexto.TextScaled = true
EchoTexto.Parent = Echo
Distortion = Instance.new("ImageButton")
Distortion.Name = "Distortion"
Distortion.Size = UDim2.new(0, 219, 0, 35)
Distortion.Position = UDim2.new(0, 8, 0, 475)
Distortion.AutoButtonColor = false
Distortion.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Distortion.Parent = ScrollEqua
IconeDistortion = Instance.new("ImageLabel")
IconeDistortion.Size = UDim2.new(0, 35, 0, 35)
IconeDistortion.Position = UDim2.new(0, 0, 0, 0)
IconeDistortion.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeDistortion.Image = "rbxassetid://72645952367955"
IconeDistortion.Parent = Distortion
DistortionTexto = Instance.new("TextLabel")
DistortionTexto.Size = UDim2.new(0, 182, 1, 0)
DistortionTexto.Position = UDim2.new(0, 39, 0, 0)
DistortionTexto.BackgroundTransparency = 1
DistortionTexto.Text = "Distortion"
DistortionTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
DistortionTexto.Font = Enum.Font.SourceSansBold
DistortionTexto.TextScaled = true
DistortionTexto.Parent = Distortion
Chorus = Instance.new("ImageButton")
Chorus.Name = "Chorus"
Chorus.Size = UDim2.new(0, 219, 0, 35)
Chorus.Position = UDim2.new(0, 8, 0, 520)
Chorus.AutoButtonColor = false
Chorus.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Chorus.Parent = ScrollEqua
IconeChorus = Instance.new("ImageLabel")
IconeChorus.Size = UDim2.new(0, 35, 0, 35)
IconeChorus.Position = UDim2.new(0, 0, 0, 0)
IconeChorus.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeChorus.Image = "rbxassetid://72645952367955"
IconeChorus.Parent = Chorus
ChorusTexto = Instance.new("TextLabel")
ChorusTexto.Size = UDim2.new(0, 182, 1, 0)
ChorusTexto.Position = UDim2.new(0, 39, 0, 0)
ChorusTexto.BackgroundTransparency = 1
ChorusTexto.Text = "Chorus"
ChorusTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
ChorusTexto.Font = Enum.Font.SourceSansBold
ChorusTexto.TextScaled = true
ChorusTexto.Parent = Chorus
Flanger = Instance.new("ImageButton")
Flanger.Name = "Flanger"
Flanger.Size = UDim2.new(0, 219, 0, 35)
Flanger.Position = UDim2.new(0, 8, 0, 565)
Flanger.AutoButtonColor = false
Flanger.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Flanger.Parent = ScrollEqua
IconeFlanger = Instance.new("ImageLabel")
IconeFlanger.Size = UDim2.new(0, 35, 0, 35)
IconeFlanger.Position = UDim2.new(0, 0, 0, 0)
IconeFlanger.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeFlanger.Image = "rbxassetid://72645952367955"
IconeFlanger.Parent = Flanger
FlangerTexto = Instance.new("TextLabel")
FlangerTexto.Size = UDim2.new(0, 182, 1, 0)
FlangerTexto.Position = UDim2.new(0, 39, 0, 0)
FlangerTexto.BackgroundTransparency = 1
FlangerTexto.Text = "Flanger"
FlangerTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
FlangerTexto.Font = Enum.Font.SourceSansBold
FlangerTexto.TextScaled = true
FlangerTexto.Parent = Flanger
Tremolo = Instance.new("ImageButton")
Tremolo.Name = "Tremolo"
Tremolo.Size = UDim2.new(0, 219, 0, 35)
Tremolo.Position = UDim2.new(0, 8, 0, 610)
Tremolo.AutoButtonColor = false
Tremolo.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Tremolo.Parent = ScrollEqua
IconeTremolo = Instance.new("ImageLabel")
IconeTremolo.Size = UDim2.new(0, 35, 0, 35)
IconeTremolo.Position = UDim2.new(0, 0, 0, 0)
IconeTremolo.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeTremolo.Image = "rbxassetid://72645952367955"
IconeTremolo.Parent = Tremolo
TremoloTexto = Instance.new("TextLabel")
TremoloTexto.Size = UDim2.new(0, 182, 1, 0)
TremoloTexto.Position = UDim2.new(0, 39, 0, 0)
TremoloTexto.BackgroundTransparency = 1
TremoloTexto.Text = "Tremolo"
TremoloTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
TremoloTexto.Font = Enum.Font.SourceSansBold
TremoloTexto.TextScaled = true
TremoloTexto.Parent = Tremolo
Compressor = Instance.new("ImageButton")
Compressor.Name = "Compressor"
Compressor.Size = UDim2.new(0, 219, 0, 35)
Compressor.Position = UDim2.new(0, 8, 0, 655)
Compressor.AutoButtonColor = false
Compressor.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Compressor.Parent = ScrollEqua
IconeCompressor = Instance.new("ImageLabel")
IconeCompressor.Size = UDim2.new(0, 35, 0, 35)
IconeCompressor.Position = UDim2.new(0, 0, 0, 0)
IconeCompressor.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeCompressor.Image = "rbxassetid://72645952367955"
IconeCompressor.Parent = Compressor
CompressorTexto = Instance.new("TextLabel")
CompressorTexto.Size = UDim2.new(0, 182, 1, 0)
CompressorTexto.Position = UDim2.new(0, 39, 0, 0)
CompressorTexto.BackgroundTransparency = 1
CompressorTexto.Text = "Compressor"
CompressorTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
CompressorTexto.Font = Enum.Font.SourceSansBold
CompressorTexto.TextScaled = true
CompressorTexto.Parent = Compressor
Radio = Instance.new("ImageButton")
Radio.Name = "Radio"
Radio.Size = UDim2.new(0, 219, 0, 35)
Radio.Position = UDim2.new(0, 8, 0, 700)
Radio.AutoButtonColor = false
Radio.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Radio.Parent = ScrollEqua
IconeRadio = Instance.new("ImageLabel")
IconeRadio.Size = UDim2.new(0, 35, 0, 35)
IconeRadio.Position = UDim2.new(0, 0, 0, 0)
IconeRadio.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeRadio.Image = "rbxassetid://72645952367955"
IconeRadio.Parent = Radio
RadioTexto = Instance.new("TextLabel")
RadioTexto.Size = UDim2.new(0, 182, 1, 0)
RadioTexto.Position = UDim2.new(0, 39, 0, 0)
RadioTexto.BackgroundTransparency = 1
RadioTexto.Text = "Radio"
RadioTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
RadioTexto.Font = Enum.Font.SourceSansBold
RadioTexto.TextScaled = true
RadioTexto.Parent = Radio
Cinema = Instance.new("ImageButton")
Cinema.Name = "Cinema"
Cinema.Size = UDim2.new(0, 219, 0, 35)
Cinema.Position = UDim2.new(0, 8, 0, 745)
Cinema.AutoButtonColor = false
Cinema.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Cinema.Parent = ScrollEqua
IconeCinema = Instance.new("ImageLabel")
IconeCinema.Size = UDim2.new(0, 35, 0, 35)
IconeCinema.Position = UDim2.new(0, 0, 0, 0)
IconeCinema.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeCinema.Image = "rbxassetid://72645952367955"
IconeCinema.Parent = Cinema
CinemaTexto = Instance.new("TextLabel")
CinemaTexto.Size = UDim2.new(0, 182, 1, 0)
CinemaTexto.Position = UDim2.new(0, 39, 0, 0)
CinemaTexto.BackgroundTransparency = 1
CinemaTexto.Text = "Cinema"
CinemaTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
CinemaTexto.Font = Enum.Font.SourceSansBold
CinemaTexto.TextScaled = true
CinemaTexto.Parent = Cinema
Underwater = Instance.new("ImageButton")
Underwater.Name = "Underwater"
Underwater.Size = UDim2.new(0, 219, 0, 35)
Underwater.Position = UDim2.new(0, 8, 0, 790)
Underwater.AutoButtonColor = false
Underwater.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Underwater.Parent = ScrollEqua
IconeUnderwater = Instance.new("ImageLabel")
IconeUnderwater.Size = UDim2.new(0, 35, 0, 35)
IconeUnderwater.Position = UDim2.new(0, 0, 0, 0)
IconeUnderwater.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeUnderwater.Image = "rbxassetid://72645952367955"
IconeUnderwater.Parent = Underwater
UnderwaterTexto = Instance.new("TextLabel")
UnderwaterTexto.Size = UDim2.new(0, 182, 1, 0)
UnderwaterTexto.Position = UDim2.new(0, 39, 0, 0)
UnderwaterTexto.BackgroundTransparency = 1
UnderwaterTexto.Text = "Underwater"
UnderwaterTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
UnderwaterTexto.Font = Enum.Font.SourceSansBold
UnderwaterTexto.TextScaled = true
UnderwaterTexto.Parent = Underwater
Kid = Instance.new("ImageButton")
Kid.Name = "Kid"
Kid.Size = UDim2.new(0, 219, 0, 35)
Kid.Position = UDim2.new(0, 8, 0, 835)
Kid.AutoButtonColor = false
Kid.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Kid.Parent = ScrollEqua
IconeKid = Instance.new("ImageLabel")
IconeKid.Size = UDim2.new(0, 35, 0, 35)
IconeKid.Position = UDim2.new(0, 0, 0, 0)
IconeKid.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeKid.BackgroundTransparency = 0
IconeKid.Image = "rbxassetid://72645952367955"
IconeKid.Parent = Kid
KidTexto = Instance.new("TextLabel")
KidTexto.Size = UDim2.new(0, 182, 1, 0)
KidTexto.Position = UDim2.new(0, 39, 0, 0)
KidTexto.BackgroundTransparency = 1
KidTexto.Text = "Kid"
KidTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
KidTexto.Font = Enum.Font.SourceSansBold
KidTexto.TextScaled = true
KidTexto.Parent = Kid
Robot = Instance.new("ImageButton")
Robot.Name = "Robot"
Robot.Size = UDim2.new(0, 219, 0, 35)
Robot.Position = UDim2.new(0, 8, 0, 880)
Robot.AutoButtonColor = false
Robot.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Robot.Parent = ScrollEqua
IconeRobot = Instance.new("ImageLabel")
IconeRobot.Size = UDim2.new(0, 35, 0, 35)
IconeRobot.Position = UDim2.new(0, 0, 0, 0)
IconeRobot.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeRobot.BackgroundTransparency = 0
IconeRobot.Image = "rbxassetid://72645952367955"
IconeRobot.Parent = Robot
RobotTexto = Instance.new("TextLabel")
RobotTexto.Size = UDim2.new(0, 182, 1, 0)
RobotTexto.Position = UDim2.new(0, 39, 0, 0)
RobotTexto.BackgroundTransparency = 1
RobotTexto.Text = "Bug"
RobotTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
RobotTexto.Font = Enum.Font.SourceSansBold
RobotTexto.TextScaled = true
RobotTexto.Parent = Robot
Slowed = Instance.new("ImageButton")
Slowed.Name = "Slowed"
Slowed.Size = UDim2.new(0, 219, 0, 35)
Slowed.Position = UDim2.new(0, 8, 0, 925)
Slowed.AutoButtonColor = false
Slowed.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Slowed.Parent = ScrollEqua
IconeSlowed = Instance.new("ImageLabel")
IconeSlowed.Size = UDim2.new(0, 35, 0, 35)
IconeSlowed.Position = UDim2.new(0, 0, 0, 0)
IconeSlowed.BackgroundColor3 = Color3.fromRGB(37, 33, 32)
IconeSlowed.BackgroundTransparency = 0
IconeSlowed.Image = "rbxassetid://72645952367955"
IconeSlowed.Parent = Slowed
SlowedTexto = Instance.new("TextLabel")
SlowedTexto.Size = UDim2.new(0, 182, 1, 0)
SlowedTexto.Position = UDim2.new(0, 39, 0, 0)
SlowedTexto.BackgroundTransparency = 1
SlowedTexto.Text = "Slowed"
SlowedTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
SlowedTexto.Font = Enum.Font.SourceSansBold
SlowedTexto.TextScaled = true
SlowedTexto.Parent = Slowed
ResetarEqua = Instance.new("ImageButton")
ResetarEqua.Name = "Resetar"
ResetarEqua.Size = UDim2.new(0, 219, 0, 35)
ResetarEqua.Position = UDim2.new(0, 8, 0, 975)
ResetarEqua.AutoButtonColor = false
ResetarEqua.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
ResetarEqua.Parent = ScrollEqua
ResetarTexto = Instance.new("TextLabel")
ResetarTexto.Size = UDim2.new(1, 0, 1, 0)
ResetarTexto.Position = UDim2.new(0, 0, 0, 0)
ResetarTexto.BackgroundTransparency = 1
ResetarTexto.Text = "Reset"
ResetarTexto.TextColor3 = Color3.fromRGB(255, 0, 0)
ResetarTexto.Font = Enum.Font.SourceSansBold
ResetarTexto.TextScaled = true
ResetarTexto.Parent = ResetarEqua
Pesquisa = Instance.new("Frame")
Pesquisa.Size = UDim2.new(0, 235, 0, 43)
Pesquisa.Position = UDim2.new(0, 6, 0, 6)
Pesquisa.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Pesquisa.BorderSizePixel = 0
Pesquisa.Parent = Tela4
Lupa = Instance.new("ImageButton")
Lupa.Size = UDim2.new(0, 43, 0, 43)
Lupa.Position = UDim2.new(0, 0, 0, 0)
Lupa.BackgroundColor3 = Color3.fromRGB(36, 36, 36)
Lupa.Image = "rbxassetid://78857002895466"
Lupa.Active = true
Lupa.Parent = Pesquisa
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(0, 2, 1, 0)
Linha.Position = UDim2.new(0, 43, 0, 0)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = Pesquisa
PesquisarBox = Instance.new("TextBox")
PesquisarBox.Size = UDim2.new(0, 139, 0, 37)
PesquisarBox.Position = UDim2.new(0, 48, 0, 3)
PesquisarBox.Text = ""
PesquisarBox.PlaceholderText = Traducao.Pesquisar
PesquisarBox.TextScaled = true
PesquisarBox.TextWrapped = true
PesquisarBox.ClearTextOnFocus = false
PesquisarBox.TextColor3 = Color3.fromRGB(255, 255, 255)
PesquisarBox.PlaceholderColor3 = Color3.fromRGB(255, 255, 255)
PesquisarBox.BackgroundTransparency = 1
PesquisarBox.Active = true
PesquisarBox.Parent = Pesquisa
Linha2 = Instance.new("Frame")
Linha2.Size = UDim2.new(0, 2, 1, 0)
Linha2.Position = UDim2.new(0, 190, 0, 0)
Linha2.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha2.BorderSizePixel = 0
Linha2.Parent = Pesquisa
Filtro = Instance.new("ImageButton")
Filtro.Size = UDim2.new(0, 33, 0, 33)
Filtro.Position = UDim2.new(0, 197, 0, 5)
Filtro.AutoButtonColor = false
Filtro.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Filtro.Image = "rbxassetid://128216827107080"
Filtro.Parent = Pesquisa
DownloadFrame = Instance.new("Frame")
DownloadFrame.Size = UDim2.new(0, 235, 0, 151)
DownloadFrame.Position = UDim2.new(0, 6, 0, 58)
DownloadFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
DownloadFrame.BorderSizePixel = 0
DownloadFrame.Parent = Tela4
DownloadFrameTexto = Instance.new("TextLabel")
DownloadFrameTexto.Size = UDim2.new(0, 223, 0, 40)
DownloadFrameTexto.Position = UDim2.new(0, 6, 0, 105)
DownloadFrameTexto.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
DownloadFrameTexto.BackgroundTransparency = 0.5
DownloadFrameTexto.RichText = true
DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.PesquiseTitle .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.PesquiseText .. "</font>"
DownloadFrameTexto.Font = Enum.Font.SourceSansBold
DownloadFrameTexto.TextScaled = true
DownloadFrameTexto.Visible = true
DownloadFrameTexto.Parent = DownloadFrame
padding2 = Instance.new("UIPadding")
padding2.PaddingLeft = UDim.new(0, 2)
padding2.PaddingRight = UDim.new(0, 2)
padding2.PaddingTop = UDim.new(0, 2)
padding2.PaddingBottom = UDim.new(0, 2)
padding2.Parent = DownloadFrameTexto
PaginaFrame = Instance.new("Frame")
PaginaFrame.Size = UDim2.new(0, 235, 0, 27)
PaginaFrame.Position = UDim2.new(0, 6, 0, 218)
PaginaFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
PaginaFrame.BorderSizePixel = 0
PaginaFrame.Visible = false
PaginaFrame.Parent = Tela4
ScrollPagina = Instance.new("ScrollingFrame")
ScrollPagina.Size = UDim2.new(1, -6, 1, 0)
ScrollPagina.Position = UDim2.new(0, 3, 0, 0)
ScrollPagina.BackgroundTransparency = 1
ScrollPagina.BorderSizePixel = 0
ScrollPagina.ScrollBarThickness = 1
ScrollPagina.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollPagina.ScrollBarImageTransparency = 0.5
ScrollPagina.CanvasSize = UDim2.new(0, 280, 0, 0)
ScrollPagina.ScrollingDirection = Enum.ScrollingDirection.X
ScrollPagina.ClipsDescendants = true
ScrollPagina.Parent = PaginaFrame
PaginaEsperandoFrame = Instance.new("Frame")
PaginaEsperandoFrame.Size = UDim2.new(0, 235, 0, 27)
PaginaEsperandoFrame.Position = UDim2.new(0, 6, 0, 218)
PaginaEsperandoFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
PaginaEsperandoFrame.BorderSizePixel = 0
PaginaEsperandoFrame.Visible = true
PaginaEsperandoFrame.Parent = Tela4
PaginaEsperandoIcon = Instance.new("ImageLabel")
PaginaEsperandoIcon.Size = UDim2.new(0, 27, 0, 27)
PaginaEsperandoIcon.Position = UDim2.new(0, 0, 0, 0)
PaginaEsperandoIcon.BackgroundTransparency = 1
PaginaEsperandoIcon.Image = "rbxassetid://130610275359163"
PaginaEsperandoIcon.Parent = PaginaEsperandoFrame
PaginaEsperandoText = Instance.new("TextLabel")
PaginaEsperandoText.Size = UDim2.new(1, -36, 1, 0)
PaginaEsperandoText.Position = UDim2.new(0, 32, 0, 0)
PaginaEsperandoText.RichText = true
PaginaEsperandoText.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.RecursoTi .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.NaoPodePagina .. "</font>"
PaginaEsperandoText.TextScaled = true
PaginaEsperandoText.Font = Enum.Font.SourceSansBold
PaginaEsperandoText.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
PaginaEsperandoText.BackgroundTransparency = 1
PaginaEsperandoText.BorderSizePixel = 0
PaginaEsperandoText.Parent = PaginaEsperandoFrame
Aguardando = Instance.new("ImageLabel")
Aguardando.Size = UDim2.new(0, 80, 0, 80)
Aguardando.AnchorPoint = Vector2.new(0.5, 0.5)
Aguardando.Position = UDim2.new(0.5, 2, 0.5, -20)
Aguardando.BackgroundTransparency = 1
Aguardando.Image = "rbxassetid://130321829564804"
Aguardando.Visible = true
Aguardando.Parent = DownloadFrame
Loading = Instance.new("ImageLabel")
Loading.Size = UDim2.new(0, 75, 0, 75)
Loading.AnchorPoint = Vector2.new(0.5, 0.5)
Loading.Position = UDim2.new(0.5, 0, 0.5, -2)
Loading.BackgroundTransparency = 1
Loading.Image = "rbxassetid://124877910068047"
Loading.Visible = false
Loading.Parent = DownloadFrame
SemResultado = Instance.new("ImageLabel")
SemResultado.Size = UDim2.new(0, 80, 0, 80)
SemResultado.AnchorPoint = Vector2.new(0.5, 0.5)
SemResultado.Position = UDim2.new(0.5, 3, 0.5, -20)
SemResultado.BackgroundTransparency = 1
SemResultado.Image = "rbxassetid://94766101394526"
SemResultado.Visible = false
SemResultado.Parent = DownloadFrame
Resultados = Instance.new("Frame")
Resultados.Size = UDim2.new(1, 0, 1, -4)
Resultados.Position = UDim2.new(0, 0, 0, 2)
Resultados.BackgroundTransparency = 1
Resultados.BorderSizePixel = 0
Resultados.ClipsDescendants = true
Resultados.Parent = DownloadFrame
FiltroFrame = Instance.new("Frame")
FiltroFrame.Size = UDim2.new(1, 0, 1, 0)
FiltroFrame.Position = UDim2.new(0, 0, 0, 0)
FiltroFrame.BackgroundTransparency = 1
FiltroFrame.BorderSizePixel = 0
FiltroFrame.Visible = false
FiltroFrame.Parent = Resultados
TituloFiltro = Instance.new("TextLabel")
TituloFiltro.Size = UDim2.new(0, 227, 0, 24)
TituloFiltro.Position = UDim2.new(0, 4, 0, 2)
TituloFiltro.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
TituloFiltro.TextColor3 = Color3.fromRGB(255, 255, 255)
TituloFiltro.BackgroundTransparency = 0.5
TituloFiltro.BorderSizePixel = 0
TituloFiltro.Text = Traducao.Filter
TituloFiltro.TextSize = 12
TituloFiltro.Parent = FiltroFrame
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(1, 0, 0, 2)
Linha.Position = UDim2.new(0, 0, 0, 30)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = FiltroFrame
ScrollFiltro = Instance.new("ScrollingFrame")
ScrollFiltro.Size = UDim2.new(1, -1, 1, -10)
ScrollFiltro.Position = UDim2.new(0, 0, 0, 34)
ScrollFiltro.BackgroundTransparency = 1
ScrollFiltro.BorderSizePixel = 0
ScrollFiltro.ScrollBarThickness = 1
ScrollFiltro.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollFiltro.ScrollBarImageTransparency = 0.5
ScrollFiltro.CanvasSize = UDim2.new(0, 0, 0, 210)
ScrollFiltro.ScrollingDirection = Enum.ScrollingDirection.Y
ScrollFiltro.ClipsDescendants = true
ScrollFiltro.Parent = FiltroFrame
Relevancia = Instance.new("ImageButton")
Relevancia.Size = UDim2.new(0, 221, 0, 35)
Relevancia.Position = UDim2.new(0, 7, 0, 5)
Relevancia.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Relevancia.BorderSizePixel = 0
Relevancia.AutoButtonColor = false
Relevancia.Parent = ScrollFiltro
DataUpload = Instance.new("ImageButton")
DataUpload.Size = UDim2.new(0, 221, 0, 35)
DataUpload.Position = UDim2.new(0, 7, 0, 50)
DataUpload.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
DataUpload.BackgroundTransparency = 0
DataUpload.BorderSizePixel = 0
DataUpload.AutoButtonColor = false
DataUpload.Active = true
DataUpload.Parent = ScrollFiltro
Duracao = Instance.new("ImageButton")
Duracao.Size = UDim2.new(0, 221, 0, 35)
Duracao.Position = UDim2.new(0, 7, 0, 95)
Duracao.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Duracao.BorderSizePixel = 0
Duracao.AutoButtonColor = false
Duracao.Parent = ScrollFiltro
IconeRelevancia = Instance.new("ImageLabel")
IconeRelevancia.Size = UDim2.new(0, 35, 0, 35)
IconeRelevancia.Position = UDim2.new(0, 0, 0, 0)
IconeRelevancia.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconeRelevancia.BackgroundTransparency = 0
IconeRelevancia.Image = "rbxassetid://86663364934636"
IconeRelevancia.Parent = Relevancia
IconeDataUpload = Instance.new("ImageLabel")
IconeDataUpload.Size = UDim2.new(0, 35, 0, 35)
IconeDataUpload.Position = UDim2.new(0, 0, 0, 0)
IconeDataUpload.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconeDataUpload.BackgroundTransparency = 0
IconeDataUpload.Image = "rbxassetid://102239634857456"
IconeDataUpload.ImageTransparency = 0
IconeDataUpload.Parent = DataUpload
IconeDuracao = Instance.new("ImageLabel")
IconeDuracao.Size = UDim2.new(0, 35, 0, 35)
IconeDuracao.Position = UDim2.new(0, 0, 0, 0)
IconeDuracao.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconeDuracao.BackgroundTransparency = 0
IconeDuracao.Image = "rbxassetid://124803568759863"
IconeDuracao.Parent = Duracao
RelevanciaTexto = Instance.new("TextLabel")
RelevanciaTexto.Size = UDim2.new(0, 178, 1, 0)
RelevanciaTexto.Position = UDim2.new(0, 39, 0, 0)
RelevanciaTexto.BackgroundTransparency = 1
RelevanciaTexto.Text = Traducao.Order .. "\n" .. Traducao.Relevance
RelevanciaTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
RelevanciaTexto.Font = Enum.Font.SourceSansBold
RelevanciaTexto.TextScaled = true
RelevanciaTexto.Parent = Relevancia
DataUploadTexto = Instance.new("TextLabel")
DataUploadTexto.Size = UDim2.new(0, 178, 1, 0)
DataUploadTexto.Position = UDim2.new(0, 39, 0, 0)
DataUploadTexto.BackgroundTransparency = 1
DataUploadTexto.Text = Traducao.UploaDate .. "\n" .. Traducao.Any
DataUploadTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
DataUploadTexto.Font = Enum.Font.SourceSansBold
DataUploadTexto.TextScaled = true
DataUploadTexto.Parent = DataUpload
DuracaoTexto = Instance.new("TextLabel")
DuracaoTexto.Size = UDim2.new(0, 178, 1, 0)
DuracaoTexto.Position = UDim2.new(0, 39, 0, 0)
DuracaoTexto.BackgroundTransparency = 1
DuracaoTexto.Text = Traducao.Duration .. "\n" .. Traducao.Any
DuracaoTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
DuracaoTexto.Font = Enum.Font.SourceSansBold
DuracaoTexto.TextScaled = true
DuracaoTexto.Parent = Duracao
AplicarFiltro = Instance.new("ImageButton")
AplicarFiltro.Size = UDim2.new(0, 100, 0, 35)
AplicarFiltro.Position = UDim2.new(0, 7, 0, 145)
AplicarFiltro.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
AplicarFiltro.BackgroundTransparency = 0.9
AplicarFiltro.BorderSizePixel = 0
AplicarFiltro.AutoButtonColor = false
AplicarFiltro.Parent = ScrollFiltro
RemoverFiltro = Instance.new("ImageButton")
RemoverFiltro.Size = UDim2.new(0, 100, 0, 35)
RemoverFiltro.Position = UDim2.new(0, 128, 0, 145)
RemoverFiltro.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
RemoverFiltro.BackgroundTransparency = 0.9
RemoverFiltro.BorderSizePixel = 0
RemoverFiltro.AutoButtonColor = false
RemoverFiltro.Parent = ScrollFiltro
NomeAplicarFiltro = Instance.new("TextLabel")
NomeAplicarFiltro.Size = UDim2.new(1, -8, 1, -8)
NomeAplicarFiltro.Position = UDim2.new(0, 4, 0, 4)
NomeAplicarFiltro.BackgroundTransparency = 1
NomeAplicarFiltro.Text = Traducao.AplicarF
NomeAplicarFiltro.TextColor3 = Color3.fromRGB(20, 20, 20)
NomeAplicarFiltro.Font = Enum.Font.SourceSansBold
NomeAplicarFiltro.TextScaled = true
NomeAplicarFiltro.Parent = AplicarFiltro
NomeRemoverFiltro = Instance.new("TextLabel")
NomeRemoverFiltro.Size = UDim2.new(1, -8, 1, -8)
NomeRemoverFiltro.Position = UDim2.new(0, 4, 0, 4)
NomeRemoverFiltro.BackgroundTransparency = 1
NomeRemoverFiltro.Text = Traducao.RemoverF
NomeRemoverFiltro.TextColor3 = Color3.fromRGB(20, 20, 20)
NomeRemoverFiltro.Font = Enum.Font.SourceSansBold
NomeRemoverFiltro.TextScaled = true
NomeRemoverFiltro.Parent = RemoverFiltro
Formato = Instance.new("Frame")
Formato.Size = UDim2.new(1, 0, 1, 0)
Formato.Position = UDim2.new(0, 0, 0, 0)
Formato.BackgroundTransparency = 1
Formato.BorderSizePixel = 0
Formato.Visible = false
Formato.Parent = Resultados
TituloFormato = Instance.new("TextLabel")
TituloFormato.Size = UDim2.new(0, 227, 0, 24)
TituloFormato.Position = UDim2.new(0, 4, 0, 2)
TituloFormato.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
TituloFormato.TextColor3 = Color3.fromRGB(255, 255, 255)
TituloFormato.BackgroundTransparency = 0.5
TituloFormato.BorderSizePixel = 0
TituloFormato.Text = Traducao.EscolhaFor
TituloFormato.TextSize = 12
TituloFormato.Parent = Formato
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(1, 0, 0, 2)
Linha.Position = UDim2.new(0, 0, 0, 30)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = Formato
Thumbfor = Instance.new("ImageLabel")
Thumbfor.Size = UDim2.new(0, 85, 0, 50)
Thumbfor.Position = UDim2.new(0, 7, 0, 39)
Thumbfor.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Thumbfor.Image = "rbxassetid://0"
Thumbfor.ImageRectOffset = Vector2.new(0, 0)
Thumbfor.ImageRectSize = Vector2.new(0, 0)
Thumbfor.Parent = Formato
Titulofor = Instance.new("Frame")
Titulofor.Size = UDim2.new(0, 127, 0, 50)
Titulofor.Position = UDim2.new(0, 101, 0, 39)
Titulofor.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Titulofor.Parent = Formato
TextoTituloFor = Instance.new("TextLabel")
TextoTituloFor.Size = UDim2.new(1, -10, 1, -10)
TextoTituloFor.Position = UDim2.new(0, 5, 0, 5)
TextoTituloFor.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
TextoTituloFor.BackgroundTransparency = 1
TextoTituloFor.BorderSizePixel = 0
TextoTituloFor.RichText = true
TextoTituloFor.Text = ""
TextoTituloFor.TextScaled = true
TextoTituloFor.Parent = Titulofor
BotaoMp3 = Instance.new("ImageButton")
BotaoMp3.Size = UDim2.new(0, 60, 0, 30)
BotaoMp3.Position = UDim2.new(0, 7, 0, 112)
BotaoMp3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
BotaoMp3.BackgroundTransparency = 0
BotaoMp3.AutoButtonColor = true
BotaoMp3.Parent = Formato
BotaoMp4 = Instance.new("ImageButton")
BotaoMp4.Size = UDim2.new(0, 60, 0, 30)
BotaoMp4.Position = UDim2.new(0, 88, 0, 112)
BotaoMp4.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
BotaoMp4.BackgroundTransparency = 0.9
BotaoMp4.AutoButtonColor = false
BotaoMp4.Parent = Formato
BotaoCancelar = Instance.new("ImageButton")
BotaoCancelar.Size = UDim2.new(0, 60, 0, 30)
BotaoCancelar.Position = UDim2.new(0, 168, 0, 112)
BotaoCancelar.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
BotaoCancelar.Parent = Formato
NomeMp3 = Instance.new("TextLabel")
NomeMp3.Size = UDim2.new(1, -8, 1, -8)
NomeMp3.Position = UDim2.new(0, 4, 0, 4)
NomeMp3.BackgroundTransparency = 1
NomeMp3.Text = Traducao.Musica
NomeMp3.TextColor3 = Color3.fromRGB(0, 191, 255)
NomeMp3.Font = Enum.Font.SourceSansBold
NomeMp3.TextScaled = true
NomeMp3.Parent = BotaoMp3
NomeMp4 = Instance.new("TextLabel")
NomeMp4.Size = UDim2.new(1, -8, 1, -8)
NomeMp4.Position = UDim2.new(0, 4, 0, 4)
NomeMp4.BackgroundTransparency = 1
NomeMp4.Text = "Video"
NomeMp4.TextColor3 = Color3.fromRGB(144, 238, 144)
NomeMp4.Font = Enum.Font.SourceSansBold
NomeMp4.TextScaled = true
NomeMp4.Parent = BotaoMp4
NomeCancel = Instance.new("TextLabel")
NomeCancel.Size = UDim2.new(1, -8, 1, -8)
NomeCancel.Position = UDim2.new(0, 4, 0, 4)
NomeCancel.BackgroundTransparency = 1
NomeCancel.Text = Traducao.Cancelar
NomeCancel.TextColor3 = Color3.fromRGB(178, 55, 34)
NomeCancel.Font = Enum.Font.SourceSansBold
NomeCancel.TextScaled = true
NomeCancel.Parent = BotaoCancelar
Erro = Instance.new("ImageLabel")
Erro.Size = UDim2.new(0, 80, 0, 80)
Erro.AnchorPoint = Vector2.new(0.5, 0.5)
Erro.Position = UDim2.new(0.5, -3, 0.5, -20)
Erro.BackgroundTransparency = 1
Erro.Image = "rbxassetid://80694922314021"
Erro.Visible = false
Erro.Parent = Resultados
Baixando = Instance.new("ImageLabel")
Baixando.Size = UDim2.new(0, 80, 0, 80)
Baixando.AnchorPoint = Vector2.new(0.5, 0.5)
Baixando.Position = UDim2.new(0.5, -3, 0.5, -20)
Baixando.BackgroundTransparency = 1
Baixando.Image = "rbxassetid://76931060119037"
Baixando.Visible = false
Baixando.Parent = Resultados
Concluido = Instance.new("ImageLabel")
Concluido.Size = UDim2.new(0, 77, 0, 77)
Concluido.AnchorPoint = Vector2.new(0.5, 0.5)
Concluido.Position = UDim2.new(0.5, -3, 0.5, -20)
Concluido.BackgroundTransparency = 1
Concluido.Image = "rbxassetid://135264044346021"
Concluido.Visible = false
Concluido.Parent = Resultados
Tutorial = Instance.new("ImageButton")
Tutorial.Size = UDim2.new(0, 25, 0, 25)
Tutorial.Position = UDim2.new(0, 7, 0, 5)
Tutorial.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Tutorial.BorderSizePixel = 0
Tutorial.Visible = false
Tutorial.Parent = Resultados
TutoTexto = Instance.new("TextLabel")
TutoTexto.Size = UDim2.new(1, 0, 1, 0)
TutoTexto.Position = UDim2.new(0, 0, 0, 0)
TutoTexto.BackgroundTransparency = 1
TutoTexto.Text = "?"
TutoTexto.TextColor3 = Color3.fromRGB(188, 11, 35)
TutoTexto.Font = Enum.Font.SourceSansBold
TutoTexto.TextScaled = true
TutoTexto.Parent = Tutorial
Novamente = Instance.new("ImageButton")
Novamente.Size = UDim2.new(0, 25, 0, 25)
Novamente.Position = UDim2.new(0, 203, 0, 5)
Novamente.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Novamente.BorderSizePixel = 0
Novamente.Visible = false
Novamente.Parent = Resultados
FotoNova = Instance.new("ImageLabel")
FotoNova.Size = UDim2.new(0, 18, 0, 18)
FotoNova.Position = UDim2.new(0, 3, 0, 3)
FotoNova.BackgroundTransparency = 1
FotoNova.ImageTransparency = 0
FotoNova.Image = "rbxassetid://95528695645064"
FotoNova.Parent = Novamente
ScrollDownload = Instance.new("ScrollingFrame")
ScrollDownload.Size = UDim2.new(1, -1, 1, 0)
ScrollDownload.Position = UDim2.new(0, 0, 0, 0)
ScrollDownload.BackgroundTransparency = 1
ScrollDownload.BorderSizePixel = 0
ScrollDownload.ScrollBarThickness = 1
ScrollDownload.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollDownload.ScrollBarImageTransparency = 0.5
ScrollDownload.CanvasSize = UDim2.new(0, 0, 0, 0)
ScrollDownload.CanvasPosition = Vector2.new(0, 0)
ScrollDownload.ScrollingDirection = Enum.ScrollingDirection.Y
ScrollDownload.ClipsDescendants = true
ScrollDownload.Visible = false
ScrollDownload.Parent = Resultados
TituloGC = Instance.new("Frame")
TituloGC.Size = UDim2.new(0, 235, 0, 43)
TituloGC.Position = UDim2.new(0, 6, 0, 6)
TituloGC.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
TituloGC.BorderSizePixel = 0
TituloGC.Parent = Tela5
NomeGC = Instance.new("TextLabel")
NomeGC.Size = UDim2.new(1, 0, 1, 0)
NomeGC.Position = UDim2.new(0, 0, 0, 0)
NomeGC.BackgroundTransparency = 1
NomeGC.Text = "Global Chat"
NomeGC.TextColor3 = Color3.fromRGB(255, 0, 0)
NomeGC.Font = Enum.Font.SourceSansBold
NomeGC.TextScaled = true
NomeGC.Parent = TituloGC
GCFrame = Instance.new("Frame")
GCFrame.Size = UDim2.new(0, 235, 0, 187)
GCFrame.Position = UDim2.new(0, 6, 0, 58)
GCFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
GCFrame.BorderSizePixel = 0
GCFrame.Parent = Tela5
Regras = Instance.new("TextButton")
Regras.Size = UDim2.new(0, 19, 0, 19)
Regras.Position = UDim2.new(0, 5, 0, 3)
Regras.Text = "R"
Regras.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
Regras.TextColor3 = Color3.fromRGB(255, 255, 255)
Regras.BackgroundTransparency = 0.5
Regras.Parent = GCFrame
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(1, 0, 0, 2)
Linha.Position = UDim2.new(0, 0, 0, 25)
Linha.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha.BorderSizePixel = 0
Linha.Parent = GCFrame
AvisoGC = Instance.new("TextLabel")
AvisoGC.Size = UDim2.new(0, 177, 0, 19)
AvisoGC.Position = UDim2.new(0, 29, 0, 3)
AvisoGC.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
AvisoGC.BackgroundTransparency = 0.5
AvisoGC.Text = Traducao.Respeito
AvisoGC.TextColor3 = Color3.fromRGB(255, 255, 255)
AvisoGC.Font = Enum.Font.SourceSansBold
AvisoGC.TextScaled = true
AvisoGC.Visible = true
AvisoGC.Parent = GCFrame
padding = Instance.new("UIPadding")
padding.PaddingLeft = UDim.new(0, 3)
padding.PaddingRight = UDim.new(0, 3)
padding.PaddingTop = UDim.new(0, 3)
padding.PaddingBottom = UDim.new(0, 3)
padding.Parent = AvisoGC
NotificarGC = Instance.new("ImageButton")
NotificarGC.Size = UDim2.new(0, 19, 0, 19)
NotificarGC.Position = UDim2.new(0, 211, 0, 3)
NotificarGC.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
NotificarGC.BackgroundTransparency = 0.5
NotificarGC.Parent = GCFrame
Sino = Instance.new("ImageLabel")
Sino.Size = UDim2.new(0, 17, 0, 16)
Sino.Position = UDim2.new(0, 1, 0, 1)
Sino.Image = "rbxassetid://115374069603142"
Sino.BackgroundTransparency = 1
Sino.Parent = NotificarGC
EsperandoIMG = Instance.new("ImageLabel")
EsperandoIMG.Size = UDim2.new(0, 90, 0, 90)
EsperandoIMG.AnchorPoint = Vector2.new(0.5, 0.5)
EsperandoIMG.Position = UDim2.new(0.5, -3, 0.5, -5)
EsperandoIMG.BackgroundTransparency = 1
EsperandoIMG.Image = "rbxassetid://18836713445"
EsperandoIMG.Visible = true
EsperandoIMG.Parent = GCFrame
BaseFinalGC = Instance.new("Frame")
BaseFinalGC.Size = UDim2.new(0, 40, 0, 40)
BaseFinalGC.AnchorPoint = Vector2.new(0.5, 0.5)
BaseFinalGC.Position = UDim2.new(0.5, 0, 0.5, 26)
BaseFinalGC.BorderSizePixel = 0
BaseFinalGC.BackgroundTransparency = 1
BaseFinalGC.ZIndex = 2
BaseFinalGC.ClipsDescendants = true
BaseFinalGC.Parent = GCFrame
FinalGC = Instance.new("ImageButton")
FinalGC.Size = UDim2.new(0, 32, 0, 32)
FinalGC.Position = UDim2.new(0, 4, 1, 4)
FinalGC.ZIndex = 2
FinalGC.Image = "rbxassetid://128357204583758"
FinalGC.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
FinalGC.Parent = BaseFinalGC
ScrollGC = Instance.new("ScrollingFrame")
ScrollGC.Size = UDim2.new(1, -2, 1, -73)
ScrollGC.Position = UDim2.new(0, 1, 0, 28)
ScrollGC.BackgroundTransparency = 1
ScrollGC.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollGC.ScrollBarImageTransparency = 0.5
ScrollGC.BorderSizePixel = 0
ScrollGC.ScrollBarThickness = 1
ScrollGC.CanvasSize = UDim2.new(0, 0, 0, 0)
ScrollGC.CanvasPosition = Vector2.new(0, 0)
ScrollGC.ScrollingDirection = Enum.ScrollingDirection.Y
ScrollGC.ClipsDescendants = true
ScrollGC.Visible = false
ScrollGC.AutomaticCanvasSize = Enum.AutomaticSize.Y
ScrollGC.Parent = GCFrame
paddinggc = Instance.new("UIPadding")
paddinggc.PaddingLeft = UDim.new(0, 5)
paddinggc.PaddingRight = UDim.new(0, 5)
paddinggc.PaddingTop = UDim.new(0, 5)
paddinggc.PaddingBottom = UDim.new(0, 5)
paddinggc.Parent = ScrollGC
layoutgc = Instance.new("UIListLayout")
layoutgc.Parent = ScrollGC
layoutgc.SortOrder = Enum.SortOrder.LayoutOrder
layoutgc.Padding = UDim.new(0, 9)
Linha2 = Instance.new("Frame")
Linha2.Size = UDim2.new(1, 0, 0, 2)
Linha2.Position = UDim2.new(0, 0, 0, 143)
Linha2.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Linha2.BorderSizePixel = 0
Linha2.Parent = GCFrame
MsgFrame = Instance.new("Frame")
MsgFrame.Size = UDim2.new(0, 223, 0, 32)
MsgFrame.Position = UDim2.new(0, 6, 0, 150)
MsgFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
MsgFrame.BorderSizePixel = 0
MsgFrame.Parent = GCFrame
MsgErroGC = Instance.new("TextLabel")
MsgErroGC.Size = UDim2.new(0, 215, 0, 28)
MsgErroGC.Position = UDim2.new(0, 4, 0, 2)
MsgErroGC.Text = Traducao.GcKey
MsgErroGC.TextScaled = true
MsgErroGC.TextColor3 = Color3.fromRGB(220, 220, 220)
MsgErroGC.BackgroundTransparency = 1
MsgErroGC.Visible = true
MsgErroGC.Parent = MsgFrame
Traduzir = Instance.new("ImageButton")
Traduzir.Size = UDim2.new(0, 24, 0, 24)
Traduzir.Position = UDim2.new(0, 4, 0, 4)
Traduzir.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Traduzir.Visible = false
Traduzir.Parent = MsgFrame
FotoTradu = Instance.new("ImageLabel")
FotoTradu.Size = UDim2.new(0, 18, 0, 18)
FotoTradu.Position = UDim2.new(0, 3, 0, 3)
FotoTradu.BackgroundTransparency = 1
FotoTradu.ImageTransparency = 0
FotoTradu.Image = "rbxassetid://84867288877251"
FotoTradu.Parent = Traduzir
LinhaTraducao = Instance.new("Frame")
LinhaTraducao.Size = UDim2.new(0, 1, 1, 0)
LinhaTraducao.Position = UDim2.new(0, 32, 0, 0)
LinhaTraducao.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
LinhaTraducao.BorderSizePixel = 0
LinhaTraducao.Visible = false
LinhaTraducao.Parent = MsgFrame
GCBox = Instance.new("TextBox")
GCBox.Size = UDim2.new(0, 151, 0, 28)
GCBox.Position = UDim2.new(0, 36, 0, 2)
GCBox.Text = ""
GCBox.ClearTextOnFocus = false
GCBox.PlaceholderText = Traducao.EnvieGc
GCBox.TextScaled = true
GCBox.TextColor3 = Color3.fromRGB(255, 255, 255)
GCBox.PlaceholderColor3 = Color3.fromRGB(255, 255, 255)
GCBox.BackgroundTransparency = 1
GCBox.Active = false
GCBox.Visible = false
GCBox.Parent = MsgFrame
SendGC = Instance.new("ImageButton")
SendGC.Size = UDim2.new(0, 32, 0, 32)
SendGC.Position = UDim2.new(0, 191, 0, 0)
SendGC.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
SendGC.Visible = false
SendGC.Parent = MsgFrame
Aviao = Instance.new("ImageLabel")
Aviao.Size = UDim2.new(0, 24, 0, 24)
Aviao.Position = UDim2.new(0, 4, 0, 4)
Aviao.BackgroundTransparency = 1
Aviao.ImageTransparency = 0
Aviao.Image = "rbxassetid://111380412941011"
Aviao.Parent = SendGC
TituloPremium = Instance.new("Frame")
TituloPremium.Size = UDim2.new(0, 235, 0, 43)
TituloPremium.Position = UDim2.new(0, 6, 0, 6)
TituloPremium.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
TituloPremium.BorderSizePixel = 0
TituloPremium.Parent = Tela6
NomePremium = Instance.new("TextLabel")
NomePremium.Size = UDim2.new(1, 0, 1, 0)
NomePremium.Position = UDim2.new(0, 0, 0, 0)
NomePremium.BackgroundTransparency = 1
NomePremium.Text = "Premium"
NomePremium.TextColor3 = Color3.fromRGB(255, 255, 0)
NomePremium.Font = Enum.Font.SourceSansBold
NomePremium.TextScaled = true
NomePremium.Parent = TituloPremium
Privilegios = Instance.new("Frame")
Privilegios.Size = UDim2.new(0, 235, 0, 100)
Privilegios.Position = UDim2.new(0, 6, 0, 58)
Privilegios.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Privilegios.BorderSizePixel = 0
Privilegios.Parent = Tela6
BaseSF = Instance.new("Frame")
BaseSF.Size = UDim2.new(1, 0, 1, -4)
BaseSF.Position = UDim2.new(0, 0, 0, 2)
BaseSF.BackgroundTransparency = 1
BaseSF.BorderSizePixel = 0
BaseSF.ClipsDescendants = true
BaseSF.Visible = true
BaseSF.Parent = Privilegios
ScrollPremium = Instance.new("ScrollingFrame")
ScrollPremium.Size = UDim2.new(1, -2, 1, 0)
ScrollPremium.Position = UDim2.new(0, 0, 0, 0)
ScrollPremium.BackgroundTransparency = 1
ScrollPremium.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
ScrollPremium.ScrollBarImageTransparency = 0.5
ScrollPremium.BorderSizePixel = 0
ScrollPremium.ScrollBarThickness = 1
ScrollPremium.CanvasSize = UDim2.new(0, 0, 0, 270)
ScrollPremium.ScrollingDirection = Enum.ScrollingDirection.Y
ScrollPremium.ClipsDescendants = false
ScrollPremium.Parent = BaseSF
Priv1 = Instance.new("ImageButton")
Priv1.Size = UDim2.new(0, 221, 0, 35)
Priv1.Position = UDim2.new(0, 7, 0, 5)
Priv1.BackgroundColor3 = Color3.fromRGB(46, 139, 87)
Priv1.AutoButtonColor = false
Priv1.Parent = ScrollPremium
Priv2 = Instance.new("ImageButton")
Priv2.Size = UDim2.new(0, 221, 0, 35)
Priv2.Position = UDim2.new(0, 7, 0, 50)
Priv2.BackgroundColor3 = Color3.fromRGB(70, 130, 180)
Priv2.AutoButtonColor = false
Priv2.Parent = ScrollPremium
Priv3 = Instance.new("ImageButton")
Priv3.Size = UDim2.new(0, 221, 0, 35)
Priv3.Position = UDim2.new(0, 7, 0, 95)
Priv3.BackgroundColor3 = Color3.fromRGB(72, 61, 139)
Priv3.AutoButtonColor = false
Priv3.Parent = ScrollPremium
Priv4 = Instance.new("ImageButton")
Priv4.Size = UDim2.new(0, 221, 0, 35)
Priv4.Position = UDim2.new(0, 7, 0, 140)
Priv4.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
Priv4.AutoButtonColor = false
Priv4.Parent = ScrollPremium
Priv5 = Instance.new("ImageButton")
Priv5.Size = UDim2.new(0, 221, 0, 35)
Priv5.Position = UDim2.new(0, 7, 0, 185)
Priv5.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
Priv5.AutoButtonColor = false
Priv5.Parent = ScrollPremium
Priv6 = Instance.new("ImageButton")
Priv6.Size = UDim2.new(0, 221, 0, 35)
Priv6.Position = UDim2.new(0, 7, 0, 230)
Priv6.BackgroundColor3 = Color3.fromRGB(255, 165, 0)
Priv6.AutoButtonColor = false
Priv6.Parent = ScrollPremium
IconePriv1 = Instance.new("ImageLabel")
IconePriv1.Size = UDim2.new(0, 35, 0, 35)
IconePriv1.Position = UDim2.new(0, 0, 0, 0)
IconePriv1.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconePriv1.Image = "rbxassetid://140605327166526"
IconePriv1.Parent = Priv1
IconePriv2 = Instance.new("ImageLabel")
IconePriv2.Size = UDim2.new(0, 35, 0, 35)
IconePriv2.Position = UDim2.new(0, 0, 0, 0)
IconePriv2.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconePriv2.Image = "rbxassetid://128999640209878"
IconePriv2.Parent = Priv2
IconePriv3 = Instance.new("ImageLabel")
IconePriv3.Size = UDim2.new(0, 35, 0, 35)
IconePriv3.Position = UDim2.new(0, 0, 0, 0)
IconePriv3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconePriv3.Image = "rbxassetid://126724539196702"
IconePriv3.Parent = Priv3
IconePriv4 = Instance.new("ImageLabel")
IconePriv4.Size = UDim2.new(0, 35, 0, 35)
IconePriv4.Position = UDim2.new(0, 0, 0, 0)
IconePriv4.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconePriv4.Image = "rbxassetid://77651842919295"
IconePriv4.Parent = Priv4
IconePriv5 = Instance.new("ImageLabel")
IconePriv5.Size = UDim2.new(0, 35, 0, 35)
IconePriv5.Position = UDim2.new(0, 0, 0, 0)
IconePriv5.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconePriv5.Image = "rbxassetid://129506682254424"
IconePriv5.Parent = Priv5
IconePriv6 = Instance.new("ImageLabel")
IconePriv6.Size = UDim2.new(0, 35, 0, 35)
IconePriv6.Position = UDim2.new(0, 0, 0, 0)
IconePriv6.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconePriv6.Image = "rbxassetid://135757623745817"
IconePriv6.Parent = Priv6
TextoPriv1 = Instance.new("TextLabel")
TextoPriv1.Size = UDim2.new(0, 160, 1, 0)
TextoPriv1.Position = UDim2.new(0, 45, 0, 0)
TextoPriv1.BackgroundTransparency = 1
TextoPriv1.Text = Traducao.Priv1
TextoPriv1.TextColor3 = Color3.fromRGB(144, 238, 144)
TextoPriv1.Font = Enum.Font.SourceSansBold
TextoPriv1.TextScaled = true
TextoPriv1.Parent = Priv1
TextoPriv2 = Instance.new("TextLabel")
TextoPriv2.Size = UDim2.new(0, 160, 1, 0)
TextoPriv2.Position = UDim2.new(0, 45, 0, 0)
TextoPriv2.BackgroundTransparency = 1
TextoPriv2.Text = Traducao.Priv2
TextoPriv2.TextColor3 = Color3.fromRGB(173, 216, 230)
TextoPriv2.Font = Enum.Font.SourceSansBold
TextoPriv2.TextScaled = true
TextoPriv2.Parent = Priv2
TextoPriv3 = Instance.new("TextLabel")
TextoPriv3.Size = UDim2.new(0, 160, 1, 0)
TextoPriv3.Position = UDim2.new(0, 45, 0, 0)
TextoPriv3.BackgroundTransparency = 1
TextoPriv3.Text = "MiniPlayer"
TextoPriv3.TextColor3 = Color3.fromRGB(186, 85, 211)
TextoPriv3.Font = Enum.Font.SourceSansBold
TextoPriv3.TextScaled = true
TextoPriv3.Parent = Priv3
TextoPriv4 = Instance.new("TextLabel")
TextoPriv4.Size = UDim2.new(0, 160, 1, 0)
TextoPriv4.Position = UDim2.new(0, 45, 0, 0)
TextoPriv4.BackgroundTransparency = 1
TextoPriv4.Text = "Roblox Audio"
TextoPriv4.TextColor3 = Color3.fromRGB(255, 99, 71)
TextoPriv4.Font = Enum.Font.SourceSansBold
TextoPriv4.TextScaled = true
TextoPriv4.Parent = Priv4
TextoPriv5 = Instance.new("TextLabel")
TextoPriv5.Size = UDim2.new(0, 160, 1, 0)
TextoPriv5.Position = UDim2.new(0, 45, 0, 0)
TextoPriv5.BackgroundTransparency = 1
TextoPriv5.Text = "Global Chat"
TextoPriv5.TextColor3 = Color3.fromRGB(255, 255, 255)
TextoPriv5.Font = Enum.Font.SourceSansBold
TextoPriv5.TextScaled = true
TextoPriv5.Parent = Priv5
TextoPriv6 = Instance.new("TextLabel")
TextoPriv6.Size = UDim2.new(0, 160, 1, 0)
TextoPriv6.Position = UDim2.new(0, 45, 0, 0)
TextoPriv6.BackgroundTransparency = 1
TextoPriv6.Text = "Premium UI"
TextoPriv6.TextColor3 = Color3.fromRGB(139, 69, 19)
TextoPriv6.Font = Enum.Font.SourceSansBold
TextoPriv6.TextScaled = true
TextoPriv6.Parent = Priv6
local frame2 = Instance.new("Frame")
frame2.Size = UDim2.new(0, 235, 0, 78)
frame2.Position = UDim2.new(0, 6, 0, 167)
frame2.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
frame2.BorderSizePixel = 0
frame2.Visible = false
frame2.Parent = Tela6
IconeKeyOk = Instance.new("ImageLabel")
IconeKeyOk.Size = UDim2.new(0, 40, 0, 40)
IconeKeyOk.AnchorPoint = Vector2.new(0.5, 0)
IconeKeyOk.Position = UDim2.new(0.5, 0, 0, 2)
IconeKeyOk.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconeKeyOk.BackgroundTransparency = 1
IconeKeyOk.Image = "rbxassetid://132948829118667"
IconeKeyOk.Parent = frame2
PremiumOkTexto = Instance.new("TextLabel")
PremiumOkTexto.Size = UDim2.new(0, 225, 0, 30)
PremiumOkTexto.Position = UDim2.new(0, 5, 0, 44)
PremiumOkTexto.RichText = true
PremiumOkTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.VocePremium .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.VocePremiumTexto .. "</font>"
PremiumOkTexto.TextScaled = true
PremiumOkTexto.Font = Enum.Font.SourceSansBold
PremiumOkTexto.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
PremiumOkTexto.BackgroundTransparency = 0.5
PremiumOkTexto.BorderSizePixel = 0
PremiumOkTexto.Parent = frame2
KeyFrame = Instance.new("Frame")
KeyFrame.Size = UDim2.new(0, 235, 0, 43)
KeyFrame.Position = UDim2.new(0, 6, 0, 167)
KeyFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
KeyFrame.BorderSizePixel = 0
KeyFrame.Visible = true
KeyFrame.Parent = Tela6
SendKey = Instance.new("ImageButton")
SendKey.Size = UDim2.new(0, 43, 0, 43)
SendKey.Position = UDim2.new(0, 0, 0, 0)
SendKey.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
SendKey.Parent = KeyFrame
IconeKey = Instance.new("ImageLabel")
IconeKey.Size = UDim2.new(0, 30, 0, 30)
IconeKey.Position = UDim2.new(0, 6, 0, 6)
IconeKey.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
IconeKey.BackgroundTransparency = 1
IconeKey.Image = "rbxassetid://108124574887969"
IconeKey.Parent = SendKey
KeyBox = Instance.new("TextBox")
KeyBox.Size = UDim2.new(0, 186, 0, 41)
KeyBox.Position = UDim2.new(0, 47, 0, 1)
KeyBox.Text = ""
KeyBox.ClearTextOnFocus = false
KeyBox.PlaceholderText = Traducao.Key
KeyBox.TextScaled = true
KeyBox.TextColor3 = Color3.fromRGB(255, 255, 255)
KeyBox.PlaceholderColor3 = Color3.fromRGB(255, 255, 255)
KeyBox.BackgroundTransparency = 1
KeyBox.Active = true
KeyBox.Parent = KeyFrame
GetKey = Instance.new("ImageButton")
GetKey.Size = UDim2.new(0, 235, 0, 26)
GetKey.Position = UDim2.new(0, 6, 0, 219)
GetKey.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
GetKey.Visible = true
GetKey.Parent = Tela6
SetaES = Instance.new("ImageButton")
SetaES.Size = UDim2.new(0, 26, 0, 26)
SetaES.Position = UDim2.new(0, 0, 0, 0)
SetaES.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
SetaES.Parent = GetKey
SetaDI = Instance.new("ImageButton")
SetaDI.Size = UDim2.new(0, 26, 0, 26)
SetaDI.Position = UDim2.new(0, 209, 0, 0)
SetaDI.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
SetaDI.Parent = GetKey
Esquerda = Instance.new("TextLabel")
Esquerda.Size = UDim2.new(0, 20, 0, 20)
Esquerda.Position = UDim2.new(0, 3, 0, 2)
Esquerda.BackgroundTransparency = 1
Esquerda.Text = "<"
Esquerda.TextColor3 = Color3.fromRGB(0, 0, 0)
Esquerda.Font = Enum.Font.SourceSansBold
Esquerda.TextSize = 25
Esquerda.Parent = SetaES
Direita = Instance.new("TextLabel")
Direita.Size = UDim2.new(0, 20, 0, 20)
Direita.Position = UDim2.new(0, 3, 0, 2)
Direita.BackgroundTransparency = 1
Direita.Text = ">"
Direita.TextColor3 = Color3.fromRGB(0, 0, 0)
Direita.Font = Enum.Font.SourceSansBold
Direita.TextSize = 25
Direita.Parent = SetaDI
GetKeyTexto = Instance.new("TextLabel")
GetKeyTexto.Size = UDim2.new(0, 165, 1, 0)
GetKeyTexto.Position = UDim2.new(0, 35, 0, 0)
GetKeyTexto.BackgroundTransparency = 1
GetKeyTexto.Text = Traducao.Link
GetKeyTexto.TextColor3 = Color3.fromRGB(70, 130, 180)
GetKeyTexto.Font = Enum.Font.SourceSansBold
GetKeyTexto.TextScaled = true
GetKeyTexto.Parent = GetKey
ReportFrame = Instance.new("Frame")
ReportFrame.AnchorPoint = Vector2.new(0.5, 0.5)
ReportFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
ReportFrame.Size = UDim2.new(0, 300, 0, 250)
ReportFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
ReportFrame.BorderSizePixel = 0
ReportFrame.Visible = false
ReportFrame.Parent = screenGui
TituloReportFrame = Instance.new("Frame")
TituloReportFrame.Size = UDim2.new(0, 286, 0, 30)
TituloReportFrame.Position = UDim2.new(0, 7, 0, 6)
TituloReportFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
TituloReportFrame.Parent = ReportFrame
TextoTituloReportFrame = Instance.new("TextLabel")
TextoTituloReportFrame.Size = UDim2.new(1, 0, 1, -4)
TextoTituloReportFrame.Position = UDim2.new(0, 0, 0, 2)
TextoTituloReportFrame.BackgroundTransparency = 1
TextoTituloReportFrame.Text = "Report"
TextoTituloReportFrame.TextColor3 = Color3.fromRGB(255, 255, 255)
TextoTituloReportFrame.TextScaled = true
TextoTituloReportFrame.Font = Enum.Font.Highway
TextoTituloReportFrame.Parent = TituloReportFrame
LinhaReport = Instance.new("Frame")
LinhaReport.Size = UDim2.new(1, 0, 0, 5)
LinhaReport.Position = UDim2.new(0, 0, 0, 42)
LinhaReport.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
LinhaReport.BorderSizePixel = 0
LinhaReport.Parent = ReportFrame
TextoReportFrameFrame = Instance.new("Frame")
TextoReportFrameFrame.Size = UDim2.new(0, 286, 0, 135)
TextoReportFrameFrame.Position = UDim2.new(0, 7, 0, 54)
TextoReportFrameFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
TextoReportFrameFrame.Parent = ReportFrame
TextoReportFrame = Instance.new("TextLabel")
TextoReportFrame.Size = UDim2.new(0, 276, 0, 90)
TextoReportFrame.Position = UDim2.new(0, 5, 0, 5)
TextoReportFrame.BackgroundTransparency = 1
TextoReportFrame.Text = ""
TextoReportFrame.TextXAlignment = Enum.TextXAlignment.Left
TextoReportFrame.TextColor3 = Color3.fromRGB(192, 192, 192)
TextoReportFrame.TextScaled = true
TextoReportFrame.Font = Enum.Font.Highway
TextoReportFrame.Parent = TextoReportFrameFrame
LinhaMotivo = Instance.new("Frame")
LinhaMotivo.Size = UDim2.new(1, 0, 0, 2)
LinhaMotivo.Position = UDim2.new(0, 0, 0, 100)
LinhaMotivo.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
LinhaMotivo.BorderSizePixel = 0
LinhaMotivo.Parent = TextoReportFrameFrame
Motivo = Instance.new("Frame")
Motivo.Size = UDim2.new(0, 274, 0, 23)
Motivo.Position = UDim2.new(0, 6, 0, 107)
Motivo.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Motivo.BorderSizePixel = 0
Motivo.Parent = TextoReportFrameFrame
MotivoBox = Instance.new("TextBox")
MotivoBox.Size = UDim2.new(1, -6, 1, -6)
MotivoBox.Position = UDim2.new(0, 3, 0, 3)
MotivoBox.BackgroundTransparency = 1
MotivoBox.Text = ""
MotivoBox.PlaceholderText = Traducao.MotivoReport
MotivoBox.TextColor3 = Color3.fromRGB(255, 255, 255)
MotivoBox.Font = Enum.Font.SourceSansBold
MotivoBox.TextScaled = true
MotivoBox.ClearTextOnFocus = false
MotivoBox.Parent = Motivo
Denunciar = Instance.new("ImageButton")
Denunciar.Size = UDim2.new(0, 100, 0, 30)
Denunciar.Position = UDim2.new(0, 193, 0, 210)
Denunciar.BackgroundColor3 = Color3.fromRGB(207, 55, 52)
Denunciar.Active = true
Denunciar.Parent = ReportFrame
FotoReport = Instance.new("ImageLabel")
FotoReport.Size = UDim2.new(0, 40, 0, 40)
FotoReport.Position = UDim2.new(0, 131, 0, 200)
FotoReport.BackgroundTransparency = 1
FotoReport.Image = ""
FotoReport.Parent = ReportFrame
CancelarReport = Instance.new("ImageButton")
CancelarReport.Size = UDim2.new(0, 100, 0, 30)
CancelarReport.Position = UDim2.new(0, 7, 0, 210)
CancelarReport.BackgroundColor3 = Color3.fromRGB(127, 127, 127)
CancelarReport.Active = true
CancelarReport.Parent = ReportFrame
DenunciarTexto = Instance.new("TextLabel")
DenunciarTexto.Size = UDim2.new(1, -6, 1, -6)
DenunciarTexto.Position = UDim2.new(0, 3, 0, 3)
DenunciarTexto.BackgroundTransparency = 1
DenunciarTexto.Text = "Report"
DenunciarTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
DenunciarTexto.TextScaled = true
DenunciarTexto.Parent = Denunciar
CancelarReportTexto = Instance.new("TextLabel")
CancelarReportTexto.Size = UDim2.new(1, -6, 1, -6)
CancelarReportTexto.Position = UDim2.new(0, 3, 0, 3)
CancelarReportTexto.BackgroundTransparency = 1
CancelarReportTexto.Text = Traducao.Cancelar
CancelarReportTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
CancelarReportTexto.TextScaled = true
CancelarReportTexto.Parent = CancelarReport
BlurEffect = Instance.new("BlurEffect")
BlurEffect.Size = 0
BlurEffect.Parent = v3
Warn = Instance.new("Frame")
Warn.AnchorPoint = Vector2.new(0.5, 0.5)
Warn.Position = UDim2.new(0.5, 0, 0.5, 0)
Warn.Size = UDim2.new(0, 300, 0, 250)
Warn.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
Warn.BorderSizePixel = 0
Warn.Visible = false
Warn.Parent = screenGui
TituloWarn = Instance.new("Frame")
TituloWarn.Size = UDim2.new(0, 286, 0, 30)
TituloWarn.Position = UDim2.new(0, 7, 0, 6)
TituloWarn.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
TituloWarn.Parent = Warn
TextoTituloWarn = Instance.new("TextLabel")
TextoTituloWarn.Size = UDim2.new(1, 0, 1, -4)
TextoTituloWarn.Position = UDim2.new(0, 0, 0, 2)
TextoTituloWarn.BackgroundTransparency = 1
TextoTituloWarn.Text = Traducao.Aviso
TextoTituloWarn.TextColor3 = Color3.fromRGB(255, 255, 255)
TextoTituloWarn.TextScaled = true
TextoTituloWarn.Font = Enum.Font.Highway
TextoTituloWarn.Parent = TituloWarn
Linha = Instance.new("Frame")
Linha.Size = UDim2.new(1, 0, 0, 5)
Linha.Position = UDim2.new(0, 0, 0, 42)
Linha.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
Linha.BorderSizePixel = 0
Linha.Parent = Warn
TextoWarnFrame = Instance.new("Frame")
TextoWarnFrame.Size = UDim2.new(0, 286, 0, 125)
TextoWarnFrame.Position = UDim2.new(0, 7, 0, 54)
TextoWarnFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
TextoWarnFrame.Parent = Warn
TextoWarn = Instance.new("TextLabel")
TextoWarn.Size = UDim2.new(0, 276, 0, 115)
TextoWarn.Position = UDim2.new(0, 5, 0, 5)
TextoWarn.BackgroundTransparency = 1
TextoWarn.Text = ""
TextoWarn.TextXAlignment = Enum.TextXAlignment.Left
TextoWarn.TextColor3 = Color3.fromRGB(192, 192, 192)
TextoWarn.TextScaled = true
TextoWarn.Font = Enum.Font.Highway
TextoWarn.Parent = TextoWarnFrame
CloseWarn = Instance.new("ImageButton")
CloseWarn.Size = UDim2.new(0, 150, 0, 30)
CloseWarn.AnchorPoint = Vector2.new(0.5, 0.5)
CloseWarn.Position = UDim2.new(0.5, 0, 0, 215)
CloseWarn.BackgroundColor3 = Color3.fromRGB(207, 55, 52)
CloseWarn.BackgroundTransparency = 0
CloseWarn.Parent = Warn
CloseWarnTexto = Instance.new("TextLabel")
CloseWarnTexto.Size = UDim2.new(1, -6, 1, -6)
CloseWarnTexto.Position = UDim2.new(0, 3, 0, 3)
CloseWarnTexto.BackgroundTransparency = 1
CloseWarnTexto.Text = Traducao.FecharAviso
CloseWarnTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseWarnTexto.TextScaled = true
CloseWarnTexto.Parent = CloseWarn

YmpHwid = function()
	return v14
end

YmpClipboard = function(arg)
	if setclipboard_ then
		pcall(function()
			setclipboard_(arg)
		end)
	end
end

YmpRequest = function(...)
	return requestAsync(...)
end

scrolls = { ScrollTodos, ScrollMusicas, ScrollVideos, ScrollRoblox, ScrollFav, ScrollLocal, ScrollPesquisa }

ApiInfo = function(arg)
	local n4 = 0

	while n4 < 8 do
		n4 += 1

		local ok3, result3, result4, result5, result6 = pcall(function()
			local response = game:HttpGet(str3 .. "/info?url=" .. "https://youtu.be/" .. arg)
			local data2 = HttpService:JSONDecode(response)
			return data2.Name, data2.Author, data2.Thumbnail, data2.AuthorUrl
		end)

		if ok3 and result3 then
			return result3, result4, result5, result6
		end
		task.wait(2)
	end

	return nil
end

ApiRoblox = function(arg)
	local n4 = 0

	while n4 < 8 do
		n4 += 1

		local ok3, result3, result4, result5, result6 = pcall(function()
			local response = game:HttpGet(str3 .. "/roblox?assetId=" .. tostring(arg))
			local data2 = HttpService:JSONDecode(response)
			return data2.Name, data2.Creator.Id, data2.Creator.Name, data2.Public
		end)

		if ok3 and result3 then
			return result3, result4, result5, result6
		end
		task.wait(2)
	end

	return nil
end

local flag19 = false
local flag20 = false

processQueue = function()
	if flag7 then
		return
	end
	flag7 = true

	while #tbl7 > 0 do
		table.remove(tbl7, 1)()
	end

	flag7 = false
end

FavoritarFile = function(arg)
	task.spawn(function()
		table.insert(tbl7, function()
			local ok3, result3 = pcall(function()
				return HttpService:JSONDecode(readfile("YouTube Music Player/Internal/Data.json"))
			end)

			local v17 = ok3 and result3
			local tbl12

			if v17 then
				tbl12 = v17
			else
				tbl12 = { { Key = "", Favorites = tbl6 or {} } }
			end

			tbl12[1] = tbl12[1] or { Key = "", Favorites = {} }
			tbl12[1].Favorites = tbl12[1].Favorites or {}
			local favorites = tbl12[1].Favorites

			for _, favorite in ipairs(favorites) do
				if favorite == arg then
					tbl6 = favorites
					return
				end
			end

			table.insert(favorites, arg)
			tbl6 = favorites

			pcall(function()
				writefile("YouTube Music Player/Internal/Data.json", HttpService:JSONEncode(tbl12))
			end)
		end)

		processQueue()
	end)
end

DesfavoritarFile = function(arg)
	task.spawn(function()
		table.insert(tbl7, function()
			local ok3, result3 = pcall(function()
				return HttpService:JSONDecode(readfile("YouTube Music Player/Internal/Data.json"))
			end)

			ok3 = ok3 and result3
			local tbl12

			if ok3 then
				tbl12 = ok3
			else
				tbl12 = { { Key = "", Favorites = tbl6 or {} } }
			end

			tbl12[1] = tbl12[1] or { Key = "", Favorites = {} }
			tbl12[1].Favorites = tbl12[1].Favorites or {}
			local favorites = tbl12[1].Favorites

			for i, favorite in ipairs(favorites) do
				if favorite == arg then
					table.remove(favorites, i)
					break
				end
			end

			tbl6 = favorites

			pcall(function()
				writefile("YouTube Music Player/Internal/Data.json", HttpService:JSONEncode(tbl12))
			end)
		end)

		processQueue()
	end)
end

pcall(function()
	local data2 = HttpService:JSONDecode(readfile("YouTube Music Player/Internal/Data.json"))

	if data2[1] and data2[1].Favorites then
		tbl6 = data2[1].Favorites
	end
end)

local sound2 = Instance.new("Sound")
sound2.Parent = v7
sound2.Looped = false
sound2.Volume = 1
sound2.SoundId = ""
sound2.PlaybackSpeed = 1
getgenv().FLUX_MUSIC_SOUND = sound2
getgenv().FLUX_MUSIC_SAVED_VOL = 1
getgenv().FLUX_MUSIC_MUTED = false
getgenv().FLUX_MUSIC_SET_MUTE = function(shouldMute)
	getgenv().FLUX_MUSIC_MUTED = shouldMute == true
	if shouldMute then
		if sound2.Volume > 0 then
			getgenv().FLUX_MUSIC_SAVED_VOL = sound2.Volume
		end
		pcall(function() sound2.Volume = 0 end)
		pcall(function() if Video then Video.Volume = 0 end end)
		pcall(function() if MiniVideo then MiniVideo.Volume = 0 end end)
	else
		local restore = getgenv().FLUX_MUSIC_SAVED_VOL or 1
		if restore <= 0 then restore = 1 end
		pcall(function() sound2.Volume = restore end)
		pcall(function() if Video then Video.Volume = restore end end)
		pcall(function() if MiniVideo then MiniVideo.Volume = restore end end)
	end
end
Equalizer = Instance.new("EqualizerSoundEffect")
Equalizer.LowGain = 1
Equalizer.MidGain = 1
Equalizer.HighGain = 1
Equalizer.Parent = sound2
VolumesOriginais = {}
MuteCon = nil
Mutado = false

GlobalMute = function(arg)
	pcall(function()
		if arg then
			if Mutado then
				return
			end
			Mutado = true

			local function fn4(arg2)
				pcall(function()
					if not arg2:IsA("Sound") then
						return
					end

					if arg2 == sound2 or arg2 == sound then
						return
					end

					if VolumesOriginais[arg2] == nil then
						VolumesOriginais[arg2] = arg2.Volume
					end

					arg2.Volume = 0
				end)
			end

			for _, descendant in ipairs(game:GetDescendants()) do
				fn4(descendant)
			end

			MuteCon = game.DescendantAdded:Connect(function(descendant)
				if Mutado then
					fn4(descendant)
				end
			end)
		else
			if not Mutado then
				return
			end
			Mutado = false

			if MuteCon then
				MuteCon:Disconnect()
				MuteCon = nil
			end

			for k, v17 in pairs(VolumesOriginais) do
				pcall(function()
					if k and k.Parent and k ~= sound2 then
						k.Volume = v17
					end
				end)
			end

			table.clear(VolumesOriginais)
		end
	end)
end

Mutar.MouseButton1Click:Connect(function()
	if Mutar.Image == "rbxassetid://109518972658686" then
		Mutar.Image = "rbxassetid://139303337799549"
		fn3(Traducao.Mutado, Traducao.SobreMute, 5)
		GlobalMute(true)
	else
		Mutar.Image = "rbxassetid://109518972658686"
		fn3(Traducao.Desmutado, Traducao.SobreUnmute, 5)
		GlobalMute(false)
	end
end)

BibliotecaMusicas = {}
BilbliotecaVideos = {}
BibliotecaRoblox = {}
BibliotecaLocal = {}
Girando = false
Congelado = false
GiroBackup = 1
GiroSpeed = 1

Girar = function(arg)
	if arg then
		Girando = true
		Congelado = false
	else
		Girando = false
		Disco.Rotation = 0
		Congelado = false
	end
end

SetFreeze = function(arg)
	Congelado = arg
end

task.spawn(function()
	while true do
		if Girando and not Congelado and GiroSpeed > 0 then
			local v17 = Disco
			v17.Rotation = v17.Rotation + GiroSpeed
		end

		task.wait(0.02)
	end
end)

formatar = function(arg)
	local n4 = math.floor(arg / 60)
	local n5 = math.floor(arg % 60)
	return string.format("%02d:%02d", n4, n5)
end

Reset = function()
	Rastro.Size = UDim2.new(0, 0, 1, 0)
	BolaProgresso.AnchorPoint = Vector2.new(0, 0.5)
	BolaProgresso.Position = UDim2.new(0, 0, 0.5, 0)
	TimerAtual.Text = "00:00"
end

setProgress = function(arg)
	local n4 = math.clamp(arg, 0, 1)
	Rastro.Size = UDim2.new(n4, 0, 1, 0)
	BolaProgresso.AnchorPoint = Vector2.new(n4, 0.5)
	BolaProgresso.Position = UDim2.new(n4, 0, 0.5, 0)
end

getProgress = function(arg)
	local x = BarraProgresso.AbsolutePosition.X
	local x2 = BarraProgresso.AbsoluteSize.X
	if x2 <= 0 then
		return 0
	end
	return math.clamp((arg - x) / x2, 0, 1)
end

seek = function(arg)
	local v17 = v12
	local flag21 = v12

	if v17 then
		flag21 = v17.TimeLength > 0
	end

	if flag21 then
		TimerAtual.Text = formatar(arg * v17.TimeLength)
	end
end

BarraProgresso.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		local v17 = v12
		local flag21 = v12

		if v17 then
			flag21 = v17.TimeLength > 0
		end

		if flag21 and flag9 then
			flag8 = true
			local v18 = getProgress(input.Position.X)
			setProgress(v18)
			seek(v18)
		end
	end
end)

BolaProgresso.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		local v17 = v12
		local flag21 = v12

		if v17 then
			flag21 = v17.TimeLength > 0
		end

		if flag21 and flag9 then
			flag8 = true
		end
	end
end)

v9.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if flag8 then
			local v17 = v12
			local flag21 = v12

			if v17 then
				flag21 = v17.TimeLength > 0
			end

			if flag21 and flag9 then
				local timeLength = v17.TimeLength
				v17.TimePosition = math.clamp(getProgress(input.Position.X), 0, 0.999) * timeLength
			end

			flag8 = false
		end
	end
end)

v9.InputChanged:Connect(function(input)
	if flag8 then
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local v17 = v12
			local flag21 = v12

			if v17 then
				flag21 = v17.TimeLength > 0
			end

			if flag21 and flag9 then
				local n4 = math.clamp(getProgress(input.Position.X), 0, 0.999)
				setProgress(n4)
				seek(n4)
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.1)
		local v17 = v12
		local flag21 = v12

		if v17 then
			flag21 = v17.TimeLength > 0
		end

		if flag21 and not flag8 then
			local timePosition = v17.TimePosition
			setProgress(timePosition / v17.TimeLength)
			TimerAtual.Text = formatar(timePosition)
		end
	end
end)

Equalizador = function(arg)
	if arg == true then
		EquaFrame.Size = UDim2.new(0, 235, 0, 187)
		NoEquaFrame.Visible = false
		ScrollEqua.ScrollingEnabled = true
	else
		EquaFrame.Size = UDim2.new(0, 235, 0, 49)
		NoEquaFrame.Visible = true
		ScrollEqua.CanvasPosition = Vector2.new(0, 0)
		ScrollEqua.ScrollingEnabled = false
	end
end

Selecionar = function(arg, arg2)
	local tbl12 = { ScrollTodos, ScrollMusicas, ScrollVideos, ScrollRoblox, ScrollFav, ScrollLocal, ScrollPesquisa }
	local v17 = nil

	for _, v18 in ipairs(tbl12) do
		for _, child in ipairs(v18:GetChildren()) do
			if child:IsA("ImageButton") then
				local v19 = string.split(child.Name, ":")
				if v19[1] == arg2 and v19[2] == arg then
					v17 = child
					break
				end
			end
		end

		if not v17 then
			continue
		end
		break
	end

	if not v17 then
		return
	end

	local function fn4(arg3)
		local imageLabel = arg3:FindFirstChildOfClass("ImageLabel")
		arg3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)

		if imageLabel then
			Stroke(imageLabel, 50, 50, 50, 2)
		end

		Stroke(arg3, 50, 50, 50, 2)

		for _, child in ipairs(arg3:GetChildren()) do
			if child:IsA("ImageButton") then
				Stroke(child, 50, 50, 50, 2)
			end
		end
	end

	if BotaoSelecionadoAtual == v17 then
		for _, v18 in ipairs(tbl12) do
			for _, child in ipairs(v18:GetChildren()) do
				if child:IsA("ImageButton") then
					fn4(child)
				end
			end
		end

		BotaoSelecionadoAtual = nil
		return
	end

	for _, v18 in ipairs(tbl12) do
		for _, child in ipairs(v18:GetChildren()) do
			if child:IsA("ImageButton") then
				fn4(child)
			end
		end
	end

	local imageLabel = v17:FindFirstChildOfClass("ImageLabel")
	v17.BackgroundColor3 = Color3.fromRGB(139, 0, 0)

	if imageLabel then
		Stroke(imageLabel, 255, 0, 0, 2)
	end

	Stroke(v17, 255, 0, 0, 2)

	for _, child in ipairs(v17:GetChildren()) do
		if child:IsA("ImageButton") then
			Stroke(child, 255, 0, 0, 2)
		end
	end

	BotaoSelecionadoAtual = v17
end

CurrentMediaId = nil
thumbAtual = nil
BloquearMidia = false

resetSound = function(arg)
	if arg then
		pcall(function()
			arg:Stop()
			arg.SoundId = ""
			arg.TimePosition = 0
		end)
	end
end

resetVideo = function(arg)
	if arg then
		pcall(function()
			arg:Pause()
			arg.Video = ""
			arg.TimePosition = 0
		end)
	end
end

local function fn4(arg, arg2)
	if not arg2 or not arg then
		return
	end

	if BloquearMidia then
		fn3(Traducao.Aguarde, Traducao.DownloadFazendo, 5)
		return
	end
	resetSound(sound2)
	resetVideo(Video)
	resetVideo(MiniVideo)
	BloquearMidia = true
	local n4 = math.random()
	CurrentRequestId = n4
	task.wait(0.05)
	CurrentMediaId = arg2
	thumbAtual = nil
	local currentPlaying = arg .. ":" .. arg2
	Selecionar(arg, arg2)
	local visible = imageButton2.Visible

	if _G.CurrentPlaying == currentPlaying then
		_G.CurrentPlaying = nil
		Reset()
		Play.Image = "rbxassetid://110560238983134"
		MiniPlay.Image = "rbxassetid://119936293795425"
		flag9 = false
		Girar(false)
		Equalizador(true)
		GiroSpeed = GiroBackup
		BloquearMidia = false

		if visible then
			Musica.Image = "rbxassetid://109021809317392"
		else
			Musica.Image = "rbxassetid://120329190202259"
		end

		Musica.ImageRectOffset = Vector2.new(0, 0)
		Musica.ImageRectSize = Vector2.new(0, 0)
		MiniMusica.Image = "rbxassetid://120329190202259"
		MiniMusica.ImageRectOffset = Vector2.new(0, 0)
		MiniMusica.ImageRectSize = Vector2.new(0, 0)
		Musica.Visible = true
		MiniMusica.Visible = true
		Video.Visible = false
		MiniVideo.Visible = false
		TimerTotal.Text = "00:00"
		FotoAutor.Image = "rbxassetid://130243480255582"
		TituloMusica.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.Hey .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.Play .. "</font>"
		return
	end

	_G.CurrentPlaying = currentPlaying
	Play.Image = "rbxassetid://80704722265943"
	MiniPlay.Image = "rbxassetid://110232191351528"
	flag9 = true

	if sound2 then
		pcall(function()
			sound2:Stop()
			sound2.TimePosition = 0
		end)
	end

	if Video then
		pcall(function()
			Video:Pause()
			Video.TimePosition = 0
		end)
	end

	if MiniVideo then
		pcall(function()
			MiniVideo:Pause()
			MiniVideo.TimePosition = 0
		end)
	end

	local function fn5(arg3)
		v12 = arg3 and (visible and MiniVideo or Video) or sound2
		Musica.Visible = true
		MiniMusica.Visible = true
		Video.Visible = arg3 and not visible
		MiniVideo.Visible = arg3 and visible
	end

	local function fn6(arg3, arg4)
		return "<font color=\"rgb(255,255,255)\">" .. arg3 .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.De .. " " .. arg4 .. "</font>"
	end

	local function fn7(arg3)
		local n5 = math.floor(arg3 or 0)
		return string.format("%02d:%02d", math.floor(n5 / 60), n5 % 60)
	end

	local function fn8(arg3)
		local ok3, result3 = pcall(function()
			return getcustomasset(arg3)
		end)

		if ok3 and typeof(result3) == "string" then
			return result3
		end
		return nil
	end

	local function fn9(arg3, arg4)
		local str6 = "YouTube Music Player/Internal/Cache/" .. arg4 .. ".png"
		if isfile(str6) then
			return fn8(str6)
		end

		local ok3 = pcall(function()
			local response = game:HttpGet(arg3)
			if not response or typeof(response) ~= "string" or #response < 50 then
				return
			end
			writefile(str6, response)
		end)

		task.wait(0.08)
		if not ok3 or not isfile(str6) then
			return nil
		end
		return fn8(str6)
	end

	local function fn10()
		if arg == "Musica" then
			for _, v17 in ipairs(BibliotecaMusicas) do
				if v17.id == arg2 then
					return v17
				end
			end
		elseif arg == "Video" then
			for _, v17 in ipairs(BilbliotecaVideos) do
				if v17.id == arg2 then
					return v17
				end
			end
		elseif arg == "Roblox" then
			for _, v17 in ipairs(BibliotecaRoblox) do
				if v17.id == arg2 then
					return v17
				end
			end
		elseif arg == "Local" then
			for _, v17 in ipairs(BibliotecaLocal) do
				if v17.name == arg2 then
					return v17
				end
			end
		end
	end

	local v17 = fn10()
	if not v17 then
		return
	end
	TimerTotal.Text = "00:00"
	Girar(true)

	if arg == "Musica" or arg == "Video" then
		fn5(arg == "Video")
		local v18 = visible and MiniMusica or Musica
		v18.Image = "rbxassetid://108154884074176"
		v18.ImageRectOffset = Vector2.new(0, 0)
		v18.ImageRectSize = Vector2.new(0, 0)
		FotoAutor.Image = "rbxassetid://108154884074176"
		TituloMusica.Text = fn6(v17.name, v17.author)

		task.spawn(function()
			task.wait(0.05)
			if CurrentRequestId ~= n4 then
				return
			end
			local authorUrl = v17.authorUrl and fn9(v17.authorUrl, "author_" .. arg2)
			if CurrentRequestId ~= n4 then
				return
			end
			FotoAutor.Image = authorUrl or "rbxassetid://106804518898726"

			if arg == "Musica" and v17.thumb then
				local v19 = fn9(v17.thumb, "thumb_" .. arg2)
				if CurrentRequestId ~= n4 then
					return
				end

				if v19 then
					v18.Image = v19
					thumbAtual = v19
					v18.ImageRectOffset = Vector2.new(0, 45)
					v18.ImageRectSize = Vector2.new(480, 270)
				else
					v18.Image = "rbxassetid://110787075859454"
					v18.ImageRectOffset = Vector2.new(0, 0)
					v18.ImageRectSize = Vector2.new(0, 0)
				end
			end

			BloquearMidia = false
		end)

		if arg == "Musica" then
			pcall(function()
				sound2.SoundId = getcustomasset("YouTube Music Player/Musics/" .. arg2 .. ".mp3")
				sound2:Play()
				Equalizador(true)
				GiroSpeed = GiroBackup

				task.spawn(function()
					local n5 = 0

					while sound2.TimeLength == 0 and n5 < 5 do
						n5 += task.wait(0.1)
					end

					if CurrentRequestId ~= n4 then
						return
					end
					TimerTotal.Text = fn7(sound2.TimeLength)
				end)
			end)
		else
			pcall(function()
				local v19 = getcustomasset("YouTube Music Player/Videos/" .. arg2 .. ".webm")
				local v20 = visible and MiniVideo or Video
				v20.Video = v19
				v20:Play()
				Equalizador(false)
				GiroSpeed = 1

				task.spawn(function()
					local n5 = 0

					while v20.TimeLength == 0 and n5 < 5 do
						n5 += task.wait(0.1)
					end

					if CurrentRequestId ~= n4 then
						return
					end
					TimerTotal.Text = fn7(v20.TimeLength)
				end)
			end)
		end
	elseif arg == "Roblox" then
		fn5(false)
		local v18 = visible and MiniMusica or Musica
		v18.Image = "rbxassetid://100415102639682"
		v18.ImageRectOffset = Vector2.new(0, 0)
		v18.ImageRectSize = Vector2.new(0, 0)
		TituloMusica.Text = "<font color=\"rgb(255,255,255)\">" .. v17.name .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.De .. " " .. v17.creatorName .. "</font>"
		FotoAutor.Image = "https://www.roblox.com/headshot-thumbnail/image?userId=" .. v17.creatorId .. "&width=420&height=420&format=png"

		pcall(function()
			sound2.SoundId = "rbxassetid://" .. arg2
			sound2:Play()
			Equalizador(true)
			GiroSpeed = GiroBackup

			task.spawn(function()
				local n5 = 0

				while sound2.TimeLength == 0 and n5 < 5 do
					n5 += task.wait(0.1)
				end

				if CurrentRequestId ~= n4 then
					return
				end
				TimerTotal.Text = fn7(sound2.TimeLength)
			end)
		end)

		BloquearMidia = false
	elseif arg == "Local" then
		fn5(false)
		local v18 = visible and MiniMusica or Musica
		v18.Image = "rbxassetid://84131152943912"
		v18.ImageRectOffset = Vector2.new(0, 0)
		v18.ImageRectSize = Vector2.new(0, 0)
		TituloMusica.Text = "<font color=\"rgb(255,255,255)\">" .. arg2 .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.In .. " " .. Traducao.LocalTitle .. "</font>"
		FotoAutor.Image = "rbxassetid://99316239950686"

		pcall(function()
			sound2.SoundId = getcustomasset("YouTube Music Player/Local Audios/" .. arg2 .. ".mp3")
			sound2:Play()
			Equalizador(true)
			GiroSpeed = GiroBackup

			task.spawn(function()
				local n5 = 0

				while sound2.TimeLength == 0 and n5 < 5 do
					n5 += task.wait(0.1)
				end

				if CurrentRequestId ~= n4 then
					return
				end
				TimerTotal.Text = fn7(sound2.TimeLength)
			end)
		end)

		BloquearMidia = false
	end
end

SetMiniPlayer = function(visible)
	imageButton2.Visible = visible

	local function fn5(arg)
		if arg then
			pcall(function()
				arg:Pause()
				arg:Stop()
				arg.Video = nil
			end)
		end
	end

	local function fn6(arg)
		local v17 = nil

		pcall(function()
			v17 = getcustomasset(arg)
		end)

		return v17
	end

	local function fn7(arg, arg2)
		if not arg then
			return
		end

		if arg2 then
			arg.ImageRectOffset = Vector2.new(0, 45)
			arg.ImageRectSize = Vector2.new(480, 270)
		else
			arg.ImageRectOffset = Vector2.new(0, 0)
			arg.ImageRectSize = Vector2.new(0, 0)
		end
	end

	local function fn8(arg)
		if arg == "rbxassetid://108154884074176" then
			return "loading"
		end

		if arg == "rbxassetid://110787075859454" then
			return "empty"
		end

		if arg == "rbxassetid://84131152943912" then
			return "special"
		end

		if arg == "rbxassetid://109021809317392" then
			return "mini"
		end

		if arg == "rbxassetid://100415102639682" then
			return "roblox"
		end
		return "default"
	end

	local function fn9(arg, arg2)
		if arg2 == "loading" then
			arg.Image = "rbxassetid://108154884074176"
			fn7(arg, false)
		elseif arg2 == "empty" then
			arg.Image = "rbxassetid://110787075859454"
			fn7(arg, false)
		elseif arg2 == "special" then
			arg.Image = "rbxassetid://84131152943912"
			fn7(arg, false)
		elseif arg2 == "mini" then
			arg.Image = "rbxassetid://109021809317392"
			fn7(arg, false)
		elseif arg2 == "roblox" then
			arg.Image = "rbxassetid://100415102639682"
			fn7(arg, false)
		else
			arg.Image = "rbxassetid://120329190202259"
			fn7(arg, false)
		end
	end

	if visible then
		if Musica then
			Musica.Visible = true
			local v17 = fn8(Musica.Image)
			fn9(MiniMusica, v17)
			Musica.Image = "rbxassetid://109021809317392"
			fn7(Musica, false)
		end

		if MiniMusica then
			MiniMusica.Visible = true

			if thumbAtual then
				MiniMusica.Image = thumbAtual
				fn7(MiniMusica, true)
				Musica.Image = "rbxassetid://109021809317392"
				fn7(Musica, false)
			end
		end

		if Video and Video.Visible then
			local timePosition = Video.TimePosition
			local v17 = fn6("YouTube Music Player/Videos/" .. CurrentMediaId .. ".webm")
			fn5(Video)

			if MiniVideo and v17 then
				fn5(MiniVideo)
				MiniVideo.Visible = true
				MiniVideo.Video = v17
				MiniVideo.TimePosition = timePosition
				MiniVideo:Play()
				v12 = MiniVideo
				Play.Image = "rbxassetid://80704722265943"
				MiniPlay.Image = "rbxassetid://110232191351528"
			end

			Video.Visible = false
		elseif MiniVideo and MiniVideo.Visible then
			Video.Visible = false
		end
	else
		if MiniVideo and MiniVideo.Visible then
			local timePosition = MiniVideo.TimePosition
			local v17 = fn6("YouTube Music Player/Videos/" .. CurrentMediaId .. ".webm")
			fn5(MiniVideo)

			if Video and v17 then
				fn5(Video)
				Video.Visible = true
				Video.Video = v17
				Video.TimePosition = timePosition
				Video:Play()
				v12 = Video
				Play.Image = "rbxassetid://80704722265943"
				MiniPlay.Image = "rbxassetid://110232191351528"
			end
		end

		if Musica then
			Musica.Visible = true

			if MiniMusica then
				MiniMusica.Visible = true
			end

			if MiniMusica then
				local v17 = fn8(MiniMusica.Image)
				fn9(Musica, v17)

				if thumbAtual then
					Musica.Image = thumbAtual
					fn7(Musica, true)
				end
			end
		end
	end
end

SortMedia = function(arg, arg2)
	local attribute = arg:GetAttribute("Build")
	local attribute2 = arg2:GetAttribute("Build")
	if attribute and not attribute2 then
		return true
	end

	if attribute2 and not attribute then
		return false
	end
	local tag = arg:FindFirstChild("tag")
	local tag2 = arg2:FindFirstChild("tag")

	if tag then
		tag = tag.Text:match("^%s*(.-)%s*$"):lower()
	end

	tag = tag or ""

	if tag2 then
		tag2 = tag2.Text:match("^%s*(.-)%s*$"):lower()
	end

	return tag < (tag2 or "")
end

GetScrollAtual = function()
	for _, v17 in ipairs(scrolls) do
		if v17.Visible then
			return v17
		end
	end
end

GetLista = function(arg)
	local tbl12 = {}

	for _, child in ipairs(arg:GetChildren()) do
		if child:IsA("ImageButton") then
			if not child:GetAttribute("Privado") then
				local match, v17 = child.Name:match("(.+):(.+)")

				if match and v17 then
					if not ((v17 == "Video" or v17 == "Roblox") and not flag19) then
						table.insert(tbl12, child)
					end
				end
			end
		end
	end

	table.sort(tbl12, SortMedia)
	return tbl12
end

GetSelecionado = function(arg)
	for _, v17 in ipairs(arg) do
		if v17.BackgroundColor3 == Color3.fromRGB(139, 0, 0) then
			return v17
		end
	end
end

PlayBtn = function(arg)
	local match, v17 = arg.Name:match("(.+):(.+)")

	if match and v17 then
		fn4(v17, match)
	end
end

Pause = function()
	if not v12 or not flag9 then
		return
	end

	if v12:IsA("Sound") then
		if v12.Playing then
			v12:Pause()
			Play.Image = "rbxassetid://110560238983134"
			MiniPlay.Image = "rbxassetid://119936293795425"
			SetFreeze(true)
		else
			v12:Resume()
			Play.Image = "rbxassetid://80704722265943"
			MiniPlay.Image = "rbxassetid://110232191351528"
			SetFreeze(false)
		end
	elseif v12:IsA("VideoFrame") then
		if v12.Playing then
			v12:Pause()
			Play.Image = "rbxassetid://110560238983134"
			MiniPlay.Image = "rbxassetid://119936293795425"
			SetFreeze(true)
		else
			v12:Play()
			Play.Image = "rbxassetid://80704722265943"
			MiniPlay.Image = "rbxassetid://110232191351528"
			SetFreeze(false)
		end
	end
end

Avancar10s = function()
	if not v12 or not flag9 then
		return
	end
	local v17 = v12
	if v17.TimeLength <= 0 then
		return
	end
	local timePosition = v17.TimePosition + 10

	if v17.TimeLength < timePosition then
		timePosition = v17.TimeLength
	end

	v17.TimePosition = timePosition
end

Retroceder10s = function()
	if not v12 or not flag9 then
		return
	end
	local v17 = v12
	if v17.TimeLength <= 0 then
		return
	end
	local timePosition = v17.TimePosition - 10

	if timePosition < 0 then
		timePosition = 0
	end

	v17.TimePosition = timePosition
end

Skip = function()
	local v17 = GetScrollAtual()
	if not v17 then
		fn3(Traducao.Erro, Traducao.NenhumaMidia, 5)
		return
	end
	local v18 = GetLista(v17)
	if #v18 == 0 then
		fn3(Traducao.Erro, Traducao.NenhumaMidia, 5)
		return
	end

	if #v18 == 1 then
		if v18[1].BackgroundColor3 ~= Color3.fromRGB(139, 0, 0) then
			PlayBtn(v18[1])
		end

		return
	end

	local v19 = GetSelecionado(v18)
	if not v19 then
		PlayBtn(v18[1])
		return
	end
	local v20 = nil

	for i, v21 in ipairs(v18) do
		if v21 == v19 then
			v20 = i
			break
		else
			v20 = nil
		end
	end

	local n4 = v20 + 1

	if n4 > #v18 then
		n4 = 1
	end

	PlayBtn(v18[n4])
end

Back = function()
	local v17 = GetScrollAtual()
	if not v17 then
		fn3(Traducao.Erro, Traducao.NenhumaMidia, 5)
		return
	end
	local v18 = GetLista(v17)
	if #v18 == 0 then
		fn3(Traducao.Erro, Traducao.NenhumaMidia, 5)
		return
	end

	if #v18 == 1 then
		if v18[1].BackgroundColor3 ~= Color3.fromRGB(139, 0, 0) then
			PlayBtn(v18[1])
		end

		return
	end

	local v19 = GetSelecionado(v18)
	if not v19 then
		PlayBtn(v18[1])
		return
	end
	local v20 = nil

	for i, v21 in ipairs(v18) do
		if v21 == v19 then
			v20 = i
			break
		else
			v20 = nil
		end
	end

	local n4 = v20 - 1

	if n4 < 1 then
		n4 = #v18
	end

	PlayBtn(v18[n4])
end

EscolherRandom = function(arg)
	local tbl12 = {}
	local v17 = GetSelecionado(arg)

	for _, v18 in ipairs(arg) do
		if v18 ~= v17 and not tbl5[v18] then
			table.insert(tbl12, v18)
		end
	end

	if #tbl12 == 0 then
		tbl5 = {}

		for _, v18 in ipairs(arg) do
			if v18 ~= v17 then
				table.insert(tbl12, v18)
			end
		end
	end

	if #tbl12 == 0 then
		return v17
	end
	local v18 = tbl12[math.random(1, #tbl12)]
	tbl5[v18] = true
	return v18
end

HandleEnded = function(arg)
	if str4 == "nill" then
		return
	end
	task.wait()
	arg.Looped = false
	local v17 = GetScrollAtual()

	if v17 ~= v11 then
		tbl5 = {}
		v11 = v17
	end

	if not v17 then
		fn3(Traducao.PlayMode, Traducao.PlayModeRepetir, 5)
		v12.TimePosition = 0
		v12:Play()
		return
	end

	local v18 = GetLista(v17)

	if #v18 == 0 then
		fn3(Traducao.PlayMode, Traducao.PlayModeRepetir, 5)
		v12.TimePosition = 0
		v12:Play()
		return
	end

	local v19 = GetSelecionado(v18)

	if v19 then
		tbl5[v19] = true
	end

	if #v18 == 1 then
		if not v19 then
			PlayBtn(v18[1])
		else
			fn3(Traducao.PlayMode, Traducao.PlayModeRepetir, 5)
			v12.TimePosition = 0
			v12:Play()
		end

		return
	end

	if str4 == "Random" then
		local v20 = EscolherRandom(v18)

		if v20 then
			PlayBtn(v20)
		end

		return
	end

	Skip()
end

sound2.Ended:Connect(function()
	HandleEnded(sound2)
end)

Video.Ended:Connect(function()
	if Video and Video.Visible then
		HandleEnded(Video)
	end
end)

MiniVideo.Ended:Connect(function()
	if MiniVideo and MiniVideo.Visible then
		HandleEnded(MiniVideo)
	end
end)

Deletar = function(arg, arg2)
	if BloquearMidia then
		fn3(Traducao.Aguarde, Traducao.DownloadFazendo, 5)
		return
	end

	if _G.CurrentPlaying then
		local match, v17 = _G.CurrentPlaying:match("^(.-)%:(.+)$")

		if v17 == arg then
			fn4(match, v17)
		end
	end

	local tbl12 = {
		"YouTube Music Player/Internal/Cache/author_" .. arg .. ".png",
		"YouTube Music Player/Internal/Cache/thumb_" .. arg .. ".png",
	}

	for _, v17 in ipairs({
		"YouTube Music Player/Musics/" .. arg .. ".mp3",
		"YouTube Music Player/Videos/" .. arg .. ".webm",
		"YouTube Music Player/Roblox IDS/" .. arg .. ".rbx",
		"YouTube Music Player/Local Audios/" .. arg .. ".mp3",
	}) do
		if isfile(v17) then
			delfile(v17)
		end
	end

	for _, v17 in ipairs(tbl12) do
		if isfile(v17) then
			delfile(v17)
		end
	end

	for i = #BibliotecaMusicas, 1, -1 do
		if BibliotecaMusicas[i].id == arg then
			table.remove(BibliotecaMusicas, i)
		end
	end

	for i = #BilbliotecaVideos, 1, -1 do
		if BilbliotecaVideos[i].id == arg then
			table.remove(BilbliotecaVideos, i)
		end
	end

	for i = #BibliotecaRoblox, 1, -1 do
		if BibliotecaRoblox[i].id == arg then
			table.remove(BibliotecaRoblox, i)
		end
	end

	for i = #BibliotecaLocal, 1, -1 do
		if BibliotecaLocal[i].name == arg then
			table.remove(BibliotecaLocal, i)
		end
	end

	DesfavoritarFile(arg)
	fn3(Traducao.Excluido, arg2, 8)

	local function fn5(arg3)
		for _, child in ipairs(arg3:GetChildren()) do
			local name = child:IsA("ImageButton") and child.Name and arg

			if name then
				local str6 = arg .. ":"
				name = child.Name:sub(1, #arg + 1) == str6
			end

			if name then
				child:Destroy()
			end
		end
	end

	task.wait(0.1)
	fn5(ScrollTodos)
	fn5(ScrollMusicas)
	fn5(ScrollVideos)
	fn5(ScrollRoblox)
	fn5(ScrollLocal)
	fn5(ScrollFav)
	fn5(ScrollPesquisa)
end

-- https://discord.gg/AwGHNh7Z7T
local function fn5(text2, arg, arg2, arg3)
	local tbl12 = {}
	local imageButton3 = Instance.new("ImageButton")
	imageButton3.Name = arg2 .. ":" .. arg
	imageButton3.Size = UDim2.new(0, 130, 0, 35)
	imageButton3.Position = UDim2.new(0, 5, 0, 5)
	imageButton3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	imageButton3.BackgroundTransparency = 0
	imageButton3.AutoButtonColor = false
	local imageLabel = Instance.new("ImageLabel")
	imageLabel.Size = UDim2.new(0, 31, 0, 35)
	imageLabel.Position = UDim2.new(0, 0, 0, 0)
	imageLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	imageLabel.BackgroundTransparency = 0
	local v17 = ScrollTodos
	local v18

	if arg == "Musica" then
		imageLabel.Image = "rbxassetid://136933987460149"

		if str2 == "Musicas" then
			v18 = ScrollMusicas
		else
			v18 = v17
		end
	elseif arg == "Video" then
		imageLabel.Image = "rbxassetid://105308603886068"

		if str2 == "Videos" then
			v18 = ScrollVideos
		else
			v18 = v17
		end
	elseif arg == "Roblox" then
		imageLabel.Image = "rbxassetid://118724747640040"

		if str2 ~= "Roblox" then
			v18 = v17
		else
			v18 = ScrollRoblox
		end
	elseif arg == "Local" then
		imageLabel.Image = "rbxassetid://93635917640466"

		if str2 ~= "Local" then
			v18 = v17
		else
			v18 = ScrollLocal
		end
	else
		v18 = v17
	end

	imageButton3.Parent = v18
	imageLabel.Parent = imageButton3
	imageLabel.ImageTransparency = 0
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(0, 93, 1, 0)
	textLabel.Position = UDim2.new(0, 34, 0, 0)
	textLabel.BackgroundTransparency = 1
	textLabel.TextScaled = false
	textLabel.TextSize = 10
	textLabel.TextTruncate = Enum.TextTruncate.AtEnd
	textLabel.TextWrapped = false
	textLabel.Name = "tag"
	textLabel.Text = text2
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.Parent = imageButton3
	local imageButton4 = Instance.new("ImageButton")
	imageButton4.Size = UDim2.new(0, 31, 0, 35)
	imageButton4.Position = UDim2.new(1, 4, 0, 0)
	imageButton4.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	imageButton4.Parent = imageButton3
	local v19 = ipairs
	local v20 = tbl6
	local tbl13

	if tbl6 then
		tbl13 = v20
	else
		tbl13 = {}
	end

	local flag21 = false

	for _, v21 in v19(tbl13) do
		if v21 == arg2 then
			flag21 = true
			break
		end
	end

	if flag21 then
		imageButton4.Image = "rbxassetid://122765197997575"
	else
		imageButton4.Image = "rbxassetid://102097543764342"
	end

	local imageButton5 = Instance.new("ImageButton")
	imageButton5.Size = UDim2.new(0, 31, 0, 35)
	imageButton5.Position = UDim2.new(1, 39, 0, 0)
	imageButton5.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	imageButton5.BackgroundTransparency = 0
	imageButton5.Image = "rbxassetid://125370105968945"
	imageButton5.Parent = imageButton3

	if arg2 == "LvvrO6JifEA" then
		imageButton5.ImageTransparency = 0.8
		imageButton5.Active = false
		imageButton3:SetAttribute("Build", true)
	end

	Corner(imageButton3, 5)
	Corner(imageLabel, 5)
	Corner(imageButton4, 5)
	Corner(imageButton5, 5)
	Stroke(imageButton3, 50, 50, 50, 2)
	Stroke(imageLabel, 50, 50, 50, 2)
	Stroke(imageButton4, 50, 50, 50, 2)
	Stroke(imageButton5, 50, 50, 50, 2)

	if arg == "Roblox" and arg3 == false then
		imageButton3:SetAttribute("Privado", true)
		imageButton3.BackgroundTransparency = 0.9
		imageLabel.BackgroundTransparency = 0.9
		imageLabel.ImageTransparency = 0.9
		textLabel.TextColor3 = Color3.fromRGB(20, 20, 20)
	end

	if (arg == "Video" or arg == "Roblox") and not flag19 then
		imageButton3.BackgroundTransparency = 0.9
		imageLabel.BackgroundTransparency = 0.9
		imageLabel.ImageTransparency = 0.9
		textLabel.TextColor3 = Color3.fromRGB(20, 20, 20)
	end

	tbl12[#tbl12 + 1] = imageButton3.MouseButton1Click:Connect(function()
		if arg == "Roblox" and arg3 == false then
			fn3(Traducao.Erro, Traducao.Privado, 10)
			return
		end

		if (arg == "Video" or arg == "Roblox") and not flag19 then
			fn3(Traducao.OpcaoBloqueadaTitle, Traducao.OpcaoBloqueadaText, 10)
		else
			fn4(arg, arg2)
		end
	end)

	tbl12[#tbl12 + 1] = imageButton4.MouseButton1Click:Connect(function()
		if imageButton4.Image == "rbxassetid://122765197997575" then
			imageButton4.Image = "rbxassetid://102097543764342"
			fn3(Traducao.Desfavoritado, text2, 8)
			DesfavoritarFile(arg2)

			if str2 == "Favoritos" then
				local v21 = ScrollTodos

				if arg == "Musica" then
					v21 = ScrollMusicas
				elseif arg == "Video" then
					v21 = ScrollVideos
				elseif arg == "Roblox" then
					v21 = ScrollRoblox
				end

				if imageButton3.Parent ~= v21 then
					imageButton3.Parent = v21
				end
			end
		else
			imageButton4.Image = "rbxassetid://122765197997575"
			fn3(Traducao.Favoritado, text2, 8)
			FavoritarFile(arg2)
		end
	end)

	tbl12[#tbl12 + 1] = imageButton5.MouseButton1Click:Connect(function()
		if not imageButton5.Active then
			return
		end
		Deletar(arg2, textLabel.Text)
	end)

	imageButton3.Destroying:Connect(function()
		for _, v21 in ipairs(tbl12) do
			pcall(function()
				v21:Disconnect()
			end)
		end

		tbl12 = {}
	end)
end

Parent = function(arg)
	local tbl12 = {}

	local v17 = ({
		Musica = ScrollMusicas,
		Video = ScrollVideos,
		Roblox = ScrollRoblox,
		Local = ScrollLocal,
		Todos = ScrollTodos,
		Favoritos = ScrollFav,
	})[arg]

	if not v17 then
		return
	end

	for i = 1, #scrolls do
		local children = scrolls[i]:GetChildren()

		for i2 = 1, #children do
			local v18 = children[i2]

			if v18:IsA("GuiObject") then
				tbl12[#tbl12 + 1] = v18
			end
		end
	end

	if arg == "Todos" then
		for i = 1, #tbl12 do
			tbl12[i].Parent = v17
		end
	elseif arg == "Favoritos" then
		local v18 = tbl6

		for i = 1, #tbl12 do
			local v19 = tbl12[i]
			local match = v19.Name:match("^(.-):")

			if table.find(v18, match) then
				v19.Parent = v17
			end
		end
	else
		for i = 1, #tbl12 do
			local v18 = tbl12[i]
			local match, v19 = v18.Name:match("^(.-):(.+)$")

			if v19 == arg then
				v18.Parent = v17
			end
		end
	end

	v17.CanvasPosition = Vector2.zero
end

AtualizarScroll = function(arg)
	if arg == ScrollLocal and #arg:GetChildren() == 0 then
		arg.Visible = false
		VazioLocal.Visible = true
		ErroPL.Visible = true
		ErroPL.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.LocalTitle .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.LocalText .. "</font>"
		SemResultadoPL.Visible = false
		AguardandoPL.Visible = false
		Vazio.Visible = false
		return
	end

	if #arg:GetChildren() > 0 then
		arg.Visible = true
		Vazio.Visible = false
		VazioLocal.Visible = false
		ErroPL.Visible = false
		SemResultadoPL.Visible = false
		AguardandoPL.Visible = false
	else
		arg.Visible = false
		Vazio.Visible = true
		ErroPL.Visible = true
		ErroPL.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.Vazio .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.VazioTexto .. "</font>"
		SemResultadoPL.Visible = false
		AguardandoPL.Visible = false
		VazioLocal.Visible = false
	end
end

Abas = {
	Todos = {
		parent = "Todos",
		text = function()
			return Traducao.Todos
		end,
		scroll = ScrollTodos,
	},
	Musicas = {
		parent = "Musica",
		text = function()
			return Traducao.Musicas
		end,
		scroll = ScrollMusicas,
	},
	Videos = {
		parent = "Video",
		text = function()
			return "Videos"
		end,
		scroll = ScrollVideos,
	},
	Roblox = {
		parent = "Roblox",
		text = function()
			return "Roblox IDS"
		end,
		scroll = ScrollRoblox,
	},
	Favoritos = {
		parent = "Favoritos",
		text = function()
			return Traducao.Favoritos
		end,
		scroll = ScrollFav,
	},
	Local = {
		parent = "Local",
		text = function()
			return Traducao.LocalTitle
		end,
		scroll = ScrollLocal,
	},
}

Ordem = { "Todos", "Musicas", "Videos", "Roblox", "Favoritos", "Local", "Pesquisar" }

OcultarScrolls = function()
	ScrollTodos.Visible = false
	ScrollMusicas.Visible = false
	ScrollVideos.Visible = false
	ScrollRoblox.Visible = false
	ScrollFav.Visible = false
	ScrollLocal.Visible = false
	ScrollPesquisa.Visible = false
end

ToTab = function(arg)
	str2 = arg
	OcultarScrolls()

	if arg == "Pesquisar" then
		AbaPL.Visible = false
		PesquisaPL.Visible = true
		AguardandoPL.Visible = true
		Vazio.Visible = false
		ErroPL.Visible = true
		PesquisaPL.Text = ""
		VazioLocal.Visible = false
		ErroPL.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.PesquiseTitle .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.PesquiseTextPL .. "</font>"
		return
	end

	local v17 = Abas[arg]
	if not v17 then
		return
	end
	Parent(v17.parent)
	AbaPL.Text = v17.text()
	AbaPL.Visible = true
	PesquisaPL.Visible = false
	AtualizarScroll(v17.scroll)
end

ProximaAba = function(arg)
	local v17 = nil

	for i, v18 in ipairs(Ordem) do
		if v18 == str2 then
			v17 = i
			break
		else
			v17 = nil
		end
	end

	if not v17 then
		return
	end
	local n4 = v17 + arg

	if #Ordem < n4 then
		n4 = 1
	end

	if n4 < 1 then
		n4 = #Ordem
	end

	return Ordem[n4]
end

DireitaPL.MouseButton1Click:Connect(function()
	fn2("88442833509532")
	ToTab(ProximaAba(1))
end)

EsquerdaPL.MouseButton1Click:Connect(function()
	fn2("88442833509532")
	ToTab(ProximaAba(-1))
end)

OrganizarSF = function(arg)
	task.wait()
	local tbl12 = {}

	for _, child in ipairs(arg:GetChildren()) do
		if child:IsA("GuiObject") then
			table.insert(tbl12, child)
		end
	end

	table.sort(tbl12, SortMedia)
	local n4 = 4

	for _, v17 in ipairs(tbl12) do
		v17.Position = UDim2.new(0, 5, 0, n4)
		n4 = n4 + v17.Size.Y.Offset + 5
	end

	arg.CanvasSize = UDim2.new(0, 0, 0, math.max(n4 - 6, 0))
end

Pesquisando = false

PesquisarPL = function(arg)
	local tbl12 = { ScrollTodos, ScrollMusicas, ScrollVideos, ScrollRoblox, ScrollFav, ScrollLocal }
	ScrollPesquisa.CanvasPosition = Vector2.new(0, 0)
	Pesquisando = true

	for _, child in ipairs(ScrollPesquisa:GetChildren()) do
		if child:IsA("ImageButton") then
			child.Parent = ScrollTodos
		end
	end

	Pesquisando = false

	if not arg or arg:match("^%s*$") then
		ScrollPesquisa.Visible = false
		SemResultadoPL.Visible = false
		AguardandoPL.Visible = true
		ErroPL.Visible = true
		ErroPL.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.PesquiseTitle .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.PesquiseTextPL .. "</font>"
		return
	end

	local str6 = arg:lower()
	local visible = false

	for _, v17 in ipairs(tbl12) do
		for _, child in ipairs(v17:GetChildren()) do
			if child:IsA("GuiObject") then
				local tag = child:FindFirstChild("tag")

				if tag and tag.Text then
					if string.find(tag.Text:lower(), str6, 1, true) then
						child.Parent = ScrollPesquisa
						visible = true
					end
				end
			end
		end
	end

	ScrollPesquisa.Visible = visible
	AguardandoPL.Visible = false
	local visible2 = not visible
	SemResultadoPL.Visible = visible2
	ErroPL.Visible = visible2

	if visible2 then
		ErroPL.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.SemResutadoTitle .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.SemResutadoTextPL .. "</font>"
	end
end

Scrolls = {
	Todos = ScrollTodos,
	Musicas = ScrollMusicas,
	Videos = ScrollVideos,
	Roblox = ScrollRoblox,
	Favoritos = ScrollFav,
	Local = ScrollLocal,
}

ConectarScroll = function(arg, arg2)
	arg2.ChildAdded:Connect(function()
		OrganizarSF(arg2)

		if str2 == arg then
			AtualizarScroll(arg2)
		end
	end)

	arg2.ChildRemoved:Connect(function()
		OrganizarSF(arg2)

		if str2 == arg then
			AtualizarScroll(arg2)
		end
	end)
end

for k, v17 in pairs(Scrolls) do
	ConectarScroll(k, v17)
end

ScrollPesquisa.ChildAdded:Connect(function()
	OrganizarSF(ScrollPesquisa)
end)

ScrollPesquisa.ChildRemoved:Connect(function()
	if ScrollPesquisa.Visible and not Pesquisando then
		PesquisarPL(PesquisaPL.Text)
	end
end)

PesquisaPL.Focused:Connect(function()
	PesquisarPL()
end)

PesquisaPL.FocusLost:Connect(function()
	local match = PesquisaPL.Text:match("^%s*(.-)%s*$")
	PesquisaPL.Text = match

	if match ~= "" then
		PesquisarPL(match)
	end
end)

FixNome = function()
	local str6 = "YouTube Music Player/Local Audios"

	for _, v17 in ipairs(listfiles("YouTube Music Player/Local Audios")) do
		pcall(function()
			local match = v17:match("[^/\\]+$")

			if match and match:sub(-4) == ".mp3" then
				local str7 = match:sub(1, -5)

				if #str7 > 90 then
					local str8 = str6 .. "/" .. str7:sub(1, 80) .. "_" .. tostring(math.random(10000, 99999)) .. ".mp3"

					if not isfile(str8) then
						local v18 = readfile(v17)
						writefile(str8, v18)
						delfile(v17)
						local n4 = 0

						while isfile(v17) and n4 < 50 do
							task.wait()
							n4 += 1
						end
					end
				end
			end
		end)
	end
end

UpdatePlaylist = function()
	task.spawn(function()
		local tbl12 = {
			Musics = "YouTube Music Player/Musics",
			Videos = "YouTube Music Player/Videos",
			Roblox = "YouTube Music Player/Roblox IDS",
			Local = "YouTube Music Player/Local Audios",
		}

		FixNome()

		for _, v17 in pairs(tbl12) do
			if not isfolder(v17) then
				makefolder(v17)
			end
		end

		local function fn6(arg)
			local ok3, result3 = pcall(listfiles, arg)
			return ok3 and result3 or {}
		end

		local function fn7(arg)
			return arg:match("[^/\\]+$")
		end

		local function fn8(arg, arg2)
			return arg:gsub(arg2:gsub("%.", "%%."), "")
		end

		local tbl13 = { Musics = {}, Videos = {}, Roblox = {}, Local = {} }

		for _, v17 in pairs(BibliotecaMusicas) do
			tbl13.Musics[v17.id] = true
		end

		for _, v17 in pairs(BilbliotecaVideos) do
			tbl13.Videos[v17.id] = true
		end

		for _, v17 in pairs(BibliotecaRoblox) do
			tbl13.Roblox[v17.id] = true
		end

		for _, v17 in pairs(BibliotecaLocal) do
			tbl13.Local[v17.name] = true
		end

		local tbl14 = { Musics = {}, Videos = {}, Roblox = {}, Local = {} }
		local v17 = ipairs
		local v18 = fn6(tbl12.Musics)

		for _, v19 in v17(v18) do
			local v20 = fn8(fn7(v19), ".mp3")
			tbl14.Musics[v20] = true

			if not tbl13.Musics[v20] then
				task.spawn(function()
					local v21, v22, v23, v24 = ApiInfo(v20)
					if not (v21 and v22 and v23) then
						return
					end
					table.insert(BibliotecaMusicas, { id = v20, name = v21, author = v22, thumb = v23, authorUrl = v24 })
					fn5(v21, "Musica", v20)
				end)
			end
		end

		local v19 = ipairs
		local v20 = fn6(tbl12.Videos)

		for _, v21 in v19(v20) do
			local v22 = fn8(fn7(v21), ".webm")
			tbl14.Videos[v22] = true

			if not tbl13.Videos[v22] then
				task.spawn(function()
					local v23, v24, v25, v26 = ApiInfo(v22)
					if not (v23 and v24 and v25) then
						return
					end
					table.insert(BilbliotecaVideos, { id = v22, name = v23, author = v24, thumb = v25, authorUrl = v26 })
					fn5(v23, "Video", v22)
				end)
			end
		end

		local v21 = ipairs
		local v22 = fn6(tbl12.Roblox)

		for _, v23 in v21(v22) do
			local v24 = fn8(fn7(v23), ".rbx")
			tbl14.Roblox[v24] = true

			if not tbl13.Roblox[v24] then
				task.spawn(function()
					local v25, v26, v27, v28 = ApiRoblox(v24)
					if not (v25 and v26 and v27) then
						return
					end
					table.insert(BibliotecaRoblox, { id = v24, name = v25, creatorId = v26, creatorName = v27 })
					fn5(v25, "Roblox", v24, v28)
				end)
			end
		end

		local v23 = ipairs
		local v24 = fn6(tbl12.Local)

		for _, v25 in v23(v24) do
			local match = fn7(v25):match("^(.*)%.mp3$")
			tbl14.Local[match] = true

			if not tbl13.Local[match] then
				table.insert(BibliotecaLocal, { name = match })
				fn5(match, "Local", match)
			end
		end

		for i = #BibliotecaMusicas, 1, -1 do
			local v25 = BibliotecaMusicas[i]

			if not tbl14.Musics[v25.id] then
				Deletar(v25.id)
				table.remove(BibliotecaMusicas, i)
			end
		end

		for i = #BilbliotecaVideos, 1, -1 do
			local v25 = BilbliotecaVideos[i]

			if not tbl14.Videos[v25.id] then
				Deletar(v25.id)
				table.remove(BilbliotecaVideos, i)
			end
		end

		for i = #BibliotecaRoblox, 1, -1 do
			local v25 = BibliotecaRoblox[i]

			if not tbl14.Roblox[v25.id] then
				Deletar(v25.id)
				table.remove(BibliotecaRoblox, i)
			end
		end

		for i = #BibliotecaLocal, 1, -1 do
			local v25 = BibliotecaLocal[i]

			if not tbl14.Local[v25.name] then
				Deletar(v25.name)
				table.remove(BibliotecaLocal, i)
			end
		end
	end)
end

UpdatePlaylist()
CACHE_LINK = nil
KEY_ATUAL = nil
VIDEO_ATUAL = nil
DownloadAtual = nil
DOWNLOAD_SESSION = nil
DOWNLOAD_TOKEN = nil
DOWNLOAD_CLEARANCE = nil

ApiSearchFree = function(arg)
	local str6 = str3 .. "/search/youtube/free/" .. HttpService:UrlEncode(arg)
	if not CheckRequest() then
		return "error"
	end

	local ok3, result3 = pcall(function()
		return game:HttpGet(str6)
	end)

	if not ok3 or not result3 then
		return "error"
	end
	local v17 = string.lower(result3)
	if string.find(v17, "too many requests") then
		return "rate"
	end

	if string.find(v17, "no results") then
		return "sem"
	end

	local ok4, result4 = pcall(function()
		return HttpService:JSONDecode(result3)
	end)

	if ok4 and result4 and result4.results then
		return result4.results
	end
	return "error"
end

ApiSearchPremium = function(arg, arg2, arg3, arg4, arg5, arg6, arg7)
	local v17 = HttpService
	local str6 = str3 .. "/search/youtube/premium/" .. tostring(arg) .. "/" .. tostring(arg2) .. "/" .. tostring(arg3) .. "/" .. tostring(arg4) .. "/" .. tostring(arg5) .. "/" .. tostring(YmpHwid()) .. "/" .. v17:UrlEncode(arg7)
	if not CheckRequest() then
		return "error"
	end

	local ok3, result3 = pcall(function()
		return game:HttpGet(str6)
	end)

	if not ok3 or not result3 then
		return "error"
	end
	local v18 = string.lower(result3)
	if string.find(v18, "no results") then
		return "sem"
	end

	if string.find(v18, "request denied") then
		return "denied"
	end

	if string.find(v18, "too many requests") then
		return "rate"
	end

	local ok4, result4 = pcall(function()
		return HttpService:JSONDecode(result3)
	end)

	if ok4 and result4 and result4.results then
		return result4.results
	end
	return "error"
end

DownloadLog = function(arg, arg2)
	if not CheckRequest() then
		return
	end

	task.spawn(function()
		pcall(function()
			YmpRequest({
				Url = str3 .. "/dl",
				Method = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body = HttpService:JSONEncode({ tipo = arg2, link = arg }),
			})
		end)
	end)
end

local tbl12 = {
	1116352408,
	1899447441,
	3049323471,
	3921009573,
	961987163,
	1508970993,
	2453635748,
	2870763221,
	3624381080,
	310598401,
	607225278,
	1426881987,
	1925078388,
	2162078206,
	2614888103,
	3248222580,
	3835390401,
	4022224774,
	264347078,
	604807628,
	770255983,
	1249150122,
	1555081692,
	1996064986,
	2554220882,
	2821834349,
	2952996808,
	3210313671,
	3336571891,
	3584528711,
	113926993,
	338241895,
	666307205,
	773529912,
	1294757372,
	1396182291,
	1695183700,
	1986661051,
	2177026350,
	2456956037,
	2730485921,
	2820302411,
	3259730800,
	3345764771,
	3516065817,
	3600352804,
	4094571909,
	275423344,
	430227734,
	506948616,
	659060556,
	883997877,
	958139571,
	1322822218,
	1537002063,
	1747873779,
	1955562222,
	2024104815,
	2227730452,
	2361852424,
	2428436474,
	2756734187,
	3204031479,
	3329325298,
}

local str6 = "https://p.savenow.to"
local str7 = "https://en.loader.to/"
local str8 = "dfcb6d76f2f6a9894gjkege8a4ab232222"
local n4 = 200
local n5 = 0.003
local n6 = 30

local str9 = str:gsub("^(%a+)%-(%a+)$", function(arg, arg2)
	return arg .. "-" .. arg2:upper()
end) .. "," .. (str:match("^(%a+)") or "en") .. ";q=0.9,en-US;q=0.8,en;q=0.7"

local v17 = nil
local n7 = 0
local flag21 = false

local function fn6(arg, arg2)
	return bit32.rrotate(arg, arg2)
end

local function fn7(...)
	local v18 = table.pack(...)
	local n8 = 0

	for i = 1, select("#", ...) do
		n8 = bit32.band(n8 + select(i, table.unpack(v18, 1, v18.n)), 4294967295)
	end

	return n8
end

local function fn8(arg)
	local n8 = #arg
	local tbl13 = { string.byte(arg, 1, n8) }
	local n9 = n8 * 8
	tbl13[#tbl13 + 1] = 128

	while #tbl13 % 64 ~= 56 do
		tbl13[#tbl13 + 1] = 0
	end

	local n10 = math.floor(n9 / 4294967296)
	local n11 = n9 % 4294967296

	for i = 24, 0, -8 do
		tbl13[#tbl13 + 1] = bit32.band(bit32.rshift(n10, i), 255)
	end

	for i = 24, 0, -8 do
		tbl13[#tbl13 + 1] = bit32.band(bit32.rshift(n11, i), 255)
	end

	local n12 = 1779033703
	local n13 = 3144134277
	local n14 = 1013904242
	local n15 = 2773480762
	local n16 = 1359893119
	local n17 = 2600822924
	local n18 = 528734635
	local n19 = 1541459225

	for i = 1, #tbl13, 64 do
		local tbl14 = {}

		for i2 = 0, 15 do
			local n20 = i + i2 * 4
			tbl14[i2 + 1] = bit32.bor(bit32.lshift(tbl13[n20], 24), bit32.lshift(tbl13[n20 + 1], 16), bit32.lshift(tbl13[n20 + 2], 8), tbl13[n20 + 3])
		end

		for i2 = 17, 64 do
			local v18 = tbl14[i2 - 15]
			local v19 = tbl14[i2 - 2]
			local rshift = bit32.rshift
			local v20 = bit32.bxor(fn6(v18, 7), fn6(v18, 18), rshift(v18, 3))
			local rshift2 = bit32.rshift
			local v21 = bit32.bxor(fn6(v19, 17), fn6(v19, 19), rshift2(v19, 10))
			tbl14[i2] = fn7(tbl14[i2 - 16], v20, tbl14[i2 - 7], v21)
		end

		local v18 = n16
		local v19 = n17
		local v20 = n18
		local v21 = n19
		local v22 = n12
		local v23 = n13
		local v24 = n14
		local v25 = n15

		for i2 = 1, 64 do
			local bxor = bit32.bxor
			local v26 = tbl12[i2]
			local v27 = tbl14[i2]
			local v28 = fn7(v21, bit32.bxor(fn6(v18, 6), fn6(v18, 11), fn6(v18, 25)), bxor(bit32.band(v18, v19), bit32.band(bit32.bnot(v18), v20)), v26, v27)
			local v29 = bit32.bxor(fn6(v22, 2), fn6(v22, 13), fn6(v22, 22))
			local band = bit32.band
			local v30 = bit32.bxor(bit32.band(v22, v23), bit32.band(v22, v24), band(v23, v24))
			local v31 = fn7(v29, v30)
			local v32 = fn7(v25, v28)
			v21 = v20
			v25 = v24
			v20 = v19
			v24 = v23
			v19 = v18
			v23 = v22
			v18 = v32
			v22 = fn7(v28, v31)
		end

		n12 = fn7(n12, v22)
		n13 = fn7(n13, v23)
		n14 = fn7(n14, v24)
		n15 = fn7(n15, v25)
		n16 = fn7(n16, v18)
		n17 = fn7(n17, v19)
		n18 = fn7(n18, v20)
		n19 = fn7(n19, v21)
	end

	return string.format("%08x%08x%08x%08x%08x%08x%08x%08x", n12, n13, n14, n15, n16, n17, n18, n19)
end

local function fn9(arg, arg2)
	local num = tonumber(arg2)
	if not num then
		return nil
	end
	local str10 = string.rep("0", num)
	local n8 = #str10
	local str11 = tostring(arg) .. ":"
	local n9 = 0

	while true do
		local now = os.clock()
		local exitTo = nil

		while fn8(str11 .. tostring(n9)):sub(1, n8) ~= str10 do
			n9 += 1
			if n5 <= os.clock() - now then
				exitTo = 1
				break
			end
		end

		if exitTo == 1 then
			task.wait()
			continue
		end
		break
	end

	return tostring(n9)
end

local function fn10(arg, arg2)
	local tbl13 = {
		accept = "*/*",
		["accept-language"] = str9,
		referer = str7,
		["sec-ch-ua"] = "\"Chromium\";v=\"137\", \"Not/A)Brand\";v=\"24\"",
		["sec-ch-ua-mobile"] = "?1",
		["sec-ch-ua-platform"] = "\"Android\"",
		["sec-fetch-dest"] = "empty",
		["sec-fetch-mode"] = "cors",
		["sec-fetch-site"] = "cross-site",
	}

	if arg2 then
		tbl13["content-type"] = "application/json"
	end

	if arg then
		tbl13.authorization = "Bearer " .. arg
	end

	return tbl13
end

local function fn11(arg)
	if not arg then
		return nil
	end
	local body = arg.Body or arg.body
	if type(body) ~= "string" then
		return nil
	end
	local ok3, result3 = pcall(HttpService.JSONDecode, HttpService, body)
	if not ok3 or type(result3) ~= "table" then
		return nil
	end
	return result3
end

local function fn12()
	local now = os.time()
	if v17 and now < n7 - n6 then
		return v17
	end

	if flag21 then
		local now2 = os.clock()

		while flag21 do
			if not (os.clock() - now2 >= 10) then
				task.wait()
				continue
			end
			break
		end

		local now3 = os.time()
		if v17 and now3 < n7 - n6 then
			return v17
		end
	end

	flag21 = true

	local ok3, result3, result4 = pcall(function()
		local v18 = YmpRequest({ Url = str6 .. "/api/pow/challenge", Method = "GET", Headers = fn10() })
		local v19 = fn11(v18)
		if not v19 then
			return nil
		end

		if v19.salt == nil or v19.difficulty == nil or v19.expires_at == nil or v19.signature == nil then
			return nil
		end
		local v20 = fn9(v19.salt, v19.difficulty)
		if not v20 then
			return nil
		end

		local v21 = YmpRequest({
			Url = str6 .. "/api/pow/verify",
			Method = "POST",
			Headers = fn10(nil, true),
			Body = HttpService:JSONEncode({
				salt = v19.salt,
				difficulty = v19.difficulty,
				expires_at = v19.expires_at,
				signature = v19.signature,
				nonce = v20,
			}),
		})

		local v22 = fn11(v21)
		if not v22 or v22.success ~= true or type(v22.token) ~= "string" then
			return nil
		end
		return v22.token, tonumber(v22.expires_at) or tonumber(v19.expires_at) or os.time() + 300
	end)

	flag21 = false
	if not ok3 or type(result3) ~= "string" then
		return nil
	end
	v17 = result3
	n7 = tonumber(result4) or os.time() + 300
	return v17
end

local function fn13(arg, arg2, arg3)
    if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
        getgenv().YMP_V5_DL_UPDATE("server", nil, "Servidor: preparando el archivo")
    end
	local now = os.clock()
	local v18 = fn12()
	local v19 = HttpService
	local str10 = "&apikey=" .. str8
	local str11 = str6 .. "/api/v2/download?format=" .. HttpService:UrlEncode(arg2) .. "&url=" .. v19:UrlEncode(arg) .. str10
	local v20 = fn10(v18)

	local ok3, result3 = pcall(function()
		return YmpRequest({ Url = str11, Method = "GET", Headers = v20 })
	end)

	if not ok3 then
		return "error"
	end
	local v21 = fn11(result3)
	if not v21 or v21.success == false or type(v21.progress_url) ~= "string" then
		return "error"
	end
	local progressUrl = v21.progress_url
	task.wait(2)
	local v22

	while true do
		v22 = nil

		if os.clock() - now <= n4 then
			local ok4, result4 = pcall(function()
				return YmpRequest({ Url = progressUrl, Method = "GET", Headers = v20 })
			end)

			if ok4 then
				local v23 = fn11(result4)

                if v23 then
                    if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
                        getgenv().YMP_V5_DL_UPDATE("server", tonumber(v23.progress), "Preparación en el servidor")
                    end
					if tonumber(v23.progress) == 1000 and type(v23.download_url) == "string" then
						v22 = v23
						break
					else
						task.wait(2)
					end
				else
					task.wait(2)
				end
			else
				task.wait(2)
			end
		else
			break
		end
	end

	if not v22 then
		return "error"
	end
	local tbl13 = {}

	if type(v22.download_url) == "string" then
		tbl13[#tbl13 + 1] = v22.download_url
	end

	if type(v22.alternative_download_urls) == "table" then
		for _, alternativeDownloadUrl in ipairs(v22.alternative_download_urls) do
			if not (#tbl13 >= 4) then
				if type(alternativeDownloadUrl) == "table" and type(alternativeDownloadUrl.url) == "string" and alternativeDownloadUrl.url ~= v22.download_url then
					tbl13[#tbl13 + 1] = alternativeDownloadUrl.url
				end

				continue
			end

			break
		end
	end

	if #tbl13 == 0 then
		return "error"
	end
	DownloadLog(arg, arg3)
	local v23 = table.create(math.min(#tbl13, 4))

	for i = 1, math.min(#tbl13, 4) do
		v23[i] = "Download" .. i .. ": " .. tbl13[i]
	end

	return table.concat(v23, "\n")
end

DownloadMusic = function(arg)
	return fn13(arg, "mp3", "music")
end

DownloadVideo = function(arg)
	return fn13(arg, "360", "video")
end

DesativarBusca = function(arg)
	if arg then
		PesquisarBox.Text = Traducao.Processando
		PesquisarBox.Active = false
		PaginaFrame.Visible = false
		PaginaEsperandoFrame.Visible = true
	else
		PesquisarBox.Text = text
		PesquisarBox.Active = true
		PaginaFrame.Visible = true
		PaginaEsperandoFrame.Visible = false
	end
end

CancelarBusca = function()
	ScrollDownload.Visible = false
	ScrollDownload.CanvasPosition = Vector2.new(0, 0)
	Aguardando.Visible = true
	DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.PesquiseTitle .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.PesquiseText .. "</font>"
	DownloadFrameTexto.Visible = true
	Concluido.Visible = false
	PaginaFrame.Visible = false
	PaginaEsperandoFrame.Visible = true
	SemResultado.Visible = false
	Erro.Visible = false
	Tutorial.Visible = false
	Novamente.Visible = false
	FiltroFrame.Visible = false
	Formato.Visible = false
	ScrollDownload.Visible = false
	TextoTituloFor.Text = ""
	Thumbfor.Image = "rbxassetid://0"
	DownloadAtual = nil

	for _, child in ipairs(ScrollDownload:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

Carregando = function(arg)
	if arg then
		flag12 = true
		Loading.Visible = true
		ScrollDownload.Visible = false
		Aguardando.Visible = false

		task.spawn(function()
			while flag12 do
				local v18 = Loading
				v18.Rotation = v18.Rotation + 5
				task.wait(0.04)
			end
		end)
	else
		flag12 = false
		Loading.Visible = false
	end
end

CarregandoRoblox = function(arg)
	if arg then
		if flag13 then
			return
		end
		flag13 = true
		Baixando.Visible = true

		task.spawn(function()
			while flag13 do
				local n8 = Baixando.Rotation + 360
				tween = v6:Create(Baixando, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Rotation = n8 })
				tween:Play()
				tween.Completed:Wait()
				local n9 = 0

				while n9 < 0.35 and flag13 do
					n9 += task.wait()
				end
			end
		end)
	else
		flag13 = false

		if tween then
			tween:Cancel()
			tween = nil
		end

		Baixando.Visible = false
		Baixando.Rotation = 0
	end
end

AddRoblox = function(arg)
	local str10 = "YouTube Music Player/Roblox IDS" .. "/" .. tostring(arg) .. ".rbx"

	pcall(function()
		if not isfolder("YouTube Music Player/Roblox IDS") then
			makefolder("YouTube Music Player/Roblox IDS")
		end

		writefile(str10, "")
	end)

	CancelarBusca()
	UpdatePlaylist()
end

TelaDownload = function(arg, arg2, arg3)
	VIDEO_ATUAL = arg
	ScrollDownload.Visible = false
	Formato.Visible = true
	local str10 = "Youtube Music Player/Internal/Cache/Search_" .. tostring(arg) .. ".jpg"

	if isfile and isfile(str10) then
		Thumbfor.Image = getcustomasset(str10)
		Thumbfor.ImageRectOffset = Vector2.new(0, 45)
		Thumbfor.ImageRectSize = Vector2.new(480, 270)
	else
		Thumbfor.Image = "rbxassetid://110787075859454"
		Thumbfor.ImageRectOffset = Vector2.new(0, 0)
		Thumbfor.ImageRectSize = Vector2.new(0, 0)
	end

	local str11 = "Youtube Music Player/Musics/" .. tostring(arg) .. ".mp3"
	local str12 = "Youtube Music Player/Videos/" .. tostring(arg) .. ".webm"
	local v18 = isfile and isfile(str11)
	local v19 = flag19 and isfile and isfile(str12)

	if v18 then
		BotaoMp3.BackgroundTransparency = 0.9
		BotaoMp3.AutoButtonColor = false
		NomeMp3.TextColor3 = Color3.fromRGB(20, 20, 20)
	else
		BotaoMp3.BackgroundTransparency = 0
		BotaoMp3.AutoButtonColor = true
		NomeMp3.TextColor3 = Color3.fromRGB(0, 191, 255)
	end

	if flag19 then
		if v19 then
			BotaoMp4.BackgroundTransparency = 0.9
			BotaoMp4.AutoButtonColor = false
			NomeMp4.TextColor3 = Color3.fromRGB(20, 20, 20)
		else
			BotaoMp4.BackgroundTransparency = 0
			BotaoMp4.AutoButtonColor = true
			NomeMp4.TextColor3 = Color3.fromRGB(154, 205, 50)
		end
	end

	TextoTituloFor.Text = "<font color=\"rgb(255,255,255)\">" .. arg2 .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. arg3 .. "</font>"
end

CriarResultado = function(arg, arg2, arg3, arg4, arg5, arg6)
	local tbl13 = {}
	local flag22 = false
	local str10 = "Youtube Music Player/Internal/Cache/Search_" .. arg2 .. ".jpg"
	local frame3 = Instance.new("Frame")
	frame3.Size = UDim2.new(0, 221, 0, 43)
	frame3.Position = UDim2.new(0, 7, 0, 5)
	frame3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	frame3.BorderSizePixel = 0
	frame3.Parent = ScrollDownload
	local imageLabel = Instance.new("ImageLabel")
	imageLabel.Size = UDim2.new(0, 60, 0, 43)
	imageLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	imageLabel.Parent = frame3
	local frame4 = Instance.new("Frame")
	frame4.Size = UDim2.new(0, 25, 0, 10)
	frame4.Position = UDim2.new(0, 3, 0, 3)
	frame4.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	frame4.BackgroundTransparency = 0.5
	frame4.BorderSizePixel = 0
	frame4.Visible = arg6 ~= nil
	frame4.Parent = imageLabel
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(1, 0, 1, 0)
	textLabel.BackgroundTransparency = 1
	textLabel.Text = tostring(arg6 or "00:00")
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.TextScaled = true
	textLabel.Parent = frame4
	local frame5 = Instance.new("Frame")
	frame5.Size = UDim2.new(0, 2, 1, 0)
	frame5.Position = UDim2.new(0, 60, 0, 0)
	frame5.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
	frame5.BorderSizePixel = 0
	frame5.Parent = frame3
	local textLabel2 = Instance.new("TextLabel")
	textLabel2.Size = UDim2.new(0, 108, 1, -6)
	textLabel2.Position = UDim2.new(0, 65, 0, 3)
	textLabel2.BackgroundTransparency = 1
	textLabel2.RichText = true
	textLabel2.Font = Enum.Font.SourceSansBold
	textLabel2.TextScaled = true
	textLabel2.Text = string.format("<font color=\"rgb(255,255,255)\">%s</font>\n<font color=\"rgb(192,192,192)\">%s %s</font>", arg3, Traducao.De, arg4)
	textLabel2.Parent = frame3
	local frame6 = Instance.new("Frame")
	frame6.Size = UDim2.new(0, 2, 1, 0)
	frame6.Position = UDim2.new(0, 176, 0, 0)
	frame6.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
	frame6.BorderSizePixel = 0
	frame6.Parent = frame3
	local imageButton3 = Instance.new("ImageButton")
	imageButton3.Size = UDim2.new(0, 33, 0, 33)
	imageButton3.Position = UDim2.new(0, 183, 0, 5)
	imageButton3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	imageButton3.AutoButtonColor = false
	imageButton3.Parent = frame3
	Corner(frame3, 5)
	Corner(imageLabel, 5)
	Corner(frame4, 5)
	Corner(imageButton3, 5)
	Stroke(frame3, 50, 50, 50, 2)
	Stroke(imageLabel, 50, 50, 50, 2)
	Stroke(imageButton3, 50, 50, 50, 2)

	if arg == "Roblox" then
		local str11 = tostring(arg2) .. ".rbx"

		pcall(function()
			if isfolder and isfolder("YouTube Music Player/Roblox IDS") then
				for _, v18 in ipairs(listfiles("YouTube Music Player/Roblox IDS")) do
					if string.find(v18, str11) then
						flag22 = true
						break
					end
				end
			end
		end)

		imageButton3.Image = flag22 and "rbxassetid://75203635436406" or "rbxassetid://125446601626694"
		imageLabel.Image = "rbxassetid://112075012925512"
	else
		imageButton3.Image = "rbxassetid://126311565377599"

		task.spawn(function()
			if not pcall(function()
				if not isfolder("Youtube Music Player/Internal/Cache") then
					makefolder("Youtube Music Player/Internal/Cache")
				end

				local response = game:HttpGet(arg5)
				writefile(str10, response)
				imageLabel.Image = getcustomasset(str10)
				imageLabel.ImageRectOffset = Vector2.new(0, 45)
				imageLabel.ImageRectSize = Vector2.new(480, 270)
			end) then
				imageLabel.Image = "rbxassetid://110787075859454"
			end
		end)
	end

	table.insert(tbl13, imageButton3.MouseButton1Click:Connect(function()
		if arg == "Roblox" then
			if not flag19 then
				return
			end

			if flag22 then
				fn3(Traducao.Erro, Traducao.JaTemRoblox, 5)
			else
				AddRoblox(arg2)
			end
		else
			TelaDownload(arg2, arg3, arg4)
		end
	end))

	frame3.Destroying:Connect(function()
		for _, v18 in ipairs(tbl13) do
			v18:Disconnect()
		end

		if arg ~= "Roblox" then
			pcall(function()
				if delfile and isfile(str10) then
					delfile(str10)
				end
			end)
		end
	end)
end

organizarItens = function()
	n3 = 0

	for _, child in ipairs(ScrollDownload:GetChildren()) do
		if child:IsA("Frame") then
			child.Position = UDim2.new(0, 7, 0, n3 + 5)
			n3 += 58
		end
	end

	ScrollDownload.CanvasSize = UDim2.new(0, 0, 0, n3 - 3)
end

Buscar = function(arg)
	for _, child in ipairs(ScrollDownload:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	DesativarBusca(true)
	Carregando(true)
	DownloadFrameTexto.Visible = false
	FiltroFrame.Visible = false

	local function fn14()
		DesativarBusca(false)
		Carregando(false)
	end

	local function fn15(arg2, arg3, arg4)
		ScrollDownload.Visible = false

		if arg4 then
			SemResultado.Visible = true
		else
			Erro.Visible = true
			Tutorial.Visible = true
		end

		DownloadFrameTexto.Text = string.format("<font color=\"rgb(255,255,255)\">%s</font>\n<font color=\"rgb(192,192,192)\">%s</font>", arg2, arg3)
		DownloadFrameTexto.Visible = true
		fn14()
	end

	if not CheckRequest() then
		fn15(Traducao.ErroTitle, Traducao.ErroText)
		return
	end
	local v18 = nil
	local flag22 = false

	task.spawn(function()
		if flag19 then
			v18 = ApiSearchPremium(tbl.Ordem or "relevance", tbl.Data or "any", tbl.Duracao or "any", tbl.Pagina or 1, KEY_ATUAL, YmpHwid(), arg)
		else
			v18 = ApiSearchFree(arg)
		end

		flag22 = true
	end)

	local now = tick()

	while true do
		task.wait(0.1)
		if not (flag22 or tick() - now > 15) then
			continue
		end
		break
	end

	if not flag22 or v18 == "error" or not v18 then
		fn15(Traducao.ErroTitle, Traducao.ErroText)
		return
	end

	if v18 == "denied" then
		fn15(Traducao.ErroCrackTitle, Traducao.ErroCrackText)
		return
	end

	if v18 == "rate" then
		fn15(Traducao.TooMany, Traducao.RateLi)
		return
	end

	if v18 == "sem" then
		fn15(Traducao.SemResutadoTitle, Traducao.SemResutadoText, true)
		return
	end

	for _, v19 in ipairs(v18) do
		if flag19 and v19.type == "roblox" then
			CriarResultado("Roblox", v19.id, v19.Name, v19.CreatorName, nil, nil)
		else
			CriarResultado("YouTube", v19.id, v19.name, v19.author, v19.thumbnail, v19.duration)
		end
	end

	fn14()
	ScrollDownload.Visible = true
end

SetPag = function(pagina)
	if not flag19 then
		return
	end

	if tbl.Pagina == pagina then
		return
	end
	tbl.Pagina = pagina
	ScrollDownload.CanvasPosition = Vector2.new(0, 0)

	for _, child in ipairs(ScrollPagina:GetChildren()) do
		if child:IsA("ImageButton") then
			local uiStroke = child:FindFirstChildOfClass("UIStroke")

			if child.Name == tostring(pagina) then
				child.BackgroundColor3 = Color3.fromRGB(139, 0, 0)

				if uiStroke then
					uiStroke.Color = Color3.fromRGB(255, 0, 0)
				end
			else
				child.BackgroundColor3 = Color3.fromRGB(20, 20, 20)

				if uiStroke then
					uiStroke.Color = Color3.fromRGB(50, 50, 50)
				end
			end
		end
	end
end

Baixar = function(arg)
    if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
        getgenv().YMP_V5_DL_UPDATE("start", nil, arg == "Video" and "Preparando vídeo" or "Preparando canción")
    end
	Formato.Visible = false
	FiltroFrame.Visible = false
	Erro.Visible = false
	Tutorial.Visible = false
	Novamente.Visible = false
	DesativarBusca(true)
	CarregandoRoblox(true)
	DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.Aguarde .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.Dados .. "</font>"
	DownloadFrameTexto.Visible = true
	local v18 = VIDEO_ATUAL
	local str10 = "https://youtu.be/" .. tostring(v18)

	local function fn14(arg2)
		if type(arg2) ~= "string" then
			return nil
		end
		local tbl13 = {}

		for match in string.gmatch(arg2, "[^\n]+") do
			local v19, v20 = string.match(match, "Download(%d+):%s*(.+)")

			if v19 and v20 then
				tbl13[tonumber(v19)] = v20
			end
		end

		return tbl13
	end

	local v19

	if arg == "Musica" then
		v19 = DownloadMusic(str10)
	else
		v19 = nil

		if arg == "Video" then
			v19 = DownloadVideo(str10)
		end
	end

	if v19 == "error" or v19 == "rate" or v19 == "denied" or not CheckRequest() then
		CarregandoRoblox(false)
		DesativarBusca(false)
		Erro.Visible = true
		Tutorial.Visible = true
		Novamente.Visible = true

		if not frame.Visible or not Tela4.Visible then
			fn3(Traducao.ErroTitle, Traducao.ErroText, 10)
		end

		DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.ErroTitle .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.ErroText .. "</font>"
        if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
            getgenv().YMP_V5_DL_UPDATE("error", nil, "No se pudo descargar. Prueba de nuevo.")
        end
		return
	end

	local v20 = fn14(v19)

	if not v20 then
		CarregandoRoblox(false)
		DesativarBusca(false)
		Erro.Visible = true
		Tutorial.Visible = true
		Novamente.Visible = true

		if not frame.Visible or not Tela4.Visible then
			fn3(Traducao.ErroTitle, Traducao.ErroText, 10)
		end

		DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.ErroTitle .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.ErroText .. "</font>"
        if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
            getgenv().YMP_V5_DL_UPDATE("error", nil, "No se pudo descargar. Prueba de nuevo.")
        end
		return
	end

	DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.MaisUmPauco .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.Baixando .. "</font>"
    if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
        getgenv().YMP_V5_DL_UPDATE("transfer", nil, "Servidor listo · transfiriendo datos")
    end
	local v21 = nil

	for i = 1, 4 do
		local v22 = v20[i]

		if v22 and type(v22) == "string" then
			for i2 = 1, 2 do
				local ok3, result3 = pcall(function()
					return game:HttpGet(v22)
				end)

				if ok3 and result3 then
					v21 = result3
					break
				else
					task.wait(0.5)
				end
			end

			if not v21 then
				continue
			end
		else
			continue
		end

		break
	end

	if not v21 or type(v21) ~= "string" or #v21 == 0 then
		CarregandoRoblox(false)
		DesativarBusca(false)
		Erro.Visible = true
		Tutorial.Visible = true
		Novamente.Visible = true

		if not frame.Visible or not Tela4.Visible then
			fn3(Traducao.ErroTitle, Traducao.ErroText, 10)
		end

		DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.ErroTitle .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.ErroText .. "</font>"
        if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
            getgenv().YMP_V5_DL_UPDATE("error", nil, "No se pudo descargar. Prueba de nuevo.")
        end
		return
	end

	local str11 = "YouTube Music Player/" .. (arg == "Video" and "Videos" or "Musics")
	local str12 = arg == "Video" and ".webm" or ".mp3"
	local str13 = str11 .. "/" .. tostring(v18) .. str12

    if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
        getgenv().YMP_V5_DL_UPDATE("save", nil, "Recibidos " .. tostring(math.floor(#v21 / 1024)) .. " KB · guardando")
    end
    local saveOK, saveError = pcall(function()
        if not isfolder(str11) then
            makefolder(str11)
        end
        writefile(str13, v21)
        if not isfile(str13) then error("El archivo no aparece después de guardarlo") end
    end)
    if not saveOK then
        warn("[FLUX MUSIC PLAYER] Error al guardar descarga: " .. tostring(saveError))
        CarregandoRoblox(false)
        DesativarBusca(false)
        Erro.Visible = true
        Novamente.Visible = true
        DownloadFrameTexto.Text = "No se pudo guardar el archivo"
        if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
            getgenv().YMP_V5_DL_UPDATE("error", nil, "Falló el guardado · revisa el ejecutor")
        end
        return
    end

	task.wait(1)
	UpdatePlaylist()
	CarregandoRoblox(false)
	DesativarBusca(false)
	Concluido.Visible = true

	if not frame.Visible or not Tela4.Visible then
		fn3(Traducao.Baixado, Traducao.Terminou, 10)
	end

	DownloadFrameTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.Baixado .. "</font>\n" .. "<font color=\"rgb(192,192,192)\">" .. Traducao.Terminou .. "</font>"
    if type(getgenv().YMP_V5_DL_UPDATE) == "function" then
        getgenv().YMP_V5_DL_UPDATE("done", 1000, "Archivo guardado correctamente")
    end
end

for i = 1, 10 do
	local imageButton3 = Instance.new("ImageButton")
	imageButton3.Size = UDim2.new(0, 21, 0, 21)
	imageButton3.Position = UDim2.new(0, 3 + (i - 1) * 28, 0, 3)
	imageButton3.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	imageButton3.BackgroundTransparency = 0.9
	imageButton3.Name = i
	imageButton3.Parent = ScrollPagina
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(1, 0, 1, 0)
	textLabel.Position = UDim2.new(0, 0, 0, 0)
	textLabel.TextColor3 = Color3.fromRGB(20, 20, 20)
	textLabel.BackgroundTransparency = 1
	textLabel.BorderSizePixel = 0
	textLabel.Text = tostring(i)
	textLabel.Parent = imageButton3
	Corner(imageButton3, 20)
	Stroke(imageButton3, 50, 50, 50, 1)
	local uiStroke = imageButton3:FindFirstChildOfClass("UIStroke")

	if i == 1 then
		imageButton3.BackgroundTransparency = 0
		imageButton3.BackgroundColor3 = Color3.fromRGB(139, 0, 0)
		textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)

		if uiStroke then
			uiStroke.Color = Color3.fromRGB(255, 0, 0)
		end
	end

	imageButton3.MouseButton1Click:Connect(function()
		if i == tbl.Pagina then
			return
		end

		if not flag19 then
			fn3(Traducao.OpcaoBloqueadaTitle, Traducao.OpcaoBloqueadaText, 10)
			return
		end

		if Loading.Visible or Baixando.Visible then
			return
		end
		SetPag(i)
		Concluido.Visible = false
		DownloadFrameTexto.Visible = false
		SemResultado.Visible = false
		Erro.Visible = false
		Tutorial.Visible = false
		Novamente.Visible = false
		Buscar(text)
	end)
end

AplicarFiltro.MouseButton1Click:Connect(function()
	if not flag19 then
		fn3(Traducao.OpcaoBloqueadaTitle, Traducao.OpcaoBloqueadaText, 10)
		return
	end

	if not PaginaFrame.Visible then
		fn3(Traducao.Erro, Traducao.NaoPodeFiltro, 10)
		return
	end
	tbl.Ordem = ordem
	tbl.Data = data
	tbl.Duracao = duracao
	DownloadFrameTexto.Visible = false
	SemResultado.Visible = false
	Erro.Visible = false
	Tutorial.Visible = false
	Novamente.Visible = false
	Formato.Visible = false
	ScrollDownload.Visible = true
	TextoTituloFor.Text = ""
	Thumbfor.Image = "rbxassetid://0"
	SetPag(1)
	Buscar(text)
end)

RemoverFiltro.MouseButton1Click:Connect(function()
	if not flag19 then
		fn3(Traducao.OpcaoBloqueadaTitle, Traducao.OpcaoBloqueadaText, 10)
		return
	end

	if ordem == "relevance" and data == "any" and duracao == "any" then
		fn3(Traducao.Erro, Traducao.FiltrosJaPadrao, 10)
		return
	end
	ordem = "relevance"
	data = "any"
	duracao = "any"
	tbl.Ordem = ordem
	tbl.Data = data
	tbl.Duracao = duracao
	RelevanciaTexto.Text = Traducao.Order .. "\n" .. Traducao.Relevance
	DataUploadTexto.Text = Traducao.UploaDate .. "\n" .. Traducao.Any
	DuracaoTexto.Text = Traducao.Duration .. "\n" .. Traducao.Any
	DownloadFrameTexto.Visible = false
	SemResultado.Visible = false
	Erro.Visible = false
	Tutorial.Visible = false
	Novamente.Visible = false
	fn3(Traducao.Sucesso, Traducao.FiltrosRemovidos, 5)

	if PaginaFrame.Visible then
		Formato.Visible = false
		ScrollDownload.Visible = true
		TextoTituloFor.Text = ""
		Thumbfor.Image = "rbxassetid://0"
		SetPag(1)
		Buscar(text)
	end
end)

Relevancia.MouseButton1Click:Connect(function()
	for i, v18 in ipairs(tbl2) do
		if v18 == ordem then
			ordem = tbl2[i % #tbl2 + 1]
			break
		end
	end

	RelevanciaTexto.Text = Traducao.Order .. "\n" .. Traducao[ordem:gsub("^%l", string.upper)]
end)

DataUpload.MouseButton1Click:Connect(function()
	for i, v18 in ipairs(tbl3) do
		if v18 == data then
			data = tbl3[i % #tbl3 + 1]
			break
		end
	end

	DataUploadTexto.Text = Traducao.UploaDate .. "\n" .. Traducao[data:gsub("^%l", string.upper)]
end)

Duracao.MouseButton1Click:Connect(function()
	for i, v18 in ipairs(tbl4) do
		if v18 == duracao then
			duracao = tbl4[i % #tbl4 + 1]
			break
		end
	end

	DuracaoTexto.Text = Traducao.Duration .. "\n" .. Traducao[duracao:gsub("^%l", string.upper)]
end)

Filtro.MouseButton1Click:Connect(function()
	if Loading.Visible or Baixando.Visible then
		return
	end

	if not FiltroFrame.Visible then
		tbl10 = {}

		for _, v18 in ipairs({
			DownloadFrameTexto,
			Aguardando,
			Loading,
			SemResultado,
			Formato,
			ScrollDownload,
			Concluido,
			SemResultado,
			Erro,
		}) do
			if v18.Visible then
				table.insert(tbl10, v18)
				v18.Visible = false
			end
		end

		FiltroFrame.Visible = true
	else
		for _, v18 in ipairs(tbl10) do
			if v18 then
				v18.Visible = true
			end
		end

		tbl10 = {}
		FiltroFrame.Visible = false
	end
end)

ClearSearch = function()
	pcall(function()
		if isfolder("Youtube Music Player/Internal/Cache") then
			local Cache = listfiles("Youtube Music Player/Internal/Cache")

			for _, v18 in ipairs(Cache) do
				if string.find(v18, "Search_") then
					delfile(v18)
				end
			end
		end
	end)
end

PesquisarBox.FocusLost:Connect(function()
	local match = PesquisarBox.Text:match("^%s*(.-)%s*$")
	if match == "" then
		PesquisarBox.Text = ""
		return
	end
	ClearSearch()
	text = tostring(match)
	SetPag(1)
	Buscar(text)
end)

PesquisarBox.Focused:Connect(function()
	CancelarBusca()
end)

Lupa.MouseButton1Down:Connect(function()
	if not PesquisarBox.Active then
		return
	end
	flag14 = PesquisarBox:IsFocused()
end)

Lupa.MouseButton1Click:Connect(function()
	if not PesquisarBox.Active then
		return
	end

	if flag14 then
		PesquisarBox:ReleaseFocus()
	else
		PesquisarBox:CaptureFocus()
	end
end)

BotaoMp3.MouseButton1Click:Connect(function()
	if isfile("YouTube Music Player/Musics" .. "/" .. tostring(VIDEO_ATUAL) .. ".mp3") then
		fn3(Traducao.Erro, Traducao.JaTemMusica, 5)
		return
	end
	Baixar("Musica")
	DownloadAtual = "M"
end)

BotaoMp4.MouseButton1Click:Connect(function()
	if not flag19 then
		fn3(Traducao.OpcaoBloqueadaTitle, Traducao.OpcaoBloqueadaText, 10)
		return
	end

	if isfile("YouTube Music Player/Videos" .. "/" .. tostring(VIDEO_ATUAL) .. ".webm") then
		fn3(Traducao.Erro, Traducao.JaTemVideo, 5)
		return
	end
	Baixar("Video")
	DownloadAtual = "V"
end)

BotaoCancelar.MouseButton1Click:Connect(function()
	Formato.Visible = false
	ScrollDownload.Visible = true
	TextoTituloFor.Text = ""
	Thumbfor.Image = "rbxassetid://0"
end)

Novamente.MouseButton1Click:Connect(function()
	if DownloadAtual == "M" then
		fn3(Traducao.Tentando, Traducao.TentandoTexto, 7)
		Baixar("Musica")
	elseif DownloadAtual == "V" then
		fn3(Traducao.Tentando, Traducao.TentandoTexto, 7)
		Baixar("Video")
	end
end)

Tutorial.MouseButton1Click:Connect(function()
	fn3(Traducao.LinkCopiado, Traducao.Tutorial, 8)
	YmpClipboard("https://raw.githubusercontent.com/Dan41/Roblox-Scripts/refs/heads/main/Youtube%20Music%20Player/Tutorial.txt")
end)

ScrollDownload.ChildAdded:Connect(function(child)
	if not child:IsA("Frame") then
		return
	end
	organizarItens()
end)

ScrollDownload.ChildRemoved:Connect(function(child)
	if not child:IsA("Frame") then
		return
	end
	organizarItens()
end)

SetVolume = function(volume)
	-- V3 hard limit: no output channel may be set outside 0–10.
	local validated = math.clamp(tonumber(volume) or 1, 0, 10)
	sound2.Volume = validated
	Video.Volume = validated
	MiniVideo.Volume = validated
	VolumeBox.Text = tostring(validated)
end

SetPitch = function(playbackSpeed)
	sound2.PlaybackSpeed = playbackSpeed
	GiroSpeed = playbackSpeed
	GiroBackup = playbackSpeed
	PitchBox.Text = tostring(playbackSpeed)
end

SetEqualizer = function(lowGain, midGain, highGain)
	Equalizer.LowGain = lowGain
	Equalizer.MidGain = midGain
	Equalizer.HighGain = highGain
	GravesBox.Text = tostring(lowGain)
	MediosBox.Text = tostring(midGain)
	AgudosBox.Text = tostring(highGain)
end

EquaValue = function(arg, arg2)
	local v18 = string.match(string.gsub(string.gsub(arg, "^%s+", ""), "%s+$", ""), "-?%d+%.?%d*")
	if not v18 then
		return arg2
	end
	local num = tonumber(v18)
	if not num then
		return arg2
	end
	return (math.clamp(num, -1000, 1000))
end

SetEffect = function(arg)
	for _, child in pairs(sound2:GetChildren()) do
		if child:IsA("SoundEffect") then
			child:Destroy()
		end
	end

	SetPitch(1)
	SetEqualizer(1, 1, 1)
	if arg == "Nenhum" then
		return
	end

	if arg == "Reverb" then
		local reverbSoundEffect = Instance.new("ReverbSoundEffect", sound2)
		reverbSoundEffect.DecayTime = 2.6
		reverbSoundEffect.Density = 0.75
		reverbSoundEffect.Diffusion = 0.9
		reverbSoundEffect.WetLevel = -9
		reverbSoundEffect.DryLevel = 0
		SetEqualizer(-1, 0, -3)
	elseif arg == "Echo" then
		local echoSoundEffect = Instance.new("EchoSoundEffect", sound2)
		echoSoundEffect.Delay = 0.7
		echoSoundEffect.Feedback = 0.5
		echoSoundEffect.WetLevel = -6
		echoSoundEffect.DryLevel = 0
	elseif arg == "Distortion" then
		Instance.new("DistortionSoundEffect", sound2).Level = 0.4
		SetEqualizer(-4, 2, -2)
	elseif arg == "Chorus" then
		local chorusSoundEffect = Instance.new("ChorusSoundEffect", sound2)
		chorusSoundEffect.Depth = 0.25
		chorusSoundEffect.Rate = 1.2
		chorusSoundEffect.Mix = 0.6
	elseif arg == "Flanger" then
		local flangeSoundEffect = Instance.new("FlangeSoundEffect", sound2)
		flangeSoundEffect.Depth = 0.4
		flangeSoundEffect.Rate = 2
		flangeSoundEffect.Mix = 0.5
	elseif arg == "Tremolo" then
		local tremoloSoundEffect = Instance.new("TremoloSoundEffect", sound2)
		tremoloSoundEffect.Depth = 0.5
		tremoloSoundEffect.Frequency = 8
	elseif arg == "Compressor" then
		local compressorSoundEffect = Instance.new("CompressorSoundEffect", sound2)
		compressorSoundEffect.Threshold = -25
		compressorSoundEffect.Ratio = 15
		compressorSoundEffect.Attack = 0.02
		compressorSoundEffect.Release = 0.1
	elseif arg == "Radio" then
		Instance.new("DistortionSoundEffect", sound2).Level = 0.25
		local compressorSoundEffect = Instance.new("CompressorSoundEffect", sound2)
		compressorSoundEffect.Threshold = -10
		compressorSoundEffect.Ratio = 12
		compressorSoundEffect.Attack = 0.02
		compressorSoundEffect.Release = 0.08
		local equalizerSoundEffect = Instance.new("EqualizerSoundEffect", sound2)
		equalizerSoundEffect.LowGain = -10
		equalizerSoundEffect.MidGain = 10
		equalizerSoundEffect.HighGain = -12
		SetPitch(0.97)
	elseif arg == "Cinema" then
		local reverbSoundEffect = Instance.new("ReverbSoundEffect", sound2)
		reverbSoundEffect.DecayTime = 5
		reverbSoundEffect.Density = 0.7
		reverbSoundEffect.WetLevel = -15
		reverbSoundEffect.DryLevel = 0
		SetEqualizer(6, -2, 2)
	elseif arg == "Underwater" then
		local reverbSoundEffect = Instance.new("ReverbSoundEffect", sound2)
		reverbSoundEffect.DecayTime = 1.5
		reverbSoundEffect.Density = 1
		reverbSoundEffect.WetLevel = -6
		reverbSoundEffect.DryLevel = -4
		SetEqualizer(4, -12, -25)
	elseif arg == "Kid" then
		SetPitch(1.45)
		SetEqualizer(-5, 2, 4)
	elseif arg == "Robot" then
		local flangeSoundEffect = Instance.new("FlangeSoundEffect", sound2)
		flangeSoundEffect.Depth = 0.5
		flangeSoundEffect.Rate = 3
		local tremoloSoundEffect = Instance.new("TremoloSoundEffect", sound2)
		tremoloSoundEffect.Depth = 1
		tremoloSoundEffect.Frequency = 4
		SetEqualizer(-5, 5, 2)
	elseif arg == "Slowed" then
		SetPitch(0.72)
		Instance.new("DistortionSoundEffect", sound2).Level = 0.35
		local reverbSoundEffect = Instance.new("ReverbSoundEffect", sound2)
		reverbSoundEffect.DecayTime = 4
		reverbSoundEffect.WetLevel = -10
		SetEqualizer(8, -2, -12)
	end
end

SelecionarEqua = function(arg)
	local children = ScrollEqua:GetChildren()

	local function fn14(arg2)
		if not arg2:IsA("ImageButton") or arg2.Name == "Resetar" then
			return
		end
		local imageLabel = arg2:FindFirstChildOfClass("ImageLabel")
		arg2.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
		Stroke(arg2, 50, 50, 50, 2)

		if imageLabel then
			Stroke(imageLabel, 50, 50, 50, 2)
		end
	end

	for _, child in ipairs(children) do
		fn14(child)
	end

	local imageLabel = arg:FindFirstChildOfClass("ImageLabel")
	arg.BackgroundColor3 = Color3.fromRGB(139, 0, 0)
	Stroke(arg, 255, 0, 0, 2)

	if imageLabel then
		Stroke(imageLabel, 255, 0, 0, 2)
	end

	if arg.Name == "Nenhum" then
		SetEffect("Nenhum")
	elseif arg.Name == "Reverb" then
		SetEffect("Reverb")
	elseif arg.Name == "Echo" then
		SetEffect("Echo")
	elseif arg.Name == "Distortion" then
		SetEffect("Distortion")
	elseif arg.Name == "Chorus" then
		SetEffect("Chorus")
	elseif arg.Name == "Flanger" then
		SetEffect("Flanger")
	elseif arg.Name == "Tremolo" then
		SetEffect("Tremolo")
	elseif arg.Name == "Compressor" then
		SetEffect("Compressor")
	elseif arg.Name == "Radio" then
		SetEffect("Radio")
	elseif arg.Name == "Cinema" then
		SetEffect("Cinema")
	elseif arg.Name == "Underwater" then
		SetEffect("Underwater")
	elseif arg.Name == "Kid" then
		SetEffect("Kid")
	elseif arg.Name == "Robot" then
		SetEffect("Robot")
	elseif arg.Name == "Slowed" then
		SetEffect("Slowed")
	end
end

VolumeBox.FocusLost:Connect(function()
	local requested = math.clamp(EquaValue(VolumeBox.Text, sound2.Volume), 0, 10)
	-- Applying >3 is only possible after the user explicitly confirms.
	if requested > 3 then
		if type(V3AskHighVolume) == "function" then
			V3AskHighVolume(requested)
		else
			VolumeBox.Text = tostring(sound2.Volume)
		end
	else
		SetVolume(requested)
	end
end)

PitchBox.FocusLost:Connect(function()
	SetPitch(EquaValue(PitchBox.Text, 1))
end)

GravesBox.FocusLost:Connect(function()
	local v18 = EquaValue
	local text2 = AgudosBox.Text
	SetEqualizer(EquaValue(GravesBox.Text, 1), EquaValue(MediosBox.Text, 1), v18(text2, 1))
end)

MediosBox.FocusLost:Connect(function()
	local v18 = EquaValue
	local text2 = AgudosBox.Text
	SetEqualizer(EquaValue(GravesBox.Text, 1), EquaValue(MediosBox.Text, 1), v18(text2, 1))
end)

AgudosBox.FocusLost:Connect(function()
	local v18 = EquaValue
	local text2 = AgudosBox.Text
	SetEqualizer(EquaValue(GravesBox.Text, 1), EquaValue(MediosBox.Text, 1), v18(text2, 1))
end)

for _, child in ipairs(ScrollEqua:GetChildren()) do
	if child:IsA("ImageButton") and child.Name ~= "Resetar" then
		child.MouseButton1Click:Connect(function()
			SelecionarEqua(child)
		end)
	end
end

ResetarEqua.MouseButton1Click:Connect(function()
	SetVolume(1)
	SetPitch(1)
	SelecionarEqua(Nenhum)
	fn3(Traducao.Sucesso, Traducao.RsetadoEqua, 5)
end)

NumeroGC = function(arg)
	if arg == false then
		ContadorJA.Visible = false
		ContadorJABO.Visible = false
		ContadorJANU.Text = "0"
		ContadorJANUBO.Text = "0"
		return
	end

	ContadorJA.Visible = not flag17
	ContadorJABO.Visible = true
	local text2 = ContadorJANUBO.Text
	if text2 == "9+" then
		return
	end
	local n8 = tonumber(text2) or 1

	if n8 < 9 then
		local n9 = n8 + 1
		ContadorJANU.Text = tostring(n9)
		ContadorJANUBO.Text = tostring(n9)
	else
		ContadorJANU.Text = "9+"
		ContadorJANUBO.Text = "9+"
	end
end

if websocket_ then
	Botao5.BackgroundTransparency = 0
	Icone5.BackgroundTransparency = 0
	Icone5.ImageTransparency = 0
	Nome5.TextColor3 = Color3.fromRGB(255, 255, 255)
	Stroke(Nome5, 0, 0, 0, 1.5)
end

Tela = function(arg)
	if arg == n then
		return
	end
	local tbl13 = { Tela1, Tela2, Tela3, Tela4, Tela5, Tela6 }
	local v18 = ScrollNave:FindFirstChild("Botao" .. arg)
	if arg == 5 and v18 and v18.BackgroundTransparency > 0 then
		fn3(Traducao.Erro, Traducao.ExploitIcomGC, 5)
		return
	end
	n = arg

	if arg == 5 then
		NumeroGC(false)
	end

	for i = 1, #tbl13 do
		tbl13[i].Visible = false
	end

	fn2("102702078778790")

	for _, child in ipairs(ScrollNave:GetChildren()) do
		if child:IsA("ImageButton") then
			child.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
			local uiStroke = child:FindFirstChild("UIStroke")

			if uiStroke then
				uiStroke.Color = Color3.fromRGB(50, 50, 50)
			end

			local imageLabel = child:FindFirstChildWhichIsA("ImageLabel")

			if imageLabel then
				local uiStroke2 = imageLabel:FindFirstChild("UIStroke")

				if uiStroke2 then
					uiStroke2.Color = Color3.fromRGB(50, 50, 50)
				end
			end
		end
	end

	if tbl13[arg] then
		tbl13[arg].Visible = true
	end

	if v18 then
		local color = Color3.fromRGB(139, 0, 0)
		local color2 = Color3.fromRGB(255, 0, 0)

		if arg == 6 then
			color = Color3.fromRGB(255, 215, 0)
			color2 = Color3.fromRGB(184, 134, 11)
		end

		v18.BackgroundColor3 = color
		local uiStroke = v18:FindFirstChild("UIStroke")

		if uiStroke then
			uiStroke.Color = color2
		end

		local imageLabel = v18:FindFirstChildWhichIsA("ImageLabel")

		if imageLabel then
			local uiStroke2 = imageLabel:FindFirstChild("UIStroke")

			if uiStroke2 then
				uiStroke2.Color = color2
			end
		end
	end
end

Botao1.MouseButton1Click:Connect(function()
	Tela(1)
end)

Botao2.MouseButton1Click:Connect(function()
	Tela(2)
end)

Botao3.MouseButton1Click:Connect(function()
	Tela(3)
end)

Botao4.MouseButton1Click:Connect(function()
	Tela(4)
end)

Botao5.MouseButton1Click:Connect(function()
	Tela(5)
end)

Botao6.MouseButton1Click:Connect(function()
	Tela(6)
end)

Discord.MouseButton1Click:Connect(function()
	if flag3 then
		return
	end
	flag3 = true
	local tween4 = v6:Create(UIScaleDis, tweenInfo, { Scale = 0.9 })
	local tween5 = v6:Create(IconeDiscord, tweenInfo, { Rotation = -6 })
	tween4:Play()
	tween5:Play()
	tween4.Completed:Wait()
	local tween6 = v6:Create(UIScaleDis, tweenInfo2, { Scale = 1 })
	local tween7 = v6:Create(IconeDiscord, tweenInfo2, { Rotation = 0 })
	tween6:Play()
	tween7:Play()
	fn3(Traducao.LinkCopiado, "https://discord.gg/kbh2dEdnYP", 10)
	YmpClipboard("https://discord.gg/kbh2dEdnYP")
	tween6.Completed:Wait()
	flag3 = false
end)

You.MouseButton1Click:Connect(function()
	if flag4 then
		return
	end
	flag4 = true
	local tween4 = v6:Create(UIScaleYou, tweenInfo, { Scale = 0.9 })
	local tween5 = v6:Create(IconeYou, tweenInfo, { Rotation = -6 })
	tween4:Play()
	tween5:Play()
	tween4.Completed:Wait()
	local tween6 = v6:Create(UIScaleYou, tweenInfo2, { Scale = 1 })
	local tween7 = v6:Create(IconeYou, tweenInfo2, { Rotation = 0 })
	tween6:Play()
	tween7:Play()
	fn3("YouTube", "@Termux_404", 10)
	tween6.Completed:Wait()
	flag4 = false
end)

local tbl13 = {}
local tween4 = v6:Create(TempoAtual, tweenInfo4, { Position = UDim2.new(0, 6, 0, 6) })
local tween5 = v6:Create(TempoTotal, tweenInfo4, { Position = UDim2.new(0, 174, 0, 6) })
local tween6 = v6:Create(Repetir, tweenInfo4, { Position = UDim2.new(0.5, -35, 0.5, -54) })
local tween7 = v6:Create(Miniplayer, tweenInfo4, { Position = UDim2.new(0.5, 5, 0.5, -54) })
local create = v6.Create
local v18 = BarraProgresso
local tbl14 = { Position = UDim2.new(0, 6, 0, 103) }
tbl13[1] = tween4
tbl13[2] = tween5
tbl13[3] = tween6
tbl13[4] = tween7

do
	local values = table.pack(create(v6, v18, tweenInfo4, tbl14))
	table.move(values, 1, values.n, 5, tbl13)
end

tweensMostrar = tbl13
local tbl15 = {}
local tween8 = v6:Create(TempoAtual, tweenInfo4, { Position = UDim2.new(0, -60, 0, 6) })
local tween9 = v6:Create(TempoTotal, tweenInfo4, { Position = UDim2.new(0, 235, 0, 6) })
local tween10 = v6:Create(Repetir, tweenInfo4, { Position = UDim2.new(0.5, -35, 0.5, -120) })
local tween11 = v6:Create(Miniplayer, tweenInfo4, { Position = UDim2.new(0.5, 5, 0.5, -120) })
local create2 = v6.Create
local v19 = BarraProgresso
local tbl16 = { Position = UDim2.new(0, 6, 0, 125) }
tbl15[1] = tween8
tbl15[2] = tween9
tbl15[3] = tween10
tbl15[4] = tween11

do
	local values = table.pack(create2(v6, v19, tweenInfo4, tbl16))
	table.move(values, 1, values.n, 5, tbl15)
end

tweensOcultar = tbl15
infoTweenMini = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
listaControlesMini = { MiniBack, MiniRetroceder, MiniPlay, MiniAvancar, MiniSkip, TelaCheia, FecharMini }

Exibir = function()
	if flag6 then
		return
	end
	flag6 = true
	fn2("123430321654900")
	task.wait(0.1)
	flag5 = not flag5
	local v20 = flag5 and tweensMostrar or tweensOcultar

	for _, v21 in ipairs(v20) do
		v21:Play()
	end

	v20[1].Completed:Wait()
	flag6 = false
end

BotaoTela.MouseButton1Click:Connect(function()
	Exibir()
end)

Repetir.MouseButton1Click:Connect(function()
	if Repetir.Image == "rbxassetid://72571947341676" then
		Repetir.Image = "rbxassetid://133261841375114"
		fn3(Traducao.PlayMode, Traducao.Repetir, 8)
		str4 = "nill"
		sound2.Looped = true
		Video.Looped = true
		MiniVideo.Looped = true
	elseif Repetir.Image == "rbxassetid://133261841375114" then
		Repetir.Image = "rbxassetid://70388482182322"
		fn3(Traducao.PlayMode, Traducao.Random, 8)
		str4 = "Random"
		sound2.Looped = false
		Video.Looped = false
		MiniVideo.Looped = false
	else
		Repetir.Image = "rbxassetid://72571947341676"
		fn3(Traducao.PlayMode, Traducao.Auto, 8)
		str4 = "Auto"
		sound2.Looped = false
		Video.Looped = false
		MiniVideo.Looped = false
	end
end)

Miniplayer.MouseButton1Click:Connect(function()
	if not flag19 then
		fn3(Traducao.OpcaoBloqueadaTitle, Traducao.OpcaoBloqueadaText, 10)
		return
	end

	if BloquearMidia then
		fn3(Traducao.Aguarde, Traducao.DownloadFazendo, 5)
		return
	end

	if Miniplayer.Image == "rbxassetid://102723588572082" then
		Miniplayer.Image = "rbxassetid://84519235983477"
		fn2("85730811347567")
		SetMiniPlayer(true)
	elseif Miniplayer.Image == "rbxassetid://84519235983477" then
		Miniplayer.Image = "rbxassetid://102723588572082"
		fn2("85730811347567")
		SetMiniPlayer(false)
	end
end)

aplicarVisibilidadeMini = function(arg)
	flag11 = true
	local n8 = #listaControlesMini

	for _, v20 in ipairs(listaControlesMini) do
		if arg then
			v20.Visible = true
		end

		local tbl17 = {}

		if v20:IsA("ImageButton") or v20:IsA("ImageLabel") then
			tbl17.ImageTransparency = arg and 0 or 1
		end

		if v20:IsA("TextButton") or v20:IsA("TextLabel") then
			tbl17.TextTransparency = arg and 0 or 1
		end

		if v20.BackgroundTransparency ~= nil then
			tbl17.BackgroundTransparency = arg and 0 or 1
		end

		local tween12 = v6:Create(v20, infoTweenMini, tbl17)
		tween12:Play()

		tween12.Completed:Once(function()
			n8 -= 1

			if not arg then
				v20.Visible = false
			end

			if n8 <= 0 then
				flag11 = false
			end
		end)
	end
end

imageButton2.MouseButton1Click:Connect(function()
	if flag11 then
		return
	end

	if imageButton2:GetAttribute("Blocked") then
		return
	end

	if imageButton2:GetAttribute("Moved") then
		imageButton2:SetAttribute("Moved", false)
		return
	end
	estadoMiniUI = not estadoMiniUI
	aplicarVisibilidadeMini(estadoMiniUI)
end)

imageButton.MouseButton1Click:Connect(function()
	if imageButton:GetAttribute("Blocked") then
		return
	end

	if imageButton:GetAttribute("Moved") then
		imageButton:SetAttribute("Moved", false)
		return
	end
	imageButton.Visible = false
	frame.Visible = true

	if Tela5.Visible then
		NumeroGC(false)
	end

	fn2("122954374321453")
end)

BotaoFechar.MouseButton1Click:Connect(function()
	frame.Visible = false
	task.wait(0.2)
	imageButton.Visible = true
end)

animar = function(arg)
	if tbl8[arg] then
		return
	end
	tbl8[arg] = true
	local size = arg.Size
	local position = arg.Position

	if tbl9[arg] then
		for _, v20 in ipairs(tbl9[arg]) do
			v20:Cancel()
		end
	end

	tbl9[arg] = {}
	fn2("136328893130485")
	local tween12 = v6:Create(arg, tweenInfo5, { Size = size - UDim2.new(0, 6, 0, 6), Position = position + UDim2.new(0, 3, 0, 3) })
	local tween13 = v6:Create(arg, tweenInfo6, { Size = size, Position = position })
	local tween14 = v6:Create(arg, TweenInfo.new(0.05), { Rotation = 6 })
	local tween15 = v6:Create(arg, TweenInfo.new(0.05), { Rotation = -6 })
	local tween16 = v6:Create(arg, TweenInfo.new(0.05), { Rotation = 0 })
	table.insert(tbl9[arg], tween12)
	table.insert(tbl9[arg], tween13)
	table.insert(tbl9[arg], tween14)
	table.insert(tbl9[arg], tween15)
	table.insert(tbl9[arg], tween16)
	tween12:Play()
	tween12.Completed:Wait()
	tween13:Play()
	tween14:Play()
	tween14.Completed:Wait()
	tween15:Play()
	tween15.Completed:Wait()
	tween16:Play()
	tween16.Completed:Wait()
	tbl8[arg] = nil
end

FecharMini.MouseButton1Click:Connect(function()
	fn2("85730811347567")
	Miniplayer.Image = "rbxassetid://102723588572082"
	SetMiniPlayer(false)
end)

Voltar.MouseButton1Click:Connect(function()
	Back()
	animar(Voltar)
end)

Retroceder.MouseButton1Click:Connect(function()
	Retroceder10s()
	animar(Retroceder)
end)

Play.MouseButton1Click:Connect(function()
	Pause()
	animar(Play)
end)

Adiantar.MouseButton1Click:Connect(function()
	Avancar10s()
	animar(Adiantar)
end)

Pular.MouseButton1Click:Connect(function()
	Skip()
	animar(Pular)
end)

MiniBack.MouseButton1Click:Connect(function()
	Back()
	animar(MiniBack)
end)

MiniRetroceder.MouseButton1Click:Connect(function()
	Retroceder10s()
	animar(MiniRetroceder)
end)

MiniPlay.MouseButton1Click:Connect(function()
	Pause()
	animar(MiniPlay)
end)

MiniAvancar.MouseButton1Click:Connect(function()
	Avancar10s()
	animar(MiniAvancar)
end)

MiniSkip.MouseButton1Click:Connect(function()
	Skip()
	animar(MiniSkip)
end)

TelaCheia.MouseButton1Click:Connect(function()
	if isAnimating then
		return
	end
	isAnimating = true
	flag10 = not flag10
	local udim24

	if flag10 then
		udim24 = UDim2.new(udim2.X.Scale * 1.4, 0, udim2.Y.Scale * 1.4, 0)
		TelaCheia.Image = "rbxassetid://104681366724942"
		fn2("125296945528316")
		MiniBack.Size = UDim2.new(0.18, -8, 0.29, 0)
		MiniRetroceder.Size = UDim2.new(0.18, -8, 0.29, 0)
		MiniPlay.Size = UDim2.new(0.18, -8, 0.29, 0)
		MiniAvancar.Size = UDim2.new(0.18, -8, 0.29, 0)
		MiniSkip.Size = UDim2.new(0.18, -8, 0.29, 0)
		TelaCheia.Size = UDim2.new(0.18, -8, 0.29, 0)
		FecharMini.Size = UDim2.new(0.18, -8, 0.29, 0)
	else
		udim24 = udim2
		TelaCheia.Image = "rbxassetid://73952228795506"
		fn2("125296945528316")
		MiniBack.Size = UDim2.new(0.18, -8, 0.27, 0)
		MiniRetroceder.Size = UDim2.new(0.18, -8, 0.27, 0)
		MiniPlay.Size = UDim2.new(0.18, -8, 0.27, 0)
		MiniAvancar.Size = UDim2.new(0.18, -8, 0.27, 0)
		MiniSkip.Size = UDim2.new(0.18, -8, 0.27, 0)
		TelaCheia.Size = UDim2.new(0.18, -8, 0.27, 0)
		FecharMini.Size = UDim2.new(0.18, -8, 0.27, 0)
	end

	local tween12 = v6:Create(imageButton2, TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Size = udim24 })
	tween12:Play()

	tween12.Completed:Connect(function()
		isAnimating = false
	end)
end)

REPORT_ID = nil
REPORT_MOTIVO = nil

local function fn14(arg)
	if REPORT_MOTIVO == nil then
		fn3(Traducao.ReportErro, Traducao.ReportErro10, 8)
		return
	end
	local n8 = #REPORT_MOTIVO
	if n8 < 10 or n8 > 200 then
		fn3(Traducao.ReportErro, Traducao.ReportErro11, 8)
		return
	end
	Denunciar.Active = false
	CancelarReport.Active = false
	DenunciarTexto.Text = "..."
	CancelarReportTexto.Text = "..."

	local ok3, result3 = pcall(function()
		return YmpRequest({
			Url = str3 .. "/report",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = HttpService:JSONEncode({ key = KEY_ATUAL, hwid = YmpHwid(), msgid = tostring(arg), reason = REPORT_MOTIVO }),
		})
	end)

	if ok3 then
		local str10 = tostring(result3.Body or result3):gsub("^\"", ""):gsub("\"$", "")

		if str10 == "request denied" then
			fn3(Traducao.ReportErro, Traducao.ReportErro1, 8)
		elseif str10 == "invalid report" then
			fn3(Traducao.ReportErro, Traducao.ReportErro2, 8)
		elseif str10 == "server error" then
			fn3(Traducao.ReportErro, Traducao.ReportErro3, 8)
		elseif str10 == "too many reports" then
			fn3(Traducao.ReportErro, Traducao.ReportErro4, 8)
		elseif str10 == "reporting to oneself is not allowed" then
			fn3(Traducao.ReportErro, Traducao.ReportErro5, 8)
		elseif str10 == "already reported by you" then
			fn3(Traducao.ReportErro, Traducao.ReportErro6, 8)
		elseif str10 == "already reported by another" then
			fn3(Traducao.ReportErro, Traducao.ReportErro7, 8)
		elseif str10 == "banned" then
			fn3(Traducao.ReportErro, Traducao.ReportErro8, 8)
		elseif string.find(tostring(str10), "reported") then
			fn3(Traducao.ReportSucesso, Traducao.ReportSucesso2, 8)
			task.wait(0.5)
			REPORT_ID = nil
			REPORT_MOTIVO = nil
			TextoReportFrame.Text = ""
			MotivoBox.Text = ""
			FotoReport.Image = ""
			ReportFrame.Visible = false
			frame.Visible = true
		else
			fn3(Traducao.ReportErro, Traducao.ReportErro3, 8)
		end
	else
		fn3(Traducao.ReportErro, Traducao.ReportErro3, 8)
	end

	task.wait(0.5)
	Denunciar.Active = true
	CancelarReport.Active = true
	DenunciarTexto.Text = "Report"
	CancelarReportTexto.Text = Traducao.Cancelar
end

Reportar = function(arg, arg2, image)
	REPORT_ID = arg2
	TextoReportFrame.Text = Traducao.AvisoReport1 .. " '{" .. arg .. "}' " .. Traducao.AvisoReport2
	FotoReport.Image = image
	ReportFrame.Visible = true
	frame.Visible = false
end

local function fn15(arg)
	if Warn.Visible then
		return
	end

	if v12 and v12.Playing then
		Pause()
	end

	if frame.Visible then
		frame.Visible = false
	end

	if imageButton.Visible then
		imageButton.Visible = false
	end

	if ReportFrame.Visible then
		REPORT_ID = nil
		TextoReportFrame.Text = ""
		FotoReport.Image = ""
		ReportFrame.Visible = false
	end

	task.wait(0.1)
	CloseWarn.BackgroundTransparency = 0.7
	CloseWarnTexto.TextColor3 = Color3.fromRGB(20, 20, 20)
	Warn.Visible = true
	BlurEffect.Size = 56
	fn2("107089652181213")
	TextoWarn.Text = Traducao.MsgMod .. " " .. arg
	task.wait(5)
	CloseWarn.BackgroundTransparency = 0
	CloseWarnTexto.TextColor3 = Color3.fromRGB(255, 255, 255)
end

ProFinal = function()
	local n8 = ScrollGC.AbsoluteCanvasSize.Y - ScrollGC.AbsoluteWindowSize.Y

	if tween3 then
		tween3:Cancel()
	end

	tween3 = v6:Create(ScrollGC, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CanvasPosition = Vector2.new(0, n8) })
	tween3:Play()
end

ChekFinal = function()
	local y = ScrollGC.CanvasPosition.Y
	return math.max(ScrollGC.AbsoluteCanvasSize.Y - ScrollGC.AbsoluteWindowSize.Y, 0) - y <= 5
end

local function fn16(arg, text2, arg2, arg3)
	layoutOrder += 1
	task.wait()

	local function fn17(arg4)
		if not (FotoTradu and FotoTradu.Image == "rbxassetid://72657045512999") then
			return arg4
		end

		local ok3, result3 = pcall(function()
			return TraduzirMsg(arg4)
		end)

		return ok3 and result3 or arg4
	end

	local v20 = fn17(arg2 or "")
	local result3 = nil

	if arg ~= "ymp" then
		local num = tonumber(arg)
		if not num then
			return
		end

		if tbl11[num] then
			result3 = tbl11[num]
		else
			local ok3

			ok3, result3 = pcall(function()
				local response = game:HttpGet("https://users.roblox.com/v1/users/" .. num)

				return {
					displayName = game:GetService("HttpService"):JSONDecode(response).displayName,
					image = "https://www.roblox.com/headshot-thumbnail/image?userId=" .. num .. "&width=420&height=420&format=png",
				}
			end)

			if not ok3 or not result3 or not result3.displayName then
				return
			end
			tbl11[num] = result3
		end
	end

	if not Tela5.Visible or imageButton.Visible == true then
		NumeroGC()
	end

	local v21 = ChekFinal()
	local frame3 = Instance.new("Frame")
	frame3.Size = UDim2.new(0.9, 0, 0, 0)
	frame3.AutomaticSize = Enum.AutomaticSize.Y
	frame3.BackgroundTransparency = 1
	frame3.BorderSizePixel = 0
	frame3.LayoutOrder = layoutOrder
	frame3.Parent = ScrollGC
	local uiListLayout = Instance.new("UIListLayout")
	uiListLayout.Parent = frame3
	uiListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	uiListLayout.Padding = UDim.new(0, 10)
	local imageLabel = Instance.new("ImageLabel")
	imageLabel.Size = UDim2.new(0, 40, 0, 40)
	imageLabel.Position = UDim2.new(0, 1, 0, 1)
	imageLabel.BackgroundTransparency = 1
	imageLabel.Parent = frame3
	local frame4 = Instance.new("Frame")
	frame4.Size = UDim2.new(0, 60, 0, 15)
	frame4.Position = UDim2.new(0, 47, 0, 12)
	frame4.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
	frame4.BorderSizePixel = 0
	frame4.Parent = imageLabel
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(1, 0, 1, 0)
	textLabel.BackgroundTransparency = 1
	textLabel.TextColor3 = Color3.fromRGB(192, 192, 192)
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.TextScaled = true
	textLabel.Parent = frame4
	local uiPadding = Instance.new("UIPadding")
	uiPadding.PaddingLeft = UDim.new(0, 1)
	uiPadding.PaddingTop = UDim.new(0, 1)
	uiPadding.PaddingRight = UDim.new(0, 1)
	uiPadding.PaddingBottom = UDim.new(0, 1)
	uiPadding.Parent = textLabel
	local frame5 = Instance.new("Frame")
	frame5.Size = UDim2.new(0, 60, 0, 15)
	frame5.Position = UDim2.new(0, 112, 0, 12)
	frame5.BackgroundColor3 = Color3.fromRGB(30, 30, 32)
	frame5.BorderSizePixel = 0
	frame5.Parent = imageLabel
	local textLabel2 = Instance.new("TextLabel")
	textLabel2.Size = UDim2.new(1, -7, 1, 0)
	textLabel2.Position = UDim2.new(0, 4, 0, 0)
	textLabel2.BackgroundTransparency = 1
	textLabel2.TextColor3 = Color3.fromRGB(192, 192, 192)
	textLabel2.Font = Enum.Font.SourceSansBold
	textLabel2.TextScaled = true
	textLabel2.Parent = frame5
	local imageButton3 = Instance.new("ImageButton")
	imageButton3.Size = UDim2.new(0, 17, 0, 17)
	imageButton3.Position = UDim2.new(0, 177, 0, 12)
	imageButton3.BackgroundTransparency = 1
	imageButton3.BorderSizePixel = 0
	imageButton3.Parent = imageLabel
	local textLabel3 = Instance.new("TextLabel")
	textLabel3.Size = UDim2.new(1, 0, 1, 0)
	textLabel3.BackgroundTransparency = 1
	textLabel3.Font = Enum.Font.SourceSansBold
	textLabel3.TextScaled = true
	textLabel3.TextColor3 = Color3.fromRGB(192, 192, 192)
	textLabel3.Text = "C"
	textLabel3.Parent = imageButton3
	local imageButton4 = Instance.new("ImageButton")
	imageButton4.Size = UDim2.new(0, 17, 0, 17)
	imageButton4.Position = UDim2.new(0, 200, 0, 12)
	imageButton4.BackgroundTransparency = 1
	imageButton4.BorderSizePixel = 0
	imageButton4.Visible = arg ~= tostring(userId) and arg ~= "ymp"
	imageButton4.Parent = imageLabel
	local imageLabel2 = Instance.new("ImageLabel")
	imageLabel2.Size = UDim2.new(0, 10, 0, 10)
	imageLabel2.Position = UDim2.new(0, 4, 0, 4)
	imageLabel2.BackgroundTransparency = 1
	imageLabel2.Image = "rbxassetid://74995247007994"
	imageLabel2.Parent = imageButton4
	local textSize = game:GetService("TextService"):GetTextSize(v20, 16, Enum.Font.SourceSansBold, Vector2.new(170, math.huge))
	local frame6 = Instance.new("Frame")
	frame6.Size = UDim2.new(0, 180, 0, textSize.Y + 10)
	frame6.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	frame6.BackgroundTransparency = 0.7
	frame6.BorderSizePixel = 0
	frame6.Parent = frame3
	local textLabel4 = Instance.new("TextLabel")
	textLabel4.Size = UDim2.new(0, 170, 0, textSize.Y)
	textLabel4.BackgroundTransparency = 1
	textLabel4.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel4.Font = Enum.Font.SourceSansBold
	textLabel4.TextWrapped = true
	textLabel4.TextXAlignment = Enum.TextXAlignment.Left
	textLabel4.TextYAlignment = Enum.TextYAlignment.Top
	textLabel4.TextSize = 14
	textLabel4.Text = v20
	textLabel4.Parent = frame6
	local uiPadding2 = Instance.new("UIPadding")
	uiPadding2.PaddingLeft = UDim.new(0, 5)
	uiPadding2.PaddingRight = UDim.new(0, 5)
	uiPadding2.PaddingTop = UDim.new(0, 5)
	uiPadding2.PaddingBottom = UDim.new(0, 5)
	uiPadding2.Parent = frame6

	imageButton3.MouseButton1Click:Connect(function()
		fn3(Traducao.TextoCopiado, v20, 5)
		YmpClipboard(v20)
	end)

	if arg == "ymp" then
		imageLabel.Image = "rbxassetid://83758613781843"
		imageLabel.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
		textLabel.Text = "YMP OFFICIAL"
		textLabel.TextColor3 = Color3.fromRGB(255, 0, 0)
		textLabel2.Text = Traducao.Sistema
		textLabel2.TextColor3 = Color3.fromRGB(255, 0, 0)
		textLabel3.TextColor3 = Color3.fromRGB(255, 0, 0)
		Stroke(imageLabel, 255, 255, 255, 1)
		Stroke(frame4, 255, 255, 255, 1)
		Stroke(frame5, 255, 255, 255, 1)
		Stroke(imageButton3, 255, 255, 255, 1)
		Stroke(imageButton4, 255, 255, 255, 1)
		Stroke(textLabel2, 255, 255, 255, 0.5)
		Stroke(textLabel3, 255, 255, 255, 0.5)
		Stroke(textLabel, 255, 255, 255, 0.5)
	else
		imageLabel.Image = result3.image and result3.image ~= "" and result3.image or "rbxassetid://106804518898726"
		textLabel.Text = result3.displayName
		textLabel2.Text = text2
		Stroke(imageLabel, 50, 50, 50, 1)
		Stroke(frame4, 50, 50, 50, 1)
		Stroke(frame5, 50, 50, 50, 1)
		Stroke(imageButton3, 50, 50, 50, 1)
		Stroke(imageButton4, 50, 50, 50, 1)
		Stroke(textLabel, 50, 50, 50, 0.5)
	end

	Corner(imageLabel, 30)
	Corner(frame4, 30)
	Corner(frame5, 30)
	Corner(imageButton3, 30)
	Corner(imageButton4, 30)
	Corner(frame6, 5)
	Stroke(frame6, 50, 50, 50, 0.2)

	imageButton4.MouseButton1Click:Connect(function()
		if not flag19 then
			fn3(Traducao.ReportErro, Traducao.ReportErro1, 10)
			return
		end
		Reportar(text2, arg3, imageLabel.Image)
	end)

	if v21 then
		task.wait()
		ProFinal()
	end
end

local function fn17(arg, text2, arg2, arg3, arg4)
	layoutOrder += 1
	task.wait()
	local str10 = arg4 or ""

	local function fn18(arg5)
		local tbl17 = {}
		local n8 = 1

		while n8 <= #arg5 do
			local v20, v21, v22, v23 = string.find(arg5, "<:([%w_]+):(%d+)>", n8)

			if v20 then
				if v20 > n8 then
					table.insert(tbl17, { tipo = "texto", valor = string.sub(arg5, n8, v20 - 1) })
				end

				table.insert(tbl17, { tipo = "emoji", id = v23 })
				n8 = v21 + 1
			else
				table.insert(tbl17, { tipo = "texto", valor = string.sub(arg5, n8) })
				break
			end
		end

		return tbl17
	end

	local function fn19(arg5)
		if not (FotoTradu and FotoTradu.Image == "rbxassetid://72657045512999") then
			return arg5
		end

		local ok3, result3 = pcall(function()
			return TraduzirMsg(arg5)
		end)

		return ok3 and result3 or arg5
	end

	local v20 = fn18(str10)

	for _, v21 in ipairs(v20) do
		if v21.tipo == "texto" then
			v21.valor = fn19(v21.valor)
		end
	end

	local tbl17 = {}

	for _, v21 in ipairs(v20) do
		if v21.tipo == "emoji" then
			local id = v21.id
			local str11 = "YouTube Music Player/internal/Cache/emoji_" .. id .. ".png"

			if isfile and isfile(str11) then
				tbl17[id] = getcustomasset(str11)
			else
				local ok3, result3 = pcall(function()
					return game:HttpGet("https://cdn.discordapp.com/emojis/" .. id .. ".png")
				end)

				ok3 = ok3 and result3 and writefile
				local str12 = "rbxassetid://110787075859454"

				if ok3 then
					if pcall(function()
						writefile(str11, result3)
					end) and getcustomasset then
						str12 = getcustomasset(str11)
					end
				end

				tbl17[id] = str12
			end
		end
	end

	local str11 = "YouTube Music Player/internal/Cache/Dc_" .. tostring(arg) .. ".jpg"
	local image

	if isfile and isfile(str11) then
		image = getcustomasset(str11)
	else
		local ok3, result3 = pcall(function()
			return game:HttpGet(arg3)
		end)

		ok3 = ok3 and writefile
		image = "rbxassetid://106804518898726"

		if ok3 then
			if pcall(function()
				writefile(str11, result3)
			end) and getcustomasset then
				image = getcustomasset(str11)
			end
		end
	end

	if not Tela5.Visible or imageButton.Visible == true then
		NumeroGC()
	end

	local v21 = ChekFinal()
	local frame3 = Instance.new("Frame")
	frame3.Size = UDim2.new(0.9, 0, 0, 0)
	frame3.AutomaticSize = Enum.AutomaticSize.Y
	frame3.BackgroundTransparency = 1
	frame3.BorderSizePixel = 0
	frame3.LayoutOrder = layoutOrder
	frame3.Parent = ScrollGC
	local uiListLayout = Instance.new("UIListLayout")
	uiListLayout.Parent = frame3
	uiListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	uiListLayout.Padding = UDim.new(0, 10)
	local imageLabel = Instance.new("ImageLabel")
	imageLabel.Size = UDim2.new(0, 40, 0, 40)
	imageLabel.Position = UDim2.new(0, 4, 0, 4)
	imageLabel.BackgroundTransparency = 1
	imageLabel.Image = image
	imageLabel.Parent = frame3
	local frame4 = Instance.new("Frame")
	frame4.Size = UDim2.new(0, 60, 0, 15)
	frame4.Position = UDim2.new(0, 47, 0, 12)
	frame4.Parent = imageLabel
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(1, 0, 1, 0)
	textLabel.Position = UDim2.new(0, 0, 0, 0)
	textLabel.BackgroundTransparency = 1
	textLabel.Text = text2 or ""
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.TextScaled = true
	textLabel.Parent = frame4
	local uiPadding = Instance.new("UIPadding")
	uiPadding.PaddingLeft = UDim.new(0, 1)
	uiPadding.PaddingTop = UDim.new(0, 1)
	uiPadding.PaddingRight = UDim.new(0, 1)
	uiPadding.PaddingBottom = UDim.new(0, 1)
	uiPadding.Parent = textLabel
	local frame5 = Instance.new("Frame")
	frame5.Size = UDim2.new(0, 60, 0, 15)
	frame5.Position = UDim2.new(0, 112, 0, 12)
	frame5.BorderSizePixel = 0
	frame5.Parent = imageLabel
	local textLabel2 = Instance.new("TextLabel")
	textLabel2.Size = UDim2.new(1, -7, 1, 0)
	textLabel2.Position = UDim2.new(0, 4, 0, 0)
	textLabel2.BackgroundTransparency = 1
	textLabel2.Font = Enum.Font.SourceSansBold
	textLabel2.TextScaled = true
	textLabel2.Parent = frame5
	local frame6 = Instance.new("Frame")
	frame6.Size = UDim2.new(1, -10, 0, 0)
	frame6.AutomaticSize = Enum.AutomaticSize.Y
	frame6.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	frame6.BackgroundTransparency = 0.7
	frame6.Parent = frame3
	local uiPadding2 = Instance.new("UIPadding")
	uiPadding2.PaddingLeft = UDim.new(0, 5)
	uiPadding2.PaddingRight = UDim.new(0, 5)
	uiPadding2.PaddingTop = UDim.new(0, 5)
	uiPadding2.PaddingBottom = UDim.new(0, 5)
	uiPadding2.Parent = frame6
	local imageButton3 = Instance.new("ImageButton")
	imageButton3.Size = UDim2.new(0, 17, 0, 17)
	imageButton3.Position = UDim2.new(0, 177, 0, 12)
	imageButton3.BorderSizePixel = 0
	imageButton3.Parent = imageLabel
	local textLabel3 = Instance.new("TextLabel")
	textLabel3.Size = UDim2.new(1, -7, 1, 0)
	textLabel3.Position = UDim2.new(0, 3, 0, 0)
	textLabel3.BackgroundTransparency = 1
	textLabel3.Font = Enum.Font.SourceSansBold
	textLabel3.TextScaled = true
	textLabel3.Text = "C"
	textLabel3.Parent = imageButton3
	local uiListLayout2 = Instance.new("UIListLayout")
	uiListLayout2.FillDirection = Enum.FillDirection.Horizontal
	uiListLayout2.Wraps = true
	uiListLayout2.SortOrder = Enum.SortOrder.LayoutOrder
	uiListLayout2.Padding = UDim.new(0, 2)
	uiListLayout2.Parent = frame6
	local uiPadding3 = Instance.new("UIPadding")
	uiPadding3.PaddingLeft = UDim.new(0, 5)
	uiPadding3.PaddingTop = UDim.new(0, 5)
	uiPadding3.PaddingRight = UDim.new(0, 5)
	uiPadding3.PaddingBottom = UDim.new(0, 5)
	uiPadding3.Parent = frame6

	imageButton3.MouseButton1Click:Connect(function()
		fn3(Traducao.TextoCopiado, arg4, 5)
		YmpClipboard(arg4)
	end)

	local function fn20(text3)
		if text3 == "" then
			return
		end
		local textLabel4 = Instance.new("TextLabel")
		textLabel4.BackgroundTransparency = 1
		textLabel4.TextColor3 = Color3.fromRGB(255, 255, 255)
		textLabel4.Font = Enum.Font.SourceSansBold
		textLabel4.TextSize = 14
		textLabel4.TextWrapped = true
		textLabel4.TextXAlignment = Enum.TextXAlignment.Left
		textLabel4.TextYAlignment = Enum.TextYAlignment.Top
		textLabel4.Text = text3
		local textSize = game:GetService("TextService"):GetTextSize(text3, 16, Enum.Font.SourceSansBold, Vector2.new(170, math.huge))
		local max = math.max
		local y = textSize.Y
		textLabel4.Size = UDim2.new(0, math.min(textSize.X, 170), 0, max(y, 21))
		textLabel4.Parent = frame6
	end

	local function fn21(arg5)
		local imageLabel2 = Instance.new("ImageLabel")
		imageLabel2.Size = UDim2.new(0, 21, 0, 21)
		imageLabel2.BackgroundTransparency = 1
		imageLabel2.Image = tbl17[arg5]
		imageLabel2.Parent = frame6
	end

	for _, v22 in ipairs(v20) do
		if v22.tipo == "texto" then
			fn20(v22.valor)
		else
			fn21(v22.id)
		end
	end

	if arg2 == "Mod" then
		textLabel.TextColor3 = Color3.fromRGB(255, 160, 122)
		frame4.BackgroundColor3 = Color3.fromRGB(255, 99, 71)
		frame5.BackgroundColor3 = Color3.fromRGB(255, 99, 71)
		imageButton3.BackgroundColor3 = Color3.fromRGB(255, 99, 71)
		textLabel2.Text = "Mod"
		textLabel2.TextColor3 = Color3.fromRGB(255, 160, 122)
		textLabel3.TextColor3 = Color3.fromRGB(255, 160, 122)
		Stroke(frame4, 255, 160, 122, 1)
		Stroke(imageLabel, 255, 160, 122, 1.5)
		Stroke(frame5, 255, 160, 122, 1)
		Stroke(imageButton3, 255, 160, 122, 1)
		Stroke(textLabel, 0, 0, 0, 1)
		Stroke(textLabel2, 0, 0, 0, 1)
		Stroke(textLabel3, 0, 0, 0, 1)
	elseif arg2 == "Admin" then
		textLabel.TextColor3 = Color3.fromRGB(220, 20, 60)
		frame4.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
		frame5.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
		imageButton3.BackgroundColor3 = Color3.fromRGB(178, 34, 34)
		textLabel2.Text = "Admin"
		textLabel2.TextColor3 = Color3.fromRGB(220, 20, 60)
		textLabel3.TextColor3 = Color3.fromRGB(220, 20, 60)
		Stroke(frame4, 220, 20, 60, 1)
		Stroke(imageLabel, 220, 20, 60, 1)
		Stroke(frame5, 220, 20, 60, 1)
		Stroke(imageButton3, 220, 20, 60, 1)
		Stroke(textLabel, 0, 0, 0, 1)
		Stroke(textLabel2, 0, 0, 0, 1)
		Stroke(textLabel3, 0, 0, 0, 1)
	elseif arg2 == "Dev" then
		textLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
		frame4.BackgroundColor3 = Color3.fromRGB(255, 255, 0)
		frame5.BackgroundColor3 = Color3.fromRGB(255, 255, 0)
		imageButton3.BackgroundColor3 = Color3.fromRGB(255, 255, 0)
		textLabel2.Text = "Dev"
		textLabel2.TextColor3 = Color3.fromRGB(255, 215, 0)
		textLabel3.TextColor3 = Color3.fromRGB(255, 215, 0)
		Stroke(frame4, 0, 0, 0, 1.5)
		Stroke(imageLabel, 0, 0, 0, 1.5)
		Stroke(textLabel, 0, 0, 0, 1)
		Stroke(frame5, 0, 0, 0, 1.5)
		Stroke(imageButton3, 0, 0, 0, 1.5)
		Stroke(textLabel2, 0, 0, 0, 1)
		Stroke(textLabel3, 0, 0, 0, 1)
	else
		textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		frame4.BackgroundColor3 = Color3.fromRGB(30, 144, 255)
		frame5.BackgroundColor3 = Color3.fromRGB(30, 144, 255)
		imageButton3.BackgroundColor3 = Color3.fromRGB(30, 144, 255)
		textLabel2.Text = "Discord"
		textLabel2.TextColor3 = Color3.fromRGB(255, 255, 255)
		textLabel3.TextColor3 = Color3.fromRGB(255, 255, 255)
		Stroke(frame4, 255, 255, 255, 1)
		Stroke(imageLabel, 255, 255, 255, 1)
		Stroke(textLabel, 0, 0, 0, 0.5)
		Stroke(frame5, 255, 255, 255, 1)
		Stroke(imageButton3, 255, 255, 255, 1)
		Stroke(textLabel2, 0, 0, 0, 0.5)
		Stroke(textLabel3, 0, 0, 0, 0.5)
	end

	Corner(imageLabel, 30)
	Corner(frame4, 30)
	Corner(frame5, 30)
	Corner(imageButton3, 30)
	Corner(frame6, 5)
	Stroke(frame6, 50, 50, 50, 0.2)

	if v21 then
		task.wait()
		ProFinal()
	end
end

IndoFinal = function(arg)
	if arg == v13 then
		return
	end
	estadoAtual = arg
	local v20 = arg and udim23 or udim22

	if v13 then
		tween2:Cancel()
	end

	tween2 = v6:Create(FinalGC, tweenInfo3, { Position = v20 })
	tween2:Play()
end

ScrollGC:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
	local y = ScrollGC.CanvasPosition.Y
	local flag22 = math.max(ScrollGC.AbsoluteCanvasSize.Y - ScrollGC.AbsoluteWindowSize.Y, 0) - y <= 120

	if flag22 ~= flag15 then
		flag15 = flag22
		IndoFinal(flag22)
	end
end)

FinalGC.MouseButton1Click:Connect(function()
	ProFinal()
end)

ScrollGC.ChildAdded:Connect(function()
	local tbl17 = {}
	EsperandoIMG.Visible = false
	ScrollGC.Visible = true

	for _, child in ipairs(ScrollGC:GetChildren()) do
		if child:IsA("Frame") then
			table.insert(tbl17, child)
		end
	end

	if #tbl17 > 30 then
		table.sort(tbl17, function(arg, arg2)
			return arg.LayoutOrder < arg2.LayoutOrder
		end)

		task.wait()
		tbl17[1]:Destroy()
	end
end)

local function fn18(arg)
	MsgErroGC.Visible = true
	MsgErroGC.Text = Traducao.GcBan .. " " .. tostring(arg or "")
	GCBox.Active = false
	GCBox.Visible = false
	SendGC.Visible = false
	Traduzir.Visible = false
	LinhaTraducao.Visible = false
	fn3(Traducao.Banido, Traducao.GcBan .. " " .. tostring(arg or ""), 10)
end

local function fn19()
	fn3(Traducao.Desbanido, Traducao.GcUnban, 10)

	if flag19 then
		MsgErroGC.Visible = false
		GCBox.Active = true
		GCBox.Visible = true
		SendGC.Visible = true
		Traduzir.Visible = true
		LinhaTraducao.Visible = true
	else
		MsgErroGC.Text = Traducao.GcKey
	end
end

local function fn20(arg)
	if arg == flag20 then
		return
	end

	if flag19 then
		return
	end

	if arg then
		if not flag16 and websocket_ ~= nil then
			flag20 = true
			MsgErroGC.Visible = false
			GCBox.Active = true
			GCBox.Visible = true
			SendGC.Visible = true
			Traduzir.Visible = true
			LinhaTraducao.Visible = true
			fn3(Traducao.Keyless, Traducao.KeylessOn, 15, 93360393539898)
		end
	elseif not flag19 and not flag16 then
		flag20 = false
		MsgErroGC.Visible = true
		MsgErroGC.Text = Traducao.GcKey
		GCBox.Active = false
		GCBox.Visible = false
		SendGC.Visible = false
		Traduzir.Visible = false
		LinhaTraducao.Visible = false
		fn3(Traducao.Keyless, Traducao.KeylessOff, 15, 93360393539898)
	end
end

hwidUrl = "wss://ymp-api.ddns.net/gc" .. "?hwid=" .. tostring(YmpHwid())

task.spawn(function()
	local flag22 = false
	local v20 = nil
	local n8 = 0
	local n9 = 0

	local function fn21()
		if not websocket_ then
			return
		end

		if flag22 then
			return
		end
		flag22 = true
		n8 += 1

		local ok3, result3 = pcall(function()
			local connect = websocket_.connect or websocket_.Connect or websocket_.new or websocket_.New
			if not connect then
				return nil
			end
			return connect(hwidUrl)
		end)

		if not ok3 or not result3 then
			flag22 = false
			return
		end
		v20 = result3
		flag22 = false

		if v20.OnClose then
			v20.OnClose:Connect(function()
				v20 = nil
			end)
		end

		local onMessage = result3.OnMessage or result3.onmessage or result3.MessageReceived

		if onMessage then
			onMessage:Connect(function(arg)
				if not arg then
					return
				end

				if arg == "keyless" then
					fn20(true)
					return
				end

				if arg == "unkeyless" then
					fn20(false)
					return
				end

				if arg:sub(1, 6) == "banned" then
					local match = arg:match("banned:%s*(%S+)")
					flag16 = true
					fn18(match)
					return
				end

				if arg == "unbanned" then
					flag16 = false
					fn19()
					return
				end

				if arg:sub(1, 6) == "warned" then
					fn15(arg:match("reason:%s*(.+)") or "")
					return
				end

				if arg:sub(1, 6) == "system" then
					local match = arg:match("message:%s*(.+)")

					if match then
						fn16("ymp", "a", match, "0")
						fn3(Traducao.Sistema, match, 10)
					else
						local match2 = arg:match("system\n(.+)")

						if match2 then
							fn16("ymp", "a", match2, "0")
						end
					end

					return
				end

				if arg:sub(1, 7) == "discord" then
					local match = arg:match("id:%s*([^\n]+)")
					local match2 = arg:match("name:%s*([^\n]+)")
					local match3 = arg:match("rank:%s*([^\n]+)")
					local match4 = arg:match("image:%s*([^\n]*)")
					local match5 = arg:match("message:%s*(.+)")

					if match and match2 and match3 and match5 then
						fn17(match, match2, match3, match4 ~= "" and match4 or nil, match5)
					end

					return
				end

				local match = arg:match("UserId:%s*(%d+)")
				local match2 = arg:match("id:%s*(%S+)")
				local match3 = arg:match("message:%s*(.+)")
				local match4 = arg:match("msgid:%s*(%d+)")

				if match and match2 and match3 then
					fn16(match, match2, match3, match4)
				end
			end)
		end
	end

	task.spawn(function()
		while task.wait(2) do
			if websocket_ then
				if not flag22 then
					if not v20 then
						if not (os.clock() - n9 < 3) then
							n9 = os.clock()
							fn21()
						end
					end
				end
			end
		end
	end)

	fn21()
end)

local function fn21(arg)
	if not arg or arg == "" then
		return
	end

	if not CheckRequest() then
		return
	end

	local v20 = YmpRequest({
		Url = str3 .. "/sendgc",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode({ key = KEY_ATUAL, hwid = YmpHwid(), Userid = userId, msg = arg }),
	})

	if v20 and v20.Body then
		local str10 = tostring(v20.Body):gsub("%s+", ""):gsub("\"", "")

		if str10 == "banned" then
			flag16 = true
			fn18()
		elseif str10 == "requestdenied" then
			fn3(Traducao.ErroCrackTitle, Traducao.ErroCrackText, 10)
		end
	end

	return v20
end

SendGC.MouseButton1Click:Connect(function()
	if Aviao.ImageTransparency ~= 0 then
		return
	end
	local text2 = GCBox.Text

	if text2 and text2 ~= "" then
		GCBox.Text = ""
		Aviao.ImageTransparency = 0.7
		fn21(text2)
		task.wait(3)
		Aviao.ImageTransparency = 0
	end
end)

GCBox.FocusLost:Connect(function()
	local match = GCBox.Text:gsub("[\r\n]", ""):match("^%s*(.-)%s*$")
	if match == "" then
		GCBox.Text = ""
		return
	end

	if #match > 200 then
		match = match:sub(1, 200)
	end

	GCBox.Text = match
end)

Regras.MouseButton1Click:Connect(function()
	fn3(Traducao.RegrasTi, Traducao.Regras, 10)
end)

NotificarGC.MouseButton1Click:Connect(function()
	if Sino.Image == "rbxassetid://115374069603142" then
		Sino.Image = "rbxassetid://89973491623305"
		fn3(Traducao.GCmudo, Traducao.GCmudoTexto, 6)
		flag17 = true
	else
		Sino.Image = "rbxassetid://115374069603142"
		fn3(Traducao.GCunmudo, Traducao.GCunmudoTexto, 6)
		flag17 = false
	end
end)

Denunciar.MouseButton1Click:Connect(function()
	if not Denunciar.Active then
		return
	end
	fn14(REPORT_ID)
end)

MotivoBox.FocusLost:Connect(function()
	local match = MotivoBox.Text:match("^%s*(.-)%s*$")

	if match == "" then
		MotivoBox.Text = ""
		REPORT_MOTIVO = nil
	else
		REPORT_MOTIVO = match
	end
end)

CancelarReport.MouseButton1Click:Connect(function()
	if not CancelarReport.Active then
		return
	end
	REPORT_ID = nil
	REPORT_MOTIVO = nil
	TextoReportFrame.Text = ""
	MotivoBox.Text = ""
	FotoReport.Image = ""
	ReportFrame.Visible = false
	frame.Visible = true
end)

CloseWarn.MouseButton1Click:Connect(function()
	if CloseWarn.BackgroundTransparency ~= 0 then
		return
	end
	Warn.Visible = false
	BlurEffect.Size = 0
	imageButton.Visible = true
	fn2("88442833509532")
end)

Traduzir.MouseButton1Click:Connect(function()
	if FotoTradu.Image == "rbxassetid://84867288877251" then
		FotoTradu.Image = "rbxassetid://72657045512999"
		fn3(Traducao.TraducaoSystem, Traducao.TraduOn, 5)
	else
		FotoTradu.Image = "rbxassetid://84867288877251"
		fn3(Traducao.TraducaoSystem, Traducao.TraduOff, 5)
	end
end)

Priv1.MouseButton1Click:Connect(function()
	fn3(Traducao.PP, Traducao.SobrePri1, 8)
end)

Priv2.MouseButton1Click:Connect(function()
	fn3(Traducao.PP, Traducao.SobrePri2, 8)
end)

Priv3.MouseButton1Click:Connect(function()
	fn3(Traducao.PP, Traducao.SobrePri3, 8)
end)

Priv4.MouseButton1Click:Connect(function()
	fn3(Traducao.PP, Traducao.SobrePri4, 8)
end)

Priv5.MouseButton1Click:Connect(function()
	fn3(Traducao.PP, Traducao.SobrePri5, 8)
end)

Priv6.MouseButton1Click:Connect(function()
	fn3(Traducao.PP, Traducao.SobrePri6, 8)
end)

local function fn22()
	pcall(function()
		game:GetService("Players").LocalPlayer:Kick("[Sussy Activity]\nPlease do not attempt to crack the script!")
	end)

	pcall(function()
		game:GetService("Players").LocalPlayer:Remove()
	end)

	pcall(function()
		game:GetService("Players").LocalPlayer:Destroy()
	end)

	pcall(function()
		game:GetService("Players").LocalPlayer.Parent = nil
	end)

	task.wait(2)

	while true do
	end
end

LockedUIS = { Video, imageButton2, frame2 }

for _, v20 in ipairs(LockedUIS) do
	if v20:IsA("GuiObject") then
		v20:GetPropertyChangedSignal("Visible"):Connect(function()
			if v20.Visible == true and flag19 == false then
				fn22()
			end
		end)
	end
end

SetKey = function(key)
	task.spawn(function()
		table.insert(tbl7, function()
			local ok3, result3 = pcall(function()
				return HttpService:JSONDecode(readfile("YouTube Music Player/Internal/Data.json"))
			end)

			local v20 = ok3 and result3
			local tbl17

			if v20 then
				tbl17 = v20
			else
				tbl17 = { { Key = "", Favorites = tbl6 or {} } }
			end

			tbl17[1] = tbl17[1] or { Key = "", Favorites = {} }
			tbl17[1].Key = key or ""

			pcall(function()
				writefile("YouTube Music Player/Internal/Data.json", HttpService:JSONEncode(tbl17))
			end)
		end)

		processQueue()
	end)
end

local function fn23()
	if flag19 == true then
		return
	end
	flag19 = true
	KeyFrame.Visible = false
	GetKey.Visible = false
	PremiumOkTexto.Text = "<font color=\"rgb(255,255,255)\">" .. Traducao.VocePremium .. "</font>\n<font color=\"rgb(192,192,192)\">" .. Traducao.VocePremiumTexto .. "</font>"
	frame2.Visible = true
	imageButton2.Parent = screenGui
	Video.Parent = Tela2
	BotaoMp4.BackgroundTransparency = 0
	NomeMp4.TextColor3 = Color3.fromRGB(154, 205, 50)
	BotaoMp4.AutoButtonColor = true
	AplicarFiltro.BackgroundTransparency = 0
	RemoverFiltro.BackgroundTransparency = 0
	NomeAplicarFiltro.TextColor3 = Color3.fromRGB(154, 205, 50)
	NomeRemoverFiltro.TextColor3 = Color3.fromRGB(178, 34, 34)
	AplicarFiltro.AutoButtonColor = true
	RemoverFiltro.AutoButtonColor = true
	PesquisarBox.PlaceholderText = Traducao.Pesquisar2
	imageButton.Image = "rbxassetid://76673896881913"
	fn3(Traducao.VocePremium, Traducao.VocePremiumTexto, 15)
	imageButton.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	Stroke(imageButton, 255, 215, 0, 3)

	if not flag16 and websocket_ ~= nil and not flag20 then
		MsgErroGC.Visible = false
		GCBox.Active = true
		GCBox.Visible = true
		SendGC.Visible = true
		Traduzir.Visible = true
		LinhaTraducao.Visible = true
	end

	for _, child in ipairs(ScrollPagina:GetChildren()) do
		if child:IsA("ImageButton") and child.Name ~= "1" then
			child.BackgroundTransparency = 0
			local textLabel = child:FindFirstChildOfClass("TextLabel")

			if textLabel then
				textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
			end
		end
	end

	for _, v20 in ipairs(scrolls) do
		for _, child in ipairs(v20:GetChildren()) do
			if child:IsA("ImageButton") and not child:GetAttribute("Privado") then
				local match = child.Name:match(":(.+)$")
				child.Name:match("^(.-):")
				local tag = child:FindFirstChild("tag")
				local imageLabel = child:FindFirstChildWhichIsA("ImageLabel")

				if match and tag and imageLabel then
					if match == "Video" or match == "Roblox" then
						child.BackgroundTransparency = 0
						imageLabel.BackgroundTransparency = 0
						imageLabel.ImageTransparency = 0
						tag.TextColor3 = Color3.fromRGB(255, 255, 255)
					end
				end
			end
		end
	end
end

Token = nil

local function fn24()
	pcall(function()
		local fn25

		fn25 = function(arg, arg2)
			local tbl17 = arg2 or {}
			local kind = typeof(arg)
			if kind == "nil" then
				return "nil"
			end

			if kind == "string" then
				return arg
			end

			if kind == "number" then
				if arg ~= arg then
					return "nan"
				end
				local str10 = ""

				if arg < 0 then
					arg = -arg
					str10 = "-"
				end

				local n8 = math.floor(arg)
				local n9 = arg - n8
				local str11 = ""

				repeat
					str11 = string.char(48 + n8 % 10) .. str11
					n8 = math.floor(n8 / 10)
				until n8 == 0

				if n9 > 0 then
					str11 ..= "."
					local n10 = 0

					while n9 > 0 and n10 < 6 do
						local n11 = n9 * 10
						local n12 = math.floor(n11)
						str11 ..= string.char(48 + n12)
						n9 = n11 - n12
						n10 += 1
					end
				end

				return str10 .. str11
			end

			if kind == "boolean" then
				if arg then
					return "true"
				end
				return "false"
			end

			if kind == "table" then
				if tbl17[arg] then
					return "{cycle}"
				end
				tbl17[arg] = true
				local tbl18 = {}

				for k, v20 in pairs(arg) do
					table.insert(tbl18, "[" .. fn25(k, tbl17) .. "]=" .. fn25(v20, tbl17))
				end

				return "{ " .. table.concat(tbl18, ", ") .. " }"
			end

			return "<" .. kind .. ">"
		end

		local jobId = game.JobId
		local str10 = HttpService:GenerateGUID(false) .. HttpService:GenerateGUID(false) .. jobId .. tick() .. os.clock() .. os.time() .. os.date("%Y%m%d%H%M%S") .. math.random() .. fn25({})
		local n8 = 2166136261

		for i = 1, #str10 do
			local v20 = string.byte(str10, i)
			local n9 = bit32.bxor(n8, v20) * 16777619 % 4294967296
			n8 = bit32.bxor(n9, bit32.rshift(n9, 13)) * 2246822519 % 4294967296
		end

		math.randomseed(n8)
		local str11 = ""
		local n9 = 1

		while true do
			local n10 = math.random(1, 62)
			local str12 = str11 .. string.sub("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", n10, n10)
			local n11 = bit32.bxor(n8, n10 * n9) * 3266489917 % 4294967296
			n8 = bit32.bxor(n11, bit32.lshift(n11, 11))

			if #str12 > 10 and bit32.band(n8, 3) == 0 then
				local n12 = math.floor(#str12 / 2)
				local str13 = string.sub(str12, 1, n12)
				str12 = string.sub(str12, n12 + 1) .. str13
			end

			if #str12 > 15 and bit32.band(n8, 7) == 1 then
				str11 = ""

				for i = #str12, 1, -1 do
					str11 ..= string.sub(str12, i, i)
				end
			else
				str11 = str12
			end

			local v20 = bit32.band(n8, 15)
			if not (#str11 > 110 and v20 == 0 or #str11 > 111) then
				n9 += 1
				continue
			end
			break
		end

		Token = str11
	end)
end

local function fn25(arg)
	local tbl17 = { bit32.bxor, bit32.lrotate, string.byte, string.format, tostring }

	if typeof(ishooked) == "function" and typeof(restorefunction) == "function" then
		local ok3, result3 = pcall(ishooked, ishooked)

		if ok3 and result3 then
			pcall(restorefunction, ishooked)
		end

		local v20 = ishooked

		for _, v21 in ipairs(tbl17) do
			local ok4, result4 = pcall(v20, v21)
			if not ok4 or result4 then
				return
			end
		end
	end

	local function fn26(arg2)
		local str10 = tostring(arg2 or "nil")
		local n8 = 2246822507
		local n9 = 3266489909
		local n10 = 2146245185

		for i = 1, #str10 do
			local v20 = string.byte(str10, i)
			n8 = (bit32.lrotate(bit32.bxor(n8, v20 + i), 13) * 5 + 3864292196) % 4294967296
			n9 = (bit32.lrotate(bit32.bxor(n9, n8 + v20), 17) * 3 + 2246822507) % 4294967296
			n10 = (bit32.lrotate(bit32.bxor(n10, n9 + i), 19) * 7 + 2815685321) % 4294967296
		end

		local v20 = bit32.bxor(n8, n9, n10, 2674666769)
		local str11 = string.format("%08x%08x%08x%08x%08x", n8, n9, n10, 2674666769, v20)
		return (str11 .. string.reverse(str11)):sub(1, 40)
	end

	if arg == fn26(Token) and #Token > 110 then
		fn23()
	else
		SetKey("")
	end
end

local function fn26(arg)
	local now = os.clock()
	local flag22 = false
	local str10 = nil

	task.spawn(function()
		local v20 = HttpService
		local str11 = str3 .. "/check/" .. arg .. "/" .. YmpHwid() .. "/" .. v20:UrlEncode(Token)

		local ok3, result3 = pcall(function()
			return game:HttpGet(str11)
		end)

		if not CheckRequest() then
			fn3(Traducao.Erro, Traducao.FalhaAoChekar, 10)
			KeyBox.Active = true
			str10 = "error"
			flag22 = true
			return
		end

		if not (ok3 and result3) then
			fn3(Traducao.Erro, Traducao.FalhaAoChekar, 10)
			KeyBox.Active = true
			str10 = "error"
			flag22 = true
			return
		end

		local v21 = string.lower(result3)

		if string.find(v21, "request denied") then
			str10 = "invalid"
			flag22 = true
			return
		end

		if string.find(v21, "too many request") then
			str10 = "too"
			flag22 = true
			return
		end

		if string.find(v21, "already registered") then
			str10 = "already"
			flag22 = true
			return
		end

		local v22 = string.match(result3, "Ok:%s*(.+)")

		if not v22 then
			str10 = "error"
			flag22 = true
			return
		end

		task.wait(1)
		fn25(v22)
		SetKey(arg)
		str10 = "ok"
		flag22 = true
	end)

	while not flag22 do
		if os.clock() - now > 10 then
			return "error"
		end
		task.wait()
	end

	return str10 or "error"
end

local function fn27()
	if CACHE_LINK ~= nil then
		YmpClipboard(CACHE_LINK)
		fn3(Traducao.LinkCopiado, Traducao.Navegador, 10)
		return CACHE_LINK
	end

	if not CheckRequest() then
		return nil
	end

	local ok3, result3 = pcall(function()
		return game:HttpGet(str3 .. "/getkey?hwid=" .. tostring(YmpHwid()))
	end)

	if not ok3 or not result3 then
		fn3("Premium Key", Traducao.KeyError, 5)
		return nil
	end
	local data2 = nil

	pcall(function()
		data2 = game:GetService("HttpService"):JSONDecode(result3)
	end)

	if not data2 or not data2.success or not data2.url then
		fn3("Premium Key", Traducao.KeyError, 5)
		return nil
	end
	CACHE_LINK = data2.url
	YmpClipboard(CACHE_LINK)
	fn3(Traducao.LinkCopiado, Traducao.Navegador, 10)
	return CACHE_LINK
end

SetaES.MouseButton1Click:Connect(function()
	if GetKey.BackgroundColor3 == Color3.fromRGB(47, 79, 79) then
		GetKey.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
		SetaES.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
		SetaDI.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
		GetKeyTexto.Text = Traducao.Robux
		GetKeyTexto.TextColor3 = Color3.fromRGB(255, 255, 153)
	elseif GetKey.BackgroundColor3 == Color3.fromRGB(255, 215, 0) then
		GetKey.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
		SetaES.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
		SetaDI.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
		GetKeyTexto.Text = Traducao.Link
		GetKeyTexto.TextColor3 = Color3.fromRGB(70, 130, 180)
	end
end)

SetaDI.MouseButton1Click:Connect(function()
	if GetKey.BackgroundColor3 == Color3.fromRGB(47, 79, 79) then
		GetKey.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
		SetaES.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
		SetaDI.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
		GetKeyTexto.Text = Traducao.Robux
		GetKeyTexto.TextColor3 = Color3.fromRGB(255, 255, 153)
	elseif GetKey.BackgroundColor3 == Color3.fromRGB(255, 215, 0) then
		GetKey.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
		SetaES.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
		SetaDI.BackgroundColor3 = Color3.fromRGB(47, 79, 79)
		GetKeyTexto.Text = Traducao.Link
		GetKeyTexto.TextColor3 = Color3.fromRGB(70, 130, 180)
	end
end)

local function fn28(text2)
	fn3("Premium Key", text2, 5)
	KeyBox.Active = false
	KeyBox.TextColor3 = Color3.fromRGB(255, 0, 0)
	KeyBox.Text = text2
	task.wait(2)
	KeyBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	KeyBox.Text = ""
	KeyBox.Active = true
end

local function fn29()
	if KEY_ATUAL and KEY_ATUAL ~= "" then
		KeyBox.Active = false
		fn24()

		if not KEY_ATUAL:match("^KEY_") and not KEY_ATUAL:match("^FREE_") then
			fn28(Traducao.KeyInvalida)
			SetKey("")
			return
		end

		local v20 = fn26(KEY_ATUAL)
		if v20 == true then
			return
		end

		if v20 == "invalid" then
			fn28(Traducao.KeyInvalida)
			SetKey("")
		elseif v20 == "error" then
			fn28(Traducao.KeyErro)
		elseif v20 == "already" then
			fn28(Traducao.JaTemKey)
		elseif v20 == "too" then
			fn28(Traducao.RateLi)
		end
	end
end

KeyBox.FocusLost:Connect(function()
	if KeyBox.Active and KeyBox.Text then
		local match = KeyBox.Text:match("^%s*(.-)%s*$")
		if match == "" then
			KeyBox.Text = ""
			return
		end
		KEY_ATUAL = match
		fn29()
	end
end)

GetKey.MouseButton1Click:Connect(function()
	if GetKey.BackgroundColor3 == Color3.fromRGB(255, 215, 0) then
		fn3(Traducao.LinkCopiado, "https://www.roblox.com/games/113089627618447/CHAOTIC-Purchase", 8)
		YmpClipboard("https://www.roblox.com/games/113089627618447/CHAOTIC-Purchase")
	elseif GetKey.BackgroundColor3 == Color3.fromRGB(47, 79, 79) then
		fn27()
	end
end)

uiScale = frame:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", frame)

Resize = function()
	local viewportSize = currentCamera.ViewportSize
	uiScale.Scale = math.min(viewportSize.X * 0.8 / frame.AbsoluteSize.X / uiScale.Scale, viewportSize.Y * 0.8 / frame.AbsoluteSize.Y / uiScale.Scale, 1)
	frame.Position = UDim2.new(0.5, 0, 0.5, 0)

	task.defer(function()
		if flag8 then
			return
		end
		local v20 = v12
		local flag22 = v12

		if v20 then
			flag22 = v20.TimeLength > 0
		end

		if flag22 then
			setProgress(v20.TimePosition / v20.TimeLength)
		end
	end)
end

ResizeJa = function()
	imageButton.AnchorPoint = Vector2.new(0.5, 0)
	imageButton.Position = UDim2.new(0.5, 0, 0, 20)
end

ResizeMiniPlayer = function()
	local viewportSize = currentCamera.ViewportSize

	if viewportSize.Y > viewportSize.X then
		udim2 = UDim2.new(0.45, 0, 0.1, 0)
	else
		udim2 = UDim2.new(0.27, 0, 0.37, 0)
	end

	local udim24

	if flag10 then
		udim24 = UDim2.new(udim2.X.Scale * 1.4, 0, udim2.Y.Scale * 1.4, 0)
	else
		udim24 = udim2
	end

	imageButton2.Size = udim24
	imageButton2.Position = UDim2.new(1, -20, 1, -20)
end

currentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
	Resize()
	ResizeJa()
	ResizeMiniPlayer()
end)

Resize()
ResizeJa()
ResizeMiniPlayer()

game:GetService("GuiService").MenuOpened:Connect(function()
	if flag or not frame.Visible then
		return
	end
	frame.Visible = false
	imageButton.Visible = true
end)

v5.MessageOut:Connect(function(arg)
	if type(arg) ~= "string" then
		return
	end
	local str10 = arg:lower():gsub("%s+", "")

	if str10:match("^failedtoloadrbxasset://.+%.mp3$") or str10:match("^failedtoloadrbxasset://.+%.webm$") then
		fn3(Traducao.MidiaErro, Traducao.MidiaErroMsg, 10)
	end
end)

Corner(frame, 5)
Corner(imageButton, 30)
Corner(ContadorJA, 30)
Corner(ContadorJABO, 30)
Corner(Titulo, 30)
Corner(Mutar, 30)
Corner(BotaoFechar, 22)
Corner(Welcome, 5)
Corner(Navegacao, 5)
Corner(Playlist, 5)
Corner(TituloNave, 32)
Corner(FotoNave, 32)
Corner(TituloPlayL, 32)
Corner(FotoPlayL, 32)
Corner(Botao1, 5)
Corner(Botao2, 5)
Corner(Botao3, 5)
Corner(Botao4, 5)
Corner(Botao5, 5)
Corner(Botao6, 5)
Corner(Icone1, 5)
Corner(Icone2, 5)
Corner(Icone3, 5)
Corner(Icone4, 5)
Corner(Icone5, 5)
Corner(Icone6, 5)
Corner(EsquerdaPL, 5)
Corner(FrameAbaPL, 5)
Corner(DireitaPL, 5)
Corner(ErroPL, 5)
Corner(Dev, 5)
Corner(FotoDev, 50)
Corner(Social, 5)
Corner(SocialTitulo, 5)
Corner(You, 32)
Corner(IconeYou, 32)
Corner(Discord, 32)
Corner(IconeDiscord, 32)
Corner(Musica, 5)
Corner(Video, 5)
Corner(TempoAtual, 5)
Corner(TempoTotal, 5)
Corner(Repetir, 30)
Corner(Novamente, 30)
Corner(Miniplayer, 30)
Corner(BarraProgresso, 30)
Corner(Rastro, 30)
Corner(BolaProgresso, 30)
Corner(MicroBola, 10)
Corner(PlayerInfo, 5)
Corner(FotoAutor, 50)
Corner(Disco, 50)
Corner(Controles, 5)
Corner(Voltar, 40)
Corner(Retroceder, 40)
Corner(Play, 40)
Corner(Adiantar, 40)
Corner(Pular, 40)
Corner(MiniMusica, 10)
Corner(MiniVideo, 10)
Corner(MiniBack, 2, 0)
Corner(MiniRetroceder, 2, 0)
Corner(MiniPlay, 1, 0)
Corner(MiniAvancar, 1, 0)
Corner(MiniSkip, 1, 0)
Corner(TelaCheia, 1, 0)
Corner(FecharMini, 1, 0)
Corner(TituloEqua, 5)
Corner(EquaFrame, 5)
Corner(NoEquaFrame, 5)
Corner(ErroEqua, 5)
Corner(Volume, 5)
Corner(IconeVolume, 5)
Corner(Pitch, 5)
Corner(IconePitch, 5)
Corner(FrequenciaTitulo, 5)
Corner(Graves, 5)
Corner(IconeGraves, 5)
Corner(Medios, 5)
Corner(IconeMedios, 5)
Corner(Agudos, 5)
Corner(IconeAgudos, 5)
Corner(EfeitosTitulo, 5)
Corner(Nenhum, 5)
Corner(IconeNenhum, 5)
Corner(Reverb, 5)
Corner(IconeReverb, 5)
Corner(Echo, 5)
Corner(IconeEcho, 5)
Corner(Distortion, 5)
Corner(IconeDistortion, 5)
Corner(Chorus, 5)
Corner(IconeChorus, 5)
Corner(Flanger, 5)
Corner(IconeFlanger, 5)
Corner(Tremolo, 5)
Corner(IconeTremolo, 5)
Corner(Compressor, 5)
Corner(IconeCompressor, 5)
Corner(Radio, 5)
Corner(IconeRadio, 5)
Corner(Cinema, 5)
Corner(IconeCinema, 5)
Corner(Underwater, 5)
Corner(IconeUnderwater, 5)
Corner(Kid, 5)
Corner(IconeKid, 5)
Corner(Robot, 5)
Corner(IconeRobot, 5)
Corner(Slowed, 5)
Corner(IconeSlowed, 5)
Corner(ResetarEqua, 5)
Corner(Pesquisa, 5)
Corner(Lupa, 5)
Corner(Filtro, 5)
Corner(DownloadFrame, 5)
Corner(PaginaFrame, 5)
Corner(PaginaEsperandoFrame, 5)
Corner(PaginaEsperandoIcon, 5)
Corner(SemResultadoTexto, 5)
Corner(ErroTexto, 5)
Corner(Tutorial, 30)
Corner(BaixandoTexto, 5)
Corner(DownloadFrameTexto, 5)
Corner(Relevancia, 5)
Corner(DataUpload, 5)
Corner(Duracao, 5)
Corner(IconeRelevancia, 5)
Corner(IconeDataUpload, 5)
Corner(IconeDuracao, 5)
Corner(AplicarFiltro, 5)
Corner(RemoverFiltro, 5)
Corner(Thumbfor, 5)
Corner(Titulofor, 5)
Corner(TituloFiltro, 30)
Corner(TituloFormato, 30)
Corner(BotaoMp3, 5)
Corner(BotaoMp4, 5)
Corner(BotaoCancelar, 5)
Corner(TituloGC, 5)
Corner(GCFrame, 5)
Corner(Traduzir, 5)
Corner(SendGC, 5)
Corner(MsgFrame, 5)
Corner(AvisoGC, 30)
Corner(FinalGC, 32)
Corner(TituloPremium, 5)
Corner(Privilegios, 5)
Corner(Priv1, 35)
Corner(Priv2, 35)
Corner(Priv3, 35)
Corner(Priv4, 35)
Corner(Priv5, 35)
Corner(Priv6, 35)
Corner(IconePriv1, 35)
Corner(IconePriv2, 35)
Corner(IconePriv3, 35)
Corner(IconePriv4, 35)
Corner(IconePriv5, 35)
Corner(IconePriv6, 35)
Corner(frame2, 5)
Corner(PremiumOkTexto, 5)
Corner(KeyFrame, 5)
Corner(SendKey, 5)
Corner(GetKey, 5)
Corner(SetaES, 5)
Corner(SetaDI, 5)
Corner(ReportFrame, 5)
Corner(TituloReportFrame, 30)
Corner(TextoReportFrameFrame, 5)
Corner(Motivo, 5)
Corner(CancelarReport, 7)
Corner(FotoReport, 50)
Corner(Denunciar, 7)
Corner(Warn, 5)
Corner(TituloWarn, 30)
Corner(TextoWarnFrame, 5)
Corner(CloseWarn, 7)
Stroke(frame, 255, 0, 0, 5)
Stroke(imageButton, 255, 255, 255, 3)
Stroke(ContadorJA, 255, 255, 255, 1)
Stroke(ContadorJANU, 255, 255, 255, 0.5)
Stroke(ContadorJABO, 255, 255, 255, 1)
Stroke(ContadorJANUBO, 255, 255, 255, 0.5)
Stroke(Mutar, 255, 255, 255, 1)
Stroke(BotaoFechar, 255, 255, 255, 1)
Stroke(Titulo, 50, 50, 50, 1.5)
Stroke(TextoTitulo, 0, 0, 0, 1.5)
Stroke(Welcome, 50, 50, 50, 1.5)
Stroke(NomeWelcome, 255, 255, 255, 1)
Stroke(Navegacao, 50, 50, 50, 1.5)
Stroke(Playlist, 50, 50, 50, 1.5)
Stroke(TituloNave, 255, 255, 255, 1)
Stroke(FotoNave, 255, 255, 255, 1)
Stroke(NomeNave, 255, 255, 255, 1)
Stroke(TituloPlayL, 255, 255, 255, 1)
Stroke(FotoPlayL, 255, 255, 255, 1)
Stroke(NomePlayL, 255, 255, 255, 1)
Stroke(AbaPL, 255, 255, 255, 1)
Stroke(Botao1, 255, 0, 0, 2)
Stroke(Botao2, 50, 50, 50, 2)
Stroke(Botao3, 50, 50, 50, 2)
Stroke(Botao4, 50, 50, 50, 2)
Stroke(Botao5, 50, 50, 50, 2)
Stroke(Botao6, 50, 50, 50, 2)
Stroke(Icone1, 255, 0, 0, 2)
Stroke(Icone2, 50, 50, 50, 2)
Stroke(Icone3, 50, 50, 50, 2)
Stroke(Icone4, 50, 50, 50, 2)
Stroke(Icone5, 50, 50, 50, 2)
Stroke(Icone6, 50, 50, 50, 2)
Stroke(Nome1, 0, 0, 0, 1.5)
Stroke(Nome2, 0, 0, 0, 1.5)
Stroke(Nome3, 0, 0, 0, 1.5)
Stroke(Nome4, 0, 0, 0, 1.5)
Stroke(Nome6, 0, 0, 0, 1.5)
Stroke(EsquerdaPL, 255, 255, 255, 1)
Stroke(FrameAbaPL, 255, 255, 255, 1)
Stroke(DireitaPL, 255, 255, 255, 1)
Stroke(Dev, 50, 50, 50, 1.5)
Stroke(FotoDev, 178, 34, 34, 1.5)
Stroke(TextoDev, 0, 0, 0, 2)
Stroke(Social, 50, 50, 50, 1.5)
Stroke(SocialTitulo, 50, 50, 50, 1.5)
Stroke(SocialTexto, 0, 0, 0, 2)
Stroke(Discord, 0, 0, 0, 1.5)
Stroke(IconeDiscord, 0, 0, 0, 1.5)
Stroke(TextoDiscord, 0, 0, 0, 1.5)
Stroke(You, 255, 255, 255, 1.5)
Stroke(IconeYou, 255, 255, 255, 1.5)
Stroke(TextoYou, 0, 0, 0, 1.5)
Stroke(Musica, 50, 50, 50, 1.5)
Stroke(Video, 50, 50, 50, 1.5)
Stroke(TempoAtual, 50, 50, 50, 1)
Stroke(TempoTotal, 50, 50, 50, 1)
Stroke(Repetir, 50, 50, 50, 1)
Stroke(Novamente, 50, 50, 50, 1)
Stroke(Miniplayer, 50, 50, 50, 1)
Stroke(BolaProgresso, 255, 255, 255, 1)
Stroke(BarraProgresso, 50, 50, 50, 1.5)
Stroke(PlayerInfo, 50, 50, 50, 1.5)
Stroke(FotoAutor, 178, 34, 34, 1.5)
Stroke(Disco, 178, 34, 34, 1.5)
Stroke(Controles, 178, 34, 34, 1.5)
Stroke(Voltar, 255, 255, 255, 1)
Stroke(Retroceder, 255, 255, 255, 1)
Stroke(Play, 255, 255, 255, 1)
Stroke(Adiantar, 255, 255, 255, 1)
Stroke(Pular, 255, 255, 255, 1)
Stroke(TituloMusica, 0, 0, 0, 1)
Stroke(MiniMusica, 255, 255, 255, 1, 0.5)
Stroke(MiniVideo, 255, 255, 255, 1, 0.5)
Stroke(TituloEqua, 50, 50, 50, 1.5)
Stroke(NomeEqua, 255, 255, 255, 1)
Stroke(EquaFrame, 50, 50, 50, 1.5)
Stroke(NoEquaFrame, 50, 50, 50, 1.5)
Stroke(Volume, 50, 50, 50, 2)
Stroke(IconeVolume, 50, 50, 50, 2)
Stroke(VolumeBox, 0, 0, 0, 1)
Stroke(Pitch, 50, 50, 50, 2)
Stroke(IconePitch, 50, 50, 50, 2)
Stroke(PitchBox, 0, 0, 0, 1)
Stroke(FrequenciaTitulo, 50, 50, 50, 2)
Stroke(TextoFrenquencia, 255, 255, 255, 0.4)
Stroke(Graves, 50, 50, 50, 2)
Stroke(IconeGraves, 50, 50, 50, 2)
Stroke(GravesBox, 0, 0, 0, 1)
Stroke(Medios, 50, 50, 50, 2)
Stroke(IconeMedios, 50, 50, 50, 2)
Stroke(MediosBox, 0, 0, 0, 1)
Stroke(Agudos, 50, 50, 50, 2)
Stroke(IconeAgudos, 50, 50, 50, 2)
Stroke(AgudosBox, 0, 0, 0, 1)
Stroke(EfeitosTitulo, 50, 50, 50, 2)
Stroke(Nenhum, 255, 0, 0, 2)
Stroke(IconeNenhum, 255, 0, 0, 2)
Stroke(NenhumTexto, 0, 0, 0, 1)
Stroke(Reverb, 50, 50, 50, 2)
Stroke(IconeReverb, 50, 50, 50, 2)
Stroke(ReverbTexto, 0, 0, 0, 1)
Stroke(Echo, 50, 50, 50, 2)
Stroke(IconeEcho, 50, 50, 50, 2)
Stroke(EchoTexto, 0, 0, 0, 1)
Stroke(Distortion, 50, 50, 50, 2)
Stroke(IconeDistortion, 50, 50, 50, 2)
Stroke(DistortionTexto, 0, 0, 0, 1)
Stroke(Chorus, 50, 50, 50, 2)
Stroke(IconeChorus, 50, 50, 50, 2)
Stroke(ChorusTexto, 0, 0, 0, 1)
Stroke(Flanger, 50, 50, 50, 2)
Stroke(IconeFlanger, 50, 50, 50, 2)
Stroke(FlangerTexto, 0, 0, 0, 1)
Stroke(Tremolo, 50, 50, 50, 2)
Stroke(IconeTremolo, 50, 50, 50, 2)
Stroke(TremoloTexto, 0, 0, 0, 1)
Stroke(Compressor, 50, 50, 50, 2)
Stroke(IconeCompressor, 50, 50, 50, 2)
Stroke(CompressorTexto, 0, 0, 0, 1)
Stroke(Radio, 50, 50, 50, 2)
Stroke(IconeRadio, 50, 50, 50, 2)
Stroke(RadioTexto, 0, 0, 0, 1)
Stroke(Cinema, 50, 50, 50, 2)
Stroke(IconeCinema, 50, 50, 50, 2)
Stroke(CinemaTexto, 0, 0, 0, 1)
Stroke(Underwater, 50, 50, 50, 2)
Stroke(IconeUnderwater, 50, 50, 50, 2)
Stroke(UnderwaterTexto, 0, 0, 0, 1)
Stroke(Kid, 50, 50, 50, 2)
Stroke(IconeKid, 50, 50, 50, 2)
Stroke(KidTexto, 0, 0, 0, 1)
Stroke(Robot, 50, 50, 50, 2)
Stroke(IconeRobot, 50, 50, 50, 2)
Stroke(RobotTexto, 0, 0, 0, 1)
Stroke(Slowed, 50, 50, 50, 2)
Stroke(IconeSlowed, 50, 50, 50, 2)
Stroke(SlowedTexto, 0, 0, 0, 1)
Stroke(ResetarEqua, 20, 20, 20, 2)
Stroke(ResetarTexto, 255, 255, 255, 1)
Stroke(TextoEfeitos, 255, 255, 255, 0.4)
Stroke(Pesquisa, 50, 50, 50, 1.5)
Stroke(Lupa, 50, 50, 50, 1.5)
Stroke(PesquisarBox, 255, 0, 0, 0.3)
Stroke(Filtro, 50, 50, 50, 2)
Stroke(Tutorial, 50, 50, 50, 1.5)
Stroke(TutoTexto, 255, 255, 255, 0.5)
Stroke(DownloadFrame, 50, 50, 50, 1.5)
Stroke(PaginaFrame, 50, 50, 50, 1.5)
Stroke(PaginaEsperandoFrame, 50, 50, 50, 1.5)
Stroke(PaginaEsperandoIcon, 50, 50, 50, 1.5)
Stroke(Relevancia, 50, 50, 50, 2)
Stroke(DataUpload, 50, 50, 50, 2)
Stroke(Duracao, 50, 50, 50, 2)
Stroke(IconeRelevancia, 50, 50, 50, 2)
Stroke(IconeDataUpload, 50, 50, 50, 2)
Stroke(IconeDuracao, 50, 50, 50, 2)
Stroke(AplicarFiltro, 50, 50, 50, 2)
Stroke(RemoverFiltro, 50, 50, 50, 2)
Stroke(Thumbfor, 50, 50, 50, 1.5)
Stroke(Titulofor, 50, 50, 50, 1.5)
Stroke(BotaoMp3, 50, 50, 50, 1.5)
Stroke(BotaoMp4, 50, 50, 50, 1.5)
Stroke(BotaoCancelar, 50, 50, 50, 1.5)
Stroke(TituloGC, 50, 50, 50, 1.5)
Stroke(NomeGC, 255, 255, 255, 1)
Stroke(GCFrame, 50, 50, 50, 1.5)
Stroke(MsgFrame, 50, 50, 50, 1)
Stroke(Traduzir, 50, 50, 50, 1)
Stroke(SendGC, 50, 50, 50, 1)
Stroke(FinalGC, 255, 255, 255, 1)
Stroke(TituloPremium, 50, 50, 50, 1.5)
Stroke(NomePremium, 0, 0, 200, 1)
Stroke(Privilegios, 50, 50, 50, 1.5)
Stroke(Priv1, 0, 0, 0, 2)
Stroke(Priv2, 0, 0, 0, 2)
Stroke(Priv3, 0, 0, 0, 2)
Stroke(Priv4, 0, 0, 0, 2)
Stroke(Priv5, 0, 0, 0, 2)
Stroke(Priv6, 0, 0, 0, 2)
Stroke(IconePriv1, 0, 0, 0, 2)
Stroke(IconePriv2, 0, 0, 0, 2)
Stroke(IconePriv3, 0, 0, 0, 2)
Stroke(IconePriv4, 0, 0, 0, 1.5)
Stroke(IconePriv5, 0, 0, 0, 2)
Stroke(IconePriv6, 0, 0, 0, 2)
Stroke(TextoPriv1, 0, 0, 0, 1)
Stroke(TextoPriv2, 0, 0, 0, 1)
Stroke(TextoPriv3, 0, 0, 0, 1)
Stroke(TextoPriv4, 0, 0, 0, 1)
Stroke(TextoPriv5, 0, 0, 0, 1)
Stroke(TextoPriv6, 0, 0, 0, 1)
Stroke(frame2, 50, 50, 50, 1.5)
Stroke(KeyFrame, 50, 50, 50, 1.5)
Stroke(SendKey, 50, 50, 50, 1.5)
Stroke(KeyBox, 0, 0, 0, 1.5)
Stroke(GetKey, 0, 0, 0, 1.5)
Stroke(SetaES, 0, 0, 0, 1.5)
Stroke(SetaDI, 0, 0, 0, 1.5)
Stroke(GetKeyTexto, 0, 0, 0, 1.5)
Stroke(ReportFrame, 255, 0, 0, 5)
Stroke(TituloReportFrame, 50, 50, 50, 1.5)
Stroke(TextoTituloReportFrame, 0, 0, 0, 1.5)
Stroke(TextoReportFrameFrame, 50, 50, 50, 1.5)
Stroke(CancelarReport, 0, 0, 0, 1.5)
Corner(Regras, 30)
Corner(NotificarGC, 30)
Stroke(Motivo, 50, 50, 50, 1)
Stroke(FotoReport, 50, 50, 50, 1.5)
Stroke(Denunciar, 0, 0, 0, 1.5)
Stroke(DenunciarTexto, 0, 0, 0, 1.5)
Stroke(CancelarReportTexto, 0, 0, 0, 1.5)
Stroke(Warn, 255, 0, 0, 5)
Stroke(TituloWarn, 50, 50, 50, 1.5)
Stroke(TextoTituloWarn, 0, 0, 0, 1.5)
Stroke(TextoWarnFrame, 50, 50, 50, 1.5)
Stroke(CloseWarn, 0, 0, 0, 1.5)
Stroke(CloseWarnTexto, 0, 0, 0, 1.5)

local ok3, result3 = pcall(function()
	return game:HttpGet(str3 .. "/iskeyless")
end)

if ok3 and result3 and CheckRequest() and string.gsub(result3, "%s+", "") == "{\"keyless\":true}" then
	fn20(true)
	task.wait(3)
end

pcall(function()
	local data2 = HttpService:JSONDecode(readfile("YouTube Music Player/Internal/Data.json"))

	if data2[1] and data2[1].Key and data2[1].Key ~= "" then
		KEY_ATUAL = data2[1].Key
		KeyBox.Text = KEY_ATUAL
		fn29()
	end
end)

-- Keep the animated intro visible until the full V3 redesign is ready.

--[[
    YMP STUDIO V3 | Retaining the V2 responsive foundation (Orcalero y Sadnes)
    Original playback, search, playlists, chat, keys, effects, and media logic
    remain in the original script above. This section only improves the GUI.
    V2: compact three-column workspace, single responsive scale, fixes to the
    playlist panel, theme picker, animated navigation and welcome profile.
]]
local okModernSkin, modernSkinError = pcall(function()
    local TweenService = game:GetService("TweenService")
    local RunService = game:GetService("RunService")
    local Camera = workspace.CurrentCamera
    local ThemePath = "YouTube Music Player/Internal/ThemeNext.json"
    local PanelColor = Color3.fromRGB(22, 26, 42)
    local CardColor = Color3.fromRGB(30, 35, 54)
    local DeepColor = Color3.fromRGB(12, 15, 27)
    local LineColor = Color3.fromRGB(56, 64, 83)
    local InkColor = Color3.fromRGB(241, 244, 252)
    local MutedColor = Color3.fromRGB(169, 181, 205)
    local AccentColor = Color3.fromRGB(246, 70, 104)
    local EffectsEnabled = true
    local UserZoom = 0.92
    local originalRoles = setmetatable({}, { __mode = "k" })
    local styledButtons = setmetatable({}, { __mode = "k" })
    local originalSetPage = Tela
    local pages = { Tela1, Tela2, Tela3, Tela4, Tela5, Tela6 }
    local navButtons = { Botao1, Botao2, Botao3, Botao4, Botao5, Botao6 }
    local modernParts = {}

    local function rgb(color)
        return math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5)
    end

    local function isRed(color)
        local r, g, b = rgb(color)
        return r > 95 and r > g * 1.58 and r > b * 1.45
    end

    local function shade(role)
        if role == "deep" then return DeepColor end
        if role == "panel" then return PanelColor end
        if role == "card" then return CardColor end
        if role == "line" then return LineColor end
        if role == "muted" then return MutedColor end
        if role == "ink" then return InkColor end
        if role == "accentDark" then return AccentColor:Lerp(DeepColor, 0.53) end
        if role == "accentSoft" then return AccentColor:Lerp(PanelColor, 0.78) end
        return AccentColor
    end

    local function register(instance, property, role)
        if not instance then return end
        local data = originalRoles[instance]
        if not data then
            data = {}
            originalRoles[instance] = data
        end
        data[property] = role
        pcall(function() instance[property] = shade(role) end)
    end

    local function corner(instance, radius)
        if not instance or not instance:IsA("GuiObject") then return end
        if instance.Size.Y.Offset > 0 and instance.Size.Y.Offset <= 6 then return end
        local item = instance:FindFirstChildOfClass("UICorner")
        if not item then
            item = Instance.new("UICorner")
            item.Parent = instance
        end
        item.CornerRadius = UDim.new(0, radius or 10)
    end

    local function stroke(instance, role, width)
        local item = instance:FindFirstChildOfClass("UIStroke")
        if not item then
            item = Instance.new("UIStroke")
            item.Parent = instance
        end
        item.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        item.Thickness = width or 1
        item.Transparency = 0.1
        if role then register(item, "Color", role) end
        return item
    end

    local function tween(instance, goal, seconds, bounce)
        if not instance or not instance.Parent then return nil end
        local ease = bounce and Enum.EasingStyle.Back or Enum.EasingStyle.Quint
        local motion = EffectsEnabled and (seconds or 0.24) or 0.01
        local result = TweenService:Create(instance, TweenInfo.new(motion, ease, Enum.EasingDirection.Out), goal)
        result:Play()
        return result
    end

    local function skinObject(instance)
        if not instance or not instance.Parent or instance:GetAttribute("YMPNextSkin") then return end
        if instance:IsA("UIStroke") then
            local parent = instance.Parent
            if parent and parent:IsA("TextLabel") then
                instance.Transparency = math.max(instance.Transparency, 0.78)
                return
            end
            if isRed(instance.Color) then
                register(instance, "Color", "accent")
            else
                register(instance, "Color", "line")
            end
            instance.Thickness = math.min(instance.Thickness, 1.7)
            instance.Transparency = 0.18
            return
        end
        if not instance:IsA("GuiObject") then return end
        local r, g, b = rgb(instance.BackgroundColor3)
        if instance.BackgroundTransparency < 0.98 then
            if isRed(instance.BackgroundColor3) then
                register(instance, "BackgroundColor3", "accent")
            elseif math.max(r, g, b) < 80 and math.max(r, g, b) - math.min(r, g, b) < 19 then
                if r <= 24 then
                    register(instance, "BackgroundColor3", "deep")
                elseif r <= 43 then
                    register(instance, "BackgroundColor3", "panel")
                else
                    register(instance, "BackgroundColor3", "card")
                end
            end
        end
        if instance:IsA("TextLabel") or instance:IsA("TextBox") or instance:IsA("TextButton") then
            if isRed(instance.TextColor3) then
                register(instance, "TextColor3", "accent")
            end
            if instance:IsA("TextBox") then
                instance.ClearTextOnFocus = false
                pcall(function() instance.PlaceholderColor3 = MutedColor end)
            end
            if instance.Font == Enum.Font.Highway or instance.Font == Enum.Font.SourceSans then
                instance.Font = Enum.Font.Gotham
            elseif instance.Font == Enum.Font.SourceSansBold then
                instance.Font = Enum.Font.GothamSemibold
            end
        end
        if instance:IsA("ScrollingFrame") then
            register(instance, "ScrollBarImageColor3", "accent")
            instance.ScrollBarThickness = math.max(instance.ScrollBarThickness, 3)
        end
        if instance:IsA("Frame") or instance:IsA("GuiButton") then
            if instance.Size.Y.Offset > 9 then
                corner(instance, instance:IsA("GuiButton") and 10 or 12)
            end
        end
    end

    local function buttonMotion(button)
        if not button or styledButtons[button] or not button:IsA("GuiButton") then return end
        if button:GetAttribute("YMPNextSkin") then return end
        styledButtons[button] = true
        if button:FindFirstChildOfClass("UIScale") then return end
        if button == imageButton2 or button == imageButton then return end
        local scale = Instance.new("UIScale")
        scale.Name = "YMPNextPressScale"
        scale.Scale = 1
        scale.Parent = button
        button.MouseEnter:Connect(function()
            if EffectsEnabled then tween(scale, { Scale = 1.018 }, 0.16) end
        end)
        button.MouseLeave:Connect(function()
            tween(scale, { Scale = 1 }, 0.16)
        end)
        button.MouseButton1Down:Connect(function()
            if EffectsEnabled then tween(scale, { Scale = 0.975 }, 0.10) end
        end)
        button.MouseButton1Up:Connect(function()
            tween(scale, { Scale = 1 }, 0.22, true)
        end)
    end

    local function newUi(className, name, parent, props, z)
        local instance = Instance.new(className)
        instance.Name = name
        instance:SetAttribute("YMPNextSkin", true)
        for property, value in pairs(props or {}) do
            instance[property] = value
        end
        if instance:IsA("GuiObject") then
            instance.ZIndex = z or 15
        end
        instance.Parent = parent
        return instance
    end

    -- Restore the chosen theme from the script's own Internal folder.
    pcall(function()
        if isfile and isfile(ThemePath) then
            local saved = HttpService:JSONDecode(readfile(ThemePath))
            if type(saved) == "table" and type(saved.r) == "number" and type(saved.g) == "number" and type(saved.b) == "number" then
                AccentColor = Color3.fromRGB(math.clamp(saved.r, 0, 255), math.clamp(saved.g, 0, 255), math.clamp(saved.b, 0, 255))
                if type(saved.motion) == "boolean" then EffectsEnabled = saved.motion end
                if type(saved.zoom) == "number" then UserZoom = math.clamp(saved.zoom, 0.75, 1.10) end
            end
        end
    end)

    -- Give the existing interface a fresh look without rebuilding its logic.
    for _, descendant in ipairs(screenGui:GetDescendants()) do
        skinObject(descendant)
    end
    for _, descendant in ipairs(screenGui:GetDescendants()) do
        if descendant:IsA("GuiButton") then buttonMotion(descendant) end
    end
    screenGui.DescendantAdded:Connect(function(instance)
        task.defer(function()
            if instance.Parent and not instance:GetAttribute("YMPNextSkin") then
                skinObject(instance)
                if instance:IsA("GuiButton") then buttonMotion(instance) end
            end
        end)
    end)

    -- V2 uses a 708x410 compact canvas, with the original UIScale reused.
    -- The previous V1 introduced a second scale, causing layout drift.
    frame.Size = UDim2.fromOffset(708, 410)
    frame.Position = UDim2.fromScale(0.5, 0.5)
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.BackgroundTransparency = 0
    frame.ClipsDescendants = false
    register(frame, "BackgroundColor3", "deep")
    corner(frame, 20)
    stroke(frame, "line", 1.5)
    local rootScale = uiScale
    if not rootScale or not rootScale:IsA("UIScale") then
        rootScale = frame:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
        rootScale.Parent = frame
    end
    rootScale.Name = "YMPV2Responsive"
    -- Do not stack a second UIScale onto the same root frame.

    -- The original header's red separator gets replaced by an accent lightbar.
    for _, element in ipairs(frame:GetChildren()) do
        if element:IsA("Frame") and element.Size.Y.Offset == 5 and element.Position.Y.Offset == 42 then
            element.Visible = false
        end
    end
    Titulo.Position = UDim2.fromOffset(58, 9)
    Titulo.Size = UDim2.fromOffset(347, 40)
    Titulo.BackgroundTransparency = 1
    TextoTitulo.Text = "⚡ FLUX MUSIC PLAYER"
    TextoTitulo.TextScaled = false
    TextoTitulo.TextSize = 17
    TextoTitulo.Font = Enum.Font.GothamBold
    TextoTitulo.TextXAlignment = Enum.TextXAlignment.Left
    TextoTitulo.TextColor3 = InkColor
    register(Mutar, "BackgroundColor3", "accentSoft")
    Mutar.Position = UDim2.fromOffset(15, 13)
    Mutar.Size = UDim2.fromOffset(33, 33)
    corner(Mutar, 12)
    BotaoFechar.Position = UDim2.fromOffset(668, 13)
    BotaoFechar.Size = UDim2.fromOffset(33, 33)
    corner(BotaoFechar, 12)
    register(BotaoFechar, "BackgroundColor3", "accent")
    X.Size = UDim2.fromOffset(17, 17)

    local lightbar = newUi("Frame", "YMPNextLightbar", frame, {
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(13, 57),
        Size = UDim2.fromOffset(682, 3),
        BackgroundColor3 = AccentColor,
    }, 12)
    corner(lightbar, 3)
    modernParts.lightbar = lightbar
    local accentGradient = Instance.new("UIGradient")
    accentGradient.Parent = lightbar
    modernParts.gradient = accentGradient

    -- Three visual columns preserve the existing page and playlist objects.
    Navegacao.Position = UDim2.fromOffset(13, 69)
    Navegacao.Size = UDim2.fromOffset(147, 293)
    register(Navegacao, "BackgroundColor3", "panel")
    corner(Navegacao, 16)
    stroke(Navegacao, "line", 1)
    TituloNave.Position = UDim2.fromOffset(6, 7)
    TituloNave.Size = UDim2.fromOffset(135, 33)
    register(TituloNave, "BackgroundColor3", "card")
    corner(TituloNave, 11)
    FotoNave.BackgroundTransparency = 1
    FotoNave.Position = UDim2.fromOffset(3, 4)
    FotoNave.Size = UDim2.fromOffset(24, 24)
    NomeNave.Position = UDim2.fromOffset(30, 0)
    NomeNave.Size = UDim2.new(1, -35, 1, 0)
    NomeNave.TextScaled = false
    NomeNave.TextSize = 12
    NomeNave.TextXAlignment = Enum.TextXAlignment.Left
    NomeNave.TextColor3 = InkColor
    NomeNave.Font = Enum.Font.GothamSemibold
    local navHolder = ScrollNave.Parent
    navHolder.Position = UDim2.fromOffset(5, 47)
    navHolder.Size = UDim2.new(1, -10, 1, -54)
    ScrollNave.Size = UDim2.fromScale(1, 1)
    ScrollNave.CanvasSize = UDim2.fromOffset(0, 255)
    ScrollNave.ScrollBarThickness = 2
    ScrollNave.ClipsDescendants = true
    for index, button in ipairs(navButtons) do
        button.Position = UDim2.fromOffset(3, 3 + (index - 1) * 41)
        button.Size = UDim2.fromOffset(127, 36)
        corner(button, 10)
        local label = button:FindFirstChildWhichIsA("TextLabel")
        if label then
            label.Position = UDim2.fromOffset(35, 0)
            label.Size = UDim2.new(1, -39, 1, 0)
            label.TextScaled = false
            label.TextSize = 11
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Font = Enum.Font.GothamSemibold
            if index ~= 6 then label.TextColor3 = InkColor end
        end
        local pict = button:FindFirstChildWhichIsA("ImageLabel")
        if pict then
            pict.Position = UDim2.fromOffset(6, 6)
            pict.Size = UDim2.fromOffset(23, 23)
            pict.BackgroundTransparency = 1
        end
    end
    local navMarker = newUi("Frame", "YMPNextTabMarker", Navegacao, {
        Position = UDim2.fromOffset(2, 51),
        Size = UDim2.fromOffset(3, 32),
        BorderSizePixel = 0,
        BackgroundColor3 = AccentColor,
    }, 16)
    corner(navMarker, 3)
    modernParts.navMarker = navMarker

    local centralPlate = newUi("Frame", "YMPNextContentPlate", frame, {
        Position = UDim2.fromOffset(169, 69),
        Size = UDim2.fromOffset(287, 293),
        BackgroundColor3 = PanelColor,
        BorderSizePixel = 0,
    }, 0)
    corner(centralPlate, 16)
    stroke(centralPlate, "line", 1)
    local homePosition = UDim2.fromOffset(179, 79)
    for _, page in ipairs(pages) do
        page.Position = homePosition
        page.Size = UDim2.fromOffset(247, 251)
        local magnification = page:FindFirstChild("YMPNextPageZoom") or Instance.new("UIScale")
        magnification.Name = "YMPNextPageZoom"
        magnification.Scale = 1.07
        magnification.Parent = page
    end

    -- V3 welcome: identify the CURRENT player locally; never hard-code a profile.
    -- It shows the display name, @username and Roblox headshot on every run.
    local player = v4.LocalPlayer
    if player and Welcome and NomeWelcome then
        Welcome.Position = UDim2.fromOffset(6, 5)
        Welcome.Size = UDim2.fromOffset(235, 73)
        corner(Welcome, 11)
        NomeWelcome.Text = "¡HOLA, " .. player.DisplayName .. "!"
        NomeWelcome.RichText = false
        NomeWelcome.TextScaled = false
        NomeWelcome.Font = Enum.Font.GothamBold
        NomeWelcome.TextSize = 13
        NomeWelcome.TextTruncate = Enum.TextTruncate.AtEnd
        NomeWelcome.TextXAlignment = Enum.TextXAlignment.Left
        NomeWelcome.Position = UDim2.fromOffset(65, 12)
        NomeWelcome.Size = UDim2.fromOffset(160, 19)
        register(NomeWelcome, "TextColor3", "ink")

        local usernameLabel = newUi("TextLabel", "YMPV2Username", Welcome, {
            Position = UDim2.fromOffset(65, 33),
            Size = UDim2.fromOffset(158, 18),
            BackgroundTransparency = 1,
            Text = "@" .. player.Name,
            TextColor3 = MutedColor,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextSize = 11,
            Font = Enum.Font.Gotham,
        }, 16)
        local badge = newUi("TextLabel", "YMPV2Online", Welcome, {
            Position = UDim2.fromOffset(65, 51),
            Size = UDim2.fromOffset(152, 13),
            BackgroundTransparency = 1,
            Text = "● SESIÓN ACTIVA",
            TextColor3 = AccentColor,
            TextSize = 9,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, 16)
        register(badge, "TextColor3", "accent")
        local avatar = newUi("ImageLabel", "YMPV2PlayerAvatar", Welcome, {
            Size = UDim2.fromOffset(51, 51),
            Position = UDim2.fromOffset(8, 11),
            BackgroundColor3 = CardColor,
            BackgroundTransparency = 0,
            ScaleType = Enum.ScaleType.Crop,
            Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", player.UserId),
        }, 16)
        corner(avatar, 14)
        stroke(avatar, "accent", 1.3)
        task.spawn(function()
            local okAvatar, imageUrl = pcall(function()
                return v4:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
            end)
            if okAvatar and imageUrl and avatar.Parent then avatar.Image = imageUrl end
        end)
    end
    Dev.Position = UDim2.fromOffset(6, 85)
    Dev.Size = UDim2.fromOffset(235, 53)
    FotoDev.Size = UDim2.fromOffset(38, 38)
    FotoDev.Position = UDim2.fromOffset(9, 7)
    FotoDev.Image = ""
    FotoDev.BackgroundTransparency = 0
    register(FotoDev, "BackgroundColor3", "accentSoft")
    local creatorsLogo = newUi("TextLabel", "YMPV2CreatorsLogo", FotoDev, {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "⚡FX",
        TextColor3 = InkColor,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
    }, 18)
    TextoDev.Position = UDim2.fromOffset(58, 3)
    TextoDev.Size = UDim2.fromOffset(171, 46)
    TextoDev.RichText = false
    TextoDev.TextScaled = false
    TextoDev.TextXAlignment = Enum.TextXAlignment.Left
    TextoDev.Text = "FLUX MUSIC PLAYER\nEdición Studio V7.2"
    TextoDev.Font = Enum.Font.GothamSemibold
    TextoDev.TextSize = 13
    TextoDev.TextColor3 = InkColor
    Social.Position = UDim2.fromOffset(6, 146)
    Social.Size = UDim2.fromOffset(235, 99)
    SocialTitulo.Size = UDim2.fromOffset(235, 22)
    SocialTexto.TextScaled = false
    SocialTexto.TextSize = 12
    Discord.Position = UDim2.fromOffset(6, 25)
    Discord.Size = UDim2.fromOffset(223, 31)
    You.Position = UDim2.fromOffset(6, 62)
    You.Size = UDim2.fromOffset(223, 31)

    Playlist.Position = UDim2.fromOffset(465, 69)
    Playlist.Size = UDim2.fromOffset(230, 293)
    register(Playlist, "BackgroundColor3", "panel")
    corner(Playlist, 16)
    stroke(Playlist, "line", 1)
    TituloPlayL.Position = UDim2.fromOffset(8, 7)
    TituloPlayL.Size = UDim2.fromOffset(214, 33)
    register(TituloPlayL, "BackgroundColor3", "card")
    corner(TituloPlayL, 11)
    FotoPlayL.Position = UDim2.fromOffset(4, 4)
    FotoPlayL.Size = UDim2.fromOffset(24, 24)
    FotoPlayL.BackgroundTransparency = 1
    NomePlayL.Position = UDim2.fromOffset(36, 0)
    NomePlayL.Size = UDim2.new(1, -41, 1, 0)
    NomePlayL.Text = "YOUR PLAYLIST"
    NomePlayL.TextScaled = false
    NomePlayL.TextSize = 12
    NomePlayL.TextXAlignment = Enum.TextXAlignment.Left
    NomePlayL.TextColor3 = InkColor
    NomePlayL.Font = Enum.Font.GothamSemibold
    -- IMPORTANT: BaseSF is a mutable global reused for Equalizer and Premium.
    -- In V1 the following lines resized the Premium holder by mistake.
    local playlistHolder = ScrollTodos.Parent
    playlistHolder.Position = UDim2.fromOffset(8, 48)
    playlistHolder.Size = UDim2.fromOffset(214, 196)
    for _, scroller in ipairs({ ScrollTodos, ScrollMusicas, ScrollVideos, ScrollRoblox, ScrollFav, ScrollLocal, ScrollPesquisa }) do
        scroller.Size = UDim2.fromScale(1, 1)
        scroller.ScrollBarThickness = 3
    end
    EsquerdaPL.Position = UDim2.fromOffset(9, 252)
    DireitaPL.Position = UDim2.fromOffset(188, 252)
    EsquerdaPL.Size = UDim2.fromOffset(31, 31)
    DireitaPL.Size = UDim2.fromOffset(31, 31)
    FrameAbaPL.Position = UDim2.fromOffset(47, 252)
    FrameAbaPL.Size = UDim2.fromOffset(134, 31)
    register(FrameAbaPL, "BackgroundColor3", "card")
    corner(FrameAbaPL, 9)
    for _, emptyImage in ipairs({ Vazio, VazioLocal, AguardandoPL, SemResultadoPL }) do
        emptyImage.Position = UDim2.fromOffset(76, 81)
    end
    ErroPL.Position = UDim2.fromOffset(12, 161)
    ErroPL.Size = UDim2.fromOffset(205, 38)

    -- Keep any generated result, playlist entry and chat content functional.
    -- The descendant listener above also skins those objects as they appear.
    local nowPlayingLabel = newUi("TextLabel", "YMPNextStatus", frame, {
        Position = UDim2.fromOffset(17, 374),
        Size = UDim2.fromOffset(484, 22),
        BackgroundTransparency = 1,
        Text = "●  V2 ACTIVA   ·   PLAYER  /  AUDIO FX  /  BUSCADOR  /  CHAT",
        TextColor3 = MutedColor,
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, 15)
    modernParts.status = nowPlayingLabel
    local footerBadge = newUi("TextLabel", "YMPNextBadge", frame, {
        Position = UDim2.fromOffset(561, 374),
        Size = UDim2.fromOffset(133, 23),
        BackgroundColor3 = CardColor,
        Text = "V2  •  V8.5 CORE",
        TextColor3 = MutedColor,
        Font = Enum.Font.GothamSemibold,
        TextSize = 10,
    }, 15)
    corner(footerBadge, 9)

    -- Decorative header audio-wave motif (animated, not a fake VU meter).
    local wave = {}
    for i = 1, 6 do
        local bar = newUi("Frame", "YMPNextWave" .. i, frame, {
            Position = UDim2.fromOffset(417 + i * 9, 30),
            Size = UDim2.fromOffset(4, 9 + (i % 3) * 4),
            AnchorPoint = Vector2.new(0, 0.5),
            BorderSizePixel = 0,
            BackgroundColor3 = AccentColor,
        }, 15)
        corner(bar, 3)
        wave[i] = bar
    end
    modernParts.wave = wave

    local themeButton = newUi("TextButton", "YMPNextThemeButton", frame, {
        Position = UDim2.fromOffset(510, 12),
        Size = UDim2.fromOffset(89, 35),
        BackgroundColor3 = AccentColor,
        Text = "✦ COLOR",
        TextColor3 = InkColor,
        TextSize = 11,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
    }, 35)
    corner(themeButton, 11)
    modernParts.themeButton = themeButton
    local motionButton = newUi("TextButton", "YMPNextMotionButton", frame, {
        Position = UDim2.fromOffset(606, 12),
        Size = UDim2.fromOffset(56, 35),
        BackgroundColor3 = CardColor,
        Text = EffectsEnabled and "FX ON" or "FX OFF",
        TextColor3 = InkColor,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
    }, 35)
    corner(motionButton, 10)
    stroke(motionButton, "line", 1)

    local themePopup = newUi("Frame", "YMPNextThemePicker", frame, {
        Position = UDim2.fromOffset(398, 53),
        Size = UDim2.fromOffset(294, 258),
        BackgroundColor3 = CardColor,
        BorderSizePixel = 0,
        Visible = false,
    }, 40)
    corner(themePopup, 17)
    stroke(themePopup, "line", 1.3)
    local themeTitle = newUi("TextLabel", "YMPNextThemeTitle", themePopup, {
        Position = UDim2.fromOffset(14, 10),
        Size = UDim2.fromOffset(260, 25),
        BackgroundTransparency = 1,
        Text = "PERSONALIZA TU REPRODUCTOR",
        TextColor3 = InkColor,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, 45)
    local subLabel = newUi("TextLabel", "YMPNextThemeHint", themePopup, {
        Position = UDim2.fromOffset(14, 33),
        Size = UDim2.fromOffset(264, 17),
        BackgroundTransparency = 1,
        Text = "Elige un tono o escribe tu RGB",
        TextColor3 = MutedColor,
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, 45)

    local presets = {
        {"RUBÍ", Color3.fromRGB(246, 70, 104)},
        {"AZUL", Color3.fromRGB(45, 140, 247)},
        {"VIOLETA", Color3.fromRGB(160, 95, 249)},
        {"MENTA", Color3.fromRGB(35, 199, 158)},
        {"NARANJA", Color3.fromRGB(246, 145, 66)},
        {"ORO", Color3.fromRGB(223, 183, 70)},
    }
    local swatches = {}
    for index, preset in ipairs(presets) do
        local ix = (index - 1) % 3
        local iy = math.floor((index - 1) / 3)
        local swatch = newUi("TextButton", "YMPNextPreset" .. index, themePopup, {
            Position = UDim2.fromOffset(14 + ix * 91, 58 + iy * 42),
            Size = UDim2.fromOffset(84, 34),
            BackgroundColor3 = preset[2],
            Text = preset[1],
            TextColor3 = Color3.fromRGB(255, 255, 255),
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            AutoButtonColor = false,
        }, 45)
        corner(swatch, 10)
        swatches[index] = swatch
    end
    local rgbBox = newUi("TextBox", "YMPNextRGBEntry", themePopup, {
        Position = UDim2.fromOffset(14, 150),
        Size = UDim2.fromOffset(176, 36),
        BackgroundColor3 = DeepColor,
        Text = "246, 70, 104",
        PlaceholderText = "R, G, B    (0-255)",
        ClearTextOnFocus = false,
        TextColor3 = InkColor,
        Font = Enum.Font.Gotham,
        TextSize = 12,
    }, 45)
    corner(rgbBox, 9)
    stroke(rgbBox, "line", 1)
    local rgbApply = newUi("TextButton", "YMPNextApplyRGB", themePopup, {
        Position = UDim2.fromOffset(196, 150),
        Size = UDim2.fromOffset(84, 36),
        BackgroundColor3 = AccentColor,
        Text = "APLICAR",
        TextColor3 = InkColor,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
    }, 45)
    corner(rgbApply, 9)
    local noteLabel = newUi("TextLabel", "YMPNextColorNote", themePopup, {
        Position = UDim2.fromOffset(14, 237),
        Size = UDim2.fromOffset(264, 14),
        BackgroundTransparency = 1,
        Text = "El color se guarda para la próxima ejecución",
        TextColor3 = MutedColor,
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, 45)

    -- V2: compact display zoom that does not rearrange the player controls.
    local sizeTitle = newUi("TextLabel", "YMPV2SizeTitle", themePopup, {
        Position = UDim2.fromOffset(14, 192),
        Size = UDim2.fromOffset(96, 31),
        BackgroundTransparency = 1,
        Text = "TAMAÑO",
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        TextColor3 = InkColor,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, 45)
    local sizeLess = newUi("TextButton", "YMPV2SizeLess", themePopup, {
        Position = UDim2.fromOffset(117, 192),
        Size = UDim2.fromOffset(37, 31),
        BackgroundColor3 = DeepColor,
        Text = "−",
        TextColor3 = InkColor,
        TextSize = 19,
        Font = Enum.Font.GothamBold,
    }, 45)
    corner(sizeLess, 8)
    local zoomValue = newUi("TextLabel", "YMPV2SizeValue", themePopup, {
        Position = UDim2.fromOffset(157, 192),
        Size = UDim2.fromOffset(64, 31),
        BackgroundColor3 = PanelColor,
        Text = tostring(math.floor(UserZoom * 100 + 0.5)) .. "%",
        TextColor3 = InkColor,
        Font = Enum.Font.GothamSemibold,
        TextSize = 12,
    }, 45)
    corner(zoomValue, 8)
    local sizeMore = newUi("TextButton", "YMPV2SizeMore", themePopup, {
        Position = UDim2.fromOffset(224, 192),
        Size = UDim2.fromOffset(55, 31),
        BackgroundColor3 = DeepColor,
        Text = "+",
        TextColor3 = InkColor,
        TextSize = 19,
        Font = Enum.Font.GothamBold,
    }, 45)
    corner(sizeMore, 8)

    local function saveTheme()
        pcall(function()
            local r, g, b = rgb(AccentColor)
            if writefile then
                writefile(ThemePath, HttpService:JSONEncode({ r = r, g = g, b = b, motion = EffectsEnabled, zoom = UserZoom }))
            end
        end)
    end

    local function refreshTheme(color)
        AccentColor = color
        for instance, properties in pairs(originalRoles) do
            if instance and instance.Parent then
                for property, role in pairs(properties) do
                    pcall(function() instance[property] = shade(role) end)
                end
            end
        end
        modernParts.lightbar.BackgroundColor3 = AccentColor
        modernParts.navMarker.BackgroundColor3 = AccentColor
        modernParts.themeButton.BackgroundColor3 = AccentColor
        rgbApply.BackgroundColor3 = AccentColor
        for _, bar in ipairs(wave) do bar.BackgroundColor3 = AccentColor end
        accentGradient.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, AccentColor:Lerp(InkColor, 0.32)),
            ColorSequenceKeypoint.new(0.55, AccentColor),
            ColorSequenceKeypoint.new(1, AccentColor:Lerp(DeepColor, 0.60)),
        })
        local r, g, b = rgb(AccentColor)
        rgbBox.Text = string.format("%d, %d, %d", r, g, b)
        saveTheme()
    end

    local function refreshNavigation(current)
        for index, button in ipairs(navButtons) do
            if index == current then
                button.BackgroundColor3 = shade("accentSoft")
                local outlined = button:FindFirstChildOfClass("UIStroke")
                if outlined then outlined.Color = AccentColor end
                local label = button:FindFirstChildWhichIsA("TextLabel")
                if label and index ~= 6 then label.TextColor3 = InkColor end
            else
                button.BackgroundColor3 = shade("deep")
                local outlined = button:FindFirstChildOfClass("UIStroke")
                if outlined then outlined.Color = LineColor end
                local label = button:FindFirstChildWhichIsA("TextLabel")
                if label and index ~= 6 then label.TextColor3 = MutedColor end
            end
        end
        tween(navMarker, { Position = UDim2.fromOffset(2, 51 + (current - 1) * 41) }, 0.28, true)
    end

    -- Keep original navigation and all six functional pages unchanged.
    Tela = function(index)
        local previous = n
        originalSetPage(index)
        if n ~= previous then
            refreshNavigation(n)
            themePopup.Visible = false
            local active = pages[n]
            if active and active.Visible and EffectsEnabled then
                active.Position = homePosition + UDim2.fromOffset(9, 0)
                tween(active, { Position = homePosition }, 0.25, true)
            end
        end
    end

    for index, button in ipairs(swatches) do
        button.MouseButton1Click:Connect(function()
            refreshTheme(presets[index][2])
            refreshNavigation(n)
            tween(button, { Rotation = 5 }, 0.1)
            task.delay(0.13, function()
                if button.Parent then tween(button, { Rotation = 0 }, 0.18, true) end
            end)
        end)
    end
    rgbApply.MouseButton1Click:Connect(function()
        local r, g, b = string.match(rgbBox.Text, "^%s*(%d+)%s*[,;%s]+%s*(%d+)%s*[,;%s]+%s*(%d+)%s*$")
        if not r or not g or not b or tonumber(r) > 255 or tonumber(g) > 255 or tonumber(b) > 255 then
            noteLabel.Text = "Introduce tres números entre 0 y 255"
            noteLabel.TextColor3 = Color3.fromRGB(255, 150, 150)
            return
        end
        noteLabel.Text = "Color personalizado aplicado y guardado"
        noteLabel.TextColor3 = MutedColor
        refreshTheme(Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b)))
        refreshNavigation(n)
    end)
    themeButton.MouseButton1Click:Connect(function()
        themePopup.Visible = not themePopup.Visible
        if themePopup.Visible and EffectsEnabled then
            themePopup.Position = UDim2.fromOffset(398, 44)
            tween(themePopup, { Position = UDim2.fromOffset(398, 53) }, 0.28, true)
        end
    end)
    motionButton.MouseButton1Click:Connect(function()
        EffectsEnabled = not EffectsEnabled
        motionButton.Text = EffectsEnabled and "FX ON" or "FX OFF"
        saveTheme()
    end)

    -- Animations are visual only; playback status is never manufactured.
    task.spawn(function()
        while frame.Parent do
            if frame.Visible and EffectsEnabled then
                for i, bar in ipairs(wave) do
                    local height = 6 + math.random(0, 15)
                    tween(bar, { Size = UDim2.fromOffset(4, height) }, 0.38)
                end
            end
            task.wait(0.46)
        end
    end)
    task.spawn(function()
        while frame.Parent do
            if frame.Visible and EffectsEnabled then
                accentGradient.Offset = Vector2.new(-0.7, 0)
                tween(accentGradient, { Offset = Vector2.new(0.7, 0) }, 2.4)
            end
            task.wait(3.5)
        end
    end)

    local function responsive()
        local vp = Camera and Camera.ViewportSize or Vector2.new(1280, 720)
        local target = math.min((vp.X - 42) / 708, (vp.Y - 56) / 410, 0.98)
        rootScale.Scale = math.clamp(target * UserZoom, 0.30, 0.98)
        for _, modal in ipairs({ ReportFrame, Warn }) do
            local zoom = modal:FindFirstChild("YMPNextModalScale")
            if zoom then zoom.Scale = math.min(1, math.max(0.52, target)) end
        end
    end
    for _, modal in ipairs({ ReportFrame, Warn }) do
        local zoom = Instance.new("UIScale")
        zoom.Name = "YMPNextModalScale"
        zoom.Parent = modal
        corner(modal, 16)
        register(modal, "BackgroundColor3", "panel")
    end
    if frame2 and frame2:IsA("GuiObject") then corner(frame2, 14) end
    if imageButton and imageButton:IsA("GuiObject") then
        corner(imageButton, 22)
        register(imageButton, "BackgroundColor3", "accent")
        stroke(imageButton, "accent", 2)
    end
    -- The original game viewport handler calls the global Resize variable.
    -- Point that handler at our single-scale V2 algorithm, so no scale races.
    Resize = responsive
    local function changeZoom(delta)
        UserZoom = math.clamp(math.floor(UserZoom * 100 + delta * 100 + 0.5) / 100, 0.75, 1.10)
        zoomValue.Text = tostring(math.floor(UserZoom * 100 + 0.5)) .. "%"
        saveTheme()
        responsive()
    end
    sizeLess.MouseButton1Click:Connect(function() changeZoom(-0.05) end)
    sizeMore.MouseButton1Click:Connect(function() changeZoom(0.05) end)
    responsive()
    if Camera then Camera:GetPropertyChangedSignal("ViewportSize"):Connect(responsive) end
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
        Camera = workspace.CurrentCamera
        responsive()
    end)

    refreshTheme(AccentColor)
    refreshNavigation(n)
    frame:GetPropertyChangedSignal("Visible"):Connect(function()
        if frame.Visible and EffectsEnabled then
            local finalScale = rootScale.Scale
            rootScale.Scale = finalScale * 0.93
            tween(rootScale, { Scale = finalScale }, 0.30, true)
            themePopup.Visible = false
        end
    end)
    -- Present the newly styled workspace with a small entrance animation.
    if frame.Visible and EffectsEnabled then
        local finalScale = rootScale.Scale
        rootScale.Scale = finalScale * 0.93
        tween(rootScale, { Scale = finalScale }, 0.42, true)
    end
end)
if not okModernSkin then
    warn("[YMP V2] UI customization skipped. Core preserved: " .. tostring(modernSkinError))
end


--[[
    YMP STUDIO V3 — Queue & library upgrade
    Orcalero y Sadnes
    - Non-destructive addition to the original V8.5 code and the V2 GUI.
    - Playlists are stored in the executor's local Internal folder.
    - No server API, premium, chat, search or media-decoding behavior is replaced.
]]
local okV3Upgrade, errV3Upgrade = pcall(function()
    local TS = game:GetService("TweenService")
    local Http = game:GetService("HttpService")
    local BG = Color3.fromRGB(12, 15, 27)
    local PANEL = Color3.fromRGB(22, 26, 42)
    local CARD = Color3.fromRGB(30, 35, 54)
    local TEXT = Color3.fromRGB(242, 246, 254)
    local SUB = Color3.fromRGB(175, 187, 208)
    local RED = Color3.fromRGB(249, 100, 112)
    local DATA_PATH = "YouTube Music Player/Internal/PlaylistsV3.json"
    local themeButtonV3 = frame:FindFirstChild("YMPNextThemeButton")
    local function accent()
        return themeButtonV3 and themeButtonV3.BackgroundColor3 or Color3.fromRGB(160, 95, 249)
    end
    local function anim(gui, properties, duration, easing)
        if not gui or not gui.Parent then return end
        local info = TweenInfo.new(duration or 0.24, easing or Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
        local t = TS:Create(gui, info, properties)
        t:Play()
        return t
    end
    local function element(className, parent, name, properties)
        local obj = Instance.new(className)
        obj.Name = name
        obj:SetAttribute("YMPNextSkin", true)
        if obj:IsA("GuiObject") then
            obj.ZIndex = parent:IsA("GuiObject") and (parent.ZIndex + 1) or 80
            obj.BorderSizePixel = 0
        end
        for property, value in pairs(properties or {}) do obj[property] = value end
        obj.Parent = parent
        return obj
    end
    local function rounded(gui, radius)
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, radius or 10)
        c.Parent = gui
        return gui
    end
    local function outline(gui, color)
        local s = Instance.new("UIStroke")
        s.Color = color or Color3.fromRGB(61, 69, 92)
        s.Thickness = 1
        s.Transparency = 0.12
        s.Parent = gui
        return gui
    end
    -- Weak references: re-rendering a long catalog must not retain old row buttons.
    local themed = setmetatable({}, {__mode = "k"})
    local function colored(gui, property)
        themed[gui] = property or "BackgroundColor3"
        gui[property or "BackgroundColor3"] = accent()
        return gui
    end
    local function button(parent, name, text, x, y, w, h, highlighted)
        local b = element("TextButton", parent, name, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
            BackgroundColor3 = highlighted and accent() or CARD,
            Text = text, TextColor3 = TEXT, Font = Enum.Font.GothamSemibold,
            TextSize = 11, TextScaled = false, AutoButtonColor = false,
        })
        rounded(b, 9)
        if highlighted then colored(b) else outline(b) end
        b.MouseEnter:Connect(function()
            if b.Parent then anim(b, {BackgroundColor3 = accent():Lerp(CARD, 0.33)}, 0.15) end
        end)
        b.MouseLeave:Connect(function()
            if b.Parent then
                local isActive = b:GetAttribute("V3Active")
                anim(b, {BackgroundColor3 = (highlighted or isActive) and accent():Lerp(CARD, isActive and 0.35 or 0) or CARD}, 0.2)
            end
        end)
        return b
    end
    local function label(parent, name, text, x, y, w, h, size, muted)
        return element("TextLabel", parent, name, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
            BackgroundTransparency = 1, Text = text, TextColor3 = muted and SUB or TEXT,
            TextSize = size or 12, Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
            TextScaled = false,
        })
    end
    local function textField(parent, name, place, x, y, w, h)
        local txt = element("TextBox", parent, name, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
            BackgroundColor3 = BG, Text = "", PlaceholderText = place,
            PlaceholderColor3 = SUB, TextColor3 = TEXT,
            TextSize = 11, Font = Enum.Font.Gotham, ClearTextOnFocus = false,
        })
        rounded(txt, 9)
        outline(txt)
        return txt
    end
    local function scroller(parent, name, x, y, w, h)
        local box = element("ScrollingFrame", parent, name, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
            BackgroundTransparency = 1, ScrollBarThickness = 3,
            ScrollBarImageColor3 = accent(), ScrollingDirection = Enum.ScrollingDirection.Y,
            CanvasSize = UDim2.fromOffset(0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.None,
        })
        return box
    end
    local function clearRows(container)
        for _, child in ipairs(container:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
    end
    local function notify(header, content)
        if type(fn3) == "function" then fn3(header, content, 4) end
    end

    -- Volume: input is numeric, clamped to 0–10, and NEVER applied >3 without consent.
    -- SetVolume's clamp is also implemented in the original core above.
    local warning = element("Frame", screenGui, "YMPV3VolumeWarningShade", {
        Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(4, 6, 14), BackgroundTransparency = 0.28,
        ZIndex = 200, Visible = false, Active = true,
    })
    local warnCard = rounded(outline(element("Frame", warning, "YMPV3VolumeWarning", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(360, 225), BackgroundColor3 = PANEL, ZIndex = 202,
    })), 20)
    local warningScale = Instance.new("UIScale")
    warningScale.Name = "YMPV3VolumeWarningScale"
    warningScale.Parent = warnCard
    local warningIcon = rounded(element("TextLabel", warnCard, "YMPV3VolumeIcon", {
        Position = UDim2.fromOffset(18, 17), Size = UDim2.fromOffset(42, 42),
        BackgroundColor3 = Color3.fromRGB(91, 48, 48),
        Text = "!", TextSize = 24, TextColor3 = Color3.fromRGB(255, 206, 185),
        Font = Enum.Font.GothamBold,
    }), 12)
    label(warnCard, "YMPV3WarningTitle", "ADVERTENCIA DE SONIDO", 70, 18, 274, 25, 15)
    local warnDescription = label(warnCard, "YMPV3WarningBody", "", 19, 71, 322, 76, 12, true)
    warnDescription.TextWrapped = true
    warnDescription.TextTruncate = Enum.TextTruncate.None
    warnDescription.TextYAlignment = Enum.TextYAlignment.Top
    local noVolume = button(warnCard, "YMPV3VolumeNo", "NO, MANTENER", 19, 163, 153, 39, false)
    local yesVolume = button(warnCard, "YMPV3VolumeYes", "SÍ, CONTINUAR", 185, 163, 156, 39, true)
    local pendingVolume = nil
    local function hideWarning()
        pendingVolume = nil
        warning.Visible = false
        VolumeBox.Text = tostring(sound2.Volume)
    end
    noVolume.MouseButton1Click:Connect(hideWarning)
    yesVolume.MouseButton1Click:Connect(function()
        if pendingVolume then SetVolume(math.clamp(pendingVolume, 0, 10)) end
        hideWarning()
    end)
    V3AskHighVolume = function(value)
        local nextVolume = math.clamp(tonumber(value) or 1, 0, 10)
        if nextVolume <= 3 then
            hideWarning()
            SetVolume(nextVolume)
            return
        end
        pendingVolume = nextVolume
        VolumeBox.Text = tostring(sound2.Volume)
        warnDescription.Text = string.format(
            "Has seleccionado volumen %.2g de 10. Un nivel alto puede dañar la audición, especialmente con auriculares. Baja el volumen del dispositivo y escucha con precaución. ¿Quieres continuar?",
            nextVolume
        )
        warning.Visible = true
        warnCard.Position = UDim2.fromScale(0.5, 0.54)
        anim(warnCard, {Position = UDim2.fromScale(0.5, 0.5)}, 0.3, Enum.EasingStyle.Back)
    end
    NomeEqua.Text = "AUDIO FX  ·  VOLUMEN 0–10"
    VolumeBox.TextScaled = false
    VolumeBox.TextSize = 19
    VolumeBox.TextXAlignment = Enum.TextXAlignment.Center
    VolumeBox.PlaceholderText = "0 a 10"
    label(Volume, "YMPV3VolumeRange", "MAX 10", 151, 9, 64, 18, 10, true)
    VolumeBox.Size = UDim2.fromOffset(105, 35)

    -- Reorganized library: a compact, instantly accessible command bar.
    NomePlayL.Text = "BIBLIOTECA  /  LISTAS"
    NomePlayL.Size = UDim2.fromOffset(144, 33)
    local playlistHolder = ScrollTodos.Parent
    playlistHolder.Position = UDim2.fromOffset(8, 102)
    playlistHolder.Size = UDim2.fromOffset(214, 143)
    for _, scroll in ipairs(scrolls) do
        scroll.Size = UDim2.fromScale(1, 1)
        scroll.CanvasSize = UDim2.fromOffset(0, scroll.CanvasSize.Y.Offset)
        scroll.ScrollingDirection = Enum.ScrollingDirection.Y
        scroll.ScrollBarThickness = 3
        scroll.ScrollBarImageColor3 = accent()
    end
    for _, empty in ipairs({Vazio, VazioLocal, AguardandoPL, SemResultadoPL}) do
        empty.Position = UDim2.fromOffset(90, 133)
        empty.Size = UDim2.fromOffset(49, 49)
    end
    ErroPL.Position = UDim2.fromOffset(14, 188)
    ErroPL.Size = UDim2.fromOffset(201, 46)
    local playCategory = button(Playlist, "YMPV3PlayCategory", "▶ REPRODUCIR", 8, 47, 103, 28, true)
    local listsButton = button(Playlist, "YMPV3ListsButton", "≡ MIS LISTAS", 118, 47, 104, 28, false)
    local tabAll = button(Playlist, "YMPV3TabAll", "TODAS", 8, 78, 49, 21, false)
    local tabMusic = button(Playlist, "YMPV3TabMusic", "MÚSICA", 62, 78, 62, 21, false)
    local tabFav = button(Playlist, "YMPV3TabFav", "♥ FAV", 129, 78, 47, 21, false)
    local tabFind = button(Playlist, "YMPV3TabFind", "⌕", 181, 78, 41, 21, false)
    for _, btn in ipairs({tabAll, tabMusic, tabFav, tabFind}) do
        btn.TextSize = 9
    end
    tabAll.MouseButton1Click:Connect(function() ToTab("Todos") end)
    tabMusic.MouseButton1Click:Connect(function() ToTab("Musicas") end)
    tabFav.MouseButton1Click:Connect(function() ToTab("Favoritos") end)
    tabFind.MouseButton1Click:Connect(function() ToTab("Pesquisar") end)
    local originalToTab = ToTab
    local friendlyTabs = {Todos="TODAS", Musicas="MÚSICA", Videos="VÍDEOS", Roblox="ROBLOX", Favoritos="FAVORITAS", Local="LOCALES", Pesquisar="BUSCAR"}
    local shortcuts = {{tabAll,"Todos"},{tabMusic,"Musicas"},{tabFav,"Favoritos"},{tabFind,"Pesquisar"}}
    local function showCategory()
        NomePlayL.Text = "BIBLIOTECA  /  " .. (friendlyTabs[str2] or "LISTAS")
        if AbaPL.Visible then AbaPL.TextColor3 = accent() end
        for _, pair in ipairs(shortcuts) do
            local b, category = pair[1], pair[2]
            b:SetAttribute("V3Active", category == str2)
            b.BackgroundColor3 = category == str2 and accent():Lerp(CARD, 0.35) or CARD
        end
    end
    ToTab = function(tab)
        originalToTab(tab)
        showCategory()
    end
    showCategory()
    -- The arrows below still cycle through Videos, Roblox IDs and Local files.
    local status = frame:FindFirstChild("YMPNextStatus")
    if status then status.Text = "● V3 ACTIVA  ·  LISTAS EN ORDEN  /  VOLUMEN LIMITADO" end
    local footer = frame:FindFirstChild("YMPNextBadge")
    if footer then footer.Text = "STUDIO V3  •  8.5 CORE" end
    if TextoTitulo then TextoTitulo.Text = "⚡ FLUX MUSIC PLAYER" end
    if Nome1 then Nome1.Text = "Inicio" end
    if Nome2 then Nome2.Text = "Reproductor" end
    if Nome3 then Nome3.Text = "Audio FX" end
    if Nome4 then Nome4.Text = "Buscar / añadir" end
    if Nome5 then Nome5.Text = "Chat global" end

    local originalSort = SortMedia
    local descOrder = false
    SortMedia = function(a, b)
        -- Keep the starter file at the top in both modes.
        local builtA, builtB = a:GetAttribute("Build"), b:GetAttribute("Build")
        if builtA and not builtB then return true end
        if builtB and not builtA then return false end
        if descOrder then return originalSort(b, a) end
        return originalSort(a, b)
    end
    -- Sort lives in the playlist header, so the footer retains a usable
    -- category selector AND the original search TextBox at full width.
    local orderButton = button(Playlist, "YMPV3LibraryOrder", "A–Z", 184, 8, 38, 31, false)
    EsquerdaPL.Position = UDim2.fromOffset(9, 254)
    DireitaPL.Position = UDim2.fromOffset(188, 254)
    EsquerdaPL.Size = UDim2.fromOffset(31, 29)
    DireitaPL.Size = UDim2.fromOffset(31, 29)
    FrameAbaPL.Position = UDim2.fromOffset(47, 254)
    FrameAbaPL.Size = UDim2.fromOffset(134, 29)
    AbaPL.TextScaled = false
    AbaPL.TextSize = 10
    orderButton.MouseButton1Click:Connect(function()
        descOrder = not descOrder
        orderButton.Text = descOrder and "Z–A" or "A–Z"
        for _, scroll in ipairs(scrolls) do OrganizarSF(scroll) end
    end)
    -- Media rows in V2 required horizontal scrolling to reach the heart/delete buttons.
    -- This is now corrected in the source's media factory, leaving touch targets visible.

    -- Persistent, ordered named playlists.
    local playlists = {}
    local currentList = nil
    local activeQueue = nil
    local activeIndex = 0
    local expectedPlaying = nil
    local browsing = false
    local function store()
        pcall(function()
            writefile(DATA_PATH, Http:JSONEncode({version=3, lists=playlists}))
        end)
    end
    pcall(function()
        if isfile(DATA_PATH) then
            local decoded = Http:JSONDecode(readfile(DATA_PATH))
            if type(decoded) == "table" and type(decoded.lists) == "table" then
                for _, saved in ipairs(decoded.lists) do
                    if type(saved) == "table" and type(saved.name) == "string" and type(saved.items) == "table" then
                        local entry = {name=saved.name:sub(1,30), items={}}
                        for _, id in ipairs(saved.items) do
                            if type(id) == "string" and #id <= 140 and #entry.items < 200 then
                                entry.items[#entry.items+1] = id
                            end
                        end
                        if #playlists < 20 then playlists[#playlists+1] = entry end
                    end
                end
            end
        end
    end)
    currentList = playlists[1]
    local function allMedia()
        local found, result = {}, {}
        for _, scroll in ipairs(scrolls) do
            for _, item in ipairs(scroll:GetChildren()) do
                if item:IsA("ImageButton") and item.Name:match("^.+:.+$") and not found[item.Name] then
                    found[item.Name] = true
                    result[#result+1] = item
                end
            end
        end
        table.sort(result, SortMedia)
        return result
    end
    local function findMedia(id)
        for _, item in ipairs(allMedia()) do
            if item.Name == id then return item end
        end
        return nil
    end
    local function playable(item)
        if not item or item:GetAttribute("Privado") then return false end
        local id, kind = item.Name:match("^(.+):(.+)$")
        if not id or not kind then return false end
        if (kind == "Video" or kind == "Roblox") and not flag19 then return false end
        return true
    end
    local function songName(id)
        local found = findMedia(id)
        if found then
            local tag = found:FindFirstChild("tag")
            if tag then return tag.Text end
        end
        return id:match("^(.+):") or id
    end
    local function playingKey(id)
        local code, kind = id:match("^(.+):(.+)$")
        return code and (kind .. ":" .. code) or nil
    end
    local function queuePlay(startIndex)
        if not activeQueue then return false end
        for index = startIndex, #activeQueue.items do
            local id = activeQueue.items[index]
            local entry = findMedia(id)
            if playable(entry) then
                activeIndex = index
                expectedPlaying = playingKey(id)
                if _G.CurrentPlaying == expectedPlaying then
                    -- The original PlayBtn toggles off when selecting the playing song.
                    if v12 then
                        pcall(function() v12.TimePosition = 0; v12:Play() end)
                    end
                else
                    PlayBtn(entry)
                end
                return true
            end
        end
        activeQueue = nil
        expectedPlaying = nil
        activeIndex = 0
        return false
    end
    local function beginQueue(items, name, startIndex)
        if #items == 0 then
            notify("Lista vacía", "Añade canciones antes de reproducir")
            return
        end
        activeQueue = {name = name, items = table.clone(items)}
        activeIndex = 0
        expectedPlaying = nil
        str4 = "Auto"
        Repetir.Image = "rbxassetid://72571947341676"
        sound2.Looped = false
        Video.Looped = false
        MiniVideo.Looped = false
        if not queuePlay(math.clamp(tonumber(startIndex) or 1, 1, #items)) then
            notify("No hay canciones disponibles", "Espera a que cargue la biblioteca o revisa los permisos")
            return
        end
        notify("Reproducción en orden", name)
    end
    -- Tracking the actual current media fixes theme-dependent selected-row colors.
    local olderGetSelecionado = GetSelecionado
    GetSelecionado = function(items)
        for _, item in ipairs(items) do
            if playingKey(item.Name) == _G.CurrentPlaying then return item end
        end
        return olderGetSelecionado(items)
    end
    local formerSkip, formerBack, formerEnded = Skip, Back, HandleEnded
    Skip = function()
        if activeQueue then
            if _G.CurrentPlaying == expectedPlaying and queuePlay(activeIndex + 1) then return end
            if _G.CurrentPlaying == expectedPlaying then
                activeQueue = nil
                expectedPlaying = nil
                notify("Lista terminada", "Has llegado a la última canción")
                return
            end
            activeQueue = nil
        end
        formerSkip()
    end
    Back = function()
        if activeQueue then
            if _G.CurrentPlaying == expectedPlaying then
                if activeIndex > 1 and queuePlay(activeIndex - 1) then return end
                if v12 then pcall(function() v12.TimePosition = 0 end) end
                return
            end
            activeQueue = nil
        end
        formerBack()
    end
    HandleEnded = function(media)
        if activeQueue then
            if _G.CurrentPlaying == expectedPlaying and str4 == "Auto" then
                if queuePlay(activeIndex + 1) then return end
                activeQueue = nil
                expectedPlaying = nil
                notify("Lista terminada", "Todas las canciones se han reproducido en orden")
                return
            end
            -- User chose another track or playback mode; restore default behavior.
            activeQueue = nil
        end
        formerEnded(media)
    end
    playCategory.MouseButton1Click:Connect(function()
        local current = GetScrollAtual()
        local entries = current and GetLista(current) or {}
        local ordered = {}
        for _, item in ipairs(entries) do ordered[#ordered+1] = item.Name end
        beginQueue(ordered, "Biblioteca / " .. tostring(str2))
    end)

    -- Full-screen library manager (inside the compact, resizable V2 workspace).
    local shade = element("Frame", frame, "YMPV3LibraryShade", {
        Position = UDim2.fromOffset(0, 0), Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = BG, BackgroundTransparency = 0.08,
        Visible = false, Active = true, ZIndex = 90,
    })
    local library = rounded(outline(element("Frame", shade, "YMPV3LibraryWindow", {
        Position = UDim2.fromOffset(26, 24), Size = UDim2.fromOffset(656, 362),
        BackgroundColor3 = PANEL, ZIndex = 92,
    })), 17)
    label(library, "YMPV3LibraryHeading", "MIS PLAYLISTS  /  ORGANIZA TU MÚSICA", 16, 10, 470, 28, 15)
    local libClose = button(library, "YMPV3LibClose", "✕ CERRAR", 553, 10, 88, 30, false)
    local left = rounded(element("Frame", library, "YMPV3ListSidebar", {
        Position = UDim2.fromOffset(12, 49), Size = UDim2.fromOffset(195, 298),
        BackgroundColor3 = CARD,
    }), 13)
    local right = rounded(element("Frame", library, "YMPV3ListContents", {
        Position = UDim2.fromOffset(217, 49), Size = UDim2.fromOffset(427, 298),
        BackgroundColor3 = CARD,
    }), 13)
    label(left, "YMPV3ListLabel", "TUS LISTAS", 11, 10, 169, 18, 11)
    local nameField = textField(left, "YMPV3NewListName", "Nombre de lista", 10, 32, 125, 30)
    local addList = button(left, "YMPV3CreateList", "+", 143, 32, 42, 30, true)
    local sidebarScroll = scroller(left, "YMPV3SavedLists", 10, 69, 175, 216)
    local activeTitle = label(right, "YMPV3ListTitle", "Selecciona o crea una lista", 12, 9, 260, 23, 13)
    local playList = button(right, "YMPV3PlayList", "▶ EN ORDEN", 290, 8, 125, 29, true)
    local fromCurrent = button(right, "YMPV3AddCurrent", "+ SONANDO", 12, 43, 116, 29, false)
    local browseBtn = button(right, "YMPV3Browse", "+ CATÁLOGO", 134, 43, 120, 29, false)
    local deleteList = button(right, "YMPV3DeleteList", "BORRAR LISTA", 261, 43, 154, 29, false)
    local scrollTracks = scroller(right, "YMPV3ListSongs", 12, 77, 403, 184)
    local listHint = label(right, "YMPV3ListHint", "Usa ↑ y ↓ para fijar el orden de reproducción", 13, 266, 396, 21, 10, true)
    local catalogSearch = textField(right, "YMPV3CatalogSearch", "Buscar una canción por nombre...", 13, 263, 396, 29)
    catalogSearch.Visible = false
    local refreshSaved, refreshSongs
    local deleteStep = false
    local function selectList(list)
        currentList = list
        browsing = false
        deleteStep = false
        deleteList.Text = "BORRAR LISTA"
        refreshSaved()
        refreshSongs()
    end
    refreshSaved = function()
        clearRows(sidebarScroll)
        local y = 2
        if #playlists == 0 then
            label(sidebarScroll, "YMPV3EmptyLists", "Crea tu primera lista arriba", 6, 12, 166, 40, 10, true)
        end
        for i, list in ipairs(playlists) do
            local active = list == currentList
            local item = button(sidebarScroll, "YMPV3Saved" .. i,
                string.format("%s   ·   %d ♫", list.name, #list.items), 3, y, 162, 31, active)
            item.TextSize = 10
            item.TextTruncate = Enum.TextTruncate.AtEnd
            item.MouseButton1Click:Connect(function() selectList(list) end)
            y += 35
        end
        sidebarScroll.CanvasSize = UDim2.fromOffset(0, y + 5)
    end
    local function addSong(id)
        if not currentList then
            notify("Primero crea una lista", "Escribe un nombre y pulsa +")
            return
        end
        if #currentList.items >= 200 then
            notify("Límite de lista", "Cada lista admite hasta 200 canciones")
            return
        end
        if table.find(currentList.items, id) then
            notify("Ya está añadida", songName(id))
            return
        end
        currentList.items[#currentList.items+1] = id
        store()
        refreshSaved()
        refreshSongs()
    end
    refreshSongs = function()
        clearRows(scrollTracks)
        local title = currentList and currentList.name or "Selecciona o crea una lista"
        local count = currentList and #currentList.items or 0
        activeTitle.Text = browsing and ("CATÁLOGO  /  " .. title) or (title .. "  ·  " .. count .. " pistas")
        browseBtn.Text = browsing and "← MI LISTA" or "+ CATÁLOGO"
        local y = 3
        if not currentList then
            label(scrollTracks, "YMPV3PickList", "Primero crea o selecciona una lista", 8, 14, 360, 26, 11, true)
        elseif browsing then
            local all = allMedia()
            local query = catalogSearch.Text:lower():match("^%s*(.-)%s*$") or ""
            local shown = 0
            for i, song in ipairs(all) do
                local id = song.Name
                local tag = song:FindFirstChild("tag")
                local name = tag and tag.Text or id
                if query ~= "" and not string.find(name:lower(), query, 1, true) then continue end
                shown += 1
                if shown > 250 then break end
                local item = rounded(element("Frame", scrollTracks, "YMPV3CatalogTrack" .. i, {
                    Position = UDim2.fromOffset(2,y), Size = UDim2.fromOffset(382, 30),
                    BackgroundColor3 = PANEL,
                }), 8)
                label(item, "Title", name, 10, 2, 307, 26, 10)
                local add = button(item, "YMPV3CatalogAdd", "+", 337, 2, 37, 27, true)
                add.MouseButton1Click:Connect(function() addSong(id) end)
                y += 33
            end
            if shown == 0 then
                label(scrollTracks, "YMPV3CatalogEmpty", "No hay resultados. Descarga música o cambia la búsqueda.", 8, 10, 370, 35, 10, true)
            end
        else
            if #currentList.items == 0 then
                label(scrollTracks, "YMPV3ListEmpty", "Añade canciones desde CATÁLOGO o SONANDO", 8, 11, 366, 36, 11, true)
            end
            for i, id in ipairs(currentList.items) do
                local selected = playingKey(id) == _G.CurrentPlaying
                local item = rounded(element("Frame", scrollTracks, "YMPV3QueueTrack" .. i, {
                    Position = UDim2.fromOffset(2, y), Size = UDim2.fromOffset(382, 30),
                    BackgroundColor3 = selected and accent():Lerp(PANEL, 0.77) or PANEL,
                }), 8)
                label(item, "Index", string.format("%02d", i), 7, 3, 23, 24, 10, true)
                label(item, "Title", songName(id), 33, 3, 178, 24, 10)
                local playSong = button(item, "PlaySong", "▶", 218, 2, 31, 26, true)
                local up = button(item, "Up", "↑", 252, 2, 31, 26, false)
                local down = button(item, "Down", "↓", 286, 2, 31, 26, false)
                local remove = button(item, "Remove", "×", 323, 2, 51, 26, false)
                local idx = i
                playSong.MouseButton1Click:Connect(function()
                    beginQueue(currentList.items, currentList.name, idx)
                    shade.Visible = false
                    Tela(2)
                end)
                up.MouseButton1Click:Connect(function()
                    if idx <= 1 then return end
                    local songs = currentList.items
                    songs[idx-1], songs[idx] = songs[idx], songs[idx-1]
                    store(); refreshSongs()
                end)
                down.MouseButton1Click:Connect(function()
                    local songs = currentList.items
                    if idx >= #songs then return end
                    songs[idx], songs[idx+1] = songs[idx+1], songs[idx]
                    store(); refreshSongs()
                end)
                remove.MouseButton1Click:Connect(function()
                    table.remove(currentList.items, idx)
                    store(); refreshSaved(); refreshSongs()
                end)
                y += 34
            end
        end
        scrollTracks.CanvasSize = UDim2.fromOffset(0, y + 8)
        catalogSearch.Visible = browsing
        listHint.Visible = not browsing
        if not browsing then
            listHint.Text = "▶ escuchar desde aquí  ·  ↑ ↓ ordenar  ·  × quitar"
        end
    end
    local function openLibrary()
        shade.Visible = true
        refreshSaved()
        refreshSongs()
        library.Position = UDim2.fromOffset(26, 33)
        anim(library, {Position = UDim2.fromOffset(26, 24)}, 0.3, Enum.EasingStyle.Back)
    end
    local function closeLibrary() shade.Visible = false end
    getgenv().YMP_V5_OPEN_LIBRARY = openLibrary
    listsButton.MouseButton1Click:Connect(openLibrary)
    libClose.MouseButton1Click:Connect(closeLibrary)
    local function createNamedList()
        local name = nameField.Text:match("^%s*(.-)%s*$") or ""
        name = name:sub(1, 30)
        if name == "" then notify("Nombre vacío", "Escribe un nombre para crear la lista"); return end
        if #playlists >= 20 then notify("Límite alcanzado", "Máximo 20 listas personalizadas"); return end
        for _, p in ipairs(playlists) do
            if p.name:lower() == name:lower() then notify("Nombre repetido", "Ya existe una lista con ese nombre"); return end
        end
        local entry = {name=name, items={}}
        playlists[#playlists+1] = entry
        nameField.Text = ""
        store()
        selectList(entry)
    end
    addList.MouseButton1Click:Connect(createNamedList)
    nameField.FocusLost:Connect(function(enter)
        if enter then createNamedList() end
    end)
    browseBtn.MouseButton1Click:Connect(function()
        browsing = not browsing
        refreshSongs()
    end)
    catalogSearch:GetPropertyChangedSignal("Text"):Connect(function()
        if browsing and shade.Visible then refreshSongs() end
    end)
    fromCurrent.MouseButton1Click:Connect(function()
        local now = _G.CurrentPlaying
        if type(now) ~= "string" then
            notify("Nada en reproducción", "Reproduce una canción y vuelve a pulsar este botón")
            return
        end
        local kind, id = now:match("^(.+):(.+)$")
        if not kind or not id then return end
        local mediaKey = id .. ":" .. kind
        if not findMedia(mediaKey) then
            notify("Canción no disponible", "Actualiza la biblioteca y vuelve a intentarlo")
            return
        end
        addSong(mediaKey)
    end)
    playList.MouseButton1Click:Connect(function()
        if not currentList then
            notify("No hay lista seleccionada", "Crea o elige una playlist")
            return
        end
        beginQueue(currentList.items, currentList.name)
        closeLibrary()
        Tela(2)
    end)
    deleteList.MouseButton1Click:Connect(function()
        if not currentList then return end
        if not deleteStep then
            deleteStep = true
            deleteList.Text = "CONFIRMAR BORRADO"
            task.delay(4, function()
                deleteStep = false
                if deleteList.Parent then deleteList.Text = "BORRAR LISTA" end
            end)
            return
        end
        deleteStep = false
        deleteList.Text = "BORRAR LISTA"
        for i, list in ipairs(playlists) do
            if list == currentList then table.remove(playlists, i); break end
        end
        currentList = playlists[1]
        store(); refreshSaved(); refreshSongs()
    end)
    local function refreshPalette()
        for obj, prop in pairs(themed) do
            if obj and obj.Parent then obj[prop] = accent() end
        end
        for _, scroll in ipairs({scrollTracks, sidebarScroll}) do
            scroll.ScrollBarImageColor3 = accent()
        end
        for _, scroll in ipairs(scrolls) do scroll.ScrollBarImageColor3 = accent() end
        showCategory()
    end
    -- Keep all V3 controls in sync with the V2 color picker.
    if themeButtonV3 then
        themeButtonV3.MouseButton1Click:Connect(function() task.defer(refreshPalette) end)
    end
    for _, choice in ipairs(frame:GetDescendants()) do
        if choice:IsA("TextButton") and (choice.Name:match("^YMPNextPreset") or choice.Name == "YMPNextApplyRGB") then
            choice.MouseButton1Click:Connect(function()
                task.defer(refreshPalette)
            end)
        end
    end
    local function refreshWarningScale()
        local camera = workspace.CurrentCamera
        local vp = camera and camera.ViewportSize or Vector2.new(800, 600)
        warningScale.Scale = math.clamp(math.min((vp.X-25)/360, (vp.Y-35)/225), 0.55, 1)
    end
    refreshWarningScale()
    if workspace.CurrentCamera then
        workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshWarningScale)
    end
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(refreshWarningScale)
    getgenv().YMP_V3_PLAYLISTS = true
end)
if not okV3Upgrade then
    warn("[YMP STUDIO V3] Playlist / volume upgrade error: " .. tostring(errV3Upgrade))
end
--[[
  YOUTUBE MUSIC PLAYER · STUDIO V5
  GUI enhancements by Orcalero y Sadnes.
  Adds a compact, top-right Dynamic Island and monochrome playback controls.
  Keeps the V3 source, volume limit, ordered playlists and player functions.
  Island controls call the existing playback functions (including V3 queue wrappers).
]]
local okV5Island, errorV5Island = pcall(function()
    local TS = game:GetService("TweenService")
    local BLACK = Color3.fromRGB(5, 7, 11)
    local MID = Color3.fromRGB(20, 24, 33)
    local WHITE = Color3.fromRGB(255, 255, 255)
    local SOFT = Color3.fromRGB(187, 194, 207)
    local themeButtonV5 = frame:FindFirstChild("YMPNextThemeButton")

    local function accent()
        if themeButtonV5 and themeButtonV5.Parent then
            return themeButtonV5.BackgroundColor3
        end
        return Color3.fromRGB(160, 95, 249)
    end

    local function make(class, name, parent, props)
        local item = Instance.new(class)
        item.Name = name
        item:SetAttribute("YMPNextSkin", true)
        for prop, value in pairs(props or {}) do
            item[prop] = value
        end
        item.Parent = parent
        return item
    end

    local function rounded(item, radius)
        local c = make("UICorner", "YMPV5Radius", item, {
            CornerRadius = UDim.new(0, radius)
        })
        return c
    end

    local function tween(item, props, time, style)
        if not item or not item.Parent then return nil end
        local anim = TS:Create(item,
            TweenInfo.new(time or 0.24, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            props)
        anim:Play()
        return anim
    end

    -- Preserve the original command wiring. Only graphics change; all ten
    -- on-screen buttons still call the same handlers as the V3 controls.
    local overlays = {}
    local function monochrome(original, kind)
        if not original or not original:IsA("ImageButton") then return end
        original:SetAttribute("YMPV5Control", kind)
        local icon = original:FindFirstChild("YMPV5WhiteSymbol")
        if not icon then
            icon = make("TextLabel", "YMPV5WhiteSymbol", original, {
                BackgroundTransparency = 1,
                Active = false,
                Size = UDim2.new(1, -4, 1, -4),
                Position = UDim2.fromOffset(2, 2),
                ZIndex = original.ZIndex + 2,
                TextColor3 = WHITE,
                TextStrokeTransparency = 1,
                Font = Enum.Font.GothamBold,
                TextScaled = true,
                TextWrapped = false,
                Text = "",
            })
            make("UITextSizeConstraint", "YMPV5SymbolSize", icon, {
                MinTextSize = 8, MaxTextSize = 21
            })
        end
        local text = {
            prev = "|◀", rewind = "−10s", play = "▶", forward = "+10s", next = "▶|"
        }
        icon.Text = text[kind] or "▶"
        -- The core switches the Image asset to track play/pause; keep that
        -- internal state intact and replace only the visual presentation.
        original.ImageTransparency = 1
        original.ImageColor3 = WHITE
        original.BackgroundColor3 = BLACK
        original.BackgroundTransparency = 0
        original.AutoButtonColor = false
        local stroke = original:FindFirstChild("YMPV5Border")
        if not stroke then
            stroke = make("UIStroke", "YMPV5Border", original, {
                Color = Color3.fromRGB(64, 69, 79),
                Thickness = 1,
                Transparency = 0.22,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            })
        end
        local corner = original:FindFirstChildOfClass("UICorner")
        if corner then corner.CornerRadius = UDim.new(0, 11) else rounded(original, 11) end
        -- V2 theme switches can recolor existing backgrounds; restore black.
        original:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
            if original.Parent and original.BackgroundColor3 ~= BLACK then
                original.BackgroundColor3 = BLACK
            end
        end)
        original:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
            if original.Parent and original.BackgroundTransparency ~= 0 then
                original.BackgroundTransparency = 0
            end
        end)
        original:GetPropertyChangedSignal("ImageTransparency"):Connect(function()
            if original.Parent and original.ImageTransparency ~= 1 then
                original.ImageTransparency = 1
            end
        end)
        overlays[original] = icon
        return icon
    end

    monochrome(Voltar, "prev")
    monochrome(Retroceder, "rewind")
    monochrome(Play, "play")
    monochrome(Adiantar, "forward")
    monochrome(Pular, "next")
    monochrome(MiniBack, "prev")
    monochrome(MiniRetroceder, "rewind")
    monochrome(MiniPlay, "play")
    monochrome(MiniAvancar, "forward")
    monochrome(MiniSkip, "next")

    local function playerPlaying()
        if not flag9 or not v12 then return false end
        local ok, playing = pcall(function() return v12.Playing end)
        return ok and playing == true
    end
    local function updateOriginalPlayIcons(playing)
        for _, btn in ipairs({Play, MiniPlay}) do
            local symbol = overlays[btn]
            if symbol and symbol.Parent then
                symbol.Text = playing and "Ⅱ" or "▶"
            end
        end
    end

    -- V5 Dynamic Island: a 54 px circular control in its resting state.
    -- Tap to unfold a 278 x 108 px rounded control strip. No drag callbacks,
    -- so touchscreen taps cannot unexpectedly reposition the window.
    local island = make("Frame", "YMPV5DynamicIsland", screenGui, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 68),
        Size = UDim2.fromOffset(54, 54),
        BackgroundColor3 = BLACK,
        BackgroundTransparency = 0.02,
        BorderSizePixel = 0,
        ZIndex = 145,
        ClipsDescendants = true,
        Visible = true,
        Active = true
    })
    local outerCorner = rounded(island, 27)
    local islandBorder = make("UIStroke", "YMPV5IslandGlow", island, {
        Color = accent(), Thickness = 1.8, Transparency = 0.12,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local details = make("Frame", "YMPV5ExpandedControls", island, {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.fromOffset(215, 108),
        ZIndex = 146,
        Visible = false,
    })
    local title = make("TextLabel", "YMPV5NowPlaying", details, {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 7),
        Size = UDim2.fromOffset(154, 24), Text = "Nada reproduciéndose",
        TextColor3 = WHITE, Font = Enum.Font.GothamSemibold, TextSize = 12,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 148
    })
    local byline = make("TextLabel", "YMPV5Subheading", details, {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 30),
        Size = UDim2.fromOffset(210, 20), Text = "⚡ FLUX MUSIC PLAYER",
        TextColor3 = SOFT, Font = Enum.Font.GothamMedium, TextSize = 10,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 148
    })
    local setOpen
    local keepVisible
    local openMain = make("TextButton", "YMPV5OpenPlayer", details, {
        Position = UDim2.fromOffset(164, 8), Size = UDim2.fromOffset(49, 23),
        BackgroundColor3 = MID, AutoButtonColor = false, Text = "ABRIR",
        TextColor3 = WHITE, TextSize = 9, Font = Enum.Font.GothamBold, ZIndex = 149
    })
    rounded(openMain, 8)
    openMain.MouseButton1Click:Connect(function()
        frame.Visible = true
        if imageButton then imageButton.Visible = false end
        Tela(2)
        if setOpen then setOpen(false) end
    end)

    local buttons = {}
    local function smallControl(name, symbol, xpos, action)
        local btn = make("TextButton", name, details, {
            Position = UDim2.fromOffset(xpos, 55), Size = UDim2.fromOffset(37, 33),
            BackgroundColor3 = Color3.fromRGB(9, 12, 18),
            Text = symbol, TextColor3 = WHITE,
            Font = Enum.Font.GothamBold, TextSize = symbol:find("10", 1, true) and 11 or 14,
            AutoButtonColor = false, ZIndex = 148
        })
        rounded(btn, 11)
        make("UIStroke", "MonoStroke", btn, {
            Color = Color3.fromRGB(56, 62, 73), Thickness = 1,
            Transparency = 0.18
        })
        btn.MouseButton1Click:Connect(function()
            if type(action) == "function" then
                local ok, err = pcall(action)
                if not ok then warn("[YMP V5] Isla: " .. tostring(err)) end
            end
            tween(btn, {BackgroundColor3 = accent():Lerp(BLACK, 0.65)}, 0.11)
            task.delay(0.15, function()
                if btn.Parent then tween(btn, {BackgroundColor3 = Color3.fromRGB(9, 12, 18)}, 0.20) end
            end)
        end)
        return btn
    end
    buttons.prev = smallControl("YMPV5Previous", "|◀", 2, function() Back() end)
    buttons.rewind = smallControl("YMPV5Back10", "−10s", 46, function() Retroceder10s() end)
    buttons.play = smallControl("YMPV5PlayPause", "▶", 90, function() Pause() end)
    buttons.forward = smallControl("YMPV5Next10", "+10s", 134, function() Avancar10s() end)
    buttons.next = smallControl("YMPV5NextTrack", "▶|", 178, function() Skip() end)
    local progress = make("Frame", "YMPV5ProgressTrack", details, {
        Position = UDim2.fromOffset(2, 97), Size = UDim2.fromOffset(211, 3),
        BackgroundColor3 = Color3.fromRGB(50, 54, 66),
        BorderSizePixel = 0, ZIndex = 147, ClipsDescendants = true
    })
    rounded(progress, 2)
    local fill = make("Frame", "YMPV5ProgressFill", progress, {
        Size = UDim2.fromScale(0, 1), BackgroundColor3 = accent(),
        BorderSizePixel = 0, ZIndex = 148
    })
    rounded(fill, 2)

    local toggle = make("TextButton", "YMPV5ToggleIsland", island, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -5, 0.5, 0),
        Size = UDim2.fromOffset(44, 44),
        BackgroundColor3 = MID,
        BorderSizePixel = 0,
        Text = "", AutoButtonColor = false,
        ZIndex = 152, ClipsDescendants = true
    })
    rounded(toggle, 22)
    local thumbnail = make("ImageLabel", "YMPV5Cover", toggle, {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
        Image = Musica.Image, ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 0.17, ZIndex = 153
    })
    rounded(thumbnail, 22)
    local darkness = make("Frame", "YMPV5CoverTint", toggle, {
        Size = UDim2.fromScale(1,1), BackgroundColor3 = BLACK,
        BackgroundTransparency = 0.44, ZIndex = 154
    })
    rounded(darkness, 22)
    local wave = {}
    for i = 1, 4 do
        local bar = make("Frame", "YMPV5Wave" .. i, toggle, {
            AnchorPoint = Vector2.new(0,0.5),
            Position = UDim2.new(0, 11 + (i - 1)*6, 0.5, 0),
            Size = UDim2.fromOffset(3, 7 + (i % 2)*5),
            BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 156
        })
        rounded(bar, 2)
        wave[i] = bar
    end
    local toggleRing = make("UIStroke", "YMPV5Ring", toggle, {
        Color = accent(), Thickness = 1.5,
        Transparency = 0.14,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })
    local isOpen = false
    local openTween = nil
    local suppressClick, wasDragged = false, false
    setOpen = function(value)
        if isOpen == value then return end
        isOpen = value
        if openTween then openTween:Cancel() end
        if isOpen then
            details.Visible = true
            details.BackgroundTransparency = 1
            outerCorner.CornerRadius = UDim.new(0, 25)
            openTween = tween(island, {Size = UDim2.fromOffset(278, 108)}, 0.35, Enum.EasingStyle.Back)
        else
            details.Visible = false
            outerCorner.CornerRadius = UDim.new(0, 27)
            openTween = tween(island, {Size = UDim2.fromOffset(54, 54)}, 0.30)
        end
        if keepVisible then keepVisible() end
    end
    toggle.MouseButton1Click:Connect(function()
        if suppressClick or wasDragged then
            wasDragged = false
            suppressClick = false
            return
        end
        setOpen(not isOpen)
    end)
    toggle.MouseEnter:Connect(function()
        tween(toggleRing, {Thickness = 2.5}, 0.2)
    end)
    toggle.MouseLeave:Connect(function()
        tween(toggleRing, {Thickness = 1.5}, 0.2)
    end)

    -- V5 movable dock: responsive coordinates, drag threshold to distinguish
    -- tapping from moving, pin lock, and persisted position across sessions.
    local UIS = game:GetService("UserInputService")
    local Http = game:GetService("HttpService")
    local STORAGE = "YouTube Music Player/Internal/IslandV5.json"
    local islandScale = make("UIScale", "YMPV5IslandScale", island, {Scale = 1})
    local pinned = false
    local savedX, savedY = nil, nil
    pcall(function()
        if isfile(STORAGE) then
            local data = Http:JSONDecode(readfile(STORAGE))
            if type(data) == "table" then
                if type(data.x) == "number" and data.x == data.x then savedX = math.clamp(data.x, 0, 1) end
                if type(data.y) == "number" and data.y == data.y then savedY = math.clamp(data.y, 0, 1) end
                pinned = data.pinned == true
            end
        end
    end)
    local pin = make("TextButton", "YMPV5PinDock", details, {
        Position = UDim2.fromOffset(164, 35), Size = UDim2.fromOffset(49, 18),
        Text = pinned and "SOLTAR" or "FIJAR", Font = Enum.Font.GothamBold,
        TextSize = 9, TextColor3 = WHITE, BackgroundColor3 = pinned and accent() or MID,
        ZIndex = 149, AutoButtonColor = false
    })
    rounded(pin, 7)
    byline.Size = UDim2.fromOffset(155, 20)
    local function viewport()
        local camera = workspace.CurrentCamera
        return camera and camera.ViewportSize or Vector2.new(960, 540)
    end
    local function metrics()
        local vp = viewport()
        local sizeScale = math.clamp((vp.X - 20) / 292, 0.76, 1)
        islandScale.Scale = sizeScale
        return vp, sizeScale
    end
    local function boundedPosition(right, top)
        local vp, sizeScale = metrics()
        local width = (isOpen and 278 or 54) * sizeScale
        local height = (isOpen and 108 or 54) * sizeScale
        local rightMax = math.max(width + 8, vp.X - 8)
        right = math.clamp(right, width + 8, rightMax)
        top = math.clamp(top, vp.Y < 320 and 12 or 30,
            math.max(vp.Y < 320 and 12 or 30, vp.Y - height - 8))
        return right, top, vp
    end
    local function applyPosition(right, top, remember)
        local vp
        right, top, vp = boundedPosition(right, top)
        island.Position = UDim2.fromOffset(right, top)
        if remember then
            savedX = math.clamp(right / math.max(vp.X, 1), 0, 1)
            savedY = math.clamp(top / math.max(vp.Y, 1), 0, 1)
        end
    end
    local function storeDock()
        pcall(function()
            local vp = viewport()
            local x = savedX or math.clamp(island.Position.X.Offset / math.max(vp.X, 1), 0, 1)
            local y = savedY or math.clamp(island.Position.Y.Offset / math.max(vp.Y, 1), 0, 1)
            writefile(STORAGE, Http:JSONEncode({version=5, x=x, y=y, pinned=pinned}))
        end)
    end
    local function updateDock()
        local vp = viewport()
        local right = savedX and savedX * vp.X or vp.X - 16
        local top = savedY and savedY * vp.Y or (vp.Y < 440 and 49 or 68)
        applyPosition(right, top, true)
    end
    keepVisible = function()
        local vp = viewport()
        local right = savedX and savedX * vp.X or vp.X - 16
        local top = savedY and savedY * vp.Y or (vp.Y < 440 and 49 or 68)
        applyPosition(right, top, true)
        storeDock()
    end
    local function setPinned(on)
        pinned = on == true
        pin.Text = pinned and "SOLTAR" or "FIJAR"
        pin.BackgroundColor3 = pinned and accent() or MID
        toggleRing.Thickness = pinned and 2.4 or 1.5
        island:SetAttribute("YMPV5Pinned", pinned)
        storeDock()
    end
    pin.MouseButton1Click:Connect(function() setPinned(not pinned) end)
    updateDock()
    setPinned(pinned)
    local camera = workspace.CurrentCamera
    if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateDock) end
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
        camera = workspace.CurrentCamera
        if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateDock) end
        updateDock()
    end)

    -- The large round cover doubles as a drag handle. A tap still opens/closes
    -- the island; dragging only moves it when not pinned. Mobile touch supported.
    local activeInput = nil
    local startPointer = nil
    local initialRight, initialTop = nil, nil
    toggle.InputBegan:Connect(function(input)
        if pinned then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and
            input.UserInputType ~= Enum.UserInputType.Touch then return end
        activeInput = input
        startPointer = input.Position
        initialRight = island.Position.X.Offset
        initialTop = island.Position.Y.Offset
        wasDragged = false
    end)
    UIS.InputChanged:Connect(function(input)
        if not activeInput or not startPointer or pinned then return end
        if activeInput.UserInputType == Enum.UserInputType.MouseButton1 then
            if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        elseif input ~= activeInput then
            return
        end
        local delta = input.Position - startPointer
        if delta.Magnitude > 7 then wasDragged = true end
        if wasDragged then
            applyPosition(initialRight + delta.X, initialTop + delta.Y, true)
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input ~= activeInput then return end
        if wasDragged then
            suppressClick = true
            storeDock()
            task.delay(0.28, function() suppressClick = false end)
        end
        activeInput = nil
        startPointer = nil
    end)
    getgenv().YMP_V5_ISLAND_RESET = function()
        pinned = false
        savedX, savedY = nil, nil
        updateDock()
        setPinned(false)
    end
    getgenv().YMP_V5_ISLAND_PIN = setPinned
    getgenv().YMP_V5_ISLAND_IS_PINNED = function() return pinned end

    local function cleanRich(raw)
        raw = tostring(raw or "")
        raw = raw:gsub("<[^>]*>", "")
        raw = raw:gsub("&amp;", "&"):gsub("&lt;", "<"):gsub("&gt;", ">")
        return raw
    end
    local function updateMusic()
        local playing = playerPlaying()
        updateOriginalPlayIcons(playing)
        buttons.play.Text = playing and "Ⅱ" or "▶"
        local raw = cleanRich(TituloMusica.Text)
        local first, second = raw:match("^([^\n]*)\n?(.*)$")
        local active = flag9 and v12 ~= nil
        if active and first and #first > 0 then
            title.Text = first
            byline.Text = (second and second ~= "") and second or (playing and "Reproduciendo" or "En pausa")
        else
            title.Text = "Tu música, a un toque"
            byline.Text = "⚡ FLUX MUSIC PLAYER"
        end
        if thumbnail.Image ~= Musica.Image then
            thumbnail.Image = Musica.Image
        end
        local fraction = 0
        if active then
            pcall(function()
                local duration = v12.TimeLength
                if duration and duration > 0 then
                    fraction = math.clamp(v12.TimePosition / duration, 0, 1)
                end
            end)
        end
        fill.Size = UDim2.fromScale(fraction, 1)
        local color = accent()
        if islandBorder.Color ~= color then islandBorder.Color = color end
        if toggleRing.Color ~= color then toggleRing.Color = color end
        if fill.BackgroundColor3 ~= color then fill.BackgroundColor3 = color end
        if pinned and pin.BackgroundColor3 ~= color then pin.BackgroundColor3 = color end
        local now = os.clock()
        for i, bar in ipairs(wave) do
            local h = playing and (9 + 12 * math.abs(math.sin(now * 5.8 + i * 1.17))) or 6
            bar.Size = UDim2.fromOffset(3, h)
        end
    end
    updateMusic()
    task.spawn(function()
        while screenGui and screenGui.Parent and island and island.Parent do
            local ok, err = pcall(updateMusic)
            if not ok then warn("[YMP V5] Estado de isla: " .. tostring(err)) end
            task.wait(isOpen and 0.16 or 0.32)
        end
    end)

    -- Updated version chips, preserving the V3 library data on disk.
    if TextoTitulo then TextoTitulo.Text = "⚡ FLUX MUSIC PLAYER" end
    local status = frame:FindFirstChild("YMPNextStatus")
    if status then status.Text = "● V5 ACTIVA  ·  ISLA DINÁMICA  /  PLAYLISTS EN ORDEN" end
    local badge = frame:FindFirstChild("YMPNextBadge")
    if badge then badge.Text = "STUDIO V5  •  8.5 CORE" end
    getgenv().YMP_V5_ISLAND = island
end)
if not okV5Island then
    warn("[YMP STUDIO V5] Island / control style failed: " .. tostring(errorV5Island))
end

--[[
  YMP STUDIO V5 · Quick-access redesign by Orcalero y Sadnes
  The two least-used top-level navigation slots are now "MIS LISTAS"
  and "CENTRO". Global Chat and Premium remain intact inside CENTRO.
  All existing search, playback, permission and subscription handlers remain.
]]
local okV5Hub, errV5Hub = pcall(function()
    local TS = game:GetService("TweenService")
    local LIGHT = Color3.fromRGB(238, 243, 251)
    local SUB = Color3.fromRGB(170, 183, 203)
    local DARK = Color3.fromRGB(19, 24, 38)
    local CARD = Color3.fromRGB(33, 40, 58)
    local theme = frame:FindFirstChild("YMPNextThemeButton")
    local function accent()
        return (theme and theme.Parent and theme.BackgroundColor3) or Color3.fromRGB(167, 110, 244)
    end
    local function ui(className, parent, name, props)
        local obj = Instance.new(className)
        obj.Name = name
        obj:SetAttribute("YMPNextSkin", true)
        for key, value in pairs(props or {}) do obj[key] = value end
        obj.Parent = parent
        return obj
    end
    local function corner(obj, radius)
        ui("UICorner", obj, "YMPV5Corner", {CornerRadius = UDim.new(0, radius)})
        return obj
    end
    local function actionEffect(btn)
        btn.MouseEnter:Connect(function()
            if btn.Parent then TS:Create(btn, TweenInfo.new(0.14), {BackgroundColor3 = accent():Lerp(CARD, 0.65)}):Play() end
        end)
        btn.MouseLeave:Connect(function()
            if btn.Parent then TS:Create(btn, TweenInfo.new(0.18), {BackgroundColor3 = CARD}):Play() end
        end)
    end

    -- Replace the unused shortcut SLOTS, not the underlying chat/premium pages.
    -- Original buttons are hidden so their old click connections cannot fire.
    local old5 = Botao5
    local old6 = Botao6
    old5.Visible = false
    old6.Visible = false
    local function navigation(name, label, icon, position)
        local b = corner(ui("TextButton", ScrollNave, name, {
            Position = UDim2.fromOffset(3, position),
            Size = UDim2.fromOffset(127, 36),
            BackgroundColor3 = DARK,
            Text = "", AutoButtonColor = false,
            ZIndex = 35
        }), 10)
        ui("TextLabel", b, "Icon", {
            BackgroundTransparency = 1, Size = UDim2.fromOffset(28, 36),
            Position = UDim2.fromOffset(5, 0), Text = icon,
            TextColor3 = LIGHT, TextSize = 17, Font = Enum.Font.GothamBold,
            ZIndex = 36
        })
        ui("TextLabel", b, "Name", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(34, 0),
            Size = UDim2.fromOffset(90, 36), Text = label,
            TextColor3 = LIGHT, TextSize = 11, Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 36
        })
        ui("UIStroke", b, "Border", {Thickness = 1, Color = Color3.fromRGB(58, 65, 85), Transparency = 0.2})
        return b
    end
    local listNav = navigation("YMPV5NavigationLists", "Mis listas", "≡", 3 + 4 * 41)
    local hubNav = navigation("YMPV5NavigationCenter", "Centro", "✦", 3 + 5 * 41)
    local shade = corner(ui("Frame", Tela6, "YMPV5QuickCenter", {
        Position = UDim2.fromOffset(0, 0), Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = DARK, BorderSizePixel = 0, ZIndex = 75,
        Visible = true, Active = true,
    }), 10)
    ui("TextLabel", shade, "Title", {
        Position = UDim2.fromOffset(9, 7), Size = UDim2.fromOffset(230, 25),
        BackgroundTransparency = 1, Text = "CENTRO DE CONTROL",
        TextSize = 14, Font = Enum.Font.GothamBold,
        TextColor3 = LIGHT, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 76
    })
    ui("TextLabel", shade, "Subtitle", {
        Position = UDim2.fromOffset(9, 31), Size = UDim2.fromOffset(230, 18),
        BackgroundTransparency = 1, Text = "Accede a todo sin perderte por menús",
        TextSize = 9, Font = Enum.Font.GothamMedium,
        TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 76
    })
    local scroll = ui("ScrollingFrame", shade, "YMPV5Actions", {
        Position = UDim2.fromOffset(7, 53), Size = UDim2.fromOffset(233, 187),
        BackgroundTransparency = 1, CanvasSize = UDim2.fromOffset(0, 240),
        ScrollBarThickness = 3, ScrollBarImageColor3 = accent(),
        ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 77,
    })
    local function short(label, sub, x, y, callback)
        local btn = corner(ui("TextButton", scroll, "YMPV5Action" .. tostring(x) .. "_" .. tostring(y), {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(109, 52),
            BackgroundColor3 = CARD, Text = "", AutoButtonColor = false, ZIndex = 78,
        }), 10)
        ui("TextLabel", btn, "Heading", {
            Position = UDim2.fromOffset(7, 5), Size = UDim2.fromOffset(96, 20),
            BackgroundTransparency = 1, Text = label,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
            TextColor3 = LIGHT, TextSize = 10, Font = Enum.Font.GothamBold,
            ZIndex = 79
        })
        ui("TextLabel", btn, "Hint", {
            Position = UDim2.fromOffset(7, 27), Size = UDim2.fromOffset(96, 16),
            BackgroundTransparency = 1, Text = sub,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
            TextColor3 = SUB, TextSize = 9, Font = Enum.Font.Gotham,
            ZIndex = 79
        })
        btn.MouseButton1Click:Connect(function()
            local ok, err = pcall(callback)
            if not ok then warn("[YMP V5] Centro: " .. tostring(err)) end
        end)
        actionEffect(btn)
        return btn
    end
    local back = corner(ui("TextButton", Tela6, "YMPV5ReturnToCenter", {
        Position = UDim2.fromOffset(159, 5), Size = UDim2.fromOffset(82, 25),
        BackgroundColor3 = CARD, Text = "← CENTRO",
        TextSize = 9, Font = Enum.Font.GothamBold,
        TextColor3 = LIGHT, ZIndex = 110, AutoButtonColor = false,
        Visible = false,
    }), 8)
    back.MouseButton1Click:Connect(function()
        back.Visible = false
        shade.Visible = true
    end)
    local function openLibrary()
        local fnOpen = getgenv().YMP_V5_OPEN_LIBRARY
        if type(fnOpen) == "function" then
            fnOpen()
        elseif type(fn3) == "function" then
            fn3("Listas", "El gestor de playlists no se ha cargado", 4)
        end
    end
    short("▶ Reproductor", "Volver a escuchar", 1, 0, function() Tela(2) end)
    short("≡ Mis listas", "Crear y ordenar", 119, 0, openLibrary)
    short("⌕ Buscar", "Añadir canciones", 1, 59, function()
        Tela(4)
    end)
    short("♥ Favoritas", "Tu selección", 119, 59, function()
        ToTab("Favoritos")
        Tela(2)
    end)
    short("✦ Colores", "Cambiar apariencia", 1, 118, function()
        local popup = frame:FindFirstChild("YMPNextThemePicker")
        if popup then popup.Visible = true end
    end)
    short("↺ Isla", "Restaurar posición", 119, 118, function()
        local reset = getgenv().YMP_V5_ISLAND_RESET
        if type(reset) == "function" then reset() end
        if type(fn3) == "function" then fn3("Isla restaurada", "Posición arriba a la derecha; modo libre", 3) end
    end)
    short("♫ Chat global", "Sección original", 1, 177, function()
        Tela(5)
    end)
    short("★ Premium", "Cuenta y ventajas", 119, 177, function()
        shade.Visible = false
        back.Visible = true
    end)

    -- Persistent navigational state: reopening CENTRO restores its shortcuts.
    -- The existing n=6 and all original premium children stay untouched.
    local function refreshNav()
        local active = (n == 6) and accent():Lerp(DARK, 0.54) or DARK
        hubNav.BackgroundColor3 = active
        listNav.BackgroundColor3 = DARK
        scroll.ScrollBarImageColor3 = accent()
    end
    local oldTela = Tela
    Tela = function(index)
        oldTela(index)
        if index == 6 then
            shade.Visible = true
            back.Visible = false
        end
        refreshNav()
    end
    listNav.MouseButton1Click:Connect(function()
        openLibrary()
        listNav.BackgroundColor3 = accent():Lerp(DARK, 0.58)
        task.delay(0.35, function() if listNav.Parent then listNav.BackgroundColor3 = DARK end end)
    end)
    hubNav.MouseButton1Click:Connect(function()
        if n ~= 6 then Tela(6) else
            shade.Visible = true
            back.Visible = false
            refreshNav()
        end
    end)
    refreshNav()
    if TextoTitulo then TextoTitulo.Text = "⚡ FLUX MUSIC PLAYER" end
    local status = frame:FindFirstChild("YMPNextStatus")
    if status then status.Text = "● V5  ·  ISLA MÓVIL + FIJACIÓN  /  CENTRO DE CONTROL" end
    local badge = frame:FindFirstChild("YMPNextBadge")
    if badge then badge.Text = "STUDIO V5  •  8.5 CORE" end
end)
if not okV5Hub then
    warn("[YMP STUDIO V5] Control center UI error: " .. tostring(errV5Hub))
end

-- V6 finishes the interface before showing the workspace to avoid V5 flicker.


--[[
  O|S STUDIOS // V5  ·  Final polish
  Orcalero × Sadnes
  Keeps all previous playback, saved playlists, Premium, chat and island logic.
  New features: compact navigation, RGB LIGHTS (visual only), real server progress,
  transparent download phases, monochrome open/close controls.
]]
local okOSFinal, errOSFinal = pcall(function()
    local TS = game:GetService("TweenService")
    local HTTP = game:GetService("HttpService")
    local WHITE = Color3.fromRGB(255, 255, 255)
    local BLACK = Color3.fromRGB(5, 7, 12)
    local PANEL = Color3.fromRGB(20, 25, 39)
    local INK = Color3.fromRGB(241, 246, 255)
    local SUB = Color3.fromRGB(171, 185, 207)
    local themeButton = frame:FindFirstChild("YMPNextThemeButton")
    local themePopup = frame:FindFirstChild("YMPNextThemePicker")
    local status = frame:FindFirstChild("YMPNextStatus")
    local badge = frame:FindFirstChild("YMPNextBadge")
    local island = screenGui:FindFirstChild("YMPV5DynamicIsland")
    local function accent()
        return (themeButton and themeButton.Parent and themeButton.BackgroundColor3) or Color3.fromRGB(160, 95, 249)
    end
    local function make(kind, parent, name, data)
        local ob = Instance.new(kind)
        ob.Name = name
        ob:SetAttribute("YMPNextSkin", true)
        for k, v in pairs(data or {}) do ob[k] = v end
        ob.Parent = parent
        return ob
    end
    local function corner(ob, r)
        local c = ob:FindFirstChildOfClass("UICorner")
        if not c then c = make("UICorner", ob, "OSV5Corner", {}) end
        c.CornerRadius = UDim.new(0, r)
        return ob
    end
    local function stroke(ob)
        return make("UIStroke", ob, "OSV5WhiteStroke", {
            Color = Color3.fromRGB(104, 114, 131), Thickness = 1.1,
            Transparency = 0.24, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
    end
    -- Final branding, with no feature/change log occupying the bottom bar.
    if TextoTitulo then
        TextoTitulo.Text = "⚡ FLUX MUSIC PLAYER"
        TextoTitulo.TextSize = 17
        TextoTitulo.TextColor3 = INK
        TextoTitulo.TextXAlignment = Enum.TextXAlignment.Left
    end
    if status then
        status.Text = "YouTube Music"
        status.Position = UDim2.fromOffset(17, 374)
        status.Size = UDim2.fromOffset(270, 23)
        status.TextColor3 = SUB
        status.TextSize = 11
        status.Font = Enum.Font.GothamMedium
        status.TextXAlignment = Enum.TextXAlignment.Left
    end
    if badge then
        badge.Text = "V5"
        badge.Position = UDim2.fromOffset(632, 374)
        badge.Size = UDim2.fromOffset(61, 23)
        badge.BackgroundTransparency = 1
        badge.TextColor3 = SUB
        badge.TextSize = 12
        badge.TextXAlignment = Enum.TextXAlignment.Right
    end

    -- Black on white open/close actions; original click callbacks remain unchanged.
    local function monoAction(btn, symbol, labelSize)
        if not btn or not btn:IsA("GuiButton") then return end
        btn.BackgroundColor3 = BLACK
        btn.BackgroundTransparency = 0
        btn.AutoButtonColor = false
        if btn:IsA("ImageButton") then btn.ImageTransparency = 1 end
        corner(btn, 12)
        stroke(btn)
        local mark = make("TextLabel", btn, "OSV5WhiteSymbol", {
            Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, Active = false,
            Text = symbol, TextColor3 = WHITE, TextSize = labelSize or 24,
            Font = Enum.Font.GothamBold, TextScaled = false,
            ZIndex = btn.ZIndex + 2,
        })
        -- V2's palette may recolor the original buttons after changing themes.
        btn:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
            if btn.Parent and btn.BackgroundColor3 ~= BLACK then btn.BackgroundColor3 = BLACK end
        end)
        btn:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
            if btn.Parent and btn.BackgroundTransparency ~= 0 then btn.BackgroundTransparency = 0 end
        end)
        if btn:IsA("ImageButton") then
            btn:GetPropertyChangedSignal("ImageTransparency"):Connect(function()
                if btn.Parent and btn.ImageTransparency ~= 1 then btn.ImageTransparency = 1 end
            end)
        end
        return mark
    end
    local mainOpenSymbol = monoAction(imageButton, "♫", 28)
    monoAction(BotaoFechar, "×", 25)
    monoAction(FecharMini, "×", 20)
    monoAction(TelaCheia, "□", 20)
    if X then X.ImageTransparency = 1 end
    if mainOpenSymbol then
        local function refreshOpenSymbol()
            mainOpenSymbol.Text = frame.Visible and "−" or "♫"
        end
        refreshOpenSymbol()
        frame:GetPropertyChangedSignal("Visible"):Connect(refreshOpenSymbol)
    end
    if island then
        local open = island:FindFirstChild("YMPV5ExpandedControls")
        local openMain = open and open:FindFirstChild("YMPV5OpenPlayer")
        if openMain then
            openMain.BackgroundColor3 = BLACK
            openMain.TextColor3 = WHITE
            openMain.Text = "ABRIR ↗"
            corner(openMain, 7)
        end
    end

    -- Compact the side playlist while retaining every existing tab and command.
    local holder = ScrollTodos and ScrollTodos.Parent
    local categoryOrder = Playlist:FindFirstChild("YMPV3LibraryOrder")
    local tabs = {
        Playlist:FindFirstChild("YMPV3TabAll"),
        Playlist:FindFirstChild("YMPV3TabMusic"),
        Playlist:FindFirstChild("YMPV3TabFav"),
        Playlist:FindFirstChild("YMPV3TabFind"),
    }
    if holder then
        holder.Position = UDim2.fromOffset(8, 100)
        holder.Size = UDim2.fromOffset(214, 148)
    end
    local launch = Playlist:FindFirstChild("YMPV3PlayCategory")
    local lists = Playlist:FindFirstChild("YMPV3ListsButton")
    if launch then launch.Position = UDim2.fromOffset(8, 44); launch.Size = UDim2.fromOffset(103, 27) end
    if lists then lists.Position = UDim2.fromOffset(117, 44); lists.Size = UDim2.fromOffset(105, 27) end
    local tabX, tabW = {8, 62, 129, 181}, {49, 62, 47, 41}
    for i, btn in ipairs(tabs) do
        if btn then
            btn.Position = UDim2.fromOffset(tabX[i], 73)
            btn.Size = UDim2.fromOffset(tabW[i], 23)
        end
    end
    if NomePlayL then
        NomePlayL.TextSize = 11
        NomePlayL.TextTruncate = Enum.TextTruncate.AtEnd
    end
    if categoryOrder then categoryOrder.TextSize = 10 end
    -- Promote the ordered library manager as the easiest entry point for lists.
    if lists then lists.Text = "≡ PLAYLISTS" end

    -- RGB LIGHTS: intentionally independent from the saved manual theme.
    -- Only glows/light-bars move, avoiding heavy palette repaints and disk writes.
    local RGB_PATH = "YouTube Music Player/Internal/RGBLightsV5.json"
    local rgbEnabled = false
    pcall(function()
        if isfile(RGB_PATH) then
            local cfg = HTTP:JSONDecode(readfile(RGB_PATH))
            rgbEnabled = type(cfg) == "table" and cfg.enabled == true
        end
    end)
    local rgbButton, rgbHub, rgbGlow
    if themePopup then
        themePopup.Size = UDim2.fromOffset(294, 307)
        local originalNote = themePopup:FindFirstChild("YMPNextColorNote")
        if originalNote then
            originalNote.Position = UDim2.fromOffset(14, 283)
            originalNote.Text = "RGB anima las luces, no modifica tu color guardado"
            originalNote.TextSize = 9
        end
        rgbButton = corner(make("TextButton", themePopup, "OSV5RGBLights", {
            Position = UDim2.fromOffset(14, 234), Size = UDim2.fromOffset(266, 39),
            BackgroundColor3 = BLACK, Text = "✦  RGB LIGHTS  ·  OFF",
            TextColor3 = WHITE, TextSize = 12,
            Font = Enum.Font.GothamBold, AutoButtonColor = false,
            ZIndex = 49,
        }), 11)
        stroke(rgbButton)
    end
    local lbar = frame:FindFirstChild("YMPNextLightbar")
    local lightGradient = lbar and lbar:FindFirstChildOfClass("UIGradient")
    local glows = {}
    for _, base in ipairs({frame, Playlist, Navegacao, island}) do
        if base then
            local halo = make("UIStroke", base, "OSV5RGBHalo", {
                Color = accent(), Thickness = base == frame and 2 or 1.6,
                Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            })
            glows[#glows+1] = halo
        end
    end
    if island then
        rgbGlow = island:FindFirstChild("OSV5RGBHalo")
    end
    local function saveRGB()
        pcall(function()
            writefile(RGB_PATH, HTTP:JSONEncode({enabled = rgbEnabled}))
        end)
    end
    local function updateLabels()
        if rgbButton then
            rgbButton.Text = rgbEnabled and "✦  RGB LIGHTS  ·  ON" or "✦  RGB LIGHTS  ·  OFF"
        end
        if rgbHub then
            rgbHub.Text = rgbEnabled and "✦  RGB LIGHTS  ● ON" or "✦  ACTIVAR LUCES RGB"
        end
    end
    local function setRGB(value)
        rgbEnabled = value == true
        saveRGB()
        updateLabels()
        if not rgbEnabled then
            for _, glow in ipairs(glows) do glow.Transparency = 1 end
            if lightGradient then
                local color = accent()
                lightGradient.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, color:Lerp(WHITE, 0.30)),
                    ColorSequenceKeypoint.new(0.55, color),
                    ColorSequenceKeypoint.new(1, color:Lerp(BLACK, 0.55)),
                })
            end
            for i=1,6 do
                local bar = frame:FindFirstChild("YMPNextWave" .. i)
                if bar then bar.BackgroundColor3 = accent() end
            end
        end
    end
    local function toggleRGB() setRGB(not rgbEnabled) end
    if rgbButton then rgbButton.MouseButton1Click:Connect(toggleRGB) end
    local center = Tela6 and Tela6:FindFirstChild("YMPV5QuickCenter")
    local actionScroll = center and center:FindFirstChild("YMPV5Actions")
    if actionScroll then
        actionScroll.CanvasSize = UDim2.fromOffset(0, 292)
        rgbHub = corner(make("TextButton", actionScroll, "OSV5RGBQuickToggle", {
            Position = UDim2.fromOffset(1, 237), Size = UDim2.fromOffset(227, 40),
            BackgroundColor3 = BLACK, Text = "✦  ACTIVAR LUCES RGB",
            TextColor3 = WHITE, TextSize = 11,
            Font = Enum.Font.GothamBold, AutoButtonColor = false, ZIndex = 80,
        }), 10)
        stroke(rgbHub)
        rgbHub.MouseButton1Click:Connect(toggleRGB)
    end
    updateLabels()
    getgenv().O_S_V5_SET_RGB = setRGB
    task.spawn(function()
        local tickHue = 0
        while screenGui and screenGui.Parent do
            if rgbEnabled then
                tickHue = (tickHue + 0.005) % 1
                local a = Color3.fromHSV(tickHue, 0.90, 1)
                local b = Color3.fromHSV((tickHue + 0.34) % 1, 0.88, 1)
                local c = Color3.fromHSV((tickHue + 0.68) % 1, 0.88, 1)
                if lightGradient and lightGradient.Parent then
                    lightGradient.Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, a),
                        ColorSequenceKeypoint.new(0.5, b),
                        ColorSequenceKeypoint.new(1, c),
                    })
                end
                for i, glow in ipairs(glows) do
                    if glow.Parent then
                        glow.Color = i % 3 == 0 and b or (i % 3 == 1 and a or c)
                        glow.Transparency = 0.22
                    end
                end
                for i=1,6 do
                    local bar = frame:FindFirstChild("YMPNextWave" .. i)
                    if bar and bar.Parent then
                        bar.BackgroundColor3 = Color3.fromHSV((tickHue + (i-1) / 6) % 1, 0.8, 1)
                    end
                end
                if rgbButton and rgbButton.Parent then
                    rgbButton.BackgroundColor3 = a:Lerp(BLACK, 0.57)
                end
                if rgbHub and rgbHub.Parent then
                    rgbHub.BackgroundColor3 = c:Lerp(BLACK, 0.65)
                end
            else
                if rgbButton and rgbButton.Parent then rgbButton.BackgroundColor3 = BLACK end
                if rgbHub and rgbHub.Parent then rgbHub.BackgroundColor3 = BLACK end
            end
            task.wait(rgbEnabled and 0.12 or 0.6)
        end
    end)

    -- Download progress: the original API polls 0..1000 server progress.
    -- Transfer through HttpGet is a single blocking call, so NO invented ETA or byte %.
    local dock = corner(make("Frame", screenGui, "OSV5DownloadDock", {
        AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -13),
        Size = UDim2.fromOffset(280, 70),
        BackgroundColor3 = BLACK, BackgroundTransparency = 0.04,
        Visible = false, ZIndex = 205,
    }), 15)
    stroke(dock)
    local info = make("TextLabel", dock, "OSV5DownloadTitle", {
        Position = UDim2.fromOffset(11, 6), Size = UDim2.fromOffset(193, 19),
        BackgroundTransparency = 1, Text = "DESCARGA EN CURSO",
        TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left,
        TextSize = 11, Font = Enum.Font.GothamBold, ZIndex = 206,
    })
    local percent = make("TextLabel", dock, "OSV5DownloadPercent", {
        Position = UDim2.fromOffset(210, 6), Size = UDim2.fromOffset(59, 19),
        BackgroundTransparency = 1, Text = "···",
        TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Right,
        TextSize = 11, Font = Enum.Font.GothamBold, ZIndex = 206,
    })
    local desc = make("TextLabel", dock, "OSV5DownloadDescription", {
        Position = UDim2.fromOffset(11, 27), Size = UDim2.fromOffset(258, 15),
        BackgroundTransparency = 1, Text = "Preparando archivo",
        TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextSize = 10, Font = Enum.Font.GothamMedium, ZIndex = 206,
    })
    local track = corner(make("Frame", dock, "OSV5DownloadTrack", {
        Position = UDim2.fromOffset(11, 50), Size = UDim2.fromOffset(257, 5),
        BackgroundColor3 = PANEL, BorderSizePixel = 0,
        ClipsDescendants = true, ZIndex = 206,
    }), 3)
    local fill = corner(make("Frame", track, "OSV5DownloadFill", {
        Size = UDim2.fromScale(0, 1), BackgroundColor3 = accent(),
        BorderSizePixel = 0, ZIndex = 207,
    }), 3)
    local small = make("TextLabel", dock, "OSV5DownloadTimer", {
        Position = UDim2.fromOffset(11, 56), Size = UDim2.fromOffset(253, 12),
        BackgroundTransparency = 1, Text = "",
        TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Right,
        TextSize = 8, Font = Enum.Font.Gotham, ZIndex = 206,
    })
    local startedAt, phase, serial = 0, "idle", 0
    local function report(which, number, message)
        if not dock.Parent then return end
        if which == "start" then
            startedAt = os.clock()
            serial += 1
        elseif startedAt <= 0 then
            startedAt = os.clock()
        end
        phase = which
        dock.Visible = true
        desc.Text = message or "Procesando"
        fill.BackgroundColor3 = accent()
        if which == "server" and tonumber(number) then
            local numberPercent = math.clamp(math.floor(tonumber(number) / 10 + 0.5), 0, 100)
            percent.Text = tostring(numberPercent) .. "%"
            TS:Create(fill, TweenInfo.new(0.24, Enum.EasingStyle.Quad), {
                Size = UDim2.fromScale(numberPercent / 100, 1)
            }):Play()
            info.Text = "PREPARACIÓN SERVIDOR"
        elseif which == "transfer" then
            info.Text = "DESCARGANDO ARCHIVO"
            percent.Text = "···"
            -- Server is already 100%, but whole-file transfer is NOT measurable.
            fill.Size = UDim2.fromScale(0.6, 1)
        elseif which == "save" then
            info.Text = "GUARDANDO ARCHIVO"
            percent.Text = "···"
        elseif which == "done" then
            info.Text = "DESCARGA COMPLETA  ✓"
            percent.Text = "LISTO"
            fill.Size = UDim2.fromScale(1, 1)
            local this = serial
            task.delay(4.5, function()
                if serial == this and phase == "done" and dock.Parent then dock.Visible = false end
            end)
        elseif which == "error" then
            info.Text = "DESCARGA INTERRUMPIDA"
            percent.Text = "ERROR"
            fill.Size = UDim2.fromScale(0, 1)
            local this = serial
            task.delay(6, function()
                if serial == this and phase == "error" and dock.Parent then dock.Visible = false end
            end)
        else
            info.Text = "PREPARANDO DESCARGA"
            percent.Text = "···"
            fill.Size = UDim2.fromScale(0, 1)
        end
    end
    getgenv().YMP_V5_DL_UPDATE = report
    task.spawn(function()
        while dock.Parent do
            if dock.Visible and startedAt > 0 and phase ~= "done" and phase ~= "error" then
                local elapsed = math.floor(math.max(0, os.clock() - startedAt))
                small.Text = string.format("Transcurrido %02d:%02d  ·  sin ETA", math.floor(elapsed / 60), elapsed % 60)
            end
            task.wait(0.7)
        end
    end)
    -- Shared download GUI won't conceal the progress or island at mobile sizes.
    local progressScale = make("UIScale", dock, "OSV5DownloadScale", {Scale = 1})
    local function adaptDock()
        local camera = workspace.CurrentCamera
        local vp = camera and camera.ViewportSize or Vector2.new(960, 540)
        progressScale.Scale = math.clamp((vp.X - 20) / 290, 0.70, 1)
    end
    adaptDock()
    if workspace.CurrentCamera then
        workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(adaptDock)
    end
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(adaptDock)
end)
if not okOSFinal then
    warn("[FLUX MUSIC PLAYER] Error aplicando acabado final: " .. tostring(errOSFinal))
end

--[[
   ================================================================
   O|S STUDIOS // V6    ·    INTERFACE REWORK
   Orcalero × Sadnes
   UI-only update atop the full V5 Final media/player code.
   The original callbacks, storage, premium validation, playlists,
   sound safety confirmation, RGB effects and draggable island stay.

   V6: six horizontally arranged tabs, much wider media library,
   single-column quick-action center, compact song rows, clearer
   navigation state, contextual now-playing shortcut, responsive scale.
   ================================================================
]]
local okOSV6, errOSV6 = pcall(function()
    local TS = game:GetService("TweenService")
    local UIS = game:GetService("UserInputService")
    local WHITE = Color3.fromRGB(246, 249, 255)
    local MUTED = Color3.fromRGB(166, 181, 202)
    local BASE = Color3.fromRGB(9, 12, 22)
    local PANEL = Color3.fromRGB(19, 25, 40)
    local CARD = Color3.fromRGB(29, 36, 56)
    local EDGE = Color3.fromRGB(58, 69, 92)
    local BLACK = Color3.fromRGB(6, 9, 16)
    local theme = frame:FindFirstChild("YMPNextThemeButton")
    local fx = frame:FindFirstChild("YMPNextMotionButton")
    local picker = frame:FindFirstChild("YMPNextThemePicker")
    local status = frame:FindFirstChild("YMPNextStatus")
    local versionLabel = frame:FindFirstChild("YMPNextBadge")
    local contentPlate = frame:FindFirstChild("YMPNextContentPlate")
    local navUnderline = Navegacao:FindFirstChild("YMPNextTabMarker")
    local libraryShade = frame:FindFirstChild("YMPV3LibraryShade")
    local island = screenGui:FindFirstChild("YMPV5DynamicIsland")

    local function accent()
        return theme and theme.Parent and theme.BackgroundColor3 or Color3.fromRGB(171, 112, 249)
    end
    local function setcorner(gui, radius)
        if not gui then return end
        local corner = gui:FindFirstChildOfClass("UICorner")
        if not corner then
            corner = Instance.new("UICorner")
            corner.Parent = gui
        end
        corner.CornerRadius = UDim.new(0, radius)
    end
    local function create(kind, name, parent, props)
        local item = Instance.new(kind)
        item.Name = name
        item:SetAttribute("YMPNextSkin", true)
        for key, value in pairs(props or {}) do
            item[key] = value
        end
        item.Parent = parent
        return item
    end
    local function animate(gui, goal, duration)
        if not gui or not gui.Parent then return end
        local t = TS:Create(gui, TweenInfo.new(duration or 0.20,
            Enum.EasingStyle.Quint, Enum.EasingDirection.Out), goal)
        t:Play()
        return t
    end
    local function outline(gui, c, thickness)
        if not gui then return end
        local border = gui:FindFirstChild("OSV6Outline")
        if not border then
            border = create("UIStroke", "OSV6Outline", gui, {
                Color = c or EDGE, Thickness = thickness or 1,
                Transparency = 0.27, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            })
        end
        return border
    end

    -- 1 / A modern horizontal dock. Buttons are the ORIGINAL active tabs;
    -- "Mis listas" and "Centro" are the V5 shortcuts with working handlers.
    frame.Size = UDim2.fromOffset(790, 465)
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.Position = UDim2.fromScale(0.5, 0.5)
    frame.BackgroundColor3 = BASE
    setcorner(frame, 21)
    TextoTitulo.Text = "⚡ FLUX MUSIC PLAYER"
    TextoTitulo.Position = UDim2.fromOffset(0, 1)
    TextoTitulo.Size = UDim2.fromOffset(294, 35)
    TextoTitulo.TextSize = 19
    TextoTitulo.TextColor3 = WHITE
    TextoTitulo.Font = Enum.Font.GothamBold
    TextoTitulo.TextXAlignment = Enum.TextXAlignment.Left
    Titulo.Position = UDim2.fromOffset(60, 8)
    Titulo.Size = UDim2.fromOffset(320, 38)
    Titulo.BackgroundTransparency = 1
    Mutar.Position = UDim2.fromOffset(15, 13)
    Mutar.Size = UDim2.fromOffset(34, 34)
    BotaoFechar.Position = UDim2.fromOffset(743, 13)
    BotaoFechar.Size = UDim2.fromOffset(33, 33)
    if theme then
        theme.Position = UDim2.fromOffset(556, 12)
        theme.Size = UDim2.fromOffset(91, 35)
        theme.Text = "✦ COLOR"
        theme.TextSize = 11
    end
    if fx then
        fx.Position = UDim2.fromOffset(655, 12)
        fx.Size = UDim2.fromOffset(77, 35)
    end
    if picker then picker.Position = UDim2.fromOffset(398, 53) end
    local lightbar = frame:FindFirstChild("YMPNextLightbar")
    if lightbar then
        lightbar.Position = UDim2.fromOffset(14, 56)
        lightbar.Size = UDim2.fromOffset(762, 3)
    end
    for i = 1, 6 do
        local bar = frame:FindFirstChild("YMPNextWave" .. i)
        if bar then bar.Position = UDim2.fromOffset(494 + i * 8, 29) end
    end

    Navegacao.Position = UDim2.fromOffset(14, 66)
    Navegacao.Size = UDim2.fromOffset(762, 48)
    Navegacao.BackgroundColor3 = PANEL
    setcorner(Navegacao, 14)
    if TituloNave then TituloNave.Visible = false end
    if navUnderline then navUnderline.Visible = false end
    for _, child in ipairs(Navegacao:GetChildren()) do
        if child:IsA("Frame") and child ~= ScrollNave.Parent and
            child.Size.Y.Offset <= 3 then
            child.Visible = false
        end
    end
    local navHolder = ScrollNave.Parent
    navHolder.Position = UDim2.fromOffset(6, 5)
    navHolder.Size = UDim2.fromOffset(750, 38)
    ScrollNave.Position = UDim2.fromOffset(0, 0)
    ScrollNave.Size = UDim2.fromScale(1, 1)
    ScrollNave.CanvasSize = UDim2.fromOffset(0, 0)
    ScrollNave.ScrollBarThickness = 0
    ScrollNave.ScrollingDirection = Enum.ScrollingDirection.X
    ScrollNave.ClipsDescendants = true

    local navs = {
        Botao1, Botao2, Botao3, Botao4,
        ScrollNave:FindFirstChild("YMPV5NavigationLists"),
        ScrollNave:FindFirstChild("YMPV5NavigationCenter"),
    }
    local names = {"INICIO", "REPRODUCTOR", "SONIDO", "EXPLORAR", "MIS LISTAS", "CENTRO"}
    local pads = {7, 130, 253, 376, 499, 622}
    local fillSelected = accent():Lerp(PANEL, 0.72)
    for i, button in ipairs(navs) do
        if button then
            button.Visible = true
            button.Position = UDim2.fromOffset(pads[i], 1)
            button.Size = UDim2.fromOffset(116, 35)
            button.BackgroundColor3 = (i == 1) and fillSelected or CARD
            button.BackgroundTransparency = 0
            button.AutoButtonColor = false
            setcorner(button, 10)
            outline(button, EDGE, 1)
            local oldLabel = button:FindFirstChildWhichIsA("TextLabel")
            local nameLabel = button:FindFirstChild("Name")
            if nameLabel and nameLabel:IsA("TextLabel") then oldLabel = nameLabel end
            if oldLabel then
                oldLabel.Text = names[i]
                oldLabel.TextSize = 10
                oldLabel.TextScaled = false
                oldLabel.Font = Enum.Font.GothamSemibold
                oldLabel.TextColor3 = WHITE
                oldLabel.TextXAlignment = Enum.TextXAlignment.Left
                oldLabel.Position = UDim2.fromOffset(34, 0)
                oldLabel.Size = UDim2.fromOffset(79, 35)
            end
            local picture = button:FindFirstChildWhichIsA("ImageLabel") or button:FindFirstChild("Icon")
            if picture then
                picture.Position = UDim2.fromOffset(7, 7)
                picture.Size = UDim2.fromOffset(21, 21)
                if picture:IsA("ImageLabel") then picture.BackgroundTransparency = 1 end
                if picture:IsA("TextLabel") then picture.TextSize = 17 end
            end
            button.MouseEnter:Connect(function()
                if button.Parent then animate(button, {BackgroundColor3 = accent():Lerp(CARD, 0.70)}, 0.18) end
            end)
        end
    end
    if Botao5 then Botao5.Visible = false end
    if Botao6 then Botao6.Visible = false end

    local function paintNavigation()
        local page = tonumber(n) or 1
        local current = page >= 5 and 6 or page
        if libraryShade and libraryShade.Visible then current = 5 end
        for i, button in ipairs(navs) do
            if button and button.Parent then
                local active = i == current
                button.BackgroundColor3 = active and accent():Lerp(PANEL, 0.63) or CARD
                local border = button:FindFirstChild("OSV6Outline")
                if border then border.Color = active and accent() or EDGE end
            end
        end
    end
    -- V2's old page-switch animation still targets its original 708px grid.
    -- Redirect the animation to V6 so visiting another tab cannot shift the
    -- content panel off-screen. This preserves the original page callbacks.
    local previousTela = Tela
    local newPagePosition = UDim2.fromOffset(43, 134)
    Tela = function(index)
        previousTela(index)
        local active = ({Tela1, Tela2, Tela3, Tela4, Tela5, Tela6})[n]
        if active and active.Parent then
            animate(active, {Position = newPagePosition}, 0.14)
        end
        task.defer(paintNavigation)
    end
    for _, button in ipairs(navs) do
        if button then button.MouseButton1Click:Connect(function()
            task.defer(paintNavigation)
        end) end
    end
    if libraryShade then
        libraryShade:GetPropertyChangedSignal("Visible"):Connect(function()
            task.defer(paintNavigation)
        end)
    end

    -- 2 / Main workspace: spacious content panel + a much wider library.
    if contentPlate then
        contentPlate.Position = UDim2.fromOffset(14, 123)
        contentPlate.Size = UDim2.fromOffset(343, 304)
        contentPlate.BackgroundColor3 = PANEL
        setcorner(contentPlate, 16)
    end
    local pages = {Tela1, Tela2, Tela3, Tela4, Tela5, Tela6}
    for _, page in ipairs(pages) do
        if page then
            page.Position = UDim2.fromOffset(43, 134)
            page.Size = UDim2.fromOffset(247, 251)
            local zoom = page:FindFirstChild("YMPNextPageZoom")
            if zoom then zoom.Scale = 1.12 end
        end
    end
    -- Horizontal light at the edge of the working panel (pure decoration).
    if contentPlate then
        local trim = create("Frame", "OSV6ContentTrim", contentPlate, {
            Position = UDim2.fromOffset(332, 16),
            Size = UDim2.fromOffset(3, 44),
            BorderSizePixel = 0,
            BackgroundColor3 = accent(),
            BackgroundTransparency = 0.16,
            ZIndex = 2,
        })
        setcorner(trim, 3)
    end
    if Welcome then
        setcorner(Welcome, 14)
        local grad = Welcome:FindFirstChild("OSV6WelcomeGradient") or create("UIGradient", "OSV6WelcomeGradient", Welcome, {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(36, 43, 67)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 26, 44))
            }), Rotation = 35,
        })
    end
    if Dev then setcorner(Dev, 13) end
    if Social then setcorner(Social, 13) end

    Playlist.Position = UDim2.fromOffset(366, 123)
    Playlist.Size = UDim2.fromOffset(410, 304)
    Playlist.BackgroundColor3 = PANEL
    setcorner(Playlist, 16)
    TituloPlayL.Position = UDim2.fromOffset(10, 10)
    TituloPlayL.Size = UDim2.fromOffset(390, 38)
    TituloPlayL.BackgroundColor3 = CARD
    setcorner(TituloPlayL, 12)
    FotoPlayL.Position = UDim2.fromOffset(6, 8)
    FotoPlayL.Size = UDim2.fromOffset(22, 22)
    NomePlayL.Position = UDim2.fromOffset(36, 0)
    NomePlayL.Size = UDim2.fromOffset(280, 38)
    NomePlayL.TextSize = 12
    NomePlayL.Font = Enum.Font.GothamBold
    NomePlayL.TextColor3 = WHITE
    NomePlayL.TextTruncate = Enum.TextTruncate.AtEnd
    local sort = Playlist:FindFirstChild("YMPV3LibraryOrder")
    if sort then
        sort.Position = UDim2.fromOffset(340, 14)
        sort.Size = UDim2.fromOffset(56, 30)
        sort.TextSize = 11
        setcorner(sort, 9)
    end
    local playAll = Playlist:FindFirstChild("YMPV3PlayCategory")
    local openLists = Playlist:FindFirstChild("YMPV3ListsButton")
    if playAll then
        playAll.Position = UDim2.fromOffset(10, 55)
        playAll.Size = UDim2.fromOffset(191, 34)
        playAll.Text = "▶  REPRODUCIR EN ORDEN"
        playAll.TextSize = 11
        setcorner(playAll, 11)
    end
    if openLists then
        openLists.Position = UDim2.fromOffset(207, 55)
        openLists.Size = UDim2.fromOffset(193, 34)
        openLists.Text = "≡  MIS PLAYLISTS"
        openLists.TextSize = 11
        setcorner(openLists, 11)
    end
    local tabs = {
        Playlist:FindFirstChild("YMPV3TabAll"),
        Playlist:FindFirstChild("YMPV3TabMusic"),
        Playlist:FindFirstChild("YMPV3TabFav"),
        Playlist:FindFirstChild("YMPV3TabFind"),
    }
    local positions = {10, 109, 211, 311}
    local widths = {94, 96, 95, 89}
    local titles = {"TODAS", "MÚSICA", "♥ FAVORITAS", "⌕ BUSCAR"}
    for i, btn in ipairs(tabs) do
        if btn then
            btn.Position = UDim2.fromOffset(positions[i], 96)
            btn.Size = UDim2.fromOffset(widths[i], 28)
            btn.Text = titles[i]
            btn.TextSize = 10
            setcorner(btn, 9)
        end
    end
    local holder = ScrollTodos.Parent
    holder.Position = UDim2.fromOffset(10, 131)
    holder.Size = UDim2.fromOffset(390, 135)
    -- These tabs still provide videos, Roblox IDs and local files when swiped.
    EsquerdaPL.Position = UDim2.fromOffset(10, 270)
    EsquerdaPL.Size = UDim2.fromOffset(31, 27)
    FrameAbaPL.Position = UDim2.fromOffset(48, 270)
    FrameAbaPL.Size = UDim2.fromOffset(314, 27)
    DireitaPL.Position = UDim2.fromOffset(369, 270)
    DireitaPL.Size = UDim2.fromOffset(31, 27)
    setcorner(FrameAbaPL, 9)
    for _, empty in ipairs({Vazio, VazioLocal, AguardandoPL, SemResultadoPL}) do
        if empty then
            empty.Position = UDim2.fromOffset(161, 166)
            empty.Size = UDim2.fromOffset(55, 55)
        end
    end
    ErroPL.Position = UDim2.fromOffset(58, 219)
    ErroPL.Size = UDim2.fromOffset(294, 35)

    -- Real media rows were just 130px wide in the old interface; the heart
    -- and delete controls ended off-screen. Give each item the full width.
    local scrollsV6 = {ScrollTodos, ScrollMusicas, ScrollVideos,
        ScrollRoblox, ScrollFav, ScrollLocal, ScrollPesquisa}
    local function resizeSongRow(row)
        if not row or not row:IsA("ImageButton") or not row.Parent then return end
        if not row:FindFirstChild("tag") then return end
        local w = math.max(245, holder.Size.X.Offset - 78)
        row.Size = UDim2.fromOffset(w, 36)
        setcorner(row, 9)
        local tag = row:FindFirstChild("tag")
        if tag and tag:IsA("TextLabel") then
            tag.Position = UDim2.fromOffset(42, 0)
            tag.Size = UDim2.new(1, -46, 1, 0)
            tag.TextSize = 11
            tag.Font = Enum.Font.GothamSemibold
            tag.TextXAlignment = Enum.TextXAlignment.Left
        end
        local icons = {}
        for _, child in ipairs(row:GetChildren()) do
            if child:IsA("ImageButton") then table.insert(icons, child) end
            if child:IsA("ImageLabel") then
                child.Position = UDim2.fromOffset(1, 2)
                child.Size = UDim2.fromOffset(32, 32)
                child.BackgroundTransparency = 1
                setcorner(child, 8)
            end
        end
        for i, btn in ipairs(icons) do
            if i <= 2 then
                btn.Position = UDim2.new(1, i == 1 and 4 or 39, 0, 2)
                btn.Size = UDim2.fromOffset(31, 32)
                btn.BackgroundColor3 = BLACK
                setcorner(btn, 8)
            end
        end
    end
    local originalArrange = OrganizarSF
    OrganizarSF = function(scroll)
        if scroll then
            for _, row in ipairs(scroll:GetChildren()) do resizeSongRow(row) end
        end
        return originalArrange(scroll)
    end
    for _, scroll in ipairs(scrollsV6) do
        scroll.Size = UDim2.fromScale(1, 1)
        scroll.ScrollBarThickness = 4
        scroll.ScrollBarImageColor3 = accent()
        scroll.ScrollingDirection = Enum.ScrollingDirection.Y
        scroll.CanvasSize = UDim2.fromOffset(0, scroll.CanvasSize.Y.Offset)
        scroll.ChildAdded:Connect(function(row)
            task.defer(function()
                if row.Parent == scroll then
                    resizeSongRow(row)
                    OrganizarSF(scroll)
                end
            end)
        end)
        for _, row in ipairs(scroll:GetChildren()) do resizeSongRow(row) end
        OrganizarSF(scroll)
    end

    -- 3 / A proper one-column control center: each action has a large tap zone.
    local center = Tela6:FindFirstChild("YMPV5QuickCenter")
    local actionScroll = center and center:FindFirstChild("YMPV5Actions")
    if center and actionScroll then
        center.BackgroundColor3 = BASE
        setcorner(center, 13)
        local title = center:FindFirstChild("Title")
        if title then
            title.Text = "CENTRO · ACCESOS RÁPIDOS"
            title.TextSize = 13
        end
        local subtitle = center:FindFirstChild("Subtitle")
        if subtitle then subtitle.Text = "Todo organizado y a un toque" end
        actionScroll.Position = UDim2.fromOffset(8, 52)
        actionScroll.Size = UDim2.fromOffset(230, 194)
        local actions = {}
        for _, child in ipairs(actionScroll:GetChildren()) do
            if child:IsA("TextButton") and child.Name:match("^YMPV5Action") then
                table.insert(actions, child)
            end
        end
        table.sort(actions, function(a, b)
            local ay = a.Position.Y.Offset
            local by = b.Position.Y.Offset
            return ay == by and a.Position.X.Offset < b.Position.X.Offset or ay < by
        end)
        local rgb = actionScroll:FindFirstChild("OSV5RGBQuickToggle")
        for i, btn in ipairs(actions) do
            btn.Position = UDim2.fromOffset(4, 4 + (i - 1) * 46)
            btn.Size = UDim2.fromOffset(213, 42)
            btn.BackgroundColor3 = CARD
            setcorner(btn, 9)
            local heading = btn:FindFirstChild("Heading")
            local hint = btn:FindFirstChild("Hint")
            if heading then
                heading.Position = UDim2.fromOffset(11, 5)
                heading.Size = UDim2.fromOffset(190, 18)
                heading.TextSize = 11
                heading.TextColor3 = WHITE
            end
            if hint then
                hint.Position = UDim2.fromOffset(11, 23)
                hint.Size = UDim2.fromOffset(190, 15)
                hint.TextSize = 9
                hint.TextColor3 = MUTED
            end
        end
        if rgb then
            rgb.Position = UDim2.fromOffset(4, 4 + #actions * 46)
            rgb.Size = UDim2.fromOffset(213, 42)
            rgb.TextSize = 11
            setcorner(rgb, 9)
        end
        actionScroll.CanvasSize = UDim2.fromOffset(0, (#actions + (rgb and 1 or 0)) * 46 + 12)
        actionScroll.ScrollBarImageColor3 = accent()
    end

    -- 4 / A live track shortcut instead of filler in the header.
    local listen = create("TextButton", "OSV6NowPlayingShortcut", frame, {
        Position = UDim2.fromOffset(338, 14),
        Size = UDim2.fromOffset(150, 31),
        BackgroundColor3 = CARD,
        Text = "♫  TU MÚSICA",
        TextColor3 = WHITE,
        Font = Enum.Font.GothamSemibold,
        TextSize = 10,
        TextTruncate = Enum.TextTruncate.AtEnd,
        AutoButtonColor = false,
        ZIndex = 36,
    })
    setcorner(listen, 10)
    outline(listen, EDGE, 1)
    listen.MouseButton1Click:Connect(function()
        if not frame.Visible then frame.Visible = true end
        Tela(2)
        task.defer(paintNavigation)
    end)
    local function refreshSongShortcut()
        if not listen.Parent then return end
        local raw = (TituloMusica and TituloMusica.Text or "")
        raw = raw:gsub("<[^>]*>", "")
                 :gsub("&amp;", "&"):gsub("&lt;", "<"):gsub("&gt;", ">")
        local title = raw:match("^([^\n]*)") or ""
        if title == "" or title == Traducao.Hey then
            listen.Text = "♫  TU MÚSICA"
        else
            listen.Text = "♫  " .. title
        end
    end
    if TituloMusica then
        TituloMusica:GetPropertyChangedSignal("Text"):Connect(refreshSongShortcut)
    end
    refreshSongShortcut()

    if status then
        status.Position = UDim2.fromOffset(18, 440)
        status.Size = UDim2.fromOffset(275, 18)
        status.Text = "YouTube Music"
        status.TextSize = 11
        status.TextColor3 = MUTED
        status.TextXAlignment = Enum.TextXAlignment.Left
    end
    if versionLabel then
        versionLabel.Position = UDim2.fromOffset(716, 440)
        versionLabel.Size = UDim2.fromOffset(57, 18)
        versionLabel.Text = "V6"
        versionLabel.TextSize = 12
        versionLabel.TextColor3 = MUTED
        versionLabel.TextXAlignment = Enum.TextXAlignment.Right
        versionLabel.BackgroundTransparency = 1
    end

    -- 5 / Responsive scale. The old 708x410 handler otherwise clips V6 at
    -- some window sizes, especially after pressing the original +/- controls.
    local rootScale = frame:FindFirstChild("YMPV2Responsive") or
        frame:FindFirstChildOfClass("UIScale")
    local zoomValue = picker and picker:FindFirstChild("YMPV2SizeValue")
    local function fit()
        if not rootScale then return end
        local camera = workspace.CurrentCamera
        local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
        local userZoom = 0.92
        if zoomValue then
            local value = tonumber((zoomValue.Text or ""):match("(%d+)"))
            if value then userZoom = math.clamp(value / 100, 0.75, 1.10) end
        end
        local scale = math.min((vp.X - 36) / 790, (vp.Y - 38) / 465, 1)
        rootScale.Scale = math.clamp(scale * userZoom, 0.27, 1)
    end
    Resize = fit
    fit()
    -- V2 also animates the old scale when the main window is revealed.
    -- Reapply the V6 viewport fit after its entrance tween settles.
    frame:GetPropertyChangedSignal("Visible"):Connect(function()
        if frame.Visible then
            task.defer(fit)
            task.delay(0.50, function()
                if frame.Parent then fit() end
            end)
        end
    end)
    local cameraConnection
    local function watchCamera()
        if cameraConnection then cameraConnection:Disconnect() end
        local camera = workspace.CurrentCamera
        if camera then
            cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                task.defer(fit)
            end)
        end
        task.defer(fit)
    end
    watchCamera()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
    if picker then
        for _, name in ipairs({"YMPV2SizeMore", "YMPV2SizeLess"}) do
            local button = picker:FindFirstChild(name)
            if button then button.MouseButton1Click:Connect(function() task.defer(fit) end) end
        end
    end
    if theme then theme.MouseButton1Click:Connect(function() task.defer(paintNavigation) end) end
    for _, button in ipairs(frame:GetDescendants()) do
        if button:IsA("TextButton") and (button.Name:match("^YMPNextPreset") or button.Name == "YMPNextApplyRGB") then
            button.MouseButton1Click:Connect(function() task.defer(paintNavigation) end)
        end
    end

    -- Keep the new controls' colors in sync with RGB manual theme changes.
    -- In rainbow mode only the accent details animate, not the full UI.
    local accentLine = frame:FindFirstChild("YMPNextLightbar")
    task.spawn(function()
        local previous = nil
        while frame.Parent do
            local c = accent()
            if c ~= previous then
                previous = c
                paintNavigation()
                for _, scroll in ipairs(scrollsV6) do
                    if scroll.Parent then scroll.ScrollBarImageColor3 = c end
                end
                if contentPlate then
                    local trim = contentPlate:FindFirstChild("OSV6ContentTrim")
                    if trim then trim.BackgroundColor3 = c end
                end
            end
            task.wait(0.55)
        end
    end)
    -- The library remains its ORIGINAL V3 queue system, including manual
    -- ordering, saved names, favs, add-current and ordered playback.
    if libraryShade then
        local window = libraryShade:FindFirstChild("YMPV3LibraryWindow")
        if window then
            setcorner(window, 17)
            local heading = window:FindFirstChild("YMPV3LibraryHeading")
            if heading then heading.Text = "MIS LISTAS  •  CREA, ORDENA Y REPRODUCE" end
        end
    end
    paintNavigation()
end)
if not okOSV6 then
    warn("[FLUX MUSIC PLAYER] UI: " .. tostring(errOSV6))
end
getgenv().YMP_V6_READY = okOSV6

--[[
  O|S STUDIOS // V7   ·   DISCOVER EDITION
  Orcalero x Sadnes

  Real interface overhaul, built on the working V6 media core.
  A single global search finds LOCAL songs instantly or starts the EXISTING
  YouTube search. Original playback, safety warning, volume cap, ordered
  playlists, premium, file storage, RGB and moving island remain untouched.

  UI layer is deliberately isolated: any layout error is caught so the
  original V6 player remains available instead of aborting the music core.
]]
local OSV7_OK, OSV7_ERR = pcall(function()
    local TS = game:GetService("TweenService")
    local Run = game:GetService("RunService")
    local White = Color3.fromRGB(246, 249, 255)
    local Muted = Color3.fromRGB(154, 166, 188)
    local Base = Color3.fromRGB(8, 11, 21)
    local Panel = Color3.fromRGB(18, 24, 40)
    local Card = Color3.fromRGB(27, 34, 54)
    local Quiet = Color3.fromRGB(37, 45, 68)
    local Edge = Color3.fromRGB(68, 79, 107)
    local PureBlack = Color3.fromRGB(8, 10, 16)
    local accentButton = frame:FindFirstChild("YMPNextThemeButton")
    local fxButton = frame:FindFirstChild("YMPNextMotionButton")
    local picker = frame:FindFirstChild("YMPNextThemePicker")
    local status = frame:FindFirstChild("YMPNextStatus")
    local version = frame:FindFirstChild("YMPNextBadge")
    local plate = frame:FindFirstChild("YMPNextContentPlate")
    local existingShade = frame:FindFirstChild("YMPV3LibraryShade")
    local navParent = ScrollNave.Parent
    local oldSearchShortcut = frame:FindFirstChild("OSV6NowPlayingShortcut")
    local scrolls = {ScrollTodos, ScrollMusicas, ScrollVideos, ScrollRoblox,
        ScrollFav, ScrollLocal, ScrollPesquisa}

    local function accent()
        return accentButton and accentButton.Parent and accentButton.BackgroundColor3
            or Color3.fromRGB(168, 98, 244)
    end
    local function tw(item, props, sec)
        if not item or not item.Parent then return end
        local tween = TS:Create(item, TweenInfo.new(sec or 0.18,
            Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
        tween:Play()
        return tween
    end
    local function node(class, name, parent, props)
        local result = Instance.new(class)
        result.Name = name
        result:SetAttribute("OSV7", true)
        for key, value in pairs(props or {}) do result[key] = value end
        result.Parent = parent
        return result
    end
    local function radius(obj, amount)
        if not obj then return end
        local corner = obj:FindFirstChildOfClass("UICorner")
        if not corner then corner = node("UICorner", "OSV7Round", obj, {}) end
        corner.CornerRadius = UDim.new(0, amount)
    end
    local function stroke(obj, color, thick, name)
        if not obj then return end
        local outline = obj:FindFirstChild(name or "OSV7Stroke")
        if not outline then
            outline = node("UIStroke", name or "OSV7Stroke", obj, {
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
                Transparency = 0.12,
            })
        end
        outline.Color = color or Edge
        outline.Thickness = thick or 1
        return outline
    end
    local function title(parent, name, text, x,y,w,h, size, color)
        return node("TextLabel",name,parent,{
            Position=UDim2.fromOffset(x,y), Size=UDim2.fromOffset(w,h),
            BackgroundTransparency=1, Text=text, TextColor3=color or White,
            TextSize=size or 12, Font=Enum.Font.GothamSemibold,
            TextXAlignment=Enum.TextXAlignment.Left,
            TextTruncate=Enum.TextTruncate.AtEnd,
            ZIndex=(parent.ZIndex or 1)+2,
        })
    end
    local function button(parent, name, text, x,y,w,h, primary)
        local b = node("TextButton", name, parent, {
            Position=UDim2.fromOffset(x,y), Size=UDim2.fromOffset(w,h),
            BackgroundColor3=primary and accent() or Quiet,
            BorderSizePixel=0, Text=text, TextColor3=White,
            Font=Enum.Font.GothamSemibold, TextSize=11,
            AutoButtonColor=false, ZIndex=(parent.ZIndex or 1)+3,
        })
        radius(b,11)
        stroke(b,primary and accent() or Edge,1)
        b.MouseEnter:Connect(function()
            if b.Parent then tw(b,{BackgroundColor3=accent():Lerp(Quiet,0.48)},0.16) end
        end)
        b.MouseLeave:Connect(function()
            if b.Parent then tw(b,{BackgroundColor3=primary and accent() or Quiet},0.18) end
        end)
        return b
    end

    -- A. 820 x 486 workspace; new top search and genuine vertical icon dock.
    frame.Size=UDim2.fromOffset(820,486)
    frame.Position=UDim2.fromScale(0.5,0.5)
    frame.AnchorPoint=Vector2.new(0.5,0.5)
    frame.BackgroundColor3=Base
    radius(frame,21)
    if oldSearchShortcut then oldSearchShortcut.Visible=false end
    if TextoTitulo then
        TextoTitulo.Text="⚡ FLUX MUSIC PLAYER"
        TextoTitulo.Size=UDim2.fromOffset(370,34)
        TextoTitulo.Position=UDim2.fromOffset(0,0)
        TextoTitulo.TextSize=19
        TextoTitulo.Font=Enum.Font.GothamBold
        TextoTitulo.TextColor3=White
        TextoTitulo.TextXAlignment=Enum.TextXAlignment.Left
    end
    Titulo.Position=UDim2.fromOffset(59,11)
    Titulo.Size=UDim2.fromOffset(355,35)
    Titulo.BackgroundTransparency=1
    Mutar.Position=UDim2.fromOffset(16,13)
    Mutar.Size=UDim2.fromOffset(33,33)
    BotaoFechar.Position=UDim2.fromOffset(774,13)
    BotaoFechar.Size=UDim2.fromOffset(32,33)
    if accentButton then
        accentButton.Position=UDim2.fromOffset(588,13)
        accentButton.Size=UDim2.fromOffset(97,33)
        accentButton.Text="✦  COLOR"
    end
    if fxButton then
        fxButton.Position=UDim2.fromOffset(691,13)
        fxButton.Size=UDim2.fromOffset(73,33)
    end
    if picker then picker.Position=UDim2.fromOffset(400,52) end
    local lightbar=frame:FindFirstChild("YMPNextLightbar")
    if lightbar then
        lightbar.Position=UDim2.fromOffset(16,54)
        lightbar.Size=UDim2.fromOffset(788,2)
    end
    for i=1,6 do
        local wave=frame:FindFirstChild("YMPNextWave"..i)
        if wave then wave.Position=UDim2.fromOffset(522+i*8,29) end
    end

    Navegacao.Position=UDim2.fromOffset(15,129)
    Navegacao.Size=UDim2.fromOffset(70,315)
    Navegacao.BackgroundColor3=Panel
    radius(Navegacao,18)
    stroke(Navegacao,Edge,1)
    if TituloNave then TituloNave.Visible=false end
    local oldMarker=Navegacao:FindFirstChild("YMPNextTabMarker")
    if oldMarker then oldMarker.Visible=false end
    navParent.Position=UDim2.fromOffset(3,5)
    navParent.Size=UDim2.fromOffset(64,305)
    ScrollNave.Position=UDim2.fromOffset(0,0)
    ScrollNave.Size=UDim2.fromScale(1,1)
    ScrollNave.CanvasSize=UDim2.fromOffset(0,0)
    ScrollNave.ScrollBarThickness=0
    ScrollNave.ScrollingDirection=Enum.ScrollingDirection.Y
    ScrollNave.ClipsDescendants=true
    local navButtons={Botao1,Botao2,Botao3,Botao4,
        ScrollNave:FindFirstChild("YMPV5NavigationLists"),
        ScrollNave:FindFirstChild("YMPV5NavigationCenter")}
    local navNames={"INICIO","PLAYER","AUDIO","BUSCAR","LISTAS","CENTRO"}
    for i,b in ipairs(navButtons) do
        if b then
            b.Visible=true
            b.Position=UDim2.fromOffset(4,3+(i-1)*50)
            b.Size=UDim2.fromOffset(56,45)
            b.BackgroundColor3=Quiet
            b.BackgroundTransparency=0
            b.AutoButtonColor=false
            radius(b,12)
            stroke(b,Edge,1,"OSV7NavBorder")
            local img=b:FindFirstChildWhichIsA("ImageLabel") or b:FindFirstChild("Icon")
            if img then
                img.Position=UDim2.fromOffset(18,4)
                img.Size=UDim2.fromOffset(20,20)
                if img:IsA("ImageLabel") then img.BackgroundTransparency=1 end
            end
            for _,child in ipairs(b:GetChildren()) do
                if child:IsA("TextLabel") and child ~= img then
                    child.Text=navNames[i]
                    child.Position=UDim2.fromOffset(2,26)
                    child.Size=UDim2.fromOffset(52,13)
                    child.TextScaled=false
                    child.TextSize=8
                    child.TextColor3=White
                    child.Font=Enum.Font.GothamSemibold
                    child.TextXAlignment=Enum.TextXAlignment.Center
                    child.TextTruncate=Enum.TextTruncate.AtEnd
                end
            end
        end
    end
    if Botao5 then Botao5.Visible=false end
    if Botao6 then Botao6.Visible=false end

    local mainX,mainY=98,130
    if plate then
        plate.Position=UDim2.fromOffset(mainX,mainY)
        plate.Size=UDim2.fromOffset(319,314)
        plate.BackgroundColor3=Panel
        radius(plate,17)
        stroke(plate,Edge,1)
        local trim=plate:FindFirstChild("OSV6ContentTrim")
        if trim then trim.Position=UDim2.fromOffset(308,20); trim.Size=UDim2.fromOffset(3,40) end
    end
    -- V7.2: eliminate redundant "now playing" headings that overlapped the
    -- first controls. Use the room for the actual player and menus instead.
    local pageTitle = nil
    local panes={Tela1,Tela2,Tela3,Tela4,Tela5,Tela6}
    local pagePosition=UDim2.fromOffset(130,151)
    for _,page in ipairs(panes) do
        if page then
            page.Position=pagePosition
            page.Size=UDim2.fromOffset(247,251)
            local zoom=page:FindFirstChild("YMPNextPageZoom")
            if zoom then zoom.Scale=1.00 end
        end
    end
    local previousTelaV7=Tela
    local function paintNav()
        local which=tonumber(n) or 1
        if existingShade and existingShade.Visible then which=5 end
        for i,b in ipairs(navButtons) do
            if b and b.Parent then
                local chosen=i==which
                b.BackgroundColor3=chosen and accent():Lerp(Panel,0.55) or Quiet
                local outline=b:FindFirstChild("OSV7NavBorder")
                if outline then outline.Color=chosen and accent() or Edge end
            end
        end
    end
    Tela=function(page)
        previousTelaV7(page)
        local active=panes[n]
        if active and active.Parent then tw(active,{Position=pagePosition},0.13) end
        task.defer(paintNav)
    end
    for _,btn in ipairs(navButtons) do
        if btn then btn.MouseButton1Click:Connect(function() task.defer(paintNav) end) end
    end
    if existingShade then
        existingShade:GetPropertyChangedSignal("Visible"):Connect(function() task.defer(paintNav) end)
    end

    -- B. Remove duplicated search widgets; the always-present RGB top search
    -- now handles new music while the original filter/results view remains.
    if Pesquisa then
        Pesquisa.Visible=false
        if Filtro then
            Filtro.Parent=Tela4
            Filtro.Position=UDim2.fromOffset(196,5)
            Filtro.Size=UDim2.fromOffset(32,30)
            Filtro.Visible=true
        end
    end

    -- C. Music library is now a compact card with chips and list actions.
    Playlist.Position=UDim2.fromOffset(427,130)
    Playlist.Size=UDim2.fromOffset(377,314)
    Playlist.BackgroundColor3=Panel
    radius(Playlist,17)
    stroke(Playlist,Edge,1)
    TituloPlayL.Position=UDim2.fromOffset(11,11)
    TituloPlayL.Size=UDim2.fromOffset(355,39)
    TituloPlayL.BackgroundColor3=Card
    radius(TituloPlayL,11)
    FotoPlayL.Position=UDim2.fromOffset(9,8)
    FotoPlayL.Size=UDim2.fromOffset(23,23)
    NomePlayL.Position=UDim2.fromOffset(41,0)
    NomePlayL.Size=UDim2.fromOffset(241,39)
    NomePlayL.TextSize=11
    NomePlayL.TextColor3=White
    NomePlayL.Font=Enum.Font.GothamBold
    local countLabel=title(TituloPlayL,"OSV7TrackCount","",254,0,49,39,10,Muted)
    countLabel.TextXAlignment=Enum.TextXAlignment.Right
    local sort=Playlist:FindFirstChild("YMPV3LibraryOrder")
    if sort then
        sort.Position=UDim2.fromOffset(316,15)
        sort.Size=UDim2.fromOffset(46,30)
        sort.TextSize=10
        radius(sort,10)
    end
    local playAll=Playlist:FindFirstChild("YMPV3PlayCategory")
    local playlistsButton=Playlist:FindFirstChild("YMPV3ListsButton")
    if playAll then
        playAll.Position=UDim2.fromOffset(11,57)
        playAll.Size=UDim2.fromOffset(175,35)
        playAll.Text="▶  ESCUCHAR EN ORDEN"
        playAll.TextSize=10
        radius(playAll,11)
    end
    if playlistsButton then
        playlistsButton.Position=UDim2.fromOffset(194,57)
        playlistsButton.Size=UDim2.fromOffset(172,35)
        playlistsButton.Text="▤  MIS PLAYLISTS"
        playlistsButton.TextSize=10
        radius(playlistsButton,11)
    end
    local all=Playlist:FindFirstChild("YMPV3TabAll")
    local music=Playlist:FindFirstChild("YMPV3TabMusic")
    local fav=Playlist:FindFirstChild("YMPV3TabFav")
    local find=Playlist:FindFirstChild("YMPV3TabFind")
    if all then all.Position=UDim2.fromOffset(11,99);all.Size=UDim2.fromOffset(77,28);all.Text="TODAS" end
    if music then music.Position=UDim2.fromOffset(94,99);music.Size=UDim2.fromOffset(91,28);music.Text="MÚSICA" end
    if fav then fav.Position=UDim2.fromOffset(191,99);fav.Size=UDim2.fromOffset(94,28);fav.Text="♥ GUARDADAS" end
    if find then find.Visible=false end -- Search is now the global top bar.
    for _,btn in ipairs({all,music,fav}) do
        if btn then btn.TextSize=9;radius(btn,9) end
    end
    local more=button(Playlist,"OSV7MoreCategories","⋯ MÁS",291,99,75,28,false)
    local menu=node("Frame","OSV7MoreMenu",Playlist,{
        Position=UDim2.fromOffset(226,130),Size=UDim2.fromOffset(140,146),
        BackgroundColor3=Card,BorderSizePixel=0,ZIndex=55,Visible=false,
    })
    radius(menu,12)
    stroke(menu,accent(),1.2)
    local moreCategories={{"VÍDEOS","Videos"},{"ROBLOX IDs","Roblox"},
                          {"AUDIOS LOCALES","Local"},{"BUSCAR EN LISTA","Pesquisar"}}
    for i,item in ipairs(moreCategories) do
        local opt=button(menu,"OSV7Category"..i,item[1],7,7+(i-1)*34,126,29,false)
        opt.ZIndex=58
        opt.MouseButton1Click:Connect(function()
            menu.Visible=false
            ToTab(item[2])
        end)
    end
    more.MouseButton1Click:Connect(function() menu.Visible=not menu.Visible end)
    local holder=ScrollTodos.Parent
    holder.Position=UDim2.fromOffset(11,135)
    holder.Size=UDim2.fromOffset(355,144)
    for _,item in ipairs({EsquerdaPL,FrameAbaPL,DireitaPL}) do
        if item then item.Visible=false end
    end
    local libraryFoot=title(Playlist,"OSV7LibraryTip",
        "♪ Toca una canción para escucharla",13,288,349,17,10,Muted)
    local footerLine=node("Frame","OSV7LibraryLine",Playlist,{
        Position=UDim2.fromOffset(13,283),Size=UDim2.fromOffset(350,1),
        BackgroundColor3=Edge,BorderSizePixel=0,
    })
    for _,empty in ipairs({Vazio,VazioLocal,AguardandoPL,SemResultadoPL}) do
        if empty then empty.Position=UDim2.fromOffset(148,166);empty.Size=UDim2.fromOffset(49,49) end
    end
    ErroPL.Position=UDim2.fromOffset(34,219)
    ErroPL.Size=UDim2.fromOffset(300,38)
    local function repaintCategory()
        local categoryNames={Todos="TODO", Musicas="MÚSICA", Videos="VÍDEOS",
            Roblox="ROBLOX", Favoritos="FAVORITOS", Local="LOCAL",
            Pesquisar="BÚSQUEDA"}
        NomePlayL.Text="TU BIBLIOTECA  /  "..(categoryNames[str2] or "TODO")
        local c=0
        local current=GetScrollAtual()
        if current then
            for _,r in ipairs(current:GetChildren()) do
                if r:IsA("ImageButton") and r:FindFirstChild("tag") then c=c+1 end
            end
        end
        countLabel.Text=tostring(c).." ♫"
        for _,obj in ipairs({all,music,fav}) do
            if obj then radius(obj,9) end
        end
    end
    local oldToTabV7=ToTab
    ToTab=function(which)
        oldToTabV7(which)
        menu.Visible=false
        repaintCategory()
    end

    -- Repair the V6 bug: favorite/delete are positioned INSIDE a full-width
    -- row (the previous version used X.Scale=1 with positive offsets).
    local function skinRow(row)
        if not row or not row:IsA("ImageButton") or not row.Parent then return end
        local tag=row:FindFirstChild("tag")
        if not tag then return end
        local rowWidth=math.max(285,holder.Size.X.Offset-10)
        row.Size=UDim2.fromOffset(rowWidth,39)
        radius(row,10)
        local id,kind=row.Name:match("^(.-):([^:]+)$")
        local selected=id and kind and _G.CurrentPlaying==(kind..":"..id)
        row.BackgroundColor3=selected and accent():Lerp(Card,0.64) or Card
        tag.Position=UDim2.fromOffset(45,0)
        tag.Size=UDim2.fromOffset(rowWidth-128,39)
        tag.Font=Enum.Font.GothamMedium
        tag.TextSize=11
        tag.TextColor3=White
        tag.TextXAlignment=Enum.TextXAlignment.Left
        tag.TextTruncate=Enum.TextTruncate.AtEnd
        local actionIndex=0
        for _,child in ipairs(row:GetChildren()) do
            if child:IsA("ImageLabel") then
                child.Position=UDim2.fromOffset(5,4)
                child.Size=UDim2.fromOffset(31,31)
                child.BackgroundTransparency=1
                radius(child,8)
            elseif child:IsA("ImageButton") then
                actionIndex=actionIndex+1
                child.Position=UDim2.fromOffset(rowWidth-(actionIndex==1 and 72 or 36),4)
                child.Size=UDim2.fromOffset(31,31)
                child.BackgroundColor3=PureBlack
                child.BackgroundTransparency=0
                radius(child,8)
            end
        end
    end
    local function fixRows(scroll)
        if not scroll or not scroll.Parent then return end
        local rows={}
        for _,row in ipairs(scroll:GetChildren()) do
            if row:IsA("ImageButton") and row:FindFirstChild("tag") then
                skinRow(row)
                rows[#rows+1]=row
            end
        end
        table.sort(rows,function(a,b) return a.Position.Y.Offset<b.Position.Y.Offset end)
        for i,row in ipairs(rows) do row.Position=UDim2.fromOffset(5,4+(i-1)*44) end
        scroll.CanvasSize=UDim2.fromOffset(0,math.max(#rows*44+5,0))
        scroll.ScrollBarThickness=3
        scroll.ScrollBarImageColor3=accent()
    end
    local previousArrangeV7=OrganizarSF
    OrganizarSF=function(scroll)
        local result=previousArrangeV7(scroll)
        if scroll then fixRows(scroll) end
        return result
    end
    for _,scroll in ipairs(scrolls) do
        if scroll then
            scroll.Size=UDim2.fromScale(1,1)
            scroll.ScrollingDirection=Enum.ScrollingDirection.Y
            scroll.ChildAdded:Connect(function(child)
                if child:IsA("ImageButton") then
                    task.defer(function()
                        if scroll.Parent and child.Parent==scroll then
                            fixRows(scroll); repaintCategory()
                        end
                    end)
                end
            end)
            scroll.ChildRemoved:Connect(function()
                task.defer(function()
                    if scroll.Parent then fixRows(scroll); repaintCategory() end
                end)
            end)
            fixRows(scroll)
        end
    end
    repaintCategory()

    -- D. Real global search; live LOCAL results and the existing YouTube engine.
    -- We do not pretend that online songs are in the local library.
    -- An always-visible RGB switch occupies the small space beside search.
    -- It calls the existing V5 RGB setting, keeping the stored preference.
    local rgbChip=button(frame,"OSV7RGBQuick","◉ RGB",17,68,68,48,false)
    rgbChip.TextSize=11
    rgbChip.ZIndex=64
    local function refreshRGBChip()
        local v5Toggle=picker and picker:FindFirstChild("OSV5RGBLights")
        local on=v5Toggle and v5Toggle.Text:find("·  ON",1,true)~=nil
        rgbChip.Text=on and "◉ RGB ON" or "◉ RGB"
        rgbChip.BackgroundColor3=on and accent():Lerp(Quiet,0.5) or Quiet
    end
    rgbChip.MouseButton1Click:Connect(function()
        local v5Toggle=picker and picker:FindFirstChild("OSV5RGBLights")
        local on=v5Toggle and v5Toggle.Text:find("·  ON",1,true)~=nil
        if type(getgenv().O_S_V5_SET_RGB)=="function" then
            getgenv().O_S_V5_SET_RGB(not on)
            refreshRGBChip()
        end
    end)
    refreshRGBChip()

    local searchWrap=node("Frame","OSV7GlobalSearch",frame,{
        Position=UDim2.fromOffset(98,65),Size=UDim2.fromOffset(705,54),
        BackgroundColor3=Panel,BorderSizePixel=0,ZIndex=62,Active=true,
    })
    radius(searchWrap,17)
    local rainbow=stroke(searchWrap,accent(),2.5,"OSV7RainbowStroke")
    local gradient=node("UIGradient","OSV7SearchGradient",searchWrap,{
        Color=ColorSequence.new({
            ColorSequenceKeypoint.new(0,Color3.fromRGB(24,33,57)),
            ColorSequenceKeypoint.new(0.6,Color3.fromRGB(13,19,36)),
            ColorSequenceKeypoint.new(1,Color3.fromRGB(21,26,47)),
        }),Rotation=0,
    })
    local searchInput=node("TextBox","OSV7SearchInput",searchWrap,{
        Position=UDim2.fromOffset(94,10),Size=UDim2.fromOffset(438,34),
        BackgroundTransparency=1,ClearTextOnFocus=false,
        Text="",PlaceholderText="Buscar en tu música o descubrir en YouTube...",
        PlaceholderColor3=Muted,TextColor3=White,
        Font=Enum.Font.GothamMedium,TextSize=13,
        TextXAlignment=Enum.TextXAlignment.Left,ZIndex=68,
    })
    local clear=button(searchWrap,"OSV7ClearSearch","CLEAR",10,9,76,36,false)
    clear.ZIndex=70
    clear.TextSize=11
    clear.BackgroundColor3=Color3.fromRGB(8,11,20)
    clear.TextColor3=White
    local online=button(searchWrap,"OSV7SearchOnline","YOUTUBE",541,9,154,36,true)
    online.ZIndex=70
    online.TextSize=11
    local suggestions=node("Frame","OSV7SearchSuggestions",frame,{
        Position=UDim2.fromOffset(98,122),Size=UDim2.fromOffset(705,40),
        BackgroundColor3=Panel,BorderSizePixel=0,ZIndex=72,
        Visible=false,Active=true,
    })
    radius(suggestions,13)
    stroke(suggestions,accent(),1.2,"OSV7SuggestionStroke")
    local suggestTitle=title(suggestions,"OSV7SuggestionsHeading","EN TU BIBLIOTECA",14,7,670,18,10,Muted)
    suggestTitle.ZIndex=74
    local function hideSuggestions()
        suggestions.Visible=false
    end
    local onlineBusy=false
    local function searchOnline()
        if onlineBusy then return end
        local query=(searchInput.Text or ""):match("^%s*(.-)%s*$") or ""
        if query=="" then
            if type(fn3)=="function" then fn3("Búsqueda vacía","Escribe un título o artista",3) end
            searchInput:CaptureFocus()
            return
        end
        hideSuggestions()
        if not frame.Visible then frame.Visible=true end
        Tela(4)
        -- These are the SAME functions called by the original search field.
        PesquisarBox.Text=query
        if type(ClearSearch)=="function" then pcall(ClearSearch) end
        text=query
        if type(SetPag)=="function" then SetPag(1) end
        onlineBusy=true
        online.Text="BUSCANDO..."
        task.spawn(function()
            local ok,err=pcall(function() Buscar(query) end)
            onlineBusy=false
            if online and online.Parent then online.Text="YOUTUBE" end
            if not ok then warn("[FLUX MUSIC PLAYER] Buscar: "..tostring(err)) end
        end)
    end
    local function refreshSuggestions()
        for _,child in ipairs(suggestions:GetChildren()) do
            if child:GetAttribute("OSV7Result") then child:Destroy() end
        end
        local query=(searchInput.Text or ""):lower():match("^%s*(.-)%s*$") or ""
        if query=="" then hideSuggestions();return end
        local seen,found={},{}
        for _,scroll in ipairs({ScrollTodos,ScrollMusicas,ScrollLocal,ScrollFav}) do
            for _,entry in ipairs(scroll:GetChildren()) do
                if entry:IsA("ImageButton") and entry:FindFirstChild("tag") then
                    local kind=entry.Name:match(":([^:]+)$")
                    local label=entry.tag.Text or ""
                    if (kind=="Musica" or kind=="Local") and not seen[entry.Name]
                        and label:lower():find(query,1,true) then
                        seen[entry.Name]=true
                        found[#found+1]={label=label,entry=entry}
                        if #found>=5 then break end
                    end
                end
            end
            if #found>=5 then break end
        end
        local hint= #found==0 and "NO ESTÁ EN TU BIBLIOTECA · PRUEBA YOUTUBE"
            or ("EN TU BIBLIOTECA  ·  "..#found.." COINCIDENCIAS")
        suggestTitle.Text=hint
        for i,match in ipairs(found) do
            local result=button(suggestions,"OSV7Match"..i,"♫  "..match.label.."    ▶",
                11,29+(i-1)*37,683,33,false)
            result:SetAttribute("OSV7Result",true)
            result.TextXAlignment=Enum.TextXAlignment.Left
            result.TextTruncate=Enum.TextTruncate.AtEnd
            result.TextSize=11
            result.ZIndex=76
            result.MouseButton1Click:Connect(function()
                hideSuggestions()
                if not match.entry.Parent then
                    if type(fn3)=="function" then
                        fn3("Ya no está disponible","Actualiza tu biblioteca",3)
                    end
                    return
                end
                local ok,err=pcall(function() PlayBtn(match.entry) end)
                if ok then Tela(2)
                else warn("[FLUX MUSIC PLAYER] Reproducción: "..tostring(err)) end
            end)
        end
        suggestions.Size=UDim2.fromOffset(705,36+#found*37)
        suggestions.Visible=true
    end
    searchInput:GetPropertyChangedSignal("Text"):Connect(refreshSuggestions)
    searchInput.Focused:Connect(refreshSuggestions)
    searchInput.FocusLost:Connect(function(enterPressed)
        if enterPressed then searchOnline() end
    end)
    online.MouseButton1Click:Connect(searchOnline)
    clear.MouseButton1Click:Connect(function()
        searchInput.Text=""
        hideSuggestions()
        -- Clear text without automatically raising the mobile keyboard.
    end)
    local hsvActive=true
    task.spawn(function()
        while frame.Parent and searchWrap.Parent do
            if hsvActive then
                local hue=(os.clock()*0.065)%1
                rainbow.Color=Color3.fromHSV(hue,0.88,1)
                local s=suggestions:FindFirstChild("OSV7SuggestionStroke")
                if s then s.Color=rainbow.Color end
            end
            task.wait(0.07)
        end
    end)
    local hotkey=game:GetService("UserInputService")
    hotkey.InputBegan:Connect(function(key,processed)
        if processed or not frame.Visible or not searchInput.Parent then return end
        if key.KeyCode==Enum.KeyCode.F and
            (hotkey:IsKeyDown(Enum.KeyCode.LeftControl) or
             hotkey:IsKeyDown(Enum.KeyCode.RightControl)) then
            searchInput:CaptureFocus()
        end
    end)

    -- E. Footer and reliable fit: respect small mobile screens and GUI zoom.
    if status then
        status.Text="YouTube Music"
        status.Position=UDim2.fromOffset(19,459)
        status.Size=UDim2.fromOffset(240,19)
        status.TextColor3=Muted
        status.TextSize=10
        status.TextXAlignment=Enum.TextXAlignment.Left
    end
    if version then
        version.Text="V7"
        version.Position=UDim2.fromOffset(749,459)
        version.Size=UDim2.fromOffset(48,18)
        version.TextSize=12
        version.TextColor3=Muted
        version.TextXAlignment=Enum.TextXAlignment.Right
        version.BackgroundTransparency=1
    end
    local rootScale=frame:FindFirstChild("YMPV2Responsive") or frame:FindFirstChildOfClass("UIScale")
    local zoomText=picker and picker:FindFirstChild("YMPV2SizeValue")
    local function fitV7()
        if not rootScale then return end
        local cam=workspace.CurrentCamera
        local vp=cam and cam.ViewportSize or Vector2.new(1280,720)
        local zoom=0.94
        if zoomText then
            local nZoom=tonumber((zoomText.Text or ""):match("(%d+)"))
            if nZoom then zoom=math.clamp(nZoom/100,0.70,1.09) end
        end
        local available=math.min((vp.X-28)/820,(vp.Y-30)/486,1)
        rootScale.Scale=math.clamp(available*zoom,0.25,1)
    end
    Resize=fitV7
    fitV7()
    frame:GetPropertyChangedSignal("Visible"):Connect(function()
        if frame.Visible then
            task.defer(fitV7)
            task.delay(0.55,function() if frame.Parent then fitV7() end end)
        else hideSuggestions() end
    end)
    local camConnection
    local function observeCamera()
        if camConnection then camConnection:Disconnect() end
        local cam=workspace.CurrentCamera
        if cam then
            camConnection=cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                task.defer(fitV7)
            end)
        end
        task.defer(fitV7)
    end
    observeCamera()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(observeCamera)
    if picker then
        for _,key in ipairs({"YMPV2SizeMore","YMPV2SizeLess"}) do
            local btn=picker:FindFirstChild(key)
            if btn then btn.MouseButton1Click:Connect(function() task.defer(fitV7) end) end
        end
    end
    if accentButton then
        accentButton.MouseButton1Click:Connect(function()
            task.defer(paintNav)
        end)
    end
    -- A low frequency accent refresh does not interfere with RGB (the border
    -- is its own rainbow and never changes the saved user theme).
    task.spawn(function()
        while frame.Parent do
            paintNav()
            repaintCategory()
            refreshRGBChip()
            task.wait(1.2)
        end
    end)
    getgenv().O_S_V7_GLOBAL_SEARCH=searchOnline
    getgenv().O_S_V7_SEARCH_BOX=searchInput
    getgenv().O_S_V7_READY=true
end)
if not OSV7_OK then
    getgenv().O_S_V7_READY=false
    warn("[FLUX MUSIC PLAYER] Main interface update: "..tostring(OSV7_ERR))
end

-- F. Playlists aren't rebuilt (their original callbacks hold the actual
-- queue state). The very same controls are re-skinned and repositioned;
-- dynamically generated rows receive a card layout without changing actions.
local OSV7_LISTS_OK, OSV7_LISTS_ERR=pcall(function()
    local shade=frame:FindFirstChild("YMPV3LibraryShade")
    local popup=shade and shade:FindFirstChild("YMPV3LibraryWindow")
    if not popup then return end
    local Side=popup:FindFirstChild("YMPV3ListSidebar")
    local Right=popup:FindFirstChild("YMPV3ListContents")
    if not Side or not Right then return end
    local theme=frame:FindFirstChild("YMPNextThemeButton")
    local Panel=Color3.fromRGB(16,22,38)
    local Card=Color3.fromRGB(27,35,55)
    local Black=Color3.fromRGB(9,12,21)
    local White=Color3.fromRGB(244,248,255)
    local Dim=Color3.fromRGB(154,170,195)
    local function color()
        return theme and theme.BackgroundColor3 or Color3.fromRGB(168,96,246)
    end
    local function at(obj,x,y,w,h)
        if not obj then return end
        obj.Position=UDim2.fromOffset(x,y)
        obj.Size=UDim2.fromOffset(w,h)
    end
    local function round(obj,r)
        if not obj then return end
        local corner=obj:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
        corner.CornerRadius=UDim.new(0,r)
        corner.Parent=obj
    end
    local function label(parent,name,content,x,y,w,h,size,c)
        local item=Instance.new("TextLabel")
        item.Name=name;item.BackgroundTransparency=1
        item.Position=UDim2.fromOffset(x,y);item.Size=UDim2.fromOffset(w,h)
        item.Text=content;item.Font=Enum.Font.GothamSemibold
        item.TextSize=size;item.TextColor3=c or White
        item.TextXAlignment=Enum.TextXAlignment.Left
        item.TextTruncate=Enum.TextTruncate.AtEnd
        item.ZIndex=parent.ZIndex+2;item.Parent=parent
        return item
    end
    local function bar(parent,name,x,y,w,h)
        local item=Instance.new("Frame")
        item.Name=name;item.Position=UDim2.fromOffset(x,y)
        item.Size=UDim2.fromOffset(w,h)
        item.BackgroundColor3=color();item.BorderSizePixel=0
        item.ZIndex=parent.ZIndex+2;item.Parent=parent
        round(item,2)
        return item
    end
    popup.Size=UDim2.fromOffset(766,429)
    popup.BackgroundColor3=Panel
    round(popup,20)
    local heading=popup:FindFirstChild("YMPV3LibraryHeading")
    at(heading,21,14,580,25)
    if heading then
        heading.Text="TUS MIXES / BIBLIOTECA PERSONAL"
        heading.TextSize=16
        heading.Font=Enum.Font.GothamBold
    end
    label(popup,"OSV7MixSubtitle","Crea, combina y reproduce canciones en el orden que quieras",22,39,650,18,10,Dim)
    bar(popup,"OSV7MixHeaderStrip",22,62,721,2)
    local close=popup:FindFirstChild("YMPV3LibClose")
    at(close,657,14,84,31)
    if close then close.Text="✕ SALIR";close.TextSize=11;round(close,10) end
    at(Side,12,74,227,341)
    at(Right,250,74,504,341)
    Side.BackgroundColor3=Card;Right.BackgroundColor3=Card
    round(Side,16);round(Right,16)
    bar(Side,"OSV7MixSideBar",12,15,4,23)
    local listHeader=Side:FindFirstChild("YMPV3ListLabel")
    at(listHeader,24,13,188,20)
    if listHeader then listHeader.Text="♫  MIS COLECCIONES";listHeader.TextSize=12 end
    local nameField=Side:FindFirstChild("YMPV3NewListName")
    at(nameField,11,43,160,35)
    if nameField then
        nameField.PlaceholderText="Nombre de tu mix..."
        nameField.TextSize=12
        round(nameField,11)
    end
    local add=Side:FindFirstChild("YMPV3CreateList")
    at(add,179,43,37,35)
    if add then round(add,11) end
    local saved=Side:FindFirstChild("YMPV3SavedLists")
    at(saved,10,91,207,209)
    label(Side,"OSV7MixHelp","✦ Crea hasta 20 playlists",14,311,200,19,9,Dim)
    local current=Right:FindFirstChild("YMPV3ListTitle")
    at(current,15,13,330,28)
    if current then current.TextSize=15;current.Font=Enum.Font.GothamBold end
    local play=Right:FindFirstChild("YMPV3PlayList")
    at(play,354,12,135,32)
    if play then play.Text="▶  REPRODUCIR";play.TextSize=10;round(play,11) end
    local playing=Right:FindFirstChild("YMPV3AddCurrent")
    at(playing,14,51,120,32)
    if playing then playing.Text="+ SONANDO";round(playing,10) end
    local catalog=Right:FindFirstChild("YMPV3Browse")
    at(catalog,141,51,150,32)
    if catalog then catalog.TextSize=11;round(catalog,10) end
    local removeList=Right:FindFirstChild("YMPV3DeleteList")
    at(removeList,320,51,168,32)
    if removeList then
        removeList.TextSize=10
        removeList.BackgroundColor3=Black
        round(removeList,10)
    end
    local catalogSearch=Right:FindFirstChild("YMPV3CatalogSearch")
    at(catalogSearch,14,89,475,34)
    if catalogSearch then
        catalogSearch.PlaceholderText="⌕  Filtra canciones para añadir a este mix..."
        catalogSearch.TextSize=12
        round(catalogSearch,11)
    end
    local listHint=Right:FindFirstChild("YMPV3ListHint")
    at(listHint,15,91,467,26)
    if listHint then
        listHint.Text="▶ Reproducir desde aquí  ·  ↑ ↓ Cambiar orden  ·  × Quitar"
        listHint.TextSize=10
        listHint.TextColor3=Dim
    end
    local songs=Right:FindFirstChild("YMPV3ListSongs")
    at(songs,13,128,480,201)
    if songs then songs.ScrollBarThickness=3;songs.ScrollBarImageColor3=color() end

    local function styleSaved()
        if not saved or not saved.Parent then return end
        local items={}
        for _,child in ipairs(saved:GetChildren()) do
            if child:IsA("TextButton") and child.Name:match("^YMPV3Saved%d+") then
                items[#items+1]=child
            end
        end
        table.sort(items,function(a,b)
            local ai=tonumber(a.Name:match("(%d+)$")) or 0
            local bi=tonumber(b.Name:match("(%d+)$")) or 0
            return ai<bi
        end)
        for i,b in ipairs(items) do
            at(b,3,5+(i-1)*45,196,40)
            b.TextSize=11
            b.Font=Enum.Font.GothamMedium
            b.TextXAlignment=Enum.TextXAlignment.Left
            b.TextTruncate=Enum.TextTruncate.AtEnd
            round(b,10)
            local cover=b:FindFirstChild("OSV7MixCover")
            if not cover then
                cover=Instance.new("TextLabel")
                cover.Name="OSV7MixCover"
                cover.BorderSizePixel=0
                cover.Text="♫"
                cover.Font=Enum.Font.GothamBold
                cover.TextSize=17
                cover.TextColor3=White
                cover.Active=false
                cover.ZIndex=b.ZIndex+1
                cover.Parent=b
            end
            cover.Position=UDim2.fromOffset(5,5)
            cover.Size=UDim2.fromOffset(30,30)
            cover.BackgroundColor3=color()
            round(cover,9)
            -- TextButtons do not reliably inset their own Text with UIPadding.
            -- Add a one-time visual indent so the cover never overlaps names.
            if not b:GetAttribute("OSV7TextIndented") then
                b:SetAttribute("OSV7TextIndented",true)
                b.Text=string.rep(" ",12)..b.Text
            end
        end
        saved.CanvasSize=UDim2.fromOffset(0,math.max(#items*45+12,206))
    end
    local function styleSongs()
        if not songs or not songs.Parent then return end
        local items={}
        for _,child in ipairs(songs:GetChildren()) do
            if child:IsA("Frame") and (child.Name:match("^YMPV3QueueTrack")
                 or child.Name:match("^YMPV3CatalogTrack")) then
                items[#items+1]=child
            end
        end
        table.sort(items,function(a,b)
            if a.Position.Y.Offset==b.Position.Y.Offset then return a.Name<b.Name end
            return a.Position.Y.Offset<b.Position.Y.Offset
        end)
        for i,item in ipairs(items) do
            local isQueue=item.Name:match("^YMPV3QueueTrack")~=nil
            at(item,3,4+(i-1)*44,459,40)
            item.BackgroundColor3=Panel
            round(item,10)
            if isQueue then
                at(item:FindFirstChild("Index"),8,7,28,26)
                at(item:FindFirstChild("Title"),41,6,230,27)
                local playSong=item:FindFirstChild("PlaySong")
                local up=item:FindFirstChild("Up")
                local down=item:FindFirstChild("Down")
                local remove=item:FindFirstChild("Remove")
                at(playSong,290,5,37,30)
                at(up,330,5,37,30)
                at(down,370,5,37,30)
                at(remove,410,5,41,30)
                for _,b in ipairs({playSong,up,down,remove}) do
                    if b then round(b,8);b.TextSize=12 end
                end
            else
                at(item:FindFirstChild("Title"),12,6,382,28)
                local plus=item:FindFirstChild("YMPV3CatalogAdd")
                at(plus,409,5,42,30)
                if plus then round(plus,9);plus.TextSize=15 end
            end
            local name=item:FindFirstChild("Title")
            if name then
                name.Font=Enum.Font.GothamMedium
                name.TextSize=11
                name.TextTruncate=Enum.TextTruncate.AtEnd
            end
        end
        songs.CanvasSize=UDim2.fromOffset(0,math.max(#items*44+12,201))
    end
    if saved then
        saved.ChildAdded:Connect(function()
            task.defer(function() if saved.Parent then styleSaved() end end)
        end)
        saved.ChildRemoved:Connect(function()
            task.defer(function() if saved.Parent then styleSaved() end end)
        end)
    end
    if songs then
        songs.ChildAdded:Connect(function()
            task.defer(function() if songs.Parent then styleSongs() end end)
        end)
        songs.ChildRemoved:Connect(function()
            task.defer(function() if songs.Parent then styleSongs() end end)
        end)
    end
    styleSaved();styleSongs()
    getgenv().O_S_V7_LISTS_READY=true
end)
if not OSV7_LISTS_OK then
    getgenv().O_S_V7_LISTS_READY=false
    warn("[FLUX MUSIC PLAYER] Playlist skin: "..tostring(OSV7_LISTS_ERR))
end

frame.Visible = true
Carregar()


--[[
    O|S STUDIOS // V7.2 · DRAG AND SEARCH FIX
    Small-screen safe area, clean left dock, consistent spacing.
    This patch deliberately reuses V7 navigation and playback callbacks.
    It does NOT rebuild audio, download, RGB, or playlist logic.
]]
local OSV71_OK, OSV71_ERROR = pcall(function()
    local TS = game:GetService("TweenService")
    local UIS = game:GetService("UserInputService")
    local GuiService = game:GetService("GuiService")
    local cam = workspace.CurrentCamera
    local white = Color3.fromRGB(244, 248, 255)
    local muted = Color3.fromRGB(151, 164, 188)
    local idle = Color3.fromRGB(31, 39, 61)
    local border = Color3.fromRGB(65, 77, 103)
    local accentBtn = frame:FindFirstChild("YMPNextThemeButton")
    local picker = frame:FindFirstChild("YMPNextThemePicker")
    local search = frame:FindFirstChild("OSV7GlobalSearch")
    local rgb = frame:FindFirstChild("OSV7RGBQuick")
    local shade = frame:FindFirstChild("YMPV3LibraryShade")
    local dockHolder = ScrollNave.Parent
    local navs = {
        Botao1, Botao2, Botao3, Botao4,
        ScrollNave:FindFirstChild("YMPV5NavigationLists"),
        ScrollNave:FindFirstChild("YMPV5NavigationCenter")
    }
    local names = {"INICIO", "PLAYER", "SONIDO", "BUSCAR", "LISTAS", "CENTRO"}
    local function accent()
        return accentBtn and accentBtn.Parent and accentBtn.BackgroundColor3
            or Color3.fromRGB(165, 100, 245)
    end
    local function rounded(obj, pixels)
        if not obj then return end
        local c = obj:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, pixels)
        c.Parent = obj
    end
    -- Previous iterations left decorations and incompatible positions in the dock.
    -- Use one 6-row grid, with a dedicated title above it.
    Navegacao.Position = UDim2.fromOffset(15, 130)
    Navegacao.Size = UDim2.fromOffset(70, 314)
    Navegacao.ClipsDescendants = true
    rounded(Navegacao, 17)
    for _, part in ipairs(Navegacao:GetChildren()) do
        if part:IsA("Frame") and part ~= dockHolder then
            part.Visible = false
        end
    end
    dockHolder.Visible = true
    dockHolder.Position = UDim2.fromOffset(3, 29)
    dockHolder.Size = UDim2.fromOffset(64, 278)
    dockHolder.ClipsDescendants = true
    ScrollNave.Position = UDim2.fromOffset(0, 0)
    ScrollNave.Size = UDim2.fromScale(1, 1)
    ScrollNave.CanvasPosition = Vector2.new(0, 0)
    ScrollNave.CanvasSize = UDim2.fromOffset(0, 0)
    ScrollNave.ScrollBarThickness = 0
    ScrollNave.ScrollingDirection = Enum.ScrollingDirection.Y
    ScrollNave.ClipsDescendants = true

    local dockTitle = Navegacao:FindFirstChild("OSV71DockTitle")
    if not dockTitle then
        dockTitle = Instance.new("TextLabel")
        dockTitle.Name = "OSV71DockTitle"
        dockTitle.BackgroundTransparency = 1
        dockTitle.Text = "MENÚ"
        dockTitle.Font = Enum.Font.GothamBold
        dockTitle.TextSize = 10
        dockTitle.TextColor3 = muted
        dockTitle.TextXAlignment = Enum.TextXAlignment.Center
        dockTitle.ZIndex = 38
        dockTitle.Parent = Navegacao
    end
    dockTitle.Position = UDim2.fromOffset(4, 7)
    dockTitle.Size = UDim2.fromOffset(62, 15)

    local highlight = Navegacao:FindFirstChild("OSV71SelectedLine")
    if not highlight then
        highlight = Instance.new("Frame")
        highlight.Name = "OSV71SelectedLine"
        highlight.BorderSizePixel = 0
        highlight.BackgroundColor3 = accent()
        highlight.Size = UDim2.fromOffset(3, 31)
        highlight.ZIndex = 39
        highlight.Parent = Navegacao
        rounded(highlight, 3)
    end
    -- Button text, icons and touch surfaces all share the exact same coordinates.
    for i, btn in ipairs(navs) do
        if btn then
            btn.Visible = true
            btn.Position = UDim2.fromOffset(4, 5 + (i - 1) * 45)
            btn.Size = UDim2.fromOffset(56, 40)
            btn.BackgroundTransparency = 0
            btn.AutoButtonColor = false
            btn.ClipsDescendants = true
            rounded(btn, 11)
            for _, child in ipairs(btn:GetChildren()) do
                if child:IsA("ImageLabel") then
                    child.Position = UDim2.fromOffset(19, 3)
                    child.Size = UDim2.fromOffset(19, 19)
                    child.BackgroundTransparency = 1
                    child.ImageTransparency = 0
                elseif child:IsA("TextLabel") then
                    if child.Name == "Icon" then
                        -- V5 uses text icons for the final two buttons.
                        child.Position = UDim2.fromOffset(19, 3)
                        child.Size = UDim2.fromOffset(19, 19)
                        child.TextSize = 17
                        child.TextColor3 = white
                        child.TextXAlignment = Enum.TextXAlignment.Center
                    elseif child.Name ~= "OSV71DockTitle" then
                        child.Text = names[i]
                        child.Position = UDim2.fromOffset(2, 25)
                        child.Size = UDim2.fromOffset(52, 11)
                        child.TextSize = 8
                        child.TextScaled = false
                        child.TextTruncate = Enum.TextTruncate.AtEnd
                        child.TextXAlignment = Enum.TextXAlignment.Center
                        child.TextColor3 = white
                        child.Font = Enum.Font.GothamSemibold
                    end
                end
            end
        end
    end
    Botao5.Visible = false
    Botao6.Visible = false
    -- In V7 the RGB toggle was taller than all other elements of the left rail.
    -- Make its size and alignment intentional, while preserving its click handler.
    if rgb then
        rgb.Position = UDim2.fromOffset(15, 70)
        rgb.Size = UDim2.fromOffset(70, 46)
        rgb.TextSize = 10
        rgb.TextWrapped = true
        rounded(rgb, 13)
    end
    if search then
        search.Position = UDim2.fromOffset(98, 65)
        search.Size = UDim2.fromOffset(705, 54)
    end

    local function selectedPage()
        if shade and shade.Visible then return 5 end
        local page = tonumber(n) or 1
        if page == 6 then return 6 end
        return math.clamp(page, 1, 6)
    end
    local lastSelected = nil
    if accentBtn then
        accentBtn:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
            if highlight.Parent then highlight.BackgroundColor3 = accent() end
        end)
    end
    local function repaintDock()
        if not frame.Parent then return end
        local chosen = selectedPage()
        local ac = accent()
        for i, btn in ipairs(navs) do
            if btn and btn.Parent then
                local selected = i == chosen
                btn.BackgroundColor3 = selected and ac:Lerp(idle, 0.71) or idle
                local outline = btn:FindFirstChild("OSV7NavBorder")
                if outline then outline.Color = selected and ac or border end
            end
        end
        if highlight and highlight.Parent then
            highlight.BackgroundColor3 = ac
            local destination = UDim2.fromOffset(1, 29 + 5 + (chosen - 1) * 45 + 5)
            if chosen ~= lastSelected then
                TS:Create(highlight, TweenInfo.new(0.20,
                    Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
                    {Position = destination}):Play()
            else
                highlight.Position = destination
            end
        end
        lastSelected = chosen
    end
    for _, btn in ipairs(navs) do
        if btn then btn.MouseButton1Click:Connect(function() task.defer(repaintDock) end) end
    end
    if shade then
        shade:GetPropertyChangedSignal("Visible"):Connect(function()
            task.defer(repaintDock)
        end)
    end

    -- V7.2: one movement controller, on the upper title bar only.
    -- The former V7.1 input-ended "safe area" routine made the GUI jump
    -- down after every click or upward drag. We intentionally do NOT refit
    -- the window when a touch/mouse gesture finishes.
    local moving = false
    local movingTouch = nil
    local pointerAtStart = nil
    local windowCenterAtStart = nil

    local function vector2(input)
        return Vector2.new(input.Position.X, input.Position.Y)
    end

    local function viewportSize()
        local camera = workspace.CurrentCamera
        return camera and camera.ViewportSize or Vector2.new(1280,720)
    end

    local function centerOfWindow()
        local pos = frame.AbsolutePosition
        local size = frame.AbsoluteSize
        return Vector2.new(pos.X + size.X * frame.AnchorPoint.X,
            pos.Y + size.Y * frame.AnchorPoint.Y)
    end

    local function positionWindowAt(desired)
        -- Clamp directly while dragging. No extra tween or correction on
        -- release, so moving the window upward never pushes it downward.
        local vp = viewportSize()
        local size = frame.AbsoluteSize
        local margin = 6
        local lowX,highX = size.X/2+margin,vp.X-size.X/2-margin
        local lowY,highY = size.Y/2+margin,vp.Y-size.Y/2-margin
        local x = highX >= lowX and math.clamp(desired.X,lowX,highX) or vp.X/2
        local y = highY >= lowY and math.clamp(desired.Y,lowY,highY) or vp.Y/2
        frame.Position = UDim2.fromOffset(math.floor(x+0.5),math.floor(y+0.5))
    end

    local function beginMove(input)
        if moving or not frame.Visible then return end
        local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
        local isTouch = input.UserInputType == Enum.UserInputType.Touch
        if not isMouse and not isTouch then return end
        moving = true
        movingTouch = isTouch and input or nil
        pointerAtStart = vector2(input)
        windowCenterAtStart = centerOfWindow()
        frame:SetAttribute("Blocked",true)
        frame:SetAttribute("Moved",false)
    end

    -- The whole title is a comfortable drag handle, independent of the
    -- player, search field, close button, RGB picker or audio controls.
    if Titulo then
        Titulo.Active = true
        Titulo.InputBegan:Connect(beginMove)
    end
    if TextoTitulo then
        TextoTitulo.Active = true
        TextoTitulo.InputBegan:Connect(beginMove)
    end
    local dragHandle = Instance.new("TextButton")
    dragHandle.Name = "OSV72DragHandle"
    dragHandle.Position = UDim2.fromOffset(433,14)
    dragHandle.Size = UDim2.fromOffset(81,30)
    dragHandle.BackgroundColor3 = Color3.fromRGB(24,30,49)
    dragHandle.BorderSizePixel = 0
    dragHandle.Font = Enum.Font.GothamSemibold
    dragHandle.Text = "MOVER"
    dragHandle.TextColor3 = muted
    dragHandle.TextSize = 10
    dragHandle.AutoButtonColor = false
    dragHandle.ZIndex = 46
    dragHandle.Parent = frame
    rounded(dragHandle,9)
    dragHandle.InputBegan:Connect(beginMove)

    UIS.InputChanged:Connect(function(input)
        if not moving or not frame.Parent then return end
        if movingTouch then
            if input ~= movingTouch then return end
        elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
            return
        end
        local nextPointer = vector2(input)
        local difference = nextPointer-pointerAtStart
        if difference.Magnitude>3 then frame:SetAttribute("Moved",true) end
        positionWindowAt(windowCenterAtStart+difference)
    end)
    UIS.InputEnded:Connect(function(input)
        if not moving then return end
        local released = movingTouch and input==movingTouch
            or (not movingTouch and input.UserInputType==Enum.UserInputType.MouseButton1)
        if released then
            moving = false
            movingTouch = nil
            frame:SetAttribute("Blocked",false)
        end
    end)
    frame:GetPropertyChangedSignal("Visible"):Connect(function()
        if not frame.Visible then
            moving=false
            movingTouch=nil
            frame:SetAttribute("Blocked",false)
        end
    end)
    -- Only a genuine viewport resize may need a new clamp. Ordinary button
    -- presses and releases never move the window.
    local cameraHook
    local function watchSize()
        if cameraHook then cameraHook:Disconnect() end
        local camera=workspace.CurrentCamera
        if camera then
            cameraHook=camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                if not moving and frame.Visible then
                    task.defer(function()
                        if frame.Parent and frame.Visible and not moving then
                            positionWindowAt(centerOfWindow())
                        end
                    end)
                end
            end)
        end
    end
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchSize)
    watchSize()

    -- A compact library row must never leak out under the category controls.
    local libraryHolder = ScrollTodos and ScrollTodos.Parent
    if libraryHolder then
        libraryHolder.Position = UDim2.fromOffset(11, 139)
        libraryHolder.Size = UDim2.fromOffset(355, 140)
        libraryHolder.ClipsDescendants = true
    end
    for _, scroll in ipairs({ScrollTodos, ScrollMusicas, ScrollVideos,
                            ScrollRoblox, ScrollFav, ScrollLocal, ScrollPesquisa}) do
        if scroll and scroll.Parent then
            scroll.ClipsDescendants = true
            scroll.ScrollingDirection = Enum.ScrollingDirection.Y
            scroll.ScrollBarThickness = 3
        end
    end

    if TextoTitulo then
        TextoTitulo.RichText = true
        TextoTitulo.Text = "⚡ <b>FLUX</b> <font color=\"rgb(0,212,255)\">MUSIC PLAYER</font>"
        TextoTitulo.Font = Enum.Font.GothamBlack
        TextoTitulo.TextSize = 18
        TextoTitulo.TextTruncate = Enum.TextTruncate.AtEnd
    end
    local badge = frame:FindFirstChild("YMPNextBadge")
    if badge then badge.Text = "FLUX 7.2" end
    local status = frame:FindFirstChild("YMPNextStatus")
    if status then status.Text = "⚡ FLUX MUSIC PLAYER" end
    local v7Footer = frame:FindFirstChild("YMPNextVersion")
    if v7Footer and v7Footer:IsA("TextLabel") then
        v7Footer.Text = "FLUX 7.2"
    end
    repaintDock()
    getgenv().O_S_V71_READY = true
    getgenv().O_S_V72_READY = true
end)
if not OSV71_OK then
    getgenv().O_S_V71_READY = false
    warn("[FLUX MUSIC PLAYER] Interface polish: " .. tostring(OSV71_ERROR))
end
]=====]

local musicPlayerLoaded = false
local musicPlayerActive = false
local musicMuted = false
local onMusicMuteChanged = nil
local onMusicActiveChanged = nil

local function setMusicMuted(state)
    musicMuted = state == true
    if getgenv then
        getgenv().FLUX_MUSIC_MUTED = musicMuted
        if type(getgenv().FLUX_MUSIC_SET_MUTE) == "function" then
            pcall(getgenv().FLUX_MUSIC_SET_MUTE, musicMuted)
        end
    end
    if onMusicMuteChanged then onMusicMuteChanged(musicMuted) end
end

local function setMusicPlayerEnabled(state)
    musicPlayerActive = state == true
    if onMusicActiveChanged then onMusicActiveChanged(musicPlayerActive) end
    if musicPlayerActive then
        if not musicPlayerLoaded then
            musicPlayerLoaded = true
            task.spawn(function()
                local loader = loadstring or load
                if type(loader) == "function" then
                    local fn, err = loader(MUSIC_PLAYER_SOURCE)
                    if fn then
                        local okRun, runErr = pcall(fn)
                        if not okRun then
                            warn("[Música] Error al ejecutar: " .. tostring(runErr))
                            musicPlayerLoaded = false
                            musicPlayerActive = false
                            if onMusicActiveChanged then onMusicActiveChanged(false) end
                        else
                            if musicMuted then
                                task.delay(0.8, function()
                                    if getgenv and type(getgenv().FLUX_MUSIC_SET_MUTE) == "function" then
                                        pcall(getgenv().FLUX_MUSIC_SET_MUTE, true)
                                    end
                                end)
                            end
                        end
                    else
                        warn("[Música] Error de compilación: " .. tostring(err))
                        musicPlayerLoaded = false
                        musicPlayerActive = false
                        if onMusicActiveChanged then onMusicActiveChanged(false) end
                    end
                end
            end)
        else
            if getgenv and getgenv().YMP_GUI and getgenv().YMP_GUI.Parent then
                getgenv().YMP_GUI.Enabled = true
            end
        end
    else
        if getgenv and getgenv().YMP_GUI and getgenv().YMP_GUI.Parent then
            getgenv().YMP_GUI.Enabled = false
        end
    end
end

-- ============================================================
-- MÓDULO PING & SERVER POSITION TRACKER
-- ============================================================
local pingEnabled = Config.pingEnabled
local showTrail = Config.showTrail
local showBillboard = Config.showBillboard
local pingHistory = {}
local currentTrail = nil
local currentAtt0 = nil
local currentAtt1 = nil

if workspace:FindFirstChild("ServerPosMarker") then
    workspace.ServerPosMarker:Destroy()
end

local marker = Instance.new("Part")
marker.Name = "ServerPosMarker"
marker.Size = Vector3.new(2, 5, 2)
marker.Anchored = true
marker.CanCollide = false
marker.CanQuery = false
marker.CanTouch = false
marker.Material = Enum.Material.Neon
marker.Transparency = 0.45
marker.Color = Color3.fromRGB(0, 255, 100)
marker.Parent = workspace

local billboard = Instance.new("BillboardGui")
billboard.Name = "PingBillboard"
billboard.Size = UDim2.new(0, 150, 0, 36)
billboard.StudsOffset = Vector3.new(0, 3.6, 0)
billboard.AlwaysOnTop = true
billboard.Enabled = showBillboard
billboard.Parent = marker

local billLabel = Instance.new("TextLabel")
billLabel.Size = UDim2.new(1, 0, 1, 0)
billLabel.BackgroundTransparency = 1
billLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
billLabel.TextStrokeTransparency = 0.5
billLabel.Font = Enum.Font.GothamBold
billLabel.TextSize = 13
billLabel.Text = "-- ms | 0 studs"
billLabel.Parent = billboard

local function setupTrail(hrp)
    if hrp:FindFirstChild("PingTrail") then
        currentTrail = hrp.PingTrail
        currentAtt0 = hrp:FindFirstChild("PingTrailAtt0")
        currentAtt1 = hrp:FindFirstChild("PingTrailAtt1")
        return
    end
    local att0 = Instance.new("Attachment")
    att0.Name = "PingTrailAtt0"
    att0.Position = Vector3.new(0, 1.5, 0)
    att0.Parent = hrp

    local att1 = Instance.new("Attachment")
    att1.Name = "PingTrailAtt1"
    att1.Position = Vector3.new(0, -1.5, 0)
    att1.Parent = hrp

    local trail = Instance.new("Trail")
    trail.Name = "PingTrail"
    trail.Attachment0 = att0
    trail.Attachment1 = att1
    trail.FaceCamera = true
    trail.LightEmission = 1
    trail.Enabled = pingEnabled and showTrail
    trail.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.2),
        NumberSequenceKeypoint.new(1, 0.85)
    })
    trail.Parent = hrp

    currentAtt0 = att0
    currentAtt1 = att1
    currentTrail = trail
end

local function getPingMs()
    local ok, ping = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(ping) == "number" and ping > 0 then return ping end
    local ok2, ping2 = pcall(function() return LP:GetNetworkPing() * 1000 end)
    return (ok2 and type(ping2) == "number") and ping2 or 0
end

local function updatePingVisualsState()
    marker.Transparency = pingEnabled and 0.45 or 1
    billboard.Enabled = pingEnabled and showBillboard
    if currentTrail then currentTrail.Enabled = pingEnabled and showTrail end
end

-- ============================================================
-- FUNCIONES UTILITY Y EXECUTE STEAL (V1 90% | V2 80% | V3 90%)
-- ============================================================
local function isMyPlotByName(plotName)
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return false end
    local plot = plots:FindFirstChild(plotName)
    if not plot then return false end
    local sign = plot:FindFirstChild("PlotSign")
    if sign then
        local yb = sign:FindFirstChild("YourBase")
        if yb and yb:IsA("BillboardGui") then return yb.Enabled == true end
    end
    return false
end

local function findNearestPrompt()
    local char = LP.Character
    if not char then return nil, nil end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return nil, nil end
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return nil, nil end

    local maxDetectDist = (currentMode == "V3") and Steal.V3TriggerRadius or Steal.StealRadius
    local nearestPrompt, nearestDist, nearestName = nil, math.huge, nil

    for _, plot in ipairs(plots:GetChildren()) do
        if isMyPlotByName(plot.Name) then continue end
        local pods = plot:FindFirstChild("AnimalPodiums")
        if not pods then continue end
        for _, pod in ipairs(pods:GetChildren()) do
            pcall(function()
                local base = pod:FindFirstChild("Base")
                local spawn = base and base:FindFirstChild("Spawn")
                if spawn then
                    local dist = (spawn.Position - root.Position).Magnitude
                    if dist < nearestDist and dist <= maxDetectDist then
                        local att = spawn:FindFirstChild("PromptAttachment")
                        if att then
                            for _, child in ipairs(att:GetChildren()) do
                                if child:IsA("ProximityPrompt") and child.ActionText and child.ActionText:find("Steal") then
                                    nearestPrompt = child
                                    nearestDist = dist
                                    nearestName = pod.Name
                                    break
                                end
                            end
                        end
                    end
                end
            end)
        end
    end

    return nearestPrompt, nearestName
end

local function executeSteal(prompt, podName)
    if isStealing then return end

    if not Steal.Data[prompt] then
        Steal.Data[prompt] = { hold = {}, trigger = {}, ready = true }
        pcall(function()
            if getconnections then
                for _, c in ipairs(getconnections(prompt.PromptButtonHoldBegan)) do
                    if c.Function then table.insert(Steal.Data[prompt].hold, c.Function) end
                end
                for _, c in ipairs(getconnections(prompt.Triggered)) do
                    if c.Function then table.insert(Steal.Data[prompt].trigger, c.Function) end
                end
            end
        end)
    end

    local data = Steal.Data[prompt]
    if not data.ready then return end
    data.ready = false
    isStealing = true

    updateProgressVisuals(0, "Cargando...")

    local modeAtStart = currentMode

    task.spawn(function()
        for _, f in ipairs(data.hold) do task.spawn(f) end

        local startTime = tick()
        local duration = Steal.StealDuration
        local promptFired = false

        -- ====================================================
        -- MODO V3: 90%, activa <=14 studs, espera <=9 studs
        -- ====================================================
        if modeAtStart == "V3" then
            local stopAt = V3_STOP_RATIO
            while isStealing and Steal.AutoStealEnabled do
                local t = tick() - startTime
                if t >= autoGrabStopTime then break end
                local p = math.clamp(t / duration, 0, 1)
                updateProgressVisuals(p, "Cargando (V3)...")
                if not prompt.Parent or not prompt.Parent.Parent then break end
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                if hrp and (hrp.Position - prompt.Parent.Parent.Position).Magnitude > Steal.StealRadius then break end
                task.wait()
            end

            updateProgressVisuals(stopAt, "Esperando acercarse...")

            local t2 = tick()
            while isStealing and Steal.AutoStealEnabled do
                if tick() - t2 > 2.2 then
                    data.ready = true
                    isStealing = false
                    updateProgressVisuals(0, "Buscando objetivo...")
                    local np, nn = findNearestPrompt()
                    if np then executeSteal(np, nn) end
                    return
                end
                if not prompt.Parent or not prompt.Parent.Parent then break end
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local d = (hrp.Position - prompt.Parent.Parent.Position).Magnitude
                    if d <= autoGrabStopRadius then break end
                    if d > Steal.StealRadius then
                        data.ready = true
                        isStealing = false
                        updateProgressVisuals(0, "Buscando objetivo...")
                        return
                    end
                end
                task.wait()
            end

            if isStealing and Steal.AutoStealEnabled then
                local fs = tick()
                local fd = math.max(duration - autoGrabStopTime, 0.05)
                while true do
                    local fp = math.clamp((tick() - fs) / fd, 0, 1)
                    updateProgressVisuals(stopAt + fp * (1 - stopAt), "Completando robo...")
                    if fp >= 1 and not promptFired then
                        promptFired = true
                        pcall(function()
                            for _, f in ipairs(data.trigger) do task.spawn(f) end
                            local r = ReplicatedStorage:FindFirstChild("StealAnimal")
                            if r and podName then r:FireServer(podName) end
                            if prompt then prompt:Fire() end
                        end)
                        break
                    end
                    task.wait()
                end
            end

            updateProgressVisuals(0, Steal.AutoStealEnabled and "Buscando objetivo..." or "Inactivo")
            data.ready = true
            isStealing = false
            return
        end

        -- ====================================================
        -- MODO V2: 80%
        -- ====================================================
        if modeAtStart == "V2" then
            local stopProgress = V2_STOP_RATIO
            while isStealing and Steal.AutoStealEnabled do
                local elapsed = tick() - startTime
                if elapsed >= autoGrabStopTime then break end
                local prog = math.clamp((elapsed / autoGrabStopTime) * stopProgress, 0, stopProgress)
                updateProgressVisuals(prog, "Cargando (V2)...")
                if not prompt.Parent or not prompt.Parent.Parent then break end
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                if hrp and (hrp.Position - prompt.Parent.Parent.Position).Magnitude > Steal.StealRadius then break end
                task.wait()
            end

            updateProgressVisuals(stopProgress, "Esperando acercarse...")

            local phase2Timeout = math.max(2.99 - autoGrabStopTime - math.max(duration - autoGrabStopTime, 0), 0.05)
            local phase2Start = tick()
            while isStealing and Steal.AutoStealEnabled do
                if tick() - phase2Start >= phase2Timeout then
                    updateProgressVisuals(0, "Buscando objetivo...")
                    data.ready = true
                    isStealing = false
                    task.wait()
                    local newPrompt, newName = findNearestPrompt()
                    if newPrompt then executeSteal(newPrompt, newName) end
                    return
                end
                if not prompt.Parent or not prompt.Parent.Parent then
                    isStealing = false
                    updateProgressVisuals(0, "Buscando objetivo...")
                    data.ready = true
                    return
                end
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local dist = (hrp.Position - prompt.Parent.Parent.Position).Magnitude
                    if dist <= autoGrabStopRadius then break
                    elseif dist > Steal.StealRadius then
                        isStealing = false
                        updateProgressVisuals(0, "Buscando objetivo...")
                        data.ready = true
                        return
                    end
                end
                task.wait()
            end

            if isStealing and Steal.AutoStealEnabled then
                local fillStart = tick()
                local fillDuration = math.max(duration - autoGrabStopTime, 0.05)
                while true do
                    local fp = math.clamp((tick() - fillStart) / fillDuration, 0, 1)
                    updateProgressVisuals(stopProgress + fp * (1 - stopProgress), "Completando robo...")
                    if fp >= 1 and not promptFired then
                        promptFired = true
                        pcall(function()
                            for _, f in ipairs(data.trigger) do task.spawn(f) end
                            local remote = ReplicatedStorage:FindFirstChild("StealAnimal")
                            if remote and podName then remote:FireServer(podName) end
                            if prompt then prompt:Fire() end
                        end)
                        break
                    end
                    task.wait()
                end
            end

            updateProgressVisuals(0, Steal.AutoStealEnabled and "Buscando objetivo..." or "Inactivo")
            data.ready = true
            isStealing = false
            return
        end

        -- ====================================================
        -- MODO V1: 90%
        -- ====================================================
        local pauseRatio = V1_STOP_PERCENT / 100
        local stopTime = duration * pauseRatio
        local phase = 1
        local phase2Started = false
        local phase2StartTime = 0
        local phase2Timeout = math.max(2.99 - stopTime - math.max(duration - stopTime, 0), 0.05)

        while isStealing and Steal.AutoStealEnabled and phase == 1 do
            local elapsed = tick() - startTime
            if elapsed >= stopTime then
                phase = 2
                phase2Started = true
                phase2StartTime = tick()
                break
            end
            updateProgressVisuals(math.clamp(elapsed / duration, 0, pauseRatio), "Cargando (V1)...")
            if not prompt.Parent or not prompt.Parent.Parent then break end
            local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if hrp and (hrp.Position - prompt.Parent.Parent.Position).Magnitude > Steal.StealRadius then break end
            task.wait()
        end

        if phase2Started then updateProgressVisuals(pauseRatio, "Esperando acercarse...") end

        while isStealing and Steal.AutoStealEnabled and phase == 2 do
            if tick() - phase2StartTime >= phase2Timeout then
                updateProgressVisuals(0, "Buscando objetivo...")
                data.ready = true
                isStealing = false
                task.wait()
                local newPrompt, newName = findNearestPrompt()
                if newPrompt then executeSteal(newPrompt, newName) end
                return
            end
            if not prompt.Parent or not prompt.Parent.Parent then
                isStealing = false
                updateProgressVisuals(0, "Buscando objetivo...")
                data.ready = true
                return
            end
            local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if hrp then
                local dist = (hrp.Position - prompt.Parent.Parent.Position).Magnitude
                if dist <= autoGrabStopRadius then phase = 3; break
                elseif dist > Steal.StealRadius then
                    isStealing = false
                    updateProgressVisuals(0, "Buscando objetivo...")
                    data.ready = true
                    return
                end
            end
            task.wait()
        end

        if isStealing and Steal.AutoStealEnabled and phase == 3 then
            local fillStart = tick()
            local fillDuration = math.max(duration - stopTime, 0.05)
            while true do
                local fp = math.clamp((tick() - fillStart) / fillDuration, 0, 1)
                updateProgressVisuals(pauseRatio + fp * (1 - pauseRatio), "Completando robo...")
                if fp >= 1 and not promptFired then
                    promptFired = true
                    pcall(function()
                        for _, f in ipairs(data.trigger) do task.spawn(f) end
                        local remote = ReplicatedStorage:FindFirstChild("StealAnimal")
                        if remote and podName then remote:FireServer(podName) end
                        if prompt then prompt:Fire() end
                    end)
                    break
                end
                task.wait()
            end
        end

        updateProgressVisuals(0, Steal.AutoStealEnabled and "Buscando objetivo..." or "Inactivo")
        data.ready = true
        isStealing = false
    end)
end

local function startAutoSteal()
    if Conns.autoSteal then return end
    if statusLbl then statusLbl.Text = "Buscando objetivo..." end
    Conns.autoSteal = RunService.Heartbeat:Connect(function()
        if not Steal.AutoStealEnabled or isStealing then return end
        local p, n = findNearestPrompt()
        if p then executeSteal(p, n) end
    end)
end

local function stopAutoSteal()
    if Conns.autoSteal then
        Conns.autoSteal:Disconnect()
        Conns.autoSteal = nil
    end
    isStealing = false
    if progressFill then
        tween(progressFill, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.new(0, 0, 1, 0) })
    end
    if progressKnob then
        tween(progressKnob, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.new(0, 0, 0.5, 0) })
    end
    if progressPct then progressPct.Text = "0%" end
    if statusLbl then statusLbl.Text = "Inactivo" end
end

local function setAutoStealState(state)
    Steal.AutoStealEnabled = state == true
    if Steal.AutoStealEnabled then
        startAutoSteal()
    else
        stopAutoSteal()
    end
    if onAutoStealChanged then onAutoStealChanged(Steal.AutoStealEnabled) end
end

-- ============================================================
-- INTRO ANIMADA (4 SEGUNDOS - "FLUX DUELS" / "creador Dªnī")
-- ============================================================
local function playIntro(gui, onComplete)
    local completed = false
    local function finishIntro()
        if completed then return end
        completed = true
        if onComplete then onComplete() end
    end

    local overlay = Instance.new("Frame")
    overlay.Name = "FluxIntroOverlay"
    overlay.Size = UDim2.new(1, 0, 1, 0)
    overlay.BackgroundColor3 = Color3.fromRGB(6, 4, 12)
    overlay.BackgroundTransparency = 1
    overlay.BorderSizePixel = 0
    overlay.ZIndex = 100
    overlay.Parent = gui

    local centerHolder = Instance.new("Frame")
    centerHolder.AnchorPoint = Vector2.new(0.5, 0.5)
    centerHolder.Size = UDim2.new(0, 460, 0, 140)
    centerHolder.Position = UDim2.new(0.5, 0, 0.5, 0)
    centerHolder.BackgroundTransparency = 1
    centerHolder.ZIndex = 101
    centerHolder.Parent = overlay

    local introScale = Instance.new("UIScale")
    introScale.Scale = 0.8
    introScale.Parent = centerHolder

    local introTitle = Instance.new("TextLabel")
    introTitle.AnchorPoint = Vector2.new(0.5, 0.5)
    introTitle.Size = UDim2.new(1, 0, 0, 64)
    introTitle.Position = UDim2.new(0.5, 0, 0.38, 16)
    introTitle.BackgroundTransparency = 1
    introTitle.Text = "FLUX DUELS"
    introTitle.TextColor3 = COLORS.TextMain
    introTitle.TextTransparency = 1
    introTitle.Font = Enum.Font.GothamBlack
    introTitle.TextSize = 52
    introTitle.ZIndex = 102
    introTitle.Parent = centerHolder

    local introGrad = Instance.new("UIGradient")
    introGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, COLORS.AccentBright),
        ColorSequenceKeypoint.new(0.5, COLORS.TextMain),
        ColorSequenceKeypoint.new(1, COLORS.Accent)
    })
    introGrad.Offset = Vector2.new(-0.6, 0)
    introGrad.Parent = introTitle

    local introTitleStroke = Instance.new("UIStroke")
    introTitleStroke.Color = COLORS.Accent
    introTitleStroke.Thickness = 2
    introTitleStroke.Transparency = 1
    introTitleStroke.Parent = introTitle

    local accentLine = Instance.new("Frame")
    accentLine.AnchorPoint = Vector2.new(0.5, 0.5)
    accentLine.Size = UDim2.new(0, 0, 0, 3)
    accentLine.Position = UDim2.new(0.5, 0, 0.64, 0)
    accentLine.BackgroundColor3 = COLORS.AccentBright
    accentLine.BackgroundTransparency = 1
    accentLine.BorderSizePixel = 0
    accentLine.ZIndex = 102
    accentLine.Parent = centerHolder
    Instance.new("UICorner", accentLine).CornerRadius = UDim.new(1, 0)

    local lineGrad = Instance.new("UIGradient")
    lineGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.2, 0),
        NumberSequenceKeypoint.new(0.8, 0),
        NumberSequenceKeypoint.new(1, 1)
    })
    lineGrad.Parent = accentLine

    local introSub = Instance.new("TextLabel")
    introSub.AnchorPoint = Vector2.new(0.5, 0.5)
    introSub.Size = UDim2.new(1, 0, 0, 22)
    introSub.Position = UDim2.new(0.5, 0, 0.80, 8)
    introSub.BackgroundTransparency = 1
    introSub.Text = "creador Dªnī"
    introSub.TextColor3 = COLORS.AccentBright
    introSub.TextTransparency = 1
    introSub.Font = Enum.Font.GothamBold
    introSub.TextSize = 15
    introSub.ZIndex = 102
    introSub.Parent = centerHolder

    task.delay(4.2, function()
        finishIntro()
        if overlay and overlay.Parent then overlay:Destroy() end
    end)

    task.spawn(function()
        tween(overlay, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.42 })
        tween(introScale, TweenInfo.new(0.75, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 })
        tween(introTitle, TweenInfo.new(0.7, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
            TextTransparency = 0,
            Position = UDim2.new(0.5, 0, 0.38, 0)
        })
        tween(introTitleStroke, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { Transparency = 0.45 })

        task.wait(0.45)

        tween(accentLine, TweenInfo.new(0.65, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
            Size = UDim2.new(0, 240, 0, 3),
            BackgroundTransparency = 0
        })
        tween(introSub, TweenInfo.new(0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
            TextTransparency = 0.05,
            Position = UDim2.new(0.5, 0, 0.80, 0)
        })
        tween(introGrad, TweenInfo.new(2.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
            Offset = Vector2.new(0.6, 0)
        })

        task.wait(2.75)

        tween(introScale, TweenInfo.new(0.7, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Scale = 1.08 })
        tween(introTitle, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 })
        tween(introTitleStroke, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 })
        tween(introSub, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 })
        tween(accentLine, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
            Size = UDim2.new(0, 0, 0, 3),
            BackgroundTransparency = 1
        })
        tween(overlay, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 })

        task.wait(0.45)
        finishIntro()
        task.wait(0.35)
        if overlay and overlay.Parent then overlay:Destroy() end
    end)
end

-- ============================================================
-- HELPER: SWITCH ANIMADO (AUTO-ACTUALIZA VISUAL + CALLBACK)
-- ============================================================
local function createSwitch(parent, initialState, onToggle)
    local track = Instance.new("TextButton")
    track.Size = UDim2.new(0, 46, 0, 24)
    track.BackgroundColor3 = initialState and COLORS.On or COLORS.Off
    track.Text = ""
    track.AutoButtonColor = false
    track.Active = true
    track.ZIndex = 45
    track.Parent = parent
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local stroke = Instance.new("UIStroke")
    stroke.Color = initialState and COLORS.AccentBright or COLORS.AccentDark
    stroke.Thickness = 1.4
    stroke.Parent = track

    local knob = Instance.new("Frame")
    knob.AnchorPoint = Vector2.new(0, 0.5)
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.Position = initialState and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
    knob.BackgroundColor3 = COLORS.TextMain
    knob.BorderSizePixel = 0
    knob.ZIndex = 46
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local state = initialState == true

    local function setVisual(newState)
        state = newState == true
        tween(track, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
            BackgroundColor3 = state and COLORS.On or COLORS.Off
        })
        tween(stroke, TweenInfo.new(0.18), {
            Color = state and COLORS.AccentBright or COLORS.AccentDark
        })
        tween(knob, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
            Position = state and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
        })
    end

    track.Activated:Connect(function()
        playClickSound()
        local nextState = not state
        setVisual(nextState)
        if onToggle then onToggle(nextState) end
    end)

    return track, setVisual
end

-- ============================================================
-- EXØTIC ANTI-LOGGER V8 • Ajustes de FLUX
-- Solo señales locales. No revierte intercambios ni garantiza detectar envíos ocultos.
-- ============================================================
local function mountAntiLogger(ui, page, bar, addOptionRow)
    local player = LP
    local row, border, status = addOptionRow(page, "Anti-logger  ·  EXØTIC", "Iniciando…", 116)
    row.Name = "AntiLogger"
    row.LayoutOrder = -1
    status.Name = "Estado"
    status.Size = UDim2.new(1, -158, 0, 14)
    status.TextTruncate = Enum.TextTruncate.AtEnd
    local host = ui.Parent
    local root = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5)
    if not root or not host or ui.Parent ~= host then
        row.Size = UDim2.new(1, 0, 0, 44)
        status.Text = "Monitor no disponible"
        return
    end

    local modes = {"Envío + estado", "Solo estado", "Solo envío"}
    local prefs = Config.antiLogger
    local sessionKey = "FluxAntiLoggerSession1"
    local cached = root:GetAttribute(sessionKey)
    if type(cached) == "string" then
        local m, e, a = cached:match("^([123])([01])([01])$")
        if m then prefs.mode, prefs.enabled, prefs.autoExit = tonumber(m), e == "1", a == "1" end
    end
    local mode, enabled, autoExit = prefs.mode, prefs.enabled, prefs.autoExit
    local stopped, leaving, failed = false, false, false
    local phase, source, seen = "unknown", "", false
    local brief, alarmSerial = false, 0
    local amber, red = Color3.fromRGB(255, 202, 118), Color3.fromRGB(255, 116, 145)

    local function mounted()
        return not stopped and ui.Parent == host and row.Parent == page and root.Parent == player
    end
    local function active()
        return enabled and not leaving and mounted()
    end

    local function label(parent, name, x, y, w, h, size, color, font)
        local l = Instance.new("TextLabel")
        l.Name = name
        l.Size = UDim2.new(0, w, 0, h)
        l.Position = UDim2.new(0, x, 0, y)
        l.BackgroundTransparency = 1
        l.Text = ""
        l.TextColor3 = color
        l.Font = font or Enum.Font.GothamBold
        l.TextSize = size
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.TextTruncate = Enum.TextTruncate.AtEnd
        l.ZIndex = parent.ZIndex + 1
        l.Parent = parent
        return l
    end

    -- Entre OPCIONES y el ping, visible también con el menú plegado.
    local mini = label(bar, "EstadoAntiLogger", 106, 0, 124, 26, 10, COLORS.TextMuted)
    mini.TextXAlignment = Enum.TextXAlignment.Center
    local hint = label(row, "Detalle", 12, 92, 244, 18, 10, COLORS.TextMuted, Enum.Font.GothamMedium)
    local storage = label(row, "Guardado", 0, 92, 90, 18, 10, COLORS.TextMuted)
    storage.Position = UDim2.new(1, -102, 0, 92)
    storage.TextXAlignment = Enum.TextXAlignment.Right
    storage.Text = (cached or type(writefile) ~= "function") and "Solo sesión" or "Ajustes locales"

    local function button(name, x, y, w, h)
        local b = Instance.new("TextButton")
        b.Name = name
        b.Size = UDim2.new(0, w, 0, h)
        b.Position = UDim2.new(0, x, 0, y)
        b.BackgroundColor3 = COLORS.BgSecondary
        b.BorderSizePixel = 0
        b.Text = ""
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = COLORS.AccentBright
        b.AutoButtonColor = false
        b.Active = true
        b.ZIndex = 41
        b.Parent = row
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 9)
        local edge = Instance.new("UIStroke")
        edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        edge.Color = COLORS.AccentDark
        edge.Thickness = 1.2
        edge.Parent = b
        return b, edge
    end
    local function choice(name, caption, x)
        local b, edge = button(name, x, 44, 165, 44)
        label(b, "Titulo", 10, 5, 120, 13, 10, COLORS.TextMuted).Text = caption
        local value = label(b, "Valor", 10, 19, 132, 20, 12, COLORS.TextMain, Enum.Font.GothamBlack)
        label(b, "Cambiar", 144, 0, 17, 44, 18, COLORS.AccentBright).Text = "›"
        return b, value, edge
    end
    local modeBtn, modeText = choice("Modo", "Modo", 10)
    local actionBtn, actionText, actionEdge = choice("Accion", "Acción", 183)
    local test = button("Prueba", 0, 6, 69, 32)
    test.Position = UDim2.new(1, -136, 0, 6)
    test.Text = "Prueba"

    local function save()
        prefs.mode, prefs.enabled, prefs.autoExit = mode, enabled, autoExit
        local cache = string.format("%d%d%d", mode, enabled and 1 or 0, autoExit and 1 or 0)
        local sessionOK = pcall(function() root:SetAttribute(sessionKey, cache) end)
        local saved = saveConfig()
        if saved and type(readfile) == "function" and type(isfile) == "function" then
            local ok, current = pcall(function() return HS:JSONDecode(readfile(CONFIG_FILE)).antiLogger end)
            saved = ok and type(current) == "table" and current.mode == mode
                and current.enabled == enabled and current.autoExit == autoExit
        else
            saved = false
        end
        if not mounted() then return end
        if saved then pcall(function() root:SetAttribute(sessionKey, nil) end) end
        storage.Text = saved and "Guardado" or (sessionOK and "Solo sesión" or "Sin guardar")
        storage.TextColor3 = saved and COLORS.Success or amber
    end

    local testing, testResult = false, nil
    local function paint()
        if not mounted() then return end
        local caption, detail, color = "SIN SEÑAL", "Sin dato local", amber
        if not enabled then
            caption, detail, color = "OFF", "En pausa", COLORS.TextMuted
        elseif failed then
            caption, detail, color = "ERROR", "Falló la salida", red
        elseif leaving then
            caption, detail, color = "SALIENDO", "Trade detectado", red
        elseif phase == "active" then
            caption, detail, color = "EN TRADE", source, red
        elseif brief then
            caption, detail, color = "ENVÍO", "Solicitud detectada", amber
        elseif phase == "waiting" then
            caption, detail = "SOLICITUD", source
        elseif seen then
            caption, detail = "TRADE VISTO", "Sesión anterior"
        elseif phase == "idle" then
            caption, detail, color = "INACTIVO", source, COLORS.Success
        elseif source ~= "" then
            detail = "Sin confirmar"
        end
        mini.Text = "AL · " .. caption
        mini.TextColor3 = color
        status.Text = caption .. (detail ~= "" and " · " .. detail or "")
        status.TextColor3 = color
        border.Color = (failed or leaving or phase == "active") and red
            or (enabled and COLORS.AccentBright or COLORS.AccentDark)
        modeText.Text = modes[mode]
        actionText.Text = autoExit and "Salida auto." or "Solo aviso"
        actionText.TextColor3 = autoExit and amber or COLORS.AccentBright
        actionEdge.Color = autoExit and amber or COLORS.AccentDark
        if failed then
            hint.Text = "Sal manualmente y revisa tus intercambios"
        elseif testing then
            hint.Text = testResult or "Simulando 6 casos sin enviar nada…"
        elseif phase == "active" and not autoExit and mode ~= 3 then
            hint.Text = "Si eliges salida auto. ahora, te desconectarás"
        elseif not enabled then
            hint.Text = "Activa el interruptor para vigilar los trades"
        elseif autoExit then
            hint.Text = ({"Salir al enviar o entrar en un trade", "Salir al entrar en un trade", "Salir al enviar una solicitud"})[mode]
        else
            hint.Text = ({"Avisar al enviar o entrar en un trade", "Avisar al entrar en un trade", "Avisar al enviar una solicitud"})[mode]
        end
    end

    local function clearBrief()
        alarmSerial = alarmSerial + 1
        brief = false
    end
    local function react(reason, inSession)
        if not active() or (inSession and mode == 3) or (not inSession and mode == 2) then return end
        if not autoExit then
            if not inSession then
                clearBrief()
                local current = alarmSerial
                brief = true
                task.delay(3, function()
                    if current == alarmSerial and mounted() then brief = false paint() end
                end)
            end
            paint()
            return
        end
        leaving = true
        paint()
        local event = inSession and "Estado de trade activo" or "Posible envío de trade"
        local ok = pcall(function()
            player:Kick("EXØTIC • " .. event .. ". " .. reason .. ". Revisa tus intercambios.")
        end)
        if not ok then
            leaving, failed = false, true
            paint()
        end
    end
    local function leave(reason) react(reason, false) end
    local function checkCurrent()
        paint()
        if phase == "active" then react(source, true) end
    end
    local function onPhase(nextPhase, detail)
        if not active() then return end
        local entered = nextPhase == "active" and phase ~= "active"
        phase, source = nextPhase, detail
        if entered then
            seen = true
            clearBrief()
        end
        paint()
        if entered then react(detail, true) end
    end

    local function key(s)
        if type(s) ~= "string" or #s > 200 then return "" end
        return (s:lower():gsub("<[^>]+>", ""):gsub("ó","o"):gsub("Ó","o"):gsub("í","i"):gsub("Í","i"):gsub("[^a-z0-9]", ""))
    end

    local explicit = {
        sendtrade = true, sendtraderequest = true, sendtradeinvite = true,
        sendtradeinvitation = true, requesttrade = true, enviartrade = true,
        enviarintercambio = true, enviarsolicituddeintercambio = true,
        enviarsolicituddetrade = true, invitaraintercambiar = true,
    }
    local inList = {
        send = true, sendbutton = true, buttonsend = true, enviar = true,
        invite = true, invitar = true, sendrequest = true, enviarsolicitud = true,
        trade = true, intercambiar = true,
    }
    local sent = {
        sent = true, invited = true, requestsent = true, invitesent = true,
        tradesent = true, traderequestsent = true, tradeinvitesent = true,
        enviado = true, enviada = true, solicitudenviada = true,
        invitacionenviada = true, tradeenviado = true,
        solicituddeintercambioenviada = true, solicituddetradeenviada = true,
    }
    local otherAction = {
        accept=true, aceptar=true, decline=true, rechazar=true, reject=true,
        cancel=true, cancelar=true, ready=true, listo=true, confirm=true,
        confirmar=true, offer=true, oferta=true, search=true, buscar=true,
        cancelrequest=true, cancelarsolicitud=true, canceltrade=true, cancelarintercambio=true,
        accepttrade=true, declinetrade=true, aceptarintercambio=true, rechazarintercambio=true,
    }

    -- La acción no depende del destinatario. Al clasificar los contenedores
    -- se omite el nombre de la fila, que puede coincidir con una palabra del menú.
    local rows = {list = true, players = true, playerlist = true, jugadores = true}
    local function noticeName(name)
        return name:find("notif", 1, true) or name:find("toast", 1, true)
            or name:find("notice", 1, true) or name:find("aviso", 1, true)
            or name:find("alert", 1, true)
    end

    -- Clasifica por separado los botones, la lista de jugadores y los avisos.
    -- Ningún botón de una notificación cuenta como una pulsación de envío.
    local function context(obj)
        local ownName = key(obj.Name)
        if ownName:find("incoming",1,true) or ownName:find("received",1,true)
            or ownName:find("recibid",1,true) or ownName:find("entrante",1,true)
            or ownName:find("template",1,true) or ownName:find("history",1,true)
            or ownName:find("historial",1,true) or ownName:find("plantilla",1,true) then return false, false, false end
        local list, trades, players, notice = false, false, false, false
        local ancestor = obj.Parent
        while ancestor and ancestor ~= root do
            if ancestor == ui then return false, false, false end
            local inRow = ancestor.Parent and rows[key(ancestor.Parent.Name)]
            local name = inRow and "" or key(ancestor.Name)
            if name:find("chat", 1, true) or name:find("duel", 1, true)
                or name:find("history", 1, true) or name:find("historial", 1, true)
                or name:find("incoming", 1, true) or name:find("received", 1, true)
                or name:find("recibid", 1, true) or name:find("entrante", 1, true)
                or name:find("inbox", 1, true) or name:find("template", 1, true)
                or name:find("plantilla", 1, true) or name:find("example", 1, true)
                or name:find("tutorial", 1, true) or name:find("settings", 1, true)
                or name:find("ajustes", 1, true) then return false, false, false end
            if noticeName(name) then notice = true end
            if name == "tradeplayerlist" or name == "tradeplayerslist" then list = true end
            if name:find("trade", 1, true) or name:find("trading", 1, true)
                or name:find("intercambio", 1, true) then trades = true end
            if name == "players" or name == "playerlist" or name == "jugadores" then
                players = true
            end
            ancestor = ancestor.Parent
        end
        if ancestor ~= root then return false, false, false end
        if noticeName(ownName) then notice = true end
        return not notice, not notice and (list or (trades and players)),
            notice or trades or list, notice
    end

    local function isButton(obj)
        return obj and (obj:IsA("TextButton") or obj:IsA("ImageButton"))
    end

    local function looksLikeSend(obj)
        local allowed, playerList = context(obj)
        if not allowed then return false end
        local name = key(obj.Name)
        local text = obj:IsA("TextButton") and key(obj.Text) or ""
        if text == "" and playerList then
            local caption = obj:FindFirstChildWhichIsA("TextLabel")
            if caption then text = key(caption.Text) end
        end
        if otherAction[name] or otherAction[text] or sent[name] or sent[text] then return false end
        if text:find("cancel",1,true) or text:find("accept",1,true) or text:find("aceptar",1,true)
            or text:find("decline",1,true) or text:find("rechazar",1,true) then return false end
        if explicit[name] or explicit[text] then return true end
        return playerList and (inList[name] or inList[text])
    end

    -- Frases de ejemplo en español e inglés. Deben coincidir con el mensaje
    -- completo. No basta con encontrar «enviada» o el nombre de otro jugador.
    local es = {
        ["solicitud de intercambio enviada"] = true,
        ["intercambio enviado"] = true,
        ["has enviado una invitación de intercambio"] = true,
        ["has enviado un intercambio"] = true,
        ["solicitud de trade enviada"] = true,
        ["invitación de intercambio enviada"] = true,
        ["has enviado una solicitud de intercambio"] = true,
        ["has enviado una solicitud de trade"] = true,
        ["enviaste una solicitud de intercambio"] = true,
        ["enviaste una solicitud de trade"] = true,
    }
    local en = {
        ["trade request sent"] = true,
        ["trade invite sent"] = true,
        ["trade request successfully sent"] = true,
        ["you sent a trade invite"] = true,
        ["you have sent a trade invite"] = true,
        ["trade invitation sent"] = true,
        ["you sent a trade request"] = true,
        ["you have sent a trade request"] = true,
        ["sent a trade request"] = true,
    }
    local function outgoing(text)
        if type(text) ~= "string" or #text < 16 or #text > 320 then return false end
        local msg = text:lower():gsub("Ó", "ó"):gsub("<[^>]+>", "")
        msg = msg:gsub("%s+", " "):gsub("^%s+", ""):gsub("^¡%s*", ""):gsub("[!%.%s]+$", "")
        if es[msg] or en[msg] then return true, false end
        local prefix, who = msg:match("^(.+) a (@?[%w_]+)$")
        if not prefix or not es[prefix] then
            prefix, who = msg:match("^(.+) to (@?[%w_]+)$")
            if not prefix or not en[prefix] then return false end
        end
        if who == "you" or who == "ti" or who == "me" or who == "mí" then return false end
        local n = #who - (who:sub(1,1) == "@" and 1 or 0)
        return n >= 1 and n <= 20, true
    end

    local function sendControl(obj)
        local b = obj
        while b and b ~= root and not isButton(b) do b = b.Parent end
        if not b or b == root then return false end
        local allowed, playerList = context(b)
        local name = key(b.Name)
        return allowed and playerList and (inList[name] or explicit[name])
    end

    -- Señales de envío heredadas. Se filtran por separado del estado de la sesión.

    local flags = {
        traderequestsent=true, tradeinvitesent=true, hasoutgoingtrade=true,
        hasoutgoingtraderequest=true, sendingtraderequest=true, outgoingtradeactive=true,
        solicituddeintercambioenviada=true, tradeenviado=true,
    }
    local targets = {
        outgoingtradetarget=true, outgoingtradetargetid=true, outgoingtraderequest=true,
        outgoingtradeuserid=true, pendingoutgoingtrade=true, traderequestsentto=true,
        tradeinvitesentto=true, enviadotradea=true,
    }
    local states = {
        traderequeststate=true, traderequeststatus=true, tradeinvitestatus=true,
        tradestatus=true, tradestate=true, estadointercambio=true,
    }
    local groups = {trade=true, trades=true, trading=true, tradestate=true, traderequests=true,
        tradedata=true, intercambios=true}
    local function kindOf(name, inTrade)
        local k = key(name)
        if flags[k] or (inTrade and (k == "requestsent" or k == "invitesent")) then return "flag" end
        if targets[k] or (inTrade and (k == "outgoingtargetid" or k == "outgoingrequest")) then return "target" end
        if states[k] or (inTrade and (k == "requeststate" or k == "requeststatus")) then return "state" end
    end

    local function isOutgoing(kind, v)
        if not kind or v == nil then return false end
        if kind == "state" then
            local k = key(v)
            return sent[k] == true or k == "outgoing" or k == "outgoingpending"
                or k == "requestsending" or k == "solicitudsaliente"
        end
        if type(v) == "boolean" then return v end
        if type(v) == "number" then return v > 0 and (kind == "target" or v == 1) end
        if kind == "target" and typeof(v) == "Instance" then return v:IsA("Player") and v ~= player end
        if type(v) ~= "string" then return false end
        if kind == "target" and v:match("^%d+$") then return tonumber(v) > 0 end
        if kind == "target" and v:match("^@[%w_]+$") and #v <= 21 then return true end
        local k = key(v)
        return k == "true" or k == "1" or k == "outgoing" or sent[k] == true
    end

    local function newSignal(kind, old, current)
        return isOutgoing(kind, current) and (not isOutgoing(kind, old)
            or (kind == "target" and old ~= current))
    end

    -- Los nombres de estos campos son ejemplos, no una API específica de un juego.
    -- Solo se consideran fuentes del jugador local, su personaje y su Humanoid.
    local flagKeys = {
        intrade=true, isintrade=true, intrading=true, istrading=true, trading=true,
        isintrading=true, tradingactive=true, activetrade=true, tradeactive=true,
        istradeactive=true, tradeinprogress=true, istradeinprogress=true,
        intradesession=true, tradesessionactive=true, isintradesession=true,
        entrade=true, enintercambio=true, intercambioactivo=true, intercambiando=true,
    }
    local statusKeys = {
        tradestatus=true, tradestate=true, tradephase=true, tradingstate=true,
        tradingstatus=true, tradesessionstate=true, tradesessionstatus=true,
        estadotrade=true, estadodeintercambio=true, estadointercambio=true,
    }
    local genericKeys = {
        state=true, status=true, estado=true, playerstate=true, playerstatus=true,
        activity=true, currentstate=true, currentactivity=true, characterstate=true,
    }
    local partnerKeys = {tradingwith=true, currenttradepartner=true, activetradepartner=true,
        tradingwithuserid=true, currenttradepartnerid=true}
    local dataFolders = {data=true, playerdata=true, states=true, status=true,
        state=true, flags=true, attributes=true, values=true, datos=true, estados=true}
    local phaseWords = {
        intrade=true, trading=true, tradingsession=true, intrading=true, tradesessionactive=true,
        intradesession=true, tradeactive=true, activetrade=true, tradeinprogress=true,
        entrade=true, enintercambio=true, intercambiando=true, intercambioactivo=true,
    }
    local waitingWords = {
        pending=true, incoming=true, received=true, requested=true, requestreceived=true,
        incomingrequest=true, invitereceived=true, waiting=true, outgoing=true,
        pendingrequest=true, invited=true, solicitudpendiente=true, pendiente=true,
        solicitudrecibida=true, recibida=true, entrante=true,
    }
    local idleWords = {
        idle=true, inactive=true, notrading=true, nottrading=true, notintrade=true,
        declined=true, cancelled=true, canceled=true, rejected=true, complete=true,
        completed=true, closed=true, ended=true, expired=true, finished=true, none=true,
        ["false"]=true, ["0"]=true, inactivo=true, cancelado=true, finalizado=true,
    }
    local function sessionKind(name, inside)
        local k = key(name)
        if flagKeys[k] or (inside and (k == "insession" or k == "sessionactive")) then return "flag" end
        if statusKeys[k] or (inside and (k == "state" or k == "status" or k == "phase" or k == "estado")) then
            return "status"
        end
        if partnerKeys[k] then return "partner" end
        if genericKeys[k] then return "generic" end
    end

    local function classify(kind,v)
        if not kind or v == nil then return nil end
        if kind == "partner" then
            -- Ni el destinatario de una solicitud ni una invitación son un compañero activo.
            if typeof(v) == "Instance" and v:IsA("Player") and v ~= player then return "active" end
            if type(v) == "number" and v > 0 and v ~= player.UserId then return "active" end
            if type(v) == "string" and v:match("^%d+$") and #v <= 16 then
                local id=tonumber(v)
                if id > 0 and id ~= player.UserId then return "active" end
            end
            return nil
        end
        local k = key(v)
        -- Un estado genérico debe mencionar el intercambio explícitamente.
        if phaseWords[k] then return "active" end
        if kind == "generic" then return nil end
        if kind == "status" and type(v) == "boolean" then return v and "active" or "idle" end
        if kind == "flag" then
            if v == true or v == 1 or k == "true" or k == "1" then return "active" end
            if v == false or v == 0 then return "idle" end
        end
        if k == "active" or k == "inprogress" or k == "enprogreso" or k == "activo" then return "active" end
        if idleWords[k] then return "idle" end
        if waitingWords[k] or sent[k] then return "waiting" end
        return "unknown"
    end

    -- Agrega fuentes independientes. Una bandera en falso no oculta otra en verdadero.
    -- Cada cambio o eliminación vuelve a calcular el estado sin sondear por fotograma.
    local ranks = {idle=1, unknown=2, waiting=3, active=4}
    local tagNames = {"InTrade","IsInTrade","Trading","IsTrading","TradeActive","TradeInProgress","EnTrade","EnIntercambio"}
    local function watchData(subject, report, publish, full)
        local alive, building = true, true
        local sources, owners, tagConnections = {}, {}, {}
        local lastPhase, lastDetail
        local function refresh()
            if not alive or building then return end
            local code, detail, rank = "unknown", "", 0
            for _, entry in pairs(sources) do
                local r = ranks[entry.phase]
                if r > rank or (r == rank and entry.detail < detail) then
                    code, detail, rank = entry.phase, entry.detail, r
                end
            end
            if lastPhase ~= code or lastDetail ~= detail then
                lastPhase, lastDetail = code, detail
                publish(code, detail)
            end
        end
        local function put(slot, code, detail)
            if not alive then return end
            local prev = sources[slot]
            if not code and not prev then return end
            if prev and prev.phase == code and prev.detail == detail then return end
            sources[slot] = code and {phase=code, detail=detail} or nil
            refresh()
        end
        local function short(place, name)
            -- Solo muestra el nombre del campo, nunca el valor o el destinatario.
            local label = key(name)
            if name:match("^[%w_]+$") then label = name end
            if #label > 15 then label = label:sub(1,14) .. "…" end
            return place .. " · " .. label
        end
        local function attach(holder,inside,place,depth,fresh,main)
            local dead, entries, children, tagged = false, {}, {}, {}
            local function signal(name)
                local outbound = kindOf(name,inside)
                local session = sessionKind(name,inside)
                if not (outbound or session) then return nil end
                return {out=outbound, phase=session, label=short(place,name)}
            end
            local function set(entry,value,isInitial)
                local old = entry.value
                entry.value = value
                put(entry,classify(entry.phase,value),entry.label)
                if not isInitial and newSignal(entry.out,old,value) then
                    report("Señal de envío en " .. entry.label)
                end
            end
            local function attribute(name,initial)
                if dead or not alive then return end
                local field = entries[name] or signal(name)
                if not field then return end
                local v=holder:GetAttribute(name)
                entries[name] = v ~= nil and field or nil
                set(field,v,initial)
            end
            local attr=holder.AttributeChanged:Connect(function(name) attribute(name,false) end)
            for name in pairs(holder:GetAttributes()) do attribute(name,not fresh) end

            -- Solo etiquetas presentes en el jugador propio, su personaje o su Humanoid.
            if full and main then
                local function tagChange(name,has)
                    if dead or not alive then return end
                    local slot = tagged[name] or {}
                    tagged[name] = has and slot or nil
                    put(slot,has and "active" or nil,short(place,name))
                end
                owners[holder]=tagChange
                for _,name in ipairs(tagNames) do
                    if holder:HasTag(name) then tagChange(name,true) end
                end
            end
            local function add(obj,new)
                if dead or not alive or children[obj] or obj.Parent ~= holder then return end
                if place == "PJ" and main and obj:IsA("Humanoid") then
                    children[obj]=attach(obj,false,"Hum",0,new,true)
                    return
                end
                if depth < 3 and obj:IsA("Folder") then
                    local k=key(obj.Name)
                    if groups[k] or dataFolders[k] then
                        children[obj]=attach(obj,inside or groups[k] == true,place,depth+1,new,false)
                    end
                    return
                end
                if not obj:IsA("ValueBase") then return end
                local entry=signal(obj.Name)
                -- Puede replicarse el objeto antes de asignarle su nombre definitivo.
                if not entry and obj.Name ~= obj.ClassName then return end
                local live, original=true, obj.Name
                local c=obj.Changed:Connect(function(v)
                    if not live or dead or not alive or not entry or obj.Parent ~= holder or obj.Name ~= original then return end
                    set(entry,v,false)
                end)
                local rename=obj:GetPropertyChangedSignal("Name"):Connect(function()
                    if not live or dead or not alive or obj.Parent ~= holder then return end
                    if entry then put(entry,nil) end
                    original=obj.Name
                    entry=signal(original)
                    if entry then set(entry,obj.Value,true) end
                end)
                children[obj]=function()
                    live=false
                    c:Disconnect()
                    rename:Disconnect()
                    if entry then put(entry,nil) end
                end
                if entry then set(entry,obj.Value,not new) end
            end
            local added=holder.ChildAdded:Connect(function(obj) add(obj,true) end)
            local removed=holder.ChildRemoved:Connect(function(obj)
                if children[obj] then children[obj]() children[obj]=nil end
            end)
            for _,obj in ipairs(holder:GetChildren()) do add(obj,fresh) end
            return function()
                if dead then return end
                dead=true
                owners[holder]=nil
                attr:Disconnect()
                added:Disconnect()
                removed:Disconnect()
                for _,dispose in pairs(children) do dispose() end
                for _,entry in pairs(entries) do put(entry,nil) end
                for _,slot in pairs(tagged) do put(slot,nil) end
            end
        end


        local char, unbindChar, charAdded, charRemoved
        local function bindChar(nextChar)
            if char == nextChar or not alive then return end
            local wasBuilding = building
            building=true
            if unbindChar then unbindChar() unbindChar=nil end
            char=nextChar
            if char then unbindChar=attach(char,false,"PJ",0,false,true) end
            building=wasBuilding
            refresh()
        end
        local unbind=attach(subject,false,"Tú",0,false,true)
        if full then
            charAdded=subject.CharacterAdded:Connect(bindChar)
            charRemoved=subject.CharacterRemoving:Connect(function(removedChar)
                if removedChar == char then bindChar(nil) end
            end)
            bindChar(subject.Character)
            local tags=game:GetService("CollectionService")
            for _, name in ipairs(tagNames) do
                local function statusFor(obj)
                    local handler=owners[obj]
                    if alive and handler then handler(name,obj:HasTag(name)) end
                end
                table.insert(tagConnections,tags:GetInstanceAddedSignal(name):Connect(statusFor))
                table.insert(tagConnections,tags:GetInstanceRemovedSignal(name):Connect(statusFor))
            end
        end
        building=false
        refresh()
        return function()
            if not alive then return end
            alive=false
            if charAdded then charAdded:Disconnect() charRemoved:Disconnect() end
            for _,c in ipairs(tagConnections) do c:Disconnect() end
            if unbindChar then unbindChar() end
            unbind()
        end
    end

    -- Interfaz. Los controles que ya existían al encender se toman como referencia.
    -- Los cambios de texto también se observan en ventanas ocultas.
    local function watchGui()
        local watching, dead = {}, false
        local function forget(obj)
            local list = watching[obj]
            if list then
                watching[obj] = nil
                for _, c in ipairs(list) do c:Disconnect() end
            end
        end
        local function watch(obj, added)
            if dead or not active() or watching[obj] or obj:IsDescendantOf(ui) then return end
            if not isButton(obj) and not obj:IsA("TextLabel") then return end
            local list = {}
            local function valid()
                return not dead and active() and watching[obj] == list and obj:IsDescendantOf(root)
            end
            local allowed, playerList, canConfirm, notification = context(obj)
            if isButton(obj) and allowed then
                local function clicked()
                    if valid() and looksLikeSend(obj) then leave("Has activado el botón de envío") end
                end
                table.insert(list, obj.Activated:Connect(clicked))
                table.insert(list, obj.MouseButton1Click:Connect(clicked))
            end
            if (obj:IsA("TextButton") or obj:IsA("TextLabel")) and (playerList or canConfirm) then
                local lastSent = sent[key(obj.Text)] == true
                if added and obj:IsA("TextLabel") and canConfirm then
                    local confirmed, addressed = outgoing(obj.Text)
                    if confirmed and (addressed or notification) then leave("Aviso de solicitud enviada") end
                end
                table.insert(list, obj:GetPropertyChangedSignal("Text"):Connect(function()
                    if not valid() then return end
                    local now = sent[key(obj.Text)] == true
                    local changed = now and not lastSent
                    lastSent = now
                    if changed and sendControl(obj) then
                        leave("El botón ha pasado a enviado")
                    elseif obj:IsA("TextLabel") and outgoing(obj.Text) and select(3, context(obj)) then
                        leave("El juego muestra un aviso de envío")
                    end
                end))
            end
            if #list > 0 then watching[obj] = list end
        end
        local added = root.DescendantAdded:Connect(function(obj) watch(obj, true) end)
        local removed = root.DescendantRemoving:Connect(forget)
        for _, obj in ipairs(root:GetDescendants()) do watch(obj, false) end
        return function()
            dead = true
            added:Disconnect()
            removed:Disconnect()
            for obj in pairs(watching) do forget(obj) end
        end
    end

    -- «Solo estado» no necesita observar textos ni botones del juego.
    local disposeGui, disposeData, systemListener
    local function stopOutgoing()
        if disposeGui then disposeGui() disposeGui = nil end
        if systemListener then systemListener:Disconnect() systemListener = nil end
    end
    local function syncOutgoing()
        if not active() or mode == 2 then stopOutgoing() return end
        if disposeGui then return end
        disposeGui = watchGui()
        local ok, listener = pcall(function()
            return game:GetService("TextChatService").MessageReceived:Connect(function(msg)
                if not active() or msg.TextSource or not msg.TextChannel then return end
                if msg.TextChannel.Name == "RBXSystem" and outgoing(msg.Text) then
                    leave("Aviso de envío del sistema")
                end
            end)
        end)
        if ok then systemListener = listener end
    end
    local function pause()
        stopOutgoing()
        if disposeData then disposeData() disposeData = nil end
        clearBrief()
        phase, source, failed, seen = "unknown", "", false, false
    end
    local function start()
        if not active() or disposeData then return end
        disposeData = watchData(player, leave, onPhase, true)
        syncOutgoing()
    end

    -- La simulación trabaja con una carpeta local aislada. No llama a react() ni a Kick().
    local cleanSample
    test.Activated:Connect(function()
        if not mounted() or testing or leaving then return end
        playClickSound()
        testing = true
        test.Text = "…"
        paint()
        local sample = Instance.new("Folder")
        local state = Instance.new("StringValue")
        state.Name, state.Value = "TradeState", "Pending"
        state.Parent = sample
        local hits, session = 0, "unknown"
        local dispose = watchData(sample, function() hits = hits + 1 end, function(s) session = s end, false)
        local cases = {
            outgoing("Solicitud de intercambio enviada a @Prueba") == true,
            not outgoing("Prueba te ha enviado una solicitud de intercambio"),
            not newSignal("state", "Sent", "Cancelled"),
            session == "waiting",
            classify(sessionKind("InTrade", false), true) == "active",
        }
        cleanSample = function()
            cleanSample = nil
            dispose()
            sample:Destroy()
        end
        state.Value = "Trading"
        task.delay(0.4, function()
            if not cleanSample then return end
            cases[6] = session == "active" and hits == 0
            cleanSample()
            if not mounted() then return end
            local passed = 0
            for _, ok in ipairs(cases) do if ok then passed = passed + 1 end end
            test.Text = passed .. "/6"
            testResult = "Simulación local · No comprueba el juego"
            test.TextColor3 = passed == 6 and COLORS.Success or red
            paint()
            task.delay(3, function()
                if not mounted() then return end
                testing, testResult = false, nil
                test.Text, test.TextColor3 = "Prueba", COLORS.AccentBright
                paint()
            end)
        end)
    end)

    local function shutdown()
        if stopped then return end
        stopped = true
        pause()
        if cleanSample then cleanSample() end
    end
    ui.Destroying:Connect(shutdown)
    row.AncestryChanged:Connect(function()
        if not mounted() then shutdown() end
    end)

    local toggle, showEnabled
    toggle, showEnabled = createSwitch(row, enabled, function(nextState)
        if not mounted() or leaving then showEnabled(enabled) return end
        enabled = nextState
        if enabled then start() else pause() end
        paint()
        save()
    end)
    toggle.Name = "Interruptor"
    toggle.AnchorPoint = Vector2.new(1, 0.5)
    toggle.Position = UDim2.new(1, -10, 0, 22)

    local function selectChoice(btn, update)
        btn.Activated:Connect(function()
            if not mounted() or leaving then return end
            playClickSound()
            btn.BackgroundColor3 = COLORS.AccentDark
            tween(btn, TweenInfo.new(0.21, Enum.EasingStyle.Quad), {BackgroundColor3 = COLORS.BgSecondary})
            clearBrief()
            failed = false
            update()
            syncOutgoing()
            save()
            checkCurrent()
        end)
    end
    selectChoice(modeBtn, function() mode = mode % #modes + 1 end)
    selectChoice(actionBtn, function() autoExit = not autoExit end)
    paint()
    if enabled then start() end
end

-- ============================================================
-- CREAR GUI FUSIONADA (AUTO STEAL + EXPANSIÓN SUAVE + HELP BUTTONS)
-- ============================================================
local function createGUI()
    local CoreGui = game:GetService("CoreGui")
    for _, name in ipairs({"FluxDuelsHub", "FluxAutoSteal", "Unknown", "PingTrackerGUI", "KinjapanAutoGrab", "AutoStealBar"}) do
        local old = CoreGui:FindFirstChild(name)
        if old then old:Destroy() end
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "FluxDuelsHub"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = CoreGui

    local viewport = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
    local currentGuiScale = math.clamp(Config.guiScale or 1.0, 0.5, 1.0)
    local hubKeyCode = keyNameToEnum(Config.hubKeybind, Enum.KeyCode.RightShift)
    local antiBatKeyCode = keyNameToEnum(Config.antiBatKeybind, Enum.KeyCode.B)
    local musicMuteKeyCode = keyNameToEnum(Config.musicMuteKeybind, Enum.KeyCode.M)
    local listeningFor = nil
    local refreshKeybindButtons = nil

    local targetPos = Config.pos
        and UDim2.new(Config.pos.xs, Config.pos.xo, Config.pos.ys, Config.pos.yo)
        or UDim2.new(0.5, 0, 0.08, 0)

    local COLLAPSED_H = 88
    local EXPANDED_H = math.min(342, math.max(260, math.floor(viewport.Y * 0.70)))
    local isExpanded = false

    -- Contenedor raíz (sin recortar, agrupa el panel fusionado y los Help Buttons a la derecha)
    local rootContainer = Instance.new("Frame")
    rootContainer.Name = "FluxRoot"
    rootContainer.AnchorPoint = Vector2.new(0.5, 0)
    rootContainer.Size = UDim2.new(0, 386, 0, COLLAPSED_H)
    rootContainer.Position = UDim2.new(targetPos.X.Scale, targetPos.X.Offset, -0.18, 0)
    rootContainer.BackgroundTransparency = 1
    rootContainer.ClipsDescendants = false
    rootContainer.Visible = false
    rootContainer.ZIndex = 10
    rootContainer.Parent = gui

    local rootScale = Instance.new("UIScale")
    rootScale.Scale = currentGuiScale
    rootScale.Parent = rootContainer

    -- ========================================================
    -- 1. PANEL PRINCIPAL FUSIONADO (SE AMPLÍA HACIA ABAJO)
    -- ========================================================
    local mainContainer = Instance.new("Frame")
    mainContainer.Name = "MainFusedPanel"
    mainContainer.Size = UDim2.new(1, 0, 0, COLLAPSED_H)
    mainContainer.Position = UDim2.new(0, 0, 0, 0)
    mainContainer.BackgroundColor3 = COLORS.Bg
    mainContainer.BorderSizePixel = 0
    mainContainer.ClipsDescendants = true
    mainContainer.ZIndex = 15
    mainContainer.Parent = rootContainer
    Instance.new("UICorner", mainContainer).CornerRadius = UDim.new(0, 22)

    local mainGrad = Instance.new("UIGradient")
    mainGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 13, 42)),
        ColorSequenceKeypoint.new(0.35, Color3.fromRGB(13, 9, 24)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 7, 19))
    })
    mainGrad.Rotation = 90
    mainGrad.Parent = mainContainer

    local mainStroke = Instance.new("UIStroke")
    mainStroke.Color = COLORS.Accent
    mainStroke.Thickness = 2
    mainStroke.Transparency = 0.2
    mainStroke.Parent = mainContainer

    -- Zona superior: AUTO STEAL (62px de alto, arrastrable cuando el candado está abierto)
    local topBar = Instance.new("Frame")
    topBar.Name = "AutoStealTop"
    topBar.Size = UDim2.new(1, 0, 0, 62)
    topBar.Position = UDim2.new(0, 0, 0, 0)
    topBar.BackgroundTransparency = 1
    topBar.Active = true
    topBar.ZIndex = 20
    topBar.Parent = mainContainer

    -- Botón Circular ON / OFF
    local toggleBtn = Instance.new("TextButton")
    toggleBtn.AnchorPoint = Vector2.new(0.5, 0.5)
    toggleBtn.Size = UDim2.new(0, 44, 0, 44)
    toggleBtn.Position = UDim2.new(0, 31, 0.5, 0)
    toggleBtn.BackgroundColor3 = COLORS.Off
    toggleBtn.Text = "OFF"
    toggleBtn.TextColor3 = COLORS.TextMuted
    toggleBtn.Font = Enum.Font.GothamBlack
    toggleBtn.TextSize = 13
    toggleBtn.AutoButtonColor = false
    toggleBtn.ZIndex = 22
    toggleBtn.Parent = topBar
    Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(1, 0)

    local toggleStroke = Instance.new("UIStroke")
    toggleStroke.Color = COLORS.AccentDark
    toggleStroke.Thickness = 2
    toggleStroke.Parent = toggleBtn

    local statusDot = Instance.new("Frame")
    statusDot.AnchorPoint = Vector2.new(0.5, 0.5)
    statusDot.Size = UDim2.new(0, 8, 0, 8)
    statusDot.Position = UDim2.new(0.84, 0, 0.16, 0)
    statusDot.BackgroundColor3 = COLORS.TextMuted
    statusDot.BorderSizePixel = 0
    statusDot.ZIndex = 23
    statusDot.Parent = toggleBtn
    Instance.new("UICorner", statusDot).CornerRadius = UDim.new(1, 0)

    local dotStroke = Instance.new("UIStroke")
    dotStroke.Color = COLORS.Bg
    dotStroke.Thickness = 1.6
    dotStroke.Parent = statusDot

    -- Zona central Auto Steal
    local centerArea = Instance.new("Frame")
    centerArea.Size = UDim2.new(0, 266, 0, 48)
    centerArea.Position = UDim2.new(0, 62, 0, 7)
    centerArea.BackgroundTransparency = 1
    centerArea.ZIndex = 21
    centerArea.Parent = topBar

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 108, 0, 18)
    title.BackgroundTransparency = 1
    title.Text = "AUTO STEAL"
    title.TextColor3 = COLORS.TextMain
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.ZIndex = 22
    title.Parent = centerArea

    local titleGrad = Instance.new("UIGradient")
    titleGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, COLORS.TextMain),
        ColorSequenceKeypoint.new(1, COLORS.AccentBright)
    })
    titleGrad.Parent = title

    local radBadge = Instance.new("Frame")
    radBadge.Size = UDim2.new(0, 42, 0, 18)
    radBadge.Position = UDim2.new(0, 114, 0, 0)
    radBadge.BackgroundColor3 = COLORS.BgSecondary
    radBadge.BorderSizePixel = 0
    radBadge.ZIndex = 22
    radBadge.Parent = centerArea
    Instance.new("UICorner", radBadge).CornerRadius = UDim.new(1, 0)

    local radStroke = Instance.new("UIStroke")
    radStroke.Color = COLORS.AccentDark
    radStroke.Thickness = 1.2
    radStroke.Parent = radBadge

    local progressRadLbl = Instance.new("TextLabel")
    progressRadLbl.Size = UDim2.new(1, 0, 1, 0)
    progressRadLbl.BackgroundTransparency = 1
    progressRadLbl.Text = "R:14"
    progressRadLbl.TextColor3 = COLORS.AccentBright
    progressRadLbl.Font = Enum.Font.GothamBlack
    progressRadLbl.TextSize = 10
    progressRadLbl.ZIndex = 23
    progressRadLbl.Parent = radBadge

    -- Selector V1 | V2 | V3
    local modeBox = Instance.new("Frame")
    modeBox.Size = UDim2.new(0, 98, 0, 18)
    modeBox.AnchorPoint = Vector2.new(1, 0)
    modeBox.Position = UDim2.new(1, 0, 0, 0)
    modeBox.BackgroundColor3 = COLORS.BgSecondary
    modeBox.BorderSizePixel = 0
    modeBox.ZIndex = 22
    modeBox.Parent = centerArea
    Instance.new("UICorner", modeBox).CornerRadius = UDim.new(1, 0)

    local modeStroke = Instance.new("UIStroke")
    modeStroke.Color = COLORS.AccentDark
    modeStroke.Thickness = 1.2
    modeStroke.Parent = modeBox

    local modeSlider = Instance.new("Frame")
    modeSlider.Size = UDim2.new(1/3, -2, 1, -4)
    modeSlider.Position = UDim2.new(0, 1, 0, 2)
    modeSlider.BackgroundColor3 = COLORS.Accent
    modeSlider.BorderSizePixel = 0
    modeSlider.ZIndex = 23
    modeSlider.Parent = modeBox
    Instance.new("UICorner", modeSlider).CornerRadius = UDim.new(1, 0)

    local modeBtns = {}
    for i, mName in ipairs({"V1", "V2", "V3"}) do
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1/3, 0, 1, 0)
        b.Position = UDim2.new((i - 1) / 3, 0, 0, 0)
        b.BackgroundTransparency = 1
        b.Text = mName
        b.TextColor3 = COLORS.TextMuted
        b.Font = Enum.Font.GothamBold
        b.TextSize = 10
        b.Active = true
        b.ZIndex = 24
        b.Parent = modeBox
        modeBtns[mName] = b
    end

    statusLbl = Instance.new("TextLabel")
    statusLbl.Size = UDim2.new(0.74, 0, 0, 14)
    statusLbl.Position = UDim2.new(0, 1, 0, 21)
    statusLbl.BackgroundTransparency = 1
    statusLbl.Text = "Inactivo"
    statusLbl.TextColor3 = COLORS.TextMuted
    statusLbl.Font = Enum.Font.GothamMedium
    statusLbl.TextSize = 10
    statusLbl.TextXAlignment = Enum.TextXAlignment.Left
    statusLbl.ZIndex = 22
    statusLbl.Parent = centerArea

    progressPct = Instance.new("TextLabel")
    progressPct.Size = UDim2.new(0.26, 0, 0, 14)
    progressPct.Position = UDim2.new(0.74, 0, 0, 21)
    progressPct.BackgroundTransparency = 1
    progressPct.Text = "0%"
    progressPct.TextColor3 = COLORS.TextMain
    progressPct.Font = Enum.Font.GothamBlack
    progressPct.TextSize = 11
    progressPct.TextXAlignment = Enum.TextXAlignment.Right
    progressPct.ZIndex = 22
    progressPct.Parent = centerArea

    local barBg = Instance.new("Frame")
    barBg.Size = UDim2.new(1, 0, 0, 8)
    barBg.Position = UDim2.new(0, 0, 0, 38)
    barBg.BackgroundColor3 = COLORS.BgSecondary
    barBg.BorderSizePixel = 0
    barBg.ZIndex = 22
    barBg.Parent = centerArea
    Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)

    local barStroke = Instance.new("UIStroke")
    barStroke.Color = COLORS.AccentDark
    barStroke.Thickness = 1.2
    barStroke.Parent = barBg

    progressFill = Instance.new("Frame")
    progressFill.Size = UDim2.new(0, 0, 1, 0)
    progressFill.BackgroundColor3 = COLORS.Accent
    progressFill.BorderSizePixel = 0
    progressFill.ZIndex = 23
    progressFill.Parent = barBg
    Instance.new("UICorner", progressFill).CornerRadius = UDim.new(1, 0)

    local fillGrad = Instance.new("UIGradient")
    fillGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, COLORS.AccentDark),
        ColorSequenceKeypoint.new(0.55, COLORS.Accent),
        ColorSequenceKeypoint.new(1, COLORS.AccentBright)
    })
    fillGrad.Parent = progressFill

    progressKnob = Instance.new("Frame")
    progressKnob.AnchorPoint = Vector2.new(0.5, 0.5)
    progressKnob.Size = UDim2.new(0, 12, 0, 12)
    progressKnob.Position = UDim2.new(0, 0, 0.5, 0)
    progressKnob.BackgroundColor3 = COLORS.TextMain
    progressKnob.BorderSizePixel = 0
    progressKnob.ZIndex = 24
    progressKnob.Parent = barBg
    Instance.new("UICorner", progressKnob).CornerRadius = UDim.new(1, 0)

    local knobStroke = Instance.new("UIStroke")
    knobStroke.Color = COLORS.Accent
    knobStroke.Thickness = 1.8
    knobStroke.Parent = progressKnob

    -- Candado en extremo derecho
    local isLocked = Config.isLocked
    local lockBtn = Instance.new("TextButton")
    lockBtn.AnchorPoint = Vector2.new(0.5, 0.5)
    lockBtn.Size = UDim2.new(0, 36, 0, 36)
    lockBtn.Position = UDim2.new(1, -29, 0.5, 0)
    lockBtn.BackgroundColor3 = isLocked and COLORS.BgSecondary or COLORS.Accent
    lockBtn.Text = isLocked and "🔒" or "🔓"
    lockBtn.TextColor3 = COLORS.AccentBright
    lockBtn.Font = Enum.Font.GothamBlack
    lockBtn.TextSize = 15
    lockBtn.AutoButtonColor = false
    lockBtn.Active = true
    lockBtn.ZIndex = 22
    lockBtn.Parent = topBar
    Instance.new("UICorner", lockBtn).CornerRadius = UDim.new(1, 0)

    local lockStroke = Instance.new("UIStroke")
    lockStroke.Color = isLocked and COLORS.AccentDark or COLORS.AccentBright
    lockStroke.Thickness = 1.6
    lockStroke.Parent = lockBtn

    -- ========================================================
    -- 2. ZONA TÁCTIL FUSIONADA PARA DESPLEGAR HACIA ABAJO + PING & FPS
    -- ========================================================
    local topDivider = Instance.new("Frame")
    topDivider.Size = UDim2.new(1, -24, 0, 1)
    topDivider.Position = UDim2.new(0, 12, 0, 61)
    topDivider.BackgroundColor3 = COLORS.AccentDark
    topDivider.BackgroundTransparency = 0.35
    topDivider.BorderSizePixel = 0
    topDivider.ZIndex = 22
    topDivider.Parent = mainContainer

    local expandZone = Instance.new("TextButton")
    expandZone.Name = "ExpandZone"
    expandZone.Size = UDim2.new(1, 0, 0, 26)
    expandZone.Position = UDim2.new(0, 0, 0, 62)
    expandZone.BackgroundColor3 = COLORS.BgPanel
    expandZone.BackgroundTransparency = 0.25
    expandZone.BorderSizePixel = 0
    expandZone.Text = ""
    expandZone.AutoButtonColor = false
    expandZone.Active = true
    expandZone.ZIndex = 25
    expandZone.Parent = mainContainer

    local expandLbl = Instance.new("TextLabel")
    expandLbl.Size = UDim2.new(0, 88, 1, 0)
    expandLbl.Position = UDim2.new(0, 16, 0, 0)
    expandLbl.BackgroundTransparency = 1
    expandLbl.Text = "▾  OPCIONES"
    expandLbl.TextColor3 = COLORS.AccentBright
    expandLbl.Font = Enum.Font.GothamBlack
    expandLbl.TextSize = 11
    expandLbl.TextXAlignment = Enum.TextXAlignment.Left
    expandLbl.ZIndex = 26
    expandLbl.Parent = expandZone

    -- Indicador limpio de Ping (sin bordes blancos) + FPS a la derecha
    local pingCleanLbl = Instance.new("TextLabel")
    pingCleanLbl.Size = UDim2.new(0, 74, 1, 0)
    pingCleanLbl.Position = UDim2.new(1, -152, 0, 0)
    pingCleanLbl.BackgroundTransparency = 1
    pingCleanLbl.Text = "-- ms"
    pingCleanLbl.TextColor3 = Color3.fromRGB(0, 255, 100)
    pingCleanLbl.Font = Enum.Font.GothamBold
    pingCleanLbl.TextSize = 11
    pingCleanLbl.TextXAlignment = Enum.TextXAlignment.Right
    pingCleanLbl.ZIndex = 26
    pingCleanLbl.Parent = expandZone

    local dotSep = Instance.new("TextLabel")
    dotSep.Size = UDim2.new(0, 14, 1, 0)
    dotSep.Position = UDim2.new(1, -78, 0, 0)
    dotSep.BackgroundTransparency = 1
    dotSep.Text = "•"
    dotSep.TextColor3 = COLORS.TextMuted
    dotSep.Font = Enum.Font.GothamBold
    dotSep.TextSize = 11
    dotSep.ZIndex = 26
    dotSep.Parent = expandZone

    local fpsCleanLbl = Instance.new("TextLabel")
    fpsCleanLbl.Size = UDim2.new(0, 52, 1, 0)
    fpsCleanLbl.Position = UDim2.new(1, -64, 0, 0)
    fpsCleanLbl.BackgroundTransparency = 1
    fpsCleanLbl.Text = "-- FPS"
    fpsCleanLbl.TextColor3 = COLORS.Success
    fpsCleanLbl.Font = Enum.Font.GothamBold
    fpsCleanLbl.TextSize = 11
    fpsCleanLbl.TextXAlignment = Enum.TextXAlignment.Right
    fpsCleanLbl.ZIndex = 26
    fpsCleanLbl.Parent = expandZone

    local glowLine = Instance.new("Frame")
    glowLine.AnchorPoint = Vector2.new(0.5, 0)
    glowLine.Size = UDim2.new(0, 0, 0, 2)
    glowLine.Position = UDim2.new(0.5, 0, 0, 88)
    glowLine.BackgroundColor3 = COLORS.AccentBright
    glowLine.BorderSizePixel = 0
    glowLine.ZIndex = 28
    glowLine.Parent = mainContainer
    Instance.new("UICorner", glowLine).CornerRadius = UDim.new(1, 0)

    -- ========================================================
    -- 3. CUERPO DESPLEGABLE INTERNO CON PESTAÑAS ORDENADAS
    -- ========================================================
    local expandedBody = Instance.new("Frame")
    expandedBody.Name = "ExpandedBody"
    expandedBody.Size = UDim2.new(1, -20, 0, EXPANDED_H - 96)
    expandedBody.Position = UDim2.new(0, 10, 0, 94)
    expandedBody.BackgroundTransparency = 1
    expandedBody.Visible = false
    expandedBody.ZIndex = 30
    expandedBody.Parent = mainContainer

    local tabBar = Instance.new("Frame")
    tabBar.Size = UDim2.new(1, 0, 0, 30)
    tabBar.Position = UDim2.new(0, 0, 0, 0)
    tabBar.BackgroundColor3 = COLORS.BgSecondary
    tabBar.BorderSizePixel = 0
    tabBar.ZIndex = 32
    tabBar.Parent = expandedBody
    Instance.new("UICorner", tabBar).CornerRadius = UDim.new(1, 0)

    local tabBarStroke = Instance.new("UIStroke")
    tabBarStroke.Color = COLORS.AccentDark
    tabBarStroke.Thickness = 1.2
    tabBarStroke.Parent = tabBar

    local tabSlider = Instance.new("Frame")
    tabSlider.Size = UDim2.new(0.25, -4, 1, -4)
    tabSlider.Position = UDim2.new(0, 2, 0, 2)
    tabSlider.BackgroundColor3 = COLORS.Accent
    tabSlider.BorderSizePixel = 0
    tabSlider.ZIndex = 33
    tabSlider.Parent = tabBar
    Instance.new("UICorner", tabSlider).CornerRadius = UDim.new(1, 0)

    local pagesHolder = Instance.new("Frame")
    pagesHolder.Size = UDim2.new(1, 0, 1, -38)
    pagesHolder.Position = UDim2.new(0, 0, 0, 38)
    pagesHolder.BackgroundTransparency = 1
    pagesHolder.ClipsDescendants = true
    pagesHolder.ZIndex = 32
    pagesHolder.Parent = expandedBody

    local tabNames = {"⚔ Combat", "🎵 Música", "📡 Red", "⚙ Ajustes"}
    local tabButtons = {}
    local tabPages = {}

    for i, tName in ipairs(tabNames) do
        local tb = Instance.new("TextButton")
        tb.Size = UDim2.new(0.25, 0, 1, 0)
        tb.Position = UDim2.new((i - 1) * 0.25, 0, 0, 0)
        tb.BackgroundTransparency = 1
        tb.Text = tName
        tb.TextColor3 = (i == 1) and COLORS.TextMain or COLORS.TextMuted
        tb.Font = (i == 1) and Enum.Font.GothamBlack or Enum.Font.GothamBold
        tb.TextSize = 11
        tb.Active = true
        tb.ZIndex = 35
        tb.Parent = tabBar
        tabButtons[i] = tb

        local page = Instance.new("ScrollingFrame")
        page.Name = "Page" .. i
        page.Size = UDim2.new(1, 0, 1, 0)
        page.BackgroundTransparency = 1
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 3
        page.ScrollBarImageColor3 = COLORS.AccentBright
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        page.ScrollingDirection = Enum.ScrollingDirection.Y
        page.Visible = (i == 1)
        page.ZIndex = 33
        page.Parent = pagesHolder

        local lay = Instance.new("UIListLayout")
        lay.Padding = UDim.new(0, 7)
        lay.SortOrder = Enum.SortOrder.LayoutOrder
        lay.Parent = page

        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 2)
        pad.PaddingBottom = UDim.new(0, 8)
        pad.PaddingLeft = UDim.new(0, 2)
        pad.PaddingRight = UDim.new(0, 6)
        pad.Parent = page

        tabPages[i] = page
    end

    local function selectTab(idx)
        playClickSound()
        tween(tabSlider, TweenInfo.new(0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
            Position = UDim2.new((idx - 1) * 0.25, 2, 0, 2)
        })
        for i, tb in ipairs(tabButtons) do
            local active = (i == idx)
            tb.TextColor3 = active and COLORS.TextMain or COLORS.TextMuted
            tb.Font = active and Enum.Font.GothamBlack or Enum.Font.GothamBold
            tabPages[i].Visible = active
        end
    end

    for i, tb in ipairs(tabButtons) do
        tb.Activated:Connect(function() selectTab(i) end)
    end

    local function addOptionRow(parent, titleText, subText, height)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, height or 44)
        row.BackgroundColor3 = COLORS.BgCard
        row.BorderSizePixel = 0
        row.ZIndex = 35
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 12)

        local st = Instance.new("UIStroke")
        st.Color = COLORS.AccentDark
        st.Thickness = 1.2
        st.Transparency = 0.25
        st.Parent = row

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.62, 0, 0, 16)
        lbl.Position = UDim2.new(0, 12, 0, subText and 6 or 14)
        lbl.BackgroundTransparency = 1
        lbl.Text = titleText
        lbl.TextColor3 = COLORS.TextMain
        lbl.Font = Enum.Font.GothamBlack
        lbl.TextSize = 12
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.ZIndex = 36
        lbl.Parent = row

        local sub
        if subText then
            sub = Instance.new("TextLabel")
            sub.Size = UDim2.new(0.65, 0, 0, 13)
            sub.Position = UDim2.new(0, 12, 0, 23)
            sub.BackgroundTransparency = 1
            sub.Text = subText
            sub.TextColor3 = COLORS.TextMuted
            sub.Font = Enum.Font.GothamMedium
            sub.TextSize = 10
            sub.TextXAlignment = Enum.TextXAlignment.Left
            sub.ZIndex = 36
            sub.Parent = row
        end

        return row, st, sub
    end

    local function addKeybindBtn(parent, keyName, bindId)
        local btn = Instance.new("TextButton")
        btn.AnchorPoint = Vector2.new(1, 0.5)
        btn.Size = UDim2.new(0, 94, 0, 26)
        btn.Position = UDim2.new(1, -10, 0.5, 0)
        btn.BackgroundColor3 = COLORS.BgSecondary
        btn.Text = "[" .. keyName .. "]"
        btn.TextColor3 = COLORS.AccentBright
        btn.Font = Enum.Font.GothamBlack
        btn.TextSize = 11
        btn.AutoButtonColor = false
        btn.Active = true
        btn.ZIndex = 45
        btn.Parent = parent
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

        local st = Instance.new("UIStroke")
        st.Color = COLORS.AccentDark
        st.Thickness = 1.2
        st.Parent = btn

        btn.Activated:Connect(function()
            playClickSound()
            if listeningFor == bindId then
                listeningFor = nil
                if refreshKeybindButtons then refreshKeybindButtons() end
                return
            end
            if refreshKeybindButtons then refreshKeybindButtons() end
            listeningFor = bindId
            btn.Text = "Pulsa tecla..."
            tween(btn, TweenInfo.new(0.15), { BackgroundColor3 = COLORS.Accent, TextColor3 = COLORS.TextMain })
            tween(st, TweenInfo.new(0.15), { Color = COLORS.AccentBright })
        end)

        return btn, st
    end

    -- ========================================================
    -- 4. HELP BUTTONS DOCK (AL LADO DERECHO DEL AUTO STEAL)
    -- ========================================================
    local helpDock = Instance.new("Frame")
    helpDock.Name = "HelpButtonsDock"
    helpDock.Size = UDim2.new(0, 92, 0, 73)
    helpDock.Position = UDim2.new(1, 8, 0, 0)
    helpDock.BackgroundTransparency = 1
    helpDock.ClipsDescendants = false
    helpDock.ZIndex = 22
    helpDock.Parent = rootContainer

    -- Posición relativa al área visible. Reserva el espacio del panel y los accesos laterales.
    local dragging, dragStart, startPos = false, nil, nil
    local function screenSize()
        local size = gui.AbsoluteSize
        if size and size.X > 0 and size.Y > 0 then return size end
        return (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or viewport
    end

    local function placePanel(pos, center)
        local size = screenSize()
        local w, h = size.X, size.Y
        local side = (Config.showHelpCombo or Config.showHelpNine) and 100 or 0
        local top = math.min(44, h * 0.12)
        local scale = math.min(currentGuiScale, math.max(1, w - 24) / (386 + side),
            math.max(1, h - top - 10) / EXPANDED_H)
        rootScale.Scale = scale
        local left, right = 12 + 193 * scale, w - 12 - (193 + side) * scale
        local bottom = h - 10 - (isExpanded and EXPANDED_H or COLLAPSED_H) * scale
        local x, y = pos.X.Scale * w + pos.X.Offset, pos.Y.Scale * h + pos.Y.Offset
        if center or (not dragging and (x < left - 1 or x > right + 1 or y < 0 or y + COLLAPSED_H * scale > h)) then
            x, y = (left + right) / 2, math.max(top, h * 0.08)
        end
        x = math.clamp(x, left, math.max(left, right))
        y = math.clamp(y, top, math.max(top, bottom))
        rootContainer.Position = UDim2.new(x / w, 0, y / h, 0)
    end

    local function savePanel()
        local p = rootContainer.Position
        Config.pos = {xs = p.X.Scale, xo = 0, ys = p.Y.Scale, yo = 0}
        saveConfig()
    end
    local function recoverPanel()
        if not gui.Parent then return end
        dragging = false
        gui.Enabled = true
        rootContainer.Visible = true
        mainContainer.Visible = true
        placePanel(targetPos, true)
        savePanel()
    end
    local function fitPanel()
        if not gui.Parent then return end
        dragging = false
        placePanel(rootContainer.Position, false)
    end
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
    local taps, lastTap = 0, 0
    local recoveryInput = UIS.InputBegan:Connect(function(input)
        if not gui.Parent then return end
        if input.KeyCode == Enum.KeyCode.F8 then recoverPanel() return end
        if input.UserInputType ~= Enum.UserInputType.Touch then return end
        local size = screenSize()
        if input.Position.Y > size.Y * 0.33 or math.abs(input.Position.X / size.X - 0.5) > 0.2 then
            taps = 0
            return
        end
        local now = os.clock()
        taps = now - lastTap < 0.45 and taps + 1 or 1
        lastTap = now
        if taps == 3 then taps = 0 recoverPanel() end
    end)
    gui.Destroying:Connect(function() recoveryInput:Disconnect() end)

    local helpLayout = Instance.new("UIListLayout")
    helpLayout.FillDirection = Enum.FillDirection.Vertical
    helpLayout.Padding = UDim.new(0, 5)
    helpLayout.SortOrder = Enum.SortOrder.LayoutOrder
    helpLayout.Parent = helpDock

    -- Help Button 1: Activa/Desactiva Auto Steal + Anti-Bat seleccionado
    local helpComboBtn = Instance.new("TextButton")
    helpComboBtn.Name = "HelpComboBtn"
    helpComboBtn.Size = UDim2.new(1, 0, 0, 34)
    helpComboBtn.BackgroundColor3 = COLORS.Bg
    helpComboBtn.Text = ""
    helpComboBtn.AutoButtonColor = false
    helpComboBtn.Active = true
    helpComboBtn.Visible = Config.showHelpCombo
    helpComboBtn.LayoutOrder = 1
    helpComboBtn.ZIndex = 24
    helpComboBtn.Parent = helpDock
    Instance.new("UICorner", helpComboBtn).CornerRadius = UDim.new(0, 14)

    local helpComboStroke = Instance.new("UIStroke")
    helpComboStroke.Color = COLORS.AccentDark
    helpComboStroke.Thickness = 1.6
    helpComboStroke.Parent = helpComboBtn

    local helpComboDot = Instance.new("Frame")
    helpComboDot.AnchorPoint = Vector2.new(0, 0.5)
    helpComboDot.Size = UDim2.new(0, 7, 0, 7)
    helpComboDot.Position = UDim2.new(0, 9, 0.5, 0)
    helpComboDot.BackgroundColor3 = COLORS.TextMuted
    helpComboDot.BorderSizePixel = 0
    helpComboDot.ZIndex = 25
    helpComboDot.Parent = helpComboBtn
    Instance.new("UICorner", helpComboDot).CornerRadius = UDim.new(1, 0)

    local helpComboLbl = Instance.new("TextLabel")
    helpComboLbl.Size = UDim2.new(1, -22, 1, 0)
    helpComboLbl.Position = UDim2.new(0, 20, 0, 0)
    helpComboLbl.BackgroundTransparency = 1
    helpComboLbl.Text = "COMBO"
    helpComboLbl.TextColor3 = COLORS.TextMuted
    helpComboLbl.Font = Enum.Font.GothamBlack
    helpComboLbl.TextSize = 11
    helpComboLbl.TextXAlignment = Enum.TextXAlignment.Left
    helpComboLbl.ZIndex = 25
    helpComboLbl.Parent = helpComboBtn

    -- Help Button 2: Ejecuta Nine DUELS cuando quieras
    local helpNineBtn = Instance.new("TextButton")
    helpNineBtn.Name = "HelpNineBtn"
    helpNineBtn.Size = UDim2.new(1, 0, 0, 34)
    helpNineBtn.BackgroundColor3 = COLORS.Bg
    helpNineBtn.Text = ""
    helpNineBtn.AutoButtonColor = false
    helpNineBtn.Active = true
    helpNineBtn.Visible = Config.showHelpNine
    helpNineBtn.LayoutOrder = 2
    helpNineBtn.ZIndex = 24
    helpNineBtn.Parent = helpDock
    Instance.new("UICorner", helpNineBtn).CornerRadius = UDim.new(0, 14)

    local helpNineStroke = Instance.new("UIStroke")
    helpNineStroke.Color = COLORS.AccentDark
    helpNineStroke.Thickness = 1.6
    helpNineStroke.Parent = helpNineBtn

    local helpNineDot = Instance.new("Frame")
    helpNineDot.AnchorPoint = Vector2.new(0, 0.5)
    helpNineDot.Size = UDim2.new(0, 7, 0, 7)
    helpNineDot.Position = UDim2.new(0, 9, 0.5, 0)
    helpNineDot.BackgroundColor3 = COLORS.Accent
    helpNineDot.BorderSizePixel = 0
    helpNineDot.ZIndex = 25
    helpNineDot.Parent = helpNineBtn
    Instance.new("UICorner", helpNineDot).CornerRadius = UDim.new(1, 0)

    local helpNineLbl = Instance.new("TextLabel")
    helpNineLbl.Size = UDim2.new(1, -22, 1, 0)
    helpNineLbl.Position = UDim2.new(0, 20, 0, 0)
    helpNineLbl.BackgroundTransparency = 1
    helpNineLbl.Text = "NINE"
    helpNineLbl.TextColor3 = COLORS.TextMain
    helpNineLbl.Font = Enum.Font.GothamBlack
    helpNineLbl.TextSize = 11
    helpNineLbl.TextXAlignment = Enum.TextXAlignment.Left
    helpNineLbl.ZIndex = 25
    helpNineLbl.Parent = helpNineBtn

    local function updateHelpComboVisual()
        local bothOn = Steal.AutoStealEnabled and antiBatEnabled
        tween(helpComboBtn, TweenInfo.new(0.2), {
            BackgroundColor3 = bothOn and COLORS.On or COLORS.Bg
        })
        tween(helpComboStroke, TweenInfo.new(0.2), {
            Color = bothOn and COLORS.AccentBright or COLORS.AccentDark
        })
        tween(helpComboDot, TweenInfo.new(0.2), {
            BackgroundColor3 = bothOn and COLORS.Success or COLORS.TextMuted
        })
        helpComboLbl.TextColor3 = bothOn and COLORS.TextMain or COLORS.TextMuted
    end

    helpComboBtn.Activated:Connect(function()
        playClickSound()
        local turnOn = not (Steal.AutoStealEnabled and antiBatEnabled)
        setAutoStealState(turnOn)
        setAntiBatState(turnOn)
        updateHelpComboVisual()
    end)

    helpNineBtn.Activated:Connect(function()
        playClickSound()
        tween(helpNineBtn, TweenInfo.new(0.15), { BackgroundColor3 = COLORS.On })
        tween(helpNineStroke, TweenInfo.new(0.15), { Color = COLORS.AccentBright })
        tween(helpNineDot, TweenInfo.new(0.15), { BackgroundColor3 = COLORS.Success })
        executeNineDuels()
        task.delay(0.45, function()
            if helpNineBtn and helpNineBtn.Parent then
                tween(helpNineBtn, TweenInfo.new(0.25), { BackgroundColor3 = COLORS.BgSecondary })
            end
        end)
    end)

    -- ========================================================
    -- PESTAÑA 1: COMBAT (ANTI-BAT V1/V2 + NINE DUELS)
    -- ========================================================
    local combatPage = tabPages[1]

    local antiBatRow, antiBatRowStroke = addOptionRow(combatPage, "Anti-Bat", "Antiempuje y anti-caída", 44)
    local antiBatSwitch, setAntiBatVisual = createSwitch(antiBatRow, antiBatEnabled, function(s)
        setAntiBatState(s)
    end)
    antiBatSwitch.AnchorPoint = Vector2.new(1, 0.5)
    antiBatSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    onAntiBatChanged = function(state)
        setAntiBatVisual(state)
        tween(antiBatRowStroke, TweenInfo.new(0.2), {
            Color = state and COLORS.AccentBright or COLORS.AccentDark,
            Transparency = state and 0.05 or 0.25
        })
        updateHelpComboVisual()
    end

    local abModeRow = addOptionRow(combatPage, "Modo Anti-Bat", "V1: Estándar  |  V2: Reforzado", 42)
    local abModeBox = Instance.new("Frame")
    abModeBox.AnchorPoint = Vector2.new(1, 0.5)
    abModeBox.Size = UDim2.new(0, 82, 0, 24)
    abModeBox.Position = UDim2.new(1, -10, 0.5, 0)
    abModeBox.BackgroundColor3 = COLORS.BgSecondary
    abModeBox.BorderSizePixel = 0
    abModeBox.ZIndex = 40
    abModeBox.Parent = abModeRow
    Instance.new("UICorner", abModeBox).CornerRadius = UDim.new(1, 0)

    local abModeStroke = Instance.new("UIStroke")
    abModeStroke.Color = COLORS.AccentDark
    abModeStroke.Thickness = 1.2
    abModeStroke.Parent = abModeBox

    local abModeSlider = Instance.new("Frame")
    abModeSlider.Size = UDim2.new(0.5, -3, 1, -4)
    abModeSlider.Position = (antiBatMode == "V1") and UDim2.new(0, 2, 0, 2) or UDim2.new(0.5, 1, 0, 2)
    abModeSlider.BackgroundColor3 = COLORS.Accent
    abModeSlider.BorderSizePixel = 0
    abModeSlider.ZIndex = 41
    abModeSlider.Parent = abModeBox
    Instance.new("UICorner", abModeSlider).CornerRadius = UDim.new(1, 0)

    local abV1Btn = Instance.new("TextButton")
    abV1Btn.Size = UDim2.new(0.5, 0, 1, 0)
    abV1Btn.BackgroundTransparency = 1
    abV1Btn.Text = "V1"
    abV1Btn.TextColor3 = (antiBatMode == "V1") and COLORS.TextMain or COLORS.TextMuted
    abV1Btn.Font = (antiBatMode == "V1") and Enum.Font.GothamBlack or Enum.Font.GothamBold
    abV1Btn.TextSize = 11
    abV1Btn.Active = true
    abV1Btn.ZIndex = 45
    abV1Btn.Parent = abModeBox

    local abV2Btn = Instance.new("TextButton")
    abV2Btn.Size = UDim2.new(0.5, 0, 1, 0)
    abV2Btn.Position = UDim2.new(0.5, 0, 0, 0)
    abV2Btn.BackgroundTransparency = 1
    abV2Btn.Text = "V2"
    abV2Btn.TextColor3 = (antiBatMode == "V2") and COLORS.TextMain or COLORS.TextMuted
    abV2Btn.Font = (antiBatMode == "V2") and Enum.Font.GothamBlack or Enum.Font.GothamBold
    abV2Btn.TextSize = 11
    abV2Btn.Active = true
    abV2Btn.ZIndex = 45
    abV2Btn.Parent = abModeBox

    local function setAntiBatMode(mode, shouldSave)
        antiBatMode = mode
        if shouldSave then Config.antiBatMode = mode; saveConfig() end
        if mode == "V1" then
            tween(abModeSlider, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.new(0, 2, 0, 2) })
            abV1Btn.TextColor3 = COLORS.TextMain; abV1Btn.Font = Enum.Font.GothamBlack
            abV2Btn.TextColor3 = COLORS.TextMuted; abV2Btn.Font = Enum.Font.GothamBold
        else
            tween(abModeSlider, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 1, 0, 2) })
            abV2Btn.TextColor3 = COLORS.TextMain; abV2Btn.Font = Enum.Font.GothamBlack
            abV1Btn.TextColor3 = COLORS.TextMuted; abV1Btn.Font = Enum.Font.GothamBold
        end
        if antiBatEnabled then startAntiBat() end
    end

    abV1Btn.Activated:Connect(function() playClickSound(); setAntiBatMode("V1", true) end)
    abV2Btn.Activated:Connect(function() playClickSound(); setAntiBatMode("V2", true) end)

    local antiBatKeyRow = addOptionRow(combatPage, "Tecla Anti-Bat (PC)", "Activar/desactivar rápido", 42)
    local antiBatBindBtn, antiBatBindStroke = addKeybindBtn(antiBatKeyRow, antiBatKeyCode.Name, "antibat")

    local nineRow, nineRowStroke = addOptionRow(combatPage, "Nine DUELS", "Activa para cargar Nine DUELS", 44)
    local nineSwitch, setNineVisual = createSwitch(nineRow, nineDuelsActive, function(s)
        setNineDuelsEnabled(s)
    end)
    nineSwitch.AnchorPoint = Vector2.new(1, 0.5)
    nineSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    onNineDuelsChanged = function(state)
        setNineVisual(state)
        tween(nineRowStroke, TweenInfo.new(0.2), {
            Color = state and COLORS.AccentBright or COLORS.AccentDark,
            Transparency = state and 0.05 or 0.25
        })
    end

    -- ========================================================
    -- PESTAÑA 2: MÚSICA (CARGA BAJO DEMANDA + SILENCIAR)
    -- ========================================================
    local musicPage = tabPages[2]

    local musicRow, musicRowStroke = addOptionRow(musicPage, "Reproductor de Música", "Activa para cargar el reproductor", 44)
    local musicSwitch, setMusicActiveVisual = createSwitch(musicRow, musicPlayerActive, function(s)
        setMusicPlayerEnabled(s)
    end)
    musicSwitch.AnchorPoint = Vector2.new(1, 0.5)
    musicSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    onMusicActiveChanged = function(state)
        setMusicActiveVisual(state)
        tween(musicRowStroke, TweenInfo.new(0.2), {
            Color = state and COLORS.AccentBright or COLORS.AccentDark,
            Transparency = state and 0.05 or 0.25
        })
    end

    local musicMuteRow, musicMuteRowStroke = addOptionRow(musicPage, "Silenciar Música", "Quita o devuelve solo la música", 42)
    local musicMuteSwitch, setMusicMuteVisual = createSwitch(musicMuteRow, musicMuted, function(s)
        setMusicMuted(s)
    end)
    musicMuteSwitch.AnchorPoint = Vector2.new(1, 0.5)
    musicMuteSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    onMusicMuteChanged = function(state)
        setMusicMuteVisual(state)
        tween(musicMuteRowStroke, TweenInfo.new(0.2), {
            Color = state and COLORS.AccentBright or COLORS.AccentDark,
            Transparency = state and 0.05 or 0.25
        })
    end

    local musicKeyRow = addOptionRow(musicPage, "Tecla Silenciar Música", "Silenciar rápido en PC", 42)
    local musicBindBtn, musicBindStroke = addKeybindBtn(musicKeyRow, musicMuteKeyCode.Name, "musicmute")

    -- ========================================================
    -- PESTAÑA 3: RED (PING + FPS EN VIVO + TRACKER)
    -- ========================================================
    local netPage = tabPages[3]

    local netBanner = Instance.new("Frame")
    netBanner.Size = UDim2.new(1, 0, 0, 32)
    netBanner.BackgroundColor3 = COLORS.BgSecondary
    netBanner.BorderSizePixel = 0
    netBanner.ZIndex = 35
    netBanner.Parent = netPage
    Instance.new("UICorner", netBanner).CornerRadius = UDim.new(0, 12)

    local netStatsLbl = Instance.new("TextLabel")
    netStatsLbl.Size = UDim2.new(1, -16, 1, 0)
    netStatsLbl.Position = UDim2.new(0, 8, 0, 0)
    netStatsLbl.BackgroundTransparency = 1
    netStatsLbl.Text = "Ping: -- ms  •  FPS: --  •  0.0 studs"
    netStatsLbl.TextColor3 = Color3.fromRGB(0, 255, 100)
    netStatsLbl.Font = Enum.Font.GothamBold
    netStatsLbl.TextSize = 11
    netStatsLbl.ZIndex = 36
    netStatsLbl.Parent = netBanner

    local mRow = addOptionRow(netPage, "Marcador de Servidor", "Muestra tu posición real por ping", 42)
    local mSwitch = createSwitch(mRow, pingEnabled, function(s)
        pingEnabled = s; Config.pingEnabled = s; saveConfig(); updatePingVisualsState()
    end)
    mSwitch.AnchorPoint = Vector2.new(1, 0.5)
    mSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    local tRow = addOptionRow(netPage, "Estela de Retraso", "Rastro visual detrás del personaje", 42)
    local tSwitch = createSwitch(tRow, showTrail, function(s)
        showTrail = s; Config.showTrail = s; saveConfig(); updatePingVisualsState()
    end)
    tSwitch.AnchorPoint = Vector2.new(1, 0.5)
    tSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    local bRow = addOptionRow(netPage, "Texto 3D", "Muestra ping y studs sobre el bloque", 42)
    local bSwitch = createSwitch(bRow, showBillboard, function(s)
        showBillboard = s; Config.showBillboard = s; saveConfig(); updatePingVisualsState()
    end)
    bSwitch.AnchorPoint = Vector2.new(1, 0.5)
    bSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    -- ========================================================
    -- PESTAÑA 4: AJUSTES (ANTI-LOGGER + HELP BUTTONS + ESCALA + TECLA MENÚ)
    -- ========================================================
    local settingsPage = tabPages[4]
    -- Si faltan servicios locales, deja el resto de ajustes accesibles.
    do
        local ok, err = pcall(mountAntiLogger, gui, settingsPage, expandZone, addOptionRow)
        if not ok then
            local partial = settingsPage:FindFirstChild("AntiLogger")
            if partial then partial:Destroy() end
            local indicator = expandZone:FindFirstChild("EstadoAntiLogger")
            if indicator then indicator:Destroy() end
            local fallback = addOptionRow(settingsPage, "Anti-logger", "Monitor no disponible en esta sesión", 44)
            fallback.LayoutOrder = -1
            warn("[FLUX] Anti-logger: " .. tostring(err))
        end
    end

    -- Control del parche local. Cada sesión comienza con el interruptor apagado.
    do
        local first = game:GetService("ReplicatedFirst")
        local row, edge, count = addOptionRow(settingsPage, "Control del parche", "OFF · Eliminados: 0", 44)
        row.Name = "PatchControl"
        local connections, removed, enabled = {}, 0, false

        local function refresh()
            count.Text = (enabled and "ON" or "OFF") .. " · Eliminados: " .. tostring(removed)
            count.TextColor3 = enabled and COLORS.Success or COLORS.TextMuted
            edge.Color = enabled and COLORS.AccentBright or COLORS.AccentDark
        end

        local function removeLocal(obj)
            if not enabled or not gui.Parent or not obj.Parent then return end
            if obj:IsA("LocalScript") then
                pcall(function() obj.Enabled = false end)
            end
            if pcall(function() obj:Destroy() end) and not obj.Parent then
                removed += 1
                refresh()
            end
        end

        local function checkFirst(obj)
            if obj.Parent == first and obj.Name == "RAM" and obj:IsA("LocalScript") then
                removeLocal(obj)
            end
        end
        local function checkPart(obj)
            if obj.Name == "Carpet" and obj:IsA("BasePart") and obj.Parent
                and obj.Parent.Name == "Hacker" and obj:IsDescendantOf(ReplicatedStorage) then
                removeLocal(obj)
            end
        end

        local function stop()
            enabled = false
            for _, c in ipairs(connections) do c:Disconnect() end
            table.clear(connections)
        end
        gui.Destroying:Connect(stop)
        row.Destroying:Connect(stop)

        local switch = createSwitch(row, false, function(on)
            stop()
            enabled = on
            refresh()
            if not on then return end
            connections[1] = first.ChildAdded:Connect(checkFirst)
            connections[2] = ReplicatedStorage.DescendantAdded:Connect(checkPart)
            for _, obj in ipairs(first:GetChildren()) do checkFirst(obj) end
            for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do checkPart(obj) end
        end)
        switch.Name = "PatchSwitch"
        switch.AnchorPoint = Vector2.new(1, 0.5)
        switch.Position = UDim2.new(1, -10, 0.5, 0)
    end

    local helpComboRow = addOptionRow(settingsPage, "Help Button: Combo", "Auto Steal + Anti-Bat a la derecha", 42)
    local helpComboSwitch = createSwitch(helpComboRow, Config.showHelpCombo, function(s)
        Config.showHelpCombo = s
        helpComboBtn.Visible = s
        fitPanel()
        saveConfig()
    end)
    helpComboSwitch.AnchorPoint = Vector2.new(1, 0.5)
    helpComboSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    local helpNineRow = addOptionRow(settingsPage, "Help Button: Nine DUELS", "Ejecutar Nine DUELS a la derecha", 42)
    local helpNineSwitch = createSwitch(helpNineRow, Config.showHelpNine, function(s)
        Config.showHelpNine = s
        helpNineBtn.Visible = s
        fitPanel()
        saveConfig()
    end)
    helpNineSwitch.AnchorPoint = Vector2.new(1, 0.5)
    helpNineSwitch.Position = UDim2.new(1, -10, 0.5, 0)

    local scaleRow = addOptionRow(settingsPage, "Tamaño de la GUI", "Ajusta entre 50% y 100%", 42)
    local scaleBox = Instance.new("Frame")
    scaleBox.AnchorPoint = Vector2.new(1, 0.5)
    scaleBox.Size = UDim2.new(0, 104, 0, 26)
    scaleBox.Position = UDim2.new(1, -10, 0.5, 0)
    scaleBox.BackgroundColor3 = COLORS.BgSecondary
    scaleBox.BorderSizePixel = 0
    scaleBox.ZIndex = 40
    scaleBox.Parent = scaleRow
    Instance.new("UICorner", scaleBox).CornerRadius = UDim.new(1, 0)

    local scaleStroke = Instance.new("UIStroke")
    scaleStroke.Color = COLORS.AccentDark
    scaleStroke.Thickness = 1.2
    scaleStroke.Parent = scaleBox

    local scaleMinusBtn = Instance.new("TextButton")
    scaleMinusBtn.Size = UDim2.new(0, 28, 1, 0)
    scaleMinusBtn.BackgroundTransparency = 1
    scaleMinusBtn.Text = "−"
    scaleMinusBtn.TextColor3 = COLORS.AccentBright
    scaleMinusBtn.Font = Enum.Font.GothamBlack
    scaleMinusBtn.TextSize = 15
    scaleMinusBtn.Active = true
    scaleMinusBtn.ZIndex = 45
    scaleMinusBtn.Parent = scaleBox

    local scaleValLbl = Instance.new("TextLabel")
    scaleValLbl.Size = UDim2.new(1, -56, 1, 0)
    scaleValLbl.Position = UDim2.new(0, 28, 0, 0)
    scaleValLbl.BackgroundTransparency = 1
    scaleValLbl.Text = string.format("%d%%", math.floor(currentGuiScale * 100 + 0.5))
    scaleValLbl.TextColor3 = COLORS.TextMain
    scaleValLbl.Font = Enum.Font.GothamBlack
    scaleValLbl.TextSize = 11
    scaleValLbl.ZIndex = 44
    scaleValLbl.Parent = scaleBox

    local scalePlusBtn = Instance.new("TextButton")
    scalePlusBtn.Size = UDim2.new(0, 28, 1, 0)
    scalePlusBtn.Position = UDim2.new(1, -28, 0, 0)
    scalePlusBtn.BackgroundTransparency = 1
    scalePlusBtn.Text = "+"
    scalePlusBtn.TextColor3 = COLORS.AccentBright
    scalePlusBtn.Font = Enum.Font.GothamBlack
    scalePlusBtn.TextSize = 15
    scalePlusBtn.Active = true
    scalePlusBtn.ZIndex = 45
    scalePlusBtn.Parent = scaleBox

    local function setGuiScale(newScale, shouldSave)
        currentGuiScale = math.clamp(math.floor(newScale * 20 + 0.5) / 20, 0.5, 1.0)
        scaleValLbl.Text = string.format("%d%%", math.floor(currentGuiScale * 100 + 0.5))
        fitPanel()
        if shouldSave then Config.guiScale = currentGuiScale; saveConfig() end
    end

    scaleMinusBtn.Activated:Connect(function() playClickSound(); setGuiScale(currentGuiScale - 0.05, true) end)
    scalePlusBtn.Activated:Connect(function() playClickSound(); setGuiScale(currentGuiScale + 0.05, true) end)

    local hubKeyRow = addOptionRow(settingsPage, "Tecla Abrir / Cerrar", "Desplegar menú en PC", 42)
    local hubBindBtn, hubBindStroke = addKeybindBtn(hubKeyRow, hubKeyCode.Name, "hub")

    -- ========================================================
    -- EXPANSIÓN SUAVE HACIA ABAJO CON SONIDO
    -- ========================================================
    local function setExpanded(state, silent)
        if isExpanded == state then return end
        isExpanded = state
        fitPanel()

        if not silent then
            if isExpanded then playOpenSound() else playCloseSound() end
        end

        if isExpanded then
            expandedBody.Visible = true
            expandLbl.Text = "▴  CERRAR"
            tween(mainContainer, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Size = UDim2.new(1, 0, 0, EXPANDED_H)
            })
            tween(glowLine, TweenInfo.new(0.36, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
                Size = UDim2.new(0, 220, 0, 2)
            })
            tween(mainStroke, TweenInfo.new(0.22), { Color = COLORS.AccentBright, Transparency = 0.05 })
        else
            expandLbl.Text = "▾  OPCIONES"
            tween(glowLine, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
                Size = UDim2.new(0, 0, 0, 2)
            })
            tween(mainContainer, TweenInfo.new(0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
                Size = UDim2.new(1, 0, 0, COLLAPSED_H)
            })
            tween(mainStroke, TweenInfo.new(0.22), {
                Color = Steal.AutoStealEnabled and COLORS.AccentBright or COLORS.Accent,
                Transparency = Steal.AutoStealEnabled and 0.05 or 0.25
            })
            task.delay(0.25, function()
                if not isExpanded and expandedBody then
                    expandedBody.Visible = false
                end
            end)
        end
    end

    expandZone.Activated:Connect(function()
        setExpanded(not isExpanded)
    end)

    -- ========================================================
    -- ARRASTRE SUAVE DEL PANEL COMPLETO (SOLO CON CANDADO ABIERTO)
    -- ========================================================

    lockBtn.Activated:Connect(function()
        playClickSound()
        isLocked = not isLocked
        Config.isLocked = isLocked
        saveConfig()
        lockBtn.Text = isLocked and "🔒" or "🔓"
        tween(lockBtn, TweenInfo.new(0.2), { BackgroundColor3 = isLocked and COLORS.BgSecondary or COLORS.Accent })
        tween(lockStroke, TweenInfo.new(0.2), { Color = isLocked and COLORS.AccentDark or COLORS.AccentBright })
    end)

    topBar.InputBegan:Connect(function(input)
        if isLocked then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = rootContainer.Position
        end
    end)

    UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            placePanel(UDim2.new(startPos.X.Scale, delta.X, startPos.Y.Scale, delta.Y), false)
        end
    end)

    UIS.InputEnded:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            savePanel()
        end
    end)

    -- Selector V1 / V2 / V3
    local function setMode(mode, shouldSave)
        currentMode = mode
        if shouldSave then Config.mode = mode; saveConfig() end
        local idx = (mode == "V1") and 0 or ((mode == "V2") and 1 or 2)
        tween(modeSlider, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
            Position = UDim2.new(idx / 3, 1, 0, 2)
        })
        for mName, btn in pairs(modeBtns) do
            local active = (mName == mode)
            btn.TextColor3 = active and COLORS.TextMain or COLORS.TextMuted
            btn.Font = active and Enum.Font.GothamBlack or Enum.Font.GothamBold
        end
        progressRadLbl.Text = (mode == "V3") and "R:14" or "R:61"
    end

    for mName, btn in pairs(modeBtns) do
        btn.Activated:Connect(function() playClickSound(); setMode(mName, true) end)
    end

    -- Botón ON / OFF Auto Steal
    local function updateToggleVisuals()
        if Steal.AutoStealEnabled then
            toggleBtn.Text = "ON"
            tween(toggleBtn, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Size = UDim2.new(0, 46, 0, 46),
                BackgroundColor3 = COLORS.On,
                TextColor3 = COLORS.TextMain
            })
            tween(toggleStroke, TweenInfo.new(0.25), { Color = COLORS.AccentBright })
            tween(mainStroke, TweenInfo.new(0.25), { Color = COLORS.AccentBright, Transparency = 0.05 })
            tween(statusDot, TweenInfo.new(0.25), { BackgroundColor3 = COLORS.Success })
        else
            toggleBtn.Text = "OFF"
            tween(toggleBtn, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Size = UDim2.new(0, 44, 0, 44),
                BackgroundColor3 = COLORS.Off,
                TextColor3 = COLORS.TextMuted
            })
            tween(toggleStroke, TweenInfo.new(0.25), { Color = COLORS.AccentDark })
            if not isExpanded then
                tween(mainStroke, TweenInfo.new(0.25), { Color = COLORS.Accent, Transparency = 0.25 })
            end
            tween(statusDot, TweenInfo.new(0.25), { BackgroundColor3 = COLORS.TextMuted })
        end
        updateHelpComboVisual()
    end

    onAutoStealChanged = function()
        updateToggleVisuals()
    end

    toggleBtn.Activated:Connect(function()
        playClickSound()
        setAutoStealState(not Steal.AutoStealEnabled)
    end)

    -- ========================================================
    -- KEYBINDS EN PC (MENÚ, ANTI-BAT, SILENCIAR MÚSICA)
    -- ========================================================
    refreshKeybindButtons = function()
        hubBindBtn.Text = "[" .. hubKeyCode.Name .. "]"
        tween(hubBindBtn, TweenInfo.new(0.15), { BackgroundColor3 = COLORS.BgSecondary, TextColor3 = COLORS.AccentBright })
        tween(hubBindStroke, TweenInfo.new(0.15), { Color = COLORS.AccentDark })

        antiBatBindBtn.Text = "[" .. antiBatKeyCode.Name .. "]"
        tween(antiBatBindBtn, TweenInfo.new(0.15), { BackgroundColor3 = COLORS.BgSecondary, TextColor3 = COLORS.AccentBright })
        tween(antiBatBindStroke, TweenInfo.new(0.15), { Color = COLORS.AccentDark })

        musicBindBtn.Text = "[" .. musicMuteKeyCode.Name .. "]"
        tween(musicBindBtn, TweenInfo.new(0.15), { BackgroundColor3 = COLORS.BgSecondary, TextColor3 = COLORS.AccentBright })
        tween(musicBindStroke, TweenInfo.new(0.15), { Color = COLORS.AccentDark })
    end

    UIS.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if input.KeyCode == Enum.KeyCode.Unknown then return end

        if listeningFor then
            if input.KeyCode ~= Enum.KeyCode.Escape then
                if listeningFor == "hub" then
                    hubKeyCode = input.KeyCode
                    Config.hubKeybind = input.KeyCode.Name
                elseif listeningFor == "antibat" then
                    antiBatKeyCode = input.KeyCode
                    Config.antiBatKeybind = input.KeyCode.Name
                elseif listeningFor == "musicmute" then
                    musicMuteKeyCode = input.KeyCode
                    Config.musicMuteKeybind = input.KeyCode.Name
                end
                saveConfig()
                playClickSound()
            end
            listeningFor = nil
            refreshKeybindButtons()
            return
        end

        if UIS:GetFocusedTextBox() then return end

        if input.KeyCode == hubKeyCode then
            setExpanded(not isExpanded)
        elseif input.KeyCode == antiBatKeyCode then
            playClickSound()
            setAntiBatState(not antiBatEnabled)
        elseif input.KeyCode == musicMuteKeyCode then
            playClickSound()
            setMusicMuted(not musicMuted)
        end
    end)

    -- ========================================================
    -- BUCLE PING TRACKER + MEDIDOR DE FPS
    -- ========================================================
    local fpsSmoothed = 60
    if Conns.pingTracker then Conns.pingTracker:Disconnect() end
    Conns.pingTracker = RunService.RenderStepped:Connect(function(dt)
        if dt and dt > 0 then
            fpsSmoothed = fpsSmoothed + ((1 / dt) - fpsSmoothed) * 0.1
        end
        local fpsInt = math.floor(fpsSmoothed + 0.5)

        local pingMs = getPingMs()
        local pingInt = math.floor(pingMs)
        local delaySec = math.clamp(pingMs / 1000, 0.05, 3)

        local dist = 0
        local serverPos = nil
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            if not currentTrail or currentTrail.Parent ~= hrp then setupTrail(hrp) end
            local now = os.clock()
            table.insert(pingHistory, { t = now, pos = hrp.Position })
            while #pingHistory > 1 and (now - pingHistory[1].t) > 3.5 do
                table.remove(pingHistory, 1)
            end
            local targetTime = now - delaySec
            serverPos = hrp.Position
            for i = #pingHistory, 1, -1 do
                if pingHistory[i].t <= targetTime then
                    serverPos = pingHistory[i].pos
                    break
                end
            end
            dist = (hrp.Position - serverPos).Magnitude
        end

        local color
        if pingMs < 100 and dist < 20 then
            color = Color3.fromRGB(0, 255, 100)
        elseif pingMs < 220 and dist < 35 then
            color = Color3.fromRGB(255, 200, 0)
        else
            color = Color3.fromRGB(255, 65, 65)
        end

        pingCleanLbl.Text = string.format("%d ms", pingInt)
        pingCleanLbl.TextColor3 = color
        fpsCleanLbl.Text = string.format("%d FPS", fpsInt)
        fpsCleanLbl.TextColor3 = (fpsInt >= 50) and Color3.fromRGB(160, 255, 190) or ((fpsInt >= 30) and Color3.fromRGB(255, 210, 90) or Color3.fromRGB(255, 80, 80))

        netStatsLbl.Text = string.format("Ping: %d ms  •  FPS: %d  •  %.1f studs", pingInt, fpsInt, dist)
        netStatsLbl.TextColor3 = color

        if pingEnabled and serverPos then
            marker.CFrame = CFrame.new(serverPos)
            marker.Color = color
            billLabel.Text = string.format("%d ms | %.0f studs", pingInt, dist)
            if currentTrail then
                currentTrail.Lifetime = delaySec
                currentTrail.Color = ColorSequence.new(color)
                currentTrail.Enabled = showTrail
            end
        end
    end)

    -- Estado inicial
    updateToggleVisuals()
    updatePingVisualsState()
    setMode(currentMode, false)
    refreshKeybindButtons()

    -- Intro de 4s y entrada dinámica de la barra fusionada
    local shown = false
    local function revealPanel()
        if shown or not gui.Parent then return end
        shown = true
        placePanel(Config.pos and UDim2.new(Config.pos.xs, Config.pos.xo, Config.pos.ys, Config.pos.yo) or targetPos, false)
        rootContainer.Visible = true
        if Config.pos then savePanel() end
    end
    task.delay(6, function()
        if not gui.Parent then return end
        local overlay = gui:FindFirstChild("FluxIntroOverlay")
        if overlay then overlay:Destroy() end
        revealPanel()
    end)
    if not pcall(playIntro, gui, revealPanel) then revealPanel() end
end

-- ============================================================
-- INICIAR
-- ============================================================
createGUI()
print("🚀 FLUX DUELS | creador Dªnī | CARGADO")
