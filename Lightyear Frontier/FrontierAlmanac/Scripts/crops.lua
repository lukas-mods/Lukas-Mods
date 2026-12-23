-- Frontier Almanac: static crop data.
-- SOURCE: DT_SmallPlants, extracted with retoc from buildid 26813491 (LYF).
-- 🚨 A game update can change any of it. Re-extract on a new buildid.
--
-- type / soil: 0 = Nitrogenic, 1 = Phosphoric, 2 = Potassic (ECropType order).
-- mature: watered days to ripen (growth counts WATERED days, measured).

local M = {}

M.SOIL_NAME = { [0] = "Nitrogenic", [1] = "Phosphoric", [2] = "Potassic" }

M.CROPS = {
    Wheat         = { name = "Wheat",       type = 0, mature = 1 },
    Chromaize     = { name = "Chromaize",   type = 0, mature = 3 },
    ElectricPlant = { name = "Zappertwig",  type = 0, mature = 4 },
    CottonCrop    = { name = "Cloudbud",    type = 0, mature = 5 },
    FuelRock      = { name = "Refillite",   type = 0, mature = 1, noSeed = true },  -- no seed item in DT_SeedToPlant: never plantable, never recommended
    Rabbage       = { name = "Rabbage",     type = 1, mature = 2 },
    Blooms        = { name = "Lumbloom",    type = 1, mature = 4 },
    Quartznip     = { name = "Quartznip",   type = 1, mature = 3 },
    CoilPlant     = { name = "Coilvine",    type = 1, mature = 5 },
    Polyberry     = { name = "Polyberry",   type = 2, mature = 2 },
    Caroot        = { name = "Caroot",      type = 2, mature = 3 },
    FuelWild      = { name = "Honeybottle", type = 2, mature = 4 },
    Papristalk    = { name = "Papristalk",  type = 2, mature = 5 },
}

-- Soil effect. A crop on the soil AFTER its own type (N->P->K->N) is High Yield;
-- on the soil BEFORE it, Mutated; on its own type, Normal.
-- Checked in game on 2 of 9 pairings (Rabbage on N = Mutated, Polyberry on N =
-- High Yield); the other 7 follow the same rule but are not yet checked.
function M.effect(cropType, soil)
    if cropType == nil or soil == nil then return "?" end
    local d = (soil - cropType) % 3
    if d == 1 then return "High Yield" elseif d == 2 then return "Mutated" end
    return "Normal"
end

-- Crops (display names, sorted) that give `want` ("High Yield" / "Mutated") on `soil`.
function M.for_soil(soil, want)
    local out = {}
    for _, c in pairs(M.CROPS) do
        if not c.noSeed and M.effect(c.type, soil) == want then out[#out + 1] = c.name end
    end
    table.sort(out)
    return out
end

-- The game's own icon textures, referenced at runtime (never copied or shipped).
-- Every DT_SmallPlants Icon follows /Game/Graphics/UI/Icons/T_<EngineName>Icon (13 of 13).
function M.icon_path(engineName)
    if not M.CROPS[engineName] then return nil end
    return "/Game/Graphics/UI/Icons/T_" .. engineName .. "Icon.T_" .. engineName .. "Icon"
end
M.WATER_ICON = "/Game/Graphics/UI/Icons/T_WaterIcon.T_WaterIcon"

-- Same as for_soil, but { plant = engine name, name = display name }, sorted by name.
-- `discovered` (optional): set of item names the player has discovered; when
-- given, only crops whose "<Crop>Seeds" item is in it are listed (tester, 0.4.0
-- run: "it's showing things I don't have"; the save's DiscoveredItems matched).
function M.plants_for_soil(soil, want, discovered)
    local out = {}
    for engine, c in pairs(M.CROPS) do
        local have = (discovered == nil) or discovered[engine .. "Seeds"] == true
        if have and not c.noSeed and M.effect(c.type, soil) == want then out[#out + 1] = { plant = engine, name = c.name } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

function M.display(engineName)
    local c = M.CROPS[engineName]
    return c and c.name or engineName
end

-- 0.11.8 (tester: "there's no way to know what someone may set their game
-- difficulty or custom settings to"): the world's growth-speed setting. Mound crops
-- ripen at PlaystyleSettings.GetScaledGrowthDays(DaysToMature), worked out when the
-- seed is planted (exe: the crop cache at planting calls it). `scaled` maps engine
-- name -> the game's answer; a crop it has no answer for keeps the table's days.
-- Returns the crops whose days changed, as "Name base->now" strings.
for _, c in pairs(M.CROPS) do c.base = c.mature end
function M.set_growth(scaled)
    local changed = {}
    for engine, c in pairs(M.CROPS) do
        local v = scaled and tonumber(scaled[engine])
        local now = (v and v >= 0) and math.floor(v + 0.5) or c.base
        if now ~= c.mature then changed[#changed + 1] = c.name .. " " .. c.mature .. "->" .. now end
        c.mature = now
    end
    table.sort(changed)
    return changed
end

return M
