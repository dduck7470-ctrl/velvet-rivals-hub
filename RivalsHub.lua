--[[
    VELVET | Rivals hub
    UI: Obsidian (dark rose scheme)
    Sections: Aim (aimbot / silent aim / triggerbot) · Visuals (full ESP) · Skins · Player · World · Info · Settings
]]

if getgenv and getgenv().VelvetRivals then
    pcall(function() getgenv().VelvetRivals.Unload() end)
end

-- =============================================================
-- SERVICES / SAFE REFERENCES
-- =============================================================
local cloneref = cloneref or function(o) return o end
local function svc(name) return cloneref(game:GetService(name)) end

local Players           = svc("Players")
local RunService        = svc("RunService")
local UserInputService  = svc("UserInputService")
local TweenService      = svc("TweenService")
local Lighting          = svc("Lighting")
local Workspace         = svc("Workspace")
local ReplicatedStorage = svc("ReplicatedStorage")
local HttpService       = svc("HttpService")
local TeleportService   = svc("TeleportService")
local Stats             = svc("Stats")
local CoreGui           = svc("CoreGui")
local LogService        = svc("LogService")
local ScriptContext     = svc("ScriptContext")

local LocalPlayer = Players.LocalPlayer
local Camera      = Workspace.CurrentCamera
local HasDrawing  = pcall(function() return Drawing.new end)

local Hub = { Conns = {}, Drawings = {}, Unloaded = false, Cleanup = {} }

local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(Hub.Conns, c)
    return c
end

local function safeParent()
    local ok, ui = pcall(function() return gethui and gethui() end)
    if ok and ui then return ui end
    return CoreGui
end

local function randName()
    return HttpService:GenerateGUID(false):gsub("-", ""):sub(1, 12)
end

-- =============================================================
-- UI LIBRARY + ROSE THEME
-- =============================================================
local repo = "https://raw.githubusercontent.com/deividcomsono/Obsidian/main/"
local Library     = loadstring(game:HttpGet(repo .. "Library.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()

local Options, Toggles = Library.Options, Library.Toggles

pcall(function()
    Library.Scheme.BackgroundColor = Color3.fromRGB(20, 11, 17)
    Library.Scheme.MainColor       = Color3.fromRGB(30, 16, 25)
    Library.Scheme.AccentColor     = Color3.fromRGB(205, 58, 128)
    Library.Scheme.OutlineColor    = Color3.fromRGB(64, 32, 50)
    Library.Scheme.FontColor       = Color3.fromRGB(255, 232, 243)
    Library.Scheme.RedColor        = Color3.fromRGB(235, 70, 100)
    Library:UpdateColorsUsingRegistry()
end)

Library.ShowToggleFrameInKeybinds = true

local Window = Library:CreateWindow({
    Title = "VELVET",
    Footer = "Rivals · v1.0",
    NotifySide = "Right",
    ShowCustomCursor = true,
})

local Tabs = {
    Aim      = Window:AddTab("Aim", "crosshair"),
    Visuals  = Window:AddTab("Visuals", "eye"),
    Skins    = Window:AddTab("Skins", "box"),
    Player   = Window:AddTab("Player", "user"),
    World    = Window:AddTab("World", "sun"),
    Character = Window:AddTab("Character", "shirt"),
    Customize = Window:AddTab("Customize", "palette"),
    Utility  = Window:AddTab("Utility", "toolbox"),
    Info     = Window:AddTab("Info", "info"),
    Settings = Window:AddTab("Settings", "wrench"),
}

local function notify(title, text, t)
    Library:Notify({ Title = title, Description = text, Time = t or 3 })
end

-- =============================================================
-- GAME DATA HELPERS (Rivals layout)
-- =============================================================
local ACCENT = Color3.fromRGB(205, 58, 128)

local function getChar(p)
    return p.Character or Workspace:FindFirstChild(p.Name)
end

local function getHum(ch)
    return ch and ch:FindFirstChildOfClass("Humanoid")
end

local function getRoot(ch)
    return ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso"))
end

-- Player.Status.Alive is false while in menu / lobby
local function isInMatch(p)
    local st = p:FindFirstChild("Status")
    local a = st and st:FindFirstChild("Alive")
    if a and a:IsA("ValueBase") then return a.Value == true end
    local hum = getHum(getChar(p))
    return hum ~= nil and hum.Health > 0
end

local function isAlive(p)
    local ch = getChar(p)
    local hum = getHum(ch)
    if not hum or hum.Health <= 0 then return false end
    return isInMatch(p)
end

local function statusTeam(p)
    local st = p:FindFirstChild("Status")
    local t = st and st:FindFirstChild("Team")
    if t and t:IsA("ValueBase") and t.Value ~= nil and tostring(t.Value) ~= "" then
        return tostring(t.Value)
    end
    return p.Team and p.Team.Name or nil
end

-- scoreboard fallback (slot background colour tells the team)
local function getScoreboard()
    local cur = LocalPlayer:FindFirstChild("PlayerGui")
    for _, n in ipairs({ "MainGui", "MainFrame", "DuelInterfaces", "DuelInterface", "Scoreboard", "Container" }) do
        cur = cur and cur:FindFirstChild(n)
    end
    return cur
end

local function colorIs(c, r, g, b)
    return math.floor(c.R * 255 + 0.5) == r and math.floor(c.G * 255 + 0.5) == g and math.floor(c.B * 255 + 0.5) == b
end

local SlotCache = { t = 0, map = {} }
local function refreshSlots()
    if tick() - SlotCache.t < 1 then return end
    SlotCache.t = tick()
    SlotCache.map = {}
    local c = getScoreboard()
    if not c then return end
    for _, slot in ipairs(c:GetDescendants()) do
        if slot:IsA("GuiObject") and slot.Name:lower() == "scoreboardplayerslot" then
            local col = slot.BackgroundColor3
            local team = (colorIs(col, 116, 61, 255) and "Nosniy Inc.") or (colorIs(col, 255, 215, 0) and "Sensei & Co.") or nil
            if team then
                for _, d in ipairs(slot:GetDescendants()) do
                    if d:IsA("TextLabel") and d.Text ~= "" then
                        SlotCache.map[d.Text:lower()] = team
                    end
                end
            end
        end
    end
end

local function slotTeam(p)
    refreshSlots()
    return SlotCache.map[p.Name:lower()] or SlotCache.map[p.DisplayName:lower()]
end

local function isEnemy(p)
    if not (Toggles.TeamCheck and Toggles.TeamCheck.Value) then return true end
    local a, b = statusTeam(p), statusTeam(LocalPlayer)
    if a and b then return a ~= b end
    local sa, sb = slotTeam(p), slotTeam(LocalPlayer)
    if sa and sb then return sa ~= sb end
    return true
end

local function getCurrentWeapon()
    local arms = Camera and Camera:FindFirstChild("Arms")
    local real = arms and arms:FindFirstChild("Real")
    if real then
        local attrs = real:GetAttributes()
        for _, k in ipairs({ "Weapon", "Name", "Gun", "Current", "Equipped" }) do
            if typeof(attrs[k]) == "string" then return attrs[k] end
        end
        for _, v in pairs(attrs) do
            if typeof(v) == "string" then return v end
        end
    end
    return nil
end

local function getWeaponName(p)
    local ch = getChar(p)
    if ch then
        local tool = ch:FindFirstChildOfClass("Tool")
        if tool then return tool.Name end
    end
    local wrap = Workspace:FindFirstChild("HWRAP_" .. p.Name)
    local gun = wrap and wrap:FindFirstChild("Gun")
    if gun then
        for _, k in ipairs({ "Weapon", "Name", "Gun", "Id" }) do
            local a = gun:GetAttribute(k)
            if typeof(a) == "string" then return a end
        end
        if gun.Name ~= "Gun" then return gun.Name end
    end
    return nil
end

-- =============================================================
-- MATH / RAY HELPERS
-- =============================================================
local function w2s(pos)
    local v, on = Camera:WorldToViewportPoint(pos)
    return Vector2.new(v.X, v.Y), on, v.Z
end

local function screenCenter()
    local vp = Camera.ViewportSize
    return Vector2.new(vp.X / 2, vp.Y / 2)
end

local function visibleFrom(origin, targetPos, targetChar)
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { LocalPlayer.Character or Workspace, Camera }
    rp.IgnoreWater = true
    local res = Workspace:Raycast(origin, targetPos - origin, rp)
    if not res then return true end
    return targetChar ~= nil and res.Instance:IsDescendantOf(targetChar)
end

-- =============================================================
-- TARGETING
-- =============================================================
local PART_SETS = {
    Head = { "Head" },
    Torso = { "UpperTorso", "Torso", "HumanoidRootPart" },
    Root = { "HumanoidRootPart" },
}
local ALL_PARTS = { "Head", "UpperTorso", "LowerTorso", "HumanoidRootPart", "Torso" }

local function pickPart(ch, mode)
    if mode == "Random" then
        local pool = {}
        for _, n in ipairs({ "Head", "UpperTorso", "HumanoidRootPart", "LowerTorso" }) do
            local p = ch:FindFirstChild(n)
            if p then table.insert(pool, p) end
        end
        return pool[math.random(1, math.max(#pool, 1))]
    end
    if mode == "Closest" then
        local best, bd = nil, math.huge
        local c = screenCenter()
        for _, n in ipairs(ALL_PARTS) do
            local p = ch:FindFirstChild(n)
            if p then
                local s, on = w2s(p.Position)
                if on then
                    local d = (s - c).Magnitude
                    if d < bd then bd, best = d, p end
                end
            end
        end
        return best
    end
    local set = PART_SETS[mode] or PART_SETS.Head
    for _, n in ipairs(set) do
        local p = ch:FindFirstChild(n)
        if p then return p end
    end
    return ch:FindFirstChild("Head") or getRoot(ch)
end

local function predicted(part, strength, speed)
    if strength <= 0 then return part.Position end
    local dist = (Camera.CFrame.Position - part.Position).Magnitude
    return part.Position + part.AssemblyLinearVelocity * (dist / math.max(speed, 1)) * strength
end

local function findTarget(fov, maxDist, partMode, vis, prefix)
    local best, bestPart, bestScore = nil, nil, math.huge
    local c = screenCenter()
    local camPos = Camera.CFrame.Position
    local prio = Options.TargetPriority and Options.TargetPriority.Value or "Crosshair"
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and isAlive(p) and isEnemy(p) then
            local ch = getChar(p)
            local part = ch and pickPart(ch, partMode)
            if part then
                local d3 = (camPos - part.Position).Magnitude
                if d3 <= maxDist then
                    local s, on = w2s(part.Position)
                    if on then
                        local d = (s - c).Magnitude
                        if d <= fov then
                            local score = d
                            if prio == "Distance" then
                                score = d3
                            elseif prio == "Lowest health" then
                                local hm = getHum(ch)
                                score = hm and hm.Health or d
                            end
                            if score < bestScore and (not vis or visibleFrom(camPos, part.Position, ch)) then
                                bestScore, best, bestPart = score, p, part
                            end
                        end
                    end
                end
            end
        end
    end
    return best, bestPart
end

-- =============================================================
-- DRAWING HELPERS
-- =============================================================
local function D(cls, props)
    if not HasDrawing then return nil end
    local ok, o = pcall(function()
        local d = Drawing.new(cls)
        for k, v in pairs(props or {}) do d[k] = v end
        d.Visible = false
        return d
    end)
    if ok and o then
        Hub.Drawings[o] = true
        return o
    end
end

local function killD(o)
    if not o then return end
    pcall(function() o:Remove() end)
    Hub.Drawings[o] = nil
end

local BLACK = Color3.new(0, 0, 0)

-- =============================================================
-- AIM TAB
-- =============================================================
local AimG = Tabs.Aim:AddLeftGroupbox("Aimbot", "crosshair")
AimG:AddToggle("AimOn", { Text = "Enable aimbot", Default = false })
AimG:AddLabel("Aim key"):AddKeyPicker("AimKey", { Default = "MB2", Mode = "Hold", Text = "Aimbot" })
AimG:AddDropdown("AimMode", { Values = { "Mouse", "Camera" }, Default = "Mouse", Text = "Method" })
AimG:AddDropdown("AimPart", { Values = { "Head", "Torso", "Root", "Closest", "Random" }, Default = "Head", Text = "Target part" })
AimG:AddSlider("AimSmooth", { Text = "Smoothing", Default = 4, Min = 1, Max = 30, Rounding = 1 })
AimG:AddSlider("AimFOV", { Text = "FOV radius", Default = 180, Min = 20, Max = 900, Rounding = 0 })
AimG:AddSlider("AimDist", { Text = "Max distance", Default = 1200, Min = 50, Max = 5000, Rounding = 0, Suffix = " st" })
AimG:AddSlider("AimPred", { Text = "Prediction", Default = 0, Min = 0, Max = 2, Rounding = 2 })
AimG:AddSlider("AimBulletSpeed", { Text = "Bullet speed (pred.)", Default = 900, Min = 100, Max = 3000, Rounding = 0 })
AimG:AddToggle("AimSticky", { Text = "Sticky target", Default = false })
AimG:AddToggle("AimVis", { Text = "Visible check", Default = true })

local SilG = Tabs.Aim:AddRightGroupbox("Silent aim", "ghost")
SilG:AddToggle("SilentOn", { Text = "Enable silent aim", Default = false })
SilG:AddToggle("SilentNeedClick", { Text = "Only while firing (M1)", Default = false })
SilG:AddDropdown("SilentPart", { Values = { "Head", "Torso", "Root", "Closest", "Random" }, Default = "Head", Text = "Hit part" })
SilG:AddSlider("SilentFOV", { Text = "FOV radius", Default = 250, Min = 20, Max = 900, Rounding = 0 })
SilG:AddSlider("SilentDist", { Text = "Max distance", Default = 1500, Min = 50, Max = 5000, Rounding = 0, Suffix = " st" })
SilG:AddSlider("SilentHC", { Text = "Hit chance", Default = 100, Min = 1, Max = 100, Rounding = 0, Suffix = "%" })
SilG:AddSlider("SilentPred", { Text = "Prediction", Default = 0, Min = 0, Max = 2, Rounding = 2 })
SilG:AddToggle("SilentVis", { Text = "Visible check", Default = true })
SilG:AddToggle("SilentCamRays", { Text = "Hook camera rays", Default = true, Tooltip = "Redirects ScreenPointToRay / ViewportPointToRay too" })

local TrigG = Tabs.Aim:AddRightGroupbox("Triggerbot", "zap")
TrigG:AddToggle("TrigOn", { Text = "Enable triggerbot", Default = false })
TrigG:AddLabel("Trigger key"):AddKeyPicker("TrigKey", { Default = "None", Mode = "Always", Text = "Triggerbot" })
TrigG:AddSlider("TrigDelay", { Text = "Delay", Default = 40, Min = 0, Max = 400, Rounding = 0, Suffix = " ms" })
TrigG:AddSlider("TrigHold", { Text = "Click hold", Default = 30, Min = 10, Max = 200, Rounding = 0, Suffix = " ms" })

local GenG = Tabs.Aim:AddLeftGroupbox("Targeting", "users")
GenG:AddToggle("TeamCheck", { Text = "Team check", Default = true, Tooltip = "Uses Status.Team, falls back to scoreboard colours" })
GenG:AddDropdown("TargetPriority", { Values = { "Crosshair", "Distance", "Lowest health" }, Default = "Crosshair", Text = "Target priority", Tooltip = "Applies to aimbot and silent aim" })
GenG:AddToggle("ShowFOV", { Text = "Show FOV circle", Default = true }):AddColorPicker("FOVCol", { Default = ACCENT, Title = "FOV color" })
GenG:AddToggle("ShowSilentFOV", { Text = "Show silent FOV", Default = false }):AddColorPicker("SilentFOVCol", { Default = Color3.fromRGB(255, 130, 190), Title = "Silent FOV color" })
GenG:AddToggle("ShowTargetLine", { Text = "Target line", Default = false }):AddColorPicker("TargetLineCol", { Default = Color3.fromRGB(255, 255, 255), Title = "Line color" })

local AimState = { target = nil, part = nil, resX = 0, resY = 0 }
local Silent = { pos = nil, player = nil }
local Mouse1Down = false

local FOVCircle = D("Circle", { NumSides = 64, Thickness = 1, Filled = false })
local SilentCircle = D("Circle", { NumSides = 64, Thickness = 1, Filled = false })
local TargetLine = D("Line", { Thickness = 1 })

local function runAimbot()
    if not (Toggles.AimOn.Value and Options.AimKey:GetState()) then
        AimState.target, AimState.part = nil, nil
        return
    end
    local t, part = AimState.target, AimState.part
    local valid = t and part and part.Parent and isAlive(t)
    if not (Toggles.AimSticky.Value and valid) then
        t, part = findTarget(Options.AimFOV.Value, Options.AimDist.Value, Options.AimPart.Value, Toggles.AimVis.Value)
        AimState.target, AimState.part = t, part
    end
    if not (t and part) then return end

    local aimPos = predicted(part, Options.AimPred.Value, Options.AimBulletSpeed.Value)
    local sm = math.max(Options.AimSmooth.Value, 1)

    if Options.AimMode.Value == "Camera" then
        Camera.CFrame = Camera.CFrame:Lerp(CFrame.new(Camera.CFrame.Position, aimPos), 1 / sm)
    else
        local s, on = w2s(aimPos)
        if not on then return end
        local d = s - screenCenter()
        local mx, my = d.X / sm + AimState.resX, d.Y / sm + AimState.resY
        local ix = mx >= 0 and math.floor(mx) or math.ceil(mx)
        local iy = my >= 0 and math.floor(my) or math.ceil(my)
        AimState.resX, AimState.resY = mx - ix, my - iy
        if mousemoverel and (ix ~= 0 or iy ~= 0) then
            mousemoverel(ix, iy)
        end
    end
end

local function updateSilentTarget()
    Silent.pos, Silent.player = nil, nil
    if not Toggles.SilentOn.Value then return end
    local p, part = findTarget(Options.SilentFOV.Value, Options.SilentDist.Value, Options.SilentPart.Value, Toggles.SilentVis.Value)
    if p and part then
        Silent.player = p
        Silent.pos = predicted(part, Options.SilentPred.Value, 1500)
    end
end

local lastTrig = 0
local function runTrigger()
    if not (Toggles.TrigOn.Value and Options.TrigKey:GetState()) then return end
    if tick() - lastTrig < (Options.TrigDelay.Value + Options.TrigHold.Value) / 1000 then return end
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { LocalPlayer.Character or Workspace, Camera }
    local res = Workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * 2000, rp)
    if not res then return end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local ch = getChar(p)
            if ch and res.Instance:IsDescendantOf(ch) and isAlive(p) and isEnemy(p) then
                lastTrig = tick()
                task.spawn(function()
                    task.wait(Options.TrigDelay.Value / 1000)
                    if mouse1press and mouse1release then
                        mouse1press()
                        task.wait(Options.TrigHold.Value / 1000)
                        mouse1release()
                    elseif mouse1click then
                        mouse1click()
                    end
                end)
                return
            end
        end
    end
end

local function updateFOVDrawings()
    local c = screenCenter()
    if FOVCircle then
        FOVCircle.Visible = Toggles.ShowFOV.Value
        FOVCircle.Position = c
        FOVCircle.Radius = Options.AimFOV.Value
        FOVCircle.Color = Options.FOVCol.Value
    end
    if SilentCircle then
        SilentCircle.Visible = Toggles.ShowSilentFOV.Value and Toggles.SilentOn.Value
        SilentCircle.Position = c
        SilentCircle.Radius = Options.SilentFOV.Value
        SilentCircle.Color = Options.SilentFOVCol.Value
    end
    if TargetLine then
        local pos = Silent.pos or (AimState.part and AimState.part.Position)
        if Toggles.ShowTargetLine.Value and pos then
            local s, on = w2s(pos)
            TargetLine.From = c
            TargetLine.To = s
            TargetLine.Color = Options.TargetLineCol.Value
            TargetLine.Visible = on
        else
            TargetLine.Visible = false
        end
    end
end

-- =============================================================
-- VISUALS TAB (ESP)
-- =============================================================
local EspG = Tabs.Visuals:AddLeftGroupbox("ESP", "eye")
EspG:AddToggle("ESPOn", { Text = "Enable ESP", Default = true })
EspG:AddToggle("ESPEnemyOnly", { Text = "Enemies only", Default = true })
EspG:AddSlider("ESPMaxD", { Text = "Max distance", Default = 3000, Min = 100, Max = 8000, Rounding = 0, Suffix = " st" })
EspG:AddToggle("ESPVisColor", { Text = "Color by visibility", Default = false })
EspG:AddLabel("Visible color"):AddColorPicker("ESPVisCol", { Default = Color3.fromRGB(120, 255, 160) })
EspG:AddLabel("Hidden color"):AddColorPicker("ESPHidCol", { Default = Color3.fromRGB(255, 80, 120) })
EspG:AddToggle("ESPRainbow", { Text = "Rainbow", Default = false })
EspG:AddSlider("ESPRBSpeed", { Text = "Rainbow speed", Default = 5, Min = 1, Max = 20, Rounding = 0 })

local BoxG = Tabs.Visuals:AddLeftGroupbox("Boxes", "square")
BoxG:AddToggle("ESPBox", { Text = "Box", Default = true }):AddColorPicker("ESPBoxCol", { Default = Color3.fromRGB(255, 80, 150) })
BoxG:AddToggle("ESPBoxOut", { Text = "Outline", Default = true })
BoxG:AddToggle("ESPCorner", { Text = "Corner style", Default = false })
BoxG:AddToggle("ESPFill", { Text = "Fill", Default = false }):AddColorPicker("ESPFillCol", { Default = Color3.fromRGB(205, 58, 128) })
BoxG:AddSlider("ESPFillT", { Text = "Fill transparency", Default = 0.75, Min = 0, Max = 1, Rounding = 2 })

local ChamG = Tabs.Visuals:AddLeftGroupbox("Chams / silhouette", "ghost")
ChamG:AddToggle("ChamOn", { Text = "Enable chams", Default = true }):AddColorPicker("ChamFill", { Default = Color3.fromRGB(205, 58, 128) })
ChamG:AddLabel("Outline color"):AddColorPicker("ChamOut", { Default = Color3.fromRGB(255, 255, 255) })
ChamG:AddSlider("ChamFillT", { Text = "Fill transparency", Default = 0.6, Min = 0, Max = 1, Rounding = 2 })
ChamG:AddSlider("ChamOutT", { Text = "Outline transparency", Default = 0, Min = 0, Max = 1, Rounding = 2 })
ChamG:AddToggle("ChamWalls", { Text = "Through walls", Default = true })

local InfoG = Tabs.Visuals:AddRightGroupbox("Info", "user")
InfoG:AddToggle("ESPName", { Text = "Name", Default = true }):AddColorPicker("ESPNameCol", { Default = Color3.new(1, 1, 1) })
InfoG:AddToggle("ESPDist", { Text = "Distance", Default = true }):AddColorPicker("ESPDistCol", { Default = Color3.fromRGB(255, 200, 225) })
InfoG:AddToggle("ESPWep", { Text = "Weapon", Default = true }):AddColorPicker("ESPWepCol", { Default = Color3.fromRGB(255, 150, 200) })
InfoG:AddToggle("ESPHP", { Text = "Health bar", Default = true }):AddColorPicker("ESPHPCol", { Default = Color3.fromRGB(80, 235, 130) })
InfoG:AddToggle("ESPHPText", { Text = "Health number", Default = false })
InfoG:AddToggle("ESPTeam", { Text = "Team tag", Default = false })
InfoG:AddSlider("ESPTextSize", { Text = "Text size", Default = 13, Min = 9, Max = 22, Rounding = 0 })

local BodyG = Tabs.Visuals:AddRightGroupbox("Body", "bone")
BodyG:AddToggle("ESPSkel", { Text = "Skeleton", Default = true }):AddColorPicker("ESPSkelCol", { Default = Color3.new(1, 1, 1) })
BodyG:AddToggle("ESPHead", { Text = "Head dot", Default = false }):AddColorPicker("ESPHeadCol", { Default = Color3.fromRGB(255, 80, 150) })
BodyG:AddSlider("ESPHeadSz", { Text = "Head dot size", Default = 4, Min = 2, Max = 14, Rounding = 0 })
BodyG:AddToggle("ESPLook", { Text = "Look direction", Default = false }):AddColorPicker("ESPLookCol", { Default = Color3.fromRGB(255, 240, 120) })
BodyG:AddSlider("ESPLookLen", { Text = "Look length", Default = 10, Min = 3, Max = 40, Rounding = 0 })

local TracG = Tabs.Visuals:AddRightGroupbox("Tracers / arrows", "move")
TracG:AddToggle("ESPTracer", { Text = "Tracers", Default = true }):AddColorPicker("ESPTracCol", { Default = Color3.fromRGB(255, 80, 150) })
TracG:AddDropdown("ESPTracFrom", { Values = { "Bottom", "Center", "Top", "Mouse" }, Default = "Bottom", Text = "Origin" })
TracG:AddToggle("ESPArrow", { Text = "Off-screen arrows", Default = true }):AddColorPicker("ESPArrowCol", { Default = Color3.fromRGB(255, 80, 150) })
TracG:AddSlider("ESPArrowR", { Text = "Arrow radius", Default = 220, Min = 80, Max = 500, Rounding = 0 })

local XG = Tabs.Visuals:AddLeftGroupbox("Crosshair", "plus")
XG:AddToggle("XOn", { Text = "Custom crosshair", Default = false }):AddColorPicker("XCol", { Default = ACCENT })
XG:AddDropdown("XStyle", { Values = { "Cross", "Circle", "Dot" }, Default = "Cross", Text = "Style" })
XG:AddSlider("XSize", { Text = "Size", Default = 10, Min = 3, Max = 40, Rounding = 0 })
XG:AddSlider("XGap", { Text = "Gap", Default = 4, Min = 0, Max = 20, Rounding = 0 })
XG:AddSlider("XThick", { Text = "Thickness", Default = 2, Min = 1, Max = 5, Rounding = 0 })
XG:AddToggle("XSpin", { Text = "Spin", Default = false })

local SKEL_R15 = {
    { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
}
local SKEL_R6 = {
    { "Head", "Torso" }, { "Torso", "Right Arm" }, { "Torso", "Left Arm" },
    { "Torso", "Right Leg" }, { "Torso", "Left Leg" },
}

local ESPObjects = {}
local RBHue = 0

local function newESP(p)
    if not HasDrawing or ESPObjects[p] then return end
    local e = { vis = true, visT = 0 }
    e.boxOut = D("Square", { Thickness = 3, Filled = false, Color = BLACK })
    e.box    = D("Square", { Thickness = 1, Filled = false })
    e.fill   = D("Square", { Filled = true })
    e.cor = {}
    for i = 1, 8 do e.cor[i] = D("Line", { Thickness = 1.5 }) end
    e.skel = {}
    for i = 1, 14 do e.skel[i] = D("Line", { Thickness = 1.5 }) end
    e.trOut = D("Line", { Thickness = 3, Color = BLACK })
    e.tr    = D("Line", { Thickness = 1.2 })
    e.name  = D("Text", { Center = true, Outline = true, Size = 13 })
    e.dist  = D("Text", { Center = true, Outline = true, Size = 12 })
    e.wep   = D("Text", { Center = true, Outline = true, Size = 12 })
    e.team  = D("Text", { Center = true, Outline = true, Size = 12 })
    e.hpTx  = D("Text", { Center = false, Outline = true, Size = 11 })
    e.hpBg  = D("Square", { Filled = true, Color = BLACK, Transparency = 0.6 })
    e.hpFi  = D("Square", { Filled = true })
    e.hpBo  = D("Square", { Filled = false, Thickness = 1, Color = BLACK })
    e.head  = D("Circle", { Filled = true, NumSides = 20, Thickness = 1 })
    e.look  = D("Line", { Thickness = 2 })
    e.arrow = D("Triangle", { Filled = true, Thickness = 1 })
    ESPObjects[p] = e
end

local function hideESP(e)
    for k, v in pairs(e) do
        if typeof(v) == "table" then
            for _, o in ipairs(v) do pcall(function() o.Visible = false end) end
        elseif typeof(v) ~= "number" and typeof(v) ~= "boolean" and typeof(v) ~= "Instance" then
            pcall(function() v.Visible = false end)
        end
    end
    if e.cham then e.cham.Enabled = false end
end

local function removeESP(p)
    local e = ESPObjects[p]
    if not e then return end
    for k, v in pairs(e) do
        if typeof(v) == "table" then
            for _, o in ipairs(v) do killD(o) end
        elseif k == "cham" then
            pcall(function() v:Destroy() end)
        elseif typeof(v) ~= "number" and typeof(v) ~= "boolean" and typeof(v) ~= "Instance" then
            killD(v)
        end
    end
    ESPObjects[p] = nil
end

local function ensureCham(e, ch)
    if e.cham and e.cham.Parent and e.chamChar == ch then return e.cham end
    if e.cham then pcall(function() e.cham:Destroy() end) end
    local h = Instance.new("Highlight")
    h.Name = randName()
    h.Adornee = ch
    h.Parent = safeParent()
    e.cham, e.chamChar = h, ch
    return h
end

local function textCommon(t, pos, text, col, size)
    t.Text = text
    t.Position = pos
    t.Color = col
    t.Size = size
    t.Visible = true
end

local function updateESP(p)
    local e = ESPObjects[p]
    if not e then return end
    if not Toggles.ESPOn.Value then hideESP(e) return end
    if Toggles.ESPEnemyOnly.Value and not isEnemy(p) then hideESP(e) return end

    local ch = getChar(p)
    local hum, root = getHum(ch), getRoot(ch)
    if not (ch and hum and root and isAlive(p)) then hideESP(e) return end

    local camPos = Camera.CFrame.Position
    local dist = (camPos - root.Position).Magnitude
    if dist > Options.ESPMaxD.Value then hideESP(e) return end

    local head = ch:FindFirstChild("Head") or root

    -- visibility cache
    if tick() - e.visT > 0.15 then
        e.visT = tick()
        e.vis = visibleFrom(camPos, head.Position, ch)
    end

    local baseCol = Options.ESPBoxCol.Value
    local function pick(c)
        if Toggles.ESPRainbow.Value then return Color3.fromHSV(RBHue, 1, 1) end
        if Toggles.ESPVisColor.Value then return e.vis and Options.ESPVisCol.Value or Options.ESPHidCol.Value end
        return c
    end

    -- chams (silhouette)
    if Toggles.ChamOn.Value then
        local h = ensureCham(e, ch)
        h.Enabled = true
        h.DepthMode = Toggles.ChamWalls.Value and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
        h.FillColor = pick(Options.ChamFill.Value)
        h.OutlineColor = Toggles.ESPRainbow.Value and Color3.fromHSV(RBHue, 1, 1) or Options.ChamOut.Value
        h.FillTransparency = Options.ChamFillT.Value
        h.OutlineTransparency = Options.ChamOutT.Value
    elseif e.cham then
        e.cham.Enabled = false
    end

    -- 2D bounding box from the 8 corners of the model bounding box
    local cf, size = ch:GetBoundingBox()
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    local onscreen = true
    for x = -1, 1, 2 do
        for y = -1, 1, 2 do
            for z = -1, 1, 2 do
                local corner = (cf * CFrame.new(size.X / 2 * x, size.Y / 2 * y, size.Z / 2 * z)).Position
                local v = Camera:WorldToViewportPoint(corner)
                if v.Z <= 0 then onscreen = false end
                minX, minY = math.min(minX, v.X), math.min(minY, v.Y)
                maxX, maxY = math.max(maxX, v.X), math.max(maxY, v.Y)
            end
        end
    end

    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)

    -- off-screen arrow
    if not onscreen then
        local s, _, z = w2s(root.Position)
        local dir = s - center
        if z < 0 then dir = -dir end
        if dir.Magnitude < 1 then dir = Vector2.new(0, -1) end
        local ang = math.atan2(dir.Y, dir.X)
        local r = Options.ESPArrowR.Value
        local tip = center + Vector2.new(math.cos(ang), math.sin(ang)) * r
        local left = tip - Vector2.new(math.cos(ang - 0.45), math.sin(ang - 0.45)) * 16
        local right = tip - Vector2.new(math.cos(ang + 0.45), math.sin(ang + 0.45)) * 16
        hideESP(e)
        if Toggles.ChamOn.Value and e.cham then e.cham.Enabled = true end
        if Toggles.ESPArrow.Value then
            e.arrow.PointA, e.arrow.PointB, e.arrow.PointC = tip, left, right
            e.arrow.Color = pick(Options.ESPArrowCol.Value)
            e.arrow.Visible = true
        end
        return
    end
    e.arrow.Visible = false

    local bw, bh = maxX - minX, maxY - minY
    if bw < 2 or bh < 2 then hideESP(e) return end
    local tl = Vector2.new(minX, minY)
    local bsize = Vector2.new(bw, bh)
    local col = pick(baseCol)
    local textSize = Options.ESPTextSize.Value

    -- box / corners / fill
    if Toggles.ESPBox.Value and not Toggles.ESPCorner.Value then
        e.boxOut.Position, e.boxOut.Size = tl, bsize
        e.boxOut.Visible = Toggles.ESPBoxOut.Value
        e.box.Position, e.box.Size, e.box.Color = tl, bsize, col
        e.box.Visible = true
    else
        e.boxOut.Visible, e.box.Visible = false, false
    end

    if Toggles.ESPBox.Value and Toggles.ESPCorner.Value then
        local L = math.min(bw, bh) * 0.28
        local tr_, bl_, br_ = tl + Vector2.new(bw, 0), tl + Vector2.new(0, bh), tl + bsize
        local segs = {
            { tl, tl + Vector2.new(L, 0) }, { tl, tl + Vector2.new(0, L) },
            { tr_, tr_ + Vector2.new(-L, 0) }, { tr_, tr_ + Vector2.new(0, L) },
            { bl_, bl_ + Vector2.new(L, 0) }, { bl_, bl_ + Vector2.new(0, -L) },
            { br_, br_ + Vector2.new(-L, 0) }, { br_, br_ + Vector2.new(0, -L) },
        }
        for i = 1, 8 do
            e.cor[i].From, e.cor[i].To, e.cor[i].Color = segs[i][1], segs[i][2], col
            e.cor[i].Visible = true
        end
    else
        for i = 1, 8 do e.cor[i].Visible = false end
    end

    if Toggles.ESPFill.Value then
        e.fill.Position, e.fill.Size = tl, bsize
        e.fill.Color = pick(Options.ESPFillCol.Value)
        e.fill.Transparency = 1 - Options.ESPFillT.Value
        e.fill.Visible = true
    else
        e.fill.Visible = false
    end

    -- skeleton
    if Toggles.ESPSkel.Value then
        local bones = ch:FindFirstChild("UpperTorso") and SKEL_R15 or SKEL_R6
        for i = 1, 14 do
            local l, b = e.skel[i], bones[i]
            if b then
                local a, c = ch:FindFirstChild(b[1]), ch:FindFirstChild(b[2])
                if a and c then
                    local sa, oa = w2s(a.Position)
                    local sc, oc = w2s(c.Position)
                    l.From, l.To, l.Color = sa, sc, pick(Options.ESPSkelCol.Value)
                    l.Visible = oa and oc
                else
                    l.Visible = false
                end
            else
                l.Visible = false
            end
        end
    else
        for i = 1, 14 do e.skel[i].Visible = false end
    end

    -- head dot
    if Toggles.ESPHead.Value then
        local s, on = w2s(head.Position)
        e.head.Position, e.head.Radius, e.head.Color = s, Options.ESPHeadSz.Value, pick(Options.ESPHeadCol.Value)
        e.head.Visible = on
    else
        e.head.Visible = false
    end

    -- look direction
    if Toggles.ESPLook.Value then
        local a, ao = w2s(head.Position)
        local b, bo = w2s(head.Position + head.CFrame.LookVector * Options.ESPLookLen.Value)
        e.look.From, e.look.To, e.look.Color = a, b, pick(Options.ESPLookCol.Value)
        e.look.Visible = ao and bo
    else
        e.look.Visible = false
    end

    -- tracer
    if Toggles.ESPTracer.Value then
        local o = Options.ESPTracFrom.Value
        local from = (o == "Top" and Vector2.new(vp.X / 2, 0))
            or (o == "Center" and center)
            or (o == "Mouse" and UserInputService:GetMouseLocation())
            or Vector2.new(vp.X / 2, vp.Y)
        local to = Vector2.new(minX + bw / 2, maxY)
        e.trOut.From, e.trOut.To, e.trOut.Visible = from, to, true
        e.tr.From, e.tr.To, e.tr.Color, e.tr.Visible = from, to, pick(Options.ESPTracCol.Value), true
    else
        e.tr.Visible, e.trOut.Visible = false, false
    end

    -- texts
    local cx = minX + bw / 2
    if Toggles.ESPName.Value then
        textCommon(e.name, Vector2.new(cx, minY - textSize - 3), p.DisplayName, pick(Options.ESPNameCol.Value), textSize)
    else
        e.name.Visible = false
    end

    local below = maxY + 2
    if Toggles.ESPDist.Value then
        textCommon(e.dist, Vector2.new(cx, below), string.format("[%dm]", math.floor(dist)), pick(Options.ESPDistCol.Value), textSize - 1)
        below = below + textSize
    else
        e.dist.Visible = false
    end
    if Toggles.ESPWep.Value then
        local wn = getWeaponName(p)
        if wn then
            textCommon(e.wep, Vector2.new(cx, below), wn, pick(Options.ESPWepCol.Value), textSize - 1)
            below = below + textSize
        else
            e.wep.Visible = false
        end
    else
        e.wep.Visible = false
    end
    if Toggles.ESPTeam.Value then
        local t = statusTeam(p) or slotTeam(p)
        if t then
            textCommon(e.team, Vector2.new(cx, below), t, Color3.fromRGB(255, 190, 220), textSize - 1)
        else
            e.team.Visible = false
        end
    else
        e.team.Visible = false
    end

    -- health bar
    if Toggles.ESPHP.Value then
        local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        local bx = minX - 6
        e.hpBg.Position, e.hpBg.Size = Vector2.new(bx, minY), Vector2.new(3, bh)
        e.hpBo.Position, e.hpBo.Size = Vector2.new(bx - 1, minY - 1), Vector2.new(5, bh + 2)
        local fh = bh * pct
        e.hpFi.Position, e.hpFi.Size = Vector2.new(bx, minY + bh - fh), Vector2.new(3, fh)
        e.hpFi.Color = Toggles.ESPRainbow.Value and Color3.fromHSV(RBHue, 1, 1)
            or Color3.fromHSV(pct * 0.33, 0.85, 1):Lerp(Options.ESPHPCol.Value, 0.35)
        e.hpBg.Visible, e.hpBo.Visible, e.hpFi.Visible = true, true, true
        if Toggles.ESPHPText.Value then
            textCommon(e.hpTx, Vector2.new(bx - 22, minY + bh - fh - 5), tostring(math.floor(hum.Health)), Color3.new(1, 1, 1), 11)
        else
            e.hpTx.Visible = false
        end
    else
        e.hpBg.Visible, e.hpBo.Visible, e.hpFi.Visible, e.hpTx.Visible = false, false, false, false
    end
end

-- crosshair
local XLines = {}
for i = 1, 10 do XLines[i] = D("Line", { Thickness = 2 }) end
local XCircle = D("Circle", { NumSides = 32, Filled = false })
local XSpinAng = 0

local function updateCrosshair()
    for _, l in ipairs(XLines) do if l then l.Visible = false end end
    if XCircle then XCircle.Visible = false end
    if not Toggles.XOn.Value then return end
    local c = screenCenter()
    local size, gap, th, col = Options.XSize.Value, Options.XGap.Value, Options.XThick.Value, Options.XCol.Value
    local style = Options.XStyle.Value
    if Toggles.XSpin.Value then XSpinAng = XSpinAng + 0.03 end
    local ca, sa = math.cos(XSpinAng), math.sin(XSpinAng)
    local function rot(v) return Vector2.new(v.X * ca - v.Y * sa, v.X * sa + v.Y * ca) end

    if style == "Cross" then
        local dirs = { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) }
        for i, d in ipairs(dirs) do
            local l = XLines[i]
            l.From = c + rot(d * gap)
            l.To = c + rot(d * (gap + size))
            l.Color, l.Thickness, l.Visible = col, th, true
        end
    elseif style == "Circle" and XCircle then
        XCircle.Position, XCircle.Radius, XCircle.Color, XCircle.Thickness, XCircle.Visible = c, size, col, th, true
    end
    if style == "Dot" or style == "Cross" then
        local l = XLines[5]
        l.From, l.To, l.Color, l.Thickness, l.Visible = c - Vector2.new(1, 0), c + Vector2.new(1, 0), col, th, true
    end
end

local function trackPlayer(p)
    if p == LocalPlayer then return end
    newESP(p)
end

for _, p in ipairs(Players:GetPlayers()) do trackPlayer(p) end
connect(Players.PlayerAdded, trackPlayer)
connect(Players.PlayerRemoving, removeESP)

-- =============================================================
-- SKINS TAB
-- =============================================================
local Skin = { backup = {}, map = {} }

local function vmFolder()
    return ReplicatedStorage:FindFirstChild("Viewmodels") or ReplicatedStorage:FindFirstChild("ViewModels")
end

local function listWeapons()
    local out, vm = {}, vmFolder()
    if vm then
        for _, c in ipairs(vm:GetChildren()) do
            if c.Name:sub(1, 2) == "v_" then table.insert(out, c.Name:sub(3)) end
        end
    end
    table.sort(out)
    if #out == 0 then out = { "none found" } end
    return out
end

local function listArms()
    local out, vm = {}, vmFolder()
    local arms = vm and vm:FindFirstChild("Arms")
    if arms then
        for _, c in ipairs(arms:GetChildren()) do table.insert(out, c.Name) end
    end
    table.sort(out)
    if #out == 0 then out = { "none found" } end
    return out
end

local function listCamos()
    local out, f = {}, ReplicatedStorage:FindFirstChild("Skins")
    if f then
        for _, c in ipairs(f:GetChildren()) do table.insert(out, c.Name) end
    end
    table.sort(out)
    if #out == 0 then out = { "none found" } end
    return out
end

local function getSource(kind, name)
    local vm = vmFolder()
    if not vm then return nil end
    if kind == "Arms" then
        local arms = vm:FindFirstChild("Arms")
        return arms and arms:FindFirstChild(name)
    end
    return vm:FindFirstChild("v_" .. name)
end

local function applySwap(weapon, kind, name)
    local vm = vmFolder()
    if not vm then return false, "Viewmodels folder not found" end
    local target = vm:FindFirstChild("v_" .. weapon)
    if not target then return false, "no viewmodel for " .. weapon end
    local src = getSource(kind, name)
    if not src then return false, "source " .. name .. " not found" end
    if not Skin.backup[weapon] then Skin.backup[weapon] = target:Clone() end
    local tag = kind .. ":" .. name
    if target:GetAttribute("VelvetSwap") == tag then return true, "already applied" end
    local new = src:Clone()
    new.Name = "v_" .. weapon
    new:SetAttribute("VelvetSwap", tag)
    target:Destroy()
    new.Parent = vm
    return true, weapon .. " -> " .. name
end

local function revertSwap(weapon)
    local vm = vmFolder()
    local b = Skin.backup[weapon]
    if not (vm and b) then return false, "no backup for " .. tostring(weapon) end
    local cur = vm:FindFirstChild("v_" .. weapon)
    if cur then cur:Destroy() end
    local r = b:Clone()
    r.Parent = vm
    Skin.map[weapon] = nil
    return true, weapon .. " restored"
end

local SkG = Tabs.Skins:AddLeftGroupbox("Viewmodel changer", "box")
SkG:AddLabel("Swaps ReplicatedStorage.Viewmodels.v_<weapon> with the chosen source.", true)
SkG:AddDropdown("SkTarget", { Values = { "(current)" }, Default = "(current)", Text = "Weapon to change" })
SkG:AddDropdown("SkKind", { Values = { "Weapon viewmodel", "Arms" }, Default = "Weapon viewmodel", Text = "Source type" })
SkG:AddDropdown("SkWeaponSrc", { Values = listWeapons(), Default = 1, Text = "Source weapon" })
SkG:AddDropdown("SkArmsSrc", { Values = listArms(), Default = 1, Text = "Source arms" })
SkG:AddToggle("SkAuto", { Text = "Keep applied", Default = true, Tooltip = "Re-applies if the game refreshes the viewmodel" })

local function resolveTargetWeapon()
    local t = Options.SkTarget.Value
    if t == "(current)" or t == nil then
        return getCurrentWeapon()
    end
    return t
end

SkG:AddButton({ Text = "Apply", Func = function()
    local w = resolveTargetWeapon()
    if not w then return notify("Skins", "Couldn't read your current weapon.", 4) end
    local kind = Options.SkKind.Value == "Arms" and "Arms" or "Weapon"
    local name = kind == "Arms" and Options.SkArmsSrc.Value or Options.SkWeaponSrc.Value
    local ok, msg = applySwap(w, kind, name)
    if ok then Skin.map[w] = { kind = kind, name = name } end
    notify("Skins", msg, ok and 3 or 5)
end })
SkG:AddButton({ Text = "Revert weapon", Func = function()
    local w = resolveTargetWeapon()
    if not w then return notify("Skins", "Couldn't read your current weapon.", 4) end
    local _, msg = revertSwap(w)
    notify("Skins", msg, 3)
end })
SkG:AddButton({ Text = "Revert all", DoubleClick = true, Func = function()
    local n = 0
    for w in pairs(Skin.backup) do
        if revertSwap(w) then n += 1 end
    end
    notify("Skins", "Restored " .. n .. " viewmodel(s)", 3)
end })
SkG:AddButton({ Text = "Refresh lists", Func = function()
    local ws = listWeapons()
    Options.SkWeaponSrc:SetValues(ws)
    Options.SkArmsSrc:SetValues(listArms())
    local t = { "(current)" }
    for _, w in ipairs(ws) do table.insert(t, w) end
    Options.SkTarget:SetValues(t)
    if Options.CamoSrc then Options.CamoSrc:SetValues(listCamos()) end
    notify("Skins", "Lists refreshed", 2)
end })

local DataG = Tabs.Skins:AddRightGroupbox("Loadout values", "sliders")
DataG:AddLabel("LocalPlayer.Data holds melee / camo / skin / card / kill effect / announcer.", true)

local function dataKeys()
    local out, d = {}, LocalPlayer:FindFirstChild("Data")
    if d then
        for _, c in ipairs(d:GetChildren()) do
            if c:IsA("ValueBase") then table.insert(out, c.Name) end
        end
    end
    table.sort(out)
    if #out == 0 then out = { "none found" } end
    return out
end

DataG:AddDropdown("DataKey", { Values = dataKeys(), Default = 1, Text = "Value" })
DataG:AddInput("DataVal", { Default = "", Text = "New value", Placeholder = "e.g. a skin / camo name", Finished = true })
DataG:AddButton({ Text = "Show current", Func = function()
    local d = LocalPlayer:FindFirstChild("Data")
    local v = d and d:FindFirstChild(Options.DataKey.Value)
    notify("Data", v and (v.Name .. " = " .. tostring(v.Value)) or "not found", 4)
end })
DataG:AddButton({ Text = "Set value (client)", Func = function()
    local d = LocalPlayer:FindFirstChild("Data")
    local v = d and d:FindFirstChild(Options.DataKey.Value)
    if not v then return notify("Data", "value not found", 3) end
    local ok = pcall(function()
        if v:IsA("StringValue") then v.Value = Options.DataVal.Value
        elseif v:IsA("NumberValue") or v:IsA("IntValue") then v.Value = tonumber(Options.DataVal.Value) or v.Value
        elseif v:IsA("BoolValue") then v.Value = Options.DataVal.Value:lower() == "true"
        else v.Value = Options.DataVal.Value end
    end)
    notify("Data", ok and ("set " .. v.Name) or "write failed", 3)
end })
DataG:AddButton({ Text = "Refresh keys", Func = function() Options.DataKey:SetValues(dataKeys()) end })

DataG:AddDivider()
DataG:AddDropdown("CamoSrc", { Values = listCamos(), Default = 1, Text = "Camo (Skins folder)" })
DataG:AddButton({ Text = "Equip camo (client)", Func = function()
    local name = Options.CamoSrc.Value
    local d = LocalPlayer:FindFirstChild("Data")
    local hit
    if d then
        for _, c in ipairs(d:GetChildren()) do
            if c:IsA("StringValue") and c.Name:lower():find("camo") then hit = c break end
        end
    end
    if not hit then return notify("Camo", "No camo value in Data.", 4) end
    hit.Value = name
    notify("Camo", "Set to " .. name, 3)
end })

task.spawn(function()
    task.wait(0.5)
    local t = { "(current)" }
    for _, w in ipairs(listWeapons()) do table.insert(t, w) end
    pcall(function() Options.SkTarget:SetValues(t) end)
end)

local lastSkinCheck = 0
local function skinLoop()
    if not Toggles.SkAuto.Value or tick() - lastSkinCheck < 1.5 then return end
    lastSkinCheck = tick()
    for w, m in pairs(Skin.map) do
        applySwap(w, m.kind, m.name)
    end
end

-- =============================================================
-- PLAYER TAB (movement, gravity)
-- =============================================================
local MoveG = Tabs.Player:AddLeftGroupbox("Movement", "move")
MoveG:AddToggle("FlyOn", { Text = "Fly", Default = false }):AddKeyPicker("FlyKey", { Default = "F", Mode = "Toggle", Text = "Fly", SyncToggleState = true })
MoveG:AddSlider("FlySpeed", { Text = "Fly speed", Default = 60, Min = 10, Max = 250, Rounding = 0 })
MoveG:AddToggle("SpeedOn", { Text = "Speed (CFrame)", Default = false }):AddKeyPicker("SpeedKey", { Default = "None", Mode = "Toggle", Text = "Speed", SyncToggleState = true })
MoveG:AddSlider("SpeedVal", { Text = "Extra speed", Default = 20, Min = 1, Max = 120, Rounding = 0 })
MoveG:AddToggle("Noclip", { Text = "Noclip", Default = false }):AddKeyPicker("NoclipKey", { Default = "N", Mode = "Toggle", Text = "Noclip", SyncToggleState = true })
MoveG:AddToggle("InfJump", { Text = "Infinite jump", Default = false })
MoveG:AddToggle("Bhop", { Text = "Bunny hop", Default = false })

local GravG = Tabs.Player:AddRightGroupbox("Gravity manipulator", "arrow-down")
GravG:AddLabel("Edits HumanoidRootPart.CustomGravity.Force (default Y ≈ 2100).", true)
GravG:AddToggle("GravOn", { Text = "Enable", Default = false }):AddKeyPicker("GravKey", { Default = "None", Mode = "Toggle", Text = "Gravity", SyncToggleState = true })
GravG:AddSlider("GravY", { Text = "Force Y", Default = 2700, Min = 0, Max = 8000, Rounding = 0 })
GravG:AddSlider("GravX", { Text = "Force X", Default = 0, Min = -3000, Max = 3000, Rounding = 0 })
GravG:AddSlider("GravZ", { Text = "Force Z", Default = 0, Min = -3000, Max = 3000, Rounding = 0 })
GravG:AddButton({ Text = "Low gravity", Func = function() Options.GravY:SetValue(1200) Toggles.GravOn:SetValue(true) end })
GravG:AddButton({ Text = "Heavy gravity", Func = function() Options.GravY:SetValue(5200) Toggles.GravOn:SetValue(true) end })
GravG:AddButton({ Text = "Reset to default", Func = function() Toggles.GravOn:SetValue(false) end })

local ConvG = Tabs.Player:AddLeftGroupbox("Utility", "wrench")
ConvG:AddToggle("AntiAFK", { Text = "Anti-AFK", Default = true })
ConvG:AddToggle("FOVOn", { Text = "Camera FOV", Default = false })
ConvG:AddSlider("FOVVal", { Text = "FOV", Default = 90, Min = 40, Max = 120, Rounding = 0 })
ConvG:AddButton({ Text = "Reset character", Func = function()
    local h = getHum(LocalPlayer.Character)
    if h then h.Health = 0 end
end })

local Fly = { vel = Vector3.zero }
local GravOrig

local function localParts()
    local ch = LocalPlayer.Character
    return ch, getHum(ch), ch and ch:FindFirstChild("HumanoidRootPart")
end

local function movementStep(dt)
    local ch, hum, hrp = localParts()
    if not (ch and hum and hrp) then return end

    -- gravity manipulator
    local cg = hrp:FindFirstChild("CustomGravity")
    if cg and typeof(cg.Force) == "Vector3" then
        if Toggles.GravOn.Value then
            if not GravOrig then GravOrig = cg.Force end
            cg.Force = Vector3.new(Options.GravX.Value, Options.GravY.Value, Options.GravZ.Value)
        elseif GravOrig then
            cg.Force = GravOrig
            GravOrig = nil
        end
    end

    local typing = UserInputService:GetFocusedTextBox() ~= nil

    if Toggles.FlyOn.Value and not typing then
        local look, right = Camera.CFrame.LookVector, Camera.CFrame.RightVector
        local dir = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += look end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= look end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += right end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= right end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
        hrp.AssemblyLinearVelocity = Vector3.zero
        if dir.Magnitude > 0 then
            hrp.CFrame = hrp.CFrame + dir.Unit * Options.FlySpeed.Value * dt
        end
    elseif Toggles.SpeedOn.Value and hum.MoveDirection.Magnitude > 0 then
        hrp.CFrame = hrp.CFrame + hum.MoveDirection * Options.SpeedVal.Value * dt
    end

    if Toggles.Bhop.Value and not typing and UserInputService:IsKeyDown(Enum.KeyCode.Space) and hum.FloorMaterial ~= Enum.Material.Air then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end

connect(RunService.Stepped, function()
    if not Toggles.Noclip.Value then return end
    local ch = LocalPlayer.Character
    if not ch then return end
    for _, part in ipairs(ch:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
    end
end)

connect(UserInputService.JumpRequest, function()
    if not Toggles.InfJump.Value then return end
    local h = getHum(LocalPlayer.Character)
    if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

connect(LocalPlayer.CharacterAdded, function() GravOrig = nil end)

connect(LocalPlayer.Idled, function()
    if not Toggles.AntiAFK.Value then return end
    pcall(function()
        local vu = game:GetService("VirtualUser")
        vu:CaptureController()
        vu:ClickButton2(Vector2.new())
    end)
end)

-- =============================================================
-- WORLD TAB
-- =============================================================
local LitG = Tabs.World:AddLeftGroupbox("Lighting", "sun")
LitG:AddToggle("FullBright", { Text = "Fullbright", Default = false })
LitG:AddToggle("NoFog", { Text = "No fog", Default = false })
LitG:AddToggle("NoShadows", { Text = "No shadows", Default = false })
LitG:AddToggle("TimeOn", { Text = "Force time", Default = false })
LitG:AddSlider("TimeVal", { Text = "Clock time", Default = 14, Min = 0, Max = 24, Rounding = 1 })
LitG:AddToggle("NoPost", { Text = "Remove post-processing", Default = false })

local AmbG = Tabs.World:AddRightGroupbox("Ambience", "palette")
local AMBIENCE = {
    ["Velvet dusk"]   = { Ambient = Color3.fromRGB(70, 30, 55),  OutdoorAmbient = Color3.fromRGB(90, 40, 70),  Brightness = 1.5, ClockTime = 18.5, FogColor = Color3.fromRGB(70, 25, 55) },
    ["Neon night"]    = { Ambient = Color3.fromRGB(35, 20, 60),  OutdoorAmbient = Color3.fromRGB(50, 25, 90),  Brightness = 1.2, ClockTime = 22,   FogColor = Color3.fromRGB(40, 20, 70) },
    ["Bright morning"]= { Ambient = Color3.fromRGB(190, 190, 190), OutdoorAmbient = Color3.fromRGB(190, 190, 190), Brightness = 3, ClockTime = 10,  FogColor = Color3.fromRGB(200, 200, 255) },
    ["Blood moon"]    = { Ambient = Color3.fromRGB(100, 30, 30), OutdoorAmbient = Color3.fromRGB(85, 20, 20),  Brightness = 0.8, ClockTime = 20,   FogColor = Color3.fromRGB(100, 20, 20) },
}
local ambNames = {}
for k in pairs(AMBIENCE) do table.insert(ambNames, k) end
table.sort(ambNames)
AmbG:AddToggle("AmbOn", { Text = "Enable preset", Default = false })
AmbG:AddDropdown("AmbPreset", { Values = ambNames, Default = 1, Text = "Preset" })
AmbG:AddToggle("AmbCustom", { Text = "Custom ambient", Default = false }):AddColorPicker("AmbCol", { Default = Color3.fromRGB(120, 50, 90) })

local CCG = Tabs.World:AddLeftGroupbox("Color grading", "contrast")
CCG:AddToggle("CCOn", { Text = "Enable", Default = false })
CCG:AddSlider("CCSat", { Text = "Saturation", Default = 0.2, Min = -1, Max = 2, Rounding = 2 })
CCG:AddSlider("CCCon", { Text = "Contrast", Default = 0.1, Min = -1, Max = 1, Rounding = 2 })
CCG:AddSlider("CCBri", { Text = "Brightness", Default = 0, Min = -0.5, Max = 0.5, Rounding = 2 })
CCG:AddLabel("Tint"):AddColorPicker("CCTint", { Default = Color3.fromRGB(255, 225, 240) })

local OrigLight = {}
for _, k in ipairs({ "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "FogColor", "FogEnd", "GlobalShadows" }) do
    OrigLight[k] = Lighting[k]
end

local StoredPost = {}
local CC

local function worldStep()
    local amb = Toggles.AmbOn.Value and AMBIENCE[Options.AmbPreset.Value]

    if Toggles.FullBright.Value then
        Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness = Color3.new(1, 1, 1), Color3.new(1, 1, 1), 2
    elseif amb then
        for k, v in pairs(amb) do Lighting[k] = v end
    elseif Toggles.AmbCustom.Value then
        Lighting.Ambient, Lighting.OutdoorAmbient = Options.AmbCol.Value, Options.AmbCol.Value
    else
        Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness = OrigLight.Ambient, OrigLight.OutdoorAmbient, OrigLight.Brightness
    end

    if Toggles.NoFog.Value then Lighting.FogEnd = 1e9
    elseif not amb then Lighting.FogEnd = OrigLight.FogEnd end

    Lighting.GlobalShadows = not Toggles.NoShadows.Value and OrigLight.GlobalShadows

    if Toggles.TimeOn.Value then Lighting.ClockTime = Options.TimeVal.Value end

    if Toggles.NoPost.Value then
        for _, o in ipairs(Lighting:GetChildren()) do
            if o:IsA("PostEffect") and o.Name ~= "VelvetCC" then
                if StoredPost[o] == nil then StoredPost[o] = o.Enabled end
                o.Enabled = false
            end
        end
    else
        for o, e in pairs(StoredPost) do if o.Parent then o.Enabled = e end end
        table.clear(StoredPost)
    end

    if Toggles.CCOn.Value then
        if not CC or not CC.Parent then
            CC = Instance.new("ColorCorrectionEffect")
            CC.Name = "VelvetCC"
            CC.Parent = Lighting
        end
        CC.Saturation, CC.Contrast, CC.Brightness, CC.TintColor = Options.CCSat.Value, Options.CCCon.Value, Options.CCBri.Value, Options.CCTint.Value
        CC.Enabled = true
    elseif CC then
        CC.Enabled = false
    end

    if Toggles.FOVOn.Value then Camera.FieldOfView = Options.FOVVal.Value end
end

-- =============================================================
-- INFO TAB
-- =============================================================
local InfG = Tabs.Info:AddLeftGroupbox("Match", "swords")
local lblMode   = InfG:AddLabel("Mode / map: -", true)
local lblWeapon = InfG:AddLabel("Weapon: -", true)
local lblTeam   = InfG:AddLabel("Team: -", true)
local lblState  = InfG:AddLabel("State: -", true)

local PerfG = Tabs.Info:AddRightGroupbox("Session", "activity")
local lblFps   = PerfG:AddLabel("FPS: -")
local lblPing  = PerfG:AddLabel("Ping: -")
local lblPlr   = PerfG:AddLabel("Players: -")

local lastInfo = 0
local fpsAcc, fpsN = 0, 0
local function infoStep(dt)
    fpsAcc, fpsN = fpsAcc + dt, fpsN + 1
    if tick() - lastInfo < 0.5 then return end
    lastInfo = tick()

    local c = getScoreboard()
    local b = c and c:FindFirstChild("Bottom")
    local i = b and b:FindFirstChild("Information")
    lblMode:SetText("Mode / map: " .. ((i and i:IsA("TextLabel") and i.Text ~= "") and i.Text or "-"))
    lblWeapon:SetText("Weapon: " .. (getCurrentWeapon() or "-"))
    lblTeam:SetText("Team: " .. (statusTeam(LocalPlayer) or slotTeam(LocalPlayer) or "-"))
    lblState:SetText("State: " .. (isInMatch(LocalPlayer) and "in match" or "menu / dead"))
    lblFps:SetText("FPS: " .. math.floor(fpsN / math.max(fpsAcc, 0.001)))
    fpsAcc, fpsN = 0, 0
    local ok, ping = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
    lblPing:SetText("Ping: " .. (ok and (math.floor(ping) .. " ms") or "-"))
    lblPlr:SetText("Players: " .. #Players:GetPlayers())
end

-- =============================================================
-- SETTINGS TAB
-- =============================================================
local MenuG = Tabs.Settings:AddLeftGroupbox("Menu", "wrench")
MenuG:AddToggle("KBMenu", { Default = false, Text = "Keybind list", Callback = function(v) Library.KeybindFrame.Visible = v end })
MenuG:AddToggle("CustomCursor", { Text = "Custom cursor", Default = true, Callback = function(v) Library.ShowCustomCursor = v end })
MenuG:AddDropdown("NotifSide", { Values = { "Left", "Right" }, Default = "Right", Text = "Notification side", Callback = function(v) Library:SetNotifySide(v) end })
MenuG:AddDropdown("DPI", { Values = { "75%", "100%", "125%", "150%" }, Default = "100%", Text = "DPI scale", Callback = function(v) Library:SetDPIScale(tonumber((v:gsub("%%", "")))) end })
MenuG:AddLabel("Menu key"):AddKeyPicker("MenuKB", { Default = "RightShift", NoUI = true, Text = "Menu" })
MenuG:AddButton({ Text = "Unload", DoubleClick = true, Func = function() Library:Unload() end })
Library.ToggleKeybind = Options.MenuKB

local ProtG = Tabs.Settings:AddRightGroupbox("Protection", "shield")
ProtG:AddToggle("AntiKick", { Text = "Block client kicks", Default = true })
ProtG:AddToggle("SilenceLogs", { Text = "Silence error logs", Default = true, Tooltip = "Disables ScriptContext.Error / LogService hooks from game scripts" })
ProtG:AddLabel("Names are randomised, UI sits in gethui, CFrame movement avoids touching WalkSpeed.", true)

local SrvG = Tabs.Settings:AddRightGroupbox("Server", "globe")
SrvG:AddButton({ Text = "Rejoin", DoubleClick = true, Func = function()
    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
end })
SrvG:AddButton({ Text = "Server hop", DoubleClick = true, Func = function()
    local ok, body = pcall(function()
        return game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100")
    end)
    if not ok then return notify("Server", "Couldn't fetch the server list.", 4) end
    local data = HttpService:JSONDecode(body)
    for _, s in ipairs(data.data or {}) do
        if s.id ~= game.JobId and s.playing < s.maxPlayers - 1 then
            return TeleportService:TeleportToPlaceInstance(game.PlaceId, s.id, LocalPlayer)
        end
    end
    notify("Server", "No free server found.", 4)
end })
SrvG:AddButton({ Text = "Copy join script", Func = function()
    if setclipboard then
        setclipboard(('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s")'):format(game.PlaceId, game.JobId))
        notify("Server", "Copied.", 2)
    end
end })

Tabs.Settings:AddLeftGroupbox("Performance", "gauge"):AddButton({ Text = "Quick potato (see Utility)", Func = function()
    Toggles.PotatoOn:SetValue(true)
end })

-- =============================================================
-- SHARED PROPERTY HELPERS
-- =============================================================
local function setIf(o, k, v)
    if v == nil then return end
    pcall(function() if o[k] ~= v then o[k] = v end end)
end

local function snapshot(o, keys)
    local t = {}
    for _, k in ipairs(keys) do
        local ok, v = pcall(function() return o[k] end)
        if ok then t[k] = v end
    end
    return t
end

local function restoreProps(o, t)
    for k, v in pairs(t) do pcall(function() o[k] = v end) end
end

local function syncOpt(name, v)
    local o = Options[name]
    if not o or v == nil then return end
    pcall(function()
        if typeof(v) == "Color3" and o.SetValueRGB then o:SetValueRGB(v) else o:SetValue(v) end
    end)
end

local Terrain = Workspace:FindFirstChildOfClass("Terrain")

-- =============================================================
-- POTATO MODE (state + logic)
-- =============================================================
local Potato = { on = false, orig = setmetatable({}, { __mode = "k" }), removed = {}, lite = {}, conn = nil, gen = 0 }

local function isCharPart(o)
    local a = o.Parent
    while a and a ~= Workspace do
        if a:IsA("Model") and a:FindFirstChildOfClass("Humanoid") then return true end
        a = a.Parent
    end
    return false
end

local function potatoApply(o)
    if Potato.orig[o] ~= nil then return end
    if o == Camera or o:IsDescendantOf(Camera) then return end
    local lc = LocalPlayer.Character
    if lc and o:IsDescendantOf(lc) then return end
    if not Toggles.PotChars.Value and isCharPart(o) then return end

    local rec = {}
    if o:IsA("BasePart") then
        if Toggles.PotMat.Value then rec.Material = o.Material; o.Material = Enum.Material.SmoothPlastic end
        if Toggles.PotColor.Value then
            rec.Color = o.Color
            o.Color = Toggles.PotRandom.Value and Color3.fromHSV(math.random(), 1, 1) or Options.PotColorVal.Value
        end
        if Toggles.PotShadow.Value then rec.CastShadow = o.CastShadow; o.CastShadow = false end
        rec.Reflectance = o.Reflectance; o.Reflectance = 0
        if o:IsA("MeshPart") then
            rec.RenderFidelity = o.RenderFidelity
            o.RenderFidelity = Enum.RenderFidelity.Performance
            if Toggles.PotTex.Value then rec.TextureID = o.TextureID; o.TextureID = "" end
        end
    elseif o:IsA("Decal") or o:IsA("Texture") then
        if Toggles.PotTex.Value then rec.Transparency = o.Transparency; o.Transparency = 1 end
    elseif o:IsA("SpecialMesh") then
        if Toggles.PotTex.Value then rec.TextureId = o.TextureId; o.TextureId = "" end
    elseif o:IsA("SurfaceAppearance") then
        if Toggles.PotTex.Value then Potato.removed[o] = o.Parent; o.Parent = nil end
    elseif o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke") or o:IsA("Fire") or o:IsA("Sparkles") then
        if Toggles.PotFX.Value then rec.Enabled = o.Enabled; o.Enabled = false end
    elseif o:IsA("Light") then
        if Toggles.PotFX.Value then rec.Enabled = o.Enabled; o.Enabled = false end
    end
    Potato.orig[o] = rec
end

local function potatoEnable()
    Potato.on = true
    Potato.gen += 1
    local gen = Potato.gen
    local L = Potato.lite

    pcall(function() L.quality = settings().Rendering.QualityLevel end)
    if Toggles.PotQuality.Value then
        pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
        if sethiddenproperty and gethiddenproperty then
            pcall(function()
                L.tech = gethiddenproperty(Lighting, "Technology")
                sethiddenproperty(Lighting, "Technology", Enum.Technology.Compatibility)
            end)
        end
    end

    L.shadows = Lighting.GlobalShadows
    if Toggles.PotShadow.Value then Lighting.GlobalShadows = false end

    if Toggles.PotWater.Value and Terrain then
        L.water = snapshot(Terrain, { "WaterWaveSize", "WaterWaveSpeed", "WaterReflectance" })
        Terrain.WaterWaveSize, Terrain.WaterWaveSpeed, Terrain.WaterReflectance = 0, 0, 0
        if sethiddenproperty and gethiddenproperty then
            pcall(function()
                L.deco = gethiddenproperty(Terrain, "Decoration")
                sethiddenproperty(Terrain, "Decoration", false)
            end)
        end
    end

    if Toggles.PotPost.Value then
        L.post = {}
        for _, o in ipairs(Lighting:GetChildren()) do
            if o:IsA("PostEffect") then
                L.post[o] = o.Enabled
                o.Enabled = false
            elseif o:IsA("Atmosphere") or o:IsA("Sky") then
                Potato.removed[o] = o.Parent
                o.Parent = nil
            end
        end
        for _, o in ipairs(Camera:GetChildren()) do
            if o:IsA("PostEffect") then L.post[o] = o.Enabled; o.Enabled = false end
        end
        local cl = Terrain and Terrain:FindFirstChildOfClass("Clouds")
        if cl then Potato.removed[cl] = cl.Parent; cl.Parent = nil end
    end

    task.spawn(function()
        local n = 0
        for _, o in ipairs(Workspace:GetDescendants()) do
            if gen ~= Potato.gen or not Potato.on then return end
            pcall(potatoApply, o)
            n += 1
            if n % 300 == 0 then task.wait() end
        end
    end)

    Potato.conn = Workspace.DescendantAdded:Connect(function(o)
        if Potato.on then task.defer(function() pcall(potatoApply, o) end) end
    end)
    table.insert(Hub.Conns, Potato.conn)
end

local function potatoDisable()
    Potato.on = false
    Potato.gen += 1
    if Potato.conn then pcall(function() Potato.conn:Disconnect() end) Potato.conn = nil end

    for o, rec in pairs(Potato.orig) do restoreProps(o, rec) end
    Potato.orig = setmetatable({}, { __mode = "k" })
    for o, parent in pairs(Potato.removed) do pcall(function() o.Parent = parent end) end
    Potato.removed = {}

    local L = Potato.lite
    if L.quality then pcall(function() settings().Rendering.QualityLevel = L.quality end) end
    if L.tech and sethiddenproperty then pcall(function() sethiddenproperty(Lighting, "Technology", L.tech) end) end
    if L.shadows ~= nil then Lighting.GlobalShadows = L.shadows end
    if L.water and Terrain then restoreProps(Terrain, L.water) end
    if L.deco ~= nil and sethiddenproperty and Terrain then pcall(function() sethiddenproperty(Terrain, "Decoration", L.deco) end) end
    if L.post then for o, e in pairs(L.post) do pcall(function() o.Enabled = e end) end end
    Potato.lite = {}
end

-- =============================================================
-- CUSTOMIZE TAB (sky / atmosphere / clouds / lighting / post fx)
-- =============================================================
local SKY_FACES = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }
local SKY_PRESETS = {
    ["Purple Night"]  = { 5346760450, 5346760689, 5346760919, 5346761102, 5346761335, 5346761509 },
    ["Sunset"]        = { 35268852, 35268837, 35268884, 35268868, 35268872, 35268877 },
    ["Earth"]         = { 166509999, 166510057, 166510116, 166510092, 166510131, 166510114 },
    ["Purple Nebula"] = { 129876530632297, 108406529909981, 104400530594543, 73372229972523, 87408857415924, 137817405681365 },
    ["Saturn"]        = { 1898724755, 1898727189, 1898722814, 1898729298, 1898741025, 1898736761 },
    ["Night Sky"]     = { 159345665, 159345711, 159345789, 159345836, 159345884, 159345925 },
    ["Clouds"]        = { 169776713, 169776790, 169776854, 169776934, 169777029, 169777119 },
    ["Desert"]        = { 159452169, 159452199, 159452235, 159452276, 159452315, 159452346 },
}
local skyNames = { "Void (black)" }
for k in pairs(SKY_PRESETS) do table.insert(skyNames, k) end
table.sort(skyNames)

local SKY_KEYS = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "StarCount", "SunAngularSize", "MoonAngularSize", "CelestialBodiesShown" }
local ATMO_KEYS = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" }
local CLOUD_KEYS = { "Cover", "Density", "Color", "Enabled" }
local LIGHT_KEYS = { "Brightness", "ExposureCompensation", "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "ShadowSoftness",
    "GeographicLatitude", "Ambient", "OutdoorAmbient", "ColorShift_Top", "ColorShift_Bottom", "FogColor", "FogStart", "FogEnd", "ClockTime" }

local ATMO_MAP = { AtmoDensity = "Density", AtmoOffset = "Offset", AtmoColor = "Color", AtmoDecay = "Decay", AtmoGlare = "Glare", AtmoHaze = "Haze" }
local CLOUD_MAP = { CloudsCover = "Cover", CloudsDensity = "Density", CloudsColor = "Color" }
local LIGHT_MAP = {
    LBrightness = "Brightness", LExposure = "ExposureCompensation", LDiffuse = "EnvironmentDiffuseScale", LSpecular = "EnvironmentSpecularScale",
    LShadowSoft = "ShadowSoftness", LLatitude = "GeographicLatitude", LAmbient = "Ambient", LOutdoor = "OutdoorAmbient",
    LShiftTop = "ColorShift_Top", LShiftBottom = "ColorShift_Bottom", LFogColor = "FogColor", LFogStart = "FogStart", LFogEnd = "FogEnd", LClock = "ClockTime",
}
local FX_DEFS = {
    { cls = "BloomEffect", tog = "BloomOn", map = { Intensity = "BloomInt", Size = "BloomSize", Threshold = "BloomThr" } },
    { cls = "SunRaysEffect", tog = "RaysOn", map = { Intensity = "RaysInt", Spread = "RaysSpread" } },
    { cls = "DepthOfFieldEffect", tog = "DofOn", map = { FocusDistance = "DofFocus", InFocusRadius = "DofRadius", FarIntensity = "DofFar" } },
    { cls = "BlurEffect", tog = "BlurOn", map = { Size = "BlurSize" } },
}

local Cust = { fx = {} }

local function getSky()
    local s = Lighting:FindFirstChildOfClass("Sky")
    if not s then
        s = Instance.new("Sky")
        s.Name = randName()
        s.Parent = Lighting
        Cust.skyMade = true
    end
    Cust.sky = s
    return s
end

local function getAtmo()
    local a = Lighting:FindFirstChildOfClass("Atmosphere")
    if not a then
        a = Instance.new("Atmosphere")
        a.Name = randName()
        a.Parent = Lighting
        Cust.atmoMade = true
    end
    Cust.atmo = a
    return a
end

local function getClouds()
    if not Terrain then return nil end
    local c = Terrain:FindFirstChildOfClass("Clouds")
    if not c then
        c = Instance.new("Clouds")
        c.Name = randName()
        c.Parent = Terrain
        Cust.cloudsMade = true
    end
    Cust.clouds = c
    return c
end

local function restoreSky()
    if Cust.sky then
        if Cust.skyMade then pcall(function() Cust.sky:Destroy() end)
        elseif Cust.skyOrig then restoreProps(Cust.sky, Cust.skyOrig) end
    end
    Cust.sky, Cust.skyOrig, Cust.skyMade = nil, nil, nil
end

local function restoreAtmo()
    if Cust.atmo then
        if Cust.atmoMade then pcall(function() Cust.atmo:Destroy() end)
        elseif Cust.atmoOrig then restoreProps(Cust.atmo, Cust.atmoOrig) end
    end
    Cust.atmo, Cust.atmoOrig, Cust.atmoMade = nil, nil, nil
end

local function restoreClouds()
    if Cust.clouds then
        if Cust.cloudsMade then pcall(function() Cust.clouds:Destroy() end)
        elseif Cust.cloudsOrig then restoreProps(Cust.clouds, Cust.cloudsOrig) end
    end
    Cust.clouds, Cust.cloudsOrig, Cust.cloudsMade = nil, nil, nil
end

-- ---- UI
local SkyG = Tabs.Customize:AddLeftGroupbox("Sky", "cloud-moon")
SkyG:AddToggle("SkyOn", { Text = "Custom sky", Default = false })
SkyG:AddDropdown("SkyPreset", { Values = skyNames, Default = "Purple Night", Text = "Skybox" })
SkyG:AddInput("SkyCustomId", { Default = "", Text = "Custom image ID", Placeholder = "rbxassetid number (all 6 faces)", Finished = true })
SkyG:AddSlider("SkyStars", { Text = "Stars", Default = 3000, Min = 0, Max = 5000, Rounding = 0 })
SkyG:AddToggle("SkyBodies", { Text = "Sun & moon", Default = true })
SkyG:AddSlider("SkySun", { Text = "Sun size", Default = 21, Min = 0, Max = 60, Rounding = 0 })
SkyG:AddSlider("SkyMoon", { Text = "Moon size", Default = 11, Min = 0, Max = 60, Rounding = 0 })

local AtmoG = Tabs.Customize:AddLeftGroupbox("Atmosphere", "wind")
AtmoG:AddToggle("AtmoOn", { Text = "Custom atmosphere", Default = false })
AtmoG:AddSlider("AtmoDensity", { Text = "Density", Default = 0.3, Min = 0, Max = 1, Rounding = 2 })
AtmoG:AddSlider("AtmoOffset", { Text = "Offset", Default = 0, Min = 0, Max = 1, Rounding = 2 })
AtmoG:AddLabel("Color"):AddColorPicker("AtmoColor", { Default = Color3.fromRGB(199, 170, 107) })
AtmoG:AddLabel("Decay color"):AddColorPicker("AtmoDecay", { Default = Color3.fromRGB(92, 60, 13) })
AtmoG:AddSlider("AtmoGlare", { Text = "Glare", Default = 0, Min = 0, Max = 10, Rounding = 1 })
AtmoG:AddSlider("AtmoHaze", { Text = "Haze", Default = 0, Min = 0, Max = 10, Rounding = 1 })

local CloudG = Tabs.Customize:AddLeftGroupbox("Clouds", "cloud")
CloudG:AddToggle("CloudsOn", { Text = "Custom clouds", Default = false })
CloudG:AddSlider("CloudsCover", { Text = "Cover", Default = 0.5, Min = 0, Max = 1, Rounding = 2 })
CloudG:AddSlider("CloudsDensity", { Text = "Density", Default = 0.7, Min = 0, Max = 1, Rounding = 2 })
CloudG:AddLabel("Color"):AddColorPicker("CloudsColor", { Default = Color3.new(1, 1, 1) })

local LightG = Tabs.Customize:AddRightGroupbox("Lighting", "lightbulb")
LightG:AddToggle("LightOn", { Text = "Custom lighting", Default = false, Tooltip = "Values are read from the game when you enable it" })
LightG:AddSlider("LBrightness", { Text = "Brightness", Default = 2, Min = 0, Max = 6, Rounding = 2 })
LightG:AddSlider("LExposure", { Text = "Exposure", Default = 0, Min = -3, Max = 3, Rounding = 2 })
LightG:AddSlider("LDiffuse", { Text = "Env. diffuse", Default = 1, Min = 0, Max = 1, Rounding = 2 })
LightG:AddSlider("LSpecular", { Text = "Env. specular", Default = 1, Min = 0, Max = 1, Rounding = 2 })
LightG:AddSlider("LShadowSoft", { Text = "Shadow softness", Default = 0.2, Min = 0, Max = 1, Rounding = 2 })
LightG:AddSlider("LLatitude", { Text = "Sun latitude", Default = 41.7, Min = 0, Max = 90, Rounding = 1 })
LightG:AddLabel("Ambient"):AddColorPicker("LAmbient", { Default = Color3.fromRGB(70, 70, 70) })
LightG:AddLabel("Outdoor ambient"):AddColorPicker("LOutdoor", { Default = Color3.fromRGB(70, 70, 70) })
LightG:AddLabel("Shift top"):AddColorPicker("LShiftTop", { Default = Color3.new(0, 0, 0) })
LightG:AddLabel("Shift bottom"):AddColorPicker("LShiftBottom", { Default = Color3.new(0, 0, 0) })
LightG:AddLabel("Fog color"):AddColorPicker("LFogColor", { Default = Color3.fromRGB(190, 190, 200) })
LightG:AddSlider("LFogStart", { Text = "Fog start", Default = 0, Min = 0, Max = 5000, Rounding = 0 })
LightG:AddSlider("LFogEnd", { Text = "Fog end", Default = 5000, Min = 50, Max = 20000, Rounding = 0 })
LightG:AddSlider("LClock", { Text = "Time of day", Default = 14, Min = 0, Max = 24, Rounding = 2 })
LightG:AddToggle("CycleOn", { Text = "Day / night cycle", Default = false })
LightG:AddSlider("CycleSpeed", { Text = "Cycle speed", Default = 0.2, Min = 0.01, Max = 3, Rounding = 2, Suffix = " h/s" })

local FxG = Tabs.Customize:AddRightGroupbox("Post effects", "sparkles")
FxG:AddToggle("BloomOn", { Text = "Bloom", Default = false })
FxG:AddSlider("BloomInt", { Text = "Intensity", Default = 0.6, Min = 0, Max = 3, Rounding = 2 })
FxG:AddSlider("BloomSize", { Text = "Size", Default = 24, Min = 0, Max = 128, Rounding = 0 })
FxG:AddSlider("BloomThr", { Text = "Threshold", Default = 0.9, Min = 0, Max = 3, Rounding = 2 })
FxG:AddToggle("RaysOn", { Text = "Sun rays", Default = false })
FxG:AddSlider("RaysInt", { Text = "Intensity", Default = 0.15, Min = 0, Max = 1, Rounding = 2 })
FxG:AddSlider("RaysSpread", { Text = "Spread", Default = 0.5, Min = 0, Max = 1, Rounding = 2 })
FxG:AddToggle("DofOn", { Text = "Depth of field", Default = false })
FxG:AddSlider("DofFocus", { Text = "Focus distance", Default = 60, Min = 0, Max = 500, Rounding = 0 })
FxG:AddSlider("DofRadius", { Text = "In-focus radius", Default = 30, Min = 0, Max = 500, Rounding = 0 })
FxG:AddSlider("DofFar", { Text = "Far blur", Default = 0.3, Min = 0, Max = 1, Rounding = 2 })
FxG:AddToggle("BlurOn", { Text = "Blur", Default = false })
FxG:AddSlider("BlurSize", { Text = "Size", Default = 6, Min = 0, Max = 40, Rounding = 0 })

-- ---- sync-on-enable + restore-on-disable
Toggles.SkyOn:OnChanged(function()
    if Toggles.SkyOn.Value then
        local s = getSky()
        Cust.skyOrig = snapshot(s, SKY_KEYS)
        syncOpt("SkyStars", s.StarCount)
        syncOpt("SkySun", s.SunAngularSize)
        syncOpt("SkyMoon", s.MoonAngularSize)
        syncOpt("SkyBodies", s.CelestialBodiesShown)
    else
        restoreSky()
    end
end)

Toggles.AtmoOn:OnChanged(function()
    if Toggles.AtmoOn.Value then
        local a = getAtmo()
        Cust.atmoOrig = snapshot(a, ATMO_KEYS)
        for opt, key in pairs(ATMO_MAP) do syncOpt(opt, Cust.atmoOrig[key]) end
    else
        restoreAtmo()
    end
end)

Toggles.CloudsOn:OnChanged(function()
    if Toggles.CloudsOn.Value then
        local c = getClouds()
        if not c then return end
        Cust.cloudsOrig = snapshot(c, CLOUD_KEYS)
        for opt, key in pairs(CLOUD_MAP) do syncOpt(opt, Cust.cloudsOrig[key]) end
    else
        restoreClouds()
    end
end)

Toggles.LightOn:OnChanged(function()
    if Toggles.LightOn.Value then
        Cust.lightOrig = snapshot(Lighting, LIGHT_KEYS)
        for opt, key in pairs(LIGHT_MAP) do syncOpt(opt, Cust.lightOrig[key]) end
    elseif Cust.lightOrig then
        restoreProps(Lighting, Cust.lightOrig)
        Cust.lightOrig = nil
    end
end)

-- ---- per-frame apply
local function customStep(dt)
    if Potato.on then return end

    if Toggles.SkyOn.Value then
        local s = (Cust.sky and Cust.sky.Parent) and Cust.sky or getSky()
        local ids
        if SKY_PRESETS[Options.SkyPreset.Value] then
            ids = {}
            for i, n in ipairs(SKY_PRESETS[Options.SkyPreset.Value]) do ids[i] = "rbxassetid://" .. n end
        else
            ids = { "", "", "", "", "", "" }
        end
        local custom = tostring(Options.SkyCustomId.Value or ""):match("%d+")
        if custom then
            for i = 1, 6 do ids[i] = "rbxassetid://" .. custom end
        end
        for i, f in ipairs(SKY_FACES) do setIf(s, f, ids[i]) end
        setIf(s, "StarCount", Options.SkyStars.Value)
        setIf(s, "SunAngularSize", Options.SkySun.Value)
        setIf(s, "MoonAngularSize", Options.SkyMoon.Value)
        setIf(s, "CelestialBodiesShown", Toggles.SkyBodies.Value)
    end

    if Toggles.AtmoOn.Value then
        local a = (Cust.atmo and Cust.atmo.Parent) and Cust.atmo or getAtmo()
        for opt, key in pairs(ATMO_MAP) do setIf(a, key, Options[opt].Value) end
    end

    if Toggles.CloudsOn.Value then
        local c = (Cust.clouds and Cust.clouds.Parent) and Cust.clouds or getClouds()
        if c then
            c.Enabled = true
            for opt, key in pairs(CLOUD_MAP) do setIf(c, key, Options[opt].Value) end
        end
    end

    if Toggles.LightOn.Value then
        for opt, key in pairs(LIGHT_MAP) do
            if not (key == "ClockTime" and Toggles.CycleOn.Value) then
                setIf(Lighting, key, Options[opt].Value)
            end
        end
        if Toggles.CycleOn.Value then
            Lighting.ClockTime = (Lighting.ClockTime + dt * Options.CycleSpeed.Value) % 24
        end
    end

    for _, d in ipairs(FX_DEFS) do
        if Toggles[d.tog].Value then
            local o = Cust.fx[d.cls]
            if not (o and o.Parent) then
                o = Instance.new(d.cls)
                o.Name = randName()
                o.Parent = Lighting
                Cust.fx[d.cls] = o
            end
            o.Enabled = true
            for prop, opt in pairs(d.map) do setIf(o, prop, Options[opt].Value) end
        elseif Cust.fx[d.cls] then
            Cust.fx[d.cls].Enabled = false
        end
    end
end

-- ---- themes
local THEMES = {
    ["Velvet dusk"] = {
        on = { "SkyOn", "AtmoOn", "LightOn", "BloomOn" },
        SkyPreset = "Purple Night", SkyStars = 3500, SkyBodies = true,
        AtmoDensity = 0.4, AtmoColor = Color3.fromRGB(240, 140, 190), AtmoDecay = Color3.fromRGB(120, 40, 90), AtmoGlare = 0.5, AtmoHaze = 1.8,
        LAmbient = Color3.fromRGB(80, 35, 60), LOutdoor = Color3.fromRGB(100, 45, 80), LBrightness = 1.8, LExposure = 0.1, LClock = 18.3,
        LFogColor = Color3.fromRGB(90, 35, 70), LFogStart = 0, LFogEnd = 2500,
        LShiftTop = Color3.fromRGB(150, 60, 110), LShiftBottom = Color3.fromRGB(40, 10, 30),
        BloomInt = 0.7, BloomSize = 30, BloomThr = 0.9,
    },
    ["Vaporwave"] = {
        on = { "SkyOn", "AtmoOn", "LightOn", "BloomOn", "RaysOn" },
        SkyPreset = "Purple Nebula", SkyStars = 4500, SkyBodies = false,
        AtmoDensity = 0.3, AtmoColor = Color3.fromRGB(255, 120, 220), AtmoDecay = Color3.fromRGB(60, 20, 140), AtmoGlare = 1, AtmoHaze = 2.5,
        LAmbient = Color3.fromRGB(60, 30, 100), LOutdoor = Color3.fromRGB(80, 40, 130), LBrightness = 1.4, LExposure = 0.3, LClock = 22,
        LFogColor = Color3.fromRGB(70, 30, 120), LFogStart = 50, LFogEnd = 1800,
        LShiftTop = Color3.fromRGB(255, 80, 200), LShiftBottom = Color3.fromRGB(40, 220, 255),
        BloomInt = 1.2, BloomSize = 40, BloomThr = 0.8, RaysInt = 0.25, RaysSpread = 0.7,
    },
    ["Void night"] = {
        on = { "SkyOn", "AtmoOn", "LightOn" },
        SkyPreset = "Night Sky", SkyStars = 5000, SkyBodies = true,
        AtmoDensity = 0.55, AtmoColor = Color3.fromRGB(30, 30, 50), AtmoDecay = Color3.fromRGB(10, 10, 20), AtmoGlare = 0, AtmoHaze = 3,
        LAmbient = Color3.fromRGB(20, 20, 35), LOutdoor = Color3.fromRGB(25, 25, 45), LBrightness = 0.8, LExposure = -0.3, LClock = 0,
        LFogColor = Color3.fromRGB(10, 10, 20), LFogStart = 0, LFogEnd = 900,
        LShiftTop = Color3.fromRGB(20, 20, 60), LShiftBottom = Color3.new(0, 0, 0),
    },
    ["Golden hour"] = {
        on = { "SkyOn", "AtmoOn", "LightOn", "RaysOn" },
        SkyPreset = "Sunset", SkyStars = 0, SkyBodies = true,
        AtmoDensity = 0.35, AtmoColor = Color3.fromRGB(255, 190, 120), AtmoDecay = Color3.fromRGB(190, 90, 40), AtmoGlare = 1.5, AtmoHaze = 1.2,
        LAmbient = Color3.fromRGB(120, 90, 70), LOutdoor = Color3.fromRGB(160, 120, 90), LBrightness = 3, LExposure = 0.2, LClock = 17.2,
        LFogColor = Color3.fromRGB(230, 170, 120), LFogStart = 100, LFogEnd = 4000,
        LShiftTop = Color3.fromRGB(255, 200, 140), LShiftBottom = Color3.fromRGB(120, 60, 30),
        RaysInt = 0.3, RaysSpread = 0.8,
    },
    ["Arctic"] = {
        on = { "SkyOn", "AtmoOn", "CloudsOn", "LightOn" },
        SkyPreset = "Clouds", SkyStars = 0, SkyBodies = true,
        AtmoDensity = 0.4, AtmoColor = Color3.fromRGB(200, 225, 255), AtmoDecay = Color3.fromRGB(150, 180, 220), AtmoGlare = 0.3, AtmoHaze = 1,
        CloudsCover = 0.7, CloudsDensity = 0.8, CloudsColor = Color3.fromRGB(235, 245, 255),
        LAmbient = Color3.fromRGB(150, 165, 190), LOutdoor = Color3.fromRGB(170, 190, 215), LBrightness = 2.4, LExposure = 0.2, LClock = 12,
        LFogColor = Color3.fromRGB(205, 225, 245), LFogStart = 80, LFogEnd = 3000,
        LShiftTop = Color3.fromRGB(190, 220, 255), LShiftBottom = Color3.fromRGB(220, 235, 255),
    },
}
local themeNames = {}
for k in pairs(THEMES) do table.insert(themeNames, k) end
table.sort(themeNames)

local ThemeG = Tabs.Customize:AddRightGroupbox("Presets", "wand-sparkles")
ThemeG:AddDropdown("ThemeSel", { Values = themeNames, Default = "Velvet dusk", Text = "Theme" })
ThemeG:AddButton({ Text = "Apply theme", Func = function()
    local th = THEMES[Options.ThemeSel.Value]
    if not th then return end
    for _, t in ipairs(th.on) do Toggles[t]:SetValue(true) end
    for k, v in pairs(th) do
        if k ~= "on" then syncOpt(k, v) end
    end
    notify("Customize", "Applied " .. Options.ThemeSel.Value, 3)
end })
ThemeG:AddButton({ Text = "Reset all customization", Func = function()
    for _, t in ipairs({ "SkyOn", "AtmoOn", "CloudsOn", "LightOn", "CycleOn", "BloomOn", "RaysOn", "DofOn", "BlurOn" }) do
        Toggles[t]:SetValue(false)
    end
    notify("Customize", "Everything back to game defaults.", 3)
end })

-- =============================================================
-- UTILITY TAB
-- =============================================================
local PotG = Tabs.Utility:AddLeftGroupbox("Potato mode", "gauge")
PotG:AddLabel("Turns the game into ugly flat mush for maximum FPS. Fully reversible.", true)
PotG:AddToggle("PotatoOn", { Text = "Potato mode", Default = false })
PotG:AddToggle("PotMat", { Text = "Flatten materials", Default = true })
PotG:AddToggle("PotColor", { Text = "Flat color on everything", Default = true }):AddColorPicker("PotColorVal", { Default = Color3.fromRGB(140, 140, 140) })
PotG:AddToggle("PotRandom", { Text = "Random garish colors", Default = false })
PotG:AddToggle("PotTex", { Text = "Kill textures / decals", Default = true })
PotG:AddToggle("PotFX", { Text = "Kill particles / beams / lights", Default = true })
PotG:AddToggle("PotShadow", { Text = "No shadows", Default = true })
PotG:AddToggle("PotPost", { Text = "Kill sky / atmosphere / post fx", Default = true })
PotG:AddToggle("PotWater", { Text = "Flat water, no terrain decoration", Default = true })
PotG:AddToggle("PotQuality", { Text = "Lowest quality + compat. lighting", Default = true })
PotG:AddToggle("PotChars", { Text = "Include characters", Default = false })
PotG:AddButton({ Text = "Re-apply with current options", Func = function()
    if Toggles.PotatoOn.Value then
        potatoDisable()
        potatoEnable()
    end
end })

Toggles.PotatoOn:OnChanged(function()
    if Toggles.PotatoOn.Value then
        potatoEnable()
        notify("Potato", "Potato mode on. Big scenes finish converting over a few seconds.", 4)
    else
        potatoDisable()
        notify("Potato", "Graphics restored.", 3)
    end
end)

local TpG = Tabs.Utility:AddRightGroupbox("Teleport & camera", "map-pin")
TpG:AddToggle("ClickTP", { Text = "Click teleport", Default = false })
TpG:AddLabel("Click-TP key (hold)"):AddKeyPicker("ClickTPKey", { Default = "LeftControl", Mode = "Hold", Text = "Click TP" })
TpG:AddDropdown("UTPTarget", { SpecialType = "Player", ExcludeLocalPlayer = true, Text = "Player" })
TpG:AddButton({ Text = "Teleport to player", Func = function()
    local v = Options.UTPTarget.Value
    local t = typeof(v) == "Instance" and v or (v and Players:FindFirstChild(tostring(v)))
    local _, _, hrp = localParts()
    local tr = t and getRoot(getChar(t))
    if hrp and tr then hrp.CFrame = tr.CFrame * CFrame.new(0, 0, 3) else notify("Teleport", "Target not available.", 3) end
end })
TpG:AddButton({ Text = "Teleport behind player", Func = function()
    local v = Options.UTPTarget.Value
    local t = typeof(v) == "Instance" and v or (v and Players:FindFirstChild(tostring(v)))
    local _, _, hrp = localParts()
    local tr = t and getRoot(getChar(t))
    if hrp and tr then hrp.CFrame = tr.CFrame * CFrame.new(0, 0, 5) else notify("Teleport", "Target not available.", 3) end
end })
TpG:AddDivider()
TpG:AddToggle("SpecOn", { Text = "Spectate player", Default = false })
TpG:AddDropdown("SpecTarget", { SpecialType = "Player", ExcludeLocalPlayer = true, Text = "Spectate target" })
TpG:AddDivider()
TpG:AddToggle("FreecamOn", { Text = "Freecam", Default = false, Tooltip = "Anchors your character while active" }):AddKeyPicker("FreecamKey", { Default = "None", Mode = "Toggle", Text = "Freecam", SyncToggleState = true })
TpG:AddSlider("FreecamSpeed", { Text = "Freecam speed", Default = 60, Min = 10, Max = 300, Rounding = 0 })
TpG:AddDivider()
TpG:AddLabel("Zoom key (hold)"):AddKeyPicker("ZoomKey", { Default = "C", Mode = "Hold", Text = "Zoom" })
TpG:AddSlider("ZoomFOV", { Text = "Zoom FOV", Default = 25, Min = 5, Max = 60, Rounding = 0 })
TpG:AddToggle("ZoomUnlock", { Text = "Unlock camera zoom distance", Default = false })

local QolG = Tabs.Utility:AddLeftGroupbox("Quality of life", "sliders-horizontal")
QolG:AddToggle("AutoRejoin", { Text = "Auto rejoin on disconnect", Default = false })
QolG:AddToggle("MuteOn", { Text = "Mute game audio", Default = false })
QolG:AddToggle("NoRender", { Text = "Disable 3D rendering", Default = false, Tooltip = "Black screen, minimal GPU use (AFK)" })
QolG:AddToggle("HideHUD", { Text = "Hide game HUD", Default = false })
QolG:AddToggle("FPSCapOn", { Text = "FPS cap", Default = false })
QolG:AddSlider("FPSCap", { Text = "Cap", Default = 144, Min = 15, Max = 360, Rounding = 0 })
QolG:AddLabel("Panic key (unload)"):AddKeyPicker("PanicKey", { Default = "End", Mode = "Toggle", NoUI = true, Text = "Panic" })
QolG:AddButton({ Text = "Copy place ID", Func = function() if setclipboard then setclipboard(tostring(game.PlaceId)) notify("Copied", "Place ID", 2) end end })
QolG:AddButton({ Text = "Copy job ID", Func = function() if setclipboard then setclipboard(tostring(game.JobId)) notify("Copied", "Job ID", 2) end end })

local Util = { hud = {}, baseFov = 70, zoomed = false }

Toggles.MuteOn:OnChanged(function()
    pcall(function()
        local gs = UserSettings():GetService("UserGameSettings")
        if Toggles.MuteOn.Value then
            Util.vol = gs.MasterVolume
            gs.MasterVolume = 0
        elseif Util.vol then
            gs.MasterVolume = Util.vol
            Util.vol = nil
        end
    end)
end)

Toggles.NoRender:OnChanged(function()
    pcall(function() RunService:Set3dRenderingEnabled(not Toggles.NoRender.Value) end)
end)

local function applyFPSCap()
    if not setfpscap then return end
    pcall(function() setfpscap(Toggles.FPSCapOn.Value and Options.FPSCap.Value or 0) end)
end
Toggles.FPSCapOn:OnChanged(applyFPSCap)
Options.FPSCap:OnChanged(applyFPSCap)

Toggles.HideHUD:OnChanged(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return end
    if Toggles.HideHUD.Value then
        for _, g in ipairs(pg:GetChildren()) do
            if g:IsA("ScreenGui") then Util.hud[g] = g.Enabled; g.Enabled = false end
        end
    else
        for g, e in pairs(Util.hud) do pcall(function() g.Enabled = e end) end
        Util.hud = {}
    end
end)

Toggles.ZoomUnlock:OnChanged(function()
    if Toggles.ZoomUnlock.Value then
        Util.zmax, Util.zmin = LocalPlayer.CameraMaxZoomDistance, LocalPlayer.CameraMinZoomDistance
        LocalPlayer.CameraMaxZoomDistance, LocalPlayer.CameraMinZoomDistance = 500, 0.5
    elseif Util.zmax then
        LocalPlayer.CameraMaxZoomDistance, LocalPlayer.CameraMinZoomDistance = Util.zmax, Util.zmin
        Util.zmax, Util.zmin = nil, nil
    end
end)

task.spawn(function()
    local gui = CoreGui:WaitForChild("RobloxPromptGui", 10)
    local ov = gui and gui:WaitForChild("promptOverlay", 10)
    if ov then
        connect(ov.ChildAdded, function(c)
            if Toggles.AutoRejoin.Value and c.Name == "ErrorPrompt" then
                task.wait(2)
                pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
            end
        end)
    end
end)

connect(UserInputService.InputBegan, function(i, gp)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        if Toggles.ClickTP.Value and Options.ClickTPKey:GetState() then
            local _, _, hrp = localParts()
            if not hrp then return end
            local loc = UserInputService:GetMouseLocation()
            local ray = Camera:ViewportPointToRay(loc.X, loc.Y)
            local rp = RaycastParams.new()
            rp.FilterType = Enum.RaycastFilterType.Exclude
            rp.FilterDescendantsInstances = { LocalPlayer.Character or Workspace, Camera }
            local res = Workspace:Raycast(ray.Origin, ray.Direction * 3000, rp)
            if res then hrp.CFrame = CFrame.new(res.Position + Vector3.new(0, 3, 0)) * hrp.CFrame.Rotation end
        end
    elseif not gp and i.KeyCode ~= Enum.KeyCode.Unknown and Options.PanicKey and i.KeyCode.Name == Options.PanicKey.Value then
        Library:Unload()
    end
end)

-- freecam (RenderStepped)
local FC = { on = false, yaw = 0, pitch = 0 }
local function freecamStep(dt)
    if Toggles.FreecamOn.Value then
        if not FC.on then
            FC.on = true
            FC.type = Camera.CameraType
            local x, y = Camera.CFrame:ToOrientation()
            FC.pitch, FC.yaw, FC.pos = x, y, Camera.CFrame.Position
            Camera.CameraType = Enum.CameraType.Scriptable
            UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
            local _, _, hrp = localParts()
            if hrp then FC.anch = hrp.Anchored; hrp.Anchored = true end
        end
        local d = UserInputService:GetMouseDelta()
        FC.yaw = FC.yaw - d.X * 0.003
        FC.pitch = math.clamp(FC.pitch - d.Y * 0.003, -1.5, 1.5)
        local rot = CFrame.fromOrientation(FC.pitch, FC.yaw, 0)
        if UserInputService:GetFocusedTextBox() == nil then
            local mv = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then mv += Vector3.new(0, 0, -1) end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then mv += Vector3.new(0, 0, 1) end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then mv += Vector3.new(-1, 0, 0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then mv += Vector3.new(1, 0, 0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.E) or UserInputService:IsKeyDown(Enum.KeyCode.Space) then mv += Vector3.new(0, 1, 0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.Q) or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then mv += Vector3.new(0, -1, 0) end
            local spd = Options.FreecamSpeed.Value * (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and 3 or 1)
            if mv.Magnitude > 0 then FC.pos = FC.pos + (rot * mv.Unit) * spd * dt end
        end
        Camera.CFrame = CFrame.new(FC.pos) * rot
    elseif FC.on then
        FC.on = false
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        Camera.CameraType = FC.type or Enum.CameraType.Custom
        local _, _, hrp = localParts()
        if hrp then hrp.Anchored = FC.anch or false end
    end
end

local function utilStep(dt)
    -- spectate
    if Toggles.SpecOn.Value then
        local v = Options.SpecTarget.Value
        local t = typeof(v) == "Instance" and v or (v and Players:FindFirstChild(tostring(v)))
        local hum = t and getHum(getChar(t))
        if hum and Camera.CameraSubject ~= hum then Camera.CameraSubject = hum end
        Util.spectating = true
    elseif Util.spectating then
        Util.spectating = false
        local hum = getHum(LocalPlayer.Character)
        if hum then Camera.CameraSubject = hum end
    end

    -- zoom
    if not FC.on then
        if Options.ZoomKey:GetState() then
            Util.zoomed = true
            Camera.FieldOfView = Camera.FieldOfView + (Options.ZoomFOV.Value - Camera.FieldOfView) * math.min(1, dt * 14)
        else
            if not Util.zoomed and not Toggles.FOVOn.Value then Util.baseFov = Camera.FieldOfView end
            if Util.zoomed then
                local base = Toggles.FOVOn.Value and Options.FOVVal.Value or Util.baseFov
                Camera.FieldOfView = Camera.FieldOfView + (base - Camera.FieldOfView) * math.min(1, dt * 14)
                if math.abs(Camera.FieldOfView - base) < 0.3 then Camera.FieldOfView = base; Util.zoomed = false end
            end
        end
    end
end

-- =============================================================
-- FEEDBACK (hit sound / kill sound / hitmarker)
-- =============================================================
local HIT_SOUNDS = { Default = 7147454322, MW19 = 7172056822, Headshot = 208341701, Ding = 17727836121, CSGO = 158479754, Valorant = 7405131193, Apex = 5700183626, Overwatch = 4380547990 }
local KILL_SOUNDS = { UWU = 8323804973, TF2 = 2866718318, ["Monster kill"] = 130772284, WOW = 6656085068, Zombies = 12856925315 }
local hitNames, killNames = {}, {}
for k in pairs(HIT_SOUNDS) do table.insert(hitNames, k) end
for k in pairs(KILL_SOUNDS) do table.insert(killNames, k) end
table.sort(hitNames); table.sort(killNames)

local FbG = Tabs.Visuals:AddLeftGroupbox("Feedback", "volume-2")
FbG:AddToggle("HitSndOn", { Text = "Hit sound", Default = false })
FbG:AddDropdown("HitSndPreset", { Values = hitNames, Default = "Default", Text = "Hit sound" })
FbG:AddSlider("HitSndVol", { Text = "Hit volume", Default = 0.8, Min = 0, Max = 2, Rounding = 2 })
FbG:AddToggle("KillSndOn", { Text = "Kill sound", Default = false })
FbG:AddDropdown("KillSndPreset", { Values = killNames, Default = "UWU", Text = "Kill sound" })
FbG:AddSlider("KillSndVol", { Text = "Kill volume", Default = 1, Min = 0, Max = 2, Rounding = 2 })
FbG:AddToggle("HitMarker", { Text = "Hitmarker", Default = false }):AddColorPicker("HitMarkerCol", { Default = Color3.new(1, 1, 1) })

local FB = { hp = {}, alive = {}, hm = 0, shot = 0 }
local HMLines = {}
for i = 1, 4 do HMLines[i] = D("Line", { Thickness = 2 }) end

connect(UserInputService.InputBegan, function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then FB.shot = tick() end
end)

local function playSfx(id, vol)
    pcall(function()
        local s = Instance.new("Sound")
        s.SoundId = "rbxassetid://" .. id
        s.Volume = vol
        s.Parent = Camera
        s:Play()
        game:GetService("Debris"):AddItem(s, 3)
    end)
end

local function feedbackStep()
    local recentShot = Mouse1Down or tick() - FB.shot < 0.4
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local hum = getHum(getChar(p))
            if hum then
                local prev, cur = FB.hp[p], hum.Health
                if prev and cur < prev and recentShot and isEnemy(p) then
                    FB.hm = tick()
                    if Toggles.HitSndOn.Value then playSfx(HIT_SOUNDS[Options.HitSndPreset.Value] or 7147454322, Options.HitSndVol.Value) end
                    if FB.alive[p] and cur <= 0 and Toggles.KillSndOn.Value then
                        playSfx(KILL_SOUNDS[Options.KillSndPreset.Value] or 8323804973, Options.KillSndVol.Value)
                    end
                end
                FB.hp[p] = cur
                FB.alive[p] = cur > 0
            end
        end
    end

    local age = tick() - FB.hm
    local show = Toggles.HitMarker.Value and age < 0.25
    local c = screenCenter()
    local dirs = { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) }
    for i, l in ipairs(HMLines) do
        if l then
            l.Visible = show
            if show then
                l.From = c + dirs[i] * 6
                l.To = c + dirs[i] * 13
                l.Color = Options.HitMarkerCol.Value
                l.Transparency = 1 - math.clamp(age / 0.25, 0, 1) * 0.8
            end
        end
    end
end

connect(Players.PlayerRemoving, function(p) FB.hp[p], FB.alive[p] = nil, nil end)

-- everything the extras touched goes back on unload
Hub.Cleanup.extra = function()
    if Potato.on then pcall(potatoDisable) end
    pcall(restoreSky); pcall(restoreAtmo); pcall(restoreClouds)
    if Cust.lightOrig then pcall(function() restoreProps(Lighting, Cust.lightOrig) end) end
    for _, o in pairs(Cust.fx) do pcall(function() o:Destroy() end) end
    pcall(function() UserInputService.MouseBehavior = Enum.MouseBehavior.Default end)
    if FC.on then
        pcall(function() Camera.CameraType = FC.type or Enum.CameraType.Custom end)
        local _, _, hrp = localParts()
        if hrp then hrp.Anchored = FC.anch or false end
    end
    if Util.spectating then
        local hum = getHum(LocalPlayer.Character)
        if hum then pcall(function() Camera.CameraSubject = hum end) end
    end
    if Util.vol then pcall(function() UserSettings():GetService("UserGameSettings").MasterVolume = Util.vol end) end
    pcall(function() RunService:Set3dRenderingEnabled(true) end)
    for g, e in pairs(Util.hud) do pcall(function() g.Enabled = e end) end
    if Util.zmax then pcall(function() LocalPlayer.CameraMaxZoomDistance, LocalPlayer.CameraMinZoomDistance = Util.zmax, Util.zmin end) end
    if setfpscap and Toggles.FPSCapOn.Value then pcall(function() setfpscap(0) end) end
end

-- =============================================================
-- CHARACTER: third person, character changer, spinbot
-- UTILITY+: radar, proximity alert, watermark
-- (isolated scope: the main chunk is close to the 200-local limit)
-- =============================================================
;(function()
    local TP_PRE, TP_POST = "V" .. randName(), "V" .. randName()

    -- ---------------------------------------------------------
    -- THIRD PERSON
    -- ---------------------------------------------------------
    local TPG = Tabs.Character:AddLeftGroupbox("Third person", "camera")
    TPG:AddToggle("TPOn", { Text = "Enable", Default = false }):AddKeyPicker("TPKey", { Default = "V", Mode = "Toggle", Text = "Third person", SyncToggleState = true })
    TPG:AddSlider("TPDist", { Text = "Distance", Default = 9, Min = 3, Max = 30, Rounding = 1 })
    TPG:AddSlider("TPSide", { Text = "Side offset", Default = 0, Min = -8, Max = 8, Rounding = 1 })
    TPG:AddSlider("TPUp", { Text = "Height offset", Default = 1, Min = -3, Max = 8, Rounding = 1 })
    TPG:AddToggle("TPCollide", { Text = "Camera collision", Default = true })
    TPG:AddToggle("TPHideArms", { Text = "Hide viewmodel arms", Default = true })
    TPG:AddToggle("TPShowBody", { Text = "Force body visible", Default = true })

    local TP = { orig = nil, mod = nil, active = false, armsT = {} }

    local function tpBlocked()
        return (FC and FC.on) or Toggles.SpecOn.Value
    end

    -- undo our own offset before the game's camera code runs, so the offset never accumulates
    local function tpPre()
        if TP.mod and TP.orig and Camera.CFrame == TP.mod then
            Camera.CFrame = TP.orig
        end
        TP.mod = nil
    end

    local function tpRestoreArms()
        for d, t in pairs(TP.armsT) do
            if d.Parent then pcall(function() d.Transparency = t end) end
        end
        TP.armsT = {}
    end

    local function tpPost()
        if not Toggles.TPOn.Value or tpBlocked() then
            if TP.active then
                TP.active = false
                tpRestoreArms()
            end
            return
        end
        TP.active = true

        local ch = LocalPlayer.Character
        local base = Camera.CFrame
        TP.orig = base

        local want = base * CFrame.new(Options.TPSide.Value, Options.TPUp.Value, Options.TPDist.Value)
        local pos = want.Position

        if Toggles.TPCollide.Value then
            local rp = RaycastParams.new()
            rp.FilterType = Enum.RaycastFilterType.Exclude
            local f = { Camera }
            if ch then table.insert(f, ch) end
            local wrap = Workspace:FindFirstChild("HWRAP_" .. LocalPlayer.Name)
            if wrap then table.insert(f, wrap) end
            rp.FilterDescendantsInstances = f
            rp.IgnoreWater = true
            local res = Workspace:Raycast(base.Position, pos - base.Position, rp)
            if res then
                local back = base.Position - res.Position
                if back.Magnitude > 0.01 then pos = res.Position + back.Unit * 0.45 end
            end
        end

        Camera.CFrame = CFrame.new(pos) * base.Rotation
        TP.mod = Camera.CFrame

        if Toggles.TPHideArms.Value then
            local arms = Camera:FindFirstChild("Arms")
            if arms then
                for _, d in ipairs(arms:GetDescendants()) do
                    if d:IsA("BasePart") or d:IsA("Decal") then
                        if TP.armsT[d] == nil then TP.armsT[d] = d.Transparency end
                        d.Transparency = 1
                    end
                end
            end
        elseif next(TP.armsT) then
            tpRestoreArms()
        end

        if Toggles.TPShowBody.Value and ch then
            for _, d in ipairs(ch:GetDescendants()) do
                if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
                    d.LocalTransparencyModifier = 0
                end
            end
        end
    end

    RunService:BindToRenderStep(TP_PRE, Enum.RenderPriority.First.Value, function() pcall(tpPre) end)
    RunService:BindToRenderStep(TP_POST, Enum.RenderPriority.Camera.Value + 5, function() pcall(tpPost) end)

    -- ---------------------------------------------------------
    -- CHARACTER CHANGER
    -- ---------------------------------------------------------
    local OF = { backup = {}, removed = {}, added = {}, wanted = nil, char = nil, last = 0 }

    local function ofRevert()
        for _, i in ipairs(OF.added) do pcall(function() i:Destroy() end) end
        OF.added = {}
        for inst, par in pairs(OF.removed) do
            if par and par.Parent then pcall(function() inst.Parent = par end) end
        end
        OF.removed = {}
        for part, s in pairs(OF.backup) do
            if part.Parent then
                pcall(function()
                    part.Color, part.Material, part.Transparency, part.Reflectance = s.c, s.m, s.t, s.r
                end)
            end
        end
        OF.backup = {}
        if OF.origDesc then
            local d, hum = OF.origDesc, getHum(LocalPlayer.Character)
            OF.origDesc = nil
            if hum and OF.char == LocalPlayer.Character then
                pcall(function() hum:ApplyDescriptionReset(d) end)
            end
        end
    end

    local function ofBegin(ch, keepFace)
        ofRevert()
        OF.char = ch
        for _, c in ipairs(ch:GetChildren()) do
            if c:IsA("BasePart") and c.Name ~= "HumanoidRootPart" then
                OF.backup[c] = { c = c.Color, m = c.Material, t = c.Transparency, r = c.Reflectance }
            elseif c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") or c:IsA("Accessory")
                or c:IsA("BodyColors") or c:IsA("CharacterMesh") then
                OF.removed[c] = ch
                c.Parent = nil
            end
        end
        local head = ch:FindFirstChild("Head")
        if head and not keepFace then
            for _, d in ipairs(head:GetChildren()) do
                if d:IsA("Decal") then OF.removed[d] = head; d.Parent = nil end
            end
        end
    end

    local function paint(color, mat, trans, refl)
        for p in pairs(OF.backup) do
            if p.Parent then
                p.Color = color
                p.Material = mat or Enum.Material.SmoothPlastic
                p.Transparency = trans or 0
                p.Reflectance = refl or 0
            end
        end
    end

    -- kind: "Block" | "Sphere" | "Cylinder"
    local function attach(base, kind, size, color, offset, mat, trans)
        local p = Instance.new("Part")
        p.Name = randName()
        p.Size = size
        p.Color = color
        p.Material = mat or Enum.Material.SmoothPlastic
        p.Transparency = trans or 0
        p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.Anchored = false, false, false, true, false
        p.CastShadow = false
        if kind ~= "Block" then
            local m = Instance.new("SpecialMesh")
            m.MeshType = kind == "Sphere" and Enum.MeshType.Sphere or Enum.MeshType.Cylinder
            m.Parent = p
        end
        p.CFrame = base.CFrame * offset
        local w = Instance.new("Weld")
        w.Part0, w.Part1, w.C0 = base, p, offset
        w.Parent = p
        p.Parent = base.Parent
        table.insert(OF.added, p)
        return p
    end

    local WHITE, BLACK3 = Color3.new(1, 1, 1), Color3.fromRGB(14, 14, 14)

    local STYLES = {}

    STYLES["Pink Panther (basic)"] = function(ch, head, torso, low)
        local pink, dark, light = Color3.fromRGB(255, 128, 186), Color3.fromRGB(214, 84, 140), Color3.fromRGB(255, 205, 226)
        paint(pink)
        for _, s in ipairs({ -1, 1 }) do
            attach(head, "Sphere", Vector3.new(0.6, 0.9, 0.3), pink, CFrame.new(0.55 * s, 0.78, 0.05))
            attach(head, "Sphere", Vector3.new(0.34, 0.6, 0.2), dark, CFrame.new(0.55 * s, 0.78, -0.08))
            attach(head, "Sphere", Vector3.new(0.34, 0.44, 0.18), WHITE, CFrame.new(0.2 * s, 0.22, -0.52))
            attach(head, "Sphere", Vector3.new(0.14, 0.22, 0.1), BLACK3, CFrame.new(0.2 * s, 0.2, -0.6))
        end
        attach(head, "Sphere", Vector3.new(0.7, 0.5, 0.45), light, CFrame.new(0, -0.18, -0.5))
        attach(head, "Sphere", Vector3.new(0.26, 0.18, 0.2), BLACK3, CFrame.new(0, -0.02, -0.72))
        for i = 0, 8 do
            local t = i / 8
            attach(low, "Sphere", Vector3.new(0.42, 0.42, 0.42), i == 8 and dark or pink,
                CFrame.new(math.sin(t * 3) * 0.35, -0.5 + t * t * 2.8, 0.7 + t * 2.6))
        end
    end

    STYLES["Squid"] = function(ch, head, torso, low)
        local body, belly = Color3.fromRGB(235, 104, 92), Color3.fromRGB(255, 172, 150)
        paint(body)
        attach(head, "Sphere", Vector3.new(1.7, 3.3, 1.7), body, CFrame.new(0, 1.7, 0.55) * CFrame.Angles(math.rad(22), 0, 0))
        for _, s in ipairs({ -1, 1 }) do
            attach(head, "Sphere", Vector3.new(0.3, 1.5, 1.1), belly, CFrame.new(0.95 * s, 2.4, 1.0) * CFrame.Angles(math.rad(22), 0, 0))
            attach(head, "Sphere", Vector3.new(0.55, 0.55, 0.3), WHITE, CFrame.new(0.5 * s, 0.15, -0.5))
            attach(head, "Sphere", Vector3.new(0.24, 0.24, 0.12), BLACK3, CFrame.new(0.5 * s, 0.15, -0.62))
        end
        for i = 1, 8 do
            local a = i / 8 * math.pi * 2
            local off = CFrame.new(math.cos(a) * 0.6, -1.25, math.sin(a) * 0.4)
            attach(low, "Block", Vector3.new(0.22, 1.7, 0.22), i % 2 == 0 and belly or body, off)
            attach(low, "Sphere", Vector3.new(0.3, 0.3, 0.3), belly, off * CFrame.new(0, -0.9, 0))
        end
    end

    STYLES["Shrek"] = function(ch, head, torso, low)
        paint(Color3.fromRGB(140, 182, 78))
        for p in pairs(OF.backup) do
            if p == torso then p.Color = Color3.fromRGB(112, 84, 54) end
            if p.Name:find("Leg") or p.Name:find("Foot") then p.Color = Color3.fromRGB(92, 78, 54) end
        end
        for _, s in ipairs({ -1, 1 }) do
            attach(head, "Sphere", Vector3.new(0.95, 0.4, 0.4), Color3.fromRGB(140, 182, 78), CFrame.new(0.95 * s, 0.3, 0.05))
            attach(head, "Sphere", Vector3.new(0.3, 0.2, 0.1), Color3.fromRGB(110, 150, 60), CFrame.new(0.95 * s, 0.3, -0.12))
        end
    end

    STYLES["Smurf"] = function(ch, head, torso, low)
        paint(Color3.fromRGB(66, 134, 235))
        for p in pairs(OF.backup) do
            if p.Name:find("Leg") or p.Name:find("Foot") or p == low then p.Color = WHITE end
        end
        attach(head, "Sphere", Vector3.new(1.35, 1.1, 1.35), WHITE, CFrame.new(0, 0.55, 0))
        attach(head, "Sphere", Vector3.new(0.5, 0.5, 0.5), WHITE, CFrame.new(0, 1.05, 0.45))
    end

    STYLES["Gold statue"] = function() paint(Color3.fromRGB(223, 178, 58), Enum.Material.Metal, 0, 0.25) end
    STYLES["Ghost"] = function() paint(Color3.fromRGB(235, 245, 255), Enum.Material.ForceField, 0.45, 0) end

    STYLES["Crewmate"] = function(ch, head, torso, low)
        paint(Color3.fromRGB(197, 17, 17))
        attach(head, "Sphere", Vector3.new(1.0, 0.55, 0.4), Color3.fromRGB(149, 202, 220), CFrame.new(0, 0.15, -0.55))
        attach(torso, "Block", Vector3.new(0.9, 1.3, 0.45), Color3.fromRGB(150, 10, 10), CFrame.new(0, 0, 0.78))
    end

    local STYLE_NAMES = {}
    for k in pairs(STYLES) do table.insert(STYLE_NAMES, k) end
    table.sort(STYLE_NAMES)

    -- avatar presets: Roblox UserId of the account whose look gets copied (0 = not set)
    local AVATARS = {
        { name = "Lula",      id = 0 }, -- FILL: Roblox UserId to copy
        { name = "Bolsonaro", id = 0 }, -- FILL: Roblox UserId to copy
    }
    local AVATAR_NAMES = {}
    for _, a in ipairs(AVATARS) do table.insert(AVATAR_NAMES, a.name) end

    local function applyBodyColors(bc)
        for p in pairs(OF.backup) do
            local n, col = p.Name, bc.TorsoColor3
            if n == "Head" then col = bc.HeadColor3
            elseif n:find("Left") and (n:find("Arm") or n:find("Hand")) then col = bc.LeftArmColor3
            elseif n:find("Right") and (n:find("Arm") or n:find("Hand")) then col = bc.RightArmColor3
            elseif n:find("Left") and (n:find("Leg") or n:find("Foot")) then col = bc.LeftLegColor3
            elseif n:find("Right") and (n:find("Leg") or n:find("Foot")) then col = bc.RightLegColor3 end
            if p.Parent then p.Color = col end
        end
    end

    local function charParts()
        local ch = LocalPlayer.Character
        local hum = getHum(ch)
        local head = ch and ch:FindFirstChild("Head")
        if not (ch and hum and head) then return nil end
        local torso = ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso") or getRoot(ch)
        local low = ch:FindFirstChild("LowerTorso") or torso
        return ch, hum, head, torso, low
    end

    local function applyStyle(name)
        local ch, hum, head, torso, low = charParts()
        local f = STYLES[name]
        if not (ch and f) then return false, "character not ready" end
        ofBegin(ch)
        f(ch, head, torso, low)
        OF.wanted = { kind = "style", v = name }
        return true, name
    end

    local function resolveUserId(txt)
        txt = tostring(txt or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if txt == "" then return nil end
        local n = tonumber(txt)
        if n then return n end
        local ok, id = pcall(function() return Players:GetUserIdFromNameAsync(txt) end)
        return ok and id or nil
    end

    local function applyAvatar(id, label)
        local ch, hum = charParts()
        if not ch then return false, "character not ready" end
        local ok, model = pcall(function() return Players:GetCharacterAppearanceAsync(id) end)
        if not ok or not model then return false, "couldn't load that avatar" end
        ofBegin(ch, true)
        for _, c in ipairs(model:GetChildren()) do
            if c:IsA("Accessory") then
                pcall(function() hum:AddAccessory(c) end)
                table.insert(OF.added, c)
            elseif c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") or c:IsA("BodyColors") or c:IsA("CharacterMesh") then
                c.Parent = ch
                table.insert(OF.added, c)
                if c:IsA("BodyColors") then applyBodyColors(c) end
            end
        end
        pcall(function() model:Destroy() end)
        OF.wanted = { kind = "avatar", v = id, label = label }
        return true, label or tostring(id)
    end

    -- catalog skins (bundles / single assets) --------------------
    local AssetService = svc("AssetService")
    local InsertService = svc("InsertService")

    local CATALOG = {
        { name = "Pink Panther",           kind = "bundle", id = 54099747285336 },
        { name = "Chimpanzee Monkey Suit", kind = "asset",  id = 98972880236578 },
        { name = "Patrick Jane",           kind = "bundle", id = 230254010454078 },
        { name = "SpongeBob (Strong 2D)",  kind = "bundle", id = 74960956860076 },
    }
    local CAT_NAMES = {}
    for _, c in ipairs(CATALOG) do table.insert(CAT_NAMES, c.name) end

    local function applyBundle(id, label)
        local ch, hum = charParts()
        if not ch then return false, "character not ready" end
        local ok, det = pcall(function() return AssetService:GetBundleDetailsAsync(id) end)
        if not ok or not det then return false, "bundle lookup failed" end
        local desc
        for _, it in ipairs(det.Items or {}) do
            if it.Type == "UserOutfit" then
                local ok2, d = pcall(function() return Players:GetHumanoidDescriptionFromOutfitId(it.Id) end)
                if ok2 and d then desc = d break end
            end
        end
        if not desc then return false, "bundle has no outfit data" end
        ofRevert()
        OF.char = ch
        pcall(function() OF.origDesc = hum:GetAppliedDescription() end)
        local applied = pcall(function() hum:ApplyDescriptionReset(desc) end)
        if not applied then
            OF.origDesc = nil
            return false, "this rig rejected the outfit"
        end
        OF.wanted = { kind = "bundle", v = id, label = label }
        return true, label or tostring(id)
    end

    local function loadAssetObjects(id)
        local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
        if ok and objs and #objs > 0 then return objs end
        local ok2, m = pcall(function() return InsertService:LoadAsset(id) end)
        if ok2 and m then return m:GetChildren() end
        return nil
    end

    local function applyAsset(id, label)
        local ch, hum = charParts()
        if not ch then return false, "character not ready" end
        local objs = loadAssetObjects(id)
        if not objs then return false, "couldn't load asset" end
        ofRevert()
        OF.char = ch
        local n = 0
        local function place(o)
            if o:IsA("Accessory") then
                pcall(function() hum:AddAccessory(o) end)
                table.insert(OF.added, o)
                n += 1
            elseif o:IsA("Shirt") or o:IsA("Pants") or o:IsA("ShirtGraphic") or o:IsA("CharacterMesh") then
                for _, c in ipairs(ch:GetChildren()) do
                    if c.ClassName == o.ClassName then OF.removed[c] = ch; c.Parent = nil end
                end
                o.Parent = ch
                table.insert(OF.added, o)
                n += 1
            end
        end
        for _, o in ipairs(objs) do
            place(o)
            if not o:IsA("Accessory") then
                for _, c in ipairs(o:GetChildren()) do place(c) end
            end
        end
        if n == 0 then return false, "asset has no accessory or clothing inside" end
        OF.wanted = { kind = "asset", v = id, label = label }
        return true, label or tostring(id)
    end

    local function applyWanted(w)
        if w.kind == "style" then return applyStyle(w.v)
        elseif w.kind == "avatar" then return applyAvatar(w.v, w.label)
        elseif w.kind == "bundle" then return applyBundle(w.v, w.label)
        else return applyAsset(w.v, w.label) end
    end

    local OG = Tabs.Character:AddRightGroupbox("Character changer", "shirt")
    OG:AddLabel("Client-side only: you see it, other players don't.", true)
    OG:AddDropdown("OFStyle", { Values = STYLE_NAMES, Default = 1, Text = "Skin" })
    OG:AddButton({ Text = "Apply skin", Func = function()
        local ok, msg = applyStyle(Options.OFStyle.Value)
        notify("Character", ok and ("Applied: " .. msg) or msg, ok and 3 or 4)
    end })
    OG:AddDivider()
    OG:AddDropdown("OFAvatar", { Values = AVATAR_NAMES, Default = 1, Text = "Avatar preset" })
    OG:AddButton({ Text = "Apply avatar preset", Func = function()
        local a
        for _, v in ipairs(AVATARS) do if v.name == Options.OFAvatar.Value then a = v end end
        if not a or a.id == 0 then
            return notify("Character", "Preset has no UserId yet. Fill AVATARS in the script, or use the box below.", 5)
        end
        local ok, msg = applyAvatar(a.id, a.name)
        notify("Character", ok and ("Avatar: " .. msg) or msg, ok and 3 or 4)
    end })
    OG:AddInput("AvatarName", { Default = "", Text = "Username or UserId", Placeholder = "copy any avatar", Finished = true })
    OG:AddButton({ Text = "Copy avatar", Func = function()
        local id = resolveUserId(Options.AvatarName.Value)
        if not id then return notify("Character", "User not found.", 4) end
        local ok, msg = applyAvatar(id, Options.AvatarName.Value)
        notify("Character", ok and ("Avatar: " .. msg) or msg, ok and 3 or 4)
    end })
    OG:AddDivider()
    OG:AddDropdown("OFCatalog", { Values = CAT_NAMES, Default = 1, Text = "Catalog skin" })
    OG:AddButton({ Text = "Apply catalog skin", Func = function()
        local c
        for _, v in ipairs(CATALOG) do if v.name == Options.OFCatalog.Value then c = v end end
        if not c then return end
        local ok, msg = (c.kind == "bundle" and applyBundle or applyAsset)(c.id, c.name)
        notify("Character", ok and ("Applied: " .. msg) or msg, ok and 3 or 5)
    end })
    OG:AddDropdown("OFCatType", { Values = { "Bundle", "Asset" }, Default = "Bundle", Text = "ID type" })
    OG:AddInput("CatalogID", { Default = "", Text = "Catalog ID", Placeholder = "number from the roblox.com link", Finished = true })
    OG:AddButton({ Text = "Apply by ID", Func = function()
        local id = tonumber(Options.CatalogID.Value)
        if not id then return notify("Character", "Type a numeric ID.", 3) end
        local ok, msg = (Options.OFCatType.Value == "Bundle" and applyBundle or applyAsset)(id, tostring(id))
        notify("Character", ok and ("Applied: " .. msg) or msg, ok and 3 or 5)
    end })
    OG:AddDivider()
    OG:AddToggle("OFAuto", { Text = "Re-apply on respawn", Default = true })
    OG:AddButton({ Text = "Restore my character", Func = function()
        OF.wanted = nil
        ofRevert()
        notify("Character", "Restored.", 2)
    end })

    local function ofKeep()
        if not (OF.wanted and Toggles.OFAuto.Value) then return end
        if tick() - OF.last < 1.5 then return end
        OF.last = tick()
        local ch = LocalPlayer.Character
        if not ch or ch == OF.char then return end
        if not (ch:FindFirstChild("Head") and getHum(ch)) then return end
        OF.backup, OF.removed, OF.added, OF.origDesc = {}, {}, {}, nil
        local w = OF.wanted
        task.spawn(function()
            task.wait(1)
            if LocalPlayer.Character ~= ch then return end
            applyWanted(w)
        end)
    end

    -- ---------------------------------------------------------
    -- SPINBOT
    -- ---------------------------------------------------------
    local SPG = Tabs.Character:AddLeftGroupbox("Spinbot", "rotate-cw")
    SPG:AddToggle("SpinOn", { Text = "Enable", Default = false }):AddKeyPicker("SpinKey", { Default = "X", Mode = "Toggle", Text = "Spinbot", SyncToggleState = true })
    SPG:AddDropdown("SpinMode", { Values = { "Spin", "Jitter", "Random", "Sine", "Backwards", "Sideways" }, Default = "Spin", Text = "Mode" })
    SPG:AddSlider("SpinSpeed", { Text = "Spin speed", Default = 900, Min = 30, Max = 3600, Rounding = 0, Suffix = " deg/s" })
    SPG:AddSlider("SpinAngle", { Text = "Jitter / sine angle", Default = 90, Min = 5, Max = 180, Rounding = 0, Suffix = " deg" })
    SPG:AddToggle("SpinPause", { Text = "Face camera while firing", Default = true })

    local Spin = { ang = 0, ar = nil }

    local function spinStep(dt)
        local ch = LocalPlayer.Character
        local hum, hrp = getHum(ch), ch and ch:FindFirstChild("HumanoidRootPart")
        if not (hum and hrp) then return end

        if not Toggles.SpinOn.Value then
            if Spin.ar ~= nil then hum.AutoRotate = Spin.ar; Spin.ar = nil end
            return
        end
        if Spin.ar == nil then Spin.ar = hum.AutoRotate end
        hum.AutoRotate = false

        local look = Camera.CFrame.LookVector
        local camYaw = math.atan2(-look.X, -look.Z)
        local yaw
        if Toggles.SpinPause.Value and Mouse1Down then
            yaw = camYaw
        else
            local mode = Options.SpinMode.Value
            local jit = math.rad(Options.SpinAngle.Value)
            if mode == "Spin" then
                Spin.ang = (Spin.ang + math.rad(Options.SpinSpeed.Value) * dt) % (math.pi * 2)
                yaw = Spin.ang
            elseif mode == "Jitter" then
                yaw = camYaw + (math.random() < 0.5 and -jit or jit)
            elseif mode == "Random" then
                yaw = math.random() * math.pi * 2
            elseif mode == "Sine" then
                yaw = camYaw + math.sin(tick() * Options.SpinSpeed.Value / 60) * jit
            elseif mode == "Backwards" then
                yaw = camYaw + math.pi
            else
                yaw = camYaw + math.pi / 2
            end
        end
        hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, yaw, 0)
    end

    -- ---------------------------------------------------------
    -- RADAR / PROXIMITY ALERT / WATERMARK  (Utility tab)
    -- ---------------------------------------------------------
    local RG = Tabs.Utility:AddRightGroupbox("Radar & alerts", "radar")
    RG:AddToggle("RadarOn", { Text = "Radar", Default = false })
    RG:AddToggle("RadarEnemyOnly", { Text = "Enemies only", Default = false })
    RG:AddLabel("Enemy"):AddColorPicker("RadarEnemy", { Default = Color3.fromRGB(255, 80, 150) })
    RG:AddLabel("Friendly"):AddColorPicker("RadarFriend", { Default = Color3.fromRGB(120, 255, 170) })
    RG:AddSlider("RadarSize", { Text = "Size", Default = 170, Min = 100, Max = 320, Rounding = 0 })
    RG:AddSlider("RadarRange", { Text = "Range", Default = 250, Min = 30, Max = 1500, Rounding = 0, Suffix = " st" })
    RG:AddSlider("RadarX", { Text = "Position X", Default = 24, Min = 0, Max = 2000, Rounding = 0 })
    RG:AddSlider("RadarY", { Text = "Position Y", Default = 300, Min = 0, Max = 1200, Rounding = 0 })
    RG:AddDivider()
    RG:AddToggle("ProxOn", { Text = "Proximity alert", Default = false })
    RG:AddSlider("ProxDist", { Text = "Alert distance", Default = 60, Min = 10, Max = 300, Rounding = 0, Suffix = " st" })
    RG:AddDivider()
    RG:AddToggle("WMOn", { Text = "Watermark", Default = true })

    local RdBG = D("Square", { Filled = true, Transparency = 0.55, Color = Color3.fromRGB(20, 11, 17) })
    local RdBorder = D("Square", { Filled = false, Thickness = 2, Color = ACCENT })
    local RdH = D("Line", { Thickness = 1, Transparency = 0.4, Color = Color3.fromRGB(90, 45, 70) })
    local RdV = D("Line", { Thickness = 1, Transparency = 0.4, Color = Color3.fromRGB(90, 45, 70) })
    local RdSelf = D("Triangle", { Filled = true, Color = WHITE })
    local RdDots = {}

    connect(Players.PlayerRemoving, function(p)
        if RdDots[p] then killD(RdDots[p]); RdDots[p] = nil end
    end)

    local function radarHide()
        for _, o in ipairs({ RdBG, RdBorder, RdH, RdV, RdSelf }) do if o then o.Visible = false end end
        for _, d in pairs(RdDots) do d.Visible = false end
    end

    local function radarStep()
        if not (RdBG and RdBorder and RdSelf) then return end
        if not Toggles.RadarOn.Value then radarHide() return end

        local size = Options.RadarSize.Value
        local half = size / 2
        local origin = Vector2.new(Options.RadarX.Value, Options.RadarY.Value)
        local c = origin + Vector2.new(half, half)

        RdBG.Position, RdBG.Size, RdBG.Visible = origin, Vector2.new(size, size), true
        RdBorder.Position, RdBorder.Size, RdBorder.Visible = origin, Vector2.new(size, size), true
        RdH.From, RdH.To, RdH.Visible = c - Vector2.new(half, 0), c + Vector2.new(half, 0), true
        RdV.From, RdV.To, RdV.Visible = c - Vector2.new(0, half), c + Vector2.new(0, half), true
        RdSelf.PointA, RdSelf.PointB, RdSelf.PointC = c + Vector2.new(0, -6), c + Vector2.new(-5, 5), c + Vector2.new(5, 5)
        RdSelf.Visible = true

        local look = Camera.CFrame.LookVector
        local fwd = Vector3.new(look.X, 0, look.Z)
        fwd = fwd.Magnitude > 1e-3 and fwd.Unit or Vector3.new(0, 0, -1)
        local right = fwd:Cross(Vector3.yAxis)

        local me = getRoot(LocalPlayer.Character)
        local myPos = me and me.Position or Camera.CFrame.Position
        local range = Options.RadarRange.Value
        local lim = half - 5

        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local dot = RdDots[p]
                if not dot then
                    dot = D("Circle", { Filled = true, NumSides = 12, Radius = 4 })
                    RdDots[p] = dot
                end
                if dot then
                    local r = getRoot(getChar(p))
                    local enemy = isEnemy(p)
                    if r and isAlive(p) and (enemy or not Toggles.RadarEnemyOnly.Value) then
                        local rel = r.Position - myPos
                        local v = Vector2.new(rel:Dot(right), -rel:Dot(fwd)) / range * half
                        local m = math.max(math.abs(v.X), math.abs(v.Y))
                        if m > lim then v = v * (lim / m) end
                        dot.Position = c + v
                        dot.Color = enemy and Options.RadarEnemy.Value or Options.RadarFriend.Value
                        dot.Visible = true
                    else
                        dot.Visible = false
                    end
                end
            end
        end
    end

    local proxLast, proxT = {}, 0
    local function proxStep()
        if not Toggles.ProxOn.Value or tick() - proxT < 0.25 then return end
        proxT = tick()
        local me = getRoot(LocalPlayer.Character)
        if not (me and isAlive(LocalPlayer)) then return end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and isAlive(p) and isEnemy(p) then
                local r = getRoot(getChar(p))
                if r then
                    local d = (r.Position - me.Position).Magnitude
                    if d <= Options.ProxDist.Value and tick() - (proxLast[p] or 0) > 2.5 then
                        proxLast[p] = tick()
                        notify("Proximity", string.format("%s · %dm", p.DisplayName, math.floor(d)), 2)
                    end
                end
            end
        end
    end

    local WM = D("Text", { Outline = true, Size = 14, Color = Color3.fromRGB(255, 190, 220) })
    local wmT, wmFps, wmN, wmAcc = 0, 0, 0, 0
    local function wmStep(dt)
        wmAcc, wmN = wmAcc + dt, wmN + 1
        if not WM then return end
        if not Toggles.WMOn.Value then WM.Visible = false return end
        if tick() - wmT > 0.5 then
            wmT = tick()
            wmFps = math.floor(wmN / math.max(wmAcc, 0.001))
            wmAcc, wmN = 0, 0
            local ok, ping = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
            WM.Text = string.format("VELVET | Rivals | %d fps | %s", wmFps, ok and (math.floor(ping) .. " ms") or "- ms")
        end
        WM.Position = Vector2.new(Camera.ViewportSize.X - WM.TextBounds.X - 12, 8)
        WM.Visible = true
    end

    -- ---------------------------------------------------------
    -- LOOPS + CLEANUP
    -- ---------------------------------------------------------
    connect(RunService.RenderStepped, function(dt)
        if Hub.Unloaded then return end
        pcall(radarStep)
        pcall(wmStep, dt)
    end)

    connect(RunService.Heartbeat, function(dt)
        if Hub.Unloaded then return end
        pcall(spinStep, dt)
        pcall(ofKeep)
        pcall(proxStep)
    end)

    Library:OnUnload(function()
        pcall(function() RunService:UnbindFromRenderStep(TP_PRE) end)
        pcall(function() RunService:UnbindFromRenderStep(TP_POST) end)
        pcall(tpRestoreArms)
        pcall(ofRevert)
        local hum = getHum(LocalPlayer.Character)
        if hum and Spin.ar ~= nil then pcall(function() hum.AutoRotate = Spin.ar end) end
    end)
end)()

-- =============================================================
-- WORLD COLORS + FPS PRESETS (terrain / water / floors / solid sky)
-- =============================================================
;(function()
    local WC = {
        terr = {}, water = nil, floors = setmetatable({}, { __mode = "k" }),
        floorConn = nil, floorGen = 0, sky = nil, atmo = nil, hidden = {}, lastSky = 0,
    }

    local TERRAIN_MATS = {
        Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Sand, Enum.Material.Rock,
        Enum.Material.Slate, Enum.Material.Concrete, Enum.Material.Brick, Enum.Material.Cobblestone,
        Enum.Material.Asphalt, Enum.Material.Pavement, Enum.Material.Basalt, Enum.Material.CrackedLava,
        Enum.Material.Glacier, Enum.Material.Ground, Enum.Material.Ice, Enum.Material.Limestone,
        Enum.Material.Mud, Enum.Material.Salt, Enum.Material.Sandstone, Enum.Material.Snow,
        Enum.Material.WoodPlanks,
    }

    local GRAY = Color3.fromRGB(120, 120, 120)

    -- ---------------------------------------------------------
    -- UI
    -- ---------------------------------------------------------
    local WG = Tabs.Customize:AddLeftGroupbox("World colors", "paint-bucket")
    WG:AddLabel("Your own Rivals: pick the colors. Everything reverts when toggled off.", true)
    WG:AddToggle("TerrOn", { Text = "Terrain color", Default = false }):AddColorPicker("TerrCol", { Default = GRAY })
    WG:AddToggle("TerrGrassOn", { Text = "Separate grass color", Default = false }):AddColorPicker("TerrGrassCol", { Default = Color3.fromRGB(90, 90, 90) })
    WG:AddDivider()
    WG:AddToggle("WaterOn", { Text = "Water / sea color", Default = false }):AddColorPicker("WaterCol", { Default = Color3.fromRGB(0, 0, 0) })
    WG:AddSlider("WaterTrans", { Text = "Water transparency", Default = 0, Min = 0, Max = 1, Rounding = 2 })
    WG:AddToggle("WaterFlat", { Text = "Flat water (no waves)", Default = true })
    WG:AddButton({ Text = "Black sea", Func = function()
        pcall(function() Options.WaterCol:SetValueRGB(Color3.new(0, 0, 0)) end)
        Options.WaterTrans:SetValue(0)
        Toggles.WaterOn:SetValue(true)
    end })
    WG:AddDivider()
    WG:AddToggle("FloorOn", { Text = "Floor color (map parts)", Default = false, Tooltip = "Recolors large flat parts: the ground, platforms, roofs" }):AddColorPicker("FloorCol", { Default = GRAY })
    WG:AddSlider("FloorMin", { Text = "Min floor area", Default = 600, Min = 100, Max = 6000, Rounding = 0, Suffix = " st²" })
    WG:AddDivider()
    WG:AddToggle("SolidSkyOn", { Text = "Solid sky color", Default = false, Tooltip = "Replaces the sky with a flat color. Turn off the Customize > Custom sky toggle first." }):AddColorPicker("SolidSkyCol", { Default = Color3.fromRGB(105, 105, 105) })
    WG:AddToggle("SolidSkyHide", { Text = "Hide sun, moon & stars", Default = true })

    -- ---------------------------------------------------------
    -- TERRAIN
    -- ---------------------------------------------------------
    local function terrApply()
        local T = Workspace:FindFirstChildOfClass("Terrain")
        if not T then return end
        if Toggles.TerrOn.Value then
            for _, m in ipairs(TERRAIN_MATS) do
                if WC.terr[m] == nil then
                    local ok, c = pcall(function() return T:GetMaterialColor(m) end)
                    if ok then WC.terr[m] = c end
                end
                local col = Options.TerrCol.Value
                if Toggles.TerrGrassOn.Value and (m == Enum.Material.Grass or m == Enum.Material.LeafyGrass) then
                    col = Options.TerrGrassCol.Value
                end
                pcall(function() T:SetMaterialColor(m, col) end)
            end
        else
            for m, c in pairs(WC.terr) do pcall(function() T:SetMaterialColor(m, c) end) end
            WC.terr = {}
        end
    end

    -- ---------------------------------------------------------
    -- WATER
    -- ---------------------------------------------------------
    local function waterApply()
        local T = Workspace:FindFirstChildOfClass("Terrain")
        if not T then return end
        if Toggles.WaterOn.Value then
            if not WC.water then
                WC.water = {
                    WaterColor = T.WaterColor, WaterTransparency = T.WaterTransparency,
                    WaterReflectance = T.WaterReflectance, WaterWaveSize = T.WaterWaveSize, WaterWaveSpeed = T.WaterWaveSpeed,
                }
            end
            T.WaterColor = Options.WaterCol.Value
            T.WaterTransparency = Options.WaterTrans.Value
            T.WaterReflectance = 0
            if Toggles.WaterFlat.Value then T.WaterWaveSize, T.WaterWaveSpeed = 0, 0
            else T.WaterWaveSize, T.WaterWaveSpeed = WC.water.WaterWaveSize, WC.water.WaterWaveSpeed end
        elseif WC.water then
            for k, v in pairs(WC.water) do pcall(function() T[k] = v end) end
            WC.water = nil
        end
    end

    -- ---------------------------------------------------------
    -- FLOORS (large flat map parts)
    -- ---------------------------------------------------------
    local function isFloor(o)
        if not o:IsA("BasePart") or o:IsA("Terrain") then return false end
        if o == Camera or o:IsDescendantOf(Camera) then return false end
        local lc = LocalPlayer.Character
        if lc and o:IsDescendantOf(lc) then return false end
        if isCharPart(o) then return false end
        local s = o.Size
        if s.Y > 8 or not o.CanCollide or o.Transparency > 0.95 then return false end
        if o.CFrame.UpVector.Y < 0.9 then return false end
        return s.X * s.Z >= Options.FloorMin.Value
    end

    local function floorOne(o)
        if WC.floors[o] ~= nil or not isFloor(o) then return end
        WC.floors[o] = o.Color
        o.Color = Options.FloorCol.Value
    end

    local function floorStop()
        WC.floorGen += 1
        if WC.floorConn then pcall(function() WC.floorConn:Disconnect() end) WC.floorConn = nil end
        for o, c in pairs(WC.floors) do
            if o.Parent then pcall(function() o.Color = c end) end
        end
        WC.floors = setmetatable({}, { __mode = "k" })
    end

    local function floorStart()
        floorStop()
        local gen = WC.floorGen
        task.spawn(function()
            local n = 0
            for _, o in ipairs(Workspace:GetDescendants()) do
                if gen ~= WC.floorGen then return end
                pcall(floorOne, o)
                n += 1
                if n % 300 == 0 then task.wait() end
            end
        end)
        WC.floorConn = Workspace.DescendantAdded:Connect(function(o)
            task.defer(function() if gen == WC.floorGen then pcall(floorOne, o) end end)
        end)
        table.insert(Hub.Conns, WC.floorConn)
    end

    local function floorRecolor()
        for o in pairs(WC.floors) do
            if o.Parent then o.Color = Options.FloorCol.Value end
        end
    end

    -- ---------------------------------------------------------
    -- SOLID SKY
    -- ---------------------------------------------------------
    local FACES = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }

    local function skyRestore()
        for _, o in ipairs({ WC.sky, WC.atmo }) do
            if o then pcall(function() o:Destroy() end) end
        end
        WC.sky, WC.atmo = nil, nil
        for o, par in pairs(WC.hidden) do pcall(function() o.Parent = par end) end
        WC.hidden = {}
    end

    local function skyApply()
        if not Toggles.SolidSkyOn.Value then
            if WC.sky or WC.atmo or next(WC.hidden) then skyRestore() end
            return
        end
        for _, o in ipairs(Lighting:GetChildren()) do
            if (o:IsA("Sky") or o:IsA("Atmosphere")) and o ~= WC.sky and o ~= WC.atmo then
                WC.hidden[o] = Lighting
                o.Parent = nil
            end
        end
        if not (WC.sky and WC.sky.Parent) then
            local s = Instance.new("Sky")
            s.Name = randName()
            for _, f in ipairs(FACES) do s[f] = "" end
            s.Parent = Lighting
            WC.sky = s
        end
        if not (WC.atmo and WC.atmo.Parent) then
            local a = Instance.new("Atmosphere")
            a.Name = randName()
            a.Density, a.Offset, a.Glare, a.Haze = 1, 1, 0, 0
            a.Parent = Lighting
            WC.atmo = a
        end
        local col = Options.SolidSkyCol.Value
        WC.atmo.Color, WC.atmo.Decay = col, col
        local hide = Toggles.SolidSkyHide.Value
        WC.sky.CelestialBodiesShown = not hide
        WC.sky.StarCount = hide and 0 or 3000
    end

    -- ---------------------------------------------------------
    -- WIRING
    -- ---------------------------------------------------------
    local function on(list, fn)
        for _, n in ipairs(list) do
            local o = Toggles[n] or Options[n]
            if o and o.OnChanged then o:OnChanged(function() pcall(fn) end) end
        end
    end

    on({ "TerrOn", "TerrCol", "TerrGrassOn", "TerrGrassCol" }, terrApply)
    on({ "WaterOn", "WaterCol", "WaterTrans", "WaterFlat" }, waterApply)
    on({ "SolidSkyOn", "SolidSkyCol", "SolidSkyHide" }, skyApply)
    on({ "FloorCol" }, floorRecolor)
    on({ "FloorOn", "FloorMin" }, function()
        if Toggles.FloorOn.Value then floorStart() else floorStop() end
    end)

    connect(RunService.Heartbeat, function()
        if Hub.Unloaded then return end
        if Toggles.SolidSkyOn.Value and tick() - WC.lastSky > 1 then
            WC.lastSky = tick()
            pcall(skyApply)
        end
    end)

    -- ---------------------------------------------------------
    -- FPS PRESETS (Utility tab)
    -- ---------------------------------------------------------
    local PG = Tabs.Utility:AddLeftGroupbox("FPS presets", "zap")
    PG:AddLabel("One-click combos on top of Potato mode and World colors.", true)

    local function setT(name, v) if Toggles[name] then Toggles[name]:SetValue(v) end end
    local function setC(name, c) if Options[name] then pcall(function() Options[name]:SetValueRGB(c) end) end end

    local function reapplyPotato()
        if Toggles.PotatoOn.Value then
            potatoDisable()
            potatoEnable()
        else
            Toggles.PotatoOn:SetValue(true)
        end
    end

    PG:AddButton({ Text = "FPS boost (light)", Func = function()
        for k, v in pairs({
            PotMat = false, PotColor = false, PotRandom = false, PotTex = false, PotFX = true,
            PotShadow = true, PotPost = true, PotWater = true, PotQuality = true, PotChars = false,
        }) do setT(k, v) end
        reapplyPotato()
        notify("FPS", "Light boost on: shadows, effects, post-fx and quality lowered.", 4)
    end })

    PG:AddButton({ Text = "Ultra potato", Func = function()
        for k, v in pairs({
            PotMat = true, PotColor = true, PotRandom = false, PotTex = true, PotFX = true,
            PotShadow = true, PotPost = true, PotWater = true, PotQuality = true, PotChars = true,
        }) do setT(k, v) end
        setC("PotColorVal", GRAY)
        setC("TerrCol", GRAY)
        setC("FloorCol", GRAY)
        setC("SolidSkyCol", Color3.fromRGB(105, 105, 105))
        setC("WaterCol", Color3.new(0, 0, 0))
        Options.WaterTrans:SetValue(0)
        setT("WaterFlat", true)
        setT("SolidSkyHide", true)
        setT("TerrOn", true)
        setT("WaterOn", true)
        setT("FloorOn", true)
        setT("SolidSkyOn", true)
        reapplyPotato()
        notify("FPS", "Ultra potato on. Big maps finish converting over a few seconds.", 5)
    end })

    PG:AddButton({ Text = "Restore everything", Func = function()
        for _, n in ipairs({ "PotatoOn", "TerrOn", "WaterOn", "FloorOn", "SolidSkyOn" }) do setT(n, false) end
        notify("FPS", "Graphics restored.", 3)
    end })

    -- ---------------------------------------------------------
    -- CLEANUP
    -- ---------------------------------------------------------
    Library:OnUnload(function()
        pcall(floorStop)
        pcall(skyRestore)
        pcall(function()
            local T = Workspace:FindFirstChildOfClass("Terrain")
            if T then
                for m, c in pairs(WC.terr) do pcall(function() T:SetMaterialColor(m, c) end) end
                if WC.water then for k, v in pairs(WC.water) do pcall(function() T[k] = v end) end end
            end
        end)
    end)
end)()

-- =============================================================
-- HOOKS: silent aim + kick block (one namecall hook)
-- =============================================================
local hooked = false
do
    local ok = pcall(function()
        assert(hookmetamethod and getnamecallmethod and checkcaller)
        local old
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            local method = getnamecallmethod()

            if method == "Kick" then
                if self == LocalPlayer and Toggles.AntiKick and Toggles.AntiKick.Value then return end
            elseif Silent.pos and not checkcaller() then
                local needClick = Toggles.SilentNeedClick and Toggles.SilentNeedClick.Value
                if (not needClick or Mouse1Down) then
                    if method == "Raycast" and self == Workspace then
                        local a = table.pack(...)
                        local origin, dir = a[1], a[2]
                        if typeof(origin) == "Vector3" and typeof(dir) == "Vector3"
                            and math.random(1, 100) <= Options.SilentHC.Value then
                            a[2] = (Silent.pos - origin).Unit * dir.Magnitude
                            return old(self, table.unpack(a, 1, a.n))
                        end
                    elseif (method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRay" or method == "FindPartOnRayWithWhitelist")
                        and self == Workspace then
                        local a = table.pack(...)
                        local ray = a[1]
                        if typeof(ray) == "Ray" and math.random(1, 100) <= Options.SilentHC.Value then
                            a[1] = Ray.new(ray.Origin, (Silent.pos - ray.Origin).Unit * ray.Direction.Magnitude)
                            return old(self, table.unpack(a, 1, a.n))
                        end
                    elseif (method == "ScreenPointToRay" or method == "ViewportPointToRay")
                        and self == Workspace.CurrentCamera and Toggles.SilentCamRays.Value then
                        local r = old(self, ...)
                        if math.random(1, 100) <= Options.SilentHC.Value then
                            return Ray.new(r.Origin, (Silent.pos - r.Origin).Unit)
                        end
                        return r
                    end
                end
            end
            return old(self, ...)
        end))
        Hub.Cleanup.hook = function() pcall(function() hookmetamethod(game, "__namecall", old) end) end
    end)
    hooked = ok
    if not ok then notify("Silent aim", "Executor lacks hookmetamethod / checkcaller. Silent aim disabled.", 6) end
end

-- basic log hygiene
task.spawn(function()
    if not (getconnections and Toggles.SilenceLogs and Toggles.SilenceLogs.Value) then return end
    pcall(function()
        for _, c in ipairs(getconnections(ScriptContext.Error)) do c:Disable() end
        for _, c in ipairs(getconnections(LogService.MessageOut)) do c:Disable() end
    end)
end)

-- =============================================================
-- INPUT TRACKING
-- =============================================================
connect(UserInputService.InputBegan, function(i, gp)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then Mouse1Down = true end
end)
connect(UserInputService.InputEnded, function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then Mouse1Down = false end
end)

-- =============================================================
-- MAIN LOOPS
-- =============================================================
connect(RunService.RenderStepped, function(dt)
    if Hub.Unloaded then return end
    Camera = Workspace.CurrentCamera
    if not Camera then return end

    RBHue = (RBHue + Options.ESPRBSpeed.Value / 1000) % 1

    pcall(freecamStep, dt)
    pcall(feedbackStep)
    pcall(updateSilentTarget)
    pcall(runAimbot)
    pcall(runTrigger)
    pcall(updateFOVDrawings)
    pcall(updateCrosshair)

    for p in pairs(ESPObjects) do
        local ok = pcall(updateESP, p)
        if not ok and ESPObjects[p] then hideESP(ESPObjects[p]) end
    end
end)

connect(RunService.Heartbeat, function(dt)
    if Hub.Unloaded then return end
    pcall(movementStep, dt)
    pcall(worldStep)
    pcall(customStep, dt)
    pcall(utilStep, dt)
    pcall(skinLoop)
    pcall(infoStep, dt)
end)

-- =============================================================
-- UNLOAD
-- =============================================================
local function unload()
    if Hub.Unloaded then return end
    Hub.Unloaded = true
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    for p in pairs(ESPObjects) do removeESP(p) end
    for o in pairs(Hub.Drawings) do pcall(function() o:Remove() end) end
    if Hub.Cleanup.hook then Hub.Cleanup.hook() end
    if Hub.Cleanup.extra then pcall(Hub.Cleanup.extra) end
    for k, v in pairs(OrigLight) do pcall(function() Lighting[k] = v end) end
    for o, e in pairs(StoredPost) do if o.Parent then o.Enabled = e end end
    if CC then pcall(function() CC:Destroy() end) end
    local _, _, hrp = localParts()
    local cg = hrp and hrp:FindFirstChild("CustomGravity")
    if cg and GravOrig then cg.Force = GravOrig end
    for w in pairs(Skin.backup) do revertSwap(w) end
    pcall(function() Camera.FieldOfView = 70 end)
end

Library:OnUnload(unload)
if getgenv then getgenv().VelvetRivals = { Unload = function() pcall(function() Library:Unload() end) end } end

-- =============================================================
-- CONFIG
-- =============================================================
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKB", "DataVal", "AvatarName", "CatalogID" })
SaveManager:SetFolder("Velvet")
SaveManager:SetSubFolder("Rivals")
SaveManager:BuildConfigSection(Tabs.Settings)
SaveManager:LoadAutoloadConfig()

notify("Velvet", "Loaded. RightShift toggles the menu.", 5)
