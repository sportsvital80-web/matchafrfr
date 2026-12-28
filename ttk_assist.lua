
local function probeTable(tbl, name, seen)
    if tbl == nil then return nil end
    local tt = type(tbl)
    if tt ~= "table" and tt ~= "userdata" then return nil end
    if tt == "table" then
        if seen[tbl] then return nil end
        seen[tbl] = true
    end
    local ok, v = pcall(rawget, tbl, name)
    if ok and v ~= nil then return v end
    ok, v = pcall(function() return tbl[name] end)
    if ok and v ~= nil then return v end
    return nil
end

local function grab(name)
    local seen = {}
    local ok, v = pcall(function() return _ENV[name] end)
    if ok and v ~= nil then return v end
    if type(getfenv) == "function" then
        local okf, e = pcall(getfenv, 1)
        if okf then
            v = probeTable(e, name, seen)
            if v ~= nil then return v end
        end
    end
    v = probeTable(_G, name, seen)
    if v ~= nil then return v end
    if type(getgenv) == "function" then
        local okg, gv = pcall(getgenv)
        if okg then
            v = probeTable(gv, name, seen)
            if v ~= nil then return v end
        end
    end
    if type(getrenv) == "function" then
        local okr, rv = pcall(getrenv)
        if okr then
            v = probeTable(rv, name, seen)
            if v ~= nil then return v end
        end
    end
    if type(loadstring) == "function" then
        local okl, fn = pcall(loadstring, "return " .. name)
        if okl and type(fn) == "function" then
            local ok2, r = pcall(fn)
            if ok2 and r ~= nil then return r end
        end
    end
    return nil
end

local function uiLookup()
    local ok, v = pcall(function() return UI end)
    if ok and v ~= nil then return v end
    return grab("UI")
end

local function uiUsable(u)
    if u == nil then return false end
    local ok, f = pcall(function() return u.AddTab end)
    return ok and type(f) == "function"
end

local Drawing       = (type(Drawing) == "table" and Drawing) or grab("Drawing")
local WorldToScreen = (type(WorldToScreen) == "function" and WorldToScreen) or grab("WorldToScreen")
local MatchaUI      = nil
do
    local u = uiLookup()
    if uiUsable(u) then MatchaUI = u end
end
local notifyFn      = (type(notify) == "function" and notify) or grab("notify")
local isKeyFn       = (type(iskeypressed) == "function" and iskeypressed) or grab("iskeypressed")
local moveRelFn     = (type(mousemoverel) == "function" and mousemoverel) or grab("mousemoverel")
local isMouse2Fn    = (type(ismouse2pressed) == "function" and ismouse2pressed) or grab("ismouse2pressed")
local isMouse1Fn    = (type(ismouse1pressed) == "function" and ismouse1pressed) or grab("ismouse1pressed")
local Color3        = (type(Color3) == "table" and Color3) or grab("Color3")
local Vector2       = (type(Vector2) == "table" and Vector2) or grab("Vector2")
local Vector3       = (type(Vector3) == "table" and Vector3) or grab("Vector3")
local task          = (type(task) == "table" and task) or grab("task")
local workspace     = workspace or grab("workspace")
if workspace == nil then
    pcall(function() workspace = game:GetService("Workspace") end)
end
local isFileFn      = grab("isfile")
local readFileFn    = grab("readfile")
local writeFileFn   = grab("writefile")
local loadstringFn  = (type(loadstring) == "function" and loadstring) or grab("loadstring")
local gcStepFn      = (type(collectgarbage) == "function" and collectgarbage) or grab("collectgarbage")
local Players       = game:GetService("Players")
local LP            = Players.LocalPlayer
local RunService    = nil
pcall(function() RunService = game:GetService("RunService") end)
if not RunService then RunService = grab("RunService") end

local math_floor   = math.floor
local math_abs     = math.abs
local math_min     = math.min
local math_max     = math.max
local math_sqrt    = math.sqrt
local math_huge    = math.huge
local os_clock     = os.clock
local string_fmt   = string.format
local table_sort   = table.sort
local table_concat = table.concat
local type, tostring, tonumber, pairs, ipairs, pcall = type, tostring, tonumber, pairs, ipairs, pcall

if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" or type(WorldToScreen) ~= "function" then
    print("[TTK] Drawing/WorldToScreen not available")
    return
end
if LP == nil then
    print("[TTK] LocalPlayer is nil")
    return
end
if type(Vector2) ~= "table" or type(Vector3) ~= "table" then
    print("[TTK] Vector2/Vector3 not available")
    return
end
if not task then
    task = {
        spawn = function(f, ...) return spawn(f, ...) end,
        wait  = function(n) return wait(n or 0.03) end,
        defer = function(f, ...) return spawn(f, ...) end,
    }
end

-- kill the previous instance before rebuilding
do
    local disposeFn = nil
    pcall(function() disposeFn = _G.__TTK_DISPOSE end)
    if type(disposeFn) ~= "function" and type(getgenv) == "function" then
        pcall(function()
            local gv = getgenv()
            if type(gv) == "table" then disposeFn = gv.__TTK_DISPOSE end
        end)
    end
    if type(disposeFn) == "function" then pcall(disposeFn) end
end

local V2new = Vector2.new
local V3new = Vector3.new

-- ===== config ===============================================================

local CFG = {
    aimbot        = true,
    aimPart       = 0,      -- 0 Head / 1 Chest / 2 Torso / 3 Legs
    aimMode       = 1,      -- 0 closest distance / 1 closest to FOV center
    aimFov        = 160,
    aimSens       = 0.40,
    aimSticky     = true,
    esp           = true,
    espBox        = true,
    espNames      = true,
    espLines      = true,
    espHealthBar  = true,
    teamFilter    = true,
    espRange      = 600,
    espMaxTargets = 24,
    espThickness  = 1,
    updateHz      = 240,
    aimKeyCode    = 0x02,   -- Windows VK code of the hold-to-aim key (0x02 = RMB)
}

local AIM_PARTS = { "Head", "Chest", "Torso", "Legs" }
local AIM_MODES = { "Closest distance", "Closest to FOV center" }

local PAL = {
    enemy  = { 255, 80, 80 },
    target = { 255, 190, 70 },
    name   = { 240, 240, 240 },
    line   = { 255, 80, 80 },
    hp     = { 90, 230, 120 },
    fov    = { 180, 200, 255 },
}

local CONFIG_FILE = "ttk_assist_config.lua"
local INT_KEYS = { "aimPart", "aimMode", "aimFov", "espRange", "espMaxTargets", "espThickness", "updateHz", "aimKeyCode" }
local LEGACY_PARTS = { Cabeza = 0, Head = 0, Pecho = 1, Chest = 1, Torso = 2, Piernas = 3, Legs = 3 }

local function clamp255(v)
    v = math_floor(tonumber(v) or 0)
    if v < 0 then return 0 end
    if v > 255 then return 255 end
    return v
end

local function normalizeConfig()
    for i = 1, #INT_KEYS do
        local k = INT_KEYS[i]
        local v = tonumber(CFG[k])
        if v ~= nil then CFG[k] = math_floor(v + 0.5) end
    end
    if CFG.aimPart < 0 then CFG.aimPart = 0 elseif CFG.aimPart > #AIM_PARTS - 1 then CFG.aimPart = #AIM_PARTS - 1 end
    if CFG.aimMode < 0 then CFG.aimMode = 0 elseif CFG.aimMode > #AIM_MODES - 1 then CFG.aimMode = #AIM_MODES - 1 end
    CFG.aimFov = math_max(20, math_min(600, CFG.aimFov or 160))
    CFG.aimSens = math_max(0.10, math_min(4.00, tonumber(CFG.aimSens) or 0.40))
    CFG.espRange = math_max(100, math_min(2500, CFG.espRange or 600))
    CFG.espMaxTargets = math_max(1, math_min(64, CFG.espMaxTargets or 24))
    CFG.espThickness = math_max(1, math_min(5, CFG.espThickness or 1))
    CFG.updateHz = math_max(15, math_min(1000, CFG.updateHz or 240))
    CFG.aimKeyCode = math_max(1, math_min(255, CFG.aimKeyCode or 0x02))
end

local function applyLoaded(data)
    if type(data) ~= "table" then return false end
    local c = data.cfg
    if type(c) == "table" then
        if type(c.aimPart) == "string" and LEGACY_PARTS[c.aimPart] ~= nil then
            CFG.aimPart = LEGACY_PARTS[c.aimPart]
        end
        for k, v in pairs(CFG) do
            local nv = c[k]
            if nv ~= nil and type(nv) == type(v) then CFG[k] = nv end
        end
    end
    local pal = data.pal
    if type(pal) == "table" then
        for k in pairs(PAL) do
            local p = pal[k]
            if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and type(p[3]) == "number" then
                PAL[k] = { clamp255(p[1]), clamp255(p[2]), clamp255(p[3]) }
            end
        end
    end
    normalizeConfig()
    return true
end

local function loadConfig()
    if type(isFileFn) ~= "function" or type(readFileFn) ~= "function" or type(loadstringFn) ~= "function" then return false end
    local okFile, exists = pcall(isFileFn, CONFIG_FILE)
    if not okFile or not exists then return false end
    local okRead, src = pcall(readFileFn, CONFIG_FILE)
    if not okRead or type(src) ~= "string" or #src == 0 then return false end
    -- Matcha's loadstring drops return statements: use _G as side channel.
    local ok, data = pcall(function()
        _G.__ttk_cfg = nil
        local fn = loadstringFn("_G.__ttk_cfg = " .. src)
        if type(fn) ~= "function" then return nil end
        fn()
        local out = _G.__ttk_cfg
        _G.__ttk_cfg = nil
        return out
    end)
    _G.__ttk_cfg = nil
    if not ok then return false end
    return applyLoaded(data)
end

local function encodeValue(v)
    local tv = type(v)
    if tv == "boolean" then return v and "true" or "false" end
    if tv == "number" then
        if v ~= v then return "0" end
        return string_fmt("%.14g", v)
    end
    if tv == "string" then return string_fmt("%q", v) end
    if tv == "table" then
        local out = {}
        for i = 1, #v do out[#out + 1] = encodeValue(v[i]) end
        return "{" .. table_concat(out, ",") .. "}"
    end
    return "nil"
end

local function saveConfig()
    if type(writeFileFn) ~= "function" then return false end
    local out = { "{\n cfg = {\n" }
    for k, v in pairs(CFG) do
        out[#out + 1] = "  " .. k .. " = " .. encodeValue(v) .. ",\n"
    end
    out[#out + 1] = " },\n pal = {\n"
    for k, v in pairs(PAL) do
        out[#out + 1] = "  " .. k .. " = " .. encodeValue(v) .. ",\n"
    end
    out[#out + 1] = " },\n}\n"
    local ok = pcall(writeFileFn, CONFIG_FILE, table_concat(out))
    return ok
end

loadConfig()

-- ===== state ================================================================

local S = {
    stop = false,
    entries = {},
    frame = 0,
    espFrame = 0,
    targets = {},
    targetCount = 0,
    locked = nil,
    fps = 0,
    _fpsAt = 0,
    _fpsFrames = 0,
    allySel = nil,
    allyNames = {},
    myTeam = nil,
    teamCache = {},
    colorGen = 0,
    players = {},
    myChar = nil,
    cam = nil,
    camRight = V3new(1, 0, 0),
    camRightAt = nil,
    vw = 1920,
    vh = 1080,
    vpAt = nil,
    cfgDirty = false,
    _lastNotify = 0,
}

-- ===== logging / colors =====================================================

local function log(msg)
    print("[TTK] " .. tostring(msg))
    if type(notifyFn) == "function" then
        local now = os_clock()
        if now - (S._lastNotify or 0) >= 1.0 then
            S._lastNotify = now
            pcall(notifyFn, tostring(msg), "TTK 4080", 3)
        end
    end
end

local colorCache, palCache = {}, {}

local function rgb(r, g, b)
    r = clamp255(r); g = clamp255(g); b = clamp255(b)
    local key = r * 65536 + g * 256 + b
    local c = colorCache[key]
    if c ~= nil then return c end
    if type(Color3) ~= "table" or type(Color3.fromRGB) ~= "function" then return nil end
    c = Color3.fromRGB(r, g, b)
    colorCache[key] = c
    return c
end

local function palColor(key)
    local c = palCache[key]
    if c ~= nil then return c end
    local p = PAL[key]
    if p ~= nil then c = rgb(p[1], p[2], p[3]) else c = rgb(255, 255, 255) end
    palCache[key] = c
    return c
end

local fovCircle = nil

local function refreshPalette()
    palCache = {}
    S.colorGen = S.colorGen + 1
    if fovCircle ~= nil and fovCircle.obj ~= nil then
        fovCircle.obj.Color = palColor("fov")
    end
end

-- ===== drawing ==============================================================

local drawObjs = {}
local HUD_FONT = 0
pcall(function() HUD_FONT = Drawing.Fonts.Monospace end)

local function newDraw(kind)
    local ok, o = pcall(Drawing.new, kind)
    if not ok or o == nil then return nil end
    drawObjs[o] = true
    return o
end

local function removeDraw(o)
    if o == nil then return end
    drawObjs[o] = nil
    pcall(function() o:Remove() end)
end

-- ===== on-screen overlay ====================================================

local function ensureFovCircle()
    if fovCircle ~= nil then return fovCircle end
    local c = newDraw("Circle")
    if c == nil then return nil end
    c.Filled = false
    c.Thickness = 1
    c.Color = palColor("fov")
    c.Visible = false
    fovCircle = { obj = c, _x = -1, _y = -1, _r = -1, _vis = false }
    return fovCircle
end

local function updateFovCircle(cx, cy)
    local fc = ensureFovCircle()
    if fc == nil then return end
    cx = math_floor(cx + 0.5)
    cy = math_floor(cy + 0.5)
    if CFG.aimbot then
        if fc._x ~= cx or fc._y ~= cy then
            fc.obj.Position = V2new(cx, cy)
            fc._x, fc._y = cx, cy
        end
        if fc._r ~= CFG.aimFov then
            fc.obj.Radius = CFG.aimFov
            fc._r = CFG.aimFov
        end
        if not fc._vis then fc.obj.Visible = true; fc._vis = true end
    elseif fc._vis then
        fc.obj.Visible = false
        fc._vis = false
    end
end

-- ===== hot-path helpers =====================================================
-- Static functions for pcall so hot loops don't allocate a closure per call.

local function propGet(obj, key) return obj[key] end
local function findByChild(obj, name) return obj:FindFirstChild(name) end
local function findByClass(obj, cls) return obj:FindFirstChildOfClass(cls) end
local function findAnyChild(obj, names)
    for i = 1, #names do
        local ok, v = pcall(findByChild, obj, names[i])
        if ok and v ~= nil then return v end
    end
    return nil
end
local function callGetChildren(obj) return obj:GetChildren() end
local function callGetDescendants(obj) return obj:GetDescendants() end
local function callGetAttributeTeam(obj) return obj:GetAttribute("Team") end
local function callGetAttributes(obj) return obj:GetAttributes() end
local function callGetKey(w) return w:GetKey() end
local function callGetValue(ui, id) return ui.GetValue(id) end
local function callTostring(v) return tostring(v) end

-- ===== team / allies ========================================================

local function teamKey(v)
    if v == nil then return nil end
    local tv = type(v)
    if tv == "string" or tv == "number" or tv == "boolean" then return tostring(v) end
    local ok, s = pcall(callTostring, v)
    if ok then return s end
    return nil
end

local function readTeamOf(inst)
    if inst == nil then return nil end
    local okA, av = pcall(callGetAttributeTeam, inst)
    if okA and av ~= nil then return av end
    local okB, a = pcall(callGetAttributes, inst)
    if okB and type(a) == "table" then
        local direct = a.Team
        if direct ~= nil then return direct end
        for k, vv in pairs(a) do
            if k == "Team" then return vv end
        end
    end
    local okC, tv = pcall(propGet, inst, "Team")
    if okC then return tv end
    return nil
end

local function refreshMyTeam()
    local t = readTeamOf(LP)
    if t == nil then
        local okC, ch = pcall(propGet, LP, "Character")
        if okC and ch ~= nil then t = readTeamOf(ch) end
    end
    S.myTeam = teamKey(t)
    return S.myTeam
end

-- keyed by player name: object identity is not trusted, names are stable
local function cachedTeam(key, p, ch)
    local now = os_clock()
    local c = S.teamCache[key]
    if c ~= nil and (now - c.at) < 1.0 then return c.key end
    local v = teamKey(readTeamOf(p))
    if v == nil and ch ~= nil then v = teamKey(readTeamOf(ch)) end
    if c == nil then c = {}; S.teamCache[key] = c end
    c.key = v
    c.at = now
    c.ch = ch
    return v
end

local function isAlly(p, ch, key)
    if key ~= nil and S.allyNames[key] == true then return true end
    if CFG.teamFilter and S.myTeam ~= nil then
        local tp = cachedTeam(key, p, ch)
        if tp ~= nil and tp == S.myTeam then return true end
    end
    return false
end

local function othersSorted()
    local list = {}
    for i = 1, #S.players do list[i] = S.players[i] end
    table_sort(list, function(a, b) return tostring(a.Name) < tostring(b.Name) end)
    return list
end

local function refreshPlayers(force)
    local now = os_clock()
    if force or S._playersAt == nil or (now - S._playersAt) >= 0.75 then
        S._playersAt = now
        local okK, kids = pcall(callGetChildren, Players)
        if okK and kids ~= nil then
            local list = {}
            local names = {}
            local set = {}
            for i = 1, #kids do
                local p = kids[i]
                if p ~= LP then
                    local okN, nm = pcall(propGet, p, "Name")
                    if okN and nm ~= nil then
                        local key = tostring(nm)
                        if not set[key] then
                            set[key] = true
                            list[#list + 1] = p
                            names[#names + 1] = key
                        end
                    end
                end
            end
            S.players = list
            S.playerNameList = names
            S.playerNames = set
        end
    end
    local okM, my = pcall(propGet, LP, "Character")
    if okM and my ~= nil then S.myChar = my end
end

-- ===== ESP ==================================================================

local HALF_X = 1.15
local HALF_Z = 0.85
local TOP_PAD = 0.55
local NAME_SIZE = 12

local function applyEntryColors(e)
    local main = e._locked and palColor("target") or palColor("enemy")
    if e.corners then
        for i = 1, #e.corners do
            local ln = e.corners[i]
            if ln then ln.Color = main end
        end
    end
    if e.hp then e.hp.Color = palColor("hp") end
    if e.line then e.line.Color = palColor("line") end
    if e.label then e.label.Color = palColor("name") end
end

local function newCornerLine()
    local ln = newDraw("Line")
    if ln == nil then return nil end
    ln.Thickness = CFG.espThickness or 1
    ln.Color = palColor("enemy")
    ln.Visible = false
    return ln
end

-- Entries (11 Drawing objects each) are pooled: a slot is created once and
-- reused for the next target instead of being removed/recreated as players come
-- and go.  That keeps the live Drawing count constant for the whole session.
local entryPool = {}
local ENTRY_POOL_MAX = 64

local function resetEntry(e)
    e.visible = false
    e.boxVis = false
    e.lineVis = false
    e.labelVis = false
    e.hpVis = false
    e._locked = false
    e._col = -1
    e._bx, e._by, e._bw, e._bh, e._cl = -1, -1, -1, -1, -1
    e._txt = ""
    e._lx, e._ly = -1, -1
    e._baseX, e._baseY = -1, -1
    e._lx2, e._ly2 = -1, -1
    e._hx, e._hy, e._hh = -1, -1, -1
    e._ihp, e._idist, e._iname = -1, -1, nil
    e.lastSeen = 0
end

local function createEntry()
    local e = {
        -- 8 segments: TL-h, TL-v, TR-h, TR-v, BL-h, BL-v, BR-h, BR-v
        corners = {},
    }
    for i = 1, 8 do
        e.corners[i] = newCornerLine()
    end
    e.line = newDraw("Line")
    e.label = newDraw("Text")
    if e.line then
        e.line.Thickness = CFG.espThickness or 1
        e.line.Color = palColor("line")
        e.line.Visible = false
    end
    if e.label then
        e.label.Font = HUD_FONT
        e.label.Size = NAME_SIZE
        e.label.Color = palColor("name")
        e.label.Outline = true
        e.label.Center = true
        e.label.Visible = false
    end
    resetEntry(e)
    return e
end

local function ensureEntry(name)
    local e = S.entries[name]
    if e ~= nil then return e end
    local n = #entryPool
    if n > 0 then
        e = entryPool[n]
        entryPool[n] = nil
        resetEntry(e)
    else
        e = createEntry()
    end
    S.entries[name] = e
    return e
end

local function ensureHpBar(e)
    if e.hp ~= nil then return e.hp end
    local bar = newDraw("Square")
    if bar ~= nil then
        bar.Filled = true
        bar.Thickness = 0
        bar.Color = palColor("hp")
        bar.Visible = false
    end
    e.hp = bar
    return bar
end

local function setCornerSeg(ln, x1, y1, x2, y2, thickness, show)
    if ln == nil then return end
    if thickness ~= nil and ln.Thickness ~= thickness then ln.Thickness = thickness end
    if show then
        ln.From = V2new(x1, y1)
        ln.To = V2new(x2, y2)
        if not ln.Visible then ln.Visible = true end
    elseif ln.Visible then
        ln.Visible = false
    end
end

local function hideEntry(e)
    if e == nil then return end
    if e.corners and e.boxVis then
        for i = 1, #e.corners do
            local ln = e.corners[i]
            if ln and ln.Visible then ln.Visible = false end
        end
        e.boxVis = false
    end
    if e.line and e.lineVis then e.line.Visible = false; e.lineVis = false end
    if e.label and e.labelVis then e.label.Visible = false; e.labelVis = false end
    if e.hp and e.hpVis then e.hp.Visible = false; e.hpVis = false end
    e.visible = false
end

local function destroyEntry(e)
    if e == nil then return end
    if e.corners then
        for i = 1, 8 do
            local ln = e.corners[i]
            e.corners[i] = nil
            removeDraw(ln)
        end
        e.corners = nil
    end
    removeDraw(e.line)
    e.line = nil
    removeDraw(e.label)
    e.label = nil
    removeDraw(e.hp)
    e.hp = nil
    e.hpVis = false
end

local function releaseEntry(name, e)
    if e == nil then return end
    hideEntry(e)
    S.entries[name] = nil
    if e.corners == nil then return end
    resetEntry(e)
    if #entryPool < ENTRY_POOL_MAX then
        entryPool[#entryPool + 1] = e
    else
        destroyEntry(e)
    end
end

-- Free ESP slots / scan records for players that left.  Liveness comes from the
-- Players list (names) refreshed in refreshPlayers, never from p.Parent: on this
-- VM remote property reads may throw or return nil for live players, which made
-- the old p.Parent check wipe and rebuild every drawing once a second.
local function pruneGonePlayers()
    local names = S.playerNames
    if names == nil then return end
    for key, e in pairs(S.entries) do
        if not names[key] then releaseEntry(key, e) end
    end
    if S.recs ~= nil then
        for key in pairs(S.recs) do
            if not names[key] then S.recs[key] = nil end
        end
    end
    if S.teamCache ~= nil then
        for key in pairs(S.teamCache) do
            if not names[key] then S.teamCache[key] = nil end
        end
    end
end

local function projectBox(t)
    local head = t.pos
    local r = S.camRight or V3new(1, 0, 0)
    local topY = head.Y + TOP_PAD
    local botY = t.bottomY
    local rx, rz = r.X * HALF_X, r.Z * HALF_X
    local ox, oz = head.X, head.Z
    local minX, minY = math_huge, math_huge
    local maxX, maxY = -math_huge, -math_huge
    local hits = 0

    local sp, on = WorldToScreen(V3new(ox - rx, topY, oz - rz))
    if on and sp then
        hits = hits + 1
        if sp.X < minX then minX = sp.X end
        if sp.X > maxX then maxX = sp.X end
        if sp.Y < minY then minY = sp.Y end
        if sp.Y > maxY then maxY = sp.Y end
    end
    sp, on = WorldToScreen(V3new(ox + rx, topY, oz + rz))
    if on and sp then
        hits = hits + 1
        if sp.X < minX then minX = sp.X end
        if sp.X > maxX then maxX = sp.X end
        if sp.Y < minY then minY = sp.Y end
        if sp.Y > maxY then maxY = sp.Y end
    end
    sp, on = WorldToScreen(V3new(ox - rx, botY, oz - rz))
    if on and sp then
        hits = hits + 1
        if sp.X < minX then minX = sp.X end
        if sp.X > maxX then maxX = sp.X end
        if sp.Y < minY then minY = sp.Y end
        if sp.Y > maxY then maxY = sp.Y end
    end
    sp, on = WorldToScreen(V3new(ox + rx, botY, oz + rz))
    if on and sp then
        hits = hits + 1
        if sp.X < minX then minX = sp.X end
        if sp.X > maxX then maxX = sp.X end
        if sp.Y < minY then minY = sp.Y end
        if sp.Y > maxY then maxY = sp.Y end
    end
    return minX, minY, maxX, maxY, hits
end

local tbuf = {}

local function updateEsp(vw, vh)
    local ef = S.espFrame + 1
    S.espFrame = ef
    if not CFG.esp then
        for _, e in pairs(S.entries) do hideEntry(e) end
        return
    end
    local baseX = math_floor(vw * 0.5)
    local baseY = math_floor(vh)
    local thickness = CFG.espThickness or 1
    local colorGen = S.colorGen
    local lockedName = S.locked
    local maxTargets = CFG.espMaxTargets or 24
    local range = CFG.espRange
    local drawnN = 0
    local n = #tbuf
    for i = 1, n do
        local t = tbuf[i]
        if t.dist > range then break end
        if drawnN >= maxTargets then break end
        drawnN = drawnN + 1
        local e = ensureEntry(t.label)
        local minX, minY, maxX, maxY, hits = projectBox(t)
        if hits >= 3 and maxX > minX and maxY > minY then
            local bx = math_floor(minX)
            local by = math_floor(minY)
            local bw = math_max(4, math_floor(maxX - minX))
            local bh = math_max(8, math_floor(maxY - minY))
            local cx = math_floor((minX + maxX) * 0.5)
            local locked = lockedName ~= nil and t.label == lockedName
            if e._locked ~= locked then
                e._locked = locked
                e._col = -1
            end
            if e._col ~= colorGen then
                applyEntryColors(e)
                e._col = colorGen
            end
            if e.corners then
                if CFG.espBox then
                    local cl = math_max(4, math_min(math_floor(math_min(bw, bh) * 0.28 + 0.5), 22))
                    local need = (e._bx ~= bx or e._by ~= by or e._bw ~= bw or e._bh ~= bh or e._cl ~= cl)
                    if need or not e.boxVis then
                        e._bx, e._by, e._bw, e._bh, e._cl = bx, by, bw, bh, cl
                        local c = e.corners
                        -- TL
                        setCornerSeg(c[1], bx, by, bx + cl, by, thickness, true)
                        setCornerSeg(c[2], bx, by, bx, by + cl, thickness, true)
                        -- TR
                        setCornerSeg(c[3], bx + bw, by, bx + bw - cl, by, thickness, true)
                        setCornerSeg(c[4], bx + bw, by, bx + bw, by + cl, thickness, true)
                        -- BL
                        setCornerSeg(c[5], bx, by + bh, bx + cl, by + bh, thickness, true)
                        setCornerSeg(c[6], bx, by + bh, bx, by + bh - cl, thickness, true)
                        -- BR
                        setCornerSeg(c[7], bx + bw, by + bh, bx + bw - cl, by + bh, thickness, true)
                        setCornerSeg(c[8], bx + bw, by + bh, bx + bw, by + bh - cl, thickness, true)
                        e.boxVis = true
                    elseif thickness then
                        for i = 1, 8 do
                            local ln = e.corners[i]
                            if ln and ln.Thickness ~= thickness then ln.Thickness = thickness end
                        end
                    end
                elseif e.boxVis then
                    for i = 1, 8 do
                        local ln = e.corners[i]
                        if ln and ln.Visible then ln.Visible = false end
                    end
                    e.boxVis = false
                end
            end
            if CFG.espHealthBar and CFG.espBox then
                local bar = ensureHpBar(e)
                if bar ~= nil then
                    local ratio = t.hp / (t.maxHp or 100)
                    if ratio < 0 then ratio = 0 elseif ratio > 1 then ratio = 1 end
                    local hh = math_max(1, math_floor(bh * ratio))
                    local hx = bx - 6
                    local hy = by + (bh - hh)
                    if e._hx ~= hx or e._hy ~= hy then
                        bar.Position = V2new(hx, hy)
                        e._hx, e._hy = hx, hy
                    end
                    if e._hh ~= hh then
                        bar.Size = V2new(3, hh)
                        e._hh = hh
                    end
                    if not e.hpVis then bar.Visible = true; e.hpVis = true end
                end
            elseif e.hp and e.hpVis then
                e.hp.Visible = false
                e.hpVis = false
            end
            if e.label then
                if CFG.espNames then
                    -- format only when the shown numbers change: one string per
                    -- change instead of one per target per tick
                    local hpI = math_floor(t.hp)
                    local distI = math_floor(t.dist)
                    if e._ihp ~= hpI or e._idist ~= distI or e._iname ~= t.label then
                        e._ihp, e._idist, e._iname = hpI, distI, t.label
                        local txt = string_fmt("%s  %d  %dm", tostring(t.label), hpI, distI)
                        if e._txt ~= txt then
                            e.label.Text = txt
                            e._txt = txt
                        end
                    end
                    local ly = by - 15
                    if e._lx ~= cx or e._ly ~= ly then
                        e.label.Position = V2new(cx, ly)
                        e._lx, e._ly = cx, ly
                    end
                    if not e.labelVis then e.label.Visible = true; e.labelVis = true end
                elseif e.labelVis then
                    e.label.Visible = false
                    e.labelVis = false
                end
            end
            if e.line then
                if CFG.espLines then
                    if e.line.Thickness ~= thickness then e.line.Thickness = thickness end
                    if e._baseX ~= baseX or e._baseY ~= baseY then
                        e.line.From = V2new(baseX, baseY)
                        e._baseX, e._baseY = baseX, baseY
                    end
                    local tx = cx
                    local ty = math_floor(maxY)
                    if e._lx2 ~= tx or e._ly2 ~= ty then
                        e.line.To = V2new(tx, ty)
                        e._lx2, e._ly2 = tx, ty
                    end
                    if not e.lineVis then e.line.Visible = true; e.lineVis = true end
                elseif e.lineVis then
                    e.line.Visible = false
                    e.lineVis = false
                end
            end
            e.lastSeen = ef
            e.visible = true
        else
            hideEntry(e)
        end
    end
    local names = S.playerNames
    for key, e in pairs(S.entries) do
        if (e.lastSeen or 0) < ef then
            hideEntry(e)
            if names ~= nil and not names[key] then releaseEntry(key, e) end
        end
    end
end

-- ===== cached target records ================================================

local HEALTH_NAMES = { "Health", "HP", "CurrentHealth", "health", "hp" }
local MAXHP_NAMES = { "MaxHealth", "MaxHP", "maxHealth", "maxhp" }
local TORSO_NAMES = { "Torso", "UpperTorso", "Torso2" }
local LEG_NAMES = { "Left Leg", "Right Leg", "LeftUpperLeg", "RightUpperLeg" }

local function findNumberValue(root, names)
    if root == nil then return nil end
    for i = 1, #names do
        local v = nil
        pcall(function() v = root:FindFirstChild(names[i]) end)
        if v ~= nil then
            local isNum = false
            pcall(function() isNum = v:IsA("NumberValue") or v:IsA("IntValue") end)
            if isNum then return v end
        end
    end
    return nil
end

local function readHealth(rec)
    local hp, maxHp = nil, nil
    local hum = rec.hum
    if hum ~= nil then
        if S.humHealthMode == nil then
            local ok, v = pcall(propGet, hum, "Health")
            S.humHealthMode = (ok and type(v) == "number")
        end
        if S.humMaxMode == nil then
            local ok, v = pcall(propGet, hum, "MaxHealth")
            S.humMaxMode = (ok and type(v) == "number")
        end
        if S.humHealthMode then
            local okV, v = pcall(propGet, hum, "Health")
            if okV then
                hp = v
            elseif rec.char ~= nil then
                -- cached humanoid went stale: resolve the current one once
                local okF, nh = pcall(findByClass, rec.char, "Humanoid")
                if okF and nh ~= nil then
                    rec.hum = nh
                    hum = nh
                    local ok2, v2 = pcall(propGet, nh, "Health")
                    if ok2 then hp = v2 end
                end
            end
        end
        if S.humMaxMode then
            local okV, v = pcall(propGet, hum, "MaxHealth")
            if okV then maxHp = v end
        end
    end
    if hp == nil or maxHp == nil then
        if not rec.healthScanned then
            rec.healthScanned = true
            rec.hpObj = findNumberValue(rec.char, HEALTH_NAMES) or findNumberValue(hum, HEALTH_NAMES)
            rec.maxObj = findNumberValue(rec.char, MAXHP_NAMES) or findNumberValue(hum, MAXHP_NAMES)
        end
        if hp == nil and rec.hpObj ~= nil then
            local okP, par = pcall(propGet, rec.hpObj, "Parent")
            if okP and par ~= nil then
                local okV, v = pcall(propGet, rec.hpObj, "Value")
                if okV then hp = v end
            else
                rec.hpObj = nil
            end
        end
        if maxHp == nil and rec.maxObj ~= nil then
            local okP, par = pcall(propGet, rec.maxObj, "Parent")
            if okP and par ~= nil then
                local okV, v = pcall(propGet, rec.maxObj, "Value")
                if okV then maxHp = v end
            else
                rec.maxObj = nil
            end
        end
    end
    if hp == nil then hp = 100 end
    if maxHp == nil or maxHp <= 0 or maxHp < hp then maxHp = math_max(hp, 100) end
    return hp, maxHp
end

local function byDist(a, b)
    return a.dist < b.dist
end

-- Scan a character.  Head / Humanoid / torso / leg are resolved once per
-- character and kept in the record; a cached part is re-resolved only when its
-- Position (or Humanoid read) fails, so the hot loop is not doing
-- FindFirstChild x9 per player per tick.
local function scanChar(ch, name, camPos, rec)
    if rec == nil then rec = {} end
    if rec.char ~= ch then
        rec.char = ch
        rec.healthScanned = false
        rec.hpObj = nil
        rec.maxObj = nil
        rec.head = nil
        rec.hum = nil
        rec.torso = nil
        rec.leg = nil
    end
    rec.label = name

    local pos = nil
    local head = rec.head
    if head ~= nil then
        local okP, pv = pcall(propGet, head, "Position")
        if okP then pos = pv end
    end
    if pos == nil then
        local okH, h = pcall(findByChild, ch, "Head")
        if okH then head = h else head = nil end
        if head == nil then return nil end
        rec.head = head
        local okP, pv = pcall(propGet, head, "Position")
        if not okP or pv == nil then return nil end
        pos = pv
    end

    if rec.hum == nil then
        local okHum, h = pcall(findByClass, ch, "Humanoid")
        if okHum then rec.hum = h end
    end

    local hp, maxHp = readHealth(rec)
    if hp == nil or hp <= 0 then return nil end

    local torsoPos = nil
    local torso = rec.torso
    if torso ~= nil then
        local okT, tp = pcall(propGet, torso, "Position")
        if okT and tp ~= nil then torsoPos = tp end
    end
    if torsoPos == nil then
        torso = findAnyChild(ch, TORSO_NAMES)
        rec.torso = torso
        if torso ~= nil then
            local okT, tp = pcall(propGet, torso, "Position")
            if okT then torsoPos = tp end
        end
    end

    local legPos = nil
    local leg = rec.leg
    if leg ~= nil then
        local okL, lp = pcall(propGet, leg, "Position")
        if okL and lp ~= nil then legPos = lp end
    end
    if legPos == nil then
        leg = findAnyChild(ch, LEG_NAMES)
        rec.leg = leg
        if leg ~= nil then
            local okL, lp = pcall(propGet, leg, "Position")
            if okL then legPos = lp end
        end
    end

    rec.pos = pos
    rec.hp = hp
    rec.maxHp = maxHp
    rec.torsoPos = torsoPos
    rec.legPos = legPos
    rec.bottomY = legPos and (legPos.Y - 1.0) or (pos.Y - 4.1)
    local dx = pos.X - camPos.X
    local dy = pos.Y - camPos.Y
    local dz = pos.Z - camPos.Z
    rec.dist = math_sqrt(dx * dx + dy * dy + dz * dz)
    if rec.dist > 5000 then return nil end
    return rec
end

local function collectTargets(camPos, frame)
    local n = 0
    local okM, myChar = pcall(propGet, LP, "Character")
    if okM and myChar ~= nil then S.myChar = myChar end
    myChar = S.myChar
    local recs = S.recs
    if recs == nil then recs = {}; S.recs = recs end
    local list = S.players
    local names = S.playerNameList
    for i = 1, #list do
        local p = list[i]
        local key = names and names[i] or nil
        if key ~= nil then
            local okC, ch = pcall(propGet, p, "Character")
            if okC and ch ~= nil and ch ~= myChar then
                if not isAlly(p, ch, key) then
                    local slot = recs[key]
                    if slot == nil then slot = {}; recs[key] = slot end
                    local okS, rec = pcall(scanChar, ch, key, camPos, slot)
                    if okS and rec ~= nil then
                        n = n + 1
                        tbuf[n] = rec
                    end
                end
            end
        end
    end
    for i = n + 1, #tbuf do tbuf[i] = nil end
    if n > 1 then table_sort(tbuf, byDist) end
    return n
end

-- ===== weapon ===============================================================

local weapon = { model = nil, root = nil, muzzle = nil, builtAt = 0, frame = nil }

local function isPartClass(cls)
    return cls == "Part" or cls == "MeshPart" or cls == "BasePart"
        or cls == "UnionOperation" or cls == "WedgePart"
end

local function muzzleCandidate(nm)
    local low = string.lower(nm)
    if string.find(low, "attacher", 1, true) then return false end
    if string.find(low, "sight", 1, true) then return false end
    return string.find(low, "muzzle", 1, true) ~= nil
        or string.find(low, "flash", 1, true) ~= nil
        or string.find(low, "barrel", 1, true) ~= nil
        or low == "barrel115"
end

-- Any weapon model mounted on the camera has a RootPart (AR15, M18, ...).
-- Scan camera children for the active one instead of hardcoding AR15.
local function findWeaponModel(cam)
    local okK, kids = pcall(callGetChildren, cam)
    if not okK or kids == nil then return nil end
    for i = 1, #kids do
        local k = kids[i]
        local okC, cls = pcall(propGet, k, "ClassName")
        if okC and cls == "Model" then
            local okR, root = pcall(findByChild, k, "RootPart")
            if okR and root ~= nil then return k, root end
        end
    end
    return nil
end

local function rebuildWeaponCache(cam)
    weapon.model = nil
    weapon.root = nil
    weapon.muzzle = nil
    weapon.builtAt = os_clock()
    local model, root = findWeaponModel(cam)
    if model == nil then return end
    weapon.model = model
    weapon.root = root
    local okD, desc = pcall(callGetDescendants, model)
    if not okD or desc == nil then return end
    local rcf = nil
    local okCf, cf = pcall(propGet, root, "CFrame")
    if okCf then rcf = cf end
    local look, rpos = nil, nil
    if rcf ~= nil then
        local okL, lv = pcall(propGet, rcf, "LookVector")
        if okL then look = lv end
        local okP, pv = pcall(propGet, rcf, "Position")
        if okP then rpos = pv end
    end
    local best, bestScore = nil, nil
    local first = nil
    for i = 1, #desc do
        local d = desc[i]
        local okN, nm = pcall(propGet, d, "Name")
        local okC, cls = pcall(propGet, d, "ClassName")
        if okN and okC and nm ~= nil and cls ~= nil and isPartClass(cls) and muzzleCandidate(nm) then
            if first == nil then first = d end
            local okP, p = pcall(propGet, d, "Position")
            if okP and p ~= nil then
                local score = 0
                if look ~= nil and rpos ~= nil then
                    score = (p.X - rpos.X) * look.X + (p.Y - rpos.Y) * look.Y + (p.Z - rpos.Z) * look.Z
                elseif rpos ~= nil then
                    local dx, dy, dz = p.X - rpos.X, p.Y - rpos.Y, p.Z - rpos.Z
                    score = math_sqrt(dx * dx + dy * dy + dz * dz)
                end
                if bestScore == nil or score > bestScore then
                    bestScore = score
                    best = d
                end
            end
        end
    end
    weapon.muzzle = best or first
end

local function getWeaponFrame(cam, now)
    local root = weapon.root
    local alive = false
    if root ~= nil then
        local ok, v = pcall(propGet, root, "Parent")
        alive = ok and v ~= nil
    end
    local model = weapon.model
    local mAlive = false
    if model ~= nil then
        local ok, v = pcall(propGet, model, "Parent")
        mAlive = ok and v ~= nil
    end
    if model == nil or not mAlive or root == nil or not alive then
        -- rebuild only when the viewmodel is gone; throttle retries while unarmed
        if model == nil and weapon.builtAt > 0 and (now - weapon.builtAt) < 0.5 then return nil end
        rebuildWeaponCache(cam)
        root = weapon.root
        if root == nil then return nil end
    end
    local okCf, cf = pcall(propGet, root, "CFrame")
    if not okCf or cf == nil then return nil end
    local origin = cf.Position
    if weapon.muzzle ~= nil then
        local okPar, par = pcall(propGet, weapon.muzzle, "Parent")
        if okPar and par ~= nil then
            local okM, mp = pcall(propGet, weapon.muzzle, "Position")
            if okM and mp ~= nil then origin = mp end
        end
    end
    local f = weapon.frame
    if f == nil then f = {}; weapon.frame = f end
    f.look = cf.LookVector
    f.origin = origin
    return f
end

local function updateCamRight(cam, now)
    -- always refresh: stale right-vector makes boxes lag/warp when turning
    local okCf, cf = pcall(propGet, cam, "CFrame")
    if okCf and cf ~= nil then
        local okR, right = pcall(propGet, cf, "RightVector")
        if okR and right ~= nil then S.camRight = right end
    end
end

-- ===== aimbot ===============================================================

local aim = {
    target = nil,
    since = 0,
    remX = 0,
    remY = 0,
    lastDx = 0,
    lastDy = 0,
    sentX = 0,
    sentY = 0,
    hasLast = false,
    gx = 0.40,
    gy = 0.40,
    locked = false,
    lastNow = 0,
    slowUntil = nil,
}

local AIM_LOW_SENS = 0.08   -- forced low gain on fresh lock (softer entry)
local AIM_LOCK_SLOW = 0.35  -- seconds held at low gain before releasing to user sens

local OFF_CHEST_UP    = V3new(0, 0.75, 0)
local OFF_CHEST_DOWN  = V3new(0, -0.8, 0)
local OFF_TORSO_DOWN  = V3new(0, -1.1, 0)
local OFF_LEGS_DOWN   = V3new(0, -2.8, 0)
local AIM_MAX_STEP    = 1000

local function aimReset()
    aim.remX, aim.remY = 0, 0
    aim.lastDx, aim.lastDy = 0, 0
    aim.sentX, aim.sentY = 0, 0
    aim.hasLast = false
    aim.locked = false
    aim.slowUntil = nil
end

local function aimHeld()
    local key = CFG.aimKeyCode or 0x02
    if key == 0x02 and type(isMouse2Fn) == "function" then
        local ok, v = pcall(isMouse2Fn)
        if ok then return v == true end
    end
    if key == 0x01 and type(isMouse1Fn) == "function" then
        local ok, v = pcall(isMouse1Fn)
        if ok then return v == true end
    end
    if type(isKeyFn) == "function" then
        local ok, v = pcall(isKeyFn, key)
        return ok and v == true
    end
    return false
end

local function aimPartPos(t)
    local part = CFG.aimPart or 0
    if part == 1 then
        if t.torsoPos ~= nil then return t.torsoPos + OFF_CHEST_UP end
        return t.pos + OFF_CHEST_DOWN
    elseif part == 2 then
        if t.torsoPos ~= nil then return t.torsoPos end
        return t.pos + OFF_TORSO_DOWN
    elseif part == 3 then
        if t.legPos ~= nil then return t.legPos end
        return t.pos + OFF_LEGS_DOWN
    end
    return t.pos
end

local function projectAim(t, cx, cy, wf)
    local aimPos = aimPartPos(t)
    local sp, on = WorldToScreen(aimPos)
    if not (on and sp) then return nil end
    -- target acquisition uses screen center FOV
    local sdx, sdy = sp.X - cx, sp.Y - cy
    local fovD2 = sdx * sdx + sdy * sdy
    -- aim correction uses the weapon aim vector
    local dx, dy = sdx, sdy
    local ref = nil
    if wf ~= nil then
        local mag = (aimPos - wf.origin).Magnitude
        if mag > 1 then
            local wsp, won = WorldToScreen(wf.origin + wf.look * mag)
            if won and wsp then
                dx = sp.X - wsp.X
                dy = sp.Y - wsp.Y
                ref = wsp
            end
        end
    end
    local cand = t._cand
    if cand == nil then cand = {}; t._cand = cand end
    cand.t = t
    cand.sp = sp
    cand.ref = ref
    cand.dx = dx
    cand.dy = dy
    cand.aimD2 = dx * dx + dy * dy
    cand.fovD2 = fovD2
    return cand
end

local function pickLocked(cx, cy, wf)
    local radius = CFG.aimFov or 160
    local r2 = radius * radius
    local cur = aim.target
    local curTarget, curCand = nil, nil
    local best, bestScore = nil, math_huge
    local range = CFG.espRange or 600
    local byDistance = (CFG.aimMode or 1) == 0
    for i = 1, #tbuf do
        local t = tbuf[i]
        local inRange = t.dist <= range
        local isCur = (t.label == cur)
        if isCur or inRange then
            local cand = projectAim(t, cx, cy, wf)
            if isCur then
                curTarget = t
                curCand = cand
            end
            if cand ~= nil and inRange and cand.fovD2 <= r2 then
                -- Both modes acquire only on-screen targets inside FOV and range.
                local score = byDistance and t.dist or cand.fovD2
                if score < bestScore then
                    bestScore = score
                    best = cand
                end
            end
        end
    end
    if CFG.aimSticky and curTarget ~= nil then return curCand, true end
    if curCand ~= nil then return curCand, true end
    return best, false
end

-- Adaptive gain tuned for recoil-heavy weapons, with a settle region:
-- pull hard when the error is large, stop growing and bleed back to base once
-- the target is centered so it does not hunt left/right around the point.
local GAIN_REL_CAP = 3.5
local GAIN_KICK = 1.22
local GAIN_ATTACK = 1.06
local GAIN_DECAY = 0.55
local GAIN_SETTLE_ERR = 6.0

local AIM_REF_HZ = 60

local function adaptAxis(gain, sent, err, prevErr, base, k)
    local aerr = math_abs(err)
    local aperr = math_abs(prevErr)
    local cap = base * GAIN_REL_CAP
    if gain > cap then gain = cap end
    if sent == 0 then return gain end
    if aerr < GAIN_SETTLE_ERR and aperr < GAIN_SETTLE_ERR then
        if gain > base then return math_max(base, gain * (0.82 ^ k)) end
        return gain
    end
    if prevErr * err < 0 then
        return math_max(base, gain * (GAIN_DECAY ^ k))
    end
    if aerr <= 2 then return gain end
    if aperr > 6 and aerr > aperr * 1.15 and aerr > 8 then
        return math_min(cap, gain * (GAIN_KICK ^ k))
    elseif aperr > 8 and aerr < aperr * 0.62 and aerr > 3 then
        return math_min(cap, gain * (GAIN_ATTACK ^ k))
    end
    return gain
end

local function adaptGain(dx, dy, k)
    local base = CFG.aimSens or 0.40
    local su = aim.slowUntil
    if su ~= nil then
        if os_clock() < su then
            -- fresh lock: hold sensitivity at the slider minimum
            base = math_min(base, AIM_LOW_SENS)
        else
            -- 0.5s elapsed: drop the brake and jump back to user sensitivity
            aim.slowUntil = nil
            if aim.gx < base then aim.gx = base end
            if aim.gy < base then aim.gy = base end
        end
    end
    if not aim.hasLast then return end
    aim.gx = adaptAxis(aim.gx, aim.sentX, dx, aim.lastDx, base, k)
    aim.gy = adaptAxis(aim.gy, aim.sentY, dy, aim.lastDy, base, k)
end

local function sendAimDelta(dx, dy, dt)
    -- time-normalize to a 60 Hz reference: twice the script rate moves half per
    -- tick, so sensitivity and convergence feel identical at 30, 60 or 360 Hz.
    local k = (dt or (1 / AIM_REF_HZ)) * AIM_REF_HZ
    if k < 0.05 then k = 0.05 elseif k > 3 then k = 3 end
    adaptGain(dx, dy, k)
    local err = math_sqrt(dx * dx + dy * dy)
    if err < 1.0 then return end

    -- soft entry while slowUntil is active: no error boost, tighter per-tick
    -- cap, and a ramp so the first frames don't yank the crosshair.
    local soft = 1.0
    local su = aim.slowUntil
    if su ~= nil then
        local remain = su - os_clock()
        if remain > 0 then
            -- ramp 0.25 → 1.0 over the slow window
            soft = 0.25 + 0.75 * (1.0 - math_min(1.0, remain / AIM_LOCK_SLOW))
        end
    end

    local boost = 1
    if soft >= 0.99 then
        if err > 48 then boost = 1.30
        elseif err > 20 then boost = 1.15 end
    end
    local mx = dx * aim.gx * boost * k * soft
    local my = dy * aim.gy * boost * k * soft
    local len = math_sqrt(mx * mx + my * my)
    -- never overshoot the target in a single step: soft landing near center.
    -- Fractions are per 60 Hz frame, converted to this tick's dt so the
    -- remaining-error decay is the same regardless of tick rate.
    local frac
    if soft < 0.99 then
        -- during lock-in: take a smaller bite of the error each tick
        frac = 1 - (0.65 ^ k)
    elseif err < 14 then
        frac = 1 - (0.45 ^ k)
    else
        frac = 1 - (0.20 ^ k)
    end
    local cap = err * frac
    if err > 0.001 and len > cap then
        local scale = cap / len
        mx = mx * scale
        my = my * scale
        len = cap
    end
    local maxStep = AIM_MAX_STEP * k * soft
    if len > maxStep then
        local scale = maxStep / len
        mx = mx * scale
        my = my * scale
    end
    aim.remX = aim.remX + mx
    aim.remY = aim.remY + my
    local ix = math_floor(aim.remX + (aim.remX >= 0 and 0.5 or -0.5))
    local iy = math_floor(aim.remY + (aim.remY >= 0 and 0.5 or -0.5))
    aim.remX = aim.remX - ix
    aim.remY = aim.remY - iy
    if ix ~= 0 or iy ~= 0 then
        pcall(moveRelFn, ix, iy)
    end
    aim.sentX = ix
    aim.sentY = iy
    aim.lastDx = dx
    aim.lastDy = dy
    aim.hasLast = true
end

local function runAimbot(cx, cy, wf)
    if not CFG.aimbot then
        aimReset()
        aim.target = nil
        S.locked = nil
        return
    end
    if type(moveRelFn) ~= "function" or not aimHeld() then
        -- releasing RMB always drops the lock: the next hold picks a fresh target
        aimReset()
        aim.target = nil
        S.locked = nil
        return
    end
    local now = os_clock()
    local dt = now - (aim.lastNow or now)
    if dt <= 0 then dt = 1 / 60 end
    if dt > 0.05 then dt = 0.05 end
    aim.lastNow = now

    local best, holding = pickLocked(cx, cy, wf)
    if best == nil then
        if holding then
            if aim.target ~= nil then S.locked = aim.target end
            aim.locked = true
            return
        end
        aimReset()
        aim.target = nil
        S.locked = nil
        return
    end
    if aim.target ~= best.t.label then
        aim.target = best.t.label
        aim.since = now
        aim.remX, aim.remY = 0, 0
        aim.lastDx, aim.lastDy = 0, 0
        aim.sentX, aim.sentY = 0, 0
        aim.hasLast = false
        -- fresh target: brake to minimum sensitivity for 0.5s, then release
        aim.slowUntil = now + AIM_LOCK_SLOW
        local low = math_min(CFG.aimSens or 0.40, AIM_LOW_SENS)
        aim.gx = low
        aim.gy = low
    end
    S.locked = best.t.label
    aim.locked = true
    if best.dx ~= 0 or best.dy ~= 0 then
        sendAimDelta(best.dx, best.dy, dt)
    end
end

-- ===== main loop ============================================================

local function tick()
    S.frame = S.frame + 1
    local frame = S.frame
    local now = os_clock()
    local cam = workspace.CurrentCamera
    if cam == nil then return end
    S.cam = cam

    if S.vpAt == nil or (now - S.vpAt) >= 0.5 then
        S.vpAt = now
        local ok, vp = pcall(propGet, cam, "ViewportSize")
        if ok and vp ~= nil then
            S.vw, S.vh = vp.X, vp.Y
        end
    end
    local vw, vh = S.vw, S.vh
    local cx, cy = vw * 0.5, vh * 0.5

    refreshPlayers()
    if S.pruneAt == nil or (now - S.pruneAt) >= 1.0 then
        S.pruneAt = now
        pruneGonePlayers()
    end

    updateCamRight(cam, now)

    local camPos = cam.Position
    local n = 0
    if CFG.aimbot or CFG.esp then
        n = collectTargets(camPos, frame)
    else
        for i = 1, #tbuf do tbuf[i] = nil end
    end
    S.targetCount = n

    updateEsp(vw, vh)

    local wf = getWeaponFrame(cam, now)
    updateFovCircle(cx, cy)
    runAimbot(cx, cy, wf)

    S._fpsFrames = S._fpsFrames + 1
    if (now - S._fpsAt) >= 0.5 then
        S.fps = math_floor(S._fpsFrames / (now - S._fpsAt) + 0.5)
        S._fpsFrames = 0
        S._fpsAt = now
    end
end

local genToken = (_G.__TTK_ASSIST_GEN or 0)
if type(getgenv) == "function" then
    pcall(function()
        local gv = getgenv()
        if type(gv) == "table" then
            local g = gv.__TTK_ASSIST_GEN
            if type(g) == "number" and g > genToken then genToken = g end
        end
    end)
end
genToken = genToken + 1
_G.__TTK_ASSIST_GEN = genToken
if type(getgenv) == "function" then
    pcall(function()
        local gv = getgenv()
        if type(gv) == "table" then gv.__TTK_ASSIST_GEN = genToken end
    end)
end
local function staleGen()
    return (_G.__TTK_ASSIST_GEN or 0) ~= genToken
end

local conns = {}
local stopAll
local disposed = false
-- Paced loop: only wakes updateHz times/sec so an unthrottled client (3k+ fps)
-- does not pay a Lua round-trip every render frame. ESP smoothness comes from
-- a high enough updateHz + always-fresh camRight, not from RenderStepped.
task.spawn(function()
    while not S.stop do
        if staleGen() then stopAll() break end
        local hz = CFG.updateHz or 240
        if hz < 15 then hz = 15 elseif hz > 1000 then hz = 1000 end
        local t0 = os_clock()
        local okT, err = pcall(tick)
        if not okT and not S._errLogged then
            S._errLogged = true
            log("tick error: " .. tostring(err))
        end
        local spent = os_clock() - t0
        local wait = (1.0 / hz) - spent
        if wait < 0 then wait = 0 end
        task.wait(wait)
    end
end)

local function pushLog(msg)
    print("[TTK] " .. tostring(msg))
end

-- ===== aim key capture ======================================================

local VK_NAMES = {
    [0x01] = "LMB", [0x02] = "RMB", [0x04] = "MMB", [0x05] = "X1", [0x06] = "X2",
    [0x08] = "Backspace", [0x09] = "Tab", [0x0D] = "Enter", [0x10] = "Shift",
    [0x11] = "Ctrl", [0x12] = "Alt", [0x13] = "Pause", [0x14] = "CapsLock",
    [0x1B] = "Esc", [0x20] = "Space", [0x21] = "PgUp", [0x22] = "PgDn",
    [0x23] = "End", [0x24] = "Home", [0x25] = "Left", [0x26] = "Up",
    [0x27] = "Right", [0x28] = "Down", [0x2D] = "Insert", [0x2E] = "Delete",
}
for i = 0x30, 0x39 do VK_NAMES[i] = string.char(i) end
for i = 0x41, 0x5A do VK_NAMES[i] = string.char(i) end
for i = 0x70, 0x7B do VK_NAMES[i] = "F" .. tostring(i - 0x70 + 1) end
for i = 0x60, 0x69 do VK_NAMES[i] = "Num" .. tostring(i - 0x60) end
for _, v in ipairs({ 0x0E, 0x0F, 0x1C, 0x1D, 0x2C, 0x2F, 0x5B, 0x5C, 0x90, 0x91 }) do
    VK_NAMES[v] = "VK" .. string_fmt("%02X", v)
end

local KEY_SCAN = { 0x01, 0x02, 0x04, 0x05, 0x06 }
do
    local seen = { [0x01] = true, [0x02] = true, [0x04] = true, [0x05] = true, [0x06] = true }
    local function add(v)
        if not seen[v] then seen[v] = true; KEY_SCAN[#KEY_SCAN + 1] = v end
    end
    for i = 0x30, 0x39 do add(i) end
    for i = 0x41, 0x5A do add(i) end
    for i = 0x70, 0x7B do add(i) end
    for i = 0x60, 0x69 do add(i) end
    for _, v in ipairs({ 0x08, 0x09, 0x0D, 0x10, 0x11, 0x12, 0x13, 0x14, 0x1B, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x2D, 0x2E }) do add(v) end
end

local function vkName(vk)
    return VK_NAMES[vk] or ("VK" .. string_fmt("%02X", vk or 0))
end

local function keyIsDown(vk)
    if vk == 0x02 and type(isMouse2Fn) == "function" then
        local ok, v = pcall(isMouse2Fn)
        if ok then return v == true end
    end
    if vk == 0x01 and type(isMouse1Fn) == "function" then
        local ok, v = pcall(isMouse1Fn)
        if ok then return v == true end
    end
    if type(isKeyFn) == "function" then
        local ok, v = pcall(isKeyFn, vk)
        return ok and v == true
    end
    return false
end

local function firstKeyDown()
    for i = 1, #KEY_SCAN do
        local vk = KEY_SCAN[i]
        if keyIsDown(vk) then return vk end
    end
    return nil
end

local function beginKeyCapture()
    S.captureKey = { t = os_clock(), armed = false }
    log("aim key: press the key you want")
end

-- ===== UI value sync ========================================================
-- The config must follow whatever the menu shows, even if the host UI never
-- fires our callbacks: poll the live widget values and mirror them into CFG.

local function applyUiValue(w, raw)
    local kind = w.kind
    local key = w.key
    if kind == "toggle" then
        local v = (raw == true or raw == 1 or raw == "true")
        if CFG[key] ~= v then
            CFG[key] = v
            S.cfgDirty = true
        end
    elseif kind == "int" or kind == "combo" then
        local n = tonumber(raw)
        if n == nil then return end
        n = math_floor(n + 0.5)
        if kind == "combo" then
            local maxIndex = key == "aimMode" and (#AIM_MODES - 1) or (#AIM_PARTS - 1)
            if n < 0 then n = 0 elseif n > maxIndex then n = maxIndex end
        end
        if CFG[key] ~= n then
            CFG[key] = n
            S.cfgDirty = true
        end
    elseif kind == "float" then
        local n = tonumber(raw)
        if n == nil then return end
        if CFG[key] ~= n then
            CFG[key] = n
            S.cfgDirty = true
        end
    end
end

local function syncFromUi()
    local ui = MatchaUI
    if ui == nil then return end
    local list = S.uiWidgets
    if list == nil then return end
    local okG, getFn = pcall(propGet, ui, "GetValue")
    if not okG or type(getFn) ~= "function" then return end
    for i = 1, #list do
        local w = list[i]
        if w.kind ~= nil then
            local ok, raw = pcall(callGetValue, ui, w.id)
            if ok then
                if raw ~= nil then w.seen = true end
                if w.seen and (raw ~= nil or w.kind == "toggle") then
                    applyUiValue(w, raw)
                end
            end
        end
    end
end

-- ===== team / config thread =================================================

task.spawn(function()
    local lastTeam = 0
    local lastSave = 0
    while not S.stop do
        if staleGen() then
            stopAll()
            break
        end
        task.wait(0.03)
        local now = os_clock()
        if (now - lastTeam) >= 1.0 then
            lastTeam = now
            pcall(refreshMyTeam)
        end
        if S.aimKeyWidget ~= nil then
            local okK, k = pcall(callGetKey, S.aimKeyWidget)
            if okK and type(k) == "number" then
                k = math_floor(k + 0.5)
                if k >= 1 and k <= 255 and k ~= CFG.aimKeyCode then
                    CFG.aimKeyCode = k
                    S.cfgDirty = true
                end
            end
        elseif S.captureKey ~= nil then
            local cap = S.captureKey
            local vk = firstKeyDown()
            if not cap.armed then
                if vk == nil then cap.armed = true end
            elseif vk ~= nil then
                CFG.aimKeyCode = vk
                S.captureKey = nil
                S.cfgDirty = true
                log("aim key: " .. vkName(vk))
            end
            if S.captureKey ~= nil and (now - cap.t) > 6 then
                S.captureKey = nil
                log("aim key: cancelled")
            end
        end
        if (now - (S.uiPollAt or 0)) >= 0.05 then
            S.uiPollAt = now
            pcall(syncFromUi)
        end
        if S.cfgDirty and (now - lastSave) >= 0.4 then
            lastSave = now
            S.cfgDirty = false
            saveConfig()
        end
        -- nudge the VM's collector so short-lived tables/vectors piling up in
        -- the hot loop never turn into a long GC pause
        if (now - (S.gcAt or 0)) >= 5.0 then
            S.gcAt = now
            if type(gcStepFn) == "function" then pcall(gcStepFn, "step") end
        end
    end
end)
-- ===== UI ===================================================================

local UI_IDS = {}

local function cycleAlly()
    local list = othersSorted()
    if #list == 0 then
        pushLog("ally: no other players")
        return
    end
    local idx = 0
    for i, p in ipairs(list) do
        if tostring(p.Name) == tostring(S.allySel) then idx = i end
    end
    idx = (idx % #list) + 1
    S.allySel = tostring(list[idx].Name)
    pushLog("ally selected: " .. S.allySel .. (S.allyNames[S.allySel] and " [ON]" or " [off]"))
end

local function toggleAlly()
    local list = othersSorted()
    if #list == 0 then return end
    local sel = nil
    for _, p in ipairs(list) do
        if tostring(p.Name) == tostring(S.allySel) then sel = p end
    end
    if sel == nil then sel = list[1] end
    S.allySel = tostring(sel.Name)
    S.allyNames[S.allySel] = not (S.allyNames[S.allySel] == true)
    pushLog("ally " .. S.allySel .. ": " .. (S.allyNames[S.allySel] and "ON" or "off"))
    S.cfgDirty = true
end

local function getUI()
    if uiUsable(MatchaUI) then return MatchaUI end
    local u = uiLookup()
    if uiUsable(u) then
        MatchaUI = u
        return u
    end
    return nil
end

local function uiWarn(msg)
    print("[TTK] UI: " .. tostring(msg))
end

local function refreshUi()
    local ui = getUI()
    if ui == nil then return false end
    pcall(function()
        if type(ui.RemoveTab) == "function" then ui.RemoveTab("TTK Assist") end
    end)

    local widgets = {}
    local function remember(id, key, kind)
        widgets[#widgets + 1] = { id = id, key = key, kind = kind }
    end

    local function regToggle(sec, id, label, key)
        remember(id, key, "toggle")
        local okR, errR = pcall(function()
            sec:Toggle(id, label, CFG[key] == true, function(on)
                local v = (on == true or on == 1 or on == "true")
                if CFG[key] ~= v then
                    CFG[key] = v
                    S.cfgDirty = true
                end
            end)
        end)
        if not okR then uiWarn("Toggle " .. tostring(id) .. " failed: " .. tostring(errR)) end
    end

    local function regInt(sec, id, label, mn, mx, key)
        remember(id, key, "int")
        local okR, errR = pcall(function()
            sec:SliderInt(id, label, mn, mx, CFG[key], function(v)
                if type(v) ~= "number" then return end
                local n = math_floor(v + 0.5)
                if CFG[key] ~= n then
                    CFG[key] = n
                    S.cfgDirty = true
                end
            end)
        end)
        if not okR then uiWarn("SliderInt " .. tostring(id) .. " failed: " .. tostring(errR)) end
    end

    local function regFloat(sec, id, label, mn, mx, key, fmt)
        remember(id, key, "float")
        local okR, errR = pcall(function()
            sec:SliderFloat(id, label, mn, mx, CFG[key], fmt or "%.2f", function(v)
                if type(v) ~= "number" then return end
                if CFG[key] ~= v then
                    CFG[key] = v
                    S.cfgDirty = true
                end
            end)
        end)
        if not okR then uiWarn("SliderFloat " .. tostring(id) .. " failed: " .. tostring(errR)) end
    end

    local function regColor(sec, id, label, key)
        local c = PAL[key] or { 255, 255, 255 }
        pcall(function()
            sec:ColorPicker(id, c[1], c[2], c[3], 255, function(r, g, b, a)
                if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return end
                if r <= 1 and g <= 1 and b <= 1 then r, g, b = r * 255, g * 255, b * 255 end
                PAL[key] = { clamp255(r + 0.5), clamp255(g + 0.5), clamp255(b + 0.5) }
                refreshPalette()
                S.cfgDirty = true
            end)
        end)
    end

    local ok, err = pcall(function()
        ui.AddTab("TTK Assist", function(tab)
            local secAim = tab:Section("Aimbot", "Left")
            regToggle(secAim, "ttk_aim", "Aimbot", "aimbot")
            regToggle(secAim, "ttk_sticky", "Sticky target", "aimSticky")
            remember("ttk_aimpart", "aimPart", "combo")
            local okC, errC = pcall(function()
                secAim:Combo("ttk_aimpart", "Aim point", AIM_PARTS, CFG.aimPart or 0, function(idx)
                    local n = tonumber(idx)
                    if n == nil then return end
                    n = math_floor(n + 0.5)
                    if n < 0 then n = 0 elseif n > #AIM_PARTS - 1 then n = #AIM_PARTS - 1 end
                    if CFG.aimPart ~= n then
                        CFG.aimPart = n
                        S.cfgDirty = true
                    end
                end)
            end)
            if not okC then uiWarn("Combo ttk_aimpart failed: " .. tostring(errC)) end
            remember("ttk_aimmode", "aimMode", "combo")
            local okM, errM = pcall(function()
                secAim:Combo("ttk_aimmode", "Target selection", AIM_MODES, CFG.aimMode or 1, function(idx)
                    local n = tonumber(idx)
                    if n == nil then return end
                    n = math_floor(n + 0.5)
                    if n < 0 then n = 0 elseif n > #AIM_MODES - 1 then n = #AIM_MODES - 1 end
                    if CFG.aimMode ~= n then
                        CFG.aimMode = n
                        S.cfgDirty = true
                    end
                end)
            end)
            if not okM then uiWarn("Combo ttk_aimmode failed: " .. tostring(errM)) end
            regInt(secAim, "ttk_fov", "FOV (px)", 20, 600, "aimFov")
            regFloat(secAim, "ttk_sens", "Sensitivity", 0.10, 4.00, "aimSens", "%.2f")
            -- native Matcha keybind pill in its own section: click it, press any key
            local secKey = tab:Section("Aim key", "Left")
            pcall(function()
                local kb = secKey:Keybind("ttk_aimkey", CFG.aimKeyCode or 0x02, "hold")
                if kb ~= nil then
                    S.aimKeyWidget = kb
                else
                    secKey:Button("Click to bind", beginKeyCapture)
                end
            end)

            local secEsp = tab:Section("ESP", "Right")
            regToggle(secEsp, "ttk_esp", "ESP", "esp")
            regToggle(secEsp, "ttk_box", "Box", "espBox")
            regToggle(secEsp, "ttk_names", "Name + HP + dist", "espNames")
            regToggle(secEsp, "ttk_lines", "Lines", "espLines")
            regToggle(secEsp, "ttk_health", "Health bar", "espHealthBar")
            regToggle(secEsp, "ttk_teams", "Ignore team", "teamFilter")
            regInt(secEsp, "ttk_range", "ESP range", 100, 2500, "espRange")
            regInt(secEsp, "ttk_max", "Max targets", 1, 64, "espMaxTargets")
            regInt(secEsp, "ttk_thick", "Thickness", 1, 5, "espThickness")
            regInt(secEsp, "ttk_hz", "Script update rate (Hz)", 15, 1000, "updateHz")

            local secColors = tab:Section("Colors", "Right")
            regColor(secColors, "ttk_col_enemy", "Enemy color", "enemy")
            regColor(secColors, "ttk_col_target", "Target color", "target")
            regColor(secColors, "ttk_col_line", "Line color", "line")
            regColor(secColors, "ttk_col_fov", "FOV color", "fov")

            local secTeam = tab:Section("Team", "Left")
            pcall(function() secTeam:Button("Ally: next player", cycleAlly) end)
            pcall(function() secTeam:Button("Ally: toggle selected", toggleAlly) end)
        end)
    end)
    if not ok then
        uiWarn("AddTab failed: " .. tostring(err))
        return false
    end
    S.uiWidgets = widgets

    -- config file is the source of truth: push it into the widgets.
    -- twice, in case the host UI applies its own defaults right after AddTab.
    if type(ui.SetValue) == "function" then
        local function pushValues()
            if S.stop or staleGen() then return end
            for i = 1, #widgets do
                local w = widgets[i]
                pcall(function() ui.SetValue(w.id, CFG[w.key]) end)
            end
            if S.aimKeyWidget ~= nil then
                pcall(function()
                    if type(S.aimKeyWidget.SetKey) == "function" then
                        S.aimKeyWidget:SetKey(CFG.aimKeyCode or 0x02)
                    end
                end)
            end
        end
        task.defer(pushValues)
        task.spawn(function()
            task.wait(0.4)
            pushValues()
        end)
    end
    return true
end

-- ===== cleanup ==============================================================

stopAll = function()
    if disposed then return end
    disposed = true
    S.stop = true
    for _, e in pairs(S.entries) do destroyEntry(e) end
    S.entries = {}
    for i = 1, #entryPool do destroyEntry(entryPool[i]) end
    entryPool = {}
    if fovCircle ~= nil then
        removeDraw(fovCircle.obj)
        fovCircle = nil
    end
    for i = 1, #conns do pcall(function() conns[i]:Disconnect() end) end
    conns = {}
    local all = {}
    for o in pairs(drawObjs) do all[#all + 1] = o end
    drawObjs = {}
    for i = 1, #all do removeDraw(all[i]) end
    S.captureKey = nil
    S.aimKeyWidget = nil
    S.uiWidgets = nil
    S.cfgDirty = false
    saveConfig()
    -- remove our tab unless a newer instance already owns the name
    if not staleGen() then
        local ui = MatchaUI
        if ui ~= nil then
            pcall(function()
                if type(ui.RemoveTab) == "function" then ui.RemoveTab("TTK Assist") end
            end)
        end
    end
    print("[TTK] stopped")
end

_G.__TTK_STOP = stopAll
_G.__TTK_DISPOSE = stopAll

-- ===== start ================================================================

refreshPlayers()
refreshMyTeam()
do
    pcall(function()
        local c1 = Players.PlayerAdded:Connect(refreshPlayers)
        if c1 ~= nil then conns[#conns + 1] = c1 end
        local c2 = Players.PlayerRemoving:Connect(refreshPlayers)
        if c2 ~= nil then conns[#conns + 1] = c2 end
    end)
end
local tabOk = refreshUi()
print("[TTK] loaded | UI=" .. tostring(tabOk) .. " | aim=RMB | config=" .. CONFIG_FILE)
if not tabOk then
    task.spawn(function()
        for i = 1, 20 do
            task.wait(0.5)
            if S.stop or staleGen() then return end
            if refreshUi() then
                print("[TTK] UI registered on retry " .. tostring(i))
                return
            end
        end
        print("[TTK] UI unavailable: Matcha UI global not found")
    end)
end
