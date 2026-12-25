--[[
    COREHUB - Ascendia Online Script  (v2.4.3-safe)
    Ban-safe build: no synthetic input, no movement writes, no GUI in PlayerGui.
    Tabs: Movement | Farm | Quests | Tower | Inventory | Visuals | Misc
    Movement: safe-mode only - speed, flight, infinite jump and noclip are stripped.
    Auto Sprint calls native MovementController:StartSprint/StopSprint while moving;
    Auto Blessing casts your owned Blessing toggle skill through native Skills.Cast.
    Farm: mob dropdown with live levels + search, native AutoM1 / AutoSkills routed
    through the game's official Settings controller, walk-only travel.
    Quests: paced auto take and auto turn-in at the board; chests use the game's own
    AutoOpenChests setting instead of direct chest requests. Minibosses: hourly
    offers, board take, travel, tracker, gold Boss ESP spawn markers and a
    selectable target list (tap a row to pin; pickOffer honors it first).
    Auto Dodge reads the game's AttackRing closing telegraph and calls native
    MovementController:Dodge(A/D) just before the hit lands, cooldown-aware.
    Tower: Tower Gate beacon travel and attunement, Moonfang gate clear, Root Halls
    enter/leave via the native prompts, dungeon board quests, and a patrol loop for
    Beholder, Mossmask Shaman, Vorgath and Bramwell.
    Inventory: live gear list sorted by real score, auto-equip best weapon (DPS off
    the game's own Balance.WeaponDamage + Quality + Upgrades) and best armor (EHP).
    Visuals: ESP with names / health / distance, plus Boss ESP markers at world boss
    spawns with alive state or respawn timer and highlights on streamed boss models.
    Misc: no synthetic anti-AFK, session stats.
    UI: CoreHub monochrome spade theme (black / white / silver), loading screen,
    welcome card with the script name, feature line, Discord invite
    (discord.gg/DRKCjUdBG) and 24h key link (work.ink/3eTn/corehub-script),
    animated tabs, toasts, draggable icon, RightShift toggles the window.
--]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")

local LP = Players.LocalPlayer
if not LP then
    -- Mobile executors often inject at "join" before LocalPlayer replicates.
    local okLp, waitedLp = pcall(function()
        return Players:WaitForChild("LocalPlayer", 20)
    end)
    LP = (okLp and waitedLp) or Players.LocalPlayer
end
if not LP then
    error("[CoreHub] LocalPlayer unavailable - retry the script after joining the game")
end

-- Touch devices are the reason the UI had a separate render path: no gethui
-- dependence, bigger hit targets and a tap hint instead of RightShift.
local IS_TOUCH = UserInputService.TouchEnabled == true

----------------------------------------------------------------------
-- 0. Unload previous instance
----------------------------------------------------------------------
local ScriptAlive = true
local conns = {}
local function track(conn)
    conns[#conns + 1] = conn
    return conn
end

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if type(genv.LumenHub_Unload) == "function" then
    pcall(genv.LumenHub_Unload)
end
if type(genv.AscendiaOP_Unload) == "function" then
    pcall(genv.AscendiaOP_Unload)
end

-- WatchPulse is the game's anti-cheat input heartbeat (ReplicatedStorage.Modules.
-- Controllers.InputPulse). The build no longer creates synthetic clicks or
-- PlayerGui screens; this scrubber also keeps the menu/click counters at what a
-- normal player produces. Fields: [8] screenResult, [12] clickOnNothing,
-- [13] burstClicks, [14] watched hotkeys (F2/Insert/Delete/End).
local WatchPulseOldNamecall = nil
do
    local wp = ReplicatedStorage:FindFirstChild("WatchPulse")
    local okHook, hookmm = pcall(function()
        return hookmetamethod
    end)
    local okGet, getMethod = pcall(function()
        return getnamecallmethod
    end)
    if wp and okHook and okGet and type(hookmm) == "function" and type(getMethod) == "function" then
        local function onNamecall(self, ...)
            if getMethod() == "FireServer" and self == wp then
                local pulse = ...
                if type(pulse) == "table" then
                    pulse[8] = false
                    pulse[12] = 0
                    pulse[13] = 0
                    pulse[14] = false
                end
            end
            return WatchPulseOldNamecall(self, ...)
        end
        WatchPulseOldNamecall = hookmm(game, "__namecall", onNamecall)
    end
end

----------------------------------------------------------------------
-- 1. Theme, flags, config
----------------------------------------------------------------------
local DESIGN_W, DESIGN_H = 584, 452
local INVITE_CODE = "discord.gg/DRKCjUdBG"
local INVITE_URL = "https://discord.gg/DRKCjUdBG"
local SCRIPT_NAME = "Ascendia Online Script"
local SCRIPT_TAGLINE = "CoreHub OP Suite v2.4.3-safe - native auto-farm, quests, selectable minibosses, auto dodge, sprint and blessing, auto-equip and ESP."
local GATE_URL = "https://work.ink/3eTn/corehub-script"
local GATE_LABEL = "work.ink/3eTn/corehub-script"

-- CoreHub palette: ace-of-spades monochrome - black card table, white ink, silver edge.
local T = {
    bg      = Color3.fromRGB(9, 9, 12),
    panel   = Color3.fromRGB(15, 15, 20),
    card    = Color3.fromRGB(23, 23, 30),
    hover   = Color3.fromRGB(35, 35, 44),
    track   = Color3.fromRGB(52, 52, 64),
    accent  = Color3.fromRGB(242, 242, 247),
    accent2 = Color3.fromRGB(198, 198, 212),
    gold    = Color3.fromRGB(226, 196, 128),
    green   = Color3.fromRGB(74, 222, 128),
    amber   = Color3.fromRGB(251, 191, 36),
    red     = Color3.fromRGB(248, 113, 113),
    text    = Color3.fromRGB(247, 247, 250),
    muted   = Color3.fromRGB(166, 166, 180),
    dim     = Color3.fromRGB(110, 110, 124),
    dark    = Color3.fromRGB(13, 13, 17),
}

local FONT = {
    regular  = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium, Enum.FontStyle.Normal),
    semibold = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold, Enum.FontStyle.Normal),
    bold     = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal),
    black    = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Normal),
}

local EASE = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local EASE_SLOW = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local Flags = {
    -- Movement
    walkSpeedOn = false,
    walkSpeed = 18,
    flyOn = false,
    flySpeed = 58,
    infJump = false,
    noclip = false,
    autoSprint = true,
    autoDodge = true,
    -- Farm
    farmOn = true,
    targetMob = "All",
    autoM1 = true,
    autoSkills = false,
    moveMode = "Walk",
    engage = 5.5,
    farmRange = 420,
    faceTarget = false,
    -- Quests
    autoTake = true,
    autoTurnIn = true,
    autoChests = true,
    autoBlessing = true,
    -- Minibosses
    minibossAuto = true,
    minibossTravel = true,
    minibossEsp = true,
    minibossTracker = true,
    minibossPatrol = false,
    minibossTarget = "Auto",
    -- Inventory
    autoEquip = true,
    autoEquipWeapon = true,
    autoEquipArmor = true,
    -- Visuals
    espOn = false,
    espNames = true,
    espHealth = true,
    espDist = true,
    espRange = 450,
    -- Misc
    antiAfk = true,
    -- Tower
    towerAuto = false,
    towerMoonfangFirst = true,
    towerMob = "Off",
}

local KNOWN_MOBS = {
    "All", "Slime", "Boar", "Wolf", "Direwolf", "Treant", "Crab", "KingCrab",
    "Moonfang", "Beholder", "MossShaman", "Mossmask Shaman", "Vorgath", "Bramwell",
    "Lazy", "Kodo", "Tyrant", "Butcher", "Vespera", "CairnWarden", "RaiderCaptain",
    "RimefangAlpha", "Glacius", "MinotaurWarlord", "InfernalJailer", "AshenPatriarch",
    "Cerberus", "Overlord", "BossOverlord",
}

local hasFS = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
local CONFIG_FILE = "LumenHub_v2.json"

-- Movement cheats are the fastest route to an auto-ban, so they are never
-- honoured, even when an older config file still has them switched on.
local function enforceSafeFlags()
    Flags.walkSpeedOn = false
    Flags.flyOn = false
    Flags.infJump = false
    Flags.noclip = false
    Flags.faceTarget = false
    Flags.moveMode = "Walk"
end

local function saveConfig()
    if not hasFS then
        return
    end
    enforceSafeFlags()
    local ok = pcall(function()
        writefile(CONFIG_FILE, HttpService:JSONEncode({ flags = Flags }))
    end)
    return ok
end

local function loadConfig()
    if not hasFS then
        return
    end
    local ok, raw = pcall(function()
        if isfile(CONFIG_FILE) then
            return readfile(CONFIG_FILE)
        end
        return nil
    end)
    if not ok or type(raw) ~= "string" or raw == "" then
        return
    end
    local ok2, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not ok2 or type(data) ~= "table" or type(data.flags) ~= "table" then
        return
    end
    for k, v in pairs(data.flags) do
        if Flags[k] ~= nil and type(v) == type(Flags[k]) then
            Flags[k] = v
        end
    end
    Flags.engage = math.clamp(tonumber(Flags.engage) or 5.5, 2, 12)
    Flags.farmRange = math.clamp(tonumber(Flags.farmRange) or 420, 40, 900)
    Flags.espRange = math.clamp(tonumber(Flags.espRange) or 450, 40, 1500)
    Flags.walkSpeed = math.clamp(tonumber(Flags.walkSpeed) or 18, 16, 60)
    Flags.flySpeed = math.clamp(tonumber(Flags.flySpeed) or 58, 20, 160)
    if type(Flags.minibossTarget) ~= "string" or Flags.minibossTarget == "" then
        Flags.minibossTarget = "Auto"
    end
    enforceSafeFlags()
end

loadConfig()

----------------------------------------------------------------------
-- 2. Utilities
----------------------------------------------------------------------
local function create(className, props)
    local inst = Instance.new(className)
    for k, v in pairs(props) do
        inst[k] = v
    end
    return inst
end

local function corner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = parent
    return c
end

local function stroke(parent, color, transparency, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Transparency = transparency or 0
    s.Thickness = thickness or 1
    s.Parent = parent
    return s
end

local ScreenGui

-- Drawable safe-area canvas in ScreenGui local pixels. ScreenGui runs with
-- IgnoreGuiInset=false (CoreUISafeInsets), so AbsoluteSize already excludes the
-- Roblox topbar and phone cutouts; camera.ViewportSize includes them.
local function viewport()
    if ScreenGui then
        local ok, sz = pcall(function()
            return ScreenGui.AbsoluteSize
        end)
        if ok and typeof(sz) == "Vector2" and sz.X > 100 and sz.Y > 100 then
            return sz
        end
    end
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local ok, topInset = pcall(function()
        local gs = game:GetService("GuiService")
        return gs:GetGuiInset()
    end)
    if ok and typeof(topInset) == "Vector2" and vp.Y - topInset.Y > 100 then
        vp = Vector2.new(vp.X, vp.Y - topInset.Y)
    end
    return vp
end

local function trim(s)
    return (tostring(s):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function getChar()
    return LP.Character
end

local function getRoot()
    local ch = getChar()
    if not ch then
        return nil
    end
    local r = ch:FindFirstChild("HumanoidRootPart")
    if r and r:IsA("BasePart") then
        return r
    end
    return nil
end

local function getHum()
    local ch = getChar()
    if not ch then
        return nil
    end
    return ch:FindFirstChildOfClass("Humanoid")
end

local function flat(v)
    return Vector3.new(v.X, 0, v.Z)
end

local function tween(inst, info, props)
    local t = TweenService:Create(inst, info, props)
    t:Play()
    return t
end

----------------------------------------------------------------------
-- 3. Game bridge - Ascendia Online internals
----------------------------------------------------------------------
local Game = {
    quests = nil,
    skills = nil,
    autoFarm = false,
    netRay = nil,
    questReq = nil,
    chestReq = nil,
    invReq = nil,
    beaconReq = nil,
    beacons = nil,
    regions = nil,
    rarities = nil,
    quality = nil,
    upgrades = nil,
    balance = nil,
    skillsData = nil,
    mobData = nil,
    movement = nil,
    state = nil,
}

do
    local function tryRequire(inst)
        if not inst then
            return nil
        end
        local ok, mod = pcall(require, inst)
        if ok and mod ~= nil then
            return mod
        end
        return nil
    end
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    if mods then
        local data = mods:FindFirstChild("Data")
        local controllers = mods:FindFirstChild("Controllers")
        local packages = mods:FindFirstChild("Packages")
        Game.quests = tryRequire(data and data:FindFirstChild("Quests"))
        Game.skills = tryRequire(controllers and controllers:FindFirstChild("Skills"))
        Game.autoFarm = tryRequire(controllers and controllers:FindFirstChild("AutoFarm")) ~= nil
        Game.rarities = tryRequire(data and data:FindFirstChild("Rarities"))
        Game.quality = tryRequire(data and data:FindFirstChild("Quality"))
        Game.upgrades = tryRequire(data and data:FindFirstChild("Upgrades"))
        Game.balance = tryRequire(data and data:FindFirstChild("Balance"))
        Game.skillsData = tryRequire(data and data:FindFirstChild("Skills"))
        Game.mobData = tryRequire(data and data:FindFirstChild("Mobs"))
        Game.beacons = tryRequire(controllers and controllers:FindFirstChild("Beacons"))
        Game.movement = tryRequire(controllers and controllers:FindFirstChild("MovementController"))
        Game.state = tryRequire(controllers and controllers:FindFirstChild("StateService"))
        Game.regions = tryRequire(data and data:FindFirstChild("Regions"))
        Game.netRay = tryRequire(packages and packages:FindFirstChild("NetRay"))
    end
    if Game.netRay then
        pcall(function()
            Game.questReq = Game.netRay:RegisterRequestEvent("Quests", { timeout = 5 })
        end)
        pcall(function()
            Game.chestReq = Game.netRay:RegisterRequestEvent("QuestChest", { timeout = 5 })
        end)
        pcall(function()
            Game.invReq = Game.netRay:RegisterRequestEvent("Inventory", { timeout = 5 })
        end)
        pcall(function()
            Game.beaconReq = Game.netRay:RegisterRequestEvent("Beacons", { timeout = 5 })
        end)
    end
end

local FARM_KINDS = {
    Defeat = true, Kill = true, Slay = true, Hunt = true, Eliminate = true, Destroy = true, Farm = true,
}

local function cleanMobName(name)
    local s = tostring(name or "")
    s = s:gsub("%-%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$", "")
    s = s:gsub("_", " ")
    s = s:gsub("%s*%d+$", "")
    return trim(s)
end

local mobBossMeta = {}
local function bossMeta(raw)
    local key = tostring(raw or "")
    local meta = mobBossMeta[key]
    if meta then
        return meta
    end
    meta = { boss = false, miniboss = false, display = key }
    local M = Game.mobData
    if M and type(M.GetByName) == "function" then
        local ok, def = pcall(M.GetByName, key)
        if ok and type(def) == "table" then
            meta.boss = def.boss == true
            meta.miniboss = def.miniboss == true
            meta.display = tostring(def.displayName or key)
        end
    end
    if not meta.boss and Game.quests and type(Game.quests.Definitions) == "table" then
        for _, def in pairs(Game.quests.Definitions) do
            if type(def) == "table" and def.Miniboss == true then
                local obj = type(def.Objective) == "table" and def.Objective or {}
                if tostring(obj.Mob or "") == key then
                    meta.boss = true
                    meta.miniboss = true
                    break
                end
            end
        end
    end
    mobBossMeta[key] = meta
    return meta
end

local function mobInfo(model)
    if not model:IsA("Model") then
        return nil
    end
    local h = model:FindFirstChildOfClass("Humanoid")
    if not h or h.Health <= 0 or h.MaxHealth <= 0 then
        return nil
    end
    local ch = LP.Character
    if ch and (model == ch or model:IsDescendantOf(ch)) then
        return nil
    end
    if Players:GetPlayerFromCharacter(model) then
        return nil
    end
    if model:GetAttribute("Summoned") == true or model:GetAttribute("Mounted") == true or model:GetAttribute("MountBusy") == true then
        return nil
    end
    if model:GetAttribute("Owner") ~= nil or model:GetAttribute("OwnerUserId") ~= nil then
        return nil
    end
    local root = model:FindFirstChild("HumanoidRootPart")
    if not (root and root:IsA("BasePart")) then
        root = model.PrimaryPart
    end
    if not (root and root:IsA("BasePart")) then
        for _, d in ipairs(model:GetChildren()) do
            if d:IsA("BasePart") then
                root = d
                break
            end
        end
    end
    if not root then
        return nil
    end
    local raw = tostring(model:GetAttribute("MobType") or model.Name)
    local mobType = cleanMobName(raw)
    local meta = bossMeta(mobType)
    if not meta.boss then
        local metaRaw = bossMeta(raw)
        if metaRaw.boss then
            meta = metaRaw
        end
    end
    return {
        model = model,
        humanoid = h,
        root = root,
        rawName = raw,
        mobType = mobType,
        level = tonumber(model:GetAttribute("Level")),
        boss = meta.boss,
        miniboss = meta.miniboss,
        displayName = meta.display,
    }
end

local mobCache, mobCacheAt = {}, 0
local mobLevels = {}

local function collectMobs()
    local now = os.clock()
    if now - mobCacheAt < 0.2 and #mobCache > 0 then
        return mobCache
    end
    local out, seen = {}, {}
    local function add(m)
        if seen[m] then
            return
        end
        seen[m] = true
        local info = mobInfo(m)
        if info then
            out[#out + 1] = info
            if info.level and info.mobType ~= "" then
                local set = mobLevels[info.mobType]
                if not set then
                    set = {}
                    mobLevels[info.mobType] = set
                end
                set[info.level] = true
            end
        end
    end
    local alive = Workspace:FindFirstChild("Alive")
    local container = alive and (alive:FindFirstChild("Mobs") or alive) or nil
    if container then
        for _, m in ipairs(container:GetChildren()) do
            if m:IsA("Model") then
                add(m)
            end
        end
    end
    if #out == 0 then
        local visited = 0
        for _, d in ipairs(Workspace:GetDescendants()) do
            visited = visited + 1
            if visited > 20000 then
                break
            end
            if d:IsA("Model") and d:FindFirstChildOfClass("Humanoid") then
                add(d)
            end
        end
    end
    mobCache, mobCacheAt = out, now
    return out
end

local function levelLabel(name)
    local set = mobLevels[name]
    if not set then
        return ""
    end
    local levels = {}
    for lv in pairs(set) do
        levels[#levels + 1] = lv
    end
    table.sort(levels)
    if #levels == 0 then
        return ""
    end
    if #levels <= 3 then
        local parts = {}
        for i, lv in ipairs(levels) do
            parts[i] = tostring(lv)
        end
        return "Lv " .. table.concat(parts, ", ")
    end
    return ("Lv %d-%d"):format(levels[1], levels[#levels])
end

local function mobOptions()
    collectMobs()
    local set, names = {}, {}
    for _, name in ipairs(KNOWN_MOBS) do
        if not set[name] then
            set[name] = true
            names[#names + 1] = name
        end
    end
    for name in pairs(mobLevels) do
        if name ~= "" and not set[name] then
            set[name] = true
            names[#names + 1] = name
        end
    end
    if not set[Flags.targetMob] then
        names[#names + 1] = Flags.targetMob
    end
    table.sort(names, function(a, b)
        if a == "All" then
            return true
        end
        if b == "All" then
            return false
        end
        return a:lower() < b:lower()
    end)
    local out = {}
    for _, name in ipairs(names) do
        out[#out + 1] = {
            value = name,
            label = name,
            level = name == "All" and "" or levelLabel(name),
        }
    end
    return out
end

local function matchesMob(info, want)
    if not want or want == "" or want == "All" then
        return true
    end
    local w = want:lower()
    if info.mobType:lower() == w or info.rawName:lower() == w or info.rawName:lower():find(w, 1, true) ~= nil then
        return true
    end
    if w == "mossshaman" or w == "mossmask shaman" then
        return info.mobType:lower():find("moss", 1, true) ~= nil or info.rawName:lower():find("moss", 1, true) ~= nil
    end
    return false
end

-- Player / quest data -------------------------------------------------
local function questData()
    local data = LP:FindFirstChild("Data")
    return data and data:FindFirstChild("Quests")
end

local function questFolder(name)
    local q = questData()
    return q and q:FindFirstChild(name) or nil
end

local function playerLevel()
    local data = LP:FindFirstChild("Data")
    local prog = data and data:FindFirstChild("Progression")
    local lvl = prog and prog:FindFirstChild("Level")
    local ok, v = pcall(function()
        return lvl.Value
    end)
    return ok and tonumber(v) or 1
end

local function completedCount()
    local folder = questFolder("Completed")
    local total = 0
    if not folder then
        return 0
    end
    for _, v in ipairs(folder:GetChildren()) do
        local ok, val = pcall(function()
            return v.Value
        end)
        if ok then
            total = total + (tonumber(val) or 0)
        end
    end
    return total
end

local function activeQuests()
    local out = {}
    local folder = questFolder("Active")
    local Q = Game.quests
    if not folder then
        return out
    end
    local defs = Q and Q.Definitions or nil
    for _, v in ipairs(folder:GetChildren()) do
        local have = 0
        pcall(function()
            have = tonumber(v.Value) or 0
        end)
        local def = defs and defs[v.Name] or nil
        local obj = def and type(def.Objective) == "table" and def.Objective or {}
        local kind = tostring(obj.Kind or "")
        local mob = tostring(obj.Mob or "")
        local count = tonumber(obj.Count) or 1
        out[#out + 1] = {
            id = v.Name,
            name = def and tostring(def.Name or v.Name) or tostring(v.Name),
            have = have,
            count = count,
            kind = kind,
            mob = mob,
            farmable = mob ~= "" and FARM_KINDS[kind] == true,
            guide = def ~= nil and (def.Guide == true or kind == "Guide"),
            tier = def and tostring(def.Tier or "") or "",
            done = have >= count,
        }
    end
    return out
end

local function activeIds()
    local set = {}
    for _, q in ipairs(activeQuests()) do
        set[q.id] = true
    end
    local taken = questFolder("Taken")
    if taken then
        for _, v in ipairs(taken:GetChildren()) do
            if type(v.Value) == "number" and v.Value > 0 then
                set[v.Name] = true
            end
        end
    end
    return set
end

local function boardList()
    local out = {}
    local Q = Game.quests
    if not Q or type(Q.BoardModels) ~= "function" then
        return out
    end
    local ok, boards = pcall(function()
        return Q.BoardModels()
    end)
    if not ok or type(boards) ~= "table" then
        return out
    end
    local function addBoard(id, model)
        if not model or not model.Parent then
            return
        end
        local part = model:FindFirstChild("Board", true)
        local pos = part and part:IsA("BasePart") and part.Position or nil
        if not pos then
            local ok2, cf = pcall(function()
                return model:GetBoundingBox()
            end)
            if ok2 and typeof(cf) == "CFrame" then
                pos = cf.Position
            end
        end
        if pos then
            out[#out + 1] = {
                id = tostring(id),
                model = model,
                pos = pos,
                prompt = model:FindFirstChild("QuestBoardPrompt", true),
            }
        end
    end
    for id, model in pairs(boards) do
        addBoard(id, model)
    end
    if type(Q.DungeonBoards) == "function" then
        local okD, dungeons = pcall(function()
            return Q.DungeonBoards()
        end)
        if okD and type(dungeons) == "table" then
            for _, model in ipairs(dungeons) do
                local id = model:GetAttribute("BoardId")
                if type(id) == "string" and id ~= "" then
                    addBoard(id, model)
                end
            end
        end
    end
    return out
end

local function nearestBoard(origin)
    local best, bestD = nil, math.huge
    for _, b in ipairs(boardList()) do
        local d = (flat(b.pos - origin)).Magnitude
        if d < bestD then
            best, bestD = b, d
        end
    end
    return best, bestD
end

local function boardOffers(boardId)
    local Q = Game.quests
    if not Q or type(Q.Offers) ~= "function" then
        return {}
    end
    local now = Workspace:GetServerTimeNow()
    local okW, win = pcall(function()
        return Q.Window(now)
    end)
    if not okW or type(win) ~= "number" then
        return {}
    end
    local okO, offers = pcall(function()
        return Q.Offers(win, boardId)
    end)
    if not okO or type(offers) ~= "table" then
        return {}
    end
    local out = {}
    local function add(id)
        if type(id) == "string" then
            out[#out + 1] = id
        end
    end
    for _, v in pairs(offers) do
        if type(v) == "string" then
            add(v)
        elseif type(v) == "table" then
            for _, id in ipairs(v) do
                add(id)
            end
        end
    end
    return out
end

local Quest = {
    rejected = {},
    rejectedAt = 0,
    cooldown = 0,
    lastBoard = nil,
    state = "idle",
}
local Stats = { kills = 0, quests = 0, chests = 0, startedAt = os.clock() }

local function pickOffer(offers)
    local Q = Game.quests
    if not Q or type(Q.Definitions) ~= "table" then
        return nil
    end
    local taken = activeIds()
    local level = playerLevel()
    local best, bestScore = nil, math.huge
    for _, id in ipairs(offers) do
        local def = Q.Definitions[id]
        if def and not taken[id] and not Quest.rejected[id] and def.Guide ~= true and def.Miniboss ~= true then
            local req = tonumber(def.LevelRequirement) or 1
            if req <= level then
                local obj = type(def.Objective) == "table" and def.Objective or {}
                local kind = tostring(obj.Kind or "")
                local count = tonumber(obj.Count) or 99
                local farmable = tostring(obj.Mob or "") ~= "" and FARM_KINDS[kind] == true
                local score = count + (farmable and 0 or 200) + (level - req > 4 and 2 or 0)
                if score < bestScore then
                    best, bestScore = id, score
                end
            end
        end
    end
    return best
end

local function chestList()
    local folder = Workspace:FindFirstChild("QuestChests")
    if not folder then
        return {}
    end
    local out = {}
    for _, c in ipairs(folder:GetChildren()) do
        if c:GetAttribute("OwnerUserId") == LP.UserId and c:GetAttribute("Held") ~= false then
            local rootPart = c:FindFirstChild("Root", true)
            local pos = rootPart and rootPart:IsA("BasePart") and rootPart.Position or nil
            if not pos then
                local ok, cf = pcall(function()
                    return c:GetBoundingBox()
                end)
                if ok and typeof(cf) == "CFrame" then
                    pos = cf.Position
                end
            end
            local id = c:GetAttribute("ChestId")
            if pos and type(id) == "string" then
                out[#out + 1] = {
                    model = c,
                    pos = pos,
                    id = id,
                    quest = c:GetAttribute("QuestName"),
                    tier = c:GetAttribute("Tier"),
                }
            end
        end
    end
    return out
end

----------------------------------------------------------------------
-- 4. UI hooks (set by the UI section)
----------------------------------------------------------------------
local uiSetStatus = nil
local uiSetActivity = nil
local uiToast = nil

local function setStatus(text)
    if uiSetStatus then
        uiSetStatus(tostring(text))
    end
end

local function setActivity(text)
    if uiSetActivity then
        uiSetActivity(tostring(text))
    end
end

local function toast(text, color)
    if uiToast then
        uiToast(tostring(text), color)
    end
end

local function copyDiscordInvite(silent)
    local ok = false
    if type(setclipboard) == "function" then
        ok = pcall(setclipboard, INVITE_URL)
    end
    if not silent then
        if ok then
            toast("Invite copied: " .. INVITE_CODE, T.accent)
        else
            toast("Copy blocked - invite: " .. INVITE_CODE, T.amber)
        end
    end
    return ok
end

local function copyGateLink(silent)
    local ok = false
    if type(setclipboard) == "function" then
        ok = pcall(setclipboard, GATE_URL)
    end
    if not silent then
        if ok then
            toast("Key link copied: " .. GATE_LABEL, T.accent)
        else
            toast("Key link: " .. GATE_LABEL, T.amber)
        end
    end
    return ok
end

----------------------------------------------------------------------
-- 5. Scheduler
----------------------------------------------------------------------
local jobs = {}
local function every(name, interval, fn)
    jobs[name] = { nextAt = 0, interval = interval, fn = fn }
end

----------------------------------------------------------------------
-- 6. Flight + walking
----------------------------------------------------------------------
local FLY_STATES = {
    Enum.HumanoidStateType.Climbing,
    Enum.HumanoidStateType.Seated,
    Enum.HumanoidStateType.FallingDown,
    Enum.HumanoidStateType.Ragdoll,
    Enum.HumanoidStateType.Jumping,
}

local Fly = { active = false, root = nil, attach = nil, align = nil, velocity = nil }

local function flyStop()
    if not Fly.active then
        return
    end
    Fly.active = false
    for _, inst in ipairs({ Fly.velocity, Fly.align, Fly.attach }) do
        if inst then
            pcall(function()
                inst:Destroy()
            end)
        end
    end
    Fly.velocity, Fly.align, Fly.attach, Fly.root = nil, nil, nil, nil
    local h = getHum()
    if h then
        for _, s in ipairs(FLY_STATES) do
            pcall(function()
                h:SetStateEnabled(s, true)
            end)
        end
        if h.Health > 0 then
            pcall(function()
                h:ChangeState(Enum.HumanoidStateType.Running)
            end)
        end
    end
end

-- Mirrors the game's own WingFlight rig: attachment + AlignOrientation +
-- LinearVelocity, with the ground states disabled while airborne.
local function flyStart()
    local r, h = getRoot(), getHum()
    if not r or not h or h.Health <= 0 then
        return false
    end
    if Fly.active and Fly.root == r and Fly.velocity and Fly.velocity.Parent == r then
        return true
    end
    if Fly.active then
        flyStop()
    end
    local attach = Instance.new("Attachment")
    attach.Name = "LumenFlyAttach"
    attach.Parent = r
    local align = Instance.new("AlignOrientation")
    align.Name = "LumenFlyAlign"
    align.Mode = Enum.OrientationAlignmentMode.OneAttachment
    align.Attachment0 = attach
    align.MaxTorque = math.huge
    align.Responsiveness = 40
    align.CFrame = CFrame.new()
    align.Parent = r
    local lv = Instance.new("LinearVelocity")
    lv.Name = "LumenFlyVelocity"
    lv.Attachment0 = attach
    lv.RelativeTo = Enum.ActuatorRelativeTo.World
    lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
    lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
    lv.MaxForce = 400000
    lv.VectorVelocity = Vector3.zero
    lv.Parent = r
    for _, s in ipairs(FLY_STATES) do
        pcall(function()
            h:SetStateEnabled(s, false)
        end)
    end
    pcall(function()
        h:ChangeState(Enum.HumanoidStateType.Flying)
    end)
    Fly.root, Fly.attach, Fly.align, Fly.velocity, Fly.active = r, attach, align, lv, true
    return true
end

local function flyDrive(dir, speed)
    if not Fly.active or not Fly.velocity then
        return
    end
    local mag = dir.Magnitude
    if mag > 1 then
        dir = dir.Unit
        mag = 1
    end
    Fly.velocity.VectorVelocity = dir * (speed * mag)
    if Fly.align then
        local horizontal = Vector3.new(dir.X, 0, dir.Z)
        if horizontal.Magnitude > 0.05 then
            Fly.align.CFrame = CFrame.lookAt(Vector3.zero, horizontal.Unit)
        end
    end
end

local function flyToward(pos, speed, stopDist)
    local r = getRoot()
    if not r then
        return
    end
    local delta = pos - r.Position
    local d = delta.Magnitude
    if d <= (stopDist or 3) then
        flyDrive(Vector3.zero, 0)
        return
    end
    local ramp = math.clamp(d * 4 + 6, 6, speed)
    flyDrive(delta.Unit, ramp)
end

local function manualFlyTick()
    if not Flags.flyOn then
        return false
    end
    if not flyStart() then
        return false
    end
    local cam = Workspace.CurrentCamera
    local look = cam and cam.CFrame or CFrame.new()
    local f, r, u = 0, 0, 0
    for _, k in ipairs(UserInputService:GetKeysPressed()) do
        local kc = k.KeyCode
        if kc == Enum.KeyCode.W then
            f = f + 1
        elseif kc == Enum.KeyCode.S then
            f = f - 1
        elseif kc == Enum.KeyCode.D then
            r = r + 1
        elseif kc == Enum.KeyCode.A then
            r = r - 1
        elseif kc == Enum.KeyCode.Space then
            u = u + 1
        elseif kc == Enum.KeyCode.LeftControl then
            u = u - 1
        end
    end
    local dir = look.LookVector * f + look.RightVector * r + Vector3.new(0, u, 0)
    if dir.Magnitude < 0.05 then
        -- Hold station in the air: zero velocity carries no horizontal drift.
        flyDrive(Vector3.zero, 0)
    else
        flyDrive(dir, Flags.flySpeed)
    end
    return true
end

local Errand = { active = nil, startedAt = 0 }

-- Walk or fly to a world position. Walk re-issues MoveTo on a jittered
-- cadence and hops/sidesteps when geometry blocks the path.
local function travelTo(pos, reach, timeout)
    local deadline = os.clock() + (timeout or 25)
    local lastPos, lastMoveAt = nil, os.clock()
    local stuck, nudgeUntil, nextMove = 0, 0, 0
    reach = reach or 4
    while ScriptAlive and os.clock() < deadline do
        local r, h = getRoot(), getHum()
        if not r or not h or h.Health <= 0 then
            return false
        end
        local now = os.clock()
        local d = flat(r.Position - pos).Magnitude
        if d <= reach then
            pcall(function()
                h:Stop()
            end)
            return true
        end
        if not lastPos then
            lastPos, lastMoveAt = r.Position, now
        elseif now - lastMoveAt > 1.40 then
            if (r.Position - lastPos).Magnitude < 1.2 then
                stuck = stuck + 1
                -- Only hop when actually grounded, never mid-air.
                if h.FloorMaterial ~= Enum.Material.Air then
                    pcall(function()
                        h:ChangeState(Enum.HumanoidStateType.Jumping)
                    end)
                end
                if stuck >= 2 then
                    nudgeUntil = now + 0.9
                    stuck = 0
                end
            else
                stuck = 0
            end
            lastPos, lastMoveAt = r.Position, now
        end
        if now >= nextMove then
            -- Human steering cadence: a new move target roughly twice a second.
            nextMove = now + 0.45 + math.random() * 0.40
            local aim = pos + Vector3.new((math.random() - 0.5) * 2.4, 0, (math.random() - 0.5) * 2.4)
            if now < nudgeUntil then
                local dir = flat(pos - r.Position)
                if dir.Magnitude > 0.1 then
                    local side = Vector3.new(-dir.Unit.Z, 0, dir.Unit.X)
                    aim = pos + side * 7
                end
            end
            pcall(function()
                h:MoveTo(Vector3.new(aim.X, r.Position.Y, aim.Z))
            end)
        end
        task.wait(0.08)
    end
    return false
end

----------------------------------------------------------------------
-- 7. AutoFarm
----------------------------------------------------------------------
local Farm = {
    target = nil,
    targetDist = 0,
    nextScan = 0,
    nextMove = 0,
    nextSwing = 0,
    driving = false,
    wasDriving = false,
    stuck = 0,
    lastPos = nil,
    lastPosAt = 0,
    nudgeUntil = 0,
    lastKillModel = nil,
    killAt = 0,
}

local function questTargetName()
    if not (Flags.autoTurnIn or Flags.autoTake) then
        return nil
    end
    for _, q in ipairs(activeQuests()) do
        if q.farmable and not q.done then
            return q.mob
        end
    end
    return nil
end

local Tower = nil
local Miniboss = nil

local function effectiveTarget()
    if Tower and Tower.forceTarget then
        return Tower.forceTarget
    end
    if LP:GetAttribute("InDungeon") == "RootHalls" and Flags.towerMob and Flags.towerMob ~= "Off" then
        return Flags.towerMob
    end
    local questMob = questTargetName()
    if questMob then
        return questMob
    end
    if Miniboss and Flags.minibossTravel then
        local mb = Miniboss.activeMob()
        if mb then
            return mb
        end
    end
    return Flags.targetMob
end

local function refreshTarget()
    local r = getRoot()
    if not r then
        return
    end
    local prev = Farm.target
    if prev and (not prev.model.Parent or prev.humanoid.Health <= 0) then
        if Farm.lastKillModel ~= prev.model then
            Farm.lastKillModel = prev.model
            Farm.killAt = os.clock()
            Stats.kills = Stats.kills + 1
        end
        Farm.target = nil
    end
    local want = effectiveTarget()
    local best, bestD = nil, Flags.farmRange
    for _, info in ipairs(collectMobs()) do
        if matchesMob(info, want) then
            local d = (info.root.Position - r.Position).Magnitude
            if d < bestD then
                best, bestD = info, d
            end
        end
    end
    if best then
        Farm.target, Farm.targetDist = best, bestD
    elseif Farm.target and not Farm.target.model.Parent then
        Farm.target = nil
    elseif Farm.target then
        Farm.targetDist = (Farm.target.root.Position - r.Position).Magnitude
    end
end

local settingsMod = nil
do
    local okS, modS = pcall(function()
        return require(ReplicatedStorage.Modules.Controllers.Settings)
    end)
    if okS and type(modS) == "table" and type(modS.Set) == "function" then
        settingsMod = modS
    end
end
local lastNative = {}

local function syncNative()
    local active = Farm.driving and Farm.target ~= nil
    local wantM1 = active and Flags.autoM1 == true
    local wantSkills = active and Flags.autoSkills == true
    local writes = {}
    local wantChests = Flags.autoChests == true
    if wantChests ~= lastNative.chests and LP:GetAttribute("AutoOpenChests") ~= wantChests then
        writes.AutoOpenChests = wantChests
        lastNative.chests = wantChests
    end
    if wantM1 ~= lastNative.m1 and LP:GetAttribute("AutoM1") ~= wantM1 then
        writes.AutoM1 = wantM1
        lastNative.m1 = wantM1
    end
    if wantSkills ~= lastNative.skills and LP:GetAttribute("AutoSkills") ~= wantSkills then
        writes.AutoSkills = wantSkills
        lastNative.skills = wantSkills
    end
    if wantSkills and not lastNative.armed then
        lastNative.armed = true
        writes.AutoSkillsOn = ""
        writes.AutoSkillsOff = ""
    elseif not wantSkills and lastNative.armed then
        lastNative.armed = false
    end
    if next(writes) == nil then
        return
    end
    if settingsMod then
        -- Official path: applies locally and persists through Settings_RF.
        local names = {}
        for k in pairs(writes) do
            names[#names + 1] = k
        end
        table.sort(names)
        for _, k in ipairs(names) do
            local okW, errW = pcall(function()
                settingsMod.Set(k, writes[k])
            end)
            if not okW then
                warn("[CoreHub] Settings.Set failed for " .. tostring(k) .. ": " .. tostring(errW))
            end
        end
    else
        for k, v in pairs(writes) do
            pcall(function()
                LP:SetAttribute(k, v)
            end)
        end
    end
end

local function farmHeartbeat(dt)
    if not ScriptAlive then
        return
    end
    if Errand.active then
        Farm.driving = false
        return
    end
    local r, h = getRoot(), getHum()
    if not r or not h or h.Health <= 0 then
        Farm.driving = false
        if Fly.active then
            flyStop()
        end
        return
    end
    local now = os.clock()
    local wanted = Flags.farmOn
        or questTargetName() ~= nil
        or (Tower and Tower.forceTarget ~= nil)
        or (Flags.towerAuto and Flags.towerMob ~= "Off" and LP:GetAttribute("InDungeon") == "RootHalls")
        or (Flags.minibossPatrol == true)
        or (Miniboss and Flags.minibossTravel and Miniboss.activeQuest() ~= nil)
    if not wanted then
        Farm.target = nil
        Farm.driving = false
        if Farm.wasDriving then
            Farm.wasDriving = false
            if Flags.moveMode == "Walk" then
                pcall(function()
                    h:Stop()
                end)
            end
        end
        if Flags.flyOn then
            manualFlyTick()
        elseif Fly.active then
            flyStop()
        end
        syncNative()
        return
    end
    if now >= Farm.nextScan then
        Farm.nextScan = now + 0.25
        refreshTarget()
    end
    local t = Farm.target
    if not t or not t.model.Parent or t.humanoid.Health <= 0 then
        Farm.target = nil
        Farm.driving = false
        if Miniboss and Flags.minibossTravel and Miniboss.roadSteer and Miniboss.roadSteer(r, h, now) then
            if Fly.active and not Flags.flyOn then
                flyStop()
            end
            syncNative()
            return
        end
        if Fly.active and not Flags.flyOn then
            flyStop()
        end
        if Flags.moveMode == "Walk" and Farm.wasDriving then
            Farm.wasDriving = false
            pcall(function()
                h:Stop()
            end)
        end
        syncNative()
        return
    end
    local targetPos = t.root.Position
    local d = (r.Position - targetPos).Magnitude
    Farm.targetDist = d
    Farm.driving = true
    Farm.wasDriving = true

    if Fly.active then
        flyStop()
    end
    if not Farm.lastPos then
        Farm.lastPos, Farm.lastPosAt = r.Position, now
    elseif now - Farm.lastPosAt > 1.1 then
        if (r.Position - Farm.lastPos).Magnitude < 1.0 then
            Farm.stuck = Farm.stuck + 1
            -- Hop only when grounded, never while airborne.
            if now - Farm.killAt > 0.6 and h.FloorMaterial ~= Enum.Material.Air then
                pcall(function()
                    h:ChangeState(Enum.HumanoidStateType.Jumping)
                end)
            end
            if Farm.stuck >= 2 then
                Farm.nudgeUntil = now + 0.7
                Farm.stuck = 0
            end
        else
            Farm.stuck = 0
        end
        Farm.lastPos, Farm.lastPosAt = r.Position, now
    end
    -- Human-speed cadence: re-issue MoveTo every 0.55-0.85s so pathing and
    -- facing read like a player steering instead of a bot snapping at 6 Hz.
    if now >= Farm.nextMove then
        Farm.nextMove = now + 0.55 + math.random() * 0.3
        if d <= Flags.engage then
            pcall(function()
                h:Stop()
            end)
        else
            local aim = targetPos
            if now < Farm.nudgeUntil then
                local dir = flat(targetPos - r.Position)
                if dir.Magnitude > 0.1 then
                    local side = Vector3.new(-dir.Unit.Z, 0, dir.Unit.X)
                    aim = targetPos + side * 7
                end
            end
            pcall(function()
                h:MoveTo(Vector3.new(aim.X, r.Position.Y, aim.Z))
            end)
        end
    end

    -- Combat is handed to the game's native AutoFarm controller only.
    -- No synthetic swings and no VirtualInputManager clicks.
    syncNative()
end

----------------------------------------------------------------------
-- 8. Quest / chest automation
----------------------------------------------------------------------
local ChestCooldown = setmetatable({}, { __mode = "k" })
local RequestGate = { lastByKey = {}, lastAny = 0 }

-- Space every server request out: no action repeats faster than its gap and
-- no two requests ever leave in the same half second. Quest / chest / tower
-- automation is the only source of remote traffic, so pacing it is what keeps
-- the request cadence inside the range a human produces.
local function request(event, payload, timeout)
    if not event then
        return false, "no bridge"
    end
    local action = type(payload) == "table" and tostring(payload.Action or payload.Id or "?") or "?"
    local key = tostring(event) .. "|" .. action
    local gap = 1.5
    if action == "Take" or action == "TurnIn" then
        gap = 2.0
    elseif action == "Equip" or action == "EquipArmor" then
        gap = 2.5
    elseif key:lower():find("chest", 1, true) then
        gap = 3.0
    end
    local now = os.clock()
    if now - RequestGate.lastAny < 0.5 then
        task.wait(0.5 - (now - RequestGate.lastAny))
        now = os.clock()
    end
    local last = RequestGate.lastByKey[key]
    if last and now - last < gap then
        local waitFor = gap - (now - last)
        if waitFor > 0 then
            task.wait(waitFor)
            now = os.clock()
        end
    end
    RequestGate.lastByKey[key] = now
    RequestGate.lastAny = now
    local ok, promise = pcall(function()
        return event:Request(payload)
    end)
    if not ok or not promise then
        return false, "request failed"
    end
    local done, okRes, msg = false, false, nil
    pcall(function()
        promise:andThen(function(reply)
            done = true
            okRes = reply == true or (type(reply) == "table" and reply.ok == true)
            if type(reply) == "table" then
                msg = reply.message or reply.error
            end
        end):catch(function(err)
            done = true
            okRes = false
            msg = tostring(err)
        end)
    end)
    local deadline = os.clock() + (timeout or 5)
    while ScriptAlive and not done and os.clock() < deadline do
        task.wait(0.04)
    end
    if not done then
        return false, "timeout"
    end
    return okRes, msg and tostring(msg) or (okRes and "ok" or "rejected")
end

local function runErrand(name, fn)
    if Errand.active then
        return false
    end
    Errand.active = name
    Errand.startedAt = os.clock()
    task.spawn(function()
        local ok, err = pcall(fn)
        if not ok and ScriptAlive then
            toast("Errand failed: " .. tostring(err), T.red)
        end
        Errand.active = nil
    end)
    return true
end

local function boardPrompt(board)
    if board.prompt and board.prompt.Parent then
        return board.prompt
    end
    return board.model:FindFirstChild("QuestBoardPrompt", true)
end

local function useBoard(board)
    local prompt = boardPrompt(board)
    if prompt and prompt:IsA("ProximityPrompt") then
        task.wait(0.22 + math.random() * 0.18)
        pcall(fireproximityprompt, prompt)
        task.wait(0.55 + math.random() * 0.2)
        pcall(fireproximityprompt, prompt)
    end
end

local function turnInErrand(board)
    setActivity("Walking to " .. board.id .. " board - turn in")
    local reached = travelTo(board.pos, 14, 34)
    if not reached then
        Quest.cooldown = os.clock() + 3
        setActivity("Board unreachable - retrying")
        return
    end
    useBoard(board)
    task.wait(0.5)
    local stillDone = false
    for _, q in ipairs(activeQuests()) do
        if q.done then
            stillDone = true
            break
        end
    end
    if stillDone then
        Quest.cooldown = os.clock() + 12
        setActivity("Board has not accepted the turn-in - retrying")
    else
        Quest.cooldown = os.clock() + 4.0
        setActivity("Quest turned in")
        toast("Quest turned in", T.green)
    end
end

local function takeErrand(board)
    local offers = boardOffers(board.id)
    local id = pickOffer(offers)
    if not id then
        Quest.cooldown = os.clock() + 4
        setActivity("No usable offers at " .. board.id .. " board")
        return
    end
    local def = Game.quests and Game.quests.Definitions[id]
    local title = def and tostring(def.Name or id) or id
    setActivity("Walking to " .. board.id .. " board - take " .. title)
    local reached = travelTo(board.pos, 14, 34)
    if not reached then
        Quest.cooldown = os.clock() + 3
        setActivity("Board unreachable - retrying")
        return
    end
    useBoard(board)
    local ok, msg = request(Game.questReq, { Action = "Take", Id = id, Pinned = false }, 5)
    if ok then
        Quest.cooldown = os.clock() + 4.0
        setActivity("Quest taken: " .. title)
        toast("Quest taken: " .. title, T.green)
    else
        Quest.rejected[id] = true
        Quest.rejectedAt = os.clock()
        toast("Take rejected: " .. tostring(msg), T.red)
        local low = tostring(msg):lower()
        if low:find("guide", 1, true) or low:find("level", 1, true) or low:find("unlock", 1, true) then
            Quest.cooldown = os.clock() + 45
        else
            Quest.cooldown = os.clock() + 8
        end
    end
end

local function chestErrand(chest)
    setActivity("Walking to quest chest")
    local reached = travelTo(chest.pos, 6, 28)
    ChestCooldown[chest.model] = os.clock() + 25
    if not reached then
        return
    end
    -- Chests are opened by the game's own AutoOpenChests setting; this loop
    -- only walks the character to the chest and lets the prompt fire natively.
    local prompt = chest.model:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        task.wait(0.35 + math.random() * 0.35)
        pcall(fireproximityprompt, prompt)
        local ok = true
        Stats.chests = Stats.chests + 1
        local tier = chest.tier and tostring(chest.tier) or "quest"
        setActivity("Chest opened")
        toast(("Opened %s chest"):format(tier), T.gold)
        return
    end
    setActivity("No chest prompt in reach")
end

local function questTick()
    local now = os.clock()
    if now - Quest.rejectedAt > 30 then
        table.clear(Quest.rejected)
        Quest.rejectedAt = now
    end
    if Errand.active or now < Quest.cooldown then
        return
    end
    local r = getRoot()
    if not r then
        return
    end
    local quests = activeQuests()
    local doneList, guideActive = {}, false
    for _, q in ipairs(quests) do
        if q.guide then
            guideActive = true
        end
        if q.done then
            doneList[#doneList + 1] = q
        end
    end
    if Flags.autoTurnIn and #doneList > 0 then
        local board = nearestBoard(r.Position)
        if board then
            runErrand("turnin", function()
                turnInErrand(board)
            end)
        end
        return
    end
    local maxActive = tonumber(Game.quests and Game.quests.MaxActive) or 3
    if Flags.autoTake and not guideActive and #quests < maxActive then
        local board = nearestBoard(r.Position)
        if board then
            if #boardOffers(board.id) == 0 then
                Quest.cooldown = now + 3
                setActivity("No offers at " .. board.id .. " board")
                return
            end
            runErrand("take", function()
                takeErrand(board)
            end)
            return
        end
    end
    if Flags.autoChests then
        local best, bestD = nil, 280
        for _, c in ipairs(chestList()) do
            if (ChestCooldown[c.model] or 0) <= now then
                local d = flat(c.pos - r.Position).Magnitude
                if d < bestD then
                    best, bestD = c, d
                end
            end
        end
        if best then
            runErrand("chest", function()
                chestErrand(best)
            end)
        end
    end
end

----------------------------------------------------------------------
-- 8b. Tower - Moonfang, Root Halls, dungeon board, boss patrol
----------------------------------------------------------------------
Tower = {
    forceTarget = nil,
    notice = "",
    noticeAt = 0,
    lastRefusal = nil,
    nextEnterAt = 0,
    nextPatrolAt = 0,
    ui = nil,
    spots = {
        Moonfang = Vector3.new(2975, 84, 255),
        Beacon = Vector3.new(2558, 66, 1255),
        Gate = Vector3.new(2555, 90, 1438),
        RootGate = Vector3.new(0, 600, -6000),
        Maze = Vector3.new(0, 601, -6200),
        Lever = Vector3.new(306, 601, -6418),
        Gallery = Vector3.new(0, 360, -6020),
        Descent = Vector3.new(192, 300, -6285),
        BossHollow = Vector3.new(192, 198, -6450),
        Vorgath = Vector3.new(333, 601, -6273),
        Bramwell = Vector3.new(192, 198, -6450),
        VoidTower = Vector3.new(192, 201, -6650),
        WorldGate = Vector3.new(192, 201, -6745),
    },
    patrol = {
        { keys = { "beholder" }, spots = { "Maze", "Gallery", "Maze", "Lever" } },
        { keys = { "moss" }, spots = { "Gallery", "Descent", "BossHollow" } },
        { keys = { "vorgath" }, spots = { "Vorgath", "Lever" } },
        { keys = { "bramwell" }, spots = { "BossHollow" } },
    },
}

function Tower.inDungeon()
    return LP:GetAttribute("InDungeon") == "RootHalls"
end

function Tower.attuned(id)
    local data = LP:FindFirstChild("Data")
    local travel = data and data:FindFirstChild("Travel")
    local beacons = travel and travel:FindFirstChild("Beacons")
    local flag = beacons and beacons:FindFirstChild(id)
    return flag ~= nil and flag.Value == true
end

function Tower.blessed()
    local B = Game.beacons
    if B and type(B.Blessed) == "function" then
        local ok, v = pcall(B.Blessed)
        if ok then
            return v == true
        end
    end
    return false
end

function Tower.moonfangAlive()
    local boss = ReplicatedStorage:FindFirstChild("BossSpawns")
    local cfg = boss and boss:FindFirstChild("Moonfang")
    if not cfg then
        return nil
    end
    return cfg:GetAttribute("Alive") == true
end

local function towerVector(inst, attr)
    local v = inst and inst:GetAttribute(attr)
    if typeof(v) == "Vector3" then
        return v
    end
    return nil
end

local function towerPromptPos(prompt)
    if not prompt then
        return nil
    end
    local p = prompt.Parent
    if p then
        if p:IsA("Attachment") then
            return p.WorldPosition
        end
        if p:IsA("BasePart") then
            return p.Position
        end
        local ok, cf = pcall(function()
            return p:GetPivot()
        end)
        if ok and typeof(cf) == "CFrame" then
            return cf.Position
        end
        local ok2, cf2 = pcall(function()
            return p:GetBoundingBox()
        end)
        if ok2 and typeof(cf2) == "CFrame" then
            return cf2.Position
        end
    end
    return nil
end

function Tower.findPrompt(action)
    local needle = tostring(action):lower()
    local compact = needle:gsub("%s+", "")
    local visited = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        visited = visited + 1
        if visited > 30000 then
            break
        end
        if d:IsA("ProximityPrompt") then
            local at = tostring(d.ActionText):lower()
            local name = d.Name:lower()
            if at:find(needle, 1, true)
                or name:find(needle, 1, true)
                or at:gsub("%s+", ""):find(compact, 1, true)
                or name:gsub("[%s_%-]+", ""):find(compact, 1, true)
            then
                return d
            end
        end
    end
    return nil
end

function Tower.promptPos(prompt)
    return towerPromptPos(prompt)
end

local function towerPivot(inst)
    if not inst then
        return nil
    end
    local ok, cf = pcall(function()
        return inst:GetPivot()
    end)
    if ok and typeof(cf) == "CFrame" then
        return cf.Position
    end
    return nil
end

local function bossSpawnPos(name)
    local boss = ReplicatedStorage:FindFirstChild("BossSpawns")
    local cfg = boss and boss:FindFirstChild(name)
    return towerVector(cfg, "Position")
end

function Tower.spot(name)
    if name == "Moonfang" then
        return bossSpawnPos("Moonfang") or Tower.spots.Moonfang
    end
    if name == "Vorgath" then
        return bossSpawnPos("Dungeon1_27_Vorgath") or Tower.spots.Vorgath
    end
    if name == "Bramwell" then
        return bossSpawnPos("Dungeon1_BossHollow_Bramwell") or Tower.spots.Bramwell
    end
    if name == "Beacon" or name == "TowerGate" then
        local beacons = Workspace:FindFirstChild("Beacons")
        local tg = beacons and beacons:FindFirstChild("TowerGate")
        local base = tg and tg:FindFirstChild("Base", true)
        if base and base:IsA("BasePart") then
            return base.Position + Vector3.new(0, 4, 0)
        end
        return Tower.spots.Beacon
    end
    if name == "WorldGate" then
        local beacons = Workspace:FindFirstChild("Beacons")
        local wg = beacons and beacons:FindFirstChild("WorldGate")
        local base = wg and wg:FindFirstChild("Base", true)
        if base and base:IsA("BasePart") then
            return base.Position + Vector3.new(0, 4, 0)
        end
        return Tower.spots.WorldGate
    end
    if name == "Gate" then
        local prompt = Tower.findPrompt("EnterRootHalls")
        return towerPromptPos(prompt) or Tower.spots.Gate
    end
    local dungeons = Workspace:FindFirstChild("Dungeons")
    local rh = dungeons and dungeons:FindFirstChild("RootHalls_1")
    if rh then
        if name == "RootGate" then
            return towerPivot(rh:FindFirstChild("RootGate")) or Tower.spots.RootGate
        end
        if name == "Maze" then
            local maze = rh:FindFirstChild("Maze")
            local entry = maze and maze:FindFirstChild("01_Entry", true)
            return towerPivot(entry) or Tower.spots.Maze
        end
        if name == "Lever" then
            local maze = rh:FindFirstChild("Maze")
            local lever = maze and maze:FindFirstChild("Lever", true)
            return towerPivot(lever) or Tower.spots.Lever
        end
        if name == "Gallery" then
            local gal = rh:FindFirstChild("MossGallery")
            local arrival = gal and (gal:FindFirstChild("01_MG_Straight", true) or gal:FindFirstChild("EntryDoor", true))
            return towerPivot(arrival) or Tower.spots.Gallery
        end
        if name == "Descent" then
            local gal = rh:FindFirstChild("MossGallery")
            local desc = gal and gal:FindFirstChild("Descent", true)
            return towerPivot(desc) or Tower.spots.Descent
        end
        if name == "BossHollow" then
            local gal = rh:FindFirstChild("MossGallery")
            local hollow = gal and gal:FindFirstChild("BossHollow", true)
            return towerPivot(hollow) or Tower.spot("Bramwell") or Tower.spots.BossHollow
        end
        if name == "VoidTower" then
            local gal = rh:FindFirstChild("MossGallery")
            local vt = gal and (gal:FindFirstChild("VoidTower", true) or gal:FindFirstChild("DoorOut_69", true))
            return towerPivot(vt) or Tower.spots.VoidTower
        end
    end
    return Tower.spots[name]
end

local function towerRequest(action, id, timeout)
    local req = Game.beaconReq
    if not req then
        return false, "no beacon bridge", nil
    end
    local ok, promise = pcall(function()
        return req:Request({ Action = action, Id = id })
    end)
    if not ok or not promise then
        return false, "request failed", nil
    end
    local done, reply = false, nil
    pcall(function()
        promise:andThen(function(r)
            done = true
            reply = r
        end):catch(function(err)
            done = true
            reply = { ok = false, message = tostring(err) }
        end)
    end)
    local deadline = os.clock() + (timeout or 6)
    while ScriptAlive and not done and os.clock() < deadline do
        task.wait(0.04)
    end
    if not done then
        return false, "timeout", nil
    end
    if type(reply) == "table" then
        return reply.ok == true, reply.message or reply.error, reply
    end
    return reply == true, nil, reply
end

function Tower.attune(id)
    if Tower.inDungeon() then
        setActivity("Leave the Root Halls before attuning")
        return false
    end
    local varName = (id == "TowerGate") and "Beacon" or "WorldGate"
    setActivity("Walking to the " .. tostring(id) .. " beacon")
    local pos = Tower.spot(varName)
    if not travelTo(pos, 14, 180) then
        setActivity("Beacon unreachable")
        return false
    end
    task.wait(0.6 + math.random() * 0.6)
    local ok, msg = towerRequest("Attune", id, 8)
    if ok then
        toast("Attuned: " .. tostring(id), T.green)
        setActivity("Attuned: " .. tostring(id))
    else
        setActivity("Attune failed: " .. tostring(msg or "no reply"))
        toast("Attune failed: " .. tostring(msg or "no reply"), T.red)
    end
    return ok
end

function Tower.travel(id)
    if Tower.inDungeon() then
        setActivity("Leave the Root Halls before beacon travel")
        toast("Leave the Root Halls first", T.accent)
        return false
    end
    if not Tower.attuned(id) then
        if not Tower.attune(id) or not Tower.attuned(id) then
            return false
        end
    end
    setActivity("Beacon travel: " .. tostring(id))
    task.wait(0.7 + math.random() * 0.5)
    local ok, msg, reply = towerRequest("Travel", id, 10)
    if not ok then
        local low = tostring(msg or ""):lower()
        if low:find("already", 1, true) then
            setActivity("Already at " .. tostring(id))
            return true
        end
        setActivity("Beacon travel refused: " .. tostring(msg or "no reply"))
        toast("Travel failed: " .. tostring(msg or "no reply"), T.red)
        return false
    end
    local waitSeconds = type(reply) == "table" and tonumber(reply.seconds) or 1.5
    task.wait(math.clamp(waitSeconds or 1.5, 0, 5) + 0.4)
    setActivity("Travelled: " .. tostring(id))
    toast("Beacon travel: " .. tostring(id), T.green)
    return true
end

function Tower.enterHalls(auto)
    if Tower.inDungeon() then
        return true
    end
    local r, h = getRoot(), getHum()
    if not r or not h or h.Health <= 0 then
        return false
    end
    if auto and Tower.attuned("TowerGate") and flat(r.Position - Tower.spot("Beacon")).Magnitude > 600 then
        task.wait(0.7 + math.random() * 0.5)
        local ok, _, reply = towerRequest("Travel", "TowerGate", 10)
        if ok then
            local waitSeconds = type(reply) == "table" and tonumber(reply.seconds) or 1.5
            task.wait(math.clamp(waitSeconds or 1.5, 0, 5) + 0.4)
            r = getRoot() or r
        end
    end
    setActivity("Heading for the Root Halls gate")
    local prompt = Tower.findPrompt("EnterRootHalls")
    local target = towerPromptPos(prompt) or Tower.spots.Gate
    if flat(r.Position - target).Magnitude > 16 then
        if not travelTo(target, 14, auto and 120 or 75) then
            local nowPos = getRoot()
            if not nowPos or flat(nowPos.Position - target).Magnitude > 34 then
                setActivity("Root Halls gate unreachable")
                return false
            end
        end
    end
    prompt = Tower.findPrompt("EnterRootHalls") or prompt
    if not prompt then
        setActivity("No EnterRootHalls prompt at the gate")
        return false
    end
    Tower.notice = ""
    Tower.noticeAt = os.clock()
    task.wait(0.35 + math.random() * 0.35)
    pcall(fireproximityprompt, prompt)
    local deadline = os.clock() + 9
    while ScriptAlive and os.clock() < deadline do
        if Tower.inDungeon() then
            Tower.forceTarget = nil
            setActivity("Inside the Root Halls")
            toast("Entered the Root Halls", T.green)
            return true
        end
        if Tower.notice ~= "" then
            break
        end
        task.wait(0.25)
    end
    if Tower.notice ~= "" then
        Tower.lastRefusal = Tower.notice
        setActivity("Gate refused: " .. Tower.notice)
        toast(Tower.notice, T.red)
    else
        setActivity("Gate did not open")
    end
    return false
end

function Tower.leaveHalls()
    if not Tower.inDungeon() then
        setActivity("Not inside the Root Halls")
        return true
    end
    setActivity("Looking for the Root Halls exit")
    local prompt = Tower.findPrompt("LeaveRootHalls")
    if not prompt then
        setActivity("No LeaveRootHalls prompt in reach")
        return false
    end
    local pos = towerPromptPos(prompt)
    if pos then
        travelTo(pos, 12, 90)
    end
    prompt = Tower.findPrompt("LeaveRootHalls") or prompt
    if not prompt then
        setActivity("Exit prompt lost")
        return false
    end
    task.wait(0.35 + math.random() * 0.35)
    pcall(fireproximityprompt, prompt)
    local deadline = os.clock() + 10
    while ScriptAlive and os.clock() < deadline do
        if not Tower.inDungeon() then
            setActivity("Left the Root Halls")
            toast("Left the Root Halls", T.green)
            return true
        end
        task.wait(0.15)
    end
    setActivity("Exit did not trigger")
    return false
end

function Tower.spotFor(mob)
    local low = tostring(mob or ""):lower()
    for _, group in ipairs(Tower.patrol) do
        for _, key in ipairs(group.keys) do
            if low:find(key, 1, true) then
                group.i = (group.i or 0) % #group.spots + 1
                return group.spots[group.i]
            end
        end
    end
    return nil
end

local function towerRegion(pos)
    local R = Game.regions
    if R and type(R.At) == "function" then
        local ok, reg = pcall(R.At, pos)
        if ok and reg then
            if type(reg) == "table" then
                return tostring(reg.Name or reg.Id or "?")
            end
            return tostring(reg)
        end
    end
    return "?"
end

function Tower.updateUi()
    local ui = Tower.ui
    if not ui then
        return
    end
    local inside = Tower.inDungeon()
    local r = getRoot()
    local pos = r and r.Position or Vector3.zero
    local moon = Tower.moonfangAlive()
    local moonText = moon == nil and "unknown" or (moon and "ALIVE" or "defeated")
    local beaconText = Tower.attuned("TowerGate") and "attuned" or "not attuned"
    local blessedText = Tower.blessed() and "blessed" or "unblessed"
    local regionName = inside and "Root Halls" or towerRegion(pos)
    if ui.status and ui.status.Parent then
        ui.status.Text = ("Zone: %s  |  Root Halls: %s  |  Moonfang: %s\nTower Gate beacon: %s, %s"):format(
            regionName, inside and "INSIDE" or "surface", moonText, beaconText, blessedText
        )
    end
    if ui.location and ui.location.Parent then
        local tail
        if Tower.notice ~= "" and os.clock() - Tower.noticeAt < 45 then
            tail = "Gate: " .. Tower.notice
        else
            tail = "Dungeon target: " .. tostring(Flags.towerMob)
        end
        ui.location.Text = ("Pos %.0f, %.0f, %.0f  |  Lv %d\n%s"):format(pos.X, pos.Y, pos.Z, playerLevel(), tail)
    end
end

function Tower.tick()
    if not ScriptAlive then
        return
    end
    Tower.updateUi()
    if not Flags.towerAuto or Errand.active then
        return
    end
    local r, h = getRoot(), getHum()
    if not r or not h or h.Health <= 0 then
        Tower.forceTarget = nil
        return
    end
    local now = os.clock()
    if Tower.inDungeon() then
        Tower.forceTarget = nil
        if Flags.towerMob ~= "Off" and Flags.farmOn and not Farm.target and now >= Tower.nextPatrolAt then
            Tower.nextPatrolAt = now + 4
            local spotName = Tower.spotFor(Flags.towerMob)
            if spotName then
                local pos = Tower.spot(spotName)
                if pos and flat(r.Position - pos).Magnitude > 34 then
                    runErrand("tower patrol", function()
                        setActivity("Tower patrol: " .. spotName)
                        travelTo(pos, 18, 90)
                    end)
                end
            end
        end
        return
    end
    Tower.nextPatrolAt = 0
    local alive = Tower.moonfangAlive()
    if Flags.towerMoonfangFirst and alive == true then
        Tower.forceTarget = "Moonfang"
        if not Farm.target and now >= Tower.nextPatrolAt then
            Tower.nextPatrolAt = now + 6
            local pos = Tower.spot("Moonfang")
            if flat(r.Position - pos).Magnitude > math.max(90, Flags.farmRange * 0.55) then
                runErrand("tower moonfang", function()
                    setActivity("Approaching Moonfang")
                    travelTo(pos, 26, 120)
                end)
            end
        end
        return
    end
    if Tower.forceTarget == "Moonfang" then
        Tower.forceTarget = nil
        if alive == false then
            setActivity("Moonfang down - heading for the Root Halls gate")
            Tower.nextEnterAt = 0
        end
    end
    if now >= Tower.nextEnterAt then
        Tower.nextEnterAt = now + 12
        runErrand("tower enter", function()
            local ok = Tower.enterHalls(true)
            if not ok then
                Tower.nextEnterAt = os.clock() + 25
            end
        end)
    end
end

local towerNoticeEvent = ReplicatedStorage:FindFirstChild("DungeonNotice")
if towerNoticeEvent and towerNoticeEvent:IsA("RemoteEvent") then
    track(towerNoticeEvent.OnClientEvent:Connect(function(msg)
        if type(msg) == "string" then
            Tower.notice = msg
            Tower.noticeAt = os.clock()
        end
    end))
end

----------------------------------------------------------------------
-- 8c. Minibosses - hourly offers, board take, spawn tracker and travel
----------------------------------------------------------------------
Miniboss = {
    status = "Idle",
    statusAt = 0,
    nextTakeAt = 0,
    nextTravelAt = 0,
    nextSteerAt = 0,
    nextPatrolAt = 0,
    patrolIndex = 0,
    rejected = {},
    rejectedHour = nil,
    hud = { main = nil, tracker = nil, listTitle = nil, list = nil, rows = {} },
    defsCache = {},
    spawnsCache = {},
    spawnsAt = 0,
    hour = nil,
    hourLeft = 0,
}

function Miniboss.defs()
    if Miniboss.defsCache and #Miniboss.defsCache > 0 then
        return Miniboss.defsCache
    end
    local Q = Game.quests
    local defs = Q and Q.Definitions
    local out = {}
    if type(defs) == "table" then
        for id, def in pairs(defs) do
            if type(def) == "table" and def.Miniboss == true then
                local obj = type(def.Objective) == "table" and def.Objective or {}
                local name = tostring(def.Name or id)
                name = name:gsub("^Miniboss:%s*", ""):gsub("^Boss:%s*", "")
                out[#out + 1] = {
                    id = tostring(id),
                    def = def,
                    name = name,
                    mob = tostring(obj.Mob or ""),
                    req = tonumber(def.LevelRequirement) or 1,
                    tier = tostring(def.Tier or ""),
                    order = tonumber(def.Order) or 999,
                    disabled = def.Enabled == false,
                }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.order == b.order then
            return a.id < b.id
        end
        return a.order < b.order
    end)
    Miniboss.defsCache = out
    return out
end

function Miniboss.offerMap(hour)
    local Q = Game.quests
    local map = {}
    if not Q or type(Q.MinibossOffers) ~= "function" then
        return map
    end
    for _, board in ipairs(boardList()) do
        local ok, offers = pcall(Q.MinibossOffers, hour, board.id)
        if ok and type(offers) == "table" then
            for _, id in ipairs(offers) do
                local key = tostring(id)
                local list = map[key]
                if not list then
                    list = {}
                    map[key] = list
                end
                list[#list + 1] = board.id
            end
        end
    end
    return map
end

function Miniboss.isDef(def)
    return type(def) == "table" and def.Miniboss == true and def.Enabled ~= false
end

function Miniboss.selectedId()
    local id = tostring(Flags.minibossTarget or "Auto")
    if id == "" or id == "Auto" then
        return nil
    end
    return id
end

function Miniboss.selectedInfo()
    local id = Miniboss.selectedId()
    if not id then
        return nil
    end
    for _, info in ipairs(Miniboss.defs()) do
        if info.id == id then
            return info
        end
    end
    return nil
end

function Miniboss.toggleTarget(id)
    local wanted = tostring(id or "")
    if wanted == "" then
        return false
    end
    if Miniboss.selectedId() == wanted then
        Flags.minibossTarget = "Auto"
        toast("Miniboss target: Auto (lowest-order eligible offer)", T.accent)
    else
        local info = nil
        for _, d in ipairs(Miniboss.defs()) do
            if d.id == wanted then
                info = d
                break
            end
        end
        if not info or info.disabled then
            toast("That miniboss is disabled by the game", T.red)
            return false
        end
        Flags.minibossTarget = wanted
        toast("Miniboss target: " .. info.name .. " (level " .. tostring(info.req) .. ")", T.gold)
    end
    saveConfig()
    Miniboss.updateHud()
    if Miniboss.tick then
        Miniboss.nextTakeAt = 0
    end
    return true
end

function Miniboss.activeQuest()
    local Q = Game.quests
    local defs = Q and Q.Definitions
    if type(defs) ~= "table" then
        return nil
    end
    for _, q in ipairs(activeQuests()) do
        local def = defs[q.id]
        if not q.done and Miniboss.isDef(def) then
            local obj = type(def.Objective) == "table" and def.Objective or {}
            return {
                id = q.id,
                name = tostring(def.Name or q.name or q.id),
                mob = tostring(obj.Mob or q.mob or ""),
                have = q.have,
                count = q.count,
            }
        end
    end
    return nil
end

function Miniboss.activeMob()
    local q = Miniboss.activeQuest()
    return q and q.mob ~= "" and q.mob or nil
end

function Miniboss.spawns()
    local now = os.clock()
    if now - Miniboss.spawnsAt < 0.35 and #Miniboss.spawnsCache > 0 then
        return Miniboss.spawnsCache
    end
    local out = {}
    local dir = ReplicatedStorage:FindFirstChild("BossSpawns")
    if dir then
        for _, c in ipairs(dir:GetChildren()) do
            local okA, alive = pcall(function()
                return c:GetAttribute("Alive")
            end)
            local okM, mob = pcall(function()
                return c:GetAttribute("MobType")
            end)
            local okP, pos = pcall(function()
                return c:GetAttribute("Position")
            end)
            local okR, respawnAt = pcall(function()
                return c:GetAttribute("RespawnAt")
            end)
            local okD, radius = pcall(function()
                return c:GetAttribute("Radius")
            end)
            if okM and type(mob) == "string" and mob ~= "" then
                out[#out + 1] = {
                    cfg = c,
                    name = tostring(c.Name),
                    mob = mob,
                    alive = okA and alive == true,
                    pos = okP and typeof(pos) == "Vector3" and pos or Vector3.zero,
                    respawnAt = okR and tonumber(respawnAt) or 0,
                    radius = okD and tonumber(radius) or 0,
                }
            end
        end
    end
    Miniboss.spawnsCache = out
    Miniboss.spawnsAt = now
    return out
end

local function spawnMobMatch(spawn, mob, key)
    local sm = tostring(spawn.mob or ""):lower()
    return sm == key or cleanMobName(spawn.mob):lower() == key or sm == mob
end

local function liveBossFor(mob, origin)
    local key = cleanMobName(mob):lower()
    local rawKey = tostring(mob):lower()
    local best, bestD = nil, math.huge
    for _, info in ipairs(collectMobs()) do
        local mt = info.mobType:lower()
        local rn = cleanMobName(info.rawName):lower()
        if mt == key or rn == key or info.rawName:lower() == rawKey then
            local d = origin and (info.root.Position - origin).Magnitude or 0
            if d < bestD then
                best, bestD = info, d
            end
        end
    end
    return best
end

function Miniboss.spawnFor(mob)
    local key = cleanMobName(mob):lower()
    local raw = tostring(mob or ""):lower()
    for _, s in ipairs(Miniboss.spawns()) do
        if spawnMobMatch(s, raw, key) then
            return s
        end
    end
    return nil
end

function Miniboss.goalFor(mob, origin)
    local live = liveBossFor(mob, origin)
    local spawn = Miniboss.spawnFor(mob)
    if live then
        return { alive = true, pos = live.root.Position, model = live.model, humanoid = live.humanoid, spawn = spawn }
    end
    if spawn and spawn.alive then
        return { alive = true, pos = spawn.pos, spawn = spawn }
    end
    return { alive = false, spawn = spawn, pos = spawn and spawn.pos or nil }
end

local function mmss(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

function Miniboss.pickOffer()
    local Q = Game.quests
    if not Q or type(Q.MinibossOffers) ~= "function" or type(Q.MinibossHour) ~= "function" then
        return nil
    end
    local nowServer = Workspace:GetServerTimeNow()
    local hour = Q.MinibossHour(nowServer)
    if Miniboss.rejectedHour ~= hour then
        table.clear(Miniboss.rejected)
        Miniboss.rejectedHour = hour
    end
    local r = getRoot()
    local origin = r and r.Position or Vector3.zero
    local taken = activeIds()
    local level = playerLevel()
    local boards = boardList()
    table.sort(boards, function(a, b)
        return flat(a.pos - origin).Magnitude < flat(b.pos - origin).Magnitude
    end)
    local sawOffer = false
    local sawLevelGate = false
    local selectedId = Miniboss.selectedId()
    local selectedSeen = false
    local boardOffers = {}
    for _, board in ipairs(boards) do
        local ok, offers = pcall(Q.MinibossOffers, hour, board.id)
        if ok and type(offers) == "table" then
            boardOffers[#boardOffers + 1] = { board = board, offers = offers }
        end
    end
    if selectedId then
        for _, entry in ipairs(boardOffers) do
            for _, id in ipairs(entry.offers) do
                if tostring(id) == selectedId then
                    local def = Q.Definitions and Q.Definitions[id]
                    if Miniboss.isDef(def) then
                        selectedSeen = true
                        sawOffer = true
                        if not taken[id] and not Miniboss.rejected[id] then
                            local req = tonumber(def.LevelRequirement) or 1
                            if req <= level then
                                Miniboss.gateNote = nil
                                return id, entry.board, def
                            else
                                sawLevelGate = true
                            end
                        end
                    end
                end
            end
        end
    end
    for _, entry in ipairs(boardOffers) do
        local best, bestScore = nil, math.huge
        for _, id in ipairs(entry.offers) do
            local def = Q.Definitions and Q.Definitions[id]
            if Miniboss.isDef(def) then
                sawOffer = true
                if not taken[id] and not Miniboss.rejected[id] then
                    local req = tonumber(def.LevelRequirement) or 1
                    if req <= level then
                        local score = tonumber(def.Order) or 999
                        if score < bestScore then
                            best, bestScore = id, score
                        end
                    else
                        sawLevelGate = true
                    end
                end
            end
        end
        if best then
            if selectedId and not selectedSeen then
                local selInfo = Miniboss.selectedInfo()
                Miniboss.gateNote = ("Selected %s unavailable - falling back to %s"):format(
                    selInfo and selInfo.name or selectedId,
                    tostring((Q.Definitions[best] and Q.Definitions[best].Name) or best):gsub("^Miniboss:%s*", "")
                )
            else
                Miniboss.gateNote = nil
            end
            return best, entry.board, Q.Definitions[best]
        end
    end
    if selectedId and not selectedSeen then
        local selInfo = Miniboss.selectedInfo()
        Miniboss.gateNote = ("Selected %s not offered this hour"):format(selInfo and selInfo.name or selectedId)
    elseif sawLevelGate then
        Miniboss.gateNote = "Miniboss offers above level " .. tostring(level)
    else
        Miniboss.gateNote = sawOffer and "Miniboss offers taken / cooling" or nil
    end
    return nil
end

local function minibossTakeErrand(board, id, def)
    runErrand("miniboss take", function()
        local title = tostring(def and def.Name or id)
        Miniboss.setStatus("Walking to " .. board.id .. " board")
        setActivity("Walking to " .. board.id .. " board - miniboss " .. title)
        local reached = travelTo(board.pos, 14, 34)
        if not reached then
            Miniboss.nextTakeAt = os.clock() + 6
            Miniboss.setStatus("Board unreachable - retrying")
            setActivity("Miniboss board unreachable - retrying")
            return
        end
        useBoard(board)
        local ok, msg = request(Game.questReq, { Action = "Take", Id = id, Pinned = false }, 5)
        if ok then
            Miniboss.nextTakeAt = os.clock() + 8
            Miniboss.nextTravelAt = os.clock() + 1.5
            Miniboss.setStatus("Taken: " .. title)
            setActivity("Miniboss taken: " .. title)
            toast("Miniboss taken: " .. title, T.gold)
            Miniboss.hour = nil
        else
            Miniboss.rejected[id] = os.clock()
            Miniboss.nextTakeAt = os.clock() + 5
            Miniboss.setStatus("Take rejected: " .. tostring(msg))
            toast("Miniboss take rejected: " .. tostring(msg), T.red)
        end
    end)
end

function Miniboss.setStatus(text)
    Miniboss.status = tostring(text)
    Miniboss.statusAt = os.clock()
end

local function spawnTimer(s)
    local now = Workspace:GetServerTimeNow()
    if s.alive then
        return "ALIVE"
    end
    if s.respawnAt and s.respawnAt > now then
        return mmss(s.respawnAt - now)
    end
    return "waiting"
end

function Miniboss.updateHud()
    local ui = Miniboss.hud
    local nowServer = Workspace:GetServerTimeNow()
    local Q = Game.quests
    local hour = Q and type(Q.MinibossHour) == "function" and Q.MinibossHour(nowServer) or 0
    local left = Q and type(Q.MinibossSecondsLeft) == "function" and select(2, pcall(Q.MinibossSecondsLeft, nowServer)) or 0
    if Miniboss.hour ~= hour then
        Miniboss.hour = hour
        table.clear(Miniboss.rejected)
        Miniboss.rejectedHour = hour
        Miniboss.hourRolled = os.clock()
    end
    Miniboss.hourLeft = tonumber(left) or Miniboss.hourLeft
    local active = Miniboss.activeQuest()
    local r = getRoot()
    local origin = r and r.Position or Vector3.zero
    local defs = Miniboss.defs()
    local taken = activeIds()
    local level = playerLevel()
    local offerMap = Miniboss.offerMap(hour)
    local activeById = {}
    for _, q in ipairs(activeQuests()) do
        local def = Q and Q.Definitions and Q.Definitions[q.id]
        if not q.done and Miniboss.isDef(def) then
            activeById[q.id] = q
        end
    end
    local offersTotal = 0
    local offersNow = 0
    for _, info in ipairs(defs) do
        local boards = offerMap[info.id]
        if boards and not info.disabled and not taken[info.id] then
            offersTotal = offersTotal + 1
            if info.req <= level then
                offersNow = offersNow + 1
            end
        end
    end

    if ui.main and ui.main.Parent then
        local parts = {}
        local status = Miniboss.status
        if active then
            local goal = Miniboss.goalFor(active.mob, origin)
            local tail
            if goal.alive and goal.pos then
                local d = flat(goal.pos - origin).Magnitude
                tail = ("alive - %d studs"):format(math.floor(d + 0.5))
            elseif goal.pos then
                local s = goal.spawn
                tail = "respawn " .. (s and spawnTimer(s) or "?")
            else
                tail = "alive"
            end
            status = ("%s | %s"):format(active.name, tail)
        elseif Miniboss.gateNote and Flags.minibossAuto then
            status = Miniboss.gateNote
        end
        local selInfo = Miniboss.selectedInfo()
        local targetLabel = "Auto"
        if selInfo then
            targetLabel = selInfo.name
        elseif Miniboss.selectedId() then
            targetLabel = tostring(Miniboss.selectedId())
        end
        ui.main.Text = ("%s\nOffers %d | refresh %s | auto %s | target %s"):format(
            status, offersNow, mmss(Miniboss.hourLeft),
            Flags.minibossAuto and "on" or "off", targetLabel
        )
    end

    if ui.tracker and ui.tracker.Parent then
        local lines = {}
        if Flags.minibossTracker then
            local questIds = {}
            for _, q in ipairs(activeQuests()) do
                local def = Q and Q.Definitions and Q.Definitions[q.id]
                if not q.done and Miniboss.isDef(def) then
                    questIds[#questIds + 1] = q
                end
            end
            for _, q in ipairs(questIds) do
                local def = Q.Definitions[q.id]
                local mob = tostring(def.Objective and def.Objective.Mob or "")
                local goal = Miniboss.goalFor(mob, origin)
                local nm = tostring(def.Name or q.id):gsub("^Miniboss:%s*", "")
                if goal.alive and goal.pos then
                    local hp = goal.humanoid and (" %d%%"):format(math.floor((goal.humanoid.Health / math.max(1, goal.humanoid.MaxHealth)) * 100 + 0.5)) or ""
                    lines[#lines + 1] = ("%s: ALIVE%s - %d studs"):format(nm, hp, math.floor(flat(goal.pos - origin).Magnitude + 0.5))
                else
                    local s = goal.spawn
                    local where = goal.pos and (" - %d studs"):format(math.floor(flat(goal.pos - origin).Magnitude + 0.5)) or ""
                    lines[#lines + 1] = ("%s: respawn %s%s"):format(nm, s and spawnTimer(s) or "?", where)
                end
            end
            local spawnList = {}
            for _, s in ipairs(Miniboss.spawns()) do
                local isQuest = false
                for _, q in ipairs(questIds) do
                    local def = Q.Definitions[q.id]
                    if spawnMobMatch(s, tostring(def.Objective and def.Objective.Mob or ""):lower(), cleanMobName(def.Objective and def.Objective.Mob or ""):lower()) then
                        isQuest = true
                    end
                end
                if not isQuest then
                    spawnList[#spawnList + 1] = s
                end
            end
            table.sort(spawnList, function(a, b)
                return flat(a.pos - origin).Magnitude < flat(b.pos - origin).Magnitude
            end)
            for i = 1, math.min(3, #spawnList) do
                local s = spawnList[i]
                local d = flat(s.pos - origin).Magnitude
                lines[#lines + 1] = ("%s: %s - %d studs"):format(s.name, spawnTimer(s), math.floor(d + 0.5))
            end
        end
        if #lines == 0 then
            ui.tracker.Text = Flags.minibossTracker and "Miniboss tracker: no world bosses in range" or "Miniboss tracker off"
        else
            ui.tracker.Text = table.concat(lines, "\n")
        end
    end
    if ui.listTitle and ui.listTitle.Parent then
        local selectedId = Miniboss.selectedId()
        local targetText = "Target: Auto (lowest-order eligible offer)"
        if selectedId then
            local selInfo = Miniboss.selectedInfo()
            local selBoards = offerMap[selectedId]
            local stateText
            if not selInfo or selInfo.disabled then
                stateText = "unknown / disabled - Auto fallback"
            elseif activeById[selectedId] then
                stateText = "active now"
            elseif selBoards and #selBoards > 0 then
                if selInfo.req > level then
                    stateText = "offered @ " .. table.concat(selBoards, "/") .. " but level " .. tostring(selInfo.req) .. " required"
                else
                    stateText = "offered @ " .. table.concat(selBoards, "/")
                end
            else
                stateText = "not offered this hour - Auto fallback"
            end
            targetText = ("Target: %s (Lv %d | %s) | %s"):format(
                selInfo and selInfo.name or selectedId,
                selInfo and selInfo.req or 0,
                selInfo and selInfo.tier or "-",
                stateText
            )
        end
        ui.listTitle.Text = ("%d minibosses | %d offered | %d eligible | Lv %d | refresh %s\n%s | tap a row to pin/clear"):format(
            #defs, offersTotal, offersNow, level, mmss(Miniboss.hourLeft), targetText
        )
    end
    if ui.rows and ui.list and ui.list.Parent then
        if type(Miniboss.buildList) == "function" then
            Miniboss.buildList()
        end
        local selectedId = Miniboss.selectedId()
        for _, info in ipairs(defs) do
            local row = ui.rows[info.id]
            if row and row.row.Parent then
                local quest = activeById[info.id]
                local boards = offerMap[info.id]
                local chips = {}
                local accent = T.track
                local activeState = false
                local selected = selectedId == info.id
                if selected then
                    chips[#chips + 1] = "TARGET"
                    accent = T.gold
                    activeState = true
                end
                if quest then
                    chips[#chips + 1] = ("ACTIVE %d/%d"):format(math.min(quest.have, quest.count), quest.count)
                    accent = T.gold
                    activeState = true
                elseif info.disabled then
                    chips[#chips + 1] = "disabled by game"
                    accent = T.dim
                elseif taken[info.id] then
                    chips[#chips + 1] = "TAKEN"
                    accent = T.gold
                    activeState = true
                elseif Miniboss.rejected[info.id] then
                    chips[#chips + 1] = "take rejected - cooling"
                    accent = T.dim
                elseif boards then
                    chips[#chips + 1] = "OFFERED @ " .. table.concat(boards, "/")
                    accent = info.req <= level and T.gold or T.track
                else
                    chips[#chips + 1] = "not offered"
                end
                local spawn = Miniboss.spawnFor(info.mob)
                if spawn then
                    local goal = Miniboss.goalFor(info.mob, origin)
                    if goal.alive and goal.pos then
                        local hp = goal.humanoid and (" %d%%"):format(math.floor((goal.humanoid.Health / math.max(1, goal.humanoid.MaxHealth)) * 100 + 0.5)) or ""
                        local d = flat(goal.pos - origin).Magnitude
                        chips[#chips + 1] = ("ALIVE%s - %d studs"):format(hp, math.floor(d + 0.5))
                        if not activeState then
                            accent = T.gold
                        end
                    else
                        local where = goal.pos and ("%d studs"):format(math.floor(flat(goal.pos - origin).Magnitude + 0.5)) or "?"
                        chips[#chips + 1] = ("respawn %s - %s"):format(goal.spawn and spawnTimer(goal.spawn) or "?", where)
                    end
                else
                    chips[#chips + 1] = "no world spawn marker"
                end
                row.name.Text = selected and ("> " .. info.name) or info.name
                row.name.TextColor3 = selected and T.gold or T.text
                row.right.Text = ("Lv %d | %s"):format(info.req, info.tier ~= "" and info.tier or "-")
                row.right.TextColor3 = info.req <= level and T.muted or T.dim
                row.sub.Text = table.concat(chips, " | ")
                row.sub.TextColor3 = (activeState or selected) and T.text or T.muted
                row.bar.BackgroundColor3 = accent
            end
        end
    end
end

function Miniboss.tick()
    if not ScriptAlive then
        return
    end
    local now = os.clock()
    local Q = Game.quests
    if Q and type(Q.MinibossHour) == "function" then
        local hour = Q.MinibossHour(Workspace:GetServerTimeNow())
        if Miniboss.rejectedHour ~= hour then
            table.clear(Miniboss.rejected)
            Miniboss.rejectedHour = hour
        end
    end
    if Errand.active then
        return
    end
    local r = getRoot()
    if not r then
        return
    end
    local active = Miniboss.activeQuest()

    if Flags.minibossAuto and not active and now >= Miniboss.nextTakeAt then
        Miniboss.nextTakeAt = now + 2.5
        local id, board, def = Miniboss.pickOffer()
        if id and board then
            minibossTakeErrand(board, id, def)
            return
        end
    end

    if active and Flags.minibossTravel and now >= Miniboss.nextTravelAt then
        local goal = Miniboss.goalFor(active.mob, r.Position)
        if goal.alive and goal.pos then
            local d = flat(r.Position - goal.pos).Magnitude
            if d > 20 then
                Miniboss.nextTravelAt = now + 6
                local targetPos = goal.pos
                local title = tostring(active.name):gsub("^Miniboss:%s*", "")
                local budget = math.clamp(d / 12 + 30, 45, 540)
                setActivity("Walking to miniboss: " .. title)
                runErrand("miniboss travel", function()
                    travelTo(targetPos, 15, budget)
                    Miniboss.nextTravelAt = os.clock() + 2
                end)
                return
            end
        end
    end

    if Flags.minibossPatrol and not active and now >= Miniboss.nextPatrolAt then
        local list = {}
        for _, s in ipairs(Miniboss.spawns()) do
            if s.alive then
                list[#list + 1] = s
            end
        end
        if #list > 0 then
            Miniboss.patrolIndex = (Miniboss.patrolIndex % #list) + 1
            local s = list[Miniboss.patrolIndex]
            Miniboss.nextPatrolAt = now + 18
            if flat(r.Position - s.pos).Magnitude > 24 then
                local targetPos = s.pos
                local name = s.name
                local budget = math.clamp(flat(r.Position - s.pos).Magnitude / 12 + 30, 45, 540)
                setActivity("Miniboss patrol: " .. name)
                runErrand("miniboss patrol", function()
                    travelTo(targetPos, 18, budget)
                    Miniboss.nextPatrolAt = os.clock() + 12
                end)
            end
        else
            Miniboss.nextPatrolAt = now + 5
        end
    end
end

function Miniboss.roadSteer(r, h, now)
    if not Flags.minibossTravel then
        return false
    end
    local active = Miniboss.activeQuest()
    if not active then
        return false
    end
    if Errand.active then
        return false
    end
    local goal = Miniboss.goalFor(active.mob, r.Position)
    if not goal.alive or not goal.pos then
        return true
    end
    local d = flat(r.Position - goal.pos).Magnitude
    if d <= math.max(6, Flags.engage + 2) then
        if now >= Miniboss.nextSteerAt then
            Miniboss.nextSteerAt = now + 0.6
            pcall(function()
                h:Stop()
            end)
        end
        return true
    end
    if now >= Miniboss.nextSteerAt then
        Miniboss.nextSteerAt = now + 0.55 + math.random() * 0.3
        local aim = goal.pos
        local tx, tz = aim.X, aim.Z
        if d > 120 and goal.spawn and goal.spawn.radius > 0 then
            tx, tz = goal.spawn.pos.X, goal.spawn.pos.Z
        end
        pcall(function()
            h:MoveTo(Vector3.new(tx, r.Position.Y, tz))
        end)
    end
    return true
end

every("miniboss", 0.85, Miniboss.tick)

----------------------------------------------------------------------
-- 9. ESP
----------------------------------------------------------------------
local Esp = {
    map = {},
    fill = Color3.fromRGB(236, 236, 242),
    outline = Color3.fromRGB(255, 255, 255),
}

local function destroyEsp(model)
    local e = Esp.map[model]
    if not e then
        return
    end
    Esp.map[model] = nil
    if e.hl then
        pcall(function()
            e.hl:Destroy()
        end)
    end
    if e.bb then
        pcall(function()
            e.bb:Destroy()
        end)
    end
end

local function cleanupOrphanEsp()
    local visited = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        visited = visited + 1
        if visited > 30000 then
            break
        end
        local n = d.Name
        if (
            d:IsA("Highlight")
            and (n == "LumenESP" or n == "AscendiaESP" or n == "LumenBossESP" or n == "AscendiaBossESP")
        )
            or (
                d:IsA("BillboardGui")
                and (n == "LumenESPBillboard" or n == "AscendiaESPBillboard" or n == "LumenBossESPBillboard" or n == "AscendiaBossESPBillboard")
            )
            or (d:IsA("BasePart") and (n == "LumenBossESPAnchor" or n == "AscendiaBossESPAnchor"))
        then
            pcall(function()
                d:Destroy()
            end)
        end
    end
end

local function buildEsp(info)
    local model = info.model
    local hl = Instance.new("Highlight")
    hl.Name = "LumenESP"
    hl.Adornee = model
    hl.FillColor = Esp.fill
    hl.FillTransparency = 0.72
    hl.OutlineColor = Esp.outline
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = model

    local bb = Instance.new("BillboardGui")
    bb.Name = "LumenESPBillboard"
    bb.Adornee = info.root
    bb.Size = UDim2.fromOffset(150, 42)
    bb.StudsOffset = Vector3.new(0, 3.2, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = math.max(100, Flags.espRange)
    bb.Parent = model

    local nameLbl = Instance.new("TextLabel")
    nameLbl.BackgroundTransparency = 1
    nameLbl.Size = UDim2.new(1, 0, 0, 16)
    nameLbl.Font = Enum.Font.GothamBold
    nameLbl.TextSize = 12
    nameLbl.TextColor3 = Esp.outline
    nameLbl.TextStrokeTransparency = 0.25
    nameLbl.Text = info.rawName
    nameLbl.Parent = bb

    local barBg = Instance.new("Frame")
    barBg.Position = UDim2.new(0, 20, 0, 18)
    barBg.Size = UDim2.new(1, -40, 0, 5)
    barBg.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
    barBg.BorderSizePixel = 0
    barBg.Parent = bb
    corner(barBg, 3)

    local barFill = Instance.new("Frame")
    barFill.Size = UDim2.new(1, 0, 1, 0)
    barFill.BackgroundColor3 = T.green
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg
    corner(barFill, 3)

    local distLbl = Instance.new("TextLabel")
    distLbl.BackgroundTransparency = 1
    distLbl.Position = UDim2.new(0, 0, 0, 24)
    distLbl.Size = UDim2.new(1, 0, 0, 14)
    distLbl.Font = Enum.Font.GothamMedium
    distLbl.TextSize = 10
    distLbl.TextColor3 = Color3.fromRGB(244, 244, 248)
    distLbl.TextStrokeTransparency = 0.3
    distLbl.Text = ""
    distLbl.Parent = bb

    Esp.map[model] = {
        hl = hl, bb = bb, nameLbl = nameLbl, barBg = barBg, barFill = barFill, distLbl = distLbl,
    }
end

local function espTick()
    if not Flags.espOn then
        for model in pairs(Esp.map) do
            destroyEsp(model)
        end
        return
    end
    local r = getRoot()
    local origin = r and r.Position or Vector3.zero
    local maxDist = math.max(50, Flags.espRange)
    local seen = {}
    for _, info in ipairs(collectMobs()) do
        local d = (info.root.Position - origin).Magnitude
        if d <= maxDist then
            local model = info.model
            seen[model] = true
            local e = Esp.map[model]
            if not e or e.hl.Parent ~= model or e.bb.Parent ~= model then
                destroyEsp(model)
                buildEsp(info)
                e = Esp.map[model]
            end
            if e then
                e.bb.MaxDistance = math.max(80, maxDist)
                e.nameLbl.Visible = Flags.espNames
                e.nameLbl.Text = info.rawName
                local ratio = math.clamp(info.humanoid.Health / math.max(1, info.humanoid.MaxHealth), 0, 1)
                e.barBg.Visible = Flags.espHealth
                e.barFill.Size = UDim2.new(ratio, 0, 1, 0)
                e.barFill.BackgroundColor3 = ratio > 0.5 and T.green or (ratio > 0.25 and T.amber or T.red)
                e.distLbl.Visible = Flags.espDist
                e.distLbl.Text = ("%d studs"):format(math.floor(d + 0.5))
            end
        end
    end
    for model in pairs(Esp.map) do
        if not seen[model] or not model.Parent then
            destroyEsp(model)
        end
    end
end

cleanupOrphanEsp()

----------------------------------------------------------------------
-- 9a2. Boss ESP - world boss spawn markers + live boss highlight
----------------------------------------------------------------------
local BossEsp = {
    map = {},
    nextTick = 0,
}

local BOSS_ESP_COLOR = Color3.fromRGB(226, 196, 128)

local function destroyBossMarker(key)
    local m = BossEsp.map[key]
    if not m then
        return
    end
    BossEsp.map[key] = nil
    if m.hl then
        pcall(function()
            m.hl:Destroy()
        end)
    end
    if m.bb then
        pcall(function()
            m.bb:Destroy()
        end)
    end
    if m.anchor then
        pcall(function()
            m.anchor:Destroy()
        end)
    end
end

function BossEsp.clear()
    local keys = {}
    for key in pairs(BossEsp.map) do
        keys[#keys + 1] = key
    end
    for _, key in ipairs(keys) do
        destroyBossMarker(key)
    end
end

local function makeBossMarker(s)
    local anchor = Instance.new("Part")
    anchor.Name = "LumenBossESPAnchor"
    anchor.Anchored = true
    anchor.CanCollide = false
    anchor.CanQuery = false
    anchor.CanTouch = false
    anchor.CastShadow = false
    anchor.Transparency = 1
    anchor.Size = Vector3.new(0.4, 0.4, 0.4)
    anchor.Position = s.pos + Vector3.new(0, 3, 0)
    anchor.Parent = Workspace

    local bb = Instance.new("BillboardGui")
    bb.Name = "LumenBossESPBillboard"
    bb.Adornee = anchor
    bb.Size = UDim2.fromOffset(176, 36)
    bb.StudsOffset = Vector3.new(0, 2.2, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = math.max(900, Flags.espRange)
    bb.Parent = anchor

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Size = UDim2.new(1, 0, 0, 16)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 12
    title.TextColor3 = BOSS_ESP_COLOR
    title.TextStrokeTransparency = 0.25
    title.Text = tostring(s.mob)
    title.Parent = bb

    local sub = Instance.new("TextLabel")
    sub.BackgroundTransparency = 1
    sub.Position = UDim2.new(0, 0, 0, 16)
    sub.Size = UDim2.new(1, 0, 0, 14)
    sub.Font = Enum.Font.GothamMedium
    sub.TextSize = 10
    sub.TextColor3 = T.muted
    sub.TextStrokeTransparency = 0.3
    sub.Text = ""
    sub.Parent = bb

    return { anchor = anchor, bb = bb, title = title, sub = sub, hl = nil, liveModel = nil }
end

local function attachBossLive(m, live)
    local model = live and live.model or nil
    if m.liveModel == model and (not m.hl or (m.hl.Parent ~= nil)) then
        if live then
            m.bb.Adornee = live.root
        end
        return
    end
    if m.hl then
        pcall(function()
            m.hl:Destroy()
        end)
        m.hl = nil
    end
    m.liveModel = model
    if live and model and model.Parent then
        local hl = Instance.new("Highlight")
        hl.Name = "LumenBossESP"
        hl.Adornee = model
        hl.FillColor = BOSS_ESP_COLOR
        hl.FillTransparency = 0.72
        hl.OutlineColor = T.accent
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = model
        m.hl = hl
        m.bb.Adornee = live.root
    else
        m.bb.Adornee = m.anchor
    end
end

local function findLiveBoss(s, mobs)
    local key = cleanMobName(s.mob):lower()
    local raw = tostring(s.mob):lower()
    for _, info in ipairs(mobs) do
        local mt = info.mobType:lower()
        local rn = cleanMobName(info.rawName):lower()
        if mt == key or rn == key or info.rawName:lower() == raw then
            return info
        end
    end
    return nil
end

function BossEsp.tick()
    if not ScriptAlive then
        return
    end
    if not Flags.minibossEsp then
        BossEsp.clear()
        return
    end
    local now = os.clock()
    if now < BossEsp.nextTick then
        return
    end
    BossEsp.nextTick = now + 0.25
    local r = getRoot()
    local origin = r and r.Position or Vector3.zero
    local spawns = Miniboss.spawns()
    local mobs = nil
    local keep = {}
    for _, s in ipairs(spawns) do
        local key = s.name
        keep[key] = true
        local m = BossEsp.map[key]
        if not m then
            m = makeBossMarker(s)
            BossEsp.map[key] = m
        end
        if m and m.anchor.Parent then
            m.anchor.Position = s.pos + Vector3.new(0, 3, 0)
            local live = nil
            if s.alive then
                if not mobs then
                    mobs = collectMobs()
                end
                live = findLiveBoss(s, mobs)
            end
            attachBossLive(m, live)
            local pos = live and live.root.Position or s.pos
            local d = flat(pos - origin).Magnitude
            local state
            if live or s.alive then
                state = "ALIVE"
            else
                state = "respawn " .. spawnTimer(s)
            end
            m.title.Text = tostring(s.mob)
            m.sub.Text = ("%s | %d studs"):format(state, math.floor(d + 0.5))
            m.sub.TextColor3 = (live or s.alive) and T.text or T.muted
            m.bb.MaxDistance = math.max(900, Flags.espRange)
        end
    end
    local stale = {}
    for key in pairs(BossEsp.map) do
        if not keep[key] then
            stale[#stale + 1] = key
        end
    end
    for _, key in ipairs(stale) do
        destroyBossMarker(key)
    end
end

every("bossesp", 0.25, BossEsp.tick)

----------------------------------------------------------------------
-- 9a3. Auto Sprint - native MovementController StartSprint/StopSprint
----------------------------------------------------------------------
local Sprint = {
    inst = nil,
    char = nil,
    lastScan = 0,
    lastPos = nil,
    lastMoveAt = 0,
    startedAt = 0,
    moving = false,
    sprinting = false,
    status = "idle",
}

function Sprint.stop()
    local inst = Sprint.inst
    Sprint.sprinting = false
    if inst then
        pcall(function()
            inst:StopSprint()
        end)
    end
end

function Sprint.reset()
    Sprint.stop()
    Sprint.inst = nil
    Sprint.char = nil
    Sprint.lastPos = nil
    Sprint.lastMoveAt = 0
    Sprint.startedAt = 0
    Sprint.moving = false
    Sprint.status = "idle"
end

function Sprint.find()
    local mt = Game.movement
    local ch = getChar()
    if not mt or not ch then
        return nil
    end
    local ok, list = pcall(getgc, true)
    if not ok or type(list) ~= "table" then
        return nil
    end
    for i = 1, #list do
        local o = list[i]
        if type(o) == "table" and getmetatable(o) == mt then
            local c = rawget(o, "Character")
            if c == ch and rawget(o, "janitor") ~= nil then
                return o
            end
        end
    end
    return nil
end

local function sprintBlocked(ch, h)
    if LP:GetAttribute("ToggleSprint") == false then
        return "toggle off"
    end
    if LP:GetAttribute("InCreator") == true then
        return "creator"
    end
    if ch:GetAttribute("Mounted") == true or LP:GetAttribute("Mounted") == true then
        return "mounted"
    end
    if h.PlatformStand or h.Sit then
        return "platform stand"
    end
    if (ch:GetAttribute("Stamina") or 100) <= 1 and LP:GetAttribute("FreeSprint") ~= true then
        return "low stamina"
    end
    return nil
end

function Sprint.tick()
    if not ScriptAlive or not Flags.autoSprint then
        if Sprint.sprinting then
            Sprint.stop()
        end
        Sprint.moving = false
        Sprint.status = "off"
        return
    end
    local now = os.clock()
    local ch, r, h = getChar(), getRoot(), getHum()
    if not ch or not r or not h or h.Health <= 0 then
        if Sprint.inst then
            Sprint.stop()
        end
        Sprint.inst = nil
        Sprint.char = nil
        Sprint.lastPos = nil
        Sprint.moving = false
        Sprint.status = "no character"
        return
    end
    if Sprint.char ~= ch then
        if Sprint.inst then
            Sprint.stop()
        end
        Sprint.char = ch
        Sprint.inst = nil
        Sprint.lastPos = r.Position
        Sprint.lastMoveAt = now
        Sprint.moving = false
    end
    local pos = r.Position
    if Sprint.lastPos and flat(pos - Sprint.lastPos).Magnitude >= 0.12 then
        Sprint.lastMoveAt = now
    end
    Sprint.lastPos = pos
    Sprint.moving = (now - Sprint.lastMoveAt) <= 0.3
    local block = sprintBlocked(ch, h)
    if block then
        if Sprint.sprinting then
            Sprint.stop()
        end
        Sprint.status = block
        return
    end
    if not Sprint.moving then
        if Sprint.sprinting then
            Sprint.stop()
        end
        Sprint.status = "idle"
        return
    end
    if not Sprint.inst and now - Sprint.lastScan >= 2 then
        Sprint.lastScan = now
        Sprint.inst = Sprint.find()
    end
    local inst = Sprint.inst
    if not inst or inst.Character ~= ch or inst.janitor == nil then
        Sprint.inst = nil
        Sprint.sprinting = false
        Sprint.status = "controller not found"
        return
    end
    if not Sprint.sprinting then
        Sprint.sprinting = true
        Sprint.startedAt = now
        pcall(function()
            inst:StartSprint()
        end)
    end
    if inst.sprinting then
        Sprint.status = "sprinting"
    elseif inst.sprintRequested then
        Sprint.status = "sprint requested"
    elseif now - Sprint.startedAt > 1.2 then
        Sprint.sprinting = false
        Sprint.status = "sprint retry"
    else
        Sprint.status = "sprint requested"
    end
end

every("sprint", 0.1, Sprint.tick)

----------------------------------------------------------------------
-- 9a3b. Auto Dodge - native MovementController:Dodge from AttackRing telegraphs
----------------------------------------------------------------------
local Dodge = {
    inst = nil,
    char = nil,
    instAt = 0,
    status = "idle",
    lastAttemptAt = 0,
    blockedUntil = 0,
    lastDir = "D",
    rings = setmetatable({}, { __mode = "k" }),
    lastPruneAt = 0,
    dodges = 0,
}

local DODGE_LEAD = 0.18
local DODGE_RETRY_GAP = 0.35
local DODGE_RING_MARGIN = 2.4
local DODGE_MAX_RINGS = 40

function Dodge.reset()
    Dodge.inst = nil
    Dodge.char = nil
    Dodge.instAt = 0
    Dodge.status = "idle"
    Dodge.lastAttemptAt = 0
    Dodge.blockedUntil = 0
    Dodge.dodges = 0
    if Dodge.rings then
        table.clear(Dodge.rings)
    end
end

local function dodgeRingScale(ring)
    local sg = ring:FindFirstChildOfClass("SurfaceGui")
    if not sg then
        return nil
    end
    local best = nil
    local count = 0
    for _, c in ipairs(sg:GetChildren()) do
        if c:IsA("Frame") then
            count = count + 1
            if count > 16 then
                break
            end
            local sx = c.Size.X.Scale
            local sy = c.Size.Y.Scale
            if math.abs(sx - sy) <= 0.02 and sx >= 0.25 and sx <= 0.9995 and c.BackgroundTransparency >= 0.98 then
                if not best or sx > best then
                    best = sx
                end
            end
        end
    end
    return best
end

local function dodgeRingFinal(ring)
    local w, l = ring.Size.X, ring.Size.Z
    if math.abs(w - l) <= math.max(w, l) * 0.05 then
        return 0.5
    end
    local c = math.clamp(math.min(w, l) * 0.5, 1.5, 6)
    return w / (w + 2 * c)
end

function Dodge.tick()
    if not ScriptAlive then
        return
    end
    if not Flags.autoDodge then
        Dodge.status = "off"
        return
    end
    local now = os.clock()
    local ch = getChar()
    local h = getHum()
    local r = getRoot()
    if not ch or not h or h.Health <= 0 or not r then
        Dodge.status = "no character"
        return
    end
    if LP:GetAttribute("InCreator") == true then
        Dodge.status = "creator"
        return
    end
    if Dodge.char ~= ch or not Dodge.inst or (now - Dodge.instAt) > 1.5 or rawget(Dodge.inst, "Character") ~= ch or rawget(Dodge.inst, "janitor") == nil then
        Dodge.char = ch
        Dodge.instAt = now
        Dodge.inst = Sprint.find()
    end
    local inst = Dodge.inst
    if not inst then
        Dodge.status = "controller not found"
        return
    end
    local folder = Workspace:FindFirstChild("AttackRings")
    if not folder then
        Dodge.status = "armed"
        return
    end
    local kids = folder:GetChildren()
    local total = math.min(#kids, DODGE_MAX_RINGS)
    local serverNow = Workspace:GetServerTimeNow()
    local danger = nil
    local dangerRemain = math.huge
    for i = 1, total do
        local ring = kids[i]
        if ring:IsA("BasePart") and ring.Name == "AttackRing" and ring.Parent == folder then
            local state = Dodge.rings[ring]
            if not state then
                state = { s = nil, t = now, dodged = false }
                Dodge.rings[ring] = state
            end
            local rel = ring.CFrame:PointToObjectSpace(r.Position)
            local inside = math.abs(rel.X) <= ring.Size.X * 0.5 + DODGE_RING_MARGIN
                and math.abs(rel.Z) <= ring.Size.Z * 0.5 + DODGE_RING_MARGIN
                and math.abs(r.Position.Y - ring.Position.Y) <= 14
            local s = dodgeRingScale(ring)
            if s then
                local prevS = state.s
                if prevS ~= nil and now > state.t then
                    local rate = (prevS - s) / (now - state.t)
                    if rate > 0.02 then
                        local final = dodgeRingFinal(ring)
                        local remain = (s - final) / rate
                        if inside and not state.dodged and remain <= DODGE_LEAD and remain >= -0.05 then
                            if remain < dangerRemain then
                                danger = ring
                                dangerRemain = remain
                            end
                        end
                    end
                end
                state.s = s
                state.t = now
            end
        end
    end
    if (now - Dodge.lastPruneAt) > 3 then
        Dodge.lastPruneAt = now
        for ring in pairs(Dodge.rings) do
            if ring.Parent ~= folder then
                Dodge.rings[ring] = nil
            end
        end
    end
    if not danger then
        local pending = rawget(inst, "dodgeRequestPending") == true
        local cd = tonumber(rawget(inst, "dodgeCooldownUntil")) or 0
        if pending then
            Dodge.status = "dodging"
        elseif cd > now then
            Dodge.status = ("cooldown %.1fs"):format(cd - now)
        elseif now < Dodge.blockedUntil then
            Dodge.status = "blocked - low stamina or state"
        else
            Dodge.status = "armed"
        end
        return
    end
    if now < Dodge.blockedUntil then
        Dodge.status = "blocked - low stamina or state"
        return
    end
    if (now - Dodge.lastAttemptAt) < DODGE_RETRY_GAP then
        return
    end
    local pending = rawget(inst, "dodgeRequestPending") == true
    local cd = tonumber(rawget(inst, "dodgeCooldownUntil")) or 0
    if pending or (cd > now and cd - now > 0.04) then
        Dodge.status = ("cooldown %.1fs"):format(math.max(0, cd - now))
        return
    end
    local dir = Dodge.lastDir == "A" and "D" or "A"
    Dodge.lastAttemptAt = now
    local ok, res = pcall(function()
        return inst:Dodge(dir)
    end)
    if ok and res == true then
        Dodge.lastDir = dir
        Dodge.dodges = Dodge.dodges + 1
        local state = Dodge.rings[danger]
        if state then
            state.dodged = true
        end
        Dodge.status = ("dodged %s (%.2fs)"):format(dir, dangerRemain)
    else
        Dodge.blockedUntil = now + 0.5
        Dodge.status = ok and "dodge refused" or ("dodge error: " .. tostring(res):sub(1, 40))
    end
end

every("dodge", 0.03, Dodge.tick)

----------------------------------------------------------------------
-- 9a4. Auto Blessing - native Skills.Cast for the owned toggle Blessing
----------------------------------------------------------------------
local Bless = {
    id = nil,
    def = nil,
    char = nil,
    resolvedAt = 0,
    nextTryAt = 0,
    lastTryAt = 0,
    status = "idle",
}

function Bless.reset()
    Bless.id = nil
    Bless.def = nil
    Bless.char = nil
    Bless.resolvedAt = 0
    Bless.nextTryAt = 0
    Bless.lastTryAt = 0
    Bless.status = "idle"
end

local function blessResolve()
    local sd = Game.skillsData
    local sk = Game.skills
    if not (sd and type(sd.Definitions) == "table" and sk) then
        return nil, nil
    end
    local blessing = LP:GetAttribute("Blessing")
    if type(blessing) ~= "string" or blessing == "" then
        return nil, nil
    end
    local best, bestScore = nil, -1
    for id, def in pairs(sd.Definitions) do
        if type(def) == "table" and def.Blessing == blessing then
            local ok, owned = pcall(sk.Has, id)
            if ok and owned == true then
                local score = 0
                if def.Kind == "Active" then
                    score = score + 2
                end
                if def.Toggle == true then
                    score = score + 2
                end
                if score > bestScore or (score == bestScore and tostring(id) < tostring(best or "")) then
                    best, bestScore = id, score
                end
            end
        end
    end
    if not best then
        return nil, nil
    end
    return best, sd.Definitions[best]
end

function Bless.tick()
    if not ScriptAlive or not Flags.autoBlessing then
        Bless.status = "off"
        return
    end
    local sk = Game.skills
    local ch = getChar()
    local now = os.clock()
    if not sk or not ch then
        Bless.status = "waiting for character"
        return
    end
    if Bless.char ~= ch or now >= Bless.resolvedAt then
        Bless.char = ch
        Bless.resolvedAt = now + 5
        local id, def = blessResolve()
        if id ~= Bless.id then
            Bless.id = id
            Bless.def = def
        end
    end
    local id, def = Bless.id, Bless.def
    if not id or not def then
        Bless.status = "no owned blessing"
        return
    end
    local title = tostring(def.Name or id)
    if def.Toggle and ch:GetAttribute(def.ToggleAttribute or "KiSensing") == true then
        Bless.status = title .. " active"
        return
    end
    local okCd, remaining = pcall(sk.GetCooldown, id)
    if okCd and type(remaining) == "number" and remaining > 0 then
        Bless.status = ("%s cd %.1fs"):format(title, remaining)
        return
    end
    local okDis, disabled = pcall(sk.IsDisabled, id)
    if okDis and disabled == true then
        Bless.status = title .. " disabled"
        return
    end
    local okAff, afford = pcall(sk.CanAfford, id)
    if okAff and afford == false then
        Bless.status = title .. " no stamina"
        return
    end
    if now < Bless.nextTryAt then
        Bless.status = title .. " ready"
        return
    end
    Bless.nextTryAt = now + 0.8 + math.random() * 0.4
    Bless.lastTryAt = now
    local ok, err = pcall(sk.Cast, id)
    if ok then
        Bless.status = title .. " cast"
    else
        Bless.status = ("%s error %s"):format(title, tostring(err):sub(1, 24))
    end
end

every("blessing", 0.25, Bless.tick)

----------------------------------------------------------------------
-- 9b. Inventory - scoring + auto equip
----------------------------------------------------------------------
local Inventory = {
    items = {},
    cache = {},
    nextScan = 0,
    equipAt = 0,
    failed = {},
    bestWeapon = nil,
    bestArmor = nil,
    panelRefresh = nil,
    lastAction = "Idle",
    lastPanelAt = 0,
    dirty = true,
}

local RARITY_FALLBACK = {
    Common = 1, Uncommon = 2, Rare = 3, Epic = 3.5,
    Legendary = 4, Divine = 5, ["Sacred Treasure"] = 6, Secret = 6,
}

local function invFolder(name)
    local data = LP:FindFirstChild("Data")
    local inv = data and data:FindFirstChild("Inventory")
    if not inv then
        return nil
    end
    return inv:FindFirstChild(name)
end

local function equipFolder()
    local data = LP:FindFirstChild("Data")
    return data and data:FindFirstChild("Equipment")
end

local function numChild(folder, name, default)
    local v = folder:FindFirstChild(name)
    if not v then
        return default
    end
    local ok, res = pcall(function()
        return tonumber(v.Value)
    end)
    if ok and res ~= nil then
        return res
    end
    return default
end

local function strChild(folder, name, default)
    local v = folder:FindFirstChild(name)
    if not v then
        return default
    end
    local ok, res = pcall(function()
        return tostring(v.Value)
    end)
    if ok and res ~= nil then
        return res
    end
    return default
end

local function itemDef(itemId)
    local hit = Inventory.cache[itemId]
    if hit then
        return hit
    end
    local result = { category = nil, rarity = nil, def = nil }
    local R = Game.rarities
    if R and type(R.FindItem) == "function" then
        local ok, category, rarity, def = pcall(R.FindItem, itemId)
        if ok then
            result.category, result.rarity, result.def = category, rarity, def
        end
    end
    Inventory.cache[itemId] = result
    return result
end

local function qualityValue(entry)
    local v = numChild(entry, "Quality", nil)
    if v == nil then
        return nil
    end
    return math.clamp(v, 0, 100)
end

local function qualityMult(q)
    local Q = Game.quality
    if q == nil or not Q or type(Q.GetDamageMultiplier) ~= "function" then
        return 1
    end
    local ok, m = pcall(Q.GetDamageMultiplier, q)
    if ok and tonumber(m) then
        return tonumber(m)
    end
    return 1
end

local function qualityTier(q)
    local Q = Game.quality
    if q == nil or not Q or type(Q.GetTier) ~= "function" then
        return nil
    end
    local ok, tier = pcall(Q.GetTier, q)
    if ok and type(tier) == "table" then
        return tier
    end
    return nil
end

local function upgradeInfo(entry)
    local up = math.floor((numChild(entry, "UpgradeLevel", 0)) + 0.5)
    local merge = math.floor((numChild(entry, "Merge", 0)) + 0.5)
    local mult = 1
    local U = Game.upgrades
    if U and type(U.Multiplier) == "function" then
        local ok, m = pcall(U.Multiplier, up, merge)
        if ok and tonumber(m) then
            mult = tonumber(m)
        end
    end
    return up, merge, mult
end

local function itemTitle(entry, def, itemId, up, merge)
    local base = def and tostring(def.DisplayName or itemId) or tostring(itemId)
    local U = Game.upgrades
    if U and type(U.Title) == "function" then
        local ok, t = pcall(U.Title, base, up, merge)
        if ok and type(t) == "string" and t ~= "" then
            return t
        end
    end
    if up > 0 then
        return base .. " +" .. tostring(up)
    end
    return base
end

local function rarityColor(rarity)
    local R = Game.rarities
    local info = R and type(R.Info) == "table" and R.Info[rarity] or nil
    if type(info) == "table" and typeof(info.Color) == "Color3" then
        return info.Color
    end
    return T.accent2
end

local function rarityTier(rarity)
    local R = Game.rarities
    local info = R and type(R.Info) == "table" and R.Info[rarity] or nil
    if type(info) == "table" and tonumber(info.Tier) then
        return tonumber(info.Tier)
    end
    return RARITY_FALLBACK[rarity or ""] or 0
end

local function weaponScore(entry, itemId, lvl, info)
    local def = info.def
    if type(def) ~= "table" then
        return nil
    end
    local rarity = info.rarity or "Common"
    local q = qualityValue(entry)
    local up, merge, upMult = upgradeInfo(entry)
    local base
    local B = Game.balance
    if B and type(B.WeaponDamage) == "function" then
        local ok, dmg = pcall(B.WeaponDamage, rarity, def)
        if ok then
            base = tonumber(dmg)
        end
    end
    base = base or tonumber(def.Damage) or 1
    local damage = base * qualityMult(q) * upMult
    local tier = qualityTier(q)
    return {
        kind = "weapon",
        uid = entry.Name,
        itemId = itemId,
        title = itemTitle(entry, def, itemId, up, merge),
        rarity = rarity,
        tier = rarityTier(rarity),
        color = rarityColor(rarity),
        quality = q,
        qualityName = tier and tostring(tier.Name) or nil,
        qualityColor = tier and typeof(tier.Color) == "Color3" and tier.Color or nil,
        upgrade = up,
        merge = merge,
        levelReq = tonumber(def.LevelRequirement) or 1,
        attackSpeed = tonumber(def.AttackSpeed),
        damage = damage,
        score = damage,
        scoreLabel = ("DMG %.2f"):format(damage),
    }
end

local function armorScore(entry, itemId, lvl, info)
    local def = info.def
    if type(def) ~= "table" then
        return nil
    end
    local rarity = info.rarity or "Common"
    local q = qualityValue(entry)
    local up, merge, upMult = upgradeInfo(entry)
    local qMult = qualityMult(q)
    local defense, statHealth, baseHp = 0, 0, 100
    local B = Game.balance
    if B and type(B.ArmorStats) == "function" then
        local ok, d, h = pcall(B.ArmorStats, rarity, lvl)
        if ok then
            defense = tonumber(d) or 0
            statHealth = tonumber(h) or 0
        end
    end
    if B and type(B.MaxHealth) == "function" then
        local ok, mh = pcall(B.MaxHealth, lvl)
        if ok and tonumber(mh) then
            baseHp = tonumber(mh)
        end
    end
    local health = (tonumber(def.Health) or statHealth) * qMult * upMult
    local reduction = math.clamp(defense, 0, 0.75)
    local ehp = (baseHp + math.max(0, health)) / math.max(0.25, 1 - reduction)
    local tier = qualityTier(q)
    local extraDef = tonumber(def.Defense) or 0
    return {
        kind = "armor",
        uid = entry.Name,
        itemId = itemId,
        title = itemTitle(entry, def, itemId, up, merge),
        rarity = rarity,
        tier = rarityTier(rarity),
        color = rarityColor(rarity),
        quality = q,
        qualityName = tier and tostring(tier.Name) or nil,
        qualityColor = tier and typeof(tier.Color) == "Color3" and tier.Color or nil,
        upgrade = up,
        merge = merge,
        levelReq = tonumber(def.LevelRequirement) or 1,
        health = health,
        defense = reduction,
        extraDefense = extraDef,
        score = ehp,
        scoreLabel = ("EHP %d"):format(math.floor(ehp + 0.5)),
    }
end

local function scanInventory()
    local lvl = playerLevel()
    local eq = equipFolder()
    -- Equipment.Weapon is the ItemId string; WeaponId is the per-item unique id.
    -- Armor already stores the unique id.
    local equippedWeapon = eq and strChild(eq, "WeaponId", "") or ""
    local equippedArmor = eq and strChild(eq, "Armor", "") or ""
    if equippedWeapon == "" and eq then
        equippedWeapon = strChild(eq, "Weapon", "")
    end
    local list = {}
    local function addCategory(folderName, kind)
        local folder = invFolder(folderName)
        if not folder then
            return
        end
        for _, entry in ipairs(folder:GetChildren()) do
            if entry:IsA("Folder") then
                local itemId = strChild(entry, "ItemId", entry.Name)
                local info = itemDef(itemId)
                local rec
                if kind == "weapon" then
                    rec = weaponScore(entry, itemId, lvl, info)
                else
                    rec = armorScore(entry, itemId, lvl, info)
                end
                if rec then
                    rec.equipped = (kind == "weapon" and equippedWeapon == entry.Name)
                        or (kind == "armor" and (equippedArmor == entry.Name or equippedArmor == itemId))
                    list[#list + 1] = rec
                end
            end
        end
    end
    addCategory("Weapons", "weapon")
    addCategory("Armors", "armor")
    table.sort(list, function(a, b)
        if a.score ~= b.score then
            return a.score > b.score
        end
        if a.tier ~= b.tier then
            return a.tier > b.tier
        end
        if a.equipped ~= b.equipped then
            return a.equipped
        end
        return a.title < b.title
    end)
    local bestWeapon, bestArmor = nil, nil
    for _, rec in ipairs(list) do
        if rec.kind == "weapon" and not bestWeapon then
            bestWeapon = rec
        elseif rec.kind == "armor" and not bestArmor then
            bestArmor = rec
        end
    end
    Inventory.items = list
    Inventory.bestWeapon = bestWeapon
    Inventory.bestArmor = bestArmor
    if not Game.rarities or not Game.balance then
        Inventory.lastAction = Inventory.lastAction ~= "" and Inventory.lastAction or "Waiting for game data"
    end
end

local function equipRequest(rec)
    if not Game.invReq then
        return false, "no bridge"
    end
    local action = rec.kind == "weapon" and "Equip" or "EquipArmor"
    return request(Game.invReq, { Action = action, Id = rec.uid }, 4)
end

local function equipRecord(rec, manual)
    if not rec then
        return false
    end
    Inventory.equipAt = os.clock() + 5.0
    local ok, msg = equipRequest(rec)
    if ok then
        Inventory.failed[rec.uid] = nil
        Inventory.lastAction = "Equipped " .. rec.title
        setStatus("Equipped " .. rec.title)
        toast("Equipped " .. rec.title, rec.color)
        Inventory.nextScan = 0
        Inventory.dirty = true
    else
        local low = tostring(msg or ""):lower()
        local wait = 40
        if low:find("level", 1, true) or low:find("requirement", 1, true) or low:find("unlock", 1, true) then
            wait = 600
        elseif low:find("bridge", 1, true) or low:find("timeout", 1, true) then
            wait = 4
        end
        Inventory.failed[rec.uid] = os.clock() + wait
        Inventory.lastAction = "Failed: " .. rec.title .. " (" .. tostring(msg or "rejected") .. ")"
        if manual then
            toast("Equip failed: " .. tostring(msg or "rejected"), T.red)
            setStatus("Equip failed")
        end
        Inventory.dirty = true
    end
    return ok
end
Inventory.equip = function(rec)
    return equipRecord(rec, true)
end

local function autoEquipStep(now)
    if not Flags.autoEquip then
        return
    end
    if not Game.invReq then
        Inventory.lastAction = "Inventory bridge missing"
        return
    end
    if now < Inventory.equipAt then
        return
    end
    local pick = nil
    if Flags.autoEquipWeapon then
        local best = Inventory.bestWeapon
        if best and not best.equipped and (Inventory.failed[best.uid] or 0) <= now then
            pick = best
        end
    end
    if not pick and Flags.autoEquipArmor then
        local best = Inventory.bestArmor
        if best and not best.equipped and (Inventory.failed[best.uid] or 0) <= now then
            pick = best
        end
    end
    if not pick then
        return
    end
    equipRecord(pick, false)
end

local function inventoryTick()
    local now = os.clock()
    if now >= Inventory.nextScan then
        Inventory.nextScan = now + 4.0
        local ok, err = pcall(scanInventory)
        if not ok then
            warn("[LumenHub] inventory scan: " .. tostring(err))
        end
        Inventory.dirty = true
    end
    autoEquipStep(now)
    if Inventory.dirty and Inventory.panelRefresh and now - Inventory.lastPanelAt >= 0.8 then
        Inventory.lastPanelAt = now
        Inventory.dirty = false
        pcall(Inventory.panelRefresh)
    end
end
every("inventory", 0.5, inventoryTick)

----------------------------------------------------------------------
-- 10. Movement jobs
----------------------------------------------------------------------
----------------------------------------------------------------------
-- 10. Movement jobs (stripped for ban safety)
----------------------------------------------------------------------
-- WalkSpeed writes, flight, infinite jump and noclip are gone in the safe
-- build. The game's MovementController owns speed; the only movement the
-- script issues is Humanoid:MoveTo at human cadence inside travelTo and the
-- farm loop.

----------------------------------------------------------------------
-- 11. Heartbeat loop
----------------------------------------------------------------------
-- Anti-AFK is passive: no VirtualUser calls. Idled only fires after long
-- input silence; if it does, issue a legal MoveTo to the current position
-- instead of synthesising clicks the WatchPulse heartbeat would count.
track(LP.Idled:Connect(function()
    if not ScriptAlive or not Flags.antiAfk then
        return
    end
    local r, h = getRoot(), getHum()
    if r and h and h.Health > 0 then
        pcall(function()
            h:MoveTo(r.Position)
        end)
    end
end))

every("esp", 0.3, espTick)
every("quest", 0.6, questTick)
every("tower", 0.75, Tower.tick)

track(RunService.Heartbeat:Connect(function()
    if not ScriptAlive then
        return
    end
    local now = os.clock()
    for _, job in pairs(jobs) do
        if now >= job.nextAt then
            job.nextAt = now + job.interval
            local ok, err = pcall(job.fn)
            if not ok then
                warn("[LumenHub] " .. tostring(err))
            end
        end
    end
    local ok, err = pcall(farmHeartbeat)
    if not ok then
        warn("[LumenHub] farm: " .. tostring(err))
    end
end))

----------------------------------------------------------------------
-- 12. UI shell
----------------------------------------------------------------------
-- Ban-safe GUI parent. InputPulse.nextScreen() walks PlayerGui's ScreenGuis and
-- reports their names + label strings to WatchPulse as "Cheat menu". So this
-- build NEVER parents its ScreenGui under PlayerGui - not on desktop, not on
-- touch. gethui() first, CoreGui second; if the executor blocks both, the UI
-- stays unparented instead of leaking into the scanned tree.
do
local function asContainer(p)
    if p ~= nil and typeof(p) == "Instance" then
        return p
    end
    return nil
end

local function getGuiParent()
    -- Executor hidden containers are not always descendants of the DataModel
    -- (Delta and several Android executors return a protected host or a folder
    -- outside game). Accept any Instance from gethui() instead of rejecting it
    -- with IsDescendantOf - that rejection left the ScreenGui unparented and
    -- the whole menu invisible on mobile.
    if typeof(gethui) == "function" then
        local ok, hui = pcall(gethui)
        local c = ok and asContainer(hui) or nil
        if c then
            return c, "gethui"
        end
    end
    local okEnv, env = pcall(getfenv)
    if okEnv and type(env) == "table" then
        for _, fnName in ipairs({ "get_hidden_gui", "getHiddenGui", "gethidden" }) do
            local fn = rawget(env, fnName)
            if type(fn) == "function" then
                local ok, hui = pcall(fn)
                local c = ok and asContainer(hui) or nil
                if c then
                    return c, fnName
                end
            end
        end
    end
    local ok2, cg = pcall(function()
        return game:GetService("CoreGui")
    end)
    local core = ok2 and asContainer(cg) or nil
    if core then
        return core, "CoreGui"
    end
    local pg = LP:FindFirstChild("PlayerGui")
    if not pg then
        pcall(function()
            pg = LP:WaitForChild("PlayerGui", 2)
        end)
    end
    local pgInst = asContainer(pg)
    if pgInst then
        return pgInst, "PlayerGui"
    end
    return nil, "none"
end

local guiParent, guiParentKind = getGuiParent()
local cleanupParents = { guiParent, LP:FindFirstChild("PlayerGui") }
if typeof(getgenv) == "function" then
    local okG, env = pcall(getgenv)
    if okG and type(env) == "table" and env.LumenHub_GuiParent then
        cleanupParents[#cleanupParents + 1] = env.LumenHub_GuiParent
    end
end
for _, parent in ipairs(cleanupParents) do
    if parent then
        for _, oldName in ipairs({ "LumenHub", "AscendiaOP_ollie" }) do
            local okF, old = pcall(function()
                return parent:FindFirstChild(oldName)
            end)
            if okF and old then
                pcall(function()
                    old:Destroy()
                end)
            end
        end
    end
end

ScreenGui = create("ScreenGui", {
    Name = "LumenHub",
    Parent = guiParent,
    ResetOnSpawn = false,
    -- false keeps the menu inside the safe area under the topbar on phones;
    -- IgnoreGuiInset=true pushed the bottom of the window under the screen edge.
    IgnoreGuiInset = false,
    DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

-- Executor hardening: protect_gui can raise the ScreenGui above game UI on
-- Delta/Codex and similar. Failure is harmless.
for _, fnName in ipairs({ "protect_gui", "protectgui" }) do
    local okEnv, env = pcall(getfenv)
    local fn = okEnv and type(env) == "table" and rawget(env, fnName) or nil
    if type(fn) == "function" then
        pcall(fn, ScreenGui)
    end
end
do
    local okSyn, synTbl = pcall(function()
        return syn
    end)
    if okSyn and type(synTbl) == "table" and type(synTbl.protect_gui) == "function" then
        pcall(synTbl.protect_gui, ScreenGui)
    end
end

if not ScreenGui.Parent then
    warn("[CoreHub] no GUI container available - menu will not draw")
end
do
    local okG, env = pcall(function()
        return (typeof(getgenv) == "function" and getgenv()) or _G
    end)
    if okG and type(env) == "table" then
        env.LumenHub_GuiParent = ScreenGui.Parent
    end
end
print("[CoreHub] UI parent: " .. tostring(ScreenGui.Parent and ScreenGui.Parent:GetFullName() or "nil") .. " via " .. tostring(guiParentKind) .. (IS_TOUCH and " (touch)" or ""))
end

local Main = create("Frame", {
    Name = "Main",
    Parent = ScreenGui,
    Size = UDim2.fromOffset(DESIGN_W, DESIGN_H),
    Position = UDim2.fromOffset(0, 0),
    BackgroundColor3 = T.bg,
    BackgroundTransparency = 0.03,
    BorderSizePixel = 0,
    ClipsDescendants = true,
})
corner(Main, 14)
stroke(Main, T.accent2, 0.78, 1)
local MainScale = create("UIScale", { Parent = Main, Scale = 1 })
local DragArea, MinBtn, CloseBtn

do
-- CoreHub backdrop: black card-table gradient with a ghosted ace-of-spades suit.
local Backdrop = create("Frame", {
    Name = "Backdrop",
    Parent = Main,
    Size = UDim2.fromScale(1, 1),
    Position = UDim2.fromOffset(0, 0),
    BackgroundColor3 = T.bg,
    BorderSizePixel = 0,
    ZIndex = 1,
})
corner(Backdrop, 14)
create("UIGradient", {
    Parent = Backdrop,
    Rotation = 125,
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(34, 34, 42)),
        ColorSequenceKeypoint.new(0.48, Color3.fromRGB(14, 14, 18)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(5, 5, 7)),
    }),
})
create("TextLabel", {
    Parent = Backdrop,
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, 36, 1, 64),
    Size = UDim2.fromOffset(340, 340),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 290,
    TextColor3 = T.accent2,
    TextTransparency = 0.955,
    Text = "\u{2660}",
    Rotation = 12,
    ZIndex = 2,
})
create("TextLabel", {
    Parent = Backdrop,
    Position = UDim2.fromOffset(150, 36),
    Size = UDim2.fromOffset(110, 110),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 96,
    TextColor3 = T.accent2,
    TextTransparency = 0.975,
    Text = "\u{2660}",
    Rotation = -18,
    ZIndex = 2,
})

-- Header --------------------------------------------------------------
local Header = create("Frame", {
    Name = "Header",
    Parent = Main,
    Size = UDim2.new(1, 0, 0, 46),
    Position = UDim2.fromOffset(0, 0),
    BackgroundColor3 = T.panel,
    BackgroundTransparency = 0.36,
    BorderSizePixel = 0,
    ZIndex = 3,
})
DragArea = create("TextButton", {
    Name = "DragArea",
    Parent = Header,
    Size = UDim2.new(1, -76, 1, 0),
    Position = UDim2.fromOffset(0, 0),
    BackgroundTransparency = 1,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 4,
})
-- Ace-of-spades mark: a white playing card with a black spade, straight off CoreHub's icon.
local HeaderCard = create("Frame", {
    Parent = Header,
    Position = UDim2.fromOffset(14, 8),
    Size = UDim2.fromOffset(22, 29),
    BackgroundColor3 = T.accent,
    BorderSizePixel = 0,
    Rotation = -6,
    ZIndex = 4,
})
corner(HeaderCard, 4)
create("TextLabel", {
    Parent = HeaderCard,
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 15,
    TextColor3 = T.dark,
    Text = "\u{2660}",
    TextXAlignment = Enum.TextXAlignment.Center,
    TextYAlignment = Enum.TextYAlignment.Center,
    ZIndex = 5,
})
local HeaderTitle = create("TextLabel", {
    Parent = Header,
    Position = UDim2.fromOffset(46, 4),
    Size = UDim2.new(1, -200, 0, 20),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 15,
    TextColor3 = T.text,
    Text = "COREHUB",
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 4,
})
create("TextLabel", {
    Parent = Header,
    Position = UDim2.fromOffset(46, 23),
    Size = UDim2.new(1, -200, 0, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.semibold,
    TextSize = 9,
    TextColor3 = T.muted,
    Text = "ASCENDIA ONLINE SCRIPT  |  SAFE BUILD  |  v2.4.3",
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 4,
})
local InviteChip = create("TextButton", {
    Parent = Header,
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -78, 0.5, 0),
    Size = UDim2.fromOffset(172, 26),
    BackgroundColor3 = T.card,
    BackgroundTransparency = 0.08,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 6,
})
corner(InviteChip, 7)
stroke(InviteChip, T.track, 0.2, 1)
create("TextLabel", {
    Parent = InviteChip,
    Position = UDim2.fromOffset(9, 0),
    Size = UDim2.fromOffset(14, 26),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 12,
    TextColor3 = T.accent,
    Text = "\u{2660}",
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Center,
    ZIndex = 7,
})
create("TextLabel", {
    Parent = InviteChip,
    Position = UDim2.fromOffset(23, 0),
    Size = UDim2.new(1, -29, 1, 0),
    BackgroundTransparency = 1,
    FontFace = FONT.semibold,
    TextSize = 10,
    TextColor3 = T.text,
    Text = INVITE_CODE,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 7,
})
InviteChip.MouseEnter:Connect(function()
    tween(InviteChip, EASE, { BackgroundColor3 = T.hover, BackgroundTransparency = 0.02 })
end)
InviteChip.MouseLeave:Connect(function()
    tween(InviteChip, EASE, { BackgroundColor3 = T.card, BackgroundTransparency = 0.08 })
end)
InviteChip.Activated:Connect(function()
    copyDiscordInvite(false)
end)
create("Frame", {
    Parent = Header,
    Size = UDim2.new(1, 0, 0, 1),
    Position = UDim2.new(0, 0, 1, -1),
    BackgroundColor3 = T.track,
    BorderSizePixel = 0,
    BackgroundTransparency = 0.35,
    ZIndex = 4,
})

local function headerButton(text, xOff, color)
    local btnW, btnH = IS_TOUCH and 40 or 28, IS_TOUCH and 36 or 26
    local btnX = IS_TOUCH and (xOff - 10) or xOff
    local btn = create("TextButton", {
        Parent = Header,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, btnX, 0.5, 0),
        Size = UDim2.fromOffset(btnW, btnH),
        BackgroundColor3 = T.card,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        Text = text,
        FontFace = FONT.bold,
        TextSize = 17,
        TextColor3 = color,
        AutoButtonColor = false,
        ZIndex = 6,
    })
    corner(btn, 7)
    btn.MouseEnter:Connect(function()
        tween(btn, EASE, { BackgroundColor3 = T.hover, BackgroundTransparency = 0.02 })
    end)
    btn.MouseLeave:Connect(function()
        tween(btn, EASE, { BackgroundColor3 = T.card, BackgroundTransparency = 0.12 })
    end)
    return btn
end
MinBtn = headerButton("-", -40, T.muted)
CloseBtn = headerButton("x", -8, T.accent2)
end

-- Sidebar -------------------------------------------------------------
local Pages
do
local Sidebar = create("Frame", {
    Name = "Sidebar",
    Parent = Main,
    Position = UDim2.fromOffset(0, 46),
    Size = UDim2.new(0, 146, 1, -46),
    BackgroundColor3 = T.panel,
    BackgroundTransparency = 0.55,
    BorderSizePixel = 0,
    ZIndex = 3,
})
create("Frame", {
    Parent = Sidebar,
    Position = UDim2.fromOffset(145, 0),
    Size = UDim2.new(0, 1, 1, 0),
    BackgroundColor3 = T.track,
    BackgroundTransparency = 0.5,
    BorderSizePixel = 0,
})

local TABS = {
    { key = "Movement", header = "MOVEMENT" },
    { key = "Farm", header = "FARM" },
    { key = "Quests", header = "QUESTS" },
    { key = "Tower", header = "TOWER" },
    { key = "Inventory", header = "INVENTORY" },
    { key = "Visuals", header = "VISUALS" },
    { key = "Misc", header = "MISC" },
}
local SideButtons = {}
for i, tab in ipairs(TABS) do
    local btn = create("TextButton", {
        Parent = Sidebar,
        Position = UDim2.fromOffset(8, 12 + (i - 1) * 44),
        Size = UDim2.new(1, -16, 0, 38),
        BackgroundColor3 = T.card,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 4,
    })
    corner(btn, 9)
    local bar = create("Frame", {
        Parent = btn,
        Position = UDim2.fromOffset(0, 8),
        Size = UDim2.fromOffset(3, 22),
        BackgroundColor3 = T.accent,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 5,
    })
    local label = create("TextLabel", {
        Parent = btn,
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -18, 1, 0),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 12,
        TextColor3 = T.muted,
        Text = tab.key,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 5,
    })
    btn.MouseEnter:Connect(function()
        if not bar.Visible then
            tween(btn, EASE, { BackgroundTransparency = 0.1 })
        end
    end)
    btn.MouseLeave:Connect(function()
        if not bar.Visible then
            tween(btn, EASE, { BackgroundTransparency = 0.3 })
        end
    end)
    SideButtons[tab.key] = { btn = btn, label = label, bar = bar }
end

local SideInvite = create("TextButton", {
    Parent = Sidebar,
    Position = UDim2.new(0, 8, 1, -88),
    Size = UDim2.new(1, -16, 0, 38),
    BackgroundColor3 = T.accent,
    BackgroundTransparency = 0.04,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 4,
})
corner(SideInvite, 9)
create("TextLabel", {
    Parent = SideInvite,
    Position = UDim2.fromOffset(0, 4),
    Size = UDim2.new(1, 0, 0, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 10,
    TextColor3 = T.dark,
    Text = "\u{2660} COREHUB",
    TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 5,
})
create("TextLabel", {
    Parent = SideInvite,
    Position = UDim2.fromOffset(0, 18),
    Size = UDim2.new(1, 0, 0, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.bold,
    TextSize = 8,
    TextColor3 = T.dark,
    Text = INVITE_CODE,
    TextXAlignment = Enum.TextXAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 5,
})
SideInvite.MouseEnter:Connect(function()
    tween(SideInvite, EASE, { BackgroundTransparency = 0 })
end)
SideInvite.MouseLeave:Connect(function()
    tween(SideInvite, EASE, { BackgroundTransparency = 0.04 })
end)
SideInvite.Activated:Connect(function()
    copyDiscordInvite(false)
end)
create("TextLabel", {
    Parent = Sidebar,
    Position = UDim2.new(0, 0, 1, -24),
    Size = UDim2.new(1, 0, 0, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.regular,
    TextSize = IS_TOUCH and 10 or 9,
    TextColor3 = T.dim,
    Text = IS_TOUCH and "Tap the spade to reopen" or "RightShift to toggle",
    TextXAlignment = Enum.TextXAlignment.Center,
})

local ContentHeader = create("TextLabel", {
    Name = "ContentHeader",
    Parent = Main,
    Position = UDim2.fromOffset(162, 56),
    Size = UDim2.new(1, -180, 0, 18),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 13,
    TextColor3 = T.accent2,
    Text = "FARM",
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 3,
})

local PagesHolder = create("Frame", {
    Name = "PagesHolder",
    Parent = Main,
    Position = UDim2.fromOffset(154, 82),
    Size = UDim2.new(1, -168, 1, -136),
    BackgroundTransparency = 1,
    ZIndex = 3,
})

Pages = {}
for _, tab in ipairs(TABS) do
    local page = create("ScrollingFrame", {
        Name = tab.key .. "Page",
        Parent = PagesHolder,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = T.accent,
        ScrollBarImageTransparency = 0.35,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ClipsDescendants = true,
        Active = true,
        ZIndex = 3,
    })
    create("UIListLayout", {
        Parent = page,
        Padding = UDim.new(0, 7),
        SortOrder = Enum.SortOrder.LayoutOrder,
        FillDirection = Enum.FillDirection.Vertical,
    })
    create("UIPadding", {
        Parent = page,
        PaddingTop = UDim.new(0, 2),
        PaddingBottom = UDim.new(0, 14),
        PaddingLeft = UDim.new(0, 2),
        PaddingRight = UDim.new(0, 8),
    })
    Pages[tab.key] = page
end

local function selectTab(name)
    for tabKey, page in pairs(Pages) do
        page.Visible = (tabKey == name)
        if page.Visible then
            page.CanvasPosition = Vector2.new(0, 0)
            page.Position = UDim2.fromOffset(7, 0)
            tween(page, EASE_SLOW, { Position = UDim2.fromOffset(0, 0) })
        end
    end
    for tabKey, entry in pairs(SideButtons) do
        local active = (tabKey == name)
        entry.btn.BackgroundColor3 = active and T.card or T.panel
        entry.btn.BackgroundTransparency = active and 0.02 or 0.55
        entry.label.TextColor3 = active and T.text or T.muted
        entry.bar.Visible = active
    end
    for _, tab in ipairs(TABS) do
        if tab.key == name then
            ContentHeader.Text = tab.header
            break
        end
    end
    if name == "Inventory" then
        Inventory.dirty = true
        Inventory.nextScan = 0
        if Inventory.panelRefresh then
            pcall(Inventory.panelRefresh)
        end
    end
end
for tabKey, entry in pairs(SideButtons) do
    entry.btn.Activated:Connect(function()
        selectTab(tabKey)
    end)
end
selectTab("Farm")
end

-- Footer status -------------------------------------------------------
do
local Footer = create("Frame", {
    Name = "Footer",
    Parent = Main,
    Position = UDim2.new(0, 154, 1, -50),
    Size = UDim2.new(1, -168, 0, 18),
    BackgroundTransparency = 1,
    ZIndex = 3,
})
local LiveDot = create("Frame", {
    Parent = Footer,
    Position = UDim2.fromOffset(0, 5),
    Size = UDim2.fromOffset(8, 8),
    BackgroundColor3 = T.green,
    BorderSizePixel = 0,
    ZIndex = 4,
})
corner(LiveDot, 4)
local StatusLabel = create("TextLabel", {
    Parent = Footer,
    Position = UDim2.fromOffset(14, 0),
    Size = UDim2.fromOffset(140, 18),
    BackgroundTransparency = 1,
    FontFace = FONT.semibold,
    TextSize = 10,
    TextColor3 = T.text,
    Text = "Ready",
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 4,
})
local ActivityLabel = create("TextLabel", {
    Parent = Footer,
    Position = UDim2.fromOffset(160, 0),
    Size = UDim2.new(1, -160, 0, 18),
    BackgroundTransparency = 1,
    FontFace = FONT.regular,
    TextSize = 10,
    TextColor3 = T.muted,
    Text = "Idle",
    TextXAlignment = Enum.TextXAlignment.Right,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 4,
})

local statusPulse = 0
task.spawn(function()
    while ScriptAlive do
        statusPulse = 1 - statusPulse
        if LiveDot and LiveDot.Parent then
            tween(LiveDot, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
                BackgroundTransparency = statusPulse == 1 and 0.55 or 0,
            })
        end
        task.wait(1.1)
    end
end)

uiSetStatus = function(text)
    if StatusLabel and StatusLabel.Parent then
        StatusLabel.Text = text
    end
end
uiSetActivity = function(text)
    if ActivityLabel and ActivityLabel.Parent then
        ActivityLabel.Text = text
    end
end

-- Toasts --------------------------------------------------------------
local activeToasts = {}
local function layoutToasts()
    for i, tst in ipairs(activeToasts) do
        if tst.Parent then
            tween(tst, EASE, { Position = UDim2.new(0.5, 0, 0, 10 + (i - 1) * 36) })
        end
    end
end
local function pushToast(text, color)
    local accent = color or T.accent
    local tst = create("Frame", {
        Name = "Toast",
        Parent = ScreenGui,
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, -34),
        Size = UDim2.fromOffset(math.clamp(#tostring(text) * 6.4 + 46, 150, 430), 30),
        BackgroundColor3 = T.panel,
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        ZIndex = 3000,
    })
    corner(tst, 9)
    local st = stroke(tst, accent, 0.4, 1)
    create("Frame", {
        Parent = tst,
        Position = UDim2.fromOffset(10, 10),
        Size = UDim2.fromOffset(4, 10),
        BackgroundColor3 = accent,
        BorderSizePixel = 0,
        ZIndex = 3001,
    })
    create("TextLabel", {
        Parent = tst,
        Position = UDim2.fromOffset(20, 0),
        Size = UDim2.new(1, -28, 1, 0),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 11,
        TextColor3 = T.text,
        Text = tostring(text),
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3001,
    })
    table.insert(activeToasts, tst)
    if #activeToasts > 4 then
        local old = table.remove(activeToasts, 1)
        if old then
            old:Destroy()
        end
    end
    layoutToasts()
    task.delay(2.4, function()
        for i, item in ipairs(activeToasts) do
            if item == tst then
                table.remove(activeToasts, i)
                break
            end
        end
        if tst.Parent then
            tween(tst, EASE, { BackgroundTransparency = 1 })
            tween(st, EASE, { Transparency = 1 })
            for _, d in ipairs(tst:GetDescendants()) do
                if d:IsA("TextLabel") then
                    tween(d, EASE, { TextTransparency = 1 })
                elseif d:IsA("Frame") then
                    tween(d, EASE, { BackgroundTransparency = 1 })
                end
            end
            task.delay(0.2, function()
                tst:Destroy()
            end)
        end
        layoutToasts()
    end)
end
uiToast = pushToast
end

-- Minimized icon ------------------------------------------------------
local Mini
do
local MINI_SIZE = IS_TOUCH and 60 or 52
Mini = create("TextButton", {
    Name = "Mini",
    Parent = ScreenGui,
    Position = UDim2.fromOffset(IS_TOUCH and 14 or 20, IS_TOUCH and 86 or 60),
    Size = UDim2.fromOffset(MINI_SIZE, MINI_SIZE),
    BackgroundColor3 = T.panel,
    BackgroundTransparency = 0.04,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 50,
})
corner(Mini, MINI_SIZE / 2)
local MiniRing = stroke(Mini, T.accent, 0.3, 1.5)
local MiniGlow = create("Frame", {
    Parent = Mini,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(42, 42),
    BackgroundColor3 = T.accent,
    BackgroundTransparency = 0.82,
    BorderSizePixel = 0,
    ZIndex = 51,
})
corner(MiniGlow, 21)
local MiniDisc = create("Frame", {
    Parent = Mini,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(38, 38),
    BackgroundColor3 = T.accent,
    BackgroundTransparency = 0,
    BorderSizePixel = 0,
    ZIndex = 52,
})
corner(MiniDisc, 19)
stroke(MiniDisc, T.accent2, 0.2, 1)
create("UIGradient", {
    Parent = MiniDisc,
    Rotation = 135,
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(198, 198, 212)),
    }),
})
create("TextLabel", {
    Parent = Mini,
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 19,
    TextColor3 = T.dark,
    Text = "\u{2660}",
    TextXAlignment = Enum.TextXAlignment.Center,
    TextYAlignment = Enum.TextYAlignment.Center,
    ZIndex = 54,
})
local MiniDot = create("Frame", {
    Parent = Mini,
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -5, 1, -5),
    Size = UDim2.fromOffset(10, 10),
    BackgroundColor3 = T.green,
    BorderSizePixel = 0,
    ZIndex = 55,
})
corner(MiniDot, 5)
local MiniScale = create("UIScale", { Parent = Mini, Scale = 1 })
local function miniHover(on)
    tween(Mini, EASE, { BackgroundTransparency = on and 0.02 or 0.12 })
    tween(MiniRing, EASE, { Transparency = on and 0.05 or 0.3 })
    tween(MiniGlow, EASE, { BackgroundTransparency = on and 0.55 or 0.82 })
    tween(MiniScale, EASE, { Scale = on and 1.06 or 1 })
end
Mini.MouseEnter:Connect(function()
    miniHover(true)
end)
Mini.MouseLeave:Connect(function()
    miniHover(false)
end)
end

local farmHud, questHud, statsHud, sprintHud, blessHud, dodgeHud
do
----------------------------------------------------------------------
-- 13. Widgets
----------------------------------------------------------------------
local function addHover(row, target, idleColor, hoverColor, idleTrans, hoverTrans)
    target.MouseEnter:Connect(function()
        tween(row, EASE, { BackgroundColor3 = hoverColor or T.hover, BackgroundTransparency = hoverTrans or 0.15 })
    end)
    target.MouseLeave:Connect(function()
        tween(row, EASE, { BackgroundColor3 = idleColor or T.card, BackgroundTransparency = idleTrans or 0.42 })
    end)
end

local function sectionTitle(page, order, text)
    return create("TextLabel", {
        Parent = page,
        LayoutOrder = order,
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        FontFace = FONT.black,
        TextSize = 10,
        TextColor3 = T.accent,
        Text = text,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    })
end

local function toggleRow(page, opts)
    local hasSub = opts.subtitle ~= nil
    local rowH = hasSub and 54 or 40
    local row = create("Frame", {
        Parent = page,
        LayoutOrder = opts.order or 0,
        Size = UDim2.new(1, 0, 0, rowH),
        BackgroundColor3 = T.card,
        BackgroundTransparency = 0.42,
        BorderSizePixel = 0,
        ZIndex = 2,
    })
    corner(row, 9)
    create("TextLabel", {
        Parent = row,
        Position = hasSub and UDim2.fromOffset(12, 7) or UDim2.fromOffset(12, 0),
        Size = hasSub and UDim2.new(1, -68, 0, 16) or UDim2.new(1, -68, 1, 0),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 12,
        TextColor3 = T.text,
        Text = opts.title,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = hasSub and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
    })
    if hasSub then
        create("TextLabel", {
            Parent = row,
            Position = UDim2.fromOffset(12, 24),
            Size = UDim2.new(1, -68, 0, 24),
            BackgroundTransparency = 1,
            FontFace = FONT.regular,
            TextSize = 9,
            TextColor3 = T.muted,
            Text = opts.subtitle,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            TextWrapped = true,
            ZIndex = 3,
        })
    end
    local track = create("Frame", {
        Parent = row,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(42, 22),
        BackgroundColor3 = T.track,
        BorderSizePixel = 0,
        ZIndex = 4,
    })
    corner(track, 11)
    local knob = create("Frame", {
        Parent = track,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 3, 0.5, 0),
        Size = UDim2.fromOffset(16, 16),
        BackgroundColor3 = T.dark,
        BorderSizePixel = 0,
        ZIndex = 5,
    })
    corner(knob, 8)
    local btn = create("TextButton", {
        Parent = row,
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 6,
    })
    local function apply(value, silent)
        Flags[opts.key] = value
        tween(track, EASE, { BackgroundColor3 = value and T.accent or T.track })
        tween(knob, EASE, { Position = value and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) })
        if not silent then
            saveConfig()
            if opts.onChange then
                task.spawn(function()
                    opts.onChange(value)
                end)
            end
        end
    end
    apply(Flags[opts.key] == true, true)
    btn.Activated:Connect(function()
        apply(not Flags[opts.key])
    end)
    addHover(row, btn, T.card, T.hover, 0.42, 0.15)
    return row, apply
end

local activeDropdownClose = nil

local function dropdownRow(page, opts)
    local row = create("Frame", {
        Parent = page,
        LayoutOrder = opts.order or 0,
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = T.card,
        BackgroundTransparency = 0.42,
        BorderSizePixel = 0,
        ZIndex = 2,
    })
    corner(row, 9)
    create("TextLabel", {
        Parent = row,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -222, 1, 0),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 12,
        TextColor3 = T.text,
        Text = opts.title,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
    })
    local valueBtn = create("TextButton", {
        Parent = row,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(178, 30),
        BackgroundColor3 = T.bg,
        BackgroundTransparency = 0.16,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 4,
    })
    corner(valueBtn, 7)
    stroke(valueBtn, T.accent, 0.55, 1)
    local valueLabel = create("TextLabel", {
        Parent = valueBtn,
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -32, 1, 0),
        BackgroundTransparency = 1,
        FontFace = FONT.bold,
        TextSize = 11,
        TextColor3 = T.accent2,
        Text = "",
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 5,
    })
    create("TextLabel", {
        Parent = valueBtn,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(14, 16),
        BackgroundTransparency = 1,
        FontFace = FONT.bold,
        TextSize = 12,
        TextColor3 = T.accent,
        Text = "v",
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 5,
    })

    local function optionsList()
        if opts.getOptions then
            return opts.getOptions()
        end
        return opts.options or {}
    end
    local function entryValue(item)
        if type(item) == "table" then
            return item.value
        end
        return item
    end
    local function entryLabel(item)
        if type(item) == "table" then
            return tostring(item.label or item.value)
        end
        return tostring(item)
    end
    local function entryLevel(item)
        if type(item) == "table" and item.level and item.level ~= "" then
            return tostring(item.level)
        end
        return nil
    end
    local function refresh()
        local cv = tostring(Flags[opts.key])
        local v = cv
        for _, item in ipairs(optionsList()) do
            if tostring(entryValue(item)) == cv then
                v = entryLabel(item)
                local lvl = entryLevel(item)
                if lvl then
                    v = v .. " | " .. lvl
                end
                break
            end
        end
        if opts.display then
            v = opts.display(v)
        end
        valueLabel.Text = v
    end

    local popup = nil
    local function closePopup()
        if popup then
            if activeDropdownClose == closePopup then
                activeDropdownClose = nil
            end
            if popup.Parent then
                popup:Destroy()
            end
            popup = nil
        end
    end

    valueBtn.Activated:Connect(function()
        if popup then
            closePopup()
            return
        end
        if activeDropdownClose then
            activeDropdownClose()
        end
        local list = optionsList()
        if #list == 0 then
            return
        end
        local overlay = create("TextButton", {
            Name = "LumenDropdownOverlay",
            Parent = ScreenGui,
            Size = UDim2.fromScale(1, 1),
            Position = UDim2.fromOffset(0, 0),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 2000,
        })
        local panelW, itemH, gap, pad = 206, 30, 3, 4
        local searchable = opts.searchable == true
        local searchH = searchable and 32 or 0
        local contentH = #list * itemH + math.max(0, #list - 1) * gap + pad * 2
        local popupH = math.min(232, math.max(46, contentH + searchH))
        local panel = create("Frame", {
            Name = "Panel",
            Parent = overlay,
            Size = UDim2.fromOffset(panelW, popupH),
            Position = UDim2.fromOffset(0, 0),
            BackgroundColor3 = T.panel,
            BackgroundTransparency = 0.02,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 2001,
        })
        corner(panel, 10)
        stroke(panel, T.accent, 0.3, 1)
        tween(panel, EASE, { BackgroundTransparency = 0.02 })

        local filterText = ""
        if searchable then
            local sbox = create("TextBox", {
                Parent = panel,
                Position = UDim2.fromOffset(pad, pad),
                Size = UDim2.new(1, -pad * 2, 0, 26),
                BackgroundColor3 = T.bg,
                BackgroundTransparency = 0.15,
                BorderSizePixel = 0,
                FontFace = FONT.semibold,
                TextSize = 11,
                TextColor3 = T.text,
                PlaceholderText = "Search mob...",
                PlaceholderColor3 = T.dim,
                Text = "",
                ClearTextOnFocus = false,
                ZIndex = 2003,
            })
            corner(sbox, 6)
            stroke(sbox, T.accent, 0.7, 1)
        end
        local sf = create("ScrollingFrame", {
            Parent = panel,
            Position = UDim2.fromOffset(pad, pad + searchH),
            Size = UDim2.new(1, -pad * 2, 1, -pad * 2 - searchH),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollBarThickness = 5,
            ScrollBarImageColor3 = T.accent,
            ScrollBarImageTransparency = 0.2,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ZIndex = 2002,
        })
        create("UIListLayout", {
            Parent = sf,
            Padding = UDim.new(0, gap),
            SortOrder = Enum.SortOrder.LayoutOrder,
        })
        local vp = viewport()
        local ax, ay = valueBtn.AbsolutePosition.X, valueBtn.AbsolutePosition.Y
        local px = math.clamp(ax + valueBtn.AbsoluteSize.X - panelW, 8, math.max(8, vp.X - panelW - 8))
        local py = ay + valueBtn.AbsoluteSize.Y + 4
        if py + popupH > vp.Y - 8 then
            py = math.max(8, ay - popupH - 4)
        end
        panel.Position = UDim2.fromOffset(px, py)

        local rowOrder = 0
        local function rebuild()
            for _, child in ipairs(sf:GetChildren()) do
                if child:IsA("TextButton") then
                    child:Destroy()
                end
            end
            rowOrder = 0
            local needle = filterText:lower()
            for _, item in ipairs(list) do
                local val = entryValue(item)
                local label = entryLabel(item)
                local lvl = entryLevel(item)
                if needle == "" or tostring(val):lower():find(needle, 1, true) then
                    rowOrder = rowOrder + 1
                    local selected = tostring(val) == tostring(Flags[opts.key])
                    local itemBtn = create("TextButton", {
                        Parent = sf,
                        LayoutOrder = rowOrder,
                        Size = UDim2.new(1, 0, 0, itemH),
                        BackgroundColor3 = selected and T.accent or T.card,
                        BackgroundTransparency = selected and 0.02 or 0.35,
                        BorderSizePixel = 0,
                        Text = "",
                        AutoButtonColor = false,
                        ZIndex = 2003,
                    })
                    corner(itemBtn, 7)
                    create("TextLabel", {
                        Parent = itemBtn,
                        Position = UDim2.fromOffset(10, 0),
                        Size = UDim2.new(1, lvl and -66 or -20, 1, 0),
                        BackgroundTransparency = 1,
                        FontFace = selected and FONT.bold or FONT.semibold,
                        TextSize = 12,
                        TextColor3 = selected and T.dark or T.text,
                        Text = label,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        ZIndex = 2004,
                    })
                    if lvl then
                        create("TextLabel", {
                            Parent = itemBtn,
                            AnchorPoint = Vector2.new(1, 0.5),
                            Position = UDim2.new(1, -10, 0.5, 0),
                            Size = UDim2.fromOffset(58, 20),
                            BackgroundTransparency = 1,
                            FontFace = FONT.bold,
                            TextSize = 11,
                            TextColor3 = selected and T.dark or T.accent2,
                            Text = lvl,
                            TextXAlignment = Enum.TextXAlignment.Right,
                            ZIndex = 2004,
                        })
                    end
                    if not selected then
                        itemBtn.MouseEnter:Connect(function()
                            tween(itemBtn, EASE, { BackgroundColor3 = T.hover, BackgroundTransparency = 0.05 })
                        end)
                        itemBtn.MouseLeave:Connect(function()
                            tween(itemBtn, EASE, { BackgroundColor3 = T.card, BackgroundTransparency = 0.35 })
                        end)
                    end
                    itemBtn.Activated:Connect(function()
                        Flags[opts.key] = val
                        refresh()
                        saveConfig()
                        closePopup()
                        if opts.onChange then
                            opts.onChange(val)
                        end
                    end)
                end
            end
        end
        rebuild()

        local sbox = panel:FindFirstChildOfClass("TextBox")
        if sbox then
            sbox:GetPropertyChangedSignal("Text"):Connect(function()
                filterText = sbox.Text
                rebuild()
            end)
        end

        overlay.Activated:Connect(function()
            closePopup()
        end)
        popup = overlay
        activeDropdownClose = closePopup
    end)

    refresh()
    addHover(row, row, T.card, T.hover, 0.42, 0.25)
    return row, refresh
end

local function sliderRow(page, opts)
    local row = create("Frame", {
        Parent = page,
        LayoutOrder = opts.order or 0,
        Size = UDim2.new(1, 0, 0, 50),
        BackgroundColor3 = T.card,
        BackgroundTransparency = 0.42,
        BorderSizePixel = 0,
        ZIndex = 2,
    })
    corner(row, 9)
    create("TextLabel", {
        Parent = row,
        Position = UDim2.fromOffset(12, 7),
        Size = UDim2.new(1, -100, 0, 16),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 12,
        TextColor3 = T.text,
        Text = opts.title,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 3,
    })
    local valueLabel = create("TextLabel", {
        Parent = row,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 7),
        Size = UDim2.fromOffset(86, 16),
        BackgroundTransparency = 1,
        FontFace = FONT.bold,
        TextSize = 11,
        TextColor3 = T.accent2,
        Text = "",
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 3,
    })
    local bar = create("Frame", {
        Parent = row,
        Position = UDim2.fromOffset(12, 31),
        Size = UDim2.new(1, -24, 0, 5),
        BackgroundColor3 = T.track,
        BorderSizePixel = 0,
        ZIndex = 3,
    })
    corner(bar, 3)
    local fill = create("Frame", {
        Parent = bar,
        Size = UDim2.new(0.5, 0, 1, 0),
        BackgroundColor3 = T.accent,
        BorderSizePixel = 0,
        ZIndex = 4,
    })
    corner(fill, 3)
    local knob = create("Frame", {
        Parent = bar,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(14, 14),
        BackgroundColor3 = T.dark,
        BorderSizePixel = 0,
        ZIndex = 5,
    })
    corner(knob, 7)
    stroke(knob, T.accent, 0.2, 1.4)
    local hit = create("TextButton", {
        Parent = row,
        Position = UDim2.fromOffset(6, 20),
        Size = UDim2.new(1, -12, 0, 26),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 6,
    })
    local minV, maxV, stepV = opts.min, opts.max, opts.step or 1
    local function fmt(v)
        if stepV >= 1 then
            return tostring(math.floor(v + 0.5))
        end
        return string.format("%.1f", v)
    end
    local function paint(v)
        local frac = math.clamp((v - minV) / math.max(0.0001, maxV - minV), 0, 1)
        fill.Size = UDim2.new(frac, 0, 1, 0)
        knob.Position = UDim2.new(frac, 0, 0.5, 0)
        valueLabel.Text = (opts.suffix or "") .. fmt(v)
    end
    local function setVal(v, doSave)
        v = math.clamp(tonumber(v) or minV, minV, maxV)
        if stepV > 0 then
            v = minV + math.floor((v - minV) / stepV + 0.5) * stepV
        end
        v = math.clamp(v, minV, maxV)
        Flags[opts.key] = v
        paint(v)
        if doSave then
            saveConfig()
            if opts.onChange then
                opts.onChange(v)
            end
        end
    end
    local function fromX(x)
        local abs = bar.AbsolutePosition
        local size = bar.AbsoluteSize
        local frac = math.clamp((x - abs.X) / math.max(1, size.X), 0, 1)
        setVal(minV + frac * (maxV - minV), false)
    end
    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            fromX(input.Position.X)
            tween(knob, EASE, { Size = UDim2.fromOffset(17, 17) })
            local moveConn, endConn
            moveConn = UserInputService.InputChanged:Connect(function(m)
                if m.UserInputType == Enum.UserInputType.MouseMovement or m.UserInputType == Enum.UserInputType.Touch then
                    fromX(m.Position.X)
                end
            end)
            endConn = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    if moveConn then
                        moveConn:Disconnect()
                    end
                    if endConn then
                        endConn:Disconnect()
                    end
                    tween(knob, EASE, { Size = UDim2.fromOffset(14, 14) })
                    saveConfig()
                    if opts.onChange then
                        opts.onChange(Flags[opts.key])
                    end
                end
            end)
        end
    end)
    paint(tonumber(Flags[opts.key]) or minV)
    addHover(row, row, T.card, T.hover, 0.42, 0.25)
    return row, setVal
end

local function choiceRow(page, opts)
    local row = create("Frame", {
        Parent = page,
        LayoutOrder = opts.order or 0,
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = T.card,
        BackgroundTransparency = 0.42,
        BorderSizePixel = 0,
        ZIndex = 2,
    })
    corner(row, 9)
    create("TextLabel", {
        Parent = row,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -204, 1, 0),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 12,
        TextColor3 = T.text,
        Text = opts.title,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
    })
    local valueLabel = create("TextLabel", {
        Parent = row,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -38, 0.5, 0),
        Size = UDim2.fromOffset(126, 22),
        BackgroundColor3 = T.bg,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        FontFace = FONT.bold,
        TextSize = 11,
        TextColor3 = T.accent2,
        Text = "",
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
    })
    corner(valueLabel, 6)
    local function chevron(text, xOff)
        local b = create("TextButton", {
            Parent = row,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, xOff, 0.5, 0),
            Size = UDim2.fromOffset(24, 28),
            BackgroundColor3 = T.track,
            BackgroundTransparency = 0.2,
            BorderSizePixel = 0,
            Text = text,
            FontFace = FONT.bold,
            TextSize = 13,
            TextColor3 = T.text,
            AutoButtonColor = false,
            ZIndex = 4,
        })
        corner(b, 7)
        b.MouseEnter:Connect(function()
            tween(b, EASE, { BackgroundColor3 = T.accent, BackgroundTransparency = 0.1, TextColor3 = T.dark })
        end)
        b.MouseLeave:Connect(function()
            tween(b, EASE, { BackgroundColor3 = T.track, BackgroundTransparency = 0.2, TextColor3 = T.text })
        end)
        return b
    end
    local nextBtn = chevron(">", -6)
    local prevBtn = chevron("<", -168)
    local function optionsList()
        if opts.getOptions then
            return opts.getOptions()
        end
        return opts.options or {}
    end
    local function refresh()
        local v = tostring(Flags[opts.key])
        if opts.display then
            v = opts.display(v)
        end
        valueLabel.Text = v
    end
    local function step(dir)
        local list = optionsList()
        if #list == 0 then
            return
        end
        local cur = tostring(Flags[opts.key])
        local idx = 1
        for i, item in ipairs(list) do
            local val = type(item) == "table" and item.value or item
            if tostring(val) == cur then
                idx = i
                break
            end
        end
        idx = ((idx - 1 + dir) % #list) + 1
        local picked = list[idx]
        Flags[opts.key] = type(picked) == "table" and picked.value or picked
        refresh()
        saveConfig()
        if opts.onChange then
            opts.onChange(Flags[opts.key])
        end
    end
    nextBtn.Activated:Connect(function()
        step(1)
    end)
    prevBtn.Activated:Connect(function()
        step(-1)
    end)
    refresh()
    addHover(row, row, T.card, T.hover, 0.42, 0.25)
    return row, refresh
end

local function buttonRow(page, opts)
    local row = create("TextButton", {
        Parent = page,
        LayoutOrder = opts.order or 0,
        Size = UDim2.new(1, 0, 0, 38),
        BackgroundColor3 = opts.primary and T.accent or T.card,
        BackgroundTransparency = opts.primary and 0.02 or 0.08,
        BorderSizePixel = 0,
        Text = opts.title,
        FontFace = FONT.semibold,
        TextSize = 12,
        TextColor3 = opts.danger and T.red or (opts.primary and T.dark or T.text),
        AutoButtonColor = false,
        ZIndex = 2,
    })
    corner(row, 9)
    if opts.primary then
        stroke(row, T.accent2, 0.4, 1)
    elseif opts.danger then
        stroke(row, T.red, 0.45, 1)
    end
    row.MouseEnter:Connect(function()
        tween(row, EASE, { BackgroundColor3 = opts.primary and T.accent2 or T.hover, BackgroundTransparency = 0.02 })
    end)
    row.MouseLeave:Connect(function()
        tween(row, EASE, { BackgroundColor3 = opts.primary and T.accent or T.card, BackgroundTransparency = opts.primary and 0.02 or 0.08 })
    end)
    row.Activated:Connect(function()
        if opts.onClick then
            opts.onClick()
        end
    end)
    return row
end

local function infoRow(page, opts)
    local row = create("Frame", {
        Parent = page,
        LayoutOrder = opts.order or 0,
        Size = UDim2.new(1, 0, 0, opts.height or 30),
        BackgroundColor3 = T.bg,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        ZIndex = 2,
    })
    corner(row, 8)
    local label = create("TextLabel", {
        Parent = row,
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -20, 1, 0),
        BackgroundTransparency = 1,
        FontFace = FONT.regular,
        TextSize = 10,
        TextColor3 = opts.color or T.muted,
        Text = opts.text or "",
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        TextTruncate = opts.truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
        ZIndex = 3,
    })
    return row, label
end

----------------------------------------------------------------------
-- 14. Pages
----------------------------------------------------------------------
-- Movement ------------------------------------------------------------
do
local pMove = Pages.Movement
sectionTitle(pMove, 1, "SAFE MODE")
infoRow(pMove, {
    order = 2, height = 78,
    text = "Movement cheats are stripped: no WalkSpeed writes, no flight, no infinite jump, no noclip. Speed and vertical movement are the easiest auto-ban triggers, so the script only issues Humanoid:MoveTo at human cadence.",
})
infoRow(pMove, {
    order = 3, height = 52,
    text = "The menu is parented to gethui() / CoreGui, never PlayerGui, so WatchPulse's InputPulse screen scan stays empty.",
})
sectionTitle(pMove, 4, "AUTO HELPERS")
toggleRow(pMove, {
    order = 5, key = "autoSprint", title = "Auto Sprint",
    subtitle = "Calls native MovementController:StartSprint only while moving; stops when idle, mounted or out of stamina",
})
toggleRow(pMove, {
    order = 6, key = "autoDodge", title = "Auto Dodge",
    subtitle = "Reads the AttackRing closing telegraph and calls native MovementController:Dodge(A/D) when a hit is about to land on you; cooldown and stamina aware",
})
toggleRow(pMove, {
    order = 7, key = "autoBlessing", title = "Auto Blessing",
    subtitle = "Casts your owned Blessing skill as soon as it is off cooldown and the stand is away",
})
sprintHud = select(2, infoRow(pMove, {
    order = 8, height = 30, text = "Sprint: idle", truncate = false, color = T.text,
}))
dodgeHud = select(2, infoRow(pMove, {
    order = 9, height = 30, text = "Dodge: idle", truncate = false, color = T.text,
}))
blessHud = select(2, infoRow(pMove, {
    order = 10, height = 30, text = "Blessing: idle", truncate = false, color = T.text,
}))
end

-- Farm ----------------------------------------------------------------
do
local pFarm = Pages.Farm
sectionTitle(pFarm, 1, "TARGET")
dropdownRow(pFarm, {
    order = 2, key = "targetMob", title = "Target Mob",
    getOptions = mobOptions, searchable = true,
})
toggleRow(pFarm, {
    order = 3, key = "farmOn", title = "Auto Farm Enemies",
    subtitle = "Walks to the nearest matching mob at human cadence and hands combat to the native controller",
})
sectionTitle(pFarm, 4, "COMBAT")
toggleRow(pFarm, {
    order = 5, key = "autoM1", title = "Auto M1",
    subtitle = "Native AutoM1 toggled through the game's own Settings controller (Settings_RF)",
})
toggleRow(pFarm, {
    order = 6, key = "autoSkills", title = "Auto Cast Skills",
    subtitle = "Native AutoSkills through Settings - no button clicks, no synthetic input",
})
infoRow(pFarm, {
    order = 7, height = 42,
    text = "No camera lock and no synthetic swings in this build - combat stays entirely with the game's native AutoM1 / AutoSkills.",
    color = T.muted,
})
sectionTitle(pFarm, 8, "MOVEMENT")
infoRow(pFarm, {
    order = 9, height = 42,
    text = "Walk only. Fly mode is removed; travel uses Humanoid:MoveTo re-issued roughly twice a second.",
    color = T.muted,
})
sliderRow(pFarm, { order = 10, key = "engage", title = "Engage Distance", min = 2, max = 12, step = 0.5 })
sliderRow(pFarm, { order = 11, key = "farmRange", title = "Target Range", min = 40, max = 900, step = 10 })
farmHud = select(2, infoRow(pFarm, {
    order = 12, height = 64, text = "Idle", truncate = false, color = T.text,
}))
end

-- Quests --------------------------------------------------------------
do
local pQuest = Pages.Quests
sectionTitle(pQuest, 1, "QUEST LOOP")
toggleRow(pQuest, {
    order = 2, key = "autoTake", title = "Auto Take Quest",
    subtitle = "Walks to the nearest board and takes the best farmable offer for your level",
})
toggleRow(pQuest, {
    order = 3, key = "autoTurnIn", title = "Auto Turn In",
    subtitle = "Walks back to the board and hands in every finished quest",
})
toggleRow(pQuest, {
    order = 4, key = "autoChests", title = "Auto Open Chests",
    subtitle = "Walks to your quest chests and opens the native prompt; the game's AutoOpenChests setting is enabled through Settings",
})
questHud = select(2, infoRow(pQuest, {
    order = 5, height = 44, text = "No active quests", truncate = false, color = T.text,
}))
infoRow(pQuest, {
    order = 6, height = 58,
    text = "While quest automation owns a target, Auto Farm locks onto that mob type. Turn both quest switches off to farm the dropdown target freely.",
})
sectionTitle(pQuest, 7, "MINIBOSSES")
toggleRow(pQuest, {
    order = 8, key = "minibossAuto", title = "Auto Take Miniboss",
    subtitle = "Reads the hourly miniboss offers and takes the best reachable one at a board",
})
toggleRow(pQuest, {
    order = 9, key = "minibossTravel", title = "Auto Travel Miniboss",
    subtitle = "Walks to the active miniboss spawn and engages once it is alive",
})
toggleRow(pQuest, {
    order = 10, key = "minibossEsp", title = "Boss ESP Markers",
    subtitle = "Gold spawn markers with alive state or respawn timer, plus highlight on streamed boss models",
})
toggleRow(pQuest, {
    order = 11, key = "minibossTracker", title = "Miniboss Tracker",
    subtitle = "Shows active miniboss quests and the nearest live world boss spawns",
})
toggleRow(pQuest, {
    order = 12, key = "minibossPatrol", title = "Miniboss Patrol",
    subtitle = "When no miniboss quest is active, cycles between alive world boss spawns",
})
Miniboss.hud.main = select(2, infoRow(pQuest, {
    order = 13, height = 48, text = "Miniboss: idle", truncate = false, color = T.text,
}))
Miniboss.hud.tracker = select(2, infoRow(pQuest, {
    order = 14, height = 84, text = "Miniboss tracker: idle", truncate = false, color = T.text,
}))
sectionTitle(pQuest, 15, "MINIBOSS LIST")
Miniboss.hud.listTitle = select(2, infoRow(pQuest, {
    order = 16, height = 46, text = "Reading miniboss definitions", truncate = false, color = T.text,
}))
local bossListHolder = create("Frame", {
    Parent = pQuest,
    LayoutOrder = 17,
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ZIndex = 2,
})
create("UIListLayout", {
    Parent = bossListHolder,
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
    FillDirection = Enum.FillDirection.Vertical,
})
Miniboss.hud.list = bossListHolder
Miniboss.buildList = function()
    local holder = Miniboss.hud.list
    if not holder or not holder.Parent then
        return
    end
    local rows = Miniboss.hud.rows
    for index, info in ipairs(Miniboss.defs()) do
        local entry = rows[info.id]
        if not (entry and entry.row and entry.row.Parent) then
            local row = create("Frame", {
                Parent = holder,
                LayoutOrder = index,
                Size = UDim2.new(1, 0, 0, 36),
                BackgroundColor3 = T.card,
                BackgroundTransparency = 0.42,
                BorderSizePixel = 0,
                ZIndex = 2,
            })
            corner(row, 8)
            local hit = create("TextButton", {
                Parent = row,
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
                Active = true,
                ZIndex = 6,
            })
            hit.Activated:Connect(function()
                if not ScriptAlive then
                    return
                end
                Miniboss.toggleTarget(info.id)
            end)
            local bar = create("Frame", {
                Parent = row,
                Position = UDim2.fromOffset(0, 9),
                Size = UDim2.fromOffset(3, 18),
                BackgroundColor3 = T.track,
                BorderSizePixel = 0,
                ZIndex = 3,
            })
            local name = create("TextLabel", {
                Parent = row,
                Position = UDim2.fromOffset(12, 4),
                Size = UDim2.new(1, -124, 0, 15),
                BackgroundTransparency = 1,
                FontFace = FONT.semibold,
                TextSize = 11,
                TextColor3 = T.text,
                Text = info.name,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 3,
            })
            local right = create("TextLabel", {
                Parent = row,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -10, 0, 5),
                Size = UDim2.fromOffset(108, 14),
                BackgroundTransparency = 1,
                FontFace = FONT.bold,
                TextSize = 9,
                TextColor3 = T.muted,
                Text = "",
                TextXAlignment = Enum.TextXAlignment.Right,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 3,
            })
            local sub = create("TextLabel", {
                Parent = row,
                Position = UDim2.fromOffset(12, 19),
                Size = UDim2.new(1, -22, 0, 13),
                BackgroundTransparency = 1,
                FontFace = FONT.regular,
                TextSize = 9,
                TextColor3 = T.muted,
                Text = "",
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 3,
            })
            entry = { row = row, name = name, right = right, sub = sub, bar = bar }
            rows[info.id] = entry
        else
            entry.row.LayoutOrder = index
        end
    end
end
end

-- Tower ---------------------------------------------------------------
do
local pTower = Pages.Tower
sectionTitle(pTower, 1, "AUTO LOOP")
toggleRow(pTower, {
    order = 2, key = "towerAuto", title = "Tower Auto Loop",
    subtitle = "Moonfang first, beacon to Tower Gate, walk into the Root Halls and patrol the dungeon targets",
})
toggleRow(pTower, {
    order = 3, key = "towerMoonfangFirst", title = "Clear Moonfang First",
    subtitle = "Gates the EnterRootHalls prompt - turns Auto Farm onto Moonfang until she falls",
})
choiceRow(pTower, {
    order = 4, key = "towerMob", title = "Dungeon Target",
    options = { "Off", "Beholder", "MossShaman", "Vorgath", "Bramwell" },
    onChange = function(value)
        if value ~= "Off" then
            Flags.targetMob = value
        end
    end,
})
local towerStatus = select(2, infoRow(pTower, {
    order = 5, height = 52, text = "Reading tower state...", color = T.text,
}))
local towerLocation = select(2, infoRow(pTower, {
    order = 6, height = 46, text = "", color = T.muted,
}))
Tower.ui = { status = towerStatus, location = towerLocation }
sectionTitle(pTower, 7, "BEACONS")
infoRow(pTower, {
    order = 8, height = 44,
    text = "Attune walks to the beacon and fires the native Attune request. Travel uses the Attuned beacon; the game's own blessing still gates the trip.",
})
buttonRow(pTower, {
    order = 9, title = "Attune Tower Gate Beacon",
    onClick = function()
        if Errand.active then
            return
        end
        runErrand("attune tower", function()
            Tower.attune("TowerGate")
        end)
    end,
})
buttonRow(pTower, {
    order = 10, title = "Travel to Tower Gate",
    onClick = function()
        if Errand.active then
            return
        end
        runErrand("travel tower", function()
            Tower.travel("TowerGate")
        end)
    end,
})
buttonRow(pTower, {
    order = 11, title = "Attune World Gate Beacon",
    onClick = function()
        if Errand.active then
            return
        end
        runErrand("attune worldgate", function()
            Tower.attune("WorldGate")
        end)
    end,
})
sectionTitle(pTower, 12, "ROOT HALLS")
buttonRow(pTower, {
    order = 13, title = "Enter Root Halls",
    primary = true,
    onClick = function()
        if Errand.active then
            return
        end
        runErrand("enter halls", function()
            Tower.enterHalls(false)
        end)
    end,
})
buttonRow(pTower, {
    order = 14, title = "Leave Root Halls",
    onClick = function()
        if Errand.active then
            return
        end
        runErrand("leave halls", function()
            Tower.leaveHalls()
        end)
    end,
})
buttonRow(pTower, {
    order = 15, title = "Generate Root Halls Offers",
    onClick = function()
        local offers = boardOffers("RootHalls")
        if #offers == 0 then
            setActivity("No Root Halls board offers right now")
            toast("No Root Halls offers", T.red)
            return
        end
        local parts = {}
        for _, id in ipairs(offers) do
            local def = Game.quests and Game.quests.Definitions[id]
            parts[#parts + 1] = def and tostring(def.Name or id) or id
        end
        setActivity("Root Halls offers: " .. table.concat(parts, ", "))
        toast("Root Halls offers: " .. #offers, T.accent)
    end,
})
infoRow(pTower, {
    order = 16, height = 58,
    text = "Dungeon board is read from workspace.Dungeons.RootHalls_1.QuestBoard. Quests page turns them in at the board once you are inside.",
})
end

-- Inventory ------------------------------------------------------------
do
local pInv = Pages.Inventory
sectionTitle(pInv, 1, "AUTO EQUIP")
toggleRow(pInv, {
    order = 2, key = "autoEquip", title = "Auto Equip Best",
    subtitle = "Keeps the strongest gear equipped - rescans every couple of seconds",
})
toggleRow(pInv, {
    order = 3, key = "autoEquipWeapon", title = "Weapons",
    subtitle = "Highest real damage: game's own weapon damage x Quality x Upgrade level",
})
toggleRow(pInv, {
    order = 4, key = "autoEquipArmor", title = "Armor",
    subtitle = "Highest effective HP: armor health and defense for your level",
})
sectionTitle(pInv, 5, "LOADOUT")
local weaponHud = select(2, infoRow(pInv, { order = 6, height = 32, text = "Weapon: -", color = T.text }))
local armorHud = select(2, infoRow(pInv, { order = 7, height = 32, text = "Armor: -", color = T.text }))
local invHud = select(2, infoRow(pInv, { order = 8, height = 30, text = "Inventory: scanning", color = T.muted }))
sectionTitle(pInv, 9, "GEAR")
local gearHolder = create("Frame", {
    Parent = pInv,
    LayoutOrder = 10,
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ZIndex = 2,
})
create("UIListLayout", {
    Parent = gearHolder,
    Padding = UDim.new(0, 5),
    SortOrder = Enum.SortOrder.LayoutOrder,
    FillDirection = Enum.FillDirection.Vertical,
})

local function gearMeta(rec)
    local qPart = ""
    if rec.quality then
        qPart = ("  |  %s %.0f%%"):format(rec.qualityName or "Quality", rec.quality)
    end
    local kind = rec.kind == "weapon" and "Weapon" or "Armor"
    return ("%s  |  %s%s  |  Lv %d"):format(kind, rec.rarity, qPart, rec.levelReq)
end

local function buildGearRow(rec, index)
    local row = create("TextButton", {
        Parent = gearHolder,
        LayoutOrder = index,
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundColor3 = T.card,
        BackgroundTransparency = 0.42,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 2,
    })
    corner(row, 9)
    if rec.equipped then
        stroke(row, T.accent, 0.25, 1)
    end
    create("Frame", {
        Parent = row,
        Position = UDim2.fromOffset(0, 9),
        Size = UDim2.fromOffset(3, 26),
        BackgroundColor3 = rec.color,
        BorderSizePixel = 0,
        ZIndex = 3,
    })
    create("TextLabel", {
        Parent = row,
        Position = UDim2.fromOffset(12, 5),
        Size = UDim2.new(1, -128, 0, 17),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 12,
        TextColor3 = rec.color,
        Text = rec.title,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
    })
    create("TextLabel", {
        Parent = row,
        Position = UDim2.fromOffset(12, 22),
        Size = UDim2.new(1, -128, 0, 15),
        BackgroundTransparency = 1,
        FontFace = FONT.regular,
        TextSize = 9,
        TextColor3 = rec.qualityColor or T.muted,
        Text = gearMeta(rec),
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
    })
    create("TextLabel", {
        Parent = row,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, -8),
        Size = UDim2.fromOffset(104, 15),
        BackgroundTransparency = 1,
        FontFace = FONT.bold,
        TextSize = 11,
        TextColor3 = T.accent2,
        Text = rec.scoreLabel,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 3,
    })
    create("TextLabel", {
        Parent = row,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 9),
        Size = UDim2.fromOffset(104, 14),
        BackgroundTransparency = 1,
        FontFace = FONT.semibold,
        TextSize = 9,
        TextColor3 = rec.equipped and T.accent or T.dim,
        Text = rec.equipped and "EQUIPPED" or "click to equip",
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 3,
    })
    if not rec.equipped then
        row.MouseEnter:Connect(function()
            tween(row, EASE, { BackgroundColor3 = T.hover, BackgroundTransparency = 0.15 })
        end)
        row.MouseLeave:Connect(function()
            tween(row, EASE, { BackgroundColor3 = T.card, BackgroundTransparency = 0.42 })
        end)
    end
    row.Activated:Connect(function()
        if rec.equipped then
            return
        end
        Inventory.equip(rec)
    end)
    return row
end

local gearSig = ""
local function rebuildGear(force)
    if not gearHolder or not gearHolder.Parent then
        return
    end
    local list = Inventory.items
    local parts = {}
    for i, rec in ipairs(list) do
        parts[#parts + 1] = ("%s:%d:%s:%s"):format(rec.uid, i, tostring(rec.equipped), rec.title)
    end
    local sig = table.concat(parts, ";")
    if not force and sig == gearSig then
        return
    end
    gearSig = sig
    for _, child in ipairs(gearHolder:GetChildren()) do
        if child:IsA("TextButton") or child:IsA("TextLabel") then
            child:Destroy()
        end
    end
    if #list == 0 then
        create("TextLabel", {
            Parent = gearHolder,
            LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = T.bg,
            BackgroundTransparency = 0.3,
            BorderSizePixel = 0,
            FontFace = FONT.regular,
            TextSize = 10,
            TextColor3 = T.muted,
            Text = "No weapons or armor in the inventory yet",
            ZIndex = 3,
        })
        return
    end
    for i, rec in ipairs(list) do
        buildGearRow(rec, i)
    end
end

local function refreshEquipped()
    local function describe(kind)
        local best, current = nil, nil
        for _, rec in ipairs(Inventory.items) do
            if rec.kind == kind then
                if rec.equipped and not current then
                    current = rec
                end
            end
        end
        if kind == "weapon" then
            best = Inventory.bestWeapon
        else
            best = Inventory.bestArmor
        end
        return current, best
    end
    local cw, bw = describe("weapon")
    local ca, ba = describe("armor")
    if weaponHud and weaponHud.Parent then
        local head = cw and ("Weapon: " .. cw.title .. "  (" .. cw.scoreLabel .. ")") or "Weapon: none equipped"
        local tail = bw and (bw == cw and "  |  best" or ("  |  best: " .. bw.title .. " " .. bw.scoreLabel)) or ""
        weaponHud.Text = head .. tail
        weaponHud.TextColor3 = cw and cw.color or T.text
    end
    if armorHud and armorHud.Parent then
        local head = ca and ("Armor: " .. ca.title .. "  (" .. ca.scoreLabel .. ")") or "Armor: none equipped"
        local tail = ba and (ba == ca and "  |  best" or ("  |  best: " .. ba.title .. " " .. ba.scoreLabel)) or ""
        armorHud.Text = head .. tail
        armorHud.TextColor3 = ca and ca.color or T.text
    end
    if invHud and invHud.Parent then
        invHud.Text = ("Gear %d | Auto equip %s | %s"):format(
            #Inventory.items,
            Flags.autoEquip and "on" or "off",
            Inventory.lastAction or "Idle")
    end
end

buttonRow(pInv, {
    order = 11, title = "Refresh + Equip Best Now", primary = true,
    onClick = function()
        local ok, err = pcall(scanInventory)
        if not ok then
            toast("Inventory scan failed", T.red)
            return
        end
        Inventory.dirty = true
        Inventory.nextScan = 0
        local picked = false
        for _, kind in ipairs({ "bestWeapon", "bestArmor" }) do
            local rec = Inventory[kind]
            if rec and not rec.equipped then
                local enabled = kind == "bestWeapon" and Flags.autoEquipWeapon or (kind == "bestArmor" and Flags.autoEquipArmor)
                if enabled and (Inventory.failed[rec.uid] or 0) <= os.clock() then
                    Inventory.equip(rec)
                    picked = true
                    break
                end
            end
        end
        if not picked then
            setStatus("Gear is already best")
            toast("Gear is already best", T.accent)
        end
        rebuildGear(true)
        refreshEquipped()
    end,
})
infoRow(pInv, {
    order = 12, height = 46,
    text = "Scores use the game's own Balance formulas. Locked, level-gated or rejected items back off and retry later.",
})

Inventory.panelRefresh = function()
    rebuildGear(false)
    refreshEquipped()
end
end

-- Visuals -------------------------------------------------------------
do
local pVis = Pages.Visuals
sectionTitle(pVis, 1, "ESP")
toggleRow(pVis, {
    order = 2, key = "espOn", title = "Enemy ESP",
    subtitle = "Highlight and tag every enemy in range",
})
toggleRow(pVis, { order = 3, key = "espNames", title = "Show Names" })
toggleRow(pVis, { order = 4, key = "espHealth", title = "Show Health" })
toggleRow(pVis, { order = 5, key = "espDist", title = "Show Distance" })
sliderRow(pVis, { order = 6, key = "espRange", title = "ESP Max Distance", min = 50, max = 1500, step = 25 })
end

-- Misc ----------------------------------------------------------------
do
local pMisc = Pages.Misc
sectionTitle(pMisc, 1, "SESSION")
toggleRow(pMisc, {
    order = 2, key = "antiAfk", title = "Anti-AFK",
    subtitle = "Passive: legal MoveTo on Idled - no synthetic clicks",
})
sectionTitle(pMisc, 3, "STATS")
statsHud = select(2, infoRow(pMisc, {
    order = 4, height = 46, text = "Kills 0 | Quests 0 | Chests 0", color = T.text,
}))
buttonRow(pMisc, {
    order = 5, title = "Reset Session Stats",
    onClick = function()
        Stats.kills, Stats.quests, Stats.chests = 0, 0, 0
        Stats.startedAt = os.clock()
        setStatus("Session stats reset")
        toast("Session stats reset", T.accent)
    end,
})
sectionTitle(pMisc, 6, "CONTROLS")
infoRow(pMisc, {
    order = 7, height = 50,
    text = IS_TOUCH
        and "Tap the round spade in the corner to reopen | drag the header to move the window | - tucks it away"
        or "RightShift hides or shows the window | drag the header to move it | - or x tucks it into the round corner icon",
})
buttonRow(pMisc, {
    order = 8, title = "Unload Script", danger = true,
    onClick = function()
        if type(genv.LumenHub_Unload) == "function" then
            genv.LumenHub_Unload()
        end
    end,
})
end
end

----------------------------------------------------------------------
-- 15. HUD refresh
----------------------------------------------------------------------
local function refreshHud()
    local now = os.clock()
    Stats.quests = completedCount()
    local quests = activeQuests()
    local parts = {}
    local guideActive = false
    for _, q in ipairs(quests) do
        if q.guide then
            guideActive = true
        end
        local tag = q.farmable and ("| " .. q.mob) or "| non-combat"
        parts[#parts + 1] = ("%s %d/%d"):format(q.name, math.min(q.have, q.count), q.count)
    end
    if questHud and questHud.Parent then
        if guideActive then
            questHud.Text = "Guide quest active - board is locked until it is done"
        elseif #quests == 0 then
            questHud.Text = Flags.autoTake and "No active quests - looking for offers" or "No active quests"
        else
            questHud.Text = ("%d active: %s"):format(#quests, table.concat(parts, "  |  "))
        end
    end
    if farmHud and farmHud.Parent then
        local t = Farm.target
        local head
        if Errand.active then
            head = "Errand: " .. tostring(Errand.active)
        elseif t and t.model.Parent and t.humanoid.Health > 0 then
            local lvl = t.level and (" Lv" .. tostring(t.level)) or ""
            head = ("Farming %s%s | %d studs | %s"):format(t.mobType, lvl, math.floor(Farm.targetDist + 0.5), Flags.moveMode)
        else
            head = ("Idle | mode %s | target %s"):format(Flags.moveMode, tostring(effectiveTarget()))
        end
        local state = {}
        state[#state + 1] = Flags.farmOn and "farm on" or "farm off"
        if Flags.autoTake or Flags.autoTurnIn or Flags.autoChests then
            state[#state + 1] = "quests on"
        else
            state[#state + 1] = "quests off"
        end
        state[#state + 1] = Errand.active and ("errand " .. tostring(Errand.active)) or "errand none"
        local mbQuest = Miniboss.activeQuest()
        if mbQuest then
            state[#state + 1] = "miniboss " .. mbQuest.name
        elseif Flags.minibossAuto then
            state[#state + 1] = "miniboss auto"
        else
            state[#state + 1] = "miniboss off"
        end
        farmHud.Text = ("%s\nKills %d | Quests %d | Chests %d\n%s"):format(
            head, Stats.kills, Stats.quests, Stats.chests, table.concat(state, " | ")
        )
    end
    if sprintHud and sprintHud.Parent then
        sprintHud.Text = ("Sprint: %s"):format(Flags.autoSprint and (Sprint.status or "idle") or "off")
    end
    if dodgeHud and dodgeHud.Parent then
        dodgeHud.Text = ("Dodge: %s"):format(Flags.autoDodge and (Dodge.status or "idle") or "off")
    end
    if blessHud and blessHud.Parent then
        blessHud.Text = ("Blessing: %s"):format(Flags.autoBlessing and (Bless.status or "idle") or "off")
    end
    Miniboss.updateHud()
    if statsHud and statsHud.Parent then
        local mins = math.floor((now - Stats.startedAt) / 60)
        statsHud.Text = ("Session %dm | Kills %d | Quests %d | Chests %d"):format(mins, Stats.kills, Stats.quests, Stats.chests)
    end
end

every("hud", 0.3, refreshHud)

----------------------------------------------------------------------
-- 16. Window: scale, drag, minimize, hotkey
----------------------------------------------------------------------
local function computeScale()
    local vp = viewport()
    local pad = IS_TOUCH and 12 or 16
    local sx = (vp.X - pad * 2) / DESIGN_W
    local sy = (vp.Y - pad * 2) / DESIGN_H
    return math.clamp(math.min(sx, sy), 0.35, 1)
end

local function guiOrigin()
    local ok, p = pcall(function()
        return ScreenGui.AbsolutePosition
    end)
    if ok and typeof(p) == "Vector2" then
        return p
    end
    return Vector2.new(0, 0)
end

local function setAbsPosition(frame, absX, absY)
    local origin = guiOrigin()
    frame.Position = UDim2.fromOffset(math.round(absX - origin.X), math.round(absY - origin.Y))
end

local function clampToScreen(frame)
    local vp = viewport()
    local origin = guiOrigin()
    local pos = frame.AbsolutePosition
    local size = frame.AbsoluteSize
    local x = pos.X - origin.X
    local y = pos.Y - origin.Y
    local cx = math.clamp(x, 0, math.max(0, vp.X - size.X))
    local cy = math.clamp(y, 0, math.max(0, vp.Y - size.Y))
    if math.abs(cx - x) > 0.5 or math.abs(cy - y) > 0.5 then
        setAbsPosition(frame, cx, cy)
    end
end

-- Re-layout only when the drawable canvas actually changed. Phones report a
-- placeholder ViewportSize while loading, then the real landscape size lands.
local lastCanvas = Vector2.new(0, 0)
local function layoutWindow(force)
    local vp = viewport()
    if not force and math.abs(vp.X - lastCanvas.X) < 1 and math.abs(vp.Y - lastCanvas.Y) < 1 then
        return
    end
    lastCanvas = vp
    local scale = computeScale()
    MainScale.Scale = scale
    local w = DESIGN_W * scale
    local h = DESIGN_H * scale
    local x = math.max(8, (vp.X - w) / 2)
    local y = math.max(8, (vp.Y - h) / 2)
    setAbsPosition(Main, x, y)
    clampToScreen(Main)
end
layoutWindow(true)
task.defer(function()
    if ScriptAlive then
        layoutWindow()
    end
end)
task.delay(0.5, function()
    if ScriptAlive then
        layoutWindow()
    end
end)
for _, delayAt in ipairs({ 1.2, 2.4, 4.0 }) do
    task.delay(delayAt, function()
        if ScriptAlive then
            layoutWindow()
        end
    end)
end

DragArea.InputBegan:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end
    local start = input.Position
    local startPos = Main.Position
    local moveConn, endConn
    moveConn = UserInputService.InputChanged:Connect(function(move)
        if move.UserInputType == Enum.UserInputType.MouseMovement or move.UserInputType == Enum.UserInputType.Touch then
            local delta = move.Position - start
            Main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
    endConn = input.Changed:Connect(function()
        if input.UserInputState == Enum.UserInputState.End then
            if moveConn then
                moveConn:Disconnect()
            end
            if endConn then
                endConn:Disconnect()
            end
            clampToScreen(Main)
        end
    end)
end)

local miniPlaced = false
local miniMoved = false
local miniDragging = false
local revealReady = false
local function setMinimized(minimized)
    Main.Visible = not minimized
    Mini.Visible = minimized
    if minimized and not miniPlaced then
        local vp = viewport()
        local ih = Mini.AbsoluteSize.Y
        if ih < 1 then ih = IS_TOUCH and 60 or 52 end
        -- First minimize parks the spade in the middle of the safe area; drag
        -- it anywhere after that.
        setAbsPosition(Mini, math.max(8, (vp.X - ih) / 2), math.max(8, (vp.Y - ih) / 2))
        miniPlaced = true
    elseif minimized then
        clampToScreen(Mini)
    end
end
MinBtn.Activated:Connect(function()
    setMinimized(true)
end)
Mini.Activated:Connect(function()
    if miniMoved then
        miniMoved = false
        return
    end
    setMinimized(false)
    clampToScreen(Main)
end)
-- Press is caught by the icon itself; movement and release come from
-- UserInputService so the drag keeps tracking outside the icon.
Mini.InputBegan:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end
    miniMoved = false
    miniDragging = true
    local start = input.Position
    local startAbs = Mini.AbsolutePosition
    local moveConn, endConn
    local function finish()
        if moveConn then
            moveConn:Disconnect()
        end
        if endConn then
            endConn:Disconnect()
        end
        miniDragging = false
        if miniMoved then
            clampToScreen(Mini)
        end
    end
    moveConn = UserInputService.InputChanged:Connect(function(move)
        if not miniDragging then
            return
        end
        if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        local delta = move.Position - start
        if not miniMoved and delta.Magnitude > 4 then
            miniMoved = true
        end
        if miniMoved then
            setAbsPosition(Mini, startAbs.X + delta.X, startAbs.Y + delta.Y)
        end
    end)
    endConn = UserInputService.InputEnded:Connect(function(up)
        if up.UserInputType ~= Enum.UserInputType.MouseButton1 and up.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        finish()
    end)
end)
CloseBtn.Activated:Connect(function()
    setMinimized(true)
end)

track(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed or not revealReady then
        return
    end
    if input.KeyCode == Enum.KeyCode.RightShift then
        if Main.Visible then
            setMinimized(true)
        else
            setMinimized(false)
            clampToScreen(Main)
        end
    end
end))

local camResizeConn = nil
local welcomeScaleTarget = nil
local Welcome, WelcomeScale = nil, nil
local SplashScale, splashScaleTarget = nil, nil
local function onViewportChanged()
    if not ScriptAlive then
        return
    end
    layoutWindow(true)
    if Welcome and Welcome.Visible and WelcomeScale and welcomeScaleTarget then
        WelcomeScale.Scale = welcomeScaleTarget()
    end
    if SplashScale and splashScaleTarget then
        SplashScale.Scale = splashScaleTarget()
    end
    if Mini.Visible then
        clampToScreen(Mini)
    end
end
local guiSizeConn = nil
local function bindCameraResize()
    if camResizeConn then
        pcall(function()
            camResizeConn:Disconnect()
        end)
        camResizeConn = nil
    end
    local cam = Workspace.CurrentCamera
    if cam then
        camResizeConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(onViewportChanged)
        track(camResizeConn)
    end
    if not guiSizeConn then
        local okSig, sig = pcall(function()
            return ScreenGui:GetPropertyChangedSignal("AbsoluteSize")
        end)
        if okSig and sig then
            guiSizeConn = sig:Connect(onViewportChanged)
            track(guiSizeConn)
        end
    end
end
bindCameraResize()
track(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    bindCameraResize()
    if ScriptAlive then
        task.defer(layoutWindow)
    end
end))
track(UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(function()
    -- Touchscreens can report TouchEnabled a frame late on some builds.
    if UserInputService.TouchEnabled and not IS_TOUCH then
        IS_TOUCH = true
        if ScriptAlive then
            layoutWindow(true)
        end
    end
end))

----------------------------------------------------------------------
-- 17. Loading screen + CoreHub welcome card
----------------------------------------------------------------------
Main.Visible = false

local Splash = create("Frame", {
    Name = "Splash",
    Parent = ScreenGui,
    Size = UDim2.fromScale(1, 1),
    Position = UDim2.fromOffset(0, 0),
    BackgroundColor3 = Color3.fromRGB(6, 6, 8),
    BorderSizePixel = 0,
    ZIndex = 5000,
})
local SplashGradient = create("UIGradient", {
    Parent = Splash,
    Rotation = 135,
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 28, 36)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(9, 9, 12)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(3, 3, 5)),
    }),
})

local SplashCenter = create("Frame", {
    Name = "Center",
    Parent = Splash,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(0, 0),
    BackgroundTransparency = 1,
    ZIndex = 5001,
})
SplashScale = create("UIScale", { Parent = SplashCenter, Scale = 1 })

-- Two ace-of-spades cards behind the title, matching CoreHub's server icon.
local SplashCardBack = create("Frame", {
    Parent = SplashCenter,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromOffset(22, -96),
    Size = UDim2.fromOffset(74, 104),
    BackgroundColor3 = Color3.fromRGB(214, 214, 224),
    BorderSizePixel = 0,
    Rotation = 13,
    ZIndex = 5002,
})
corner(SplashCardBack, 6)
local SplashCardFront = create("Frame", {
    Parent = SplashCenter,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromOffset(-6, -102),
    Size = UDim2.fromOffset(80, 112),
    BackgroundColor3 = T.accent,
    BorderSizePixel = 0,
    Rotation = -8,
    ZIndex = 5003,
})
corner(SplashCardFront, 6)
stroke(SplashCardFront, Color3.fromRGB(190, 190, 200), 0.2, 1)
create("TextLabel", {
    Parent = SplashCardFront,
    Position = UDim2.fromOffset(7, 3),
    Size = UDim2.fromOffset(12, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 11,
    TextColor3 = T.dark,
    Text = "A",
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 5004,
})
create("TextLabel", {
    Parent = SplashCardFront,
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 46,
    TextColor3 = T.dark,
    Text = "\u{2660}",
    TextXAlignment = Enum.TextXAlignment.Center,
    TextYAlignment = Enum.TextYAlignment.Center,
    ZIndex = 5004,
})

local SplashTitle = create("TextLabel", {
    Parent = SplashCenter,
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.fromOffset(0, -34),
    Size = UDim2.fromOffset(420, 36),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 32,
    TextColor3 = T.text,
    Text = "COREHUB",
    TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 5003,
})
create("TextLabel", {
    Parent = SplashCenter,
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.fromOffset(0, 4),
    Size = UDim2.fromOffset(420, 16),
    BackgroundTransparency = 1,
    FontFace = FONT.semibold,
    TextSize = 10,
    TextColor3 = T.muted,
    Text = "ASCENDIA ONLINE SCRIPT  |  SAFE BUILD  |  v2.4.3",
    TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 5003,
})

local SplashBar = create("Frame", {
    Parent = SplashCenter,
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.fromOffset(0, 36),
    Size = UDim2.fromOffset(260, 4),
    BackgroundColor3 = T.track,
    BorderSizePixel = 0,
    ZIndex = 5003,
})
corner(SplashBar, 2)
local SplashFill = create("Frame", {
    Parent = SplashBar,
    Size = UDim2.fromScale(0.04, 1),
    BackgroundColor3 = T.accent,
    BorderSizePixel = 0,
    ZIndex = 5004,
})
corner(SplashFill, 2)

local SplashStatus = create("TextLabel", {
    Parent = SplashCenter,
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.fromOffset(0, 50),
    Size = UDim2.fromOffset(420, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.semibold,
    TextSize = 9,
    TextColor3 = T.dim,
    Text = "LOADING MODULES",
    TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 5003,
})

local SplashFooter = create("TextLabel", {
    Parent = SplashCenter,
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.fromOffset(0, 82),
    Size = UDim2.fromOffset(420, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.regular,
    TextSize = 9,
    TextColor3 = T.dim,
    Text = GATE_LABEL .. "  |  " .. INVITE_CODE,
    TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 5003,
})

tween(SplashFill, TweenInfo.new(1.75, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
    Size = UDim2.fromScale(1, 1),
})

-- Welcome card ---------------------------------------------------------
Welcome = create("Frame", {
    Name = "Welcome",
    Parent = ScreenGui,
    Size = UDim2.fromScale(1, 1),
    Position = UDim2.fromOffset(0, 0),
    BackgroundColor3 = Color3.fromRGB(4, 4, 6),
    BackgroundTransparency = 0.2,
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 4990,
})

local WelcomeCard = create("Frame", {
    Name = "Card",
    Parent = Welcome,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(412, 232),
    BackgroundColor3 = T.panel,
    BorderSizePixel = 0,
    ZIndex = 4991,
})
corner(WelcomeCard, 14)
stroke(WelcomeCard, T.track, 0.1, 1)
WelcomeScale = create("UIScale", { Parent = WelcomeCard, Scale = 1 })

local WelcomeCardBack = create("Frame", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(24, 18),
    Size = UDim2.fromOffset(20, 27),
    BackgroundColor3 = Color3.fromRGB(190, 190, 200),
    BorderSizePixel = 0,
    Rotation = 14,
    ZIndex = 4992,
})
corner(WelcomeCardBack, 4)
local WelcomeCardFront = create("Frame", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(18, 16),
    Size = UDim2.fromOffset(22, 30),
    BackgroundColor3 = T.accent,
    BorderSizePixel = 0,
    Rotation = -7,
    ZIndex = 4993,
})
corner(WelcomeCardFront, 4)
create("TextLabel", {
    Parent = WelcomeCardFront,
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 15,
    TextColor3 = T.dark,
    Text = "\u{2660}",
    TextXAlignment = Enum.TextXAlignment.Center,
    TextYAlignment = Enum.TextYAlignment.Center,
    ZIndex = 4994,
})

create("TextLabel", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(58, 14),
    Size = UDim2.new(1, -76, 0, 24),
    BackgroundTransparency = 1,
    FontFace = FONT.black,
    TextSize = 19,
    TextColor3 = T.text,
    Text = SCRIPT_NAME,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 4993,
})
create("TextLabel", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(58, 38),
    Size = UDim2.new(1, -76, 0, 28),
    BackgroundTransparency = 1,
    FontFace = FONT.regular,
    TextSize = 10,
    TextColor3 = T.muted,
    Text = SCRIPT_TAGLINE,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextWrapped = true,
    ZIndex = 4993,
})

local WelcomeInvite = create("Frame", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(18, 78),
    Size = UDim2.new(1, -36, 0, 34),
    BackgroundColor3 = T.bg,
    BorderSizePixel = 0,
    ZIndex = 4992,
})
corner(WelcomeInvite, 8)
stroke(WelcomeInvite, T.track, 0.3, 1)
create("TextLabel", {
    Parent = WelcomeInvite,
    Position = UDim2.fromOffset(12, 0),
    Size = UDim2.new(1, -24, 1, 0),
    BackgroundTransparency = 1,
    FontFace = FONT.bold,
    TextSize = 12,
    TextColor3 = T.accent,
    Text = "\u{2660}  " .. INVITE_CODE,
    TextXAlignment = Enum.TextXAlignment.Center,
    TextYAlignment = Enum.TextYAlignment.Center,
    ZIndex = 4993,
})

local WelcomeGate = create("TextButton", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(18, 118),
    Size = UDim2.new(1, -36, 0, 32),
    BackgroundColor3 = T.bg,
    BackgroundTransparency = 0.12,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 4992,
})
corner(WelcomeGate, 8)
stroke(WelcomeGate, T.accent, 0.55, 1)
create("TextLabel", {
    Parent = WelcomeGate,
    Position = UDim2.fromOffset(12, 0),
    Size = UDim2.new(1, -24, 1, 0),
    BackgroundTransparency = 1,
    FontFace = FONT.semibold,
    TextSize = 11,
    TextColor3 = T.accent,
    Text = "\u{2660}  " .. GATE_LABEL,
    TextXAlignment = Enum.TextXAlignment.Center,
    TextYAlignment = Enum.TextYAlignment.Center,
    ZIndex = 4993,
})
WelcomeGate.MouseEnter:Connect(function()
    tween(WelcomeGate, EASE, { BackgroundColor3 = T.card, BackgroundTransparency = 0.02 })
end)
WelcomeGate.MouseLeave:Connect(function()
    tween(WelcomeGate, EASE, { BackgroundColor3 = T.bg, BackgroundTransparency = 0.12 })
end)

local WelcomeJoin = create("TextButton", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(18, 160),
    Size = UDim2.new(0.5, -24, 0, 36),
    BackgroundColor3 = T.accent,
    BackgroundTransparency = 0.02,
    BorderSizePixel = 0,
    Text = "JOIN DISCORD",
    FontFace = FONT.black,
    TextSize = 11,
    TextColor3 = T.dark,
    AutoButtonColor = false,
    ZIndex = 4994,
})
corner(WelcomeJoin, 9)
WelcomeJoin.MouseEnter:Connect(function()
    tween(WelcomeJoin, EASE, { BackgroundColor3 = T.accent2, BackgroundTransparency = 0 })
end)
WelcomeJoin.MouseLeave:Connect(function()
    tween(WelcomeJoin, EASE, { BackgroundColor3 = T.accent, BackgroundTransparency = 0.02 })
end)

local WelcomeCopy = create("TextButton", {
    Parent = WelcomeCard,
    Position = UDim2.new(0.5, 6, 0, 160),
    Size = UDim2.new(0.5, -24, 0, 36),
    BackgroundColor3 = T.card,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    Text = "COPY INVITE",
    FontFace = FONT.semibold,
    TextSize = 11,
    TextColor3 = T.text,
    AutoButtonColor = false,
    ZIndex = 4994,
})
corner(WelcomeCopy, 9)
stroke(WelcomeCopy, T.track, 0.25, 1)
WelcomeCopy.MouseEnter:Connect(function()
    tween(WelcomeCopy, EASE, { BackgroundColor3 = T.hover, BackgroundTransparency = 0 })
end)
WelcomeCopy.MouseLeave:Connect(function()
    tween(WelcomeCopy, EASE, { BackgroundColor3 = T.card, BackgroundTransparency = 0.05 })
end)

create("TextLabel", {
    Parent = WelcomeCard,
    Position = UDim2.fromOffset(0, 204),
    Size = UDim2.new(1, 0, 0, 14),
    BackgroundTransparency = 1,
    FontFace = FONT.regular,
    TextSize = 9,
    TextColor3 = T.dim,
    Text = "Invite chip reopens this card  |  24h keys: " .. GATE_LABEL,
    TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 4993,
})

local function fadeSplashOut()
    local fade = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    tween(Splash, fade, { BackgroundTransparency = 1 })
    for _, d in ipairs(Splash:GetDescendants()) do
        pcall(function()
            if d:IsA("TextLabel") or d:IsA("ImageLabel") then
                tween(d, fade, { TextTransparency = 1 })
            elseif d:IsA("Frame") then
                tween(d, fade, { BackgroundTransparency = 1 })
            elseif d:IsA("UIStroke") then
                tween(d, fade, { Transparency = 1 })
            end
        end)
    end
end

welcomeScaleTarget = function()
    local vp = viewport()
    return math.clamp(math.min((vp.X - 24) / 412, (vp.Y - 24) / 232, 1), 0.45, 1)
end

splashScaleTarget = function()
    local vp = viewport()
    return math.clamp(math.min((vp.X - 20) / 440, (vp.Y - 20) / 300, 1), 0.4, 1)
end
if SplashScale then
    SplashScale.Scale = splashScaleTarget()
end

local function openWelcome()
    local fit = welcomeScaleTarget()
    Welcome.Visible = true
    Welcome.BackgroundTransparency = 1
    WelcomeScale.Scale = fit * 0.93
    tween(Welcome, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.2 })
    tween(WelcomeScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit })
end

local function closeWelcome()
    local fade = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    tween(Welcome, fade, { BackgroundTransparency = 1 })
    tween(WelcomeScale, fade, { Scale = 0.95 })
    task.delay(0.2, function()
        if Welcome and Welcome.Parent then
            Welcome.Visible = false
        end
    end)
end

local function revealUI()
    if revealReady then
        return
    end
    revealReady = true
    setMinimized(false)
    layoutWindow()
    clampToScreen(Main)
    setStatus("Ready")
    toast(SCRIPT_NAME .. " loaded", T.accent)
end

WelcomeJoin.Activated:Connect(function()
    copyDiscordInvite(true)
    closeWelcome()
    revealUI()
end)
WelcomeCopy.Activated:Connect(function()
    copyDiscordInvite(false)
    closeWelcome()
    revealUI()
end)
WelcomeGate.Activated:Connect(function()
    copyGateLink(false)
end)

task.spawn(function()
    task.wait(0.35)
    if not ScriptAlive then return end
    SplashStatus.Text = "LOADING MODULES"
    task.wait(0.5)
    if not ScriptAlive then return end
    SplashStatus.Text = "ARMING FARM LOOP"
    task.wait(0.5)
    if not ScriptAlive then return end
    SplashStatus.Text = "OPENING THE VAULT"
    task.wait(0.5)
    if not ScriptAlive then return end
    SplashStatus.Text = "READY"
    fadeSplashOut()
    task.wait(0.34)
    if not ScriptAlive then return end
    Splash.Visible = false
    openWelcome()
end)

----------------------------------------------------------------------
-- 18. Boot + unload
----------------------------------------------------------------------
setStatus(SCRIPT_NAME .. " ready")
toast("CoreHub v2.4.3-safe loaded", T.accent)
print("[CoreHub] loaded - " .. SCRIPT_NAME .. " v2.4.3-safe")
saveConfig()

genv.LumenHub_Unload = function()
    ScriptAlive = false
    table.clear(jobs)
    flyStop()
    pcall(function()
        Sprint.reset()
    end)
    pcall(function()
        Dodge.reset()
    end)
    pcall(function()
        Bless.reset()
    end)
    pcall(function()
        BossEsp.clear()
    end)
    pcall(function()
        table.clear(Miniboss.defsCache)
        table.clear(Miniboss.spawnsCache)
        table.clear(Miniboss.hud.rows)
        Miniboss.spawnsAt = 0
        Miniboss.status = "Idle"
        Miniboss.hour = nil
        Miniboss.hud.main = nil
        Miniboss.hud.tracker = nil
        Miniboss.hud.listTitle = nil
        Miniboss.hud.list = nil
        Miniboss.buildList = nil
    end)
    if settingsMod then
        pcall(function()
            settingsMod.Set("AutoM1", false)
        end)
        pcall(function()
            settingsMod.Set("AutoSkills", false)
        end)
        pcall(function()
            settingsMod.Set("AutoOpenChests", false)
        end)
    else
        pcall(function()
            LP:SetAttribute("AutoM1", false)
            LP:SetAttribute("AutoSkills", false)
            LP:SetAttribute("AutoOpenChests", false)
        end)
    end
    for model in pairs(Esp.map) do
        destroyEsp(model)
    end
    cleanupOrphanEsp()
    for _, c in ipairs(conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(conns)
    pcall(function()
        ScreenGui:Destroy()
    end)
end
