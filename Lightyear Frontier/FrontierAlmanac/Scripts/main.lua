-- Frontier Almanac - Lightyear Frontier, UE4SS v4.0.0.
-- READ-ONLY: it reads crop records and changes nothing in the game.
-- 0.8: while the F6 panel is open it takes the mouse (UIOnly input, cursor on),
-- and gives it back on close. Settings are saved to settings.txt in its folder.
-- 0.9: the Seeds page also counts seeds in storage buildings (chests).
-- 0.9.1: the mound card says how many days until the crop dies without water.
-- 0.9.2: that line is plain text in the default font (no emoji, no game font).
-- 0.9.3: crash fix - cached icon textures are kept referenced (see ui.lua texture()).
-- 0.9.4: 'Empty, never seen planted' row name; diag log cap 300 -> 5000.
-- 0.9.5: the side panel and the card hide while a game menu is open (menu_open()).
-- 0.9.6: a part-planted patch is named after its crop: "Wheat (1 of 30)"; the
--        radial menu hides the side panel and card too.
-- 0.9.7: F6 Layout page: recommended patch size from the Seed Shooter unlocked
--        (none = 9, a 3x3 block; Mk. 1 = 25), and each patch's next crop for High Yield.
-- 0.9.8: the Layout tab draws the farm mound by mound (any field shape), each
--        patch's crop icon and number, "Next: <crop> in N days" per patch, and a
--        Patches / Field choice for the recommended sizes (a list, never a shape).
-- 0.9.9 (0.9.8 run): the drawing is seen from above and straightened; numbers
--        explained; an empty patch shows its next crop; "Next" drops crops already
--        growing; Auto detects patches or field; a ripe crop gets no death
--        countdown (measured); seeds in storage count toward To Fill, shared over
--        a split crop's patches; unlocked modules read from struct elements too.
--        The panel key is now F2 (was F6).
-- 0.9.10 (0.9.9 run): the drawing's tilt is measured exactly (no 5-degree steps);
--        flip buttons (left-right, top-bottom) on the Layout tab;
--        the UnlockedMechModules read logs what it got.
-- 0.9.11: a crop split over two or more patches: its rows show "needs N" and one
--        crop line follows (copy review's idea).
-- 0.9.12 (0.9.11 run): UnlockedMechModules is a struct: look for the list inside it.
--        The side panel's Seeds / To fill columns and crop lines are gone; the
--        Seeds tab shows, per crop, carried, stored, To fill, To make, Replants
--        (held = carried + storage). F3 shows / hides the side panel. Map marks
--        no longer overlap; the water drop keeps its shape.
-- 0.9.13: game stage on the Layout page: the highest delivery milestone unlocked
--        (UnlockedMilestones on the delivery system, read only), the farming tools
--        it gives, and the next milestone that changes farming. A field block
--        divides the seeds held by the seeds a mound takes (2 from Shooter Mk. 4).
-- 0.9.14: the death countdown is gone (tester: "we can't support it"). The card
--        and panel show dry nights only, "!" from 2; CropDaysToDie is no longer read.
-- 0.10.0: the plot split (tester). Layout tab: a Goal choice (High Yield /
--        Mutations) picks each patch's next crop; a Patch size choice (Recommended or
--        your own); each crop's mounds come from the seeds held, capped at the patch
--        size; each patch gets one next crop of its own, and unlocked crops no patch
--        takes are listed. Saved as goal= / size= in settings.txt.
-- 0.10.1 (0.10.0 run): the Patch size buttons are gone (the recommended size is a
--        statement only); in Patches mode each crop's number is the mounds you have
--        for it; the mound card drops crops already growing. size= is no longer saved.
-- 0.11.0 DESIGN PASS (tester): everything in the game's own style (its
--        font, colours, outline and box / button art; see ui.lua). F2 is a full
--        menu with a header: our logo (art review's icon, Assets\), name, version, Report
--        a Bug (writes a report file, opens GitHub) and Request a Feature. The side
--        panel and card hide while it is open. Under the side panel: Seeds to
--        replant (inventory, storage, extract). An empty farm shows no "Day 0".
-- 0.11.1 (0.11.0 run): an empty farm draws the side panel ("No mounds yet"); the tab
--        and toggle highlight is a layer shown / hidden (the style swap didn't redraw);
--        Settings note reworded; F2 backdrop darker; no scroll bar; notes wrap.
-- 0.11.2 (0.11.1 run, the tester): buttons in the game's red with its yellow-outlined hover
--        (StandardButtonExp10 / Exp7, the art its option rows use); F2's scroll bar is
--        back as the game's amber thumb, shown only when a page is longer than the menu.
-- 0.13.5 (0.13.4 run): "away from the farm" is the game's own home area, not 50 m from
--        the mounds; F3 out there shows the side panel for 15 s; a planter pot is a pot,
--        not a stray mound; the side panel lists only seeds still to make or splice.
-- 0.13.6 (G1 for 1.0, the tester): the F3 look is 10 s ("go for 10 seconds"); the
--        mound card's empty title is "Empty Mound" (copy review); comments below brought up to date.
--
-- 0.1: the surface is TEXT in the UE4SS log (ue4ss\UE4SS.log); the screen comes next.
--   - a farm report: per patch, yield effect, days to harvest, rows needing water
--     - printed once the farm is read, then whenever any of that changes;
--   - a mound card: when you aim at a mound, its harvest and water today (0.6),
--     and which crops give High Yield / Mutation
--     on its soil.
--
-- How it reads (all measured with LYFProbe):
--   BP_CropManager_C:FindCrop(id, out) fills `out` with the crop's CropData.
--   Crop ids are dense from 0. PlayerObjectFocus_CropId = the mound aimed at.
-- Reads are SLICED (SLICE ids per farm tick, about 300 ms since 0.8.1) so no frame does all 270 at once.
-- Server_* functions (which change crops) are never called.
-- ONE key bind (0.7): CONTROL_KEY opens/closes the control panel. The game's own
-- bindings (UINavInput.ini, measured) leave F1-F7 and F9-F12 free;
-- a letter would fire while typing on a sign, so the default is an F key.

local MOD, VERSION = "FrontierAlmanac", "1.0.0"
local SLICE = 30
local ID_MARGIN = 20      -- keep probing this many ids past the highest found

-- 0.13.0 LOGGING OFF IN RELEASE (tester, design phase: no log "that could get shipped"). The mod
-- writes nothing to UE4SS.log unless a file named devlog.txt sits in its own folder. Only
-- LYF's installer puts it there (install-lyf-mod.ps1 -DevLog), for test runs; the release
-- zip never has it.
local LOG_ON = false
do
    local src = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = src:match("^(.*)[/\\]") or "."
    local root = dir:match("^(.*)[/\\]Scripts$") or dir
    local f = io.open(root .. "/devlog.txt", "r")
    if f then f:close(); LOG_ON = true end
end
local function log(msg) if LOG_ON then print("[" .. MOD .. "] " .. tostring(msg) .. "\n") end end
-- Diagnostic lines (0.5.1: the 0.5.0 card never appeared and the log could not
-- say why). Capped so a long session can't flood the log.
-- 0.9.4: 300 -> 5000. The 0.9.3 run hit 300 after 2 of its 7 minutes, hiding the
-- card and both F6 opens. 5000 lines is about 1 MB of log, enough for an hour of play.
local DIAG_MAX, diagN = 5000, 0
local function diag(msg)
    if diagN >= DIAG_MAX then return end
    diagN = diagN + 1
    log("diag: " .. tostring(msg) .. (diagN == DIAG_MAX and " (diag cap reached)" or ""))
end

-- Load sibling modules from this mod's Scripts folder.
local MOD_DIR
do
    local src = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = src:match("^(.*)[/\\]") or "."
    package.path = dir .. "/?.lua;" .. package.path
    MOD_DIR = dir:match("^(.*)[/\\]Scripts$") or dir
end
local farm = require("farm")
local ui = require("ui")
ui.quiet = not LOG_ON
local crops = require("crops")
local help = require("help")
-- 0.11.0: art review's icon, copied byte for byte; the icon, not the full mark, below
-- 256 px (art review's rule).
ui.set_logo_file(MOD_DIR .. "/Assets/lukas-mods-lyf-icon-transparent-128.png")

local function valid(o)
    if not o then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function find_manager()
    local ok, all = pcall(function() return FindAllOf("BP_CropManager_C") end)
    if not ok or not all then return nil end
    for _, o in ipairs(all) do
        if valid(o) then
            local okP, p = pcall(function() return o:GetFullName() end)
            if okP and p and not p:find("Default__", 1, true) then return o end
        end
    end
    return nil
end
local function num(v) return tonumber(v) or 0 end
local function str(v)   -- FName/FString userdata -> Lua string
    if v == nil then return "None" end
    if type(v) == "string" then return v end
    local ok, s = pcall(function() return v:ToString() end)
    if ok and type(s) == "string" then return s end
    return tostring(v)
end

-- One crop, or nil. Copies plain values out of the game's table at once.
local function read_crop(cm, id)
    local out = {}
    local ok, found = pcall(function() return cm:FindCrop(id, out) end)
    if not ok or found ~= true then return nil end
    local c = { id = id, plant = str(out.PlantName), water = num(out.Water),
        dsw = num(out.DaysSinceWatered), cdd = num(out.ConsecutiveDryDays), tdw = num(out.TotalDaysWatered),
        day = num(out.LastTickedDay), soil = num(out.SoilType), stack = num(out.SeedStackCount) }
    -- 0.11.8: the game's Mutated flag (CropData.bIsHighQuality), for the LOG only (the tester's
    -- spliced-Wheat run). Never shown: the tester, "takes the 'chance' out of the game".
    pcall(function() c.mutated = out.bIsHighQuality == true end)
    -- 0.13.5: only BP_PlantablePotConstruct sets ShouldKeepPlantAlive (of all 1,949
    -- Blueprints), so CropData.bShouldKeepPlantAlive marks a planter pot's mound.
    pcall(function() c.pot = out.bShouldKeepPlantAlive == true end)
    local okL = pcall(function() c.x, c.y, c.z = out.Location.X, out.Location.Y, out.Location.Z end)
    if not okL or not c.x then return nil end
    return c
end

-- State across ticks.
local cm = nil
local cursor, maxFound, pass = 0, -1, {}
local lastSig, lastFocus, reported, lastDay = nil, nil, false, nil
local lastR = nil   -- the last stable farm analysis (0.7: the seed page uses it)
local draw_farm     -- defined after read_stacks (0.8: the side panel can show seeds)
-- 0.7.1: crop id -> { plant, stack, x, y } for the last crop SEEN on each mound.
-- A harvested mound reads PlantName "None" (0.7.0 run), so without this the seed
-- page and side panel lose what the patch grew.
-- 0.7.2 (tester: "the memory needs to survive saves"): kept in a file
-- in THIS MOD'S OWN FOLDER, one per world: memory-<WorldName>.txt, one line per
-- mound "id plant stack x y". Never the game's save files. Each entry carries
-- the mound's position; an entry whose mound is somewhere else (another save
-- with the same world name) is dropped, never applied.
local memory, memoryWorld, memoryDirty, memorySavedAt = {}, nil, false, -math.huge
-- 0.12.0 PLANTING OPTIONS: the game day each crop was last seen growing, for "not planted
-- for about 10 days" (farm.pick_next). Kept in the same file as lines "C <crop> <day>";
-- builds before 0.12.0 skip those lines.
local lastGrown = {}
local MEMORY_SAVE_EVERY_S = 10
local function memory_path(world) return MOD_DIR .. "/memory-" .. world .. ".txt" end
local function world_name()
    local ok, all = pcall(function() return FindAllOf("BP_FarMechGameState_C") end)
    for _, gs in ipairs((ok and all) or {}) do
        local okP, p = pcall(function() return gs:GetFullName() end)
        if valid(gs) and okP and p and not p:find("Default__", 1, true) then
            local okW, w = pcall(function() return gs.WorldName end)
            if okW and w ~= nil then
                local s = str(w):gsub("[^%w_%-]", "_")
                if s ~= "" and s ~= "None" then return s end
            end
        end
    end
    return nil
end
local function load_memory(world)
    memory, memoryWorld, memoryDirty = {}, world, false
    lastGrown = {}
    local f = io.open(memory_path(world), "r")
    if not f then log("memory: none yet for world " .. world); return end
    local n = 0
    for line in f:lines() do
        local id, plant, stack, x, y = line:match("^(%d+) (%S+) (%-?%d+) (%-?[%d%.]+) (%-?[%d%.]+)")
        if id then
            memory[tonumber(id)] = { plant = plant, stack = tonumber(stack), x = tonumber(x), y = tonumber(y) }
            n = n + 1
        else
            local ce, cd = line:match("^C (%S+) (%-?%d+)")
            if ce and crops.CROPS[ce] then lastGrown[ce] = tonumber(cd) end
        end
    end
    f:close()
    log("memory: loaded " .. n .. " mounds for world " .. world)
end
local function save_memory(force)
    if not memoryWorld or not memoryDirty then return end
    if not force and os.clock() - memorySavedAt < MEMORY_SAVE_EVERY_S then return end
    memorySavedAt = os.clock()
    local ids = {}
    for id in pairs(memory) do ids[#ids + 1] = id end
    table.sort(ids)
    local path = memory_path(memoryWorld)
    local tmp = path .. ".tmp"
    local f, err = io.open(tmp, "w")
    if not f then diag("memory: save FAILED (" .. tostring(err) .. ")"); return end
    for _, id in ipairs(ids) do
        local m = memory[id]
        f:write(string.format("%d %s %d %.0f %.0f\n", id, m.plant, m.stack or 1, m.x or 0, m.y or 0))
    end
    local cs = {}
    for e in pairs(lastGrown) do cs[#cs + 1] = e end
    table.sort(cs)
    for _, e in ipairs(cs) do f:write(string.format("C %s %d\n", e, lastGrown[e])) end
    f:close()
    os.remove(path)
    local okR, errR = os.rename(tmp, path)
    if not okR then diag("memory: save FAILED at rename (" .. tostring(errR) .. ")"); return end
    memoryDirty = false
    diag("memory: saved " .. #ids .. " mounds for world " .. memoryWorld)
end

-- SETTINGS (0.8). the tester: "a settings screen inside to go with our
-- recommendations or set your own": "give the user the option of
-- what to show in the display panel". One file for every save on this PC:
-- settings.txt in this mod's folder, "key=on|off" per line.
-- 0.11.7: the side-panel key, named in the Settings row label (copy review: no hard-coded key).
local HIDE_KEY_LABEL = "F3"
local SETTINGS = {
    -- 0.9.12: F3 switches this one too (tester: "a way to quick toggle it off the
    -- screen so the player has the full field of view the game intends").
    { key = "panel", label = "Side Panel (" .. HIDE_KEY_LABEL .. ")", default = true },
    -- 0.9.12: the "seeds" and "need" side-panel columns are gone (tester, 0.9.11 run:
    -- "remove the Seeds needed from the upper portion"); old seeds= / need= lines in
    -- settings.txt are ignored.
    { key = "card", label = "Mound Card", default = true },
}
-- The Layout tab's choice (0.9.8 Patches / Field, the tester's sketch; 0.9.9 adds Auto,
-- the tester: "Can the mod just detect if the player is using Patches or Fields?").
-- Set by the buttons on that tab, saved in settings.txt as "layout=auto|patches|field".
local layoutMode = "auto"
local flipX, flipY = false, false   -- 0.9.10: the drawing's flip buttons, saved as flipx= / flipy=
local layGoal = "yield"             -- 0.10.0: goal=yield|mutate
-- 0.11.5 (tester, 0.11.4 run: "Let's create a box under the settings buttons to
-- check/uncheck what shows on the panel"; "All seven"): one check row per part of
-- the side panel, all on by default. Saved in settings.txt as show_<part>=on|off.
-- 0.11.6 (tester: "anything multiple lines looks cramped/weird"; art review: "Keep
-- the game's sizes; shorten the words"): one-line labels, saying what each part shows.
local SHOW = {
    { key = "show_day", part = "day", label = "Day" },
    { key = "show_chips", part = "chips", label = "Water and Harvest Counts" },
    { key = "show_yield", part = "yield", label = "Yield" },
    { key = "show_harvest", part = "harvest", label = "Harvest" },
    { key = "show_water", part = "water", label = "Water" },
    { key = "show_note", part = "note", label = "Harvest Days Note" },
    { key = "show_seeds", part = "seeds", label = "Seeds to Replant" },
}
local settings = {}
for _, x in ipairs(SETTINGS) do settings[x.key] = x.default end
for _, x in ipairs(SHOW) do settings[x.key] = true end
local SETTINGS_PATH = MOD_DIR .. "/settings.txt"
local function settings_str()
    local parts = {}
    for _, x in ipairs(SETTINGS) do parts[#parts + 1] = x.key .. " " .. (settings[x.key] and "on" or "off") end
    return table.concat(parts, ", ")
end
local function show_str()   -- 0.11.5: the side-panel parts switched off
    local off = {}
    for _, x in ipairs(SHOW) do if not settings[x.key] then off[#off + 1] = x.part end end
    return "panel parts hidden: " .. ((#off > 0) and table.concat(off, " ") or "none")
end
local function push_show()
    local t = {}
    for _, x in ipairs(SHOW) do t[x.part] = settings[x.key] end
    pcall(ui.set_show, t)
end
local function load_settings()
    local f = io.open(SETTINGS_PATH, "r")
    if not f then log("settings: defaults (" .. settings_str() .. ")"); return end
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(%a+)")
        if k and settings[k] ~= nil then settings[k] = (v == "on") end
        if k == "layout" and (v == "auto" or v == "patches" or v == "field") then layoutMode = v end
        if k == "flipx" then flipX = (v == "on") end
        if k == "flipy" then flipY = (v == "on") end
        if k == "goal" and (v == "yield" or v == "mutate" or v == "deliver") then layGoal = v end
    end
    f:close()
    log("settings: loaded (" .. settings_str() .. "; layout " .. layoutMode .. ")")
    log("settings: " .. show_str())
end
local function save_settings()
    local tmp = SETTINGS_PATH .. ".tmp"
    local f, err = io.open(tmp, "w")
    if not f then log("settings: save FAILED (" .. tostring(err) .. ")"); return end
    for _, x in ipairs(SETTINGS) do f:write(x.key .. "=" .. (settings[x.key] and "on" or "off") .. "\n") end
    for _, x in ipairs(SHOW) do f:write(x.key .. "=" .. (settings[x.key] and "on" or "off") .. "\n") end
    f:write("layout=" .. layoutMode .. "\n")
    f:write("flipx=" .. (flipX and "on" or "off") .. "\n" .. "flipy=" .. (flipY and "on" or "off") .. "\n")
    f:write("goal=" .. layGoal .. "\n")
    f:close()
    os.remove(SETTINGS_PATH)
    local ok, e = os.rename(tmp, SETTINGS_PATH)
    log("settings: " .. (ok and "saved" or ("save FAILED at rename (" .. tostring(e) .. ")")) .. " (" .. settings_str() .. "; layout " .. layoutMode .. ")")
end
load_settings()
push_show()

local function signature(r)
    local parts = { r.day }
    for _, p in ipairs(r.patches) do
        local s = p.status
        parts[#parts + 1] = table.concat({ p.name, s.planted, s.watered, s.ready, s.maxCdd,
            s.minLeft == math.huge and -1 or s.minLeft }, ":")
        for _, row in ipairs(p.rows) do parts[#parts + 1] = row.status.needWater end
    end
    return table.concat(parts, "|")
end

local lastCount = nil
-- 0.11.8: the world's growth speed (crops.set_growth). Asked of the game, read-only,
-- every GROWTH_EVERY_S while the farm is shown; logged when the days change.
local GROWTH_EVERY_S = 30
local growthAt, growthLogged = -math.huge, nil
local function read_growth()
    if os.clock() - growthAt < GROWTH_EVERY_S then return end
    growthAt = os.clock()
    local okL, lib = pcall(function() return StaticFindObject("/Script/FarMech.Default__PlaystyleSettings") end)
    if not (okL and valid(lib)) or not valid(cm) then
        if growthLogged ~= "none" then log("growth speed: PlaystyleSettings not found; using the table's days"); growthLogged = "none" end
        return
    end
    local scaled, n, fails = {}, 0, 0
    for engine, c in pairs(crops.CROPS) do
        local ok, v = pcall(function() return lib:GetScaledGrowthDays(cm, c.base) end)
        if ok and tonumber(v) then scaled[engine] = tonumber(v); n = n + 1 else fails = fails + 1 end
    end
    local changed = crops.set_growth(scaled)
    local msg = "growth speed: " .. n .. " crops read" .. (fails > 0 and (", " .. fails .. " failed") or "")
        .. "; " .. ((#changed > 0) and table.concat(changed, ", ") or "days as the table")
    if #changed > 0 or msg ~= growthLogged then
        if #changed > 0 or growthLogged == nil or growthLogged == "none" then log(msg) end
        growthLogged = msg
    end
end
-- 0.11.8: log-only, once per change: per crop, mounds the game has flagged Mutated.
local mutatedSig = nil
local function log_mutated(list)
    local by, total = {}, 0
    for _, c in ipairs(list) do
        if c.mutated and c.plant and c.plant ~= "None" and c.plant ~= "" then
            by[c.plant] = (by[c.plant] or 0) + 1; total = total + 1
        end
    end
    local parts = {}
    for p, n in pairs(by) do parts[#parts + 1] = crops.display(p) .. " " .. n end
    table.sort(parts)
    local msg = "mutated flag: " .. total .. " mounds" .. ((total > 0) and (" (" .. table.concat(parts, ", ") .. ")") or "")
    if msg ~= mutatedSig then mutatedSig = msg; log(msg) end
end
-- 0.13.3 (tester: "Can we adjust the mod so the panel doesn't show when you're not in
-- your farm?"). 0.13.5 (0.13.4 run): the game's own home area decides, not a distance
-- from the mounds. AFarmerCharacter.bIsInsideHomeArea: decompiled (build 26813491), the game
-- sets it true with a nearby home area and false when that goes nil. In the mech the
-- controller's MechNearbyHomeAreaConstructs counts too. Named properties only, nothing
-- called. Unreadable = nil = never hidden.
-- F3 away from the farm (tester: "you should always be able to call the panel just maybe
-- make it auto go away after 10-20 seconds"): away.peek = os.clock() when it hides again.
-- One table, not many locals: main.lua is at Lua's 200-locals limit.
local away = { PEEK_S = 10, pc = nil, was = false, cover = false, peek = nil, sig = nil }
function away.controller()
    if valid(away.pc) then return away.pc end
    away.pc = nil
    local ok, pcs = pcall(function() return FindAllOf("PlayerController") end)
    for _, pc in ipairs((ok and pcs) or {}) do
        local okP, p = pcall(function() return pc:GetFullName() end)
        if valid(pc) and okP and p and not p:find("Default__", 1, true) then
            local okF, f = pcall(function() return pc.FarmerCharacter end)
            if okF and valid(f) then away.pc = pc; break end
        end
    end
    return away.pc
end
-- true / false = inside / outside the home area, nil = can't tell.
function away.at_home()
    local pc = away.controller()
    if not pc then return nil end
    local okF, f = pcall(function() return pc.FarmerCharacter end)
    if not okF or not valid(f) then return nil end
    local okI, inside = pcall(function() return f.bIsInsideHomeArea end)
    if not okI or type(inside) ~= "boolean" then return nil end
    local okM, inMech = pcall(function() return f.bIsInMech end)
    inMech = okM and inMech == true
    local near = nil
    if inMech then
        local okN, n = pcall(function() return #pc.MechNearbyHomeAreaConstructs end)
        near = okN and tonumber(n) or nil
    end
    local sig = "home area: flag " .. tostring(inside) .. ", in mech " .. tostring(inMech)
        .. (inMech and (", mech areas " .. tostring(near)) or "")
    if sig ~= away.sig then away.sig = sig; log(sig) end
    return inside or (near ~= nil and near > 0)
end
local accept_pass
-- 1.0.0 (run 7, the tester: "Show Reading your farm"). Right after a load the game
-- hands over no mounds for a while (run 7: 28 s; run 5: 40 s), and two empty passes
-- in a row were taken as "No crops planted" on a full farm. Until the first real
-- read, the side panel and the F2 pages say READING instead. An empty read counts
-- only when no mounds are remembered for this world (a new farm), or after READ_WAIT_S
-- (60 s: the claim says "up to about a minute"; measured 28 s in run 7, 40 s in run 5).
local READING, READ_WAIT_S = "Reading your farm...", 60
local foundAt, waitLogged = os.clock(), false
local function finish_pass()
    local list = pass
    pass, cursor = {}, 0
    -- 0.11.1 (0.11.0 run, the tester: "without any mounds down it looks like the side panel is
    -- gone all together"): an empty farm is a real answer too. It still has to repeat
    -- (the stability check below) before it is shown, so a farm still loading won't
    -- flash "no mounds" for long.
    -- A pass takes ~2-3 s. If the night ticked during it, the crops are a mix of
    -- two days (seen: a day-48/day-49 mix) - throw it away and re-read.
    local lo, hi = math.huge, -math.huge
    for _, c in ipairs(list) do
        if c.day < lo then lo = c.day end
        if c.day > hi then hi = c.day end
    end
    if #list > 0 and lo ~= hi then return end
    -- While the farm loads, early passes miss crops (seen: 240 of 270). Show a
    -- pass only when the previous pass found the same number of crops.
    local stable = (lastCount == #list)
    lastCount = #list
    if not stable then return end
    accept_pass(list)
end
-- 0.11.7: a read that is shown (from finish_pass, or from Refresh).
accept_pass = function(list)
    if not memoryWorld then
        local w = world_name()
        if w then load_memory(w) end
    end
    if #list == 0 and next(memory) ~= nil and (os.clock() - foundAt) < READ_WAIT_S then
        if not waitLogged then waitLogged = true; log("farm: no mounds read yet, but this world has remembered mounds; still reading") end
        return
    end
    local dropped = 0
    for _, c in ipairs(list) do
        local m = memory[c.id]
        if m and m.x and (math.abs(m.x - c.x) > 2 or math.abs(m.y - c.y) > 2) then
            memory[c.id] = nil; m = nil; dropped = dropped + 1; memoryDirty = true
        end
        if c.plant and c.plant ~= "None" and c.plant ~= "" then
            if not m or m.plant ~= c.plant or m.stack ~= c.stack or not m.x then
                memory[c.id] = { plant = c.plant, stack = c.stack, x = c.x, y = c.y }; memoryDirty = true
            end
        end
    end
    if dropped > 0 then log("memory: dropped " .. dropped .. " entries whose mound moved (different save?)") end
    save_memory(false)
    pcall(read_growth)
    pcall(log_mutated, list)
    local ok, r = pcall(farm.analyse, list, memory)
    if not ok then log("analyse error: " .. tostring(r)); return end
    lastR = r
    if memoryWorld and farm.note_growing(lastGrown, r) then memoryDirty = true end
    draw_farm(r)
end

-- 0.11.7 (tester, 0.11.6 run: the Layout page lags 10-15 s - one slice pass of a 648-mound
-- farm is ~7 s and a change needs two passes that agree; "what about a refresh button for
-- on demand reload?"): read every mound in this one call and show it at once. One frame,
-- so no day-mix or loading check is needed. The time it took goes in the log (os.clock is
-- wall time on Windows) so a run can measure the lag the note warns about.
local function refresh_now()
    if not valid(cm) then log("refresh: farm not found"); return end
    local t0 = os.clock()
    local list, id = {}, 0
    local limit = math.max(maxFound + ID_MARGIN, SLICE)
    while id <= limit do
        local c = read_crop(cm, id)
        if c then
            list[#list + 1] = c
            if id > maxFound then maxFound = id; limit = math.max(maxFound + ID_MARGIN, SLICE) end
        end
        id = id + 1
    end
    local ms = (os.clock() - t0) * 1000
    pass, cursor, lastCount = {}, 0, #list
    accept_pass(list)
    log(string.format("refresh: %d mounds read at once in %.0f ms (%d ids)", #list, ms, id))
end

-- The game's own interaction-focus events on the crop manager (seen in the
-- 0.05 class metadata). Hooks only OBSERVE: they set a flag and return.
local CARD_TIMEOUT_S = 6
local CARD_REFRESH_S = 0.5       -- re-read the shown mound this often (0.6)
local cardKey, cardReadAt = nil, 0
local function card_key(c)
    return table.concat({ tostring(c.plant), tostring(c.water), tostring(c.tdw), tostring(c.cdd), tostring(c.soil) }, "|")
end
local function status_str(md)
    if not (md and md.harvest and md.water) then return "no status" end
    return "harvest '" .. md.harvest.text .. "', water '" .. md.water.text .. "'"
end
local hookMode, focused, lastFocusId, lastFocusAt = nil, false, nil, 0
local recvN, lostN, seenRecv, seenLost = 0, 0, 0, 0
local lostAt = -math.huge
local aimMode, aimT, aimOff, focusMsg = nil, nil, nil, nil
local function fmt(v) return v and string.format("%.0f", v) or "?" end

-- Camera aim (0.5.3). PlayerObjectFocus_CropId never resets, and the focus
-- events don't fire when just looking (0.5.1/0.5.2 runs), so "is the player
-- looking at the focused mound NOW" is geometry: the line from the camera along
-- its forward vector passes within AIM_RADIUS of the mound, no further than
-- AIM_REACH ahead. Read-only: camera-manager getters only, nothing written.
-- AIM_* are first guesses (TileSize 150); the log records measured values.
local AIM_RADIUS = 120      -- a 150 tile's half-diagonal is ~106
local AIM_REACH = 2500
local camMgr = nil
local function camera()
    if not valid(camMgr) then
        camMgr = nil
        local ok, pcs = pcall(function() return FindAllOf("PlayerController") end)
        if ok and pcs then
            for _, pc in ipairs(pcs) do
                local okP, p = pcall(function() return pc:GetFullName() end)
                if valid(pc) and okP and p and not p:find("Default__", 1, true) then
                    local okM, m = pcall(function() return pc.PlayerCameraManager end)
                    if okM and valid(m) then camMgr = m; break end
                end
            end
        end
    end
    if not camMgr then return nil end
    local ok, loc, rot = pcall(function()
        local l, r = camMgr:GetCameraLocation(), camMgr:GetCameraRotation()
        return { x = l.X, y = l.Y, z = l.Z }, { p = r.Pitch, y = r.Yaw }
    end)
    if not ok or not loc or not tonumber(loc.x) or not rot or not tonumber(rot.p) then return nil end
    local p, yw = math.rad(rot.p), math.rad(rot.y)
    return loc, { x = math.cos(p) * math.cos(yw), y = math.cos(p) * math.sin(yw), z = math.sin(p) }
end
-- Distance ahead (t) and off-line distance (off) of point c from the camera ray.
local function aim_at(c)
    local loc, fwd = camera()
    if not loc then return nil end
    local vx, vy, vz = c.x - loc.x, c.y - loc.y, c.z - loc.z
    local t = vx * fwd.x + vy * fwd.y + vz * fwd.z
    local px, py, pz = vx - t * fwd.x, vy - t * fwd.y, vz - t * fwd.z
    return t, math.sqrt(px * px + py * py + pz * pz)
end
local moundPos = {}         -- crop id -> {x, y, z}; mounds don't move
local function register_focus_hooks()
    if hookMode then return end
    local base = "/Game/Blueprints/Managers/BP_CropManager.BP_CropManager_C:"
    local ok1, e1 = pcall(function() RegisterHook(base .. "RecievedInteractionFocus", function() focused = true; recvN = recvN + 1 end) end)
    local ok2, e2 = pcall(function() RegisterHook(base .. "LostInteractionFocus", function() focused = false; lostN = lostN + 1; lostAt = os.clock() end) end)
    if ok1 and ok2 then
        hookMode = "events"
        log("mound card follows the game's focus events")
    else
        hookMode = "timeout"
        log("focus hooks unavailable (" .. tostring(e1 or e2) .. "); mound card hides after " .. CARD_TIMEOUT_S .. " s")
    end
end

-- Discovered items (the save's DiscoveredItems, read live). Where the running
-- game keeps it is UNMEASURED: try the likely owners and log what was found.
-- nil = not found -> the card lists every plantable crop, as before.
local DISCOVERED_EVERY_S = 30
local DISCOVERED_RETRY_S = 5   -- while not found yet (0.5.0: the first try ran before the game state had it)
local DISCOVERED_OWNERS = { "BP_FarMechGameState_C", "BP_FarMechPlayerState_C",
    "BP_FarMechPlayerController_C", "BP_FarMechGameInstance_C" }
local discovered, discoveredAt, discoveredFrom = nil, -math.huge, nil
-- 0.9.9: element -> name. DiscoveredItems holds FNames (ToString). The 0.9.8 run
-- read nothing from GameState.UnlockedMechModules (the exe puts the property on
-- the game state, next to UnlockedChips), so its elements are something else:
-- also try a struct's RowName / Name / EngineName and an object's FName.
local elemLogged = {}
local function elem_name(v, tag)
    if type(v) == "string" then return v end
    local tries = {
        function() return v:ToString() end,
        function() return v.RowName:ToString() end,
        function() return v.Name:ToString() end,
        function() return v.EngineName:ToString() end,
        function() return v:GetFName():ToString() end,
    }
    for i, f in ipairs(tries) do
        local ok, s = pcall(f)
        if ok and type(s) == "string" and s ~= "" and s ~= "None" then
            if tag and not elemLogged[tag] then elemLogged[tag] = true; log(tag .. ": element read by way " .. i .. " (" .. s .. ")") end
            return s
        end
    end
    if tag and not elemLogged[tag] then
        elemLogged[tag] = true
        local okT, t = pcall(function() return type(v) .. " " .. tostring(v) end)
        log(tag .. ": element NOT readable (" .. tostring(okT and t) .. ")")
    end
    return nil
end
local function read_names(arr, tag)
    local set, n = {}, 0
    local ok = pcall(function()
        arr:ForEach(function(_, elem)
            local okG, v = pcall(function() return elem:get() end)
            local s = okG and elem_name(v, tag) or nil
            if s then set[s] = true; n = n + 1 end
        end)
    end)
    return ok and set or nil, n
end
local function refresh_discovered()
    local every = discovered and DISCOVERED_EVERY_S or DISCOVERED_RETRY_S
    if os.clock() - discoveredAt < every then return end
    discoveredAt = os.clock()
    for _, cn in ipairs(DISCOVERED_OWNERS) do
        local okA, all = pcall(function() return FindAllOf(cn) end)
        if okA and all then
            for _, o in ipairs(all) do
                local okP, p = pcall(function() return o:GetFullName() end)
                if valid(o) and okP and p and not p:find("Default__", 1, true) then
                    local okR, arr = pcall(function() return o.DiscoveredItems end)
                    if okR and arr then
                        local set, n = read_names(arr)
                        if set and n > 0 then
                            local seeds = {}
                            for k in pairs(set) do if k:match("Seeds$") then seeds[#seeds + 1] = k end end
                            table.sort(seeds)
                            if discoveredFrom ~= cn or not discovered then
                                log("discovered items: " .. n .. " from " .. cn .. "; seeds: " .. table.concat(seeds, ", "))
                            end
                            discovered, discoveredFrom = set, cn
                            return
                        end
                    end
                end
            end
        end
    end
    if discoveredFrom ~= "none" then
        log("discovered items NOT FOUND on " .. table.concat(DISCOVERED_OWNERS, ", ") .. "; card lists every plantable crop")
        discoveredFrom = "none"
    end
end

-- 0.9.7: unlocked mech modules, for the Layout page's Seed Shooter tier. The save
-- calls them UnlockedModules; the game's property is UnlockedMechModules (the exe
-- has OnRep_UnlockedMechModules). Its owner is UNMEASURED: the same owners as
-- DiscoveredItems (found on BP_FarMechGameState_C) are tried, and the log says
-- which one answered. Returns a set of names, or nil + why.
local unlockedFrom = nil
local function read_unlocked_modules()
    for _, cn in ipairs(DISCOVERED_OWNERS) do
        local okA, all = pcall(function() return FindAllOf(cn) end)
        for _, o in ipairs((okA and all) or {}) do
            local okP, p = pcall(function() return o:GetFullName() end)
            if valid(o) and okP and p and not p:find("Default__", 1, true) then
                local okR, arr = pcall(function() return o.UnlockedMechModules end)
                -- 0.9.10: the 0.9.9 run read nothing and logged no element, so say
                -- what the property read returned (once per owner class).
                if not elemLogged["um:" .. cn] then
                    elemLogged["um:" .. cn] = true
                    local okN, cnt = pcall(function() return arr:GetArrayNum() end)
                    local okF, ferr = pcall(function() arr:ForEach(function() end) end)
                    log("UnlockedMechModules on " .. cn .. ": read " .. tostring(okR) .. ", " .. type(arr) .. " "
                        .. tostring(arr) .. "; GetArrayNum " .. tostring(okN) .. " " .. tostring(cnt)
                        .. "; ForEach " .. tostring(okF) .. (okF and "" or (" " .. tostring(ferr))))
                end
                -- 0.9.12 MEASURED (0.9.11 run): on BP_FarMechGameState_C the property is
                -- a STRUCT (UScriptStruct userdata), not an array. The exe has a field
                -- name "ModuleNames" (and GetModuleNames) near it, so the list is likely
                -- inside: try that and other common names, and log which one held it.
                if okR and arr and tostring(arr):find("UScriptStruct", 1, true) then
                    local inner = nil
                    for _, f in ipairs({ "ModuleNames", "Names", "Items", "Modules", "Array", "List", "Entries", "Values" }) do
                        local okF, v = pcall(function() return arr[f] end)
                        if okF and v ~= nil then
                            local okE, cntE = pcall(function() local k = 0; v:ForEach(function() k = k + 1 end); return k end)
                            if not elemLogged["umf:" .. f] then
                                elemLogged["umf:" .. f] = true
                                log("UnlockedMechModules." .. f .. ": " .. tostring(v) .. "; ForEach " .. tostring(okE) .. " " .. tostring(cntE))
                            end
                            if okE and cntE and cntE > 0 then inner = v; break end
                        end
                    end
                    arr = inner
                end
                if okR and arr then
                    local set, n = read_names(arr, "UnlockedMechModules")
                    if set and n > 0 then
                        if unlockedFrom ~= cn then
                            local names = {}
                            for k in pairs(set) do names[#names + 1] = k end
                            table.sort(names)
                            log("unlocked modules: " .. n .. " from " .. cn .. ": " .. table.concat(names, ", "))
                            unlockedFrom = cn
                        end
                        return set
                    end
                end
            end
        end
    end
    if unlockedFrom ~= "none" then
        log("unlocked modules NOT FOUND on " .. table.concat(DISCOVERED_OWNERS, ", "))
        unlockedFrom = "none"
    end
    return nil
end

-- 0.12.1 BUILT MODULES (tester, 0.12.0 run Q2: the Layout page said Seed Shooter Mk. 3 /
-- 50 mounds; his locks on 25, "I'm one upgrade behind"). The 0.12.1-0.12.5 guesses at an
-- owner property never answered live ("built modules NOT FOUND" every run).
-- 0.13.0 MEASURED OFFLINE (CXX header dump, build 26813491): every built module is a
-- MechModuleInstance object with Name (FName) and Chips (TArray of { ChipName FName,
-- bIsEnabled bool }); the save's MechModuleInstances list is the same records. Only those
-- named properties are read, on objects of that one class. Returns a set of module names
-- (nil = none read) and a list { { name, chips = { { name, on } } } } for farm.lockon.
local BUILT_EVERY_S = 10
local builtSet, builtMods, builtAt, builtFrom = nil, nil, -math.huge, nil
local function read_built_modules()
    if os.clock() - builtAt < BUILT_EVERY_S then return builtSet, builtMods end
    builtAt = os.clock()
    local set, mods, n = {}, {}, 0
    local okA, all = pcall(function() return FindAllOf("MechModuleInstance") end)
    for _, o in ipairs((okA and all) or {}) do
        local okP, p = pcall(function() return o:GetFullName() end)
        if valid(o) and okP and p and not p:find("Default__", 1, true) then
            local okN, nm = pcall(function() return str(o.Name) end)
            if okN and nm and nm ~= "None" and nm ~= "" then
                local m = { name = nm, chips = {} }
                pcall(function()
                    o.Chips:ForEach(function(_, elem)
                        local okG, c = pcall(function() return elem:get() end)
                        if okG and c then
                            local okC, cn = pcall(function() return str(c.ChipName) end)
                            local okE, on = pcall(function() return c.bIsEnabled end)
                            if okC and cn then m.chips[#m.chips + 1] = { name = cn, on = not (okE and on == false) } end
                        end
                    end)
                end)
                set[nm] = true; mods[#mods + 1] = m; n = n + 1
            end
        end
    end
    if n == 0 then
        if builtFrom ~= "none" then log("built modules NOT FOUND (MechModuleInstance); Layout uses the unlocked list"); builtFrom = "none" end
        builtSet, builtMods = nil, nil
        return nil, nil
    end
    local names = {}
    for _, m in ipairs(mods) do
        local cs = {}
        for _, c in ipairs(m.chips) do cs[#cs + 1] = c.name .. (c.on and "" or " (off)") end
        names[#names + 1] = m.name .. ((#cs > 0) and ("[" .. table.concat(cs, "+") .. "]") or "")
    end
    table.sort(names)
    local msg = n .. ": " .. table.concat(names, ", ") .. "; lock-on " .. tostring(farm.lockon(mods))
    if builtFrom ~= msg then log("built modules: " .. msg); builtFrom = msg end
    builtSet, builtMods = set, mods
    return set, mods
end

-- 0.12.2 had a LIVE LOCK-ON SCOUT here: it walked the mech's properties with ForEachProperty
-- and read each one. REMOVED in 0.12.3: it crashed the game at load (tester,
-- EXCEPTION_ACCESS_VIOLATION inside UE4SS's Lua calls, 3 s after "deliveries (probe)", the
-- step right before it; crash UE4CC-Windows-9383B759...). A native crash is not caught by
-- pcall. NEVER read properties by walking a class blind. Any future live read must name one
-- measured property, found offline first (save, dumps), and read only that.
-- 0.13.0: the lock-on now comes from read_built_modules above (named properties only).

-- 0.9.13: the game stage = the delivery milestones unlocked (tester: "base our
-- patch/plot recommendations on the milestone they're at in the game").
-- The save's DeliverySystem.UnlockedMilestones holds FNames ("Milestone1".."Milestone4"
-- in the tester's save, read). The live property on BP_DeliverySystem_C is
-- UNMEASURED (LYFProbe 0.14-0.16 were removed unrun): the log says what answered.
-- ONLY this list is read; delivery counts, tiers and research are the Delivery
-- Tracker's. Getters only. Returns a set of names, or nil.
local MILESTONE_OWNERS = { "BP_DeliverySystem_C", "DeliverySystem" }
local milestonesFrom, milestonesLast = nil, nil
local function read_milestones()
    local tried = {}
    for _, cn in ipairs(MILESTONE_OWNERS) do
        local okA, all = pcall(function() return FindAllOf(cn) end)
        local live = 0
        for _, o in ipairs((okA and all) or {}) do
            local okP, p = pcall(function() return o:GetFullName() end)
            if valid(o) and okP and p and not p:find("Default__", 1, true) then
                live = live + 1
                local okR, arr = pcall(function() return o.UnlockedMilestones end)
                if okR and arr then
                    local set, n = read_names(arr, "UnlockedMilestones")
                    -- An element that can't be named must not read as "no milestone".
                    local okC, total = pcall(function() local k = 0; arr:ForEach(function() k = k + 1 end); return k end)
                    if set and okC and total == n then
                        local names = {}
                        for k in pairs(set) do names[#names + 1] = k end
                        table.sort(names)
                        local s = table.concat(names, ", ")
                        if milestonesFrom ~= cn or milestonesLast ~= s then
                            log("milestones: " .. n .. " from " .. cn .. ": " .. s)
                            milestonesFrom, milestonesLast = cn, s
                        end
                        return set
                    end
                end
                tried[#tried + 1] = cn .. " UnlockedMilestones " .. tostring(okR) .. " " .. tostring(arr)
            end
        end
        if live == 0 then tried[#tried + 1] = cn .. " not found" end
    end
    if milestonesFrom ~= "none" then
        log("milestones NOT READ: " .. table.concat(tried, "; "))
        milestonesFrom, milestonesLast = "none", nil
    end
    return nil
end

-- CONTROL PANEL (0.7). The key callback only sets a flag; the game-thread tick
-- does the work. Carried seeds: Pawn.Inventory.RepItemStacks (MEASURED, LYFProbe
-- 0.09: ItemStack{Name="<Crop>Seeds", Size=count}, 9 of 9 matched the tester's screen).
-- 0.9.9 (tester, after the 0.9.8 run: "F6 feels awkward ... most of the moves
-- are done with the left hand"; offered F1-F5, ` or a free letter; answered "F2").
-- F2 is unbound in the game (UINavInput.ini, measured and).
local CONTROL_KEY, CONTROL_KEY_NAME = "F2", "F2"
-- 0.9.12 (tester, 0.9.11 run: "a hotkey to hide the panel for when the user is out
-- exploring etc. F3 maybe?"; then "Yes"): F3 switches the side panel setting.
-- F3 is bound in none of the game's Saved\Config ini files (measured).
local HIDE_KEY = HIDE_KEY_LABEL
local hideReq = false
local CONTROL_REFRESH_S = 1
local controlWanted, toggleReq, controlAt, controlSig = false, false, 0, nil
local rescue = function() end   -- 0.13.1: set with the loop, below
local escReq = false   -- 0.8.1: Esc closes the panel (key bind below)
-- 0.7.0 run: the first open read nothing for 38 s, then a later open worked; the
-- log could not say why. 0.7.1 tries two routes and returns the failure reasons.
local function stacks_from(inv)
    local okA, arr = pcall(function() return inv.RepItemStacks end)
    if not okA or not arr then return nil, "RepItemStacks: " .. tostring(arr) end
    local stacks, n = {}, 0
    local okF, e = pcall(function()
        arr:ForEach(function(_, elem)
            local s = elem:get()
            local name, size = str(s.Name), num(s.Size)
            stacks[name] = (stacks[name] or 0) + size; n = n + 1
        end)
    end)
    if not okF then return nil, "ForEach: " .. tostring(e) end
    -- 0.7.3 run: right after a reload one read gave 0 stacks, and every crop
    -- showed 0 carried; 3 s later it read 18. 0 stacks = not ready yet.
    if n == 0 then return nil, "0 stacks (not ready yet)" end
    return stacks, n
end
local function read_stacks()
    local why = {}
    -- Route 1 (measured in LYFProbe 0.09): PlayerController.Pawn.Inventory.
    local ok, pcs = pcall(function() return FindAllOf("PlayerController") end)
    for _, pc in ipairs((ok and pcs) or {}) do
        local okP, p = pcall(function() return pc:GetFullName() end)
        if valid(pc) and okP and p and not p:find("Default__", 1, true) then
            local okI, inv = pcall(function() return pc.Pawn.Inventory end)
            if okI and valid(inv) then
                local s, n = stacks_from(inv)
                if s then return s, n, "pawn" end
                why[#why + 1] = "pawn: " .. tostring(n)
            else why[#why + 1] = "pawn: no Pawn.Inventory (" .. tostring(inv) .. ")" end
        end
    end
    -- Route 2: the mech actor's own Inventory.
    local okM, mechs = pcall(function() return FindAllOf("BP_TractorMechCharacter_C") end)
    for _, m in ipairs((okM and mechs) or {}) do
        local okP, p = pcall(function() return m:GetFullName() end)
        if valid(m) and okP and p and not p:find("Default__", 1, true) then
            local okI, inv = pcall(function() return m.Inventory end)
            if okI and valid(inv) then
                local s, n = stacks_from(inv)
                if s then return s, n, "mech" end
                why[#why + 1] = "mech: " .. tostring(n)
            else why[#why + 1] = "mech: no Inventory" end
        end
    end
    if #why == 0 then why[1] = "no PlayerController or mech found" end
    return nil, table.concat(why, "; ")
end
-- 0.9.0 (tester: "Chest seeds"). MEASURED in LYFProbe 0.12: a storage
-- building's contents are an InventoryComponent it owns (Storage Box II: "Input",
-- with an always-empty "Output"; the mini trailer: "Inventory"). RepItemStacks
-- reads like the player's. All 6 of the tester's boxes stayed loaded up to 818 m away.
-- Owners are matched by class name; the ship and machines (seed makers, furnace)
-- also own inventories and are NOT storage.
local STORAGE_OWNERS = { "StorageBox", "StorageShed", "StorageTrailer", "WoodenCrate",
    "Barrel", "BurlapSacks", "Silo" }
local function is_storage(cls)
    for _, k in ipairs(STORAGE_OWNERS) do if cls:find(k, 1, true) then return true end end
    return false
end
-- 0.9.9 (tester, 0.9.8 run: "Inventory isn't updating from chests I had enough
-- seeds in the chest to clear the To Fill board but it wasn't reading them"): the
-- 0.9.8 log showed the same two storage counts all session. Owners that hold seeds
-- but aren't on the storage list are logged once per class, to find missed chests.
local skippedLogged = {}
local function read_storage()
    local ok, comps = pcall(function() return FindAllOf("InventoryComponent") end)
    if not ok then return nil, "FindAllOf: " .. tostring(comps) end
    local total, boxes, seen = {}, 0, {}
    for _, c in ipairs(comps or {}) do
        if valid(c) then
            local okO, owner = pcall(function() return c:GetOwner() end)
            local okC, cls = false, nil
            if okO and valid(owner) then
                okC, cls = pcall(function() return owner:GetClass():GetFName():ToString() end)
            end
            if okC and type(cls) == "string" and is_storage(cls) then
                local okN, on = pcall(function() return owner:GetFullName() end)
                if okN and on and not on:find("Default__", 1, true) then
                    if not seen[on] then seen[on] = true; boxes = boxes + 1 end
                    local s = stacks_from(c)      -- nil for an empty box: fine
                    for k, v in pairs(s or {}) do total[k] = (total[k] or 0) + v end
                end
            elseif okC and type(cls) == "string" and not skippedLogged[cls] then
                local s = stacks_from(c)
                local seeds = {}
                for k, v in pairs(s or {}) do if k:match("Seeds$") then seeds[#seeds + 1] = k .. "=" .. v end end
                if #seeds > 0 then
                    skippedLogged[cls] = true
                    table.sort(seeds)
                    log("storage: NOT counted, " .. cls .. " holds " .. table.concat(seeds, ", "))
                end
            end
        end
    end
    return total, boxes
end
-- 0.13.0 SEEDS ON THE GROUND (tester: count dropped seeds). MEASURED OFFLINE (CXX
-- header dump, build 26813491): a dropped item is a Pickup actor (class APickup and its
-- BP_ children) holding ItemStacks, the same { Name, Size } stacks as the inventory; the
-- save's Pickups list matches. Only crop seeds count ("<Crop>Seeds", "<Crop>Seeds_Refined").
-- Read every GROUND_EVERY_S. Returns { [item] = n } or nil when nothing could be read.
local GROUND_EVERY_S = 15
local groundSet, groundAt, groundMsg = nil, -math.huge, nil
local function read_ground()
    if os.clock() - groundAt < GROUND_EVERY_S then return groundSet end
    groundAt = os.clock()
    local okA, all = pcall(function() return FindAllOf("Pickup") end)
    if not okA then groundSet = nil; return nil end
    local out, n, parts = {}, 0, {}
    for _, o in ipairs(all or {}) do
        if valid(o) then
            local okP, p = pcall(function() return o:GetFullName() end)
            if okP and p and not p:find("Default__", 1, true) then
                n = n + 1
                local okS, arr = pcall(function() return o.ItemStacks end)
                if okS and arr then
                    pcall(function()
                        arr:ForEach(function(_, elem)
                            local okG, st = pcall(function() return elem:get() end)
                            if okG and st then
                                local name, size = str(st.Name), num(st.Size)
                                local base = name:match("^(.-)Seeds$") or name:match("^(.-)Seeds_Refined$")
                                if base and crops.CROPS[base] and size > 0 then out[name] = (out[name] or 0) + size end
                            end
                        end)
                    end)
                end
            end
        end
    end
    for k, v in pairs(out) do parts[#parts + 1] = k .. " " .. v end
    table.sort(parts)
    local msg = "seeds on the ground: " .. ((#parts > 0) and table.concat(parts, ", ") or "no crop seeds")
    if msg ~= groundMsg then groundMsg = msg; log(msg) end
    groundSet = out
    return out
end

-- 0.12.0 SEEDS IN THE SEED EXTRACTOR (tester: "have the seeds to replant deduct
-- once they're in the machine, and then if they get canceled go back up"). Read only.
-- Two parts:
--   - finished seeds waiting in a seed maker's own inventory (the "Seeds" stacks).
--     NOT YET MEASURED on its own (the log adds it to the queue); run 5 tests it (tester 12-22).
--   - queued recipes' outputs: RecipeList on BP_SeedMaker*Construct. MEASURED 0.12.0 run
--     (BP_Seedmaker2Construct_C.RecipeList[].Output_34_...; 0 -> 20 as queued, down on a cancel).
-- Returns { ["<Crop>Seeds"] = n } (nil if nothing could be read) and a short "how".
local SEEDMAKER_CLASSES = { "BP_SeedMakerConstruct_C", "BP_Seedmaker2Construct_C", "BP_SeedMaker3Construct_C",
    "BP_SeedMaker4Construct_C" }
-- 0.12.1 (tester, 0.12.0 run Q4: "add a column for Being Spliced too"): the Seed Splicers
-- too. DT_Constructs names them UlfResearchStation / 2 / 3 and UlfsPersonalResearchStation
-- ("Seed Splicer", "II", "III"); their recipes (DT_SeedRefinement*Recipes) output
-- <Crop>Seeds_Refined, in the same Output_34_... field. MEASURED live: the queue on
-- BP_UlfsPersonalResearchStationConstruct_C (0.12.1) and BP_UlfResearchStationConstruct_C
-- (0.12.5), and on screen (0.13.1 Q4); BP_UlfResearchStation2Construct_C found (0.13.5 run).
-- Never seen live: ResearchStation3 and SeedMaker 1/3/4 - also caught by the class-name match.
local SPLICER_CLASSES = { "BP_UlfResearchStationConstruct_C", "BP_UlfResearchStation2Construct_C",
    "BP_UlfResearchStation3Construct_C", "BP_UlfsPersonalResearchStationConstruct_C" }
local function machine_kind(cls)
    cls = tostring(cls or ""):lower()
    if cls:find("seedmaker", 1, true) then return "extractor" end
    if cls:find("researchstation", 1, true) or cls:find("splic", 1, true) then return "splicer" end
    return nil
end
local RECIPE_LISTS = { "RecipeList", "ReplicatedRecipeList" }
local RECIPE_OUT = { "Output", "Output_34_3F5769824A4725C0023C9FB6744F612D" }
local extractLogged = nil
local function recipe_output(rec)
    for _, k in ipairs(RECIPE_OUT) do
        local ok, o = pcall(function() return rec[k] end)
        if ok and o then
            local okN, name = pcall(function() return str(o.Name) end)
            local okA, amt = pcall(function() return num(o.Amount) end)
            if okN and okA and type(name) == "string" and name ~= "" and name ~= "None" then return name, amt, k end
        end
    end
    return nil
end
local splicerLogged = nil
local function read_extractors()
    local out, how, any = {}, {}, false
    local sp = { waiting = false, queued = 0, way = nil, classes = {} }
    local waitN = {}   -- 0.13.6: finished seeds per kind, logged apart from the queue (run 5)
    -- Finished seeds waiting in the machines. A splicer's own inventory may also hold the
    -- normal seeds put in, so only its spliced seeds count.
    local owners, seenOwner = {}, {}
    local ok, comps = pcall(function() return FindAllOf("InventoryComponent") end)
    for _, c in ipairs((ok and comps) or {}) do
        if valid(c) then
            local okO, owner = pcall(function() return c:GetOwner() end)
            local okC, cls = false, nil
            if okO and valid(owner) then okC, cls = pcall(function() return owner:GetClass():GetFName():ToString() end) end
            local kind = okC and type(cls) == "string" and machine_kind(cls) or nil
            if kind == "extractor" then
                any = true
                for k, v in pairs(stacks_from(c) or {}) do
                    if k:match("Seeds$") then out[k] = (out[k] or 0) + v; waitN[k] = (waitN[k] or 0) + v end
                end
            elseif kind == "splicer" then
                any, sp.waiting = true, true
                sp.classes[cls] = true
                for k, v in pairs(stacks_from(c) or {}) do
                    if k:match("Seeds_Refined$") then out[k] = (out[k] or 0) + v; waitN[k] = (waitN[k] or 0) + v end
                end
            end
            if kind then
                local okP, p = pcall(function() return owner:GetFullName() end)
                if okP and p and not seenOwner[p] then seenOwner[p] = true; owners[#owners + 1] = { o = owner, cn = cls, kind = kind } end
            end
        end
    end
    local wparts = {}
    for k, v in pairs(waitN) do if v > 0 then wparts[#wparts + 1] = k .. "=" .. v end end
    table.sort(wparts)
    how[#how + 1] = "waiting " .. (any and ("read" .. ((#wparts > 0) and (" (" .. table.concat(wparts, ", ") .. ")") or " (none)")) or "none found")
    -- Queued recipes: the known classes, then any machine found above that isn't one.
    local queued, way = 0, nil
    local targets, seenT = {}, {}
    local function add_target(o, cn, kind)
        local okP, p = pcall(function() return o:GetFullName() end)
        if valid(o) and okP and p and not p:find("Default__", 1, true) and not seenT[p] then
            seenT[p] = true; targets[#targets + 1] = { o = o, cn = cn, kind = kind }
        end
    end
    for _, cn in ipairs(SEEDMAKER_CLASSES) do
        local okA, all = pcall(function() return FindAllOf(cn) end)
        for _, o in ipairs((okA and all) or {}) do add_target(o, cn, "extractor") end
    end
    for _, cn in ipairs(SPLICER_CLASSES) do
        local okA, all = pcall(function() return FindAllOf(cn) end)
        for _, o in ipairs((okA and all) or {}) do add_target(o, cn, "splicer"); sp.classes[cn] = true end
    end
    for _, x in ipairs(owners) do add_target(x.o, x.cn, x.kind) end
    for _, t in ipairs(targets) do
        local o, cn, kind = t.o, t.cn, t.kind
        do
            for _, ln in ipairs(RECIPE_LISTS) do
                local okL, arr = pcall(function() return o[ln] end)
                if okL and arr then
                    local got = false
                    pcall(function()
                        arr:ForEach(function(_, elem)
                            local okG, rec = pcall(function() return elem:get() end)
                            local name, amt, k = nil, 0, nil
                            if okG then name, amt, k = recipe_output(rec) end
                            if kind == "extractor" and name and name:match("Seeds$") then
                                out[name] = (out[name] or 0) + amt; queued = queued + 1; got = true
                                way = way or (cn .. "." .. ln .. "[]." .. k)
                            elseif kind == "splicer" and name and name:match("Seeds_Refined$") then
                                out[name] = (out[name] or 0) + amt; sp.queued = sp.queued + 1; got = true
                                sp.way = sp.way or (cn .. "." .. ln .. "[]." .. k)
                            end
                        end)
                    end)
                    if got then any = true; break end
                end
            end
        end
    end
    how[#how + 1] = "queued " .. queued .. (way and (" via " .. way) or "")
    local msg = table.concat(how, "; ")
    local parts, sparts = {}, {}
    for k, v in pairs(out) do
        if k:match("_Refined$") then sparts[#sparts + 1] = k .. "=" .. v else parts[#parts + 1] = k .. "=" .. v end
    end
    table.sort(parts); table.sort(sparts)
    msg = msg .. "; " .. ((#parts > 0) and table.concat(parts, ", ") or "no seeds")
    if msg ~= extractLogged then extractLogged = msg; log("seed extractors: " .. msg) end
    local cls = {}
    for k in pairs(sp.classes) do cls[#cls + 1] = k end
    table.sort(cls)
    local smsg = "waiting " .. (sp.waiting and "read" or "none found") .. "; queued " .. sp.queued
        .. (sp.way and (" via " .. sp.way) or "") .. "; classes " .. ((#cls > 0) and table.concat(cls, ", ") or "none found")
        .. "; " .. ((#sparts > 0) and table.concat(sparts, ", ") or "no spliced seeds")
    if smsg ~= splicerLogged then splicerLogged = smsg; log("seed splicers: " .. smsg) end
    return any and out or nil, msg
end

-- 0.12.0 DELIVERY PROBE, log only (tester: the Almanac reads the Delivery
-- Cannon's PLANT needs only; the rest is the Delivery Tracker's). The save's
-- DeliverySystem.ResourceStates holds { GroupKey, Tier, Contributed } per crop; whether
-- Tier is the delivery waiting now or the last one done is not yet measured, so nothing
-- uses it yet. Logged once per change.
local deliveryLogged = nil
local function probe_deliveries()
    local parts, how, states = {}, "not found", {}
    for _, cn in ipairs(MILESTONE_OWNERS) do
        local okA, all = pcall(function() return FindAllOf(cn) end)
        for _, o in ipairs((okA and all) or {}) do
            local okP, p = pcall(function() return o:GetFullName() end)
            if valid(o) and okP and p and not p:find("Default__", 1, true) then
                local okR, arr = pcall(function() return o.ResourceStates end)
                how = cn .. " ResourceStates " .. tostring(okR and arr ~= nil)
                if okR and arr then
                    pcall(function()
                        arr:ForEach(function(_, elem)
                            local okG, st = pcall(function() return elem:get() end)
                            if okG then
                                local okK, key = pcall(function() return str(st.GroupKey) end)
                                local okT, tier = pcall(function() return num(st.Tier) end)
                                -- 0.13.0: Contributed { Resource FName, Amount int32 } (CXX header dump).
                                local put, pl = {}, {}
                                local okC = pcall(function()
                                    st.Contributed:ForEach(function(_, ce)
                                        local okE, cv = pcall(function() return ce:get() end)
                                        if okE and cv then
                                            local okR2, rn = pcall(function() return str(cv.Resource) end)
                                            local okM, am = pcall(function() return num(cv.Amount) end)
                                            if okR2 and rn and okM then
                                                put[rn] = (put[rn] or 0) + am; pl[#pl + 1] = rn .. " " .. am
                                            end
                                        end
                                    end)
                                end)
                                if okK and okT and key then states[#states + 1] = { key = key, tier = tier, contributed = put } end
                                parts[#parts + 1] = tostring(okK and key) .. " tier " .. tostring(okT and tier)
                                    .. ((okC and #pl > 0) and (" (put in: " .. table.concat(pl, ", ") .. ")") or "")
                            end
                        end)
                    end)
                    if #parts > 0 then break end
                end
            end
        end
        if #parts > 0 then break end
    end
    local msg = how .. ": " .. ((#parts > 0) and table.concat(parts, ", ") or "nothing read")
    if msg ~= deliveryLogged then deliveryLogged = msg; log("deliveries (probe): " .. msg) end
    return (#states > 0) and states or nil
end

-- 0.12.0: the one way every page builds the Layout (planting options need the crop
-- history and today's game day).
-- 0.12.2: the Delivery Cannon's open crop needs (goal Deliveries) and the live lock-on.
local dlv = { states = nil, have = nil, msg = nil }
local function layout_now(tier, have, ms)
    local needs, needList = nil, nil
    if layGoal == "deliver" then
        needs, needList = farm.delivery_needs(dlv.states, have or dlv.have)
        local parts = {}
        for _, nd in ipairs(needList or {}) do parts[#parts + 1] = nd.plant .. "#" .. nd.n .. " " .. nd.normal .. "+" .. nd.mutated .. "R" end
        local msg = "delivery needs: " .. (needs and ((#parts > 0) and table.concat(parts, ", ") or "none") or "not read")
        if msg ~= dlv.msg then dlv.msg = msg; log(msg) end
    end
    local bset, bmods = read_built_modules()
    return farm.layout(lastR, tier, discovered, layoutMode, have, ms,
        { goal = layGoal, last = lastGrown, today = lastR and lastR.day or nil,
          tools = farm.built_tools(bset), lockon = farm.lockon(bmods),
          needs = needs, needList = needList })
end

-- The side panel (0.8: moved out of finish_pass so Settings can redraw it).
draw_farm = function(r, force)
    if not r then return end
    local d = farm.panel_data(r)
    local sig = signature(r) .. "|" .. settings_str()
    if sig == lastSig and not force then return end
    lastSig = sig
    local onScreen = false
    if settings.panel or away.peek then
        local okU, res = pcall(ui.show_farm, d, crops.icon_path, crops.WATER_ICON)
        onScreen = okU and res == true
    else
        pcall(ui.hide_farm)
    end
    -- Full text report in the log: always when there is no screen, otherwise
    -- only the first one and once per new day (keeps the log readable).
    if not onScreen or not reported or r.day ~= lastDay then
        log((reported and "--- farm changed ---" or "=== farm report ===") .. " (" .. os.date("%H:%M:%S") .. ")")
        for _, l in ipairs(farm.report(r)) do log(l) end
    end
    reported, lastDay = true, r.day
end

-- 0.11.0 SEEDS TO REPLANT, under the side panel (tester). Each patch
-- asks for its next crop (the Layout tab's pick, with the goal chosen there) times
-- the seeds its real mounds took (farm.seeds_needed). Inventory and storage are
-- read every SEEDS_REFRESH_S while the side panel is up; the Seed Shooter and the
-- milestone change rarely, so they are read once a minute.
local SEEDS_REFRESH_S, SLOW_REFRESH_S = 5, 60
local splicedSig = nil
local lastPicks = {}   -- 0.12.0: mound id -> its patch's pick (farm.picks_by_mound), for the card
local seedsAt, seedsSig, slowAt, slowTier, slowMs = -math.huge, nil, -math.huge, nil, nil
local function held_seeds()
    local stacks = read_stacks()
    local stored = read_storage()
    return stacks, stored
end
local function seeds_tick()
    if not ((settings.panel or away.peek) and lastR) or ui.covered() or ui.available == false then return end
    if os.clock() - seedsAt < SEEDS_REFRESH_S then return end
    seedsAt = os.clock()
    if os.clock() - slowAt >= SLOW_REFRESH_S then
        slowAt = os.clock()
        local unlocked = read_unlocked_modules()
        slowTier = nil
        if unlocked then slowTier = farm.shooter_tier(unlocked) or false end
        slowMs = farm.milestone_num(read_milestones())
    end
    local stacks, why = read_stacks()
    if not stacks then
        -- Never draw "0 carried" from an inventory that isn't there yet (0.7.4: the
        -- first read after a load gives 0 stacks). Try again in a second.
        seedsAt = os.clock() - SEEDS_REFRESH_S + 1
        if seedsSig ~= "notread" then seedsSig = "notread"; diag("seeds list: inventory NOT READ (" .. tostring(why) .. "); Inventory not read yet.") end
        return
    end
    local stored = read_storage()
    -- 0.11.8: spliced seeds (<Crop>Seeds_Refined), log-only, once per change.
    local sp = {}
    for k, v in pairs(stacks or {}) do if k:match("Seeds_Refined$") then sp[#sp + 1] = k .. " carried " .. v end end
    for k, v in pairs(stored or {}) do if k:match("Seeds_Refined$") then sp[#sp + 1] = k .. " stored " .. v end end
    table.sort(sp)
    local spMsg = "spliced seeds: " .. ((#sp > 0) and table.concat(sp, ", ") or "none")
    if spMsg ~= splicedSig then splicedSig = spMsg; log(spMsg) end
    local have = {}
    for k, v in pairs(stacks or {}) do have[k] = (have[k] or 0) + v end
    for k, v in pairs(stored or {}) do have[k] = (have[k] or 0) + v end
    dlv.have = have
    local okD, st = pcall(probe_deliveries)
    if okD and st then dlv.states = st end
    local d = layout_now(slowTier, have, slowMs)
    lastPicks = farm.picks_by_mound(lastR, d)
    local coming = read_extractors()
    local sn = farm.seeds_needed(lastR, d, stacks, stored, coming, read_ground())
    local parts = {}
    -- 0.11.10 (0.11.9 run Q1: new spliced Polyberry didn't show): the spliced counts are
    -- part of the redraw check too.
    local rows = farm.still_needed(sn)
    for _, x in ipairs(rows) do parts[#parts + 1] = x.plant .. "=" .. x.carried .. "+" .. x.stored .. "+" .. x.coming .. "+" .. x.ground .. "/" .. x.need .. ">" .. x.extract
        .. "~" .. x.spliced .. "/" .. x.splicedNeed .. ">" .. x.splice end
    local note
    if #sn.rows == 0 then note = (#lastR.patches == 0) and "No patches yet." or "Nothing to replant yet."
    elseif #rows == 0 then note = "You have all the seeds you need." end
    if sn.unpicked > 0 then
        note = ((note and (note .. " ")) or "") .. sn.unpicked .. (sn.unpicked == 1 and " patch has" or " patches have")
            .. " no suggestion yet: " .. (sn.unpicked == 1 and "its" or "their") .. " soil can't be read (see Layout, "
            .. CONTROL_KEY_NAME .. "). Not counted."   -- 0.12.0 copy review
    end
    if not stored then note = ((note and (note .. " ")) or "") .. "Storage couldn't be read." end
    local sig = table.concat(parts, ",") .. "|" .. tostring(note)
    if sig == seedsSig then return end
    local okU, res = pcall(ui.show_seeds, { rows = rows, note = note }, crops.icon_path)
    -- Remembered only once it is on screen: a draw before the panels exist retries.
    if okU and res == true then seedsSig = sig end
    diag("seeds list: " .. sig .. " -> " .. tostring(okU) .. " " .. tostring(res))
end

-- 0.11.0 REPORT A BUG / REQUEST A FEATURE (tester: "it needs to do like
-- all our other mods so we have all the info we need to try and re-create bugs").
-- The CDS mods' way (Car Dealer Simulator/InstalledMods): the mod never posts
-- anything; it opens the public repo's issue form, pre-filled with the mod's name
-- and version, through the engine's own LaunchURL (no command), after writing a
-- report file into this mod's own folder and showing it in Explorer.
-- THE RULE: no absolute path leaves the mod - not the report, not a URL, not a log
-- line, not the note on screen. scrub() is the backstop for the Windows user name.
local ISSUES = { url = "https://github.com/lukas-mods/Lukas-Mods/issues/new", name = "LYF - Frontier Almanac" }
local function url_encode(v)
    return (tostring(v):gsub("[^%w%-%._~]", function(ch) return string.format("%%%02X", ch:byte()) end))
end
local function issue_url(template)
    return ISSUES.url .. "?" .. table.concat({ "template=" .. url_encode(template),
        "title=" .. url_encode("[" .. ISSUES.name .. "] "),
        "mod=" .. url_encode(ISSUES.name), "version=" .. url_encode(VERSION) }, "&")
end
local function scrub(v)
    v = tostring(v or "")
    local user = os.getenv("USERNAME")
    if type(user) ~= "string" or #user < 2 then return v end
    local pat = user:gsub("%a", function(ch) return "[" .. ch:lower() .. ch:upper() .. "]" end)
    pat = pat:gsub("[%^%$%(%)%%%.%*%+%-%?]", "%%%0")
    return (v:gsub(pat, "<user>"))
end
local function launch(target)
    local ok, err = pcall(function()
        StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):LaunchURL(target)
    end)
    if not ok then log("could not open the GitHub form: " .. scrub(err)) end
    return ok
end
local function write_bug_report()
    local file = MOD .. "-bug-" .. os.date("%Y%m%d-%H%M%S") .. ".txt"
    local path = MOD_DIR .. "/" .. file
    local out = {}
    local function add(v) out[#out + 1] = scrub(v) end
    add(string.format("%s v%s bug report -- %s", MOD, VERSION, os.date("%Y-%m-%d %H:%M:%S")))
    -- A promise the code keeps: if a path, an error text or a log excerpt is ever
    -- written into the report, change this line in the same commit.
    add("Drag this file into the GitHub issue. It holds what the Almanac sees of your farm and its own settings, and no file paths, so your Windows user name isn't in it.")
    add("")
    add("== Settings ==")
    add(settings_str() .. "; layout " .. layoutMode .. "; goal " .. layGoal)
    add("screen: " .. ((ui.available == true) and "panels built" or ("panels not built (" .. tostring(ui.reason) .. ")")))
    add("")
    add("== Farm ==")
    if lastR then for _, l in ipairs(farm.report(lastR)) do add(l) end else add("(the farm hasn't been read yet)") end
    add("")
    add("== Seeds held (inventory + storage) ==")
    local stacks, stored = held_seeds()
    local keys, seen = {}, {}
    for k in pairs(stacks or {}) do if k:match("Seeds?$") and not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    for k in pairs(stored or {}) do if k:match("Seeds?$") and not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    table.sort(keys)
    for _, k in ipairs(keys) do add(k .. ": " .. tostring((stacks or {})[k] or 0) .. " + " .. tostring((stored or {})[k] or 0)) end
    if not stacks then add("(inventory not read)") end
    if not stored then add("(storage not read)") end
    local f = io.open(path, "wb")
    if not f then return nil end
    f:write(table.concat(out, "\r\n"))
    f:close()
    return path, file
end
local function report_bug()
    local path, file = write_bug_report()
    log("report: " .. tostring(file))
    if not path then return "Couldn't save the bug report file." end
    launch(issue_url("bug_report.yml"))
    -- Explorer opens the folder with the file selected (as the CDS mods do). It is
    -- started through cmd, which expands %, so a path with % or " is not passed.
    local win = path:gsub("/", "\\")
    if not win:find('[%%"]') then
        pcall(function() os.execute('start "" explorer.exe /select,"' .. win .. '"') end)
    end
    return "Bug report saved to ue4ss\\Mods\\" .. MOD .. "\\" .. file
        .. ". GitHub is opening in your browser: alt-tab to it, drag the report file into the issue and press Submit."
end
local function request_feature()
    launch(issue_url("feature_request.yml"))
    return "GitHub's feature request form is opening in your browser: alt-tab to it."
end

-- Control panel pages (0.8): Seeds, Settings; 0.9.7 adds Layout. Opening takes the mouse; closing
-- (F6 or the Close button) gives it back.
local controlPage = "Seeds"
local menuNote = nil   -- 0.11.0: the line under the menu header after Report a Bug / Request a Feature
local function control_close(why)
    controlWanted, menuNote = false, nil
    local okU, res = pcall(ui.show_control, nil)
    local okM, m = pcall(ui.set_mouse, false)
    diag("control: close (" .. why .. ") -> " .. tostring(okU) .. " " .. tostring(res) .. "; mouse back " .. tostring(okM) .. " " .. tostring(m))
end
local function on_click(id)
    diag("control: click " .. id)
    if id == "close" then control_close("button")
    elseif id == "bug" then menuNote = report_bug()
    elseif id == "feature" then menuNote = request_feature()
    elseif id:sub(1, 5) == "page:" then controlPage = id:sub(6)
    elseif id == "layout:refresh" then refresh_now()
    elseif id == "layout:auto" or id == "layout:field" or id == "layout:patches" then
        local want = id:sub(8)
        if layoutMode ~= want then layoutMode = want; save_settings() end
    elseif id == "flip:x" or id == "flip:y" then
        if id == "flip:x" then flipX = not flipX else flipY = not flipY end
        log("layout: flip " .. (flipX and "left-right " or "") .. (flipY and "top-bottom" or "") .. ((flipX or flipY) and "" or "none"))
        save_settings()
    elseif id == "goal:yield" or id == "goal:mutate" or id == "goal:deliver" then
        local want = id:sub(6)
        if layGoal ~= want then layGoal = want; log("layout: goal " .. layGoal); save_settings() end
    elseif id:sub(1, 4) == "set:" then
        local x = SETTINGS[tonumber(id:sub(5))]
        if x then
            settings[x.key] = not settings[x.key]
            save_settings()
            if lastR then draw_farm(lastR, true) end
            if x.key == "card" and not settings.card then pcall(ui.show_mound, nil); lastFocus = nil end
        end
    elseif id:sub(1, 5) == "show:" then
        local x = SHOW[tonumber(id:sub(6))]
        if x then
            settings[x.key] = not settings[x.key]
            save_settings()
            push_show()
            log("settings: " .. show_str())
        end
    end
    controlAt, controlSig = -math.huge, nil
end
local function control_tick()
    if hideReq then
        hideReq = false
        if away.was and not controlWanted then
            -- 0.13.5: away from the farm F3 shows the panel for a while; the setting stays.
            away.peek = (not away.peek) and (os.clock() + away.PEEK_S) or nil
            seedsAt, seedsSig = -math.huge, nil
            log("side panel " .. (away.peek and ("shown for " .. away.PEEK_S .. " s") or "hidden") .. " (" .. HIDE_KEY .. ", away from the farm)")
        else
            settings.panel = not settings.panel
            log("side panel " .. (settings.panel and "shown" or "hidden") .. " (" .. HIDE_KEY .. ")")
            save_settings()
        end
        if lastR then draw_farm(lastR, true) elseif not (settings.panel or away.peek) then pcall(ui.hide_farm); lastSig = nil end
        controlSig = nil
    end
    if escReq then
        escReq = false
        if controlWanted then control_close("Esc") end
    end
    if toggleReq then
        toggleReq = false
        if controlWanted then control_close("key")
        else
            -- 0.8.2 (tester, 0.8.1 run): "every time the panel is open it should show
            -- the seeds panel or whatever other panel we come up with not the
            -- settings panel even if you close the panel on the settings panel."
            controlWanted, controlPage = true, "Seeds"
        end
        controlAt, controlSig = -math.huge, nil
    end
    if not controlWanted or os.clock() - controlAt < CONTROL_REFRESH_S then return end
    controlAt = os.clock()
    if controlPage == "Help" then
        -- 0.11.7: the Help tab; the words are in help.lua.
        if controlSig == "help" then return end
        controlSig = "help"
        local d = { keyName = CONTROL_KEY_NAME, page = "Help", version = VERSION, status = menuNote,
            help = help.build({ menu = CONTROL_KEY_NAME, panel = HIDE_KEY }) }
        local okU, res = pcall(ui.show_control, d, crops.icon_path, farm.rows_text)
        diag("control: help (" .. #d.help .. " sections) -> " .. tostring(okU) .. " " .. tostring(res))
        if okU and res == true and not ui.mouse_taken() then
            local okM, m = pcall(ui.set_mouse, true)
            diag("control: mouse to panel -> " .. tostring(okM) .. " " .. tostring(m))
        end
        return
    end
    if controlPage == "Settings" then
        local rows = {}
        for _, x in ipairs(SETTINGS) do
            rows[#rows + 1] = { label = x.label, on = settings[x.key] }
        end
        local sig = "settings|" .. settings_str() .. "|" .. show_str()
        if sig == controlSig then return end
        controlSig = sig
        local show = {}
        for _, x in ipairs(SHOW) do show[#show + 1] = { label = x.label, on = settings[x.key] } end
        local d = { keyName = CONTROL_KEY_NAME, page = "Settings", settings = rows, show = show,
            note = "These settings apply to all your saves." }
        d.version, d.status = VERSION, menuNote
        local okU, res = pcall(ui.show_control, d, crops.icon_path, farm.rows_text)
        diag("control: settings (" .. settings_str() .. ") -> " .. tostring(okU) .. " " .. tostring(res))
        if okU and res == true and not ui.mouse_taken() then
            local okM, m = pcall(ui.set_mouse, true)
            diag("control: mouse to panel -> " .. tostring(okM) .. " " .. tostring(m))
        end
        return
    end
    if controlPage == "Layout" then
        local unlocked = read_unlocked_modules()
        local tier = nil
        if unlocked then tier = farm.shooter_tier(unlocked) or false end
        -- Seeds held, as on the Seeds page: carried + storage.
        local stacks = read_stacks()
        local stored = read_storage()
        local have = {}
        for k, v in pairs(stacks or {}) do have[k] = (have[k] or 0) + v end
        for k, v in pairs(stored or {}) do have[k] = (have[k] or 0) + v end
        local ms = farm.milestone_num(read_milestones())
        -- 1.0.0 (run 8 shot: "The Delivery Cannon couldn't be read yet" on a read farm): the
        -- Cannon was read only by the side panel's seeds list, which waits while F2 covers
        -- it - so F2 opened right after a load kept Deliveries unread. The Layout page reads it too.
        if layGoal == "deliver" then
            local okD, st = pcall(probe_deliveries)
            if okD and st then dlv.states = st end
        end
        local d = layout_now(tier, have, ms)
        local parts = { d.headline, "stage " .. tostring(ms), d.choice .. ">" .. d.mode, "flip" .. (flipX and "X" or "") .. (flipY and "Y" or ""),
            "goal " .. d.goal, tostring(d.unplaced), tostring(d.lone) }
        for _, x in ipairs(d.plan) do parts[#parts + 1] = x.plant .. ":" .. x.text end
        parts[#parts + 1] = "deliverText:" .. tostring(d.deliverText)   -- the sentence changes with no rows too (review)
        for _, x in ipairs(d.deliverRows or {}) do parts[#parts + 1] = "deliver:" .. x.plant .. "=" .. x.normal .. "/" .. x.mutated end
        for _, x in ipairs(d.rows) do
            local nx = {}
            for _, c in ipairs(x.next) do nx[#nx + 1] = c.name end
            parts[#parts + 1] = x.name .. "=" .. x.mounds .. ":" .. table.concat(nx, "/") .. ":" .. x.wait .. ":" .. tostring(x.mapPlant)
        end
        local sig = "layout|" .. table.concat(parts, ",")
        if sig == controlSig then return end
        controlSig = sig
        d.keyName, d.page = CONTROL_KEY_NAME, "Layout"
        d.version, d.status = VERSION, menuNote
        d.flipX, d.flipY = flipX, flipY
        d.draw = farm.map_draw(d, ui.MAP_W or 460, ui.MAP_H or 300, ui.DOTS)
        if (d.draw.per or 1) > 1 then   -- 0.11.3: once per change (the signature above)
            log("map: " .. #d.draw.dots .. " squares, up to " .. d.draw.per .. " mounds each (more mounds than the "
                .. tostring(ui.DOTS) .. " squares)")
        end
        d.note = ((d.mode == "field") and "" or "A crop with no patch shows the recommended size. ")
            .. "A recommendation only: plant whatever size and layout you like. Next: what to plant there for "
            .. ((d.want == "Mutated") and "mutated crops" or "high yield") .. ", once the whole patch is ready (if watered every day)."
            .. ((d.mode == "field") and " Field blocks use the seeds you carry plus storage." or "")
        if not lastR then d.patchesText = READING end
        local okU, res = pcall(ui.show_control, d, crops.icon_path, farm.rows_text)
        diag("control: " .. sig .. " -> " .. tostring(okU) .. " " .. tostring(res))
        if okU and res == true and not ui.mouse_taken() then
            local okM, m = pcall(ui.set_mouse, true)
            diag("control: mouse to panel -> " .. tostring(okM) .. " " .. tostring(m))
        end
        return
    end
    local stacks, n, route = read_stacks()
    local stored, boxes = read_storage()
    local ground = read_ground()
    local rows = farm.seed_rows(lastR, stacks or {}, discovered, memory, stored, ground)
    -- 0.11.10 (option b, the tester): To Fill / To Make follow the Layout tab's
    -- next crop per patch, the same count as the side panel's Seeds to Replant.
    if lastR then
        local unlocked = read_unlocked_modules()
        local tier = nil
        if unlocked then tier = farm.shooter_tier(unlocked) or false end
        local have = {}
        for k, v in pairs(stacks or {}) do have[k] = (have[k] or 0) + v end
        for k, v in pairs(stored or {}) do have[k] = (have[k] or 0) + v end
        local lay = layout_now(tier, have, farm.milestone_num(read_milestones()))
        lastPicks = farm.picks_by_mound(lastR, lay)
        farm.plan_rows(rows, farm.seeds_needed(lastR, lay, stacks or {}, stored, read_extractors(), ground))
    end
    local parts = {}
    for _, x in ipairs(rows) do parts[#parts + 1] = tostring(x.plant or "unknown") .. "=" .. tostring(x.carried) .. "+" .. tostring(x.stored) .. "+" .. tostring(x.coming) .. "+" .. tostring(x.ground) .. "/" .. tostring(x.perReplant)
        .. "~" .. tostring(x.spliced) .. "+" .. tostring(x.splicing) .. "/" .. tostring(x.splicedNeed) .. ">" .. tostring(x.splice) end
    local sig = "seeds|" .. table.concat(parts, ",") .. (stacks and "" or "|noinv") .. (lastR and "" or "|nofarm") .. "|boxes=" .. tostring(boxes)
    if sig == controlSig then return end
    controlSig = sig
    -- 0.11.10 wording: copy review's, approved.
    -- 0.13.4: Spliced / On Ground sentences: copy review approved.
    -- 1.0.0 (the tester: "Make the changes"; the guide's wording): Crops Needed reworded, Replants added, "In Storage".
    local note = "Seed counts only: harvested produce shares the seed icons but isn't counted. To Fill: seeds for"
        .. " the patches the Layout tab picks for that crop next. To Make: how many more that takes, counting seeds"
        .. " carried, stored, on the ground and in your Seed Extractors. Spliced: spliced seeds carried and stored."
        .. " On Ground: seeds lying on the ground, spliced ones included. To Splice: spliced seeds those patches could use"
        .. " where the soil wouldn't already make the crop Mutated, less the ones you have or are splicing. Spliced seeds are optional:"
        .. " To Fill and To Make never count them. Extracting: seeds your Seed Extractors are still making."
        .. " Crops Needed: crops to put in a Seed Extractor for To Make, at 2 seeds a crop. A Mutated crop makes 3, so you may need fewer."
        .. " Being Spliced: spliced seeds your Seed Splicers are still making."
        .. " Replants: how many times the seeds you have could replant that crop's next patches. Spliced seeds don't count."
        -- 0.12.1 copy review: "or are splicing" and Being Spliced stand only if the 0.12.1 run
        -- shows the Seed Splicer read working (copy review's condition, as A).
        -- 0.12.0 copy review (DT_SeedMaker*Recipes). The two "in your Seed Extractors" / "To Make counts them"
        -- claims stand only if the 0.12.0 run's Q3 shows To Make following the queue (copy review's condition A).
    if stored then note = note .. " In Storage: " .. boxes .. (boxes == 1 and " storage building." or " storage buildings.")
    else note = note .. " Storage couldn't be read." end
    if not stacks then
        note = tostring(n):find("not ready", 1, true) and "Reading your inventory..." or "Your inventory couldn't be read; carried counts show 0."
    end
    if not lastR then note = note .. " " .. READING end
    local d = { keyName = CONTROL_KEY_NAME, page = "Seeds", rows = rows, note = note, version = VERSION, status = menuNote }
    local okU, res = pcall(ui.show_control, d, crops.icon_path, farm.rows_text)
    diag("control: seeds " .. (stacks and (n .. " stacks via " .. route) or ("inventory NOT READ: " .. tostring(n)))
        .. "; storage " .. (stored and (boxes .. " buildings") or ("NOT READ: " .. tostring(boxes))) .. "; " .. sig .. " -> " .. tostring(okU) .. " " .. tostring(res))
    if okU and res == true and not ui.mouse_taken() then
        local okM, m = pcall(ui.set_mouse, true)
        diag("control: mouse to panel -> " .. tostring(okM) .. " " .. tostring(m))
    end
end
local keyOk, keyErr = pcall(function()
    RegisterKeyBind(Key[CONTROL_KEY], function() toggleReq = true; rescue(CONTROL_KEY) end)
end)
-- 0.8.1 (0.8.0 run, the tester: "Esc and close button don't do anything have to hit F6
-- to get free"). F6 DID reach the mod while the panel held the mouse (log:
-- "close (key)"), so a loader key bind works in UIOnly. Esc closes the panel; with
-- the panel closed it is ignored here and the game's own Esc is untouched.
local escOk, escErr = pcall(function()
    RegisterKeyBind(Key.ESCAPE, function() escReq = true; rescue("Esc") end)
end)
local hideOk, hideErr = pcall(function()
    RegisterKeyBind(Key[HIDE_KEY], function() hideReq = true; rescue(HIDE_KEY) end)
end)

-- 0.9.5 (tester: hide "the menu and the side display" while a full-screen menu is
-- open). MEASURED with LYFProbe 0.13 (log UE4SS-probe013r.log): every
-- one of the game's menus is a Widget_MenuParent_C that is IsVisible() only while
-- open - the pause menu, the inventory/map screen (Widget_UtilityBase_C), a storage
-- box (Widget_StorageMenuBase_C) and a crafting bench (Widget_CraftingMenuTIMED_C).
-- Closed ones stay alive but not visible. The 0.9.5 run also logged the homestead
-- screen (Widget_HomesteadBase_C) as one.
-- 0.9.6 (tester, 0.9.5 run Q5: "It needs to go off here too b/c it covers menu
-- options"): the radial menu hides it too. A different class,
-- Widget_RadialMenuPARENT_C (Widget_RadialTractorModeMenu_C), visible only while open
-- (LYFProbe 0.13).
-- Widget_HUD_C is NOT a usable signal: it hides for the pause menu only.
-- Getters only: FindAllOf, IsValid, GetFullName, IsVisible, GetFName.
local MENU_CLASSES = { "Widget_MenuParent_C", "Widget_RadialMenuPARENT_C" }
local function menu_open()
    local ws = {}
    for _, cls in ipairs(MENU_CLASSES) do
        local ok, found = pcall(function() return FindAllOf(cls) end)
        if ok and found then for _, w in ipairs(found) do ws[#ws + 1] = w end end
    end
    for _, w in ipairs(ws) do
        local okN, full = pcall(function() return w:GetFullName() end)
        if valid(w) and okN and full and not tostring(full):find("Default__", 1, true) then
            local okS, shown = pcall(function() return w:IsVisible() end)
            if okS and shown == true then
                local okF, n = pcall(function() return w:GetFName():ToString() end)
                return true, okF and n or "?"
            end
        end
    end
    return false
end
local menuWas = false

-- 0.13.2 (0.13.1 run, the tester's screenshot: "we're back to objectives over mod again").
-- The game's quest list (top left: "Save the Colonies II", "Diane: Decorate Outpost",
-- a "Dirty Work" tip) drew over the F2 menu, which sits at z 10000. The game's own
-- AddToViewport calls use z 0-10 (0.11.6 record), so how it gets on top is NOT
-- KNOWN. Instead of out-ranking it, the menu hides it while open: the HUD's quest
-- list is the Blueprint Widget_HUDMissionsHandler (Content/Widgets/HUD/
-- MissionElements, from the game's file list). Each one's own visibility is kept
-- and put back on close. Named class, standard UWidget Get/SetVisibility only.
local questHidden = {}     -- widget -> its visibility before the menu hid it
local questLogged = nil
local function hide_game_quests(on)
    if on then
        local list = FindAllOf("Widget_HUDMissionsHandler_C") or {}
        local n = 0
        for _, w in ipairs(list) do
            if valid(w) and not tostring(w:GetFullName()):find("Default__", 1, true) then
                pcall(function()
                    local v = w:GetVisibility()
                    if v ~= 1 then                       -- 1 Collapsed
                        if questHidden[w] == nil then questHidden[w] = v end
                        w:SetVisibility(1)
                    end
                    n = n + 1
                end)
            end
        end
        if questLogged ~= n then questLogged = n; log("game quest list: " .. n .. " hidden under the F2 menu") end
    else
        local n = 0
        for w, v in pairs(questHidden) do
            if valid(w) then pcall(function() w:SetVisibility(v) end); n = n + 1 end
        end
        if n > 0 then log("game quest list: " .. n .. " shown again") end
        questHidden, questLogged = {}, nil
    end
end

local function tick()
    if not valid(cm) then
        cm = find_manager()
        if not cm then return end
        log("farm found")
        cursor, maxFound, pass, lastCount = 0, -1, {}, nil
        foundAt, waitLogged = os.clock(), false
        -- 1.0.0 (review of cfd5109): memory was loaded once per game process, so after
        -- loading a different save it still held the first world's mounds (and saved the
        -- second world's into the first world's file). Save it, then let the next read
        -- load the memory of the world now loaded.
        save_memory(true)
        memory, memoryWorld, memoryDirty, lastGrown = {}, nil, false, {}
        -- 0.7.3 run (Q4): a reload kept the old world's analysis and the panel
        -- stayed open over the loading screen. Start the new world clean.
        -- 0.7.4 run (Q2): the side panel is redrawn only when the farm changes, and
        -- after a reload of the same save it hadn't, so the new panel stayed empty.
        lastR, controlSig, lastSig = nil, nil, nil
        away.pc, away.peek = nil, nil      -- 0.13.5: the new world has its own player
        if controlWanted or ui.mouse_taken() then control_close("farm reloaded") end
    end

    register_focus_hooks()
    refresh_discovered()
    control_tick()

    local menu, menuName = menu_open()
    -- 0.11.0: the F2 menu is a full menu now, so it covers them like the game's own.
    if not menu and controlWanted then menu, menuName = true, "Almanac F2 menu" end
    -- 0.13.2: every tick while the F2 menu is open, in case the game shows it again.
    if controlWanted then pcall(hide_game_quests, true)
    elseif next(questHidden) then pcall(hide_game_quests, false) end
    -- 0.13.3: away from the farm covers them too; 0.13.5: the game's home area says when.
    local okA, home = pcall(away.at_home)
    if not okA then home = nil end
    local isAway = home == false
    if isAway ~= away.was then
        away.was = isAway
        log((isAway and "away from the farm" or "back on the farm") .. " (" .. (home == nil and "home area not read" or "home area") .. ")")
    end
    if away.peek and (not isAway or os.clock() >= away.peek) then
        away.peek = nil
        log("side panel: the " .. HIDE_KEY .. " look is over (" .. (isAway and "time up" or "back on the farm") .. ")")
        if lastR then draw_farm(lastR, true) elseif not settings.panel then pcall(ui.hide_farm); lastSig = nil end
    end
    if menu ~= menuWas then
        menuWas = menu
        diag("game menu " .. (menu and ("open (" .. tostring(menuName) .. "): side panel and card hidden")
            or "closed: side panel and card back"))
    end
    local cover = menu or (isAway and not away.peek)
    if cover ~= away.cover then
        away.cover = cover
        local okC, changed = pcall(ui.set_covered, cover)
        diag("covered " .. tostring(cover) .. " -> " .. tostring(okC) .. " " .. tostring(changed))
    end
    seeds_tick()

    -- Mound card. PlayerObjectFocus_CropId keeps the LAST mound aimed at (0.3.0
    -- run, Q5: the card never hid), so "is the player aiming at a mound now"
    -- comes from the game's own focus events when they could be hooked, and
    -- from a timeout otherwise. Crop 0 is a real mound (0.5.3 run): with the
    -- camera readable, focus 0 is shown only if the camera really points at
    -- mound 0. Without the camera, 0 can't be told from "no focus yet" and is skipped.
    local okF, f = pcall(function() return cm.PlayerObjectFocus_CropId end)
    f = okF and tonumber(f) or nil
    if f ~= lastFocusId then
        focusMsg = "focus crop id " .. tostring(lastFocusId) .. " -> " .. tostring(f)
        lastFocusId, lastFocusAt = f, os.clock()
    end
    if recvN ~= seenRecv or lostN ~= seenLost then
        diag("focus events: received " .. recvN .. ", lost " .. lostN .. "; focused = " .. tostring(focused))
        seenRecv, seenLost = recvN, lostN
    end
    -- 0.5.1 run: the focus id changed 12 times but the focus events never fired
    -- (in 0.4.0 they did, while the tester was watering). So the card shows when
    -- EITHER the game says focused OR the focused mound changed recently and no
    -- "lost" event came after that change.
    -- 0.5.3: when the camera can be read, "aiming" is the camera line passing
    -- near the focused mound (tester, 0.5.2 run: the card hid after ~6 s while
    -- he was still looking, and coming back to the same mound showed nothing).
    -- The game's own focus event still counts; the timeout is only the fallback.
    local aiming
    local pos = (f and f >= 0) and moundPos[f] or nil
    if f and f >= 0 and not pos then
        local c0 = read_crop(cm, f)
        if c0 then pos = { x = c0.x, y = c0.y, z = c0.z }; moundPos[f] = pos end
    end
    local t, off = nil, nil
    if pos then t, off = aim_at(pos) end
    if t then
        if aimMode ~= "camera" then aimMode = "camera"; log("mound card follows the camera (radius " .. AIM_RADIUS .. ", reach " .. AIM_REACH .. ")") end
        aiming = focused or (t > 0 and t <= AIM_REACH and off <= AIM_RADIUS)
    else
        if pos and aimMode ~= "timeout" then aimMode = "timeout"; log("camera not readable; mound card hides " .. CARD_TIMEOUT_S .. " s after the last mound change") end
        local recent = (os.clock() - lastFocusAt) < CARD_TIMEOUT_S and lastFocusAt > lostAt
        aiming = focused or recent
    end
    aimT, aimOff = t, off
    if focusMsg then diag(focusMsg .. "; aim ahead " .. fmt(t) .. ", off-line " .. fmt(off)); focusMsg = nil end
    local minId = (aimMode == "camera" and t) and 0 or 1
    local show = (settings.card and aiming and f and f >= minId) and f or nil
    if show ~= lastFocus then
        lastFocus = show
        f = show
        local c = f and read_crop(cm, f) or nil
        local tip = c and farm.mound_tip(c) or nil
        local md = c and farm.mound_data(c, discovered, farm.growing(lastR), lastPicks[c.id]) or nil
        local okU, res = pcall(ui.show_mound, md, crops.icon_path, crops.WATER_ICON)
        cardKey = c and card_key(c) or nil
        if md then
            diag("card: show mound " .. f .. " (" .. tostring(md.title) .. ", " .. tostring(md.soil) .. "; high " .. #md.high
                .. ", mutate " .. #md.mutate .. "; next " .. tostring(md.next and md.next.text) .. "; discovered " .. (discovered and "on" or "off") .. "; aim " .. fmt(aimT) .. "/" .. fmt(aimOff)
                .. "; " .. status_str(md) .. ") -> " .. tostring(okU) .. " " .. tostring(res))
        elseif f then
            diag("card: mound " .. f .. " not readable -> hide; " .. tostring(okU) .. " " .. tostring(res))
        else
            diag("card: hide (aim " .. fmt(aimT) .. "/" .. fmt(aimOff) .. ") -> " .. tostring(okU) .. " " .. tostring(res))
        end
        if not (okU and res == true) and tip then
            log("mound " .. f .. ":")
            for _, l in ipairs(tip) do log("  " .. l) end
        end
    elseif show and (os.clock() - cardReadAt) >= CARD_REFRESH_S then
        -- 0.6: the card now shows water and harvest, which change while the
        -- player stands at the mound (watering sets Water at once, measured).
        -- Re-read the shown mound and redraw only when its record changed.
        cardReadAt = os.clock()
        local c = read_crop(cm, show)
        local key = c and card_key(c) or nil
        if c and key ~= cardKey then
            cardKey = key
            local md = farm.mound_data(c, discovered, farm.growing(lastR), lastPicks[c.id])
            local okU, res = pcall(ui.show_mound, md, crops.icon_path, crops.WATER_ICON)
            diag("card: update mound " .. show .. " (" .. status_str(md) .. ") -> " .. tostring(okU) .. " " .. tostring(res))
        end
    end

    -- 1.0.0: until the first real read, the side panel says so (see READING).
    if not lastR and (settings.panel or away.peek) and lastSig ~= "reading" then
        local okU, res = pcall(ui.show_farm, { chips = {}, rows = {}, note = READING }, crops.icon_path, crops.WATER_ICON)
        if okU and res == true then lastSig = "reading"; log("side panel: " .. READING) end
    end

    -- One slice of the full read.
    local limit = math.max(maxFound + ID_MARGIN, SLICE)
    for _ = 1, SLICE do
        if cursor > limit then break end
        local c = read_crop(cm, cursor)
        if c then
            pass[#pass + 1] = c
            if cursor > maxFound then maxFound = cursor; limit = math.max(maxFound + ID_MARGIN, SLICE) end
        end
        cursor = cursor + 1
    end
    if cursor > limit then finish_pass() end
end

-- ONE loop (0.8.1). 0.8.0 ran a second LoopAsync (50 ms) for button clicks; in
-- its run a tick failed with no message and the loader logged "Ref was not
-- function", after which no click was ever read (tester: "Settings button does
-- nothing"). It is one loop: every LOOP_MS it polls the panel's buttons (only while
-- open; LYFProbe 0.11 read every click at 100 ms) and every TICK_EVERY-th call it
-- runs the farm tick (~300 ms).
-- 0.13.1 (0.13.0 run, the tester: "the buttons on the panel page weren't working,
-- couldn't close the panel with either esc or f2 finally had to ALT+F4"). Log: the
-- first Layout click failed in farm.map_draw with a NUMBER where only tables can
-- be (plain Lua, no game object involved), then the loader's "Ref was not
-- function", the same pair as 0.8.0; after it the loop never ran again, so no
-- click, F2 or Esc was handled. Inferred, not proven: the LoopAsync callback runs
-- on the loader's own thread while the tick runs on the game thread, both in one
-- Lua state, and 0.13.0's longer game-thread work (new reads) widened the overlap.
-- So the loop now runs ON the game thread (LoopInGameThreadWithDelay, in this
-- UE4SS build); LoopAsync is kept only as a fallback if that is missing.
local LOOP_MS, TICK_EVERY = 100, 3
local loopN, queued, lastRun = 0, false, os.time()
local loopMode = "none"
local function step(doTick)
    lastRun = os.time()
    if controlWanted then
        local okC, errC = xpcall(function()
            for _, id in ipairs(ui.poll_clicks()) do on_click(id) end
        end, debug.traceback)
        if not okC then log("click error: " .. tostring(errC)) end
    end
    if doTick then
        local ok, err = xpcall(tick, debug.traceback)
        if not ok then log("tick error: " .. tostring(err)) end
    end
end
if type(LoopInGameThreadWithDelay) == "function" then
    local okL, errL = pcall(LoopInGameThreadWithDelay, LOOP_MS, function()
        loopN = loopN + 1
        local doTick = (loopN % TICK_EVERY == 0)
        if doTick or controlWanted then step(doTick) end
    end)
    if okL then loopMode = "game thread" else log("game-thread loop FAILED: " .. tostring(errL)) end
end
if loopMode == "none" then
    loopMode = "async (fallback)"
    LoopAsync(LOOP_MS, function()
        loopN = loopN + 1
        local doTick = (loopN % TICK_EVERY == 0)
        if queued or not (doTick or controlWanted) then return false end
        queued = true
        ExecuteInGameThread(function()
            queued = false
            step(doTick)
        end)
        return false
    end)
end
-- 0.13.1: if the loop has stopped (no run for 3 s), F2, Esc and F3 still work:
-- the key runs one step on the game thread itself, which handles the key.
rescue = function(what)
    local idle = os.time() - lastRun
    if idle < 3 then return end
    log("loop idle " .. idle .. " s; " .. what .. " runs one step itself")
    ExecuteInGameThread(function() step(true) end)
end

-- 1.0.0 (docs are the spec, the tester: "fix the mod to line up with the documentation"): the guide's
-- "Check That It Loaded" needs this line in a release install too, so it is the ONE line printed
-- without devlog.txt. With devlog.txt the full line below says the same and more.
if not LOG_ON then print("[" .. MOD .. "] loaded " .. VERSION .. "\n") end
log("loaded " .. VERSION .. " (read-only; farm panel + mound card with icons, card follows game focus, lists discovered seeds only; card follows the camera; card shows harvest + water; panel harvest covers the whole patch; empty patches named from memory; card diagnostics on; hides under game menus; control panel on " .. CONTROL_KEY_NAME .. " takes the mouse, Seeds + Layout + Settings pages)")
log(keyOk and ("key bind " .. CONTROL_KEY .. " registered") or ("key bind " .. CONTROL_KEY .. " FAILED: " .. tostring(keyErr)))
log(escOk and "key bind Esc registered (closes the panel)" or ("key bind Esc FAILED: " .. tostring(escErr)))
log(hideOk and ("key bind " .. HIDE_KEY .. " registered (shows / hides the side panel)") or ("key bind " .. HIDE_KEY .. " FAILED: " .. tostring(hideErr)))
log("loop: " .. loopMode .. ", every " .. LOOP_MS .. " ms")
