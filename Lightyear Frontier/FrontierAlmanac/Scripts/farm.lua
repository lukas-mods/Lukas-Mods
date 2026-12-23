-- Frontier Almanac: farm logic. PURE Lua - no game calls - so it runs offline in tests.
--
-- Input: a list of crop records shaped like the game's CropData, as read by
-- FindCrop: { id, x, y, z, plant, water, dsw, cdd, tdw, day, soil }.
-- Output: patches (spatial groups of mounds), rows within each patch, and a
-- status per patch and row.
--
-- Rules used (all MEASURED on the tester's farm, unless marked):
--   watered today   water > 0          (watering sets 20; the night uses it up)
--   growth          tdw = watered days; ready when tdw >= mature
--   dry streak      cdd = nights in a row that ended dry
--   danger          cdd >= 2 nights. 0.9.14 (tester: "pull the death
--                   countdown all together we can't support it"): no death claim.
--                   Two runs took unripe crops past the old "dies" day alive, and
--                   the death rule is in the game's C++, so nothing here says when or
--                   whether a dry crop dies.

local crops = require("crops")
local deliveries = require("deliveries")
local M = {}

local TILE = 150          -- CropManager.TileSize (measured); mound spacing
local LINK = TILE * 1.45  -- two mounds closer than this are in the same patch

local function dist2(a, b) local dx, dy = a.x - b.x, a.y - b.y; return dx * dx + dy * dy end

-- Patches: connected groups of mounds GROWING THE SAME CROP, linked by distance.
-- 0.8.3 (tester): "what would be more likely is one field with for
-- instance 27 wheat 25 Poly, etc all ran together". Until 0.8.3 a patch was any
-- touching group, so one big field became one patch named after its most common
-- crop (measured offline: Caroot + Wheat merged showed as "Wheat", 60 mounds, need
-- 60). Now each crop block in a field is its own patch. An empty mound counts as
-- the crop it last grew (memory). Empty mounds with no memory ("?") group with
-- each other, then join the one crop block they touch, if they touch exactly one.
-- 0.13.5 (tester: mound 0 is "a planter box attached to ulf"): c.pot = the mound is
-- a planter pot (main.lua read_crop). A pot is never part of a patch: it groups only with pots.
local function crop_key(c, memory)
    if c.pot then return "pot:" .. c.id end
    if c.plant and c.plant ~= "None" and c.plant ~= "" then return c.plant end
    local m = memory and memory[c.id]
    return (m and m.plant) or "?"
end
function M.patches(list, memory)
    local n, seen, out, keys, groupOf = #list, {}, {}, {}, {}
    local link2 = LINK * LINK
    for i = 1, n do keys[i] = crop_key(list[i], memory) end
    for i = 1, n do
        if not seen[i] then
            local g = { crops = {}, idx = {}, key = keys[i] }
            local stack = { i }
            seen[i] = true
            while #stack > 0 do
                local k = table.remove(stack)
                g.crops[#g.crops + 1] = list[k]; g.idx[#g.idx + 1] = k
                for j = 1, n do
                    if not seen[j] and keys[j] == keys[i] and dist2(list[k], list[j]) <= link2 then
                        seen[j] = true; stack[#stack + 1] = j
                    end
                end
            end
            out[#out + 1] = g
            for _, k in ipairs(g.idx) do groupOf[k] = #out end
        end
    end
    for gi, g in ipairs(out) do
        if g.key == "?" then
            local touch, nT = {}, 0
            for _, k in ipairs(g.idx) do
                for j = 1, n do
                    local gj = groupOf[j]
                    if gj ~= gi and not touch[gj] and out[gj].key ~= "?" and not out[gj].merged and not list[j].pot
                        and dist2(list[k], list[j]) <= link2 then
                        touch[gj] = true; nT = nT + 1
                    end
                end
            end
            if nT == 1 then
                local t = out[next(touch)]
                for x, c in ipairs(g.crops) do
                    t.crops[#t.crops + 1] = c; t.idx[#t.idx + 1] = g.idx[x]; groupOf[g.idx[x]] = next(touch)
                end
                g.merged = true
            end
        end
    end
    -- 0.13.0 (tester, 0.12.4 run: "Wheat (empty)", 1 mound, a stray mound of mixed planting read
    -- as its own patch): a group of ONE mound that touches another group joins the one
    -- nearest to it. A lone mound touching nothing stays its own patch.
    for gi, g in ipairs(out) do
        if not g.merged and #g.idx == 1 and not list[g.idx[1]].pot then
            local k, best, bd = g.idx[1], nil, math.huge
            for j = 1, n do
                local gj = groupOf[j]
                if gj ~= gi and not out[gj].merged and not list[j].pot and #out[gj].idx > 1 then
                    local d = dist2(list[k], list[j])
                    if d <= link2 and d < bd then best, bd = gj, d end
                end
            end
            if best then
                local t = out[best]
                t.crops[#t.crops + 1] = g.crops[1]; t.idx[#t.idx + 1] = k; groupOf[k] = best
                g.merged = true
            end
        end
    end
    local res = {}
    for _, g in ipairs(out) do if not g.merged then res[#res + 1] = { crops = g.crops } end end
    return res
end

-- Rows: the grid direction is taken from nearest-neighbour vectors; mounds are
-- sorted across that direction and split where the gap is over half a tile.
-- Rows run along the patch's LONGER side, numbered from one edge.
local function grid_axis(group)
    local best, votes = nil, {}
    for _, a in ipairs(group) do
        local nb, nd = nil, math.huge
        for _, b in ipairs(group) do
            if a ~= b then local d = dist2(a, b); if d < nd then nd, nb = d, b end end
        end
        if nb then
            local ang = math.atan(nb.y - a.y, nb.x - a.x) % math.pi
            local bucket = math.floor(ang / (math.pi / 36) + 0.5) % 36   -- 5° buckets
            votes[bucket] = (votes[bucket] or 0) + 1
            if not best or votes[bucket] > votes[best] then best = bucket end
        end
    end
    local ang = (best or 0) * math.pi / 36
    return math.cos(ang), math.sin(ang)
end

local function split(group, ux, uy)
    local items = {}
    for _, c in ipairs(group) do items[#items + 1] = { c = c, p = c.x * ux + c.y * uy } end
    table.sort(items, function(a, b) return a.p < b.p end)
    local lines, cur = {}, {}
    for i, it in ipairs(items) do
        if i > 1 and it.p - items[i - 1].p > TILE * 0.5 then lines[#lines + 1] = cur; cur = {} end
        cur[#cur + 1] = it.c
    end
    if #cur > 0 then lines[#lines + 1] = cur end
    return lines
end

function M.rows(group)
    if #group < 2 then return { group } end
    local ux, uy = grid_axis(group)
    -- Lines ACROSS each axis; pick the split with fewer, longer lines as rows.
    local a = split(group, -uy, ux)   -- across u: lines run along u
    local b = split(group, ux, uy)    -- across v: lines run along v
    return (#a <= #b) and a or b
end

local function majority(list, key)
    local count, best = {}, nil
    for _, c in ipairs(list) do
        local k = c[key]
        count[k] = (count[k] or 0) + 1
        if best == nil or count[k] > count[best] then best = k end
    end
    return best
end

-- Status of one set of crops (a patch or a row).
local function status(list)
    local s = { n = #list, watered = 0, ready = 0, maxCdd = 0, minLeft = math.huge, maxLeft = 0, empty = 0 }
    for _, c in ipairs(list) do
        local info = crops.CROPS[c.plant]
        if c.plant == nil or c.plant == "None" or c.plant == "" then
            s.empty = s.empty + 1
        else
            if c.water > 0 then s.watered = s.watered + 1 end
            if c.cdd > s.maxCdd then s.maxCdd = c.cdd end
            if info then
                local left = info.mature - c.tdw
                if left <= 0 then s.ready = s.ready + 1
                else
                    if left < s.minLeft then s.minLeft = left end
                    if left > s.maxLeft then s.maxLeft = left end
                end
            end
        end
    end
    s.planted = s.n - s.empty
    s.needWater = s.planted - s.watered
    return s
end

local function is_empty(c) return c.plant == nil or c.plant == "None" or c.plant == "" end

-- Full analysis. Returns { day, patches = { {name, plant, soil, effect, status, rows = {...}} } }.
-- `memory` (0.7.1, optional): crop id -> { plant, stack }, the last crop seen on
-- that mound. A harvested mound reads PlantName "None" (0.7.0 run: the panel
-- showed "None" patches), so an empty patch is named after what it last grew.
function M.analyse(list, memory)
    local day = 0
    for _, c in ipairs(list) do if c.day and c.day > day then day = c.day end end
    local result = { day = day, patches = {}, total = status(list), lone = 0 }
    for _, p in ipairs(M.patches(list, memory)) do
        -- 0.13.4 (tester, 0.13.1 run: mound 0 sat alone, 96 m from his fields): a patch of ONE
        -- mound after the stray merge touches no other mound. Counted for the Layout line.
        -- 0.13.5: a planter pot is meant to stand alone, so it isn't counted.
        local pot = p.crops[1].pot == true
        if #p.crops == 1 and not pot then result.lone = result.lone + 1 end
        local plant = majority(p.crops, "plant")
        -- 0.9.6 (tester, one Wheat seed in "Empty patch 4": "Not sure if
        -- we'd want 'Empty Patch 4' to show something different since there's a
        -- wheat seed in there now"; then "add it into our next build"): a patch with
        -- ANY planted mound is named after its planted crop (the majority of the
        -- planted mounds), and while only some mounds are planted the name says how
        -- many: "Wheat (1 of 30)". All planted, or none: named as before.
        local plantedCrops = {}
        for _, c in ipairs(p.crops) do if not is_empty(c) then plantedCrops[#plantedCrops + 1] = c end end
        if #plantedCrops > 0 then plant = majority(plantedCrops, "plant") end
        local part = (#plantedCrops > 0 and #plantedCrops < #p.crops) and (#plantedCrops .. " of " .. #p.crops) or nil
        local soil = majority(p.crops, "soil")
        local info = crops.CROPS[plant]
        local cx, cy = 0, 0
        for _, c in ipairs(p.crops) do cx, cy = cx + c.x, cy + c.y end
        cx, cy = cx / #p.crops, cy / #p.crops
        local name = crops.display(plant)
        local empty = (plant == nil or plant == "None" or plant == "")
        local was = nil
        if empty then
            -- The patch is mostly empty mounds: name it after their remembered crop.
            local counts, best = {}, nil
            for _, c in ipairs(p.crops) do
                local m = memory and memory[c.id]
                if is_empty(c) and m and m.plant then
                    counts[m.plant] = (counts[m.plant] or 0) + 1
                    if not best or counts[m.plant] > counts[best] then best = m.plant end
                end
            end
            was = best
            name = was and (crops.display(was) .. " (empty)") or "Empty patch"
        end
        if pot then name = empty and "Empty Pot" or (crops.display(plant) .. " Pot") end
        local patch = {
            plant = plant, name = name, part = part, soil = soil, empty = empty, was = was, pot = pot,
            effect = info and crops.effect(info.type, soil) or (empty and "-" or "?"),
            cx = cx, cy = cy, status = status(p.crops), rows = {},
            minId = math.huge,
        }
        for _, c in ipairs(p.crops) do if c.id < patch.minId then patch.minId = c.id end end
        -- 0.8.3 (tester: "add an option to show seeds needed to the side
        -- panel too"): seeds to replant the whole patch, the Seeds page's "Per
        -- replant" for one patch. A planted mound takes its SeedStackCount; an empty
        -- one the stack it last grew with (memory), else 1.
        local need = 0
        for _, c in ipairs(p.crops) do
            local stack = c.stack
            if is_empty(c) then local m = memory and memory[c.id]; stack = m and m.stack end
            need = need + math.max(1, stack or 1)
        end
        patch.need = need
        for i, r in ipairs(M.rows(p.crops)) do
            patch.rows[i] = { index = i, crops = r, status = status(r) }
        end
        result.patches[#result.patches + 1] = patch
    end
    -- Stable order: by the lowest crop id (planting order), so names don't jump.
    -- 0.13.5: pots last, under the fields.
    table.sort(result.patches, function(a, b)
        if a.pot ~= b.pot then return b.pot end
        return a.minId < b.minId
    end)
    -- Disambiguate repeated crop names.
    local seen = {}
    for _, p in ipairs(result.patches) do
        seen[p.name] = (seen[p.name] or 0) + 1
        if seen[p.name] > 1 then p.name = p.name .. " " .. seen[p.name] end
    end
    for _, p in ipairs(result.patches) do
        if p.part then p.name = p.name .. " (" .. p.part .. ")" end
    end
    return result
end

-- Harvest timing. MEASURED day tick (static-research.md, 270 crops): a crop
-- with Water > 0 at night gets TotalDaysWatered + 1; a dry one does not grow.
-- So "N days" is true only if the crop is watered every day, today included.
local function days(n) return n .. (n == 1 and " day" or " days") end

-- Whole-patch harvest text (tester: show when the whole patch is
-- ready, not only the first mound). Returns text, kind, isRange.
function M.harvest_text(s)
    if s.planted == 0 then return "-", "muted", false end
    if s.ready == s.planted then return "Ready", "good", false end
    if s.ready > 0 then return s.ready .. " ready, rest " .. days(s.maxLeft), "good", false end
    if s.minLeft == math.huge then return "-", "muted", false end
    if s.minLeft == s.maxLeft then return days(s.minLeft), "plain", false end
    return s.minLeft .. "-" .. days(s.maxLeft), "plain", true
end

-- Text report (v1 surface: the UE4SS log, until the UI exists).
function M.report(r)
    local L = {}
    local t = r.total
    -- 0.11.0: the day comes from the crops, so a farm with none has no day to give
    -- (the 0.10.1 run's "Day 0" after the tester cleared his fields).
    if r.day and r.day > 0 then
        L[#L + 1] = string.format("Day %d - %d crops, %d watered, %d need water, %d ready (harvest days assume watering every day)",
            r.day, t.planted, t.watered, t.needWater, t.ready)
    else
        L[#L + 1] = "No crops planted - " .. #r.patches .. (#r.patches == 1 and " patch" or " patches") .. " of empty mounds"
    end
    for _, p in ipairs(r.patches) do
        local s = p.status
        local harvest = M.harvest_text(s)
        if harvest == "Ready" then harvest = "READY to harvest" end
        L[#L + 1] = string.format("  %-12s %2d mounds  %-10s on %-10s  %s",
            p.name, s.n, p.effect, crops.SOIL_NAME[p.soil] or "?", harvest)
        if s.needWater > 0 then
            local rows = {}
            for _, row in ipairs(p.rows) do
                if row.status.needWater > 0 then
                    rows[#rows + 1] = (row.status.needWater == row.status.planted)
                        and tostring(row.index) or (row.index .. "(" .. row.status.needWater .. ")")
                end
            end
            local warn = ""
            if s.maxCdd >= 2 then warn = "  ! dry " .. s.maxCdd .. " nights" end
            L[#L + 1] = string.format("      needs water: %d of %d - rows %s of %d%s",
                s.needWater, s.planted, table.concat(rows, ", "), #p.rows, warn)
        else
            L[#L + 1] = "      watered"
        end
    end
    return L
end

-- Compact lines for the on-screen farm panel.
local SHORT = { ["High Yield"] = "High", ["Mutated"] = "Mutated", ["Normal"] = "Normal" }
function M.panel(r)
    local t = r.total
    local todo = {}
    if t.needWater > 0 then todo[#todo + 1] = "water " .. t.needWater end
    if t.ready > 0 then todo[#todo + 1] = "harvest " .. t.ready end
    local risk = 0
    for _, p in ipairs(r.patches) do if p.status.needWater > 0 and p.status.maxCdd >= 2 then risk = risk + 1 end end
    if risk > 0 then todo[#todo + 1] = risk .. " patch" .. (risk == 1 and "" or "es") .. " drying out" end
    local L = { "FRONTIER ALMANAC - Day " .. r.day,
        (#todo > 0) and ("To do: " .. table.concat(todo, ", ")) or "All watered. Nothing to harvest.", "" }
    for _, p in ipairs(r.patches) do
        local s = p.status
        local grow = M.harvest_text(s)
        local water
        if s.needWater == 0 then water = "watered"
        else
            local rows = {}
            for _, row in ipairs(p.rows) do if row.status.needWater > 0 then rows[#rows + 1] = row.index end end
            water = "WATER rows " .. table.concat(rows, ",")
            if s.maxCdd >= 2 then water = water .. " !" end
        end
        L[#L + 1] = string.format("%-11s %-6s %-20s %s", p.name, SHORT[p.effect] or p.effect, grow, water)
    end
    return L
end

-- Structured data for the 0.3 panel. `kind` drives colour in ui.lua:
--   good (green), warn (amber), danger (red), mutate (purple), muted (grey), plain.
local EFFECT_KIND = { ["High Yield"] = "good", ["Mutated"] = "mutate", ["Normal"] = "muted" }
-- 0.8.3 (tester): "it would take the number of seeds needed to plant a
-- full patch... say I have 20 seeds it would do 30-20=10 and show 10 seeds needed
-- for full patch". Seeds still to get before the whole patch can be planted.
function M.to_fill(need, have)
    return math.max(0, (need or 0) - (have or 0))
end

function M.panel_data(r)
    local t = r.total
    local d = { day = r.day, chips = {}, rows = {} }
    local risk, anyRange = 0, false
    for _, p in ipairs(r.patches) do
        local s = p.status
        local ht, hk, isRange = M.harvest_text(s)
        local harvest = { text = ht, kind = hk }
        if isRange then anyRange = true end
        local water
        if s.planted == 0 then water = { text = "-", kind = "muted", icon = false }   -- empty patch (0.7.1)
        elseif s.needWater == 0 then water = { text = "done", kind = "muted", icon = false }
        else
            local rows = {}
            for _, row in ipairs(p.rows) do if row.status.needWater > 0 then rows[#rows + 1] = row.index end end
            local txt = (#rows == #p.rows) and "all rows" or ((#rows == 1 and "row " or "rows ") .. table.concat(rows, ", "))
            -- the tester, 0.3.0 run (Q3): a part-watered row showed no progress. Show
            -- the mounds still dry once any of the patch has been watered.
            if s.needWater < s.planted then txt = txt .. " - " .. s.needWater .. " left" end
            local kind = "warn"
            if s.maxCdd >= 2 then
                kind, risk = "danger", risk + 1
                txt = txt .. " !"
            end
            water = { text = txt, kind = kind, icon = true }
        end
        d.rows[#d.rows + 1] = {
            plant = p.plant, was = p.was, name = p.name, size = s.n, need = p.need,
            yield = { text = SHORT[p.effect] or p.effect, kind = EFFECT_KIND[p.effect] or "plain" },
            harvest = harvest, water = water,
        }
    end
    if t.needWater > 0 then d.chips[#d.chips + 1] = { text = "Water " .. t.needWater, kind = "warn" } end
    if t.ready > 0 then d.chips[#d.chips + 1] = { text = "Harvest " .. t.ready, kind = "good" } end
    if risk > 0 then d.chips[#d.chips + 1] = { text = risk .. " Drying Out", kind = "danger" } end
    -- 0.11.1: an empty farm says so (the side panel used to stay away entirely).
    if #r.patches == 0 then d.chips = { { text = "No Mounds Yet", kind = "warn" } } end
    if #d.chips == 0 then d.chips[1] = { text = "All Done Today", kind = "good" } end
    -- the tester: say that harvest days are WATERED days.
    d.note = "Harvest days: if watered every day. A missed day adds one."
    if #r.patches == 0 then d.note = "Your patches show here once you build mounds." end
    if anyRange then d.note = d.note .. "\n2-4 days: first mound to whole patch." end
    return d
end

-- Seed inventory page (0.7, control panel). the tester: "track seed
-- inventory, showing how many seeds are needed to fill that plants row".
-- MEASURED (LYFProbe 0.09): carried seeds are Pawn.Inventory.RepItemStacks,
-- ItemStack{Name="<Crop>Seeds", Size=count}; all 9 matched the tester's screenshot.
-- A mound holds SeedStackCount seeds (1 on all 270 of the tester's; the game has 3
-- stack tiers), so replanting a crop takes the sum of its mounds' stacks.
-- `stacks`: { ["CarootSeeds"] = 116, ... }. `discovered`: optional item-name set.
-- Returns rows sorted by crop name: { plant, name, carried, mounds, rows = {sizes},
-- perReplant, replants, short, kind }.
-- `memory` (0.7.1): crop id -> { plant, stack }. An empty (harvested) mound counts
-- toward the crop it last held, so a harvested patch still says what replanting
-- it takes (0.7.0 run: harvested crops showed "not planted"). An empty mound
-- with no memory goes to an "unknown" row.
-- 0.13.4 (tester, 0.13.1 run Q2: spliced seeds dropped on the ground showed nowhere he
-- looked; asked where they belong: "Ground"). Display only: groundAll (On Ground) = plain +
-- spliced on the ground, splicedHeld (Spliced) = carried + stored, so each seed shows in one
-- column. The maths is unchanged: ground/spliced keep feeding To Make and To Splice as before.
function M.seed_rows(r, stacks, discovered, memory, stored, ground)
    stacks, stored, ground = stacks or {}, stored or {}, ground or {}
    local byPlant = {}
    -- 0.9.4 (tester, 0.9.3 run: "What's the empty last crop unknown?"): renamed.
    -- These mounds were already empty when the Almanac started remembering crops.
    local unknown = { plant = nil, name = "Empty, never seen planted", carried = 0, mounds = 0, empty = 0,
        rows = {}, perReplant = 0, unknown = true }
    local function row(e)
        if not byPlant[e] then
            byPlant[e] = { plant = e, name = crops.display(e), carried = stacks[e .. "Seeds"] or 0,
                stored = stored[e .. "Seeds"] or 0, ground = ground[e .. "Seeds"] or 0,
                spliced = M.spliced(e, stacks, stored) + (ground[e .. "Seeds_Refined"] or 0),
                groundAll = (ground[e .. "Seeds"] or 0) + (ground[e .. "Seeds_Refined"] or 0),
                splicedHeld = M.spliced(e, stacks, stored),
                mounds = 0, empty = 0, rows = {}, perReplant = 0 }
        end
        return byPlant[e]
    end
    for _, p in ipairs((r and r.patches) or {}) do
        for _, rw in ipairs(p.rows) do
            local counts = {}
            for _, c in ipairs(rw.crops) do
                local e, stack, empty = c.plant, c.stack, false
                if is_empty(c) then
                    local m = memory and memory[c.id]
                    e, stack, empty = m and m.plant, m and m.stack, true
                end
                if e and crops.CROPS[e] then
                    local x = row(e)
                    x.mounds = x.mounds + 1
                    if empty then x.empty = x.empty + 1 end
                    x.perReplant = x.perReplant + math.max(1, stack or 1)
                    counts[e] = (counts[e] or 0) + 1
                elseif empty then
                    if not c.pot then unknown.field = true end
                    unknown.mounds = unknown.mounds + 1; unknown.empty = unknown.empty + 1
                    unknown.perReplant = unknown.perReplant + 1
                end
            end
            for e, n in pairs(counts) do local x = byPlant[e]; x.rows[#x.rows + 1] = n end
        end
    end
    -- Crops carried, stored or discovered but not planted still get a row.
    for e, c in pairs(crops.CROPS) do
        if not c.noSeed and not byPlant[e] then
            local have = (stacks[e .. "Seeds"] or 0) > 0 or (stored[e .. "Seeds"] or 0) > 0
                or (ground[e .. "Seeds"] or 0) > 0 or (ground[e .. "Seeds_Refined"] or 0) > 0
                or M.spliced(e, stacks, stored) > 0
            local known = discovered and discovered[e .. "Seeds"] == true
            if have or known then row(e) end
        end
    end
    local out = {}
    for _, x in pairs(byPlant) do
        if x.perReplant > 0 then
            -- 0.9.12 (tester: "how many seeds they need to 'make'"): held = carried + storage.
            local held = x.carried + (x.stored or 0) + (x.ground or 0)
            x.replants = math.floor(held / x.perReplant)
            x.short = M.to_fill(x.perReplant, held)
            x.kind = (x.short > 0) and "warn" or "good"
        else
            x.replants, x.short, x.kind = nil, 0, "muted"
        end
        out[#out + 1] = x
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    if unknown.mounds > 0 then
        unknown.replants, unknown.short, unknown.kind = nil, 0, "muted"
        if not unknown.field then unknown.name = "Empty Pot" end   -- 0.13.5: nothing but planter pots
        out[#out + 1] = unknown
    end
    return out
end

-- "3 rows of 10" when every row is the same size, else "3 rows: 10, 10, 9".
function M.rows_text(sizes)
    if #sizes == 0 then return "-" end
    local same = true
    for _, s in ipairs(sizes) do if s ~= sizes[1] then same = false end end
    local n = #sizes
    if same then return n .. (n == 1 and " row of " or " rows of ") .. sizes[1] end
    return n .. " rows: " .. table.concat(sizes, ", ")
end

-- Harvest and water for ONE mound, for the card (tester).
-- Water: watering sets Water = 20 at once (measured), so Water > 0 = watered today.
-- cdd = nights in a row it ended dry.
function M.mound_status(c)
    local planted = c.plant and c.plant ~= "None" and c.plant ~= ""
    local info = planted and crops.CROPS[c.plant] or nil
    if not info then return nil, nil end
    local left = info.mature - (c.tdw or 0)
    local harvest
    if left <= 0 then harvest = { text = "Ready to harvest", kind = "good" }
    else harvest = { text = "Ready in " .. days(left) .. " if watered daily", kind = "plain" } end
    local water
    if (c.water or 0) > 0 then water = { text = "Watered today", kind = "muted" }
    else
        local cdd = c.cdd or 0
        if cdd >= 2 then water = { text = "Needs water - dry " .. cdd .. " nights !", kind = "danger" }
        else water = { text = "Needs water today", kind = "warn" } end
    end
    return harvest, water
end

-- Crops growing right now: { [engine name] = true } (patches with something planted).
-- 0.13.5: planter pots don't count here, in crop_mounds or in detect_mode: one Wheat in a pot
-- is not a Wheat patch.
function M.growing(r)
    local g = {}
    for _, p in ipairs((r and r.patches) or {}) do
        if not p.pot and not p.empty and p.status and p.status.planted > 0 and crops.CROPS[p.plant] then g[p.plant] = true end
    end
    return g
end

-- 0.10.1: mounds the player has per crop: { [engine] = { n = mounds, patches = k } }.
-- A patch counts for the crop growing in it, or (empty) the crop it last grew.
function M.crop_mounds(r)
    local out = {}
    for _, p in ipairs((r and r.patches) or {}) do
        local e = (not p.empty and crops.CROPS[p.plant]) and p.plant or (crops.CROPS[p.was] and p.was) or nil
        if e and not p.pot then
            local n = 0
            for _, rw in ipairs(p.rows or {}) do n = n + #rw.crops end
            local x = out[e] or { n = 0, patches = 0 }
            x.n, x.patches = x.n + n, x.patches + 1
            out[e] = x
        end
    end
    return out
end

-- 0.10.1 (tester: "Can we adjust the mound card to drop off plants that are
-- already planted?"): `growing` = M.growing(r). Same rule as the Layout's Next: a crop
-- growing anywhere drops off; if that empties a list, the list shows them all.
local function drop_growing(list, growing)
    if type(growing) ~= "table" then return list end
    local out = {}
    for _, x in ipairs(list) do if not growing[x.plant] then out[#out + 1] = x end end
    return (#out > 0) and out or list
end

-- 0.12.0 (tester: "point at a patch and see on the mound card what's
-- recommended to plant in that patch next"): `nxt` = the patch's pick from the Layout,
-- { plant, name, effect } (effect: what it gives there when not the goal's), or nil.
-- md.next.text is the line's words after the icon, e.g. "Rabbage" or "Wheat (normal)".
function M.mound_data(c, discovered, growing, nxt)
    local planted = c.plant and c.plant ~= "None" and c.plant ~= ""
    local info = planted and crops.CROPS[c.plant] or nil
    local effect = info and crops.effect(info.type, c.soil) or nil
    local harvest, water = M.mound_status(c)
    return {
        harvest = harvest, water = water,
        plant = planted and c.plant or nil,
        title = planted and crops.display(c.plant) or (c.pot and "Empty Pot" or "Empty Mound"),
        effect = effect and { text = effect, kind = EFFECT_KIND[effect] or "plain" } or nil,
        soil = (crops.SOIL_NAME[c.soil] or "?") .. " soil",
        high = drop_growing(crops.plants_for_soil(c.soil, "High Yield", discovered), growing),     -- { {plant=, name=}, ... }
        mutate = drop_growing(crops.plants_for_soil(c.soil, "Mutated", discovered), growing),
        next = nxt and { plant = nxt.plant, text = nxt.name .. (nxt.effect and (" (" .. nxt.effect .. ")") or "") } or nil,
    }
end

-- RECOMMENDED LAYOUT (0.9.7). the tester: "I think we do 3x3 up until the
-- seed shooter is unlocked... before the seed shooter you're manually planting each
-- plot", then "once the mk1 is unlocked we can go to 25 recommended... keep in mind
-- this is a recommendation there should be no warnings/alerts etc if the user
-- chooses to do something else... this should just be on the tab with the
-- recommend farm layout."
-- Seed Shooter tiers (DT_Modules, build 26813491): SeedShooter0 = Mk. 1 (no
-- lock-on), SeedShooter1..6 = Mk. 2..7 with LockOn.Add 25/50/100/250/500/1500.
-- Above Mk. 1 the size follows that number (the volley's real count on screen is
-- unchecked). Index = the N in SeedShooterN.
M.SHOOTER_SIZE = { [0] = 25, 25, 50, 100, 250, 500, 1500 }
M.HAND_SIZE = 9

-- Highest unlocked Seed Shooter: its N (0 = Mk. 1), or nil for none.
-- `unlocked`: set of module names, e.g. { SeedShooter0 = true }.
function M.shooter_tier(unlocked)
    if not unlocked then return nil end
    local best = nil
    for name in pairs(unlocked) do
        local n = tonumber(tostring(name):match("^SeedShooter(%d+)$"))
        if n and M.SHOOTER_SIZE[n] and (best == nil or n > best) then best = n end
    end
    return best
end

-- 0.12.1 TOOLS BUILT, NOT UNLOCKED (tester, 0.12.0 run Q2: "my seed shooter locks on 25
-- (I'm one upgrade behind)"). MEASURED in his save (World_0 02:37): UnlockedModules has
-- SeedShooter0..2, Hose0..2, Plow0..1; MechModuleInstances (the modules he has built)
-- has SeedShooter1, Hose1, Plow0, Harvester0. `built`: set of module names. Returns
-- { shooter = N or false, hose = N, plow = N, harvester = N } (nil = none built), the
-- highest N of each. Names are matched anywhere in the string, so "SeedShooter1" and an
-- object name holding it both count.
M.HOSE_TEXT = { [0] = "1 mound", "about 3 mounds", "5 mounds", "about 7 mounds", "about 8 mounds", "10 mounds", "20 mounds" }
M.PLOW_WIDE = { [0] = 1, 2, 4 }
M.HARVESTER_WIDE = { [0] = 1, 2, 4 }
function M.built_tools(built)
    if not built then return nil end
    local t = { shooter = false }
    local function best(k, n, tbl)
        if n and tbl[n] and (t[k] == nil or t[k] == false or n > t[k]) then t[k] = n end
    end
    local any = false
    for name in pairs(built) do
        local s = tostring(name)
        local sh, ho = tonumber(s:match("SeedShooter(%d+)")), tonumber(s:match("Hose(%d+)"))
        local pl, ha = tonumber(s:match("Plow(%d+)")), tonumber(s:match("Harvester(%d+)"))
        if sh or ho or pl or ha then any = true end
        best("shooter", sh, M.SHOOTER_SIZE)
        best("hose", ho, M.HOSE_TEXT)
        best("plow", pl, M.PLOW_WIDE)
        best("harvester", ha, M.HARVESTER_WIDE)
    end
    -- A list with no farming tool in it at all is not trusted as the built list (it may
    -- be some other list): nil, and the page falls back to the unlocked tools.
    if not any then return nil end
    return t
end

-- 0.13.0 LOCK-ON (tester, 0.12.1 run: Mk. 2 locks on 25 and a Lock-on Targets chip raises it).
-- MEASURED offline, nothing walked: the game's MechModuleInstance objects (CXX header dump,
-- build 26813491) hold Name and Chips { ChipName, bIsEnabled }; the tester's save
-- lists SeedShooter2 with three LockOnTargets0. Values from DT_Modules (shooter LockOn.Add)
-- and DT_CoreUpgrades (chip LockOn.Add). ASSUMPTION, to confirm on screen: every enabled
-- chip adds its value. `mods`: { { name = "SeedShooter2", chips = { { name, on } } } }.
-- Returns the lock-on count of the best Seed Shooter built, or nil (none, or Mk. 1, which
-- has no lock-on).
M.LOCKON_CHIP = { LockOnTargets0 = 50, LockOnTargets1 = 150, LockOnTargets2 = 300 }
function M.lockon(mods)
    local best, bestN = nil, -1
    for _, m in ipairs(mods or {}) do
        local n = tonumber(tostring(m.name or ""):match("^SeedShooter(%d+)$"))
        if n and M.SHOOTER_SIZE[n] and n > bestN then best, bestN = m, n end
    end
    if not best or bestN < 1 then return nil end
    local total = M.SHOOTER_SIZE[bestN]
    for _, c in ipairs(best.chips or {}) do
        if c.on ~= false then total = total + (M.LOCKON_CHIP[c.name] or 0) end
    end
    return total
end

-- Seeds a mound holds, by Seed Shooter tier (DT_Modules MoundSeedCapacity, build
-- 26813491): Mk. 4 (SeedShooter3) holds 2, Mk. 7 (SeedShooter6) holds 3.
M.SHOOTER_SEEDS = { [0] = 1, 1, 1, 2, 2, 2, 3 }
function M.seeds_per_mound(tier)
    return (tier and M.SHOOTER_SEEDS[tier]) or 1
end

-- GAME STAGE (0.9.13). the tester: "base our patch/plot recommendations on the
-- milestone they're at in the game." The stage is the highest delivery milestone
-- unlocked (14 in the game). Only the unlocked list is read: delivery counts, tiers
-- and research belong to the Delivery Tracker ("Almanac comes first Delivery Tracker
-- is our next full mod not part of this").
-- The farming unlocks per milestone, from DT_DeliveryMilestones x DT_Modules x
-- DT_Upgrades (build 26813491; dev-Agents scratch static-research.md). Hose spread
-- in mounds (150 apart): radius 60 = 1, spread 500 = about 3, 750 = 5, 1000 = about 7,
-- 1250 = about 8, 1500 = 10, 3000 = 20. Milestones 9 and 13 unlock no farming tools.
M.MILESTONE_COUNT = 14
M.MILESTONES = {
    [1]  = { shooter = "one mound at a time", hose = "1 mound", unlocks = { "Seed Shooter Mk. 1", "Hose Mk. 1 (waters 1 mound)", "Sprout Cannon Mk. 1" } },
    [2]  = { plow = 1, unlocks = { "Plow Mk. 1 (1 wide)" } },
    [3]  = { harvester = 1, unlocks = { "Harvester Mk. 1 (1 wide)" } },
    [4]  = { shooter = 25, hose = "about 3 mounds", unlocks = { "Seed Shooter Mk. 2 (lock-on 25)", "Hose Mk. 2 (about 3 mounds)", "Sprout Cannon Mk. 2" } },
    [5]  = { unlocks = { "Seed Extractor II" } },
    [6]  = { shooter = 50, hose = "5 mounds", plow = 2, unlocks = { "Seed Shooter Mk. 3 (lock-on 50)", "Hose Mk. 3 (5 mounds)",
        "Plow Mk. 2 (2 wide)", "Fertilizer Spreader", "Compost Box", "Weather Forecaster" } },
    [7]  = { harvester = 2, unlocks = { "Harvester Mk. 2 (2 wide)", "Silo" } },
    [8]  = { shooter = 100, hose = "about 7 mounds", seeds = 2, unlocks = { "Seed Shooter Mk. 4 (lock-on 100, 2 seeds per mound)",
        "Hose Mk. 4 (about 7 mounds)", "Drone Station", "Water Reservoir" } },
    [10] = { shooter = 250, hose = "about 8 mounds", plow = 4, unlocks = { "Seed Shooter Mk. 5 (lock-on 250)", "Hose Mk. 5 (about 8 mounds)",
        "Plow Mk. 3 (4 wide)", "Seed Extractor III" } },
    [11] = { harvester = 4, unlocks = { "Harvester Mk. 3 (4 wide)", "Drone Station 2", "Fertilizer Spreader Mk. 2" } },
    [12] = { shooter = 500, hose = "10 mounds", unlocks = { "Seed Shooter Mk. 6 (lock-on 500)", "Hose Mk. 6 (10 mounds)", "Auto Water Pump" } },
    [14] = { shooter = 1500, hose = "20 mounds", seeds = 3, unlocks = { "Seed Shooter Mk. 7 (lock-on 1500, 3 seeds per mound)",
        "Hose Mk. 7 (20 mounds)", "Seed Extractor IV", "Drone Station 3" } },
}

-- Highest unlocked milestone from a set of names ({ Milestone4 = true, ... }):
-- its number, 0 for an empty set, nil when the set is nil (couldn't be read).
function M.milestone_num(set)
    if not set then return nil end
    local best = 0
    for name in pairs(set) do
        local n = tonumber(tostring(name):match("^Milestone(%d+)$"))
        if n and n > best then best = n end
    end
    return best
end

local function mounds(n) return n .. (n == 1 and " mound" or " mounds") end

-- The stage lines for the Layout page. `m`: milestone_num(...). Returns
-- { m, head, now, next } (strings; next nil at the last farming milestone).
-- Plain facts from the game's tables; never a warning.
-- 0.12.1: `tools` = built_tools(...) when the built modules were read; the line then
-- names the tools built. Without it the line says what the milestones unlock.
-- 0.12.2: `lockon` = the Seed Shooter's live lock-on count (shooter plus its chips), when
-- read; it replaces the table's number in the line.
function M.stage(m, tools, lockon)
    if m == nil then
        return { head = "Game stage couldn't be read.", now = "", next = nil }
    end
    local t = { shooter = nil, hose = nil, plow = nil, harvester = nil, seeds = 1 }
    if tools then
        if tools.shooter ~= false and tools.shooter ~= nil then
            t.shooter = (tools.shooter == 0) and "one mound at a time" or M.SHOOTER_SIZE[tools.shooter]
            t.seeds = M.seeds_per_mound(tools.shooter)
        end
        t.hose = tools.hose and M.HOSE_TEXT[tools.hose]
        t.plow = tools.plow and M.PLOW_WIDE[tools.plow]
        t.harvester = tools.harvester and M.HARVESTER_WIDE[tools.harvester]
    elseif lockon then
        for i = 1, math.min(m, M.MILESTONE_COUNT) do
            local x = M.MILESTONES[i]
            if x then
                for _, k in ipairs({ "hose", "plow", "harvester", "seeds" }) do
                    if x[k] ~= nil then t[k] = x[k] end
                end
            end
        end
    else
        for i = 1, math.min(m, M.MILESTONE_COUNT) do
            local x = M.MILESTONES[i]
            if x then
                for _, k in ipairs({ "shooter", "hose", "plow", "harvester", "seeds" }) do
                    if x[k] ~= nil then t[k] = x[k] end
                end
            end
        end
    end
    if lockon then t.shooter = lockon end
    local parts = {}
    if t.shooter == nil then parts[#parts + 1] = "no Seed Shooter (plant by hand)"
    elseif type(t.shooter) == "string" then parts[#parts + 1] = "Seed Shooter plants " .. t.shooter
    else parts[#parts + 1] = "Seed Shooter locks on to " .. mounds(t.shooter) end
    parts[#parts + 1] = t.hose and ("hose waters " .. t.hose .. " per spray") or "no hose yet"
    parts[#parts + 1] = t.plow and ("plow " .. t.plow .. " wide") or "no plow yet"
    parts[#parts + 1] = t.harvester and ("harvester " .. t.harvester .. " wide") or "no harvester yet"
    parts[#parts + 1] = (t.seeds == 1) and "1 seed per mound" or ("up to " .. t.seeds .. " seeds per mound")
    local d = {
        m = m,
        head = (m == 0) and ("No milestone reached yet (" .. M.MILESTONE_COUNT .. " in all).")
            or ("Milestone " .. m .. " of " .. M.MILESTONE_COUNT .. "."),
        now = ((tools or lockon) and "Your farming tools: " or "Farming tools unlocked: ") .. table.concat(parts, ", ") .. ".",
    }
    for i = m + 1, M.MILESTONE_COUNT do
        local x = M.MILESTONES[i]
        if x then
            d.next = "Next farming change: Milestone " .. i .. ": " .. table.concat(x.unlocks, ", ") .. "."
            break
        end
    end
    return d
end

-- The recommended plan (tester, with a sketch of two layouts):
--   "patches": "one patch of whatever size for each seed they've unlocked".
--   "field":   touching blocks sized from the seeds held: "if they have enough seeds
--              for 30 plants we recommend 25 ... if they have 14 we say 14 recommend
--              25"; capped "at whatever the field plots are capped at".
-- `have`: { ["<Crop>Seeds"] = carried + stored }. `spm`: seeds per mound (0.9.13:
-- seeds_per_mound(tier); 1 until Seed Shooter Mk. 4), so a field block is the seeds
-- held divided by it.
-- Sorted by soil type (Nitrogenic, Phosphoric, Potassic) so High Yield partners sit
-- next to each other, then by name.
-- 0.10.1 PATCHES COUNT THE FARM (tester, 0.10.0 run Q1: "I have a patch of Caroot full 30
-- so it shouldn't be recommending more ... anything number based should go off the math
-- of their actual mound count"). Patches mode: each crop's number is the mounds the
-- player has for it now (`byCrop`, from M.crop_mounds); a crop with no patch shows the
-- stage's recommended size. Field mode keeps the seeds-held rule above.
-- (0.10.0 counted seeds held in Patches mode too; withdrawn.)
function M.plan(mode, size, discovered, have, spm, byCrop)
    have, spm, byCrop = have or {}, math.max(1, spm or 1), byCrop or {}
    local out = {}
    for e, c in pairs(crops.CROPS) do
        if not c.noSeed then
            local known = (discovered == nil) or discovered[e .. "Seeds"] == true
            if mode == "field" then
                local n = math.floor((have[e .. "Seeds"] or 0) / spm)
                if n > 0 then
                    out[#out + 1] = { plant = e, name = c.name, type = c.type, size = math.min(n, size), have = n,
                        text = (n >= size) and tostring(size) or (n .. " (" .. size .. " recommended)") }
                end
            elseif known then
                local m = byCrop[e]
                local text
                if m and m.n > 0 then
                    text = tostring(m.n) .. ((m.patches > 1) and (" in " .. m.patches .. " patches") or "")
                else
                    text = "no patch yet (" .. size .. " recommended)"
                end
                out[#out + 1] = { plant = e, name = c.name, type = c.type, size = m and m.n or 0, text = text }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.type ~= b.type then return a.type < b.type end
        return a.name < b.name
    end)
    return out
end

-- `tier`: shooter_tier(...), false = no shooter, nil = couldn't be read.
-- `ms` (0.9.13): milestone_num(...), nil = couldn't be read; gives d.stage.
-- `mode`: "patches" (default) or "field". `have`: see M.plan.
-- Returns { size, mode, headline, plan, map = {x0,x1,y0,y1} or nil,
--   rows = { {n, plant, name, mounds, pts, cx, cy, next = {{plant,name}...}, nextText} } }.
-- Plain text only: a patch of another size is the player's choice, never flagged.
-- 0.9.9 (tester, 0.9.8 run Q3: "Can the mod just detect if the player is using
-- Patches or Fields?"). A patch "touches" another when any two of their mounds are
-- closer than the link distance (patches are split by crop, so touching patches
-- grow different crops). "field" when more than half the patches touch another,
-- else "patches": one split patch (the tester's 0.9.8 run: Cloudbud 4 + Caroot 26 in
-- one bed) doesn't turn a farm of separate patches into a field. nil = no farm.
function M.detect_mode(r)
    local pts, np = {}, 0
    for i, p in ipairs((r and r.patches) or {}) do
        if not p.pot then np = np + 1 end
        for _, rw in ipairs(p.pot and {} or p.rows) do
            for _, c in ipairs(rw.crops) do if c.x and c.y then pts[#pts + 1] = { i = i, x = c.x, y = c.y } end end
        end
    end
    if #pts == 0 then return nil end
    local l2, touch, n = LINK * LINK, {}, 0
    for a = 1, #pts do
        for b = a + 1, #pts do
            local A, B = pts[a], pts[b]
            if A.i ~= B.i and dist2(A, B) < l2 then
                if not touch[A.i] then touch[A.i] = true; n = n + 1 end
                if not touch[B.i] then touch[B.i] = true; n = n + 1 end
            end
        end
    end
    return (n * 2 > np) and "field" or "patches"
end

-- 0.12.0 PLANTING OPTIONS: the pick for one patch (see M.layout). Pure, for tests.
--   soil: the soil the patch will have (0-2, or nil unread); goal "yield" | "mutate".
--   last: { [engine] = day last seen growing } (nil = none known); today: game day.
--   growing: set of crops growing now; taken: overdue crops already given to a patch.
-- Returns { plant, name, overdue } and the effect it gives there, or nil.
-- Overdue (farmsim's "not planted for 10 days", scaled by the world's growth speed):
-- planted day = the last day seen growing less its growth days, so a crop is overdue
-- when today - last >= G - its days. A crop never seen growing is overdue at once.
function M.overdue_days()
    local m, b = 0, 0
    for _, c in pairs(crops.CROPS) do if not c.noSeed then m, b = m + c.mature, b + (c.base or c.mature) end end
    return math.max(1, math.floor(10 * ((b > 0) and (m / b) or 1) + 0.5))
end
-- 0.12.2 DELIVERY CANNON CROP NEEDS (tester, 0.12.1 run Q4: "add in a focus for deliveries,
-- that way it gives mutated high yield etc. when we need those types"). `states`: the live
-- ResourceStates as { { key = GroupKey, tier = Tier } }; MEASURED (0.12.1 run, two Amber
-- deliveries): Tier = deliveries done, so the waiting delivery is Tier + 1. `have`: items
-- carried + stored. Returns { [engine] = { plant, name, n, normal, mutated } } with what is
-- still short after `have` (Contributed toward a part-filled delivery is not counted: its
-- shape is unmeasured), and a sorted list of the same; nil when states is nil.
-- 0.13.0 (tester): crops already put in come off too. `st.contributed` =
-- { [item] = amount } from the state's Contributed { Resource, Amount } (CXX header dump;
-- the 0.12.5 log saw 3 entries on Chromaize). ASSUMPTION, logged live to confirm: Resource
-- uses the delivery row's item names ("Wheat", "Wheat_Rare").
function M.delivery_needs(states, have)
    if not states then return nil end
    have = have or {}
    local by, list = {}, {}
    for _, st in ipairs(states) do
        local rows = deliveries.GROUPS[st.key]
        local n = (tonumber(st.tier) or 0) + 1
        local row = rows and rows[n]
        local put = st.contributed or {}
        if row then
            local e, norm, mut = nil, 0, 0
            for _, it in ipairs(row) do
                local item, amt = it[1], it[2]
                local left = math.max(0, amt - (put[item] or 0) - (have[item] or 0))
                local base = item:match("^(.-)_Rare$")
                if base then e = base; mut = left
                else e = e or item; norm = left end
            end
            local c = e and crops.CROPS[e]
            if c and (norm > 0 or mut > 0) then
                by[e] = { plant = e, name = c.name, n = n, normal = norm, mutated = mut }
                list[#list + 1] = by[e]
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return by, list
end

-- 0.12.2: the pick for goal "deliver". Among the crops the Cannon still needs: one this
-- soil mutates while Mutated is short, else one this soil gives High Yield while the plain
-- crop is short, else any needed crop; the most still needed first.
-- 0.12.4 (tester, 0.12.3 run: "the delivery is calling for two fields of Chromaize and Caroot
-- but I don't have enough seeds to fill two fields"): ONE patch per needed crop. A crop
-- another patch already took for the delivery, or one growing now, is skipped; with none
-- left for this soil the patch gets the High Yield pick. ASSUMPTION, not measured: one patch
-- per crop is enough per round (yields aren't modelled; later harvests make up the rest).
local function pick_for_delivery(soil, discovered, needs, dtaken, growing)
    for _, step in ipairs({ { "Mutated", "mutated" }, { "High Yield", "normal" }, { "Normal", "any" } }) do
        local best, bestN = nil, -1
        for _, c in ipairs(crops.plants_for_soil(soil, step[1], discovered)) do
            local nd = needs[c.plant]
            local amt = nd and ((step[2] == "any") and (nd.normal + nd.mutated) or nd[step[2]]) or 0
            if amt > 0 and not dtaken[c.plant] and not growing[c.plant] then
                if best == nil or amt > bestN or (amt == bestN and c.name < best.name) then
                    best, bestN = c, amt
                end
            end
        end
        if best then return { plant = best.plant, name = best.name, overdue = false, delivery = true }, step[1] end
    end
    return nil
end

-- 0.12.5 (tester, 0.12.4 run: leftover patches repeated Rabbage and Polyberry three times
-- each): `avoid` = crops growing now or already picked for another patch. In Deliveries,
-- a patch with no delivery pick first tries the goal order without those crops (another
-- effect if need be); only when the soil allows nothing else does a crop repeat.
local function pick_plain(soil, goal, discovered, last, today, growing, taken, avoid)
    local G = M.overdue_days()
    local order = (goal == "mutate") and { "Mutated", "High Yield", "Normal" } or { "High Yield", "Mutated", "Normal" }
    for _, want in ipairs(order) do
        local cands = crops.plants_for_soil(soil, want, discovered)
        if avoid then
            local keep = {}
            for _, c in ipairs(cands) do if not avoid[c.plant] then keep[#keep + 1] = c end end
            cands = keep
        end
        if #cands > 0 then
            local over, fast = nil, nil
            for _, c in ipairs(cands) do
                local info = crops.CROPS[c.plant]
                local seen = last and last[c.plant]
                local due = not growing[c.plant] and not taken[c.plant]
                    and (seen == nil or today == nil or (today - seen) >= G - info.mature)
                if due then
                    local w = seen or -math.huge
                    if over == nil or w < over.w or (w == over.w and c.name < over.c.name) then over = { c = c, w = w } end
                end
                if fast == nil or info.mature < crops.CROPS[fast.plant].mature
                    or (info.mature == crops.CROPS[fast.plant].mature and c.name < fast.name) then fast = c end
            end
            local c = over and over.c or fast
            return { plant = c.plant, name = c.name, overdue = over ~= nil }, want
        end
    end
    return nil
end

-- 0.13.0 (tester: build the 0.12.5 run's refinement): `avoidPicked` = crops already
-- picked for another patch. When every crop the soil allows is growing or picked, a crop
-- that is growing but not yet picked comes before a repeat of one already picked.
function M.pick_next(soil, goal, discovered, last, today, growing, taken, needs, dtaken, avoid, avoidPicked)
    if soil == nil then return nil end
    growing, taken = growing or {}, taken or {}
    if goal == "deliver" then
        if needs then
            local b, eff = pick_for_delivery(soil, discovered, needs, dtaken or {}, growing)
            if b then return b, eff end
        end
        for _, av in ipairs({ avoid or false, avoidPicked or false }) do
            if av then
                local b, eff = pick_plain(soil, "yield", discovered, last, today, growing, taken, av)
                if b then return b, eff end
            end
        end
        goal = "yield"
    end
    return pick_plain(soil, goal, discovered, last, today, growing, taken, nil)
end

-- Crops growing now are seen today: last[e] = today. Returns true if anything changed.
function M.note_growing(last, r)
    if not (last and r and r.day) then return false end
    local changed = false
    for e in pairs(M.growing(r)) do
        if last[e] ~= r.day then last[e] = r.day; changed = true end
    end
    return changed
end

-- 0.10.0 `opts` (the plot split, the tester): { goal = "yield" | "mutate" }.
--   goal: "Max Yield with an option for mutations" (tester): each patch's
--         next crop is the one that gives that effect on its soil.
-- 0.10.1: the player-set patch size is gone (tester, 0.10.0 run: "drop the number
-- options beside recommended ... The recommended should just be 'Hey you're at this
-- stage we recommend you have this many plots'"). The headline states it; that's all.
-- Each patch gets ONE next crop (d.rows[i].next[1]); see PLANTING OPTIONS below.
-- 0.12.0 opts also: last = { [engine] = game day the crop was last seen growing }
-- (M.note_growing), today = the game day. d.unplaced lists unlocked crops no patch takes.
-- d.patches / d.start: the recommended number of patches and the crops to start them
-- with (tester: "X patches of X mounds tell the user what to plant in each
-- patch on creation, and then tell them what to plant going forward").
function M.layout(r, tier, discovered, mode, have, ms, opts)
    opts = opts or {}
    local goal = (opts.goal == "mutate" or opts.goal == "deliver") and opts.goal or "yield"
    local want = (goal == "mutate") and "Mutated" or "High Yield"
    local choice = (mode == "field" or mode == "patches") and mode or "auto"
    local detected = M.detect_mode(r)
    if choice == "auto" then mode = detected or "patches" else mode = choice end
    -- 0.12.1: opts.tools = built_tools(...) when the built modules were read. Then the
    -- Seed Shooter (and `tier`) is the one built, not the best one unlocked.
    local tools = opts.tools
    if tools then tier = tools.shooter end
    local d = { rows = {}, mode = mode, choice = choice, detected = detected, stage = M.stage(ms, tools, opts.lockon),
        goal = goal, want = want, built = tools and true or false }
    if tier == nil then
        d.size = M.HAND_SIZE
        d.headline = "Your Seed Shooter couldn't be read. Recommended patch: 9 mounds (3x3)."
    elseif tier == false then
        d.size = M.HAND_SIZE
        d.headline = "No Seed Shooter yet: you plant each mound by hand. Recommended patch: 9 mounds (3x3)."
    elseif tools then
        d.size = M.SHOOTER_SIZE[tier]
        d.headline = "Your Seed Shooter: Mk. " .. (tier + 1) .. ". Recommended patch: " .. d.size .. " mounds."
    else
        d.size = M.SHOOTER_SIZE[tier]
        d.headline = "Seed Shooter Mk. " .. (tier + 1) .. " unlocked. Recommended patch: " .. d.size .. " mounds."
    end
    -- 0.13.0 UNPARKED: opts.lockon = M.lockon(...) from the MechModuleInstance read (named,
    -- offline-measured properties; see main.lua). Parked 0.12.3-0.12.5 after the live scout
    -- crashed the game. The headline goes back to copy review with this build. Never a property walk.
    -- 0.12.2 (tester, 0.12.1 run: Mk. 2 locks on 25, and a Lock-on Targets chip raises it):
    -- the live lock-on count, when read, is the patch size. It counts the shooter you have
    -- and its chips.
    local lockon = tonumber(opts.lockon)
    if lockon and lockon > 0 then
        d.size = math.floor(lockon + 0.5)
        d.headline = "Your Seed Shooter locks on to " .. d.size .. " mounds. Recommended patch: " .. d.size .. " mounds."
        d.lockon = d.size
    end
    if choice == "auto" and detected then
        d.headline = d.headline .. ((detected == "field") and " Your farm looks like one field." or " Your farm looks like separate patches.")
    end
    -- 0.9.9 (tester, 0.9.8 run: "as we plant the 'Plant this or that' option goes away
    -- and just say the one that isn't planted"): crops growing right now.
    local growing = M.growing(r)
    -- farmsim (results-, 9 crops): 3 patches 0.69 items per mound a day, 6 0.91,
    -- 9 1.00, 18 1.08. One patch per crop found, never fewer than 3.
    local found = {}
    for e, c in pairs(crops.CROPS) do
        if not c.noSeed and ((discovered == nil) or discovered[e .. "Seeds"] == true) then found[#found + 1] = c.name end
    end
    table.sort(found)
    d.patches = math.max(3, #found)
    d.start = found
    if #found > 0 then
        -- copy review (approved for the 0.12.0 run).
        if #found >= d.patches then
            d.patchesText = "Recommended: " .. d.patches .. " patches of " .. d.size .. " mounds. Start one with each crop"
                .. " you've found: " .. table.concat(found, ", ") .. ". After that, plant each patch's Next below."
        else
            d.patchesText = "Recommended: " .. d.patches .. " patches of " .. d.size .. " mounds. Start them with the "
                .. ((#found == 1) and "crop" or "crops") .. " you've found: " .. table.concat(found, ", ") .. ". After that, plant each patch's Next below."
        end
    end
    d.plan = M.plan(mode, d.size, discovered, have, M.seeds_per_mound(tier or nil), M.crop_mounds(r))
    local map = nil
    for i, p in ipairs((r and r.patches) or {}) do
        local n = 0
        for _, rw in ipairs(p.rows) do n = n + #rw.crops end
        -- Next crop for High Yield. A grown crop turns its mound to the crop's own
        -- type (the game's tooltip: "When Grown: ... Mound -> {NewMoundType}"), so
        -- a planted patch is judged on that soil; an empty one on its soil now.
        local info = crops.CROPS[p.plant]
        local soil = info and info.type or p.soil
        local shown = p.plant
        if p.empty then shown = p.was end
        -- "a line for recommended next in x days (Days until Harvest)": the days until
        -- the whole patch is ready, if watered every day; empty or all ready = now.
        local s = p.status
        local wait = 0
        if s and s.planted > 0 and s.ready < s.planted and s.maxLeft > 0 then wait = s.maxLeft end
        -- 0.9.8 (tester: a field "could be anything that someone in game builds"): the
        -- drawing is every mound at its own place, so any shape shows as built.
        local pts = {}
        -- 0.13.5: a pot far from the fields would shrink them, so pots aren't drawn.
        for _, rw in ipairs(p.pot and {} or p.rows) do
            for _, c in ipairs(rw.crops) do
                if c.x and c.y then
                    pts[#pts + 1] = { x = c.x, y = c.y }
                    map = map or { x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge }
                    map.x0, map.x1 = math.min(map.x0, c.x), math.max(map.x1, c.x)
                    map.y0, map.y1 = math.min(map.y0, c.y), math.max(map.y1, c.y)
                end
            end
        end
        -- 0.9.9 (tester: "The Icons should also update to the 'next crop' after
        -- harvest"): an empty patch is drawn with the crop to plant next.
        d.rows[#d.rows + 1] = { n = i, plant = shown, name = p.name, mounds = n, pts = pts,
            cx = not p.pot and p.cx or nil, cy = not p.pot and p.cy or nil, pot = p.pot, next = {}, wait = wait, idle = (p.empty or (s and s.planted == 0)) and true or false,
            soil = soil }
    end
    d.map = map
    -- 0.12.0 PLANTING OPTIONS (tester: "New Planting Options this time backed by
    -- research"; _devtools/farmsim, results-: this way won in 35,985 of 36,000
    -- simulated farms with 2 or more patches, and never left a crop out). For each patch:
    -- the crops whose type gives the goal's effect on the soil the patch will have. Among
    -- them, one that is overdue (not planted for about 10 days at default growth speed)
    -- goes first, longest wait first, and only to one patch, the one free soonest; else
    -- the quickest-growing. Two patches may grow the same crop. No crop of that type
    -- found yet: the other bonus, else any crop, labelled with what it gives there.
    local order = {}
    for i = 1, #d.rows do order[i] = i end
    table.sort(order, function(a, b)
        -- 0.13.5: pots pick last, so one mound never takes a crop a field should get.
        local pa, pb = d.rows[a].pot == true, d.rows[b].pot == true
        if pa ~= pb then return pb end
        if d.rows[a].wait ~= d.rows[b].wait then return d.rows[a].wait < d.rows[b].wait end
        return a < b
    end)
    -- 0.12.2 goal "deliver": the Cannon's open crop needs (M.delivery_needs).
    local needs, needList = opts.needs, opts.needList
    local taken, picked, dtaken = {}, {}, {}
    for _, i in ipairs(order) do
        local x = d.rows[i]
        local avoid, avoidPicked = nil, nil
        if goal == "deliver" then   -- 0.12.5: crops growing now or picked by an earlier patch
            avoid, avoidPicked = {}, {}
            for e in pairs(growing) do avoid[e] = true end
            for e in pairs(picked) do avoid[e] = true; avoidPicked[e] = true end
        end
        local best, eff = M.pick_next(x.soil, goal, discovered, opts.last, opts.today, growing, taken, needs, dtaken,
            avoid, avoidPicked)
        if best then
            if best.delivery then dtaken[best.plant] = true end
            if best.overdue then taken[best.plant] = true end
            picked[best.plant] = true
            x.pick = best.plant
            x.next = { best }
            if eff ~= want then
                x.spare = true
                best.effect = (eff == "Mutated") and "mutated" or ((eff == "High Yield") and "high yield"
                    or ((eff == "Normal") and "normal" or nil))   -- soil unread: no label
            end
        else
            x.next, x.anyCrop = {}, true
        end
    end
    for _, i in ipairs(order) do
        local x = d.rows[i]
        local when = (x.wait > 0) and (" in " .. days(x.wait)) or " now"
        if x.spare then
            x.nextText = "Next: " .. x.next[1].name .. when .. (x.next[1].effect and (" (" .. x.next[1].effect .. ")") or "")
        elseif x.anyCrop then
            x.nextText = "Next: any crop" .. when
        else
            x.nextText = "Next: " .. x.next[1].name .. when
        end
        x.mapPlant = (x.idle and x.next[1]) and x.next[1].plant or x.plant
    end
    taken = picked
    if goal == "deliver" then
        if not needs then
            d.deliverText = "The Delivery Cannon couldn't be read yet, so patches are planned for High Yield."
        elseif #(needList or {}) == 0 then
            d.deliverText = "You already have every crop the Delivery Cannon's next delivery needs, so patches are planned for High Yield."
        else
            -- copy review: the game's own item names ("Wheat (Mutated)", DT_Items); no 0
            -- entries; the last sentence stays until part-delivered crops are measured.
            -- 0.13.0: part-delivered crops are taken off now (text to copy review).
            -- 1.0.0 (the tester: "put it in a table with icons"): a table, one row per crop,
            -- Normal and Mutated counts ("-" for none); the sentence above it introduces it.
            d.deliverText = "For the Delivery Cannon's next delivery, less what you've put in, carry and store:"
            d.deliverRows = {}
            for _, nd in ipairs(needList) do
                d.deliverRows[#d.deliverRows + 1] = { plant = nd.plant, name = nd.name, normal = nd.normal, mutated = nd.mutated }
            end
        end
    end
    -- Unlocked crops with no patch: not growing and not picked by any patch.
    if #d.rows > 0 then
        local un = {}
        for e, c in pairs(crops.CROPS) do
            local known = (discovered == nil) or discovered[e .. "Seeds"] == true
            if known and not c.noSeed and not growing[e] and not taken[e] then un[#un + 1] = c.name end
        end
        table.sort(un)
        if #un > 0 then
            d.unplaced = "Not planned for any patch yet: " .. table.concat(un, ", ")
                .. ". Start a new patch to grow " .. ((#un == 1) and "it" or "them") .. "."
        end
    end
    -- 0.13.4 (tester: "hey you've got an extra mound away from your other mounds, was this
    -- intentional?" kinda deal (copy review words it.)"). copy review's wording.
    local lone = r and r.lone or 0
    if lone == 1 then
        d.lone = "1 mound sits on its own, away from your other mounds. Meant to put it there?"
    elseif lone > 1 then
        d.lone = lone .. " mounds sit on their own, away from your other mounds. Meant to put them there?"
    end
    return d
end

-- 0.12.0: mound id -> its patch's pick ({ plant, name, effect }), for the mound card.
-- `r`: analyse(); `d`: layout(r, ...), rows in r.patches order.
function M.picks_by_mound(r, d)
    local out = {}
    for i, p in ipairs((r and r.patches) or {}) do
        local x = d and d.rows and d.rows[i]
        local nx = x and x.pick and x.next and x.next[1]
        if nx then
            for _, rw in ipairs(p.rows or {}) do
                for _, c in ipairs(rw.crops) do if c.id then out[c.id] = nx end end
            end
        end
    end
    return out
end

-- SEEDS NEEDED (0.11.0). the tester: a list under the side panel, "each seed
-- current in inventory, storage, and needed"; needed = "How many seeds they need from
-- the seed extractor in order to replant"; and "it shouldn't be based off what's
-- selected since a user can go over/under what's selected. It needs to be based on
-- actual mounds/previous planted." So each patch asks for ITS next crop (layout's
-- pick) times its real mounds' seeds (p.need: a mound's stack now, or the stack it
-- last grew with), never the recommended size. A patch with no single next crop
-- (every option already taken) asks for nothing and is counted in `unpicked`.
-- `r`: analyse(); `d`: layout(r, ...), whose rows are r.patches in the same order.
-- Returns { rows = { {plant, name, carried, stored, need, extract} } sorted by name,
--   unpicked = n }. extract = need - carried - stored, never below 0.
-- 0.11.9 (tester: spliced seeds get their "Own column"): <Crop>Seeds_Refined,
-- carried + stored. Shown apart and never counted toward To Fill / To Make / Needed.
function M.spliced(e, stacks, stored)
    local k = e .. "Seeds_Refined"
    return ((stacks and stacks[k]) or 0) + ((stored and stored[k]) or 0)
end

-- 0.11.10 (tester: "recommend spliced seeds where we would recommend normal
-- seeds but never force it", and "a spliced seeds needed column as well, to give them an
-- option"): a spliced seed makes its crop Mutated at planting, so it adds something only
-- where the patch's soil would not make that crop Mutated anyway (High Yield or Normal).
-- splicedNeed = those patches' seeds; splice = splicedNeed less the spliced seeds held.
-- An unread soil ("?") counts for nothing. Never part of need / extract.
function M.splice_fits(plant, soil)
    local info = crops.CROPS[plant]
    local eff = info and crops.effect(info.type, soil)
    return eff == "High Yield" or eff == "Normal"
end

-- 0.12.0 (tester: "have the seeds to replant deduct once they're in the
-- machine, and then if they get canceled go back up"): `coming` = { ["<Crop>Seeds"] = n },
-- seeds queued in or waiting in the Seed Extractors. They count toward To Make (extract)
-- like seeds held; a cancelled recipe leaves the queue, so they come back off. items =
-- crop items to put in for the rest, 2 seeds each (DT_SeedMaker*Recipes).
-- 0.12.1 (tester, 0.12.0 run Q4: "add a column for Being Spliced too"): coming also holds
-- ["<Crop>Seeds_Refined"] = spliced seeds queued or waiting in the Seed Splicers; they
-- show as `splicing` and count toward To Splice the way Extracting counts toward To Make.
-- 0.13.0 (tester): `ground` = { ["<Crop>Seeds"] = n } dropped on the ground
-- (Pickup actors' ItemStacks, CXX header dump). Counted as held, its own column.
function M.seeds_needed(r, d, stacks, stored, coming, ground)
    stacks, stored, coming, ground = stacks or {}, stored or {}, coming or {}, ground or {}
    local need, sneed, unpicked = {}, {}, 0
    for i, p in ipairs((r and r.patches) or {}) do
        local x = d and d.rows and d.rows[i]
        if x and x.pick then
            need[x.pick] = (need[x.pick] or 0) + (p.need or 0)
            if M.splice_fits(x.pick, x.soil) then sneed[x.pick] = (sneed[x.pick] or 0) + (p.need or 0) end
        else
            unpicked = unpicked + 1
        end
    end
    local rows = {}
    for e, n in pairs(need) do
        if n > 0 then
            local k = e .. "Seeds"
            local carried, st, cm, gr = stacks[k] or 0, stored[k] or 0, coming[k] or 0, ground[k] or 0
            local sp, sn = M.spliced(e, stacks, stored) + (ground[e .. "Seeds_Refined"] or 0), sneed[e] or 0
            local sg = coming[e .. "Seeds_Refined"] or 0
            local ex = M.to_fill(n, carried + st + cm + gr)
            rows[#rows + 1] = { plant = e, name = crops.display(e), carried = carried, stored = st, ground = gr,
                groundAll = gr + (ground[e .. "Seeds_Refined"] or 0), splicedHeld = M.spliced(e, stacks, stored),
                coming = cm, spliced = sp, splicing = sg, need = n, extract = ex, items = math.ceil(ex / 2),
                splicedNeed = sn, splice = M.to_fill(sn, sp + sg) }
        end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    return { rows = rows, unpicked = unpicked }
end

-- 0.13.5 (tester, "this is the way"; 0.13.4 run Q5: the side panel covered the
-- game's tool box): the side panel lists only the seeds still to make or splice. The Seeds
-- tab keeps every crop. Returns the rows to show.
function M.still_needed(sn)
    local out = {}
    for _, x in ipairs((sn and sn.rows) or {}) do
        if (x.extract or 0) > 0 or (x.splice or 0) > 0 then out[#out + 1] = x end
    end
    return out
end

-- 0.11.10 (tester, after the 0.11.9 run's "Math isn't lining up across the
-- app": option b, "Yes, b"): the Seeds tab counts what the side panel counts, the seeds
-- for each crop's NEXT patches as the Layout tab picks them, not a replant of the crop
-- each patch grew last. `rows`: seed_rows(...) (its Mounds stay what is in the ground);
-- `sn`: seeds_needed(...). A crop no patch is picked for shows "-". Changes rows in place.
function M.plan_rows(rows, sn)
    local by = {}
    for _, s in ipairs((sn and sn.rows) or {}) do by[s.plant] = s end
    local seen = {}
    for _, x in ipairs(rows) do
        if not x.unknown and x.plant then
            seen[x.plant] = true
            local s = by[x.plant]
            x.perReplant = s and s.need or 0
            x.splicedNeed, x.splice = s and s.splicedNeed or 0, s and s.splice or 0
            x.coming, x.items = s and s.coming or 0, s and s.items or 0
            x.splicing = s and s.splicing or 0
            if s then
                x.ground, x.spliced = s.ground or x.ground, s.spliced
                x.groundAll, x.splicedHeld = s.groundAll or x.groundAll, s.splicedHeld or x.splicedHeld
            end
            if x.perReplant > 0 then
                local held = x.carried + (x.stored or 0) + x.coming + (x.ground or 0)
                x.replants = math.floor(held / x.perReplant)
                x.short = M.to_fill(x.perReplant, held)
                x.kind = (x.short > 0) and "warn" or "good"
            else
                x.replants, x.short, x.kind = nil, 0, "muted"
            end
        end
    end
    -- A picked crop with no row yet (not carried, stored, planted or known): add one.
    local extra = {}
    for e, s in pairs(by) do
        if not seen[e] then
            local held = s.carried + s.stored + s.coming + (s.ground or 0)
            extra[#extra + 1] = { plant = e, name = s.name, carried = s.carried, stored = s.stored, ground = s.ground,
                groundAll = s.groundAll, splicedHeld = s.splicedHeld, coming = s.coming, items = s.items, spliced = s.spliced, splicing = s.splicing, mounds = 0, empty = 0, rows = {}, perReplant = s.need,
                splicedNeed = s.splicedNeed, splice = s.splice, replants = math.floor(held / s.need),
                short = s.extract, kind = (s.extract > 0) and "warn" or "good" }
        end
    end
    if #extra > 0 then
        local unknown = (rows[#rows] and rows[#rows].unknown) and table.remove(rows) or nil
        for _, x in ipairs(extra) do rows[#rows + 1] = x end
        table.sort(rows, function(a, b) return a.name < b.name end)
        if unknown then rows[#rows + 1] = unknown end
    end
    return rows
end

-- Fit the farm into a W x H drawing. Returns { dots = { {n, x, y, s} }, marks =
-- { {n, x, y} } }: a square of side s at (x, y) top-left per mound, and each
-- patch's centre (where its icon and number go). Pure, for tests.
-- 0.9.9 (tester, 0.9.8 run Q1: "mirrored, the squares are also off angle"):
--   - Seen from above, Unreal's X runs up the screen and Y to the right
--     (screen x = Y, screen y = -X). 0.9.8 drew X across, which is a mirror image.
--   - Then the farm is turned by its own grid angle (snapped to the nearest
--     quarter turn) so its rows sit straight.
-- 0.9.10 (tester, 0.9.9 run Q2: "Closer but the plots are still angled"): the tilt
-- came from grid_axis, which votes in 5-degree steps and so can leave up to 2.5
-- degrees. Here every mound's nearest-neighbour direction is averaged exactly: the
-- angle times 4 makes the grid's two directions (and their reverses) agree.
local function grid_tilt(pts)
    local sx, sy = 0, 0
    for _, a in ipairs(pts) do
        local nb, nd = nil, math.huge
        for _, b in ipairs(pts) do
            if a ~= b then local dd = dist2(a, b); if dd < nd then nd, nb = dd, b end end
        end
        if nb and nd < (TILE * 1.45) ^ 2 then
            local ang = math.atan(nb.y - a.y, nb.x - a.x)
            sx, sy = sx + math.cos(4 * ang), sy + math.sin(4 * ang)
        end
    end
    if sx == 0 and sy == 0 then return 0 end
    return math.atan(sy, sx) / 4            -- -45..45 degrees
end
M._grid_tilt = grid_tilt

-- 0.11.3 (0.11.2 run: Haven's 648 mounds drew only the first 500 squares, so patches
-- 8 and 9 showed their icons and nothing else): `budget` = the squares the menu has.
-- Past it, mounds are binned g x g on the farm's own grid (g the smallest that fits),
-- each square drawn at the middle of its mounds and coloured by the patch most of them
-- belong to. out.per = the most mounds one square can hold (1 = one per mound).
function M.map_draw(d, W, H, budget)
    local out = { dots = {}, marks = {}, per = 1 }
    if not (d and d.map) then return out end
    local all = {}
    for _, x in ipairs(d.rows) do for _, q in ipairs(x.pts or {}) do all[#all + 1] = q end end
    if #all == 0 then return out end
    local a = grid_tilt(all)
    local ca, sa = math.cos(-a), math.sin(-a)
    local function tf(x, y)
        local rx, ry = x * ca - y * sa, x * sa + y * ca          -- undo the tilt
        return ry, -rx                                         -- top-down screen axes
    end
    local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
    for _, q in ipairs(all) do
        local sx, sy = tf(q.x, q.y)
        x0, x1, y0, y1 = math.min(x0, sx), math.max(x1, sx), math.min(y0, sy), math.max(y1, sy)
    end
    local spanX, spanY = (x1 - x0) + TILE, (y1 - y0) + TILE
    local k = math.min(W / spanX, H / spanY)
    local offX, offY = (W - spanX * k) / 2 + TILE / 2 * k, (H - spanY * k) / 2 + TILE / 2 * k
    local side = math.max(2, TILE * k * 0.8)
    -- 0.9.10 (tester, 0.9.9 run: "put buttons in to flip 'mirror' the layout ... someone
    -- who builds their house on the other side of the field"; then "flip buttons
    -- work"): d.flipX mirrors left-right, d.flipY top-bottom; both = turned 180.
    local function fx(px) return d.flipX and (W - px) or px end
    local function fy(py) return d.flipY and (H - py) or py end
    local g = 1
    if budget and #all > budget then
        g = math.ceil(math.sqrt(#all / budget))
        while true do
            local seen, count = {}, 0
            for _, q in ipairs(all) do
                local sx, sy = tf(q.x, q.y)
                local key = math.floor(math.floor((sx - x0) / TILE + 0.5) / g) .. ","
                    .. math.floor(math.floor((sy - y0) / TILE + 0.5) / g)
                if not seen[key] then seen[key] = true; count = count + 1 end
            end
            if count <= budget then break end
            g = g + 1
        end
    end
    if g == 1 then
        for _, x in ipairs(d.rows) do
            for _, q in ipairs(x.pts or {}) do
                local sx, sy = tf(q.x, q.y)
                local cxp, cyp = fx(offX + (sx - x0) * k), fy(offY + (sy - y0) * k)
                out.dots[#out.dots + 1] = { n = x.n, x = cxp - side / 2, y = cyp - side / 2, s = side }
            end
        end
    else
        out.per = g * g
        local bins, order = {}, {}
        for _, x in ipairs(d.rows) do
            for _, q in ipairs(x.pts or {}) do
                local sx, sy = tf(q.x, q.y)
                local key = math.floor(math.floor((sx - x0) / TILE + 0.5) / g) .. ","
                    .. math.floor(math.floor((sy - y0) / TILE + 0.5) / g)
                local b = bins[key]
                if not b then b = { sx = 0, sy = 0, c = 0, by = {} }; bins[key] = b; order[#order + 1] = b end
                b.sx, b.sy, b.c = b.sx + sx, b.sy + sy, b.c + 1
                b.by[x.n] = (b.by[x.n] or 0) + 1
            end
        end
        local bs = math.min(math.max(2, TILE * g * k * 0.8), math.min(W, H))
        for _, b in ipairs(order) do
            local n, most = nil, -1
            for pn, c in pairs(b.by) do if c > most or (c == most and pn < n) then n, most = pn, c end end
            local cxp, cyp = fx(offX + (b.sx / b.c - x0) * k), fy(offY + (b.sy / b.c - y0) * k)
            local px = math.max(0, math.min(W - bs, cxp - bs / 2))
            local py = math.max(0, math.min(H - bs, cyp - bs / 2))
            out.dots[#out.dots + 1] = { n = n, x = px, y = py, s = bs }
        end
    end
    for _, x in ipairs(d.rows) do
        if x.cx and x.cy then
            local sx, sy = tf(x.cx, x.cy)
            out.marks[#out.marks + 1] = { n = x.n, x = fx(offX + (sx - x0) * k), y = fy(offY + (sy - y0) * k) }
        end
    end
    M.spread_marks(out.marks, W, H)
    return out
end

-- 0.9.12 (tester, 0.9.11 run: "icons are off placement"; the shot had mark 10 under
-- 11, and 8 and 9 crowding, where patches share a column): a mark that would
-- overlap one already placed moves down, or up when there's no room below, until it
-- is clear. Marks stay inside the drawing. MARK_W x MARK_H: icon + 2-digit number.
M.MARK_W, M.MARK_H = 40, 20
function M.spread_marks(marks, W, H)
    local mw, mh = M.MARK_W, M.MARK_H
    local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
    local placed = {}
    local order = {}
    for i = 1, #marks do order[i] = marks[i] end
    table.sort(order, function(a, b) if a.y ~= b.y then return a.y < b.y end return a.n < b.n end)
    local function hit(m)
        for _, o in ipairs(placed) do
            if math.abs(m.x - o.x) < mw and math.abs(m.y - o.y) < mh then return o end
        end
        return nil
    end
    for _, m in ipairs(order) do
        m.x, m.y = clamp(m.x, mw / 2, W - mw / 2), clamp(m.y, mh / 2, H - mh / 2)
        local y0 = m.y
        -- Try below, then above, a step at a time.
        local done = hit(m) == nil
        for step = 1, 40 do
            if done then break end
            for _, dir in ipairs({ 1, -1 }) do
                local y = y0 + dir * step * (mh / 2)
                if y >= mh / 2 and y <= H - mh / 2 then
                    m.y = y
                    if not hit(m) then done = true; break end
                end
            end
        end
        if not done then m.y = y0 end
        placed[#placed + 1] = m
    end
end

-- 0.9.12: the side panel's Seeds / To fill columns and the 0.9.11 crop lines
-- (M.seed_columns) are gone; per-crop counts live on the Seeds tab (M.seed_rows).
-- the tester, 0.9.11 run: "Maybe go so far as to remove the Seeds needed from the upper
-- portion and remove the confusion around it all together."

-- Pop-up text for one mound (tester: "For High Yield Plant XYZ" / "For Mutation Plant ABC").
function M.mound_tip(c)
    local L = {}
    local soilName = crops.SOIL_NAME[c.soil] or "?"
    local planted = c.plant and c.plant ~= "None" and c.plant ~= ""
    if planted then
        local info = crops.CROPS[c.plant]
        L[#L + 1] = string.format("%s on %s soil: %s", crops.display(c.plant), soilName,
            info and crops.effect(info.type, c.soil) or "?")
    else
        L[#L + 1] = "Empty mound, " .. soilName .. " soil"
    end
    L[#L + 1] = "High Yield here: " .. table.concat(crops.for_soil(c.soil, "High Yield"), ", ")
    L[#L + 1] = "Mutated here: " .. table.concat(crops.for_soil(c.soil, "Mutated"), ", ")
    return L
end

return M
