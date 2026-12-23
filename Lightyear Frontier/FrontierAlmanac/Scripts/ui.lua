-- Frontier Almanac: on-screen panels, built from Lua at runtime (no Blueprint).
--
-- 0.3 layout (tester: "clean that up", "use the plant images"):
--   FARM panel (right edge)
--     Border (dark) > VerticalBox
--       header:  title | day
--       chips:   [Water N] [Harvest N] [N drying out]   (coloured boxes)
--       grid:    icon | patch | yield | harvest | water-icon + water text
--   MOUND card (lower middle, while a mound is aimed at)
--     Border > VerticalBox
--       icon | title + effect, soil
--       "High Yield:" list ; "Mutation:" list
--
-- Icons are the GAME'S OWN textures, looked up at runtime by path (never
-- copied). If one won't load, that cell stays empty and the text still shows.
-- Every step is pcall'd; if building fails, available = false and the mod
-- falls back to the log. 0.2 measured: UserWidget/WidgetTree/CanvasPanel/
-- Border/TextBlock + AddToViewport all work in this game.

local M = { available = nil, reason = nil, quiet = true }
local function log(s) if not M.quiet then print("[FrontierAlmanac] ui: " .. tostring(s) .. "\n") end end   -- 0.13.0: main sets quiet

local MAX_ROWS = 16          -- patch rows pre-built; more patches than this are listed in the log only
local SEED_ROWS = 13         -- 0.11.0 seeds-to-replant rows: one per plantable crop at most
-- 0.11.0 DESIGN PASS (tester: the panels "feel separate from the game not
-- part of it"; "The only thing of our own will be our logo"). Everything below is the
-- GAME'S OWN style, read from its files (dev-Agents static-research.md):
--   text   DT_UITextPreset: one font, Outfit; headings #FFBA07 (H1-H3, Medium/Bold),
--          body #FFDF80 (Regular/Light), red #F76370, green #00C40D; every style has a
--          1 px #03071E outline at 40 % and no shadow; sizes 12-30.
--   boxes  /Game/Graphics/UI/Experiments/DefaultUIBoxBackground: dark navy at ~65 %
--          with a thin orange edge (decoded from the paks, 512 x 512).
--   button StandardButtonExp9: an orange-red gradient with an amber edge.
-- 0.11.2 (0.11.1 run, the tester: "more into parity with the games menu Red buttons normally
-- yellow highlight on hover"): the art the game's own option rows use
-- (Widgets/Templates/OptionContainer/Widget_SelectableElement imports StandardButtonExp6-10;
-- decoded):
--   rest   StandardButtonExp10: deep red (#9E0108 at ~75 %), thin orange edge, the cut
--          bottom-right corner of the game's tabs (512 x 512).
--   hover  StandardButtonExp7: dark red with a glowing yellow (#FFBA08) outline (200 x 200).
--   active StandardButtonExp9 (unchanged): orange, like the game's selected tab.
-- Scroll bar (tester: "a yellow scroll bar like the game does in long menus"): measured
-- off his screenshot of the game's Settings, 3837 px wide: a 12 px #FFBA08 thumb, no
-- visible track = 6 units at the UI's scale, the heading amber.
-- Side panel and card (glances): body 14. The F2 menu (reading): body 16.
local FONT_BODY, FONT_TITLE, FONT_SMALL = 14, 18, 12
local MENU_BODY, MENU_SMALL, MENU_HEAD, MENU_TITLE = 16, 14, 20, 26
local ICON, ICON_SMALL, ICON_CARD = 22, 16, 22
local MENU_ICON, LOGO = 26, 64
local CARD_COLS, CARD_ROWS = 3, 2   -- up to 6 crops per list (the game has at most 5 per soil effect)

-- Colours: sRGB hex -> UMG linear colour (the exact sRGB curve, so the game's own
-- values come back as stored).
local function lin(hex, a)
    local function ch(i)
        local v = tonumber(hex:sub(i, i + 1), 16) / 255
        return (v <= 0.04045) and (v / 12.92) or (((v + 0.055) / 1.055) ^ 2.4)
    end
    return { R = ch(2), G = ch(4), B = ch(6), A = a or 1 }
end
local C = {
    head = lin("#FFBA07"), plain = lin("#FFDF80"), secondary = lin("#FFDF80", 0.75), muted = lin("#FFDF80", 0.5),
    good = lin("#00C40D"), warn = lin("#FFBA07"), danger = lin("#F76370"), mutate = lin("#AFA9EC"),
    panel = lin("#02061D", 0.65),          -- fallback when the game's box art won't load
    outline = { R = 0.001, G = 0.002, B = 0.013, A = 0.4 },   -- DT_UITextPreset, stored linear
    chip = { warn = { bg = lin("#FFBA07", 0.18), fg = lin("#FFBA07") },
             good = { bg = lin("#00C40D", 0.18), fg = lin("#00C40D") },
             danger = { bg = lin("#F76370", 0.2), fg = lin("#F76370") } },
    -- 0.11.3, measured off the game's own menus (see MENU_* below):
    bar = lin("#370617"),                  -- Inventory "Used In" list rows
    edge = lin("#FFBA08"),                 -- the selected tab's outline
    key = lin("#6A1414"), keyText = lin("#F28B0C"),   -- key caps ("Esc Exit")
    band = lin("#02061D", 0.45),           -- the strip the tabs sit on
}
-- 0.11.3 (0.11.2 run, the tester: "a lot of black", "The 'Active' button isn't quite right";
-- art review's review; the tester: one panel size for every tab, and "make it look as
-- much like the game's UI as possible. Immersion is a key factor.").
-- MEASURED off the game's Inventory and Settings screenshots, 3838 x 2158,
-- the UI at scale 2 (so units = pixels / 2):
--   tabs      205 x 64, 6 apart, top ~43. Rest = StandardButtonExp10 (flat ~#7D0812).
--             Selected = an even red-to-orange gradient (#790A11 -> #A4410E) inside a
--             ~3 unit #FFBA08 outline: StandardButtonExp9 drawn WHOLE, not 9-sliced.
--             (0.11.2 sliced it as a Box: on a small tab the red and orange ends met
--             in the middle - the seam in the 0.11.2 screenshot.)
--   list rows #370617 bars, 54 tall, 4 apart (Inventory "Used In").
--   option    StandardButtonExp10 bars, 59 tall, 6 apart (Settings), the value at
--   rows      the right with an arrow: "< On" / "Off >".
--   key hint  a ~31 unit #6A1414 key cap, #F28B0C edge and text, then the action.
--   text      the game's row text and tab labels measure the SAME height as ours
--             (15 and 19 units), so the sizes stay. Spacing is what differs.
local TAB_W, TAB_H, TAB_GAP = 205, 64, 6
local BAND_H = 140             -- the top strip: logo, title, tabs, Report a Bug / Request a Feature
local LIST_PAD = 16            -- cell padding above and below: 26 icon + 32 = 58 = 54 bar + 4 gap
local OPT_W, OPT_H, OPT_GAP = 900, 59, 6
local HELP_ROWS = 12                -- 0.11.7: Help tab sections (help.lua has 9)
local SHOW_ROWS, SHOW_H = 7, 46   -- 0.11.5: the "Show on the side panel" rows (0.11.6: On/Off)
-- 0.11.7: player-facing words added since the tester's "all user facing text needs to be ran
-- through copy review" . copy review's wording.
M.TEXT = {
    refresh = "Refresh",
    refreshNote = "Reads every mound now.",
    -- 0.12.2 draft for copy review (tester: Deliveries is the one to recommend for progression).
    goalNote = "Want to progress? Pick Deliveries: patches are planned for the crops the Delivery Cannon asks for next.",   -- copy review
}
local MENU_Z = 10000              -- 0.11.6: the F2 menu's viewport z-order, above the game's HUD
local ART = {
    box = "/Game/Graphics/UI/Experiments/DefaultUIBoxBackground.DefaultUIBoxBackground",
    button = "/Game/Graphics/UI/Experiments/StandardButtonExp9.StandardButtonExp9",
    red = "/Game/Graphics/UI/Experiments/StandardButtonExp10.StandardButtonExp10",
    hover = "/Game/Graphics/UI/Experiments/StandardButtonExp7.StandardButtonExp7",
    font = "/Game/Fonts/Outfit/Outfit_FontFamily.Outfit_FontFamily",
}

local function valid(o)
    if not o then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local classes = {}
local function class(path)
    if classes[path] == nil then
        local ok, c = pcall(function() return StaticFindObject(path) end)
        classes[path] = (ok and valid(c)) and c or false
    end
    return classes[path]
end
local function player_controller()
    local ok, pcs = pcall(function() return FindAllOf("PlayerController") end)
    if not ok or not pcs then return nil end
    for _, pc in ipairs(pcs) do
        if valid(pc) then
            local okP, p = pcall(function() return pc:GetFullName() end)
            if okP and p and not p:find("Default__", 1, true) then return pc end
        end
    end
    return nil
end

-- Textures: find if loaded, else ask UE4SS to load. Cached, including misses.
-- 0.9.3: THE CRASH FIX (three 0.9.x crashes, same engine stack, 67-142 s in).
-- A cached texture that no widget shows any more has no reference the engine
-- can see. The garbage collector (about once a minute) frees it, and the Lua
-- cache still holds the dead pointer. Setting that texture again and drawing it
-- crashed the game. (The 0.7.3 run saw the same stale icons draw WHITE after a
-- reload.) Now every cached texture is also put on a hidden Image in the mound
-- card ("keeper"), so the engine sees a reference for as long as our panels live.
local textures, texLogged = {}, {}
local keeper = nil        -- { box = HorizontalBox, tree = WidgetTree, n = count }
local tree, n             -- forward: the widget tree being built, and a counter
local function keep(t, path)
    if not keeper then return false end
    local saved = tree
    tree = keeper.tree
    local ok = pcall(function()
        n = n + 1
        local cls = StaticFindObject("/Script/UMG.Image")
        local img = StaticConstructObject(cls, keeper.tree, FName("FA_Keep_" .. n))
        img:SetBrushFromTexture(t, false)
        keeper.box:AddChildToHorizontalBox(img)
    end)
    tree = saved
    if ok then keeper.n = keeper.n + 1 end
    log("icon " .. path:match("([^%.]+)$") .. " kept alive: " .. tostring(ok) .. " (" .. keeper.n .. " kept)")
    return ok
end
local function texture(path)
    if not path then return nil end
    if textures[path] ~= nil then return textures[path] or nil end
    local t = nil
    local ok, o = pcall(function() return StaticFindObject(path) end)
    if ok and valid(o) then t = o end
    if not t then
        local okL, o2 = pcall(function() return LoadAsset(path) end)
        if okL and valid(o2) then t = o2 end
    end
    if not texLogged[path] then texLogged[path] = true; log("icon " .. path:match("([^%.]+)$") .. ": " .. (t and "ok" or "NOT FOUND")) end
    if not t then textures[path] = false; return nil end
    -- Cache only what is kept alive; otherwise look it up again next time.
    if keep(t, path) then textures[path] = t end
    return t
end

-- Widget construction -------------------------------------------------------
n = 0
local function new(clsName)
    n = n + 1
    local cls = class("/Script/UMG." .. clsName)
    if not cls then error("class " .. clsName .. " not found") end
    return StaticConstructObject(cls, tree, FName("FA_" .. clsName .. "_" .. n))
end
local function color(text, c) pcall(function() text:SetColorAndOpacity({ SpecifiedColor = c, ColorUseRule = 0 }) end) end
-- 0.11.0: the game's font (Outfit). Each step is tried on its own and logged once,
-- so a part that won't take (the face, the outline) leaves the rest working.
local outfit = nil
local function font_object()
    if outfit == nil then
        local ok, o = pcall(function() return StaticFindObject(ART.font) end)
        if not (ok and valid(o)) then ok, o = pcall(function() return LoadAsset(ART.font) end) end
        outfit = (ok and valid(o)) and o or false
        log("font Outfit: " .. (outfit and "ok" or "NOT FOUND (engine font stays)"))
    end
    return outfit or nil
end
local fontLogged = false
local function text(size, c, wrap, face)
    local t = new("TextBlock")
    local fo = font_object()
    local r = {}
    r.size = pcall(function() local f = t.Font; f.Size = size; t:SetFont(f) end)
    if fo then
        r.font = pcall(function()
            local f = t.Font; f.FontObject = fo; f.TypefaceFontName = FName(face or "Regular"); t:SetFont(f) end)
        r.outline = pcall(function()
            local f = t.Font; f.OutlineSettings.OutlineSize = 1; f.OutlineSettings.OutlineColor = C.outline; t:SetFont(f) end)
    end
    if not fontLogged then
        fontLogged = true
        log("font set: size " .. tostring(r.size) .. ", Outfit " .. tostring(r.font) .. ", outline " .. tostring(r.outline))
    end
    color(t, c or C.plain)
    if wrap then pcall(function() t:SetAutoWrapText(true); t.WrapTextAt = wrap end) end
    return t
end
local function set(t, s) pcall(function() t:SetText(FText(s or "")) end) end
local function vis(w, on) pcall(function() w:SetVisibility(on and 3 or 1) end) end   -- 3 HitTestInvisible, 1 Collapsed
-- 0.8: the control panel takes the mouse. Its root must let clicks through to its
-- buttons (4 SelfHitTestInvisible), and buttons must be hit-testable (0 Visible).
-- MEASURED (LYFProbe 0.11): UMG Button hover/press/click work while the game's own
-- menus are open and in UIOnly input mode.
local function vis_hit(w, on) pcall(function() w:SetVisibility(on and 4 or 1) end) end
local function pad(slot, l, t, r, b) pcall(function() slot:SetPadding({ Left = l, Top = t, Right = r, Bottom = b }) end) end
local function valign(slot) pcall(function() slot:SetVerticalAlignment(2) end) end   -- Center
local function icon(size)
    local box = new("SizeBox")
    pcall(function() box:SetWidthOverride(size); box:SetHeightOverride(size) end)
    local img = new("Image")
    box:SetContent(img)
    vis(box, false)   -- 0.7.3 run (Q4): an unset Image draws a white square
    return box, img
end
local function set_icon(box, img, path)
    local t = texture(path)
    if t then pcall(function() img:SetBrushFromTexture(t, false) end); vis(box, true)
    else vis(box, false) end
end
-- 0.11.0: the game's box art on a Border, drawn as a 9-slice Box so the corners keep
-- their size at any panel size. `scale` = how big the 512 px art is drawn (its corner
-- detail shrinks with it). Falls back to the flat navy when the art won't take.
local WHITE = { R = 1, G = 1, B = 1, A = 1 }
local artLogged = {}
local function art_brush(b, path, scale, margin, drawAs)
    local t = texture(path)
    local ok = t and pcall(function()
        b.ResourceObject = t
        b.DrawAs = drawAs or 1                         -- ESlateBrushDrawType: 1 Box, 2 Image (whole, stretched)
        b.ImageSize = { X = scale, Y = scale }
        b.Margin = { Left = margin, Top = margin, Right = margin, Bottom = margin }
        b.TintColor = { SpecifiedColor = WHITE, ColorUseRule = 0 }
    end)
    return ok == true
end
local function art_border(border, fallback, scale, path, margin, tag, drawAs)
    local ok = pcall(function()
        local b = border.Background
        if not art_brush(b, path or ART.box, scale or 256, margin or 0.06, drawAs) then error("no art") end
        border:SetBrush(b)
        border:SetBrushColor(WHITE)
    end)
    if not ok then pcall(function() border:SetBrushColor(fallback or C.panel) end) end
    tag = tag or "box"
    if not artLogged[tag] then artLogged[tag] = true; log(tag .. " art: " .. (ok and "ok" or "NOT SET (flat colour)")) end
    return ok
end
local function hbox_add(h, w, l, r) local s = h:AddChildToHorizontalBox(w); pad(s, l or 0, 0, r or 0, 0); valign(s); return s end
local function vbox_add(v, w, t, b) local s = v:AddChildToVerticalBox(w); pad(s, 0, t or 0, 0, b or 0); return s end

-- Root: UserWidget > WidgetTree > CanvasPanel > Border(panel colour). Returns widget, border, slot.
-- 0.11.0 `full`: the F2 menu. A dimmed backdrop over the whole screen, and the panel
-- stretched to fill it inside a margin, like the game's own menus.
local function root(tag, anchorX, anchorY, alignX, alignY, posX, posY, full)
    local lib = class("/Script/UMG.Default__WidgetBlueprintLibrary")
    local cUser, cTree = class("/Script/UMG.UserWidget"), class("/Script/UMG.WidgetTree")
    if not (lib and cUser and cTree) then error("UMG classes not found") end
    local pc = player_controller()
    if not pc then error("no player controller") end
    local w = lib:Create(pc, cUser, pc)
    if not valid(w) then error("Create returned nothing") end
    tree = StaticConstructObject(cTree, w, FName("FA_Tree_" .. tag))
    w.WidgetTree = tree
    local canvas = new("CanvasPanel")
    tree.RootWidget = canvas
    if full then
        -- 0.11.3 (art review): the game BLURS the world behind its menus and darkens it less.
        -- A BackgroundBlur with a lighter dim if the engine has the widget; if not, 0.11.1's
        -- hard dim (at 0.55 the game's HUD showed through and ran into the header).
        local back, how
        local okB, bl = pcall(function()
            local b = new("BackgroundBlur")
            b:SetBlurStrength(12)
            local dim = new("Border")
            dim:SetBrushColor(lin("#02061D", 0.6))
            b:SetContent(dim)
            return b
        end)
        if okB and bl then back, how = bl, "blur 12, dim 0.6" else
            back = new("Border")
            pcall(function() back:SetBrushColor(lin("#02061D", 0.88)) end)
            how = "dim 0.88 (no blur: " .. tostring(bl) .. ")"
        end
        log("backdrop: " .. how)
        local ds = canvas:AddChildToCanvas(back)
        pcall(function() ds:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }) end)
        pcall(function() ds:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
    end
    local border = new("Border")
    art_border(border, C.panel, full and 384 or 256)
    pcall(function() border:SetPadding({ Left = 16, Top = 12, Right = 16, Bottom = 14 }) end)
    local slot = canvas:AddChildToCanvas(border)
    if full then
        -- 0.11.3: ONE size for every page (tester: "all tabs should have the panel at the
        -- same size"): under the top strip, down to just above the key hint.
        pcall(function() slot:SetAnchors({ Minimum = { X = 0.07, Y = 0 }, Maximum = { X = 0.93, Y = 1 } }) end)
        pcall(function() slot:SetOffsets({ Left = 0, Top = BAND_H + 12, Right = 0, Bottom = 92 }) end)
        return w, border, canvas
    end
    pcall(function() slot:SetAutoSize(true) end)
    pcall(function() slot:SetAnchors({ Minimum = { X = anchorX, Y = anchorY }, Maximum = { X = anchorX, Y = anchorY } }) end)
    pcall(function() slot:SetAlignment({ X = alignX, Y = alignY }) end)
    pcall(function() slot:SetPosition({ X = posX, Y = posY }) end)
    return w, border
end

-- FARM panel ------------------------------------------------------------------
local farm = nil
local function build_farm()
    local f = {}
    f.widget, f.border = root("farm", 1.0, 0.18, 1.0, 0.0, -20, 0)
    local v = new("VerticalBox")
    f.border:SetContent(v)

    local head = new("HorizontalBox")
    vbox_add(v, head, 0, 4)
    f.title = text(FONT_TITLE, C.head, nil, "Medium"); set(f.title, "Frontier Almanac")
    local s1 = head:AddChildToHorizontalBox(f.title)
    pcall(function() s1:SetSize({ SizeRule = 1, Value = 1 }) end)                 -- Fill
    f.day = text(FONT_BODY, C.secondary)
    hbox_add(head, f.day, 14, 0)

    local chips = new("HorizontalBox")
    vbox_add(v, chips, 0, 8)
    f.chipsBox = chips   -- 0.11.5: the Settings checkboxes can hide it
    f.chips = {}
    for i = 1, 3 do
        local b = new("Border")
        pcall(function() b:SetPadding({ Left = 7, Top = 1, Right = 7, Bottom = 1 }) end)
        local t = text(FONT_BODY, C.plain)
        b:SetContent(t)
        hbox_add(chips, b, 0, 6)
        f.chips[i] = { box = b, text = t }
    end

    local grid = new("GridPanel")
    vbox_add(v, grid, 0, 0)
    local function cell(w, r, c, l, rr)
        local s = grid:AddChildToGrid(w, r, c)
        pad(s, l or 0, 1, rr or 10, 1)
        pcall(function() s:SetVerticalAlignment(2) end)
        return s
    end
    local heads = { "", "Patch", "Yield", "Harvest", "", "Water" }
    f.heads = {}
    for c, h in ipairs(heads) do
        if h ~= "" then local t = text(FONT_SMALL, C.muted); set(t, h); cell(t, 0, c - 1); f.heads[h] = t end
    end
    -- 0.9.12 (tester, 0.9.11 run: per-crop seed counts belong on the Seeds tab, "Maybe
    -- go so far as to remove the Seeds needed from the upper portion and remove the
    -- confusion around it all together"): the side panel's Seeds / To fill columns
    -- and crop lines are gone.
    f.rows = {}
    for r = 1, MAX_ROWS do
        local row = {}
        row.iconBox, row.icon = icon(ICON)
        cell(row.iconBox, r, 0, 0, 6)
        row.name = text(FONT_BODY, C.plain); cell(row.name, r, 1)
        row.yield = text(FONT_BODY, C.good); cell(row.yield, r, 2)
        row.harvest = text(FONT_BODY, C.plain); cell(row.harvest, r, 3)
        -- 0.9.12 (tester, 0.9.11 run: the water drops are "off aspect stretched"): a
        -- grid cell fills its column's width, and the 0.9.11 crop line, spanning the
        -- columns, widened this one. Centred, the drop keeps its own square size.
        row.wBox, row.wIcon = icon(ICON_SMALL)
        local ws = cell(row.wBox, r, 4, 0, 3)
        pcall(function() ws:SetHorizontalAlignment(2) end)   -- Center
        row.water = text(FONT_BODY, C.warn); cell(row.water, r, 5, 0, 0)
        row.cells = { row.iconBox, row.name, row.yield, row.harvest, row.wBox, row.water }
        f.rows[r] = row
    end
    -- 0.6: footnote saying harvest days are watered days.
    f.note = text(FONT_SMALL, C.muted)
    vbox_add(v, f.note, 6, 0)
    -- 0.11.0 SEEDS TO REPLANT (tester: "one list below the current panel
    -- and have it show each seed current in inventory, storage, and needed", needed =
    -- "How many seeds they need from the seed extractor in order to replant").
    f.seedBox = new("VerticalBox")
    vbox_add(v, f.seedBox, 12, 0)
    local sh = text(FONT_BODY, C.head, nil, "Medium"); set(sh, "Seeds to Replant")
    vbox_add(f.seedBox, sh, 0, 4)
    local sg = new("GridPanel")
    vbox_add(f.seedBox, sg, 0, 0)
    local function scell(w, r, c, l, rr)
        local s = sg:AddChildToGrid(w, r, c)
        pad(s, l or 0, 1, rr or 12, 1)
        pcall(function() s:SetVerticalAlignment(2) end)
        return s
    end
    -- 0.11.10: "To Splice" (tester: "a spliced seeds needed column"). copy review:
    -- approved, and "Needed" becomes "To Make": the same count as the Seeds tab now, so one name.
    for c, h in ipairs({ "", "Seed", "Inventory", "Storage", "Spliced", "To Make", "To Splice" }) do
        if h ~= "" then local t = text(FONT_SMALL, C.muted); set(t, h); scell(t, 0, c - 1) end
    end
    f.seedRows = {}
    for r = 1, SEED_ROWS do
        local row = {}
        row.iconBox, row.icon = icon(ICON)
        scell(row.iconBox, r, 0, 0, 6)
        row.name = text(FONT_BODY, C.plain); scell(row.name, r, 1)
        row.carried = text(FONT_BODY, C.plain); scell(row.carried, r, 2)
        row.stored = text(FONT_BODY, C.secondary); scell(row.stored, r, 3)
        row.spliced = text(FONT_BODY, C.secondary); scell(row.spliced, r, 4)   -- 0.11.9
        row.extract = text(FONT_BODY, C.warn); scell(row.extract, r, 5)
        row.splice = text(FONT_BODY, C.secondary); scell(row.splice, r, 6, 0, 0)   -- 0.11.10
        row.cells = { row.iconBox, row.name, row.carried, row.stored, row.spliced, row.extract, row.splice }
        for _, w in ipairs(row.cells) do vis(w, false) end
        f.seedRows[r] = row
    end
    f.seedNote = text(FONT_SMALL, C.muted, 420)
    vbox_add(f.seedBox, f.seedNote, 4, 0)
    vis(f.seedBox, false)
    f.widget:AddToViewport(50)
    -- 0.7.4 run (Q2): after a reload the new panel showed only its frame and three
    -- white chips (an unset Border is white) until data came. Hidden until then.
    vis(f.widget, false)
    return f
end

-- MOUND card ------------------------------------------------------------------
local mound = nil
local function build_mound()
    local m = {}
    m.widget, m.border = root("mound", 0.5, 0.80, 0.5, 1.0, 0, 0)
    local v = new("VerticalBox")
    m.border:SetContent(v)
    -- 0.9.3: hidden holder for the texture keepers (see texture()).
    m.keep = new("HorizontalBox"); vbox_add(v, m.keep, 0, 0); vis(m.keep, false)
    m.tree = tree
    local top = new("HorizontalBox")
    vbox_add(v, top, 0, 6)
    m.iconBox, m.icon = icon(28)
    hbox_add(top, m.iconBox, 0, 8)
    local tv = new("VerticalBox")
    hbox_add(top, tv)
    local line = new("HorizontalBox")
    vbox_add(tv, line)
    m.title = text(FONT_TITLE, C.head, nil, "Medium"); hbox_add(line, m.title, 0, 8)
    m.effect = text(FONT_BODY, C.good); hbox_add(line, m.effect)
    m.soil = text(FONT_SMALL, C.secondary); vbox_add(tv, m.soil)
    -- 0.6 (tester): this mound's harvest and water.
    m.status = new("HorizontalBox")
    vbox_add(v, m.status, 0, 6)
    m.harvest = text(FONT_BODY, C.plain); hbox_add(m.status, m.harvest, 0, 14)
    m.wBox, m.wIcon = icon(ICON_SMALL); hbox_add(m.status, m.wBox, 0, 4)
    m.water = text(FONT_BODY, C.warn); hbox_add(m.status, m.water)
    -- 0.12.0 (tester: "point at a patch and see on the mound card what's
    -- recommended to plant in that patch next"): "Plant next" + icon + crop.
    m.nextLine = new("HorizontalBox")
    vbox_add(v, m.nextLine, 0, 6)
    m.nextLabel = text(FONT_BODY, C.head); set(m.nextLabel, "Plant Next"); hbox_add(m.nextLine, m.nextLabel, 0, 10)
    m.nextBox, m.nextIcon = icon(ICON_CARD); hbox_add(m.nextLine, m.nextBox, 0, 4)
    m.nextText = text(FONT_BODY, C.plain); hbox_add(m.nextLine, m.nextText)
    vis(m.nextLine, false)
    -- 0.4 (tester, 0.3.0 run Q4): icons beside each crop, laid out as a table.
    -- One grid: column 0 = label, columns 1..CARD_COLS = icon + name cells.
    local grid = new("GridPanel")
    vbox_add(v, grid, 2, 0)
    local function rec(label, c, firstRow)
        local l = text(FONT_BODY, c); set(l, label)
        local ls = grid:AddChildToGrid(l, firstRow, 0)
        pad(ls, 0, 2, 10, 2); pcall(function() ls:SetVerticalAlignment(2) end)
        local cells = {}
        for i = 1, CARD_COLS * CARD_ROWS do
            local h = new("HorizontalBox")
            local box, img = icon(ICON_CARD)
            hbox_add(h, box, 0, 4)
            local t = text(FONT_BODY, C.plain); hbox_add(h, t)
            local r = firstRow + math.floor((i - 1) / CARD_COLS)
            local cs = grid:AddChildToGrid(h, r, 1 + (i - 1) % CARD_COLS)
            pad(cs, 0, 2, 12, 2); pcall(function() cs:SetVerticalAlignment(2) end)
            cells[i] = { cell = h, box = box, img = img, text = t }
        end
        return cells
    end
    m.high = rec("High Yield", C.good, 0)
    m.mutate = rec("Mutated", C.mutate, CARD_ROWS)
    m.widget:AddToViewport(51)
    vis(m.widget, false); m.shown = false
    return m
end

-- CONTROL panel (0.7) -------------------------------------------------------------
-- Buttons (0.8): { btn, label, id }. Clicks are found by polling (see M.poll_clicks).
-- 0.11.0: buttons wear the game's art. Idle = the navy box, hover = the game's orange
-- button. If the art won't take, the flat colours below stand in (game palette).
-- 0.11.1 (0.11.0 run: on the Settings page the Seeds tab stayed lit): swapping a
-- button's style after it is on screen did not redraw. The style is now set ONCE, at
-- build, and "active" (the page you're on, the goal picked, a setting that's on) is an
-- orange layer inside the button, shown or hidden - visibility switching is proven.
-- 0.11.2: at rest the game's red button, on hover its yellow-outlined one (see the top).
local BTN = { idle = lin("#9E0108", 0.75), active = lin("#C24408"), hover = lin("#7A2A08") }
local function button_art(b)
    local ok = pcall(function()
        local s = b.WidgetStyle
        local okN = art_brush(s.Normal, ART.red, 192, 0.06)
        local okH = art_brush(s.Hovered, ART.hover, 100, 0.12)
        local okP = art_brush(s.Pressed, ART.hover, 100, 0.12)
        if not (okN and okH and okP) then error("no art") end
        s.Pressed.TintColor = { SpecifiedColor = lin("#B0B0B0"), ColorUseRule = 0 }
        local zero = { Left = 0, Top = 0, Right = 0, Bottom = 0 }
        s.NormalPadding = zero; s.PressedPadding = zero
        b:SetStyle(s)
        b:SetBackgroundColor(WHITE)
    end)
    if not ok then pcall(function() b:SetBackgroundColor(BTN.idle) end) end
    if not artLogged.button then artLogged.button = true; log("button art: " .. (ok and "ok" or "NOT SET (flat colour)")) end
end
local function set_active(e, on)
    if e.active == on then return end
    e.active = on
    vis(e.hl, on)
end
local function button(label, id, list, size)
    local b = new("Button")
    button_art(b)
    local ov = new("Overlay")
    local cs = b:SetContent(ov)
    -- 0.11.4 (0.11.3 run): the highlight covered only the label. The button's content
    -- now fills the whole button (Fill both ways, no padding); the label stays centred.
    pcall(function() cs:SetHorizontalAlignment(0); cs:SetVerticalAlignment(0) end)
    pcall(function() cs:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
    -- 0.11.3: the game's selected tab = Exp9 drawn whole (no 9-slice, so no seam) inside
    -- a 3 unit yellow outline (measured; see the top).
    local hl = new("Border")
    pcall(function() hl:SetBrushColor(C.edge); hl:SetPadding({ Left = 3, Top = 3, Right = 3, Bottom = 3 }) end)
    local fill = new("Border")
    pcall(function() fill:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
    -- 0.11.4 (0.11.3 run: a solid yellow block): ESlateBrushDrawType is NoDrawType 0,
    -- Box 1, Border 2, Image 3. 0.11.3 passed 2 (Border, margin 0 = nothing inside).
    art_border(fill, BTN.active, 128, ART.button, 0, "highlight", 3)
    hl:SetContent(fill)
    local hs = ov:AddChildToOverlay(hl)
    pcall(function() hs:SetHorizontalAlignment(0); hs:SetVerticalAlignment(0) end)   -- Fill
    local t = text(size or FONT_BODY, C.plain); set(t, label)
    local ts = ov:AddChildToOverlay(t)
    pad(ts, 10, 3, 10, 3)
    pcall(function() ts:SetHorizontalAlignment(2); ts:SetVerticalAlignment(2) end)   -- Center
    pcall(function() b:SetVisibility(0) end)
    local e = { btn = b, label = t, hl = hl, id = id, wasPressed = false, active = nil }
    set_active(e, false)
    list[#list + 1] = e
    return b, e
end
-- 0.11.6 (0.11.5 run screenshot: the Settings rows' names and values sat in the middle
-- of their bars; the game puts the name left, the value right): a button's content
-- fills the whole button, like the tabs since 0.11.4.
local function fill_content(b, w)
    local cs = b:SetContent(w)
    pcall(function() cs:SetHorizontalAlignment(0); cs:SetVerticalAlignment(0) end)
    pcall(function() cs:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
end
-- 0.11.3: a fixed-size box around a widget (the game's tabs are all one size).
local function sized(w, wd, ht)
    local sb = new("SizeBox")
    pcall(function() if wd then sb:SetWidthOverride(wd) end; if ht then sb:SetHeightOverride(ht) end end)
    sb:SetContent(w)
    return sb
end
-- 0.11.3: a list row's bar behind grid row r, across `span` columns. Added BEFORE the
-- row's cells, so it draws under them; its 2 unit padding leaves the game's 4 unit gap.
local function bar(g, r, span)
    local b = new("Border")
    pcall(function() b:SetBrushColor(C.bar); b:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
    local s = g:AddChildToGrid(b, r, 0)
    pcall(function() s:SetColumnSpan(span) end)
    pad(s, 0, 2, 0, 2)
    return b
end
-- 0.11.3 (art review): Close moves off the panel to a key hint at the bottom left, the game's
-- "Esc Exit" style: a key cap, then the action. Still a button (a click closes too), but
-- one that draws no box of its own.
local function key_hint(list, id, action)
    local b = new("Button")
    pcall(function()
        local s = b.WidgetStyle
        for _, k in ipairs({ "Normal", "Hovered", "Pressed" }) do s[k].DrawAs = 0 end   -- NoDrawType
        b:SetStyle(s)
    end)
    local h = new("HorizontalBox")
    b:SetContent(h)
    local edge = new("Border")
    pcall(function() edge:SetBrushColor(C.keyText); edge:SetPadding({ Left = 2, Top = 2, Right = 2, Bottom = 2 }) end)
    local cap = new("Border")
    pcall(function() cap:SetBrushColor(C.key); cap:SetPadding({ Left = 7, Top = 1, Right = 7, Bottom = 1 }) end)
    edge:SetContent(cap)
    local k = text(MENU_SMALL, C.keyText, nil, "Medium")
    cap:SetContent(k)
    hbox_add(h, edge, 0, 10)
    local t = text(MENU_HEAD, C.plain); set(t, action)
    hbox_add(h, t, 0, 0)
    pcall(function() b:SetVisibility(0) end)
    local e = { btn = b, label = t, key = k, id = id, wasPressed = false, active = nil }
    list[#list + 1] = e
    return b, e
end
-- 0.11.2: the game's scroll bar (see the top): an amber thumb, no track. Shown only when
-- the page is longer than the menu (AlwaysShowScrollbar off), so a short page has none.
-- Set BEFORE the ScrollBox joins the menu, so the style is in place when it is first
-- drawn. If any step fails, the bar goes back to 0.11.1's: collapsed, wheel still works.
local SCROLL_W = 6
local function scroll_art(sb)
    local ok = pcall(function()
        local st = sb.WidgetBarStyle
        local amber = { SpecifiedColor = C.head, ColorUseRule = 0 }
        local clear = { SpecifiedColor = { R = 0, G = 0, B = 0, A = 0 }, ColorUseRule = 0 }
        for _, k in ipairs({ "NormalThumbImage", "HoveredThumbImage", "DraggedThumbImage" }) do
            st[k].TintColor = amber
        end
        for _, k in ipairs({ "VerticalBackgroundImage", "HorizontalBackgroundImage",
                             "VerticalTopSlotImage", "VerticalBottomSlotImage",
                             "HorizontalTopSlotImage", "HorizontalBottomSlotImage" }) do
            st[k].TintColor = clear
        end
        sb:SetScrollbarThickness({ X = SCROLL_W, Y = SCROLL_W })
        sb:SetAlwaysShowScrollbar(false)
        sb:SetScrollBarVisibility(0)                    -- Visible (when needed)
    end)
    if not ok then pcall(function() sb:SetScrollBarVisibility(1) end) end   -- Collapsed
    if not artLogged.scroll then artLogged.scroll = true; log("scroll bar: " .. (ok and "amber, shown when needed" or "NOT SET (hidden, wheel only)")) end
    return ok
end
-- Opened with a hotkey; centred. Page 1: seed inventory (tester: "track seed
-- inventory, showing how many seeds are needed to fill that plants row").
local CTRL_ROWS = 14           -- every plantable crop + the "crop unknown" row (0.7.1)
local SET_ROWS = 6             -- settings rows pre-built (0.8.3 uses 4)
local LAY_ROWS = 16            -- Layout page patch rows pre-built; more are left off
local DLV_GROUPS, DLV_ROWS = 3, 6   -- 1.0.0: Deliveries lists side by side, rows each (18 >= the game's 13 crops)
local PLAN_ROWS = 13           -- one bar per plantable crop
M.MAP_W, M.MAP_H = 460, 300    -- the farm drawing, pixels
local DOTS = 500               -- mound squares pre-built for the drawing; 0.11.3: a bigger farm
M.DOTS = DOTS                  -- is drawn several mounds to a square (farm.map_draw's budget)
-- 0.11.0: the drawing in the game's palette (navy ground, pale-gold mounds).
local LAY = { map = lin("#02061D", 0.7), dot = lin("#FFDF80", 0.35), dot2 = lin("#FFDF80", 0.5), mark = lin("#02061D", 0.85) }
local control = nil
local function build_control()
    local c = {}
    -- 0.11.0: a full menu like the game's own (tester and copy review), with a
    -- header: our logo (the only thing of our own: the tester; art review's icon,
    -- byte for byte, the icon because the full mark is for 256 px and up), the name
    -- and version, then Report a Bug, Request a Feature and Close.
    c.widget, c.border, c.canvas = root("control", 0.5, 0.5, 0.5, 0.5, 0, 0, true)
    pcall(function() c.border:SetPadding({ Left = 28, Top = 20, Right = 28, Bottom = 20 }) end)
    local outer = new("VerticalBox")
    c.border:SetContent(outer)
    c.buttons = {}
    -- 0.11.3 (art review, from the game's Inventory): a full-width strip at the top holds the
    -- header - our logo and name on the left, the page tabs, then Report a Bug / Request
    -- a Feature at the right where the game keeps its money box.
    local band = new("Border")
    pcall(function() band:SetBrushColor(C.band) end)
    local bandS = c.canvas:AddChildToCanvas(band)
    pcall(function() bandS:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 0 } }) end)
    pcall(function() bandS:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = BAND_H }) end)
    local head = new("HorizontalBox")
    c.head = head
    local headS = c.canvas:AddChildToCanvas(head)
    pcall(function() headS:SetAnchors({ Minimum = { X = 0.07, Y = 0 }, Maximum = { X = 0.93, Y = 0 } }) end)
    pcall(function() headS:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = BAND_H }) end)
    c.logoBox, c.logo = icon(LOGO)
    pcall(function() c.logoBox:SetHeightOverride(LOGO * 132 / 128) end)   -- art review's icon is 128 x 132
    hbox_add(head, c.logoBox, 0, 14)
    local names = new("VerticalBox")
    hbox_add(head, names, 0, 36)
    c.title = text(MENU_TITLE, C.head, nil, "Medium"); set(c.title, "Frontier Almanac")
    vbox_add(names, c.title, 0, 0)
    c.version = text(MENU_SMALL, C.secondary); vbox_add(names, c.version, 0, 0)
    -- Page tabs (0.8). 0.11.3: all one size, the game's.
    c.tabs = {}
    for _, pg in ipairs({ "Seeds", "Layout", "Settings", "Help" }) do
        local b, e = button(pg, "page:" .. pg, c.buttons, MENU_BODY)
        hbox_add(head, sized(b, TAB_W, TAB_H), 0, TAB_GAP)
        c.tabs[pg] = e
    end
    local spacer = new("SizeBox")
    local spS = head:AddChildToHorizontalBox(spacer)
    pcall(function() spS:SetSize({ SizeRule = 1, Value = 1 }) end)
    local bugB = button("Report a Bug", "bug", c.buttons, MENU_BODY)
    hbox_add(head, sized(bugB, TAB_W, TAB_H), 0, TAB_GAP)
    local featB = button("Request a Feature", "feature", c.buttons, MENU_BODY)
    hbox_add(head, sized(featB, TAB_W, TAB_H), 0, 0)
    -- Close: the key hint at the bottom left, under the panel.
    local closeB, closeE = key_hint(c.buttons, "close", "Close")
    c.closeKey = closeE.key
    local cs = c.canvas:AddChildToCanvas(closeB)
    pcall(function() cs:SetAutoSize(true) end)
    pcall(function() cs:SetAnchors({ Minimum = { X = 0.07, Y = 1 }, Maximum = { X = 0.07, Y = 1 } }) end)
    pcall(function() cs:SetAlignment({ X = 0, Y = 0.5 }) end)
    pcall(function() cs:SetPosition({ X = 0, Y = -46 }) end)
    -- After Report a Bug / Request a Feature: where the file went, what to do next.
    c.status = text(MENU_BODY, C.plain, 1400)
    vbox_add(outer, c.status, 0, 8)
    vis(c.status, false)
    c.page = text(MENU_HEAD, C.head, nil, "Medium"); vbox_add(outer, c.page, 0, 8)
    -- 0.13.4 (tester, 0.13.1 run Q2: "we should lock the headings to the top if we're going
    -- to have the page scroll"): the Seeds headings sit in their own grid ABOVE the scroll
    -- box. Two grids only line up if they size their columns from the same text, so each
    -- holds a zero-height, Hidden (2: laid out, never drawn) copy of the other's cells:
    -- this one mirrors every crop row, the table below keeps a ghost heading row.
    -- Right padding SCROLL_W: the table's scroll bar takes that width beside it.
    local hgrid = new("GridPanel")
    c.seedHead = hgrid
    local hs = outer:AddChildToVerticalBox(hgrid); pad(hs, 0, 0, SCROLL_W, 0)
    pcall(function() hgrid:SetColumnFill(8, 1) end)
    local function ghost(w)                -- laid out for its width, zero height, not drawn
        local sb = sized(w, nil, 0)
        pcall(function() sb:SetVisibility(2) end)
        return sb
    end
    -- The page itself scrolls inside the menu (the mouse wheel works in UIOnly).
    local scroll = new("ScrollBox")
    -- 0.11.1 hid the default white bar; 0.11.2 shows the game's amber one when needed.
    scroll_art(scroll)
    local ss = outer:AddChildToVerticalBox(scroll)
    pcall(function() ss:SetSize({ SizeRule = 1, Value = 1 }) end)
    local v = new("VerticalBox")
    scroll:AddChild(v)
    -- 0.11.5 (0.11.4 run, two screenshots: the Layout note sat at the SAME screen spot
    -- while the page scrolled 86 px - a cached drawing the engine never redrew, since
    -- the note's text never changes): the page is drawn fresh every frame, not cached.
    local okV = pcall(function() scroll:ForceVolatile(true) end)
    log("menu page redraw every frame: " .. (okV and "ok" or "NOT AVAILABLE"))
    local grid = new("GridPanel")
    c.seedGrid = grid
    vbox_add(v, grid, 0, 0)
    -- 0.11.3: each crop row sits on a maroon bar (the game's Inventory list); the last
    -- column takes the spare width so the bars run the width of the panel.
    -- 0.13.0: column 8 (Mounds) since On Ground went in at 4; it was 7 (Mounds) before.
    pcall(function() grid:SetColumnFill(8, 1) end)
    local function cell(w, r, col, l, rr)
        local s = grid:AddChildToGrid(w, r, col)
        local tb = (r == 0) and 0 or LIST_PAD     -- 0.13.4: row 0 is the ghost heading row
        pad(s, l or 0, tb, rr or 18, tb)
        pcall(function() s:SetVerticalAlignment(2) end)
        return s
    end
    -- 0.9.12 (tester, 0.9.11 run: "Per Crop, that way the player knows how many seeds
    -- they need to 'make' when they're doing seed production"): held = carried +
    -- storage; "To fill" = seeds to replant every patch of the crop; "To make" = how
    -- many more that takes (0 = enough).
    -- 0.11.10: "To Splice" after To Make (copy review approved).
    -- 0.12.0: "Extracting" (seeds queued or waiting in the Seed Extractors, counted toward
    -- To Make) after In Storage, and "Crops Needed" (crops to put in for To Make, 2 seeds
    -- each) after To Make. copy review.
    -- 0.12.1: "Being Spliced" after Spliced (tester, 0.12.0 run Q4).
    -- 0.13.0: "On Ground" after In Storage (tester: count dropped seeds; text to copy review).
    local heads = { "", "Crop", "Carried", "In Storage", "On Ground", "Extracting", "Spliced", "Being Spliced", "Mounds", "To Fill", "To Make",
        "Crops Needed", "To Splice", "Replants" }
    for col, h in ipairs(heads) do
        if h ~= "" then
            local t = text(MENU_SMALL, C.head); set(t, h)
            local hsl = hgrid:AddChildToGrid(t, 0, col - 1)
            pad(hsl, 0, 2, 18, 6)
            local g = text(MENU_SMALL, C.head); set(g, h)
            cell(ghost(g), 0, col - 1, 0, 18)
        end
    end
    -- In the heading grid, one ghost per crop-row cell (same font, same side padding).
    local function hcell(w, r, col, l, rr)
        local gb = ghost(w)
        local sl = hgrid:AddChildToGrid(gb, r, col)
        pad(sl, l or 0, 0, rr or 18, 0)
        return gb
    end
    c.rows = {}
    for r = 1, CTRL_ROWS do
        local row = {}
        row.bar = bar(grid, r, #heads)
        row.iconBox, row.icon = icon(MENU_ICON)
        cell(row.iconBox, r, 0, 12, 8)
        row.name = text(MENU_BODY, C.plain); cell(row.name, r, 1)
        row.carried = text(MENU_BODY, C.plain); cell(row.carried, r, 2)
        row.stored = text(MENU_BODY, C.secondary); cell(row.stored, r, 3)
        row.ground = text(MENU_BODY, C.secondary); cell(row.ground, r, 4)    -- 1.0
        row.coming = text(MENU_BODY, C.secondary); cell(row.coming, r, 5)    -- 0.12.0
        row.spliced = text(MENU_BODY, C.secondary); cell(row.spliced, r, 6)   -- 0.11.9
        row.splicing = text(MENU_BODY, C.secondary); cell(row.splicing, r, 7) -- 0.12.1
        row.planted = text(MENU_BODY, C.secondary); cell(row.planted, r, 8)
        row.per = text(MENU_BODY, C.plain); cell(row.per, r, 9)
        row.make = text(MENU_BODY, C.good); cell(row.make, r, 10)
        row.items = text(MENU_BODY, C.plain); cell(row.items, r, 11)         -- 0.12.0
        row.splice = text(MENU_BODY, C.secondary); cell(row.splice, r, 12)   -- 0.11.10
        row.left = text(MENU_BODY, C.plain); cell(row.left, r, 13, 0, 0)
        row.cells = { row.bar, row.iconBox, row.name, row.carried, row.stored, row.ground, row.coming, row.spliced, row.splicing, row.planted,
            row.per, row.make, row.items, row.splice, row.left }
        -- 0.13.4: the heading grid's ghost of this row: an icon-wide box, then one text per cell.
        row.ghostIcon = new("SizeBox")
        pcall(function() row.ghostIcon:SetWidthOverride(MENU_ICON) end)
        row.ghostBoxes = { hcell(row.ghostIcon, r, 0, 12, 8) }
        row.ghost = {}
        for i, k in ipairs({ "name", "carried", "stored", "ground", "coming", "spliced", "splicing", "planted",
                             "per", "make", "items", "splice", "left" }) do
            local g = text(MENU_BODY, C.plain)
            row.ghost[k] = g
            row.ghostBoxes[#row.ghostBoxes + 1] = hcell(g, r, i, 0, (k == "left") and 0 or 18)
        end
        c.rows[r] = row
    end
    -- Layout page (0.9.7, 0.9.8): Patches / Field buttons, a headline (Seed Shooter ->
    -- recommended patch size), then side by side: the farm drawn mound by mound from
    -- the game's positions with each patch's crop icon and number, the recommended
    -- plan (a list of sizes), and the patch table with "Next: <crop> in N days".
    -- Plain colours only: a recommendation, never a warning.
    c.layBox = new("VerticalBox")
    vbox_add(v, c.layBox, 0, 0)
    local modes = new("HorizontalBox")
    vbox_add(c.layBox, modes, 0, 8)
    c.layModes = {}
    for _, m in ipairs({ { "auto", "Auto" }, { "patches", "Patches" }, { "field", "Field" } }) do
        local b, e = button(m[2], "layout:" .. m[1], c.buttons, MENU_BODY)
        hbox_add(modes, b, 0, 6)
        c.layModes[m[1]] = e
    end
    -- 0.9.10: flip buttons for the drawing (tester: "flip buttons work").
    c.layFlips = {}
    for _, m in ipairs({ { "x", "Flip Left-Right" }, { "y", "Flip Top-Bottom" } }) do
        local b, e = button(m[2], "flip:" .. m[1], c.buttons, MENU_BODY)
        hbox_add(modes, b, (m[1] == "x") and 18 or 0, 6)
        c.layFlips[m[1]] = e
    end
    -- 0.10.0 (the plot split): Goal (High Yield / Mutations); the active one is
    -- highlighted. 0.10.1: the Patch size buttons are gone (tester, 0.10.0 run).
    local picks = new("HorizontalBox")
    vbox_add(c.layBox, picks, 0, 8)
    local gl = text(MENU_SMALL, C.head); set(gl, "Goal")
    hbox_add(picks, gl, 0, 6)
    c.layGoals = {}
    -- 0.12.2 (tester, 0.12.1 run Q4): a third goal, Deliveries: plant for what the Delivery
    -- Cannon asks for next. the tester: recommend it if the player wants progression.
    for _, m in ipairs({ { "yield", "High Yield" }, { "mutate", "Mutated" }, { "deliver", "Deliveries" } }) do
        local b, e = button(m[2], "goal:" .. m[1], c.buttons, MENU_BODY)
        hbox_add(picks, b, 0, 6)
        c.layGoals[m[1]] = e
    end
    -- 0.11.7 (tester, 0.11.6 run: the page lags 10-15 s behind changes; "what about a
    -- refresh button for on demand reload?" ... "put a note that it may cause lag"):
    -- reads the whole farm at once. Text is a draft until copy review reviews it.
    local rb = button(M.TEXT.refresh, "layout:refresh", c.buttons, MENU_BODY)
    hbox_add(picks, rb, 24, 10)
    local rn = text(MENU_SMALL, C.secondary); set(rn, M.TEXT.refreshNote)
    hbox_add(picks, rn, 0, 0)
    -- 0.12.2: under the goals, which one to pick for progress (tester).
    c.layGoalNote = text(MENU_SMALL, C.secondary, 900)
    set(c.layGoalNote, M.TEXT.goalNote)
    vbox_add(c.layBox, c.layGoalNote, 0, 4)
    -- 0.9.13: the game stage (milestone), the tools it gives, the next farming change.
    -- 0.12.1 (tester, 0.12.0 run Q2: "change the colors of the header texts so it doesn't
    -- look like just a block of text"): the milestone line and the Seed Shooter headline
    -- take the title gold (C.head, as the page title and the table heads); the lines
    -- under them stay cream.
    c.layStage = text(MENU_BODY, C.head, 900)
    vbox_add(c.layBox, c.layStage, 0, 2)
    c.layStageNow = text(MENU_SMALL, C.secondary, 900)
    vbox_add(c.layBox, c.layStageNow, 0, 2)
    c.layStageNext = text(MENU_SMALL, C.secondary, 900)   -- 0.11.3: no grey text (art review)
    vbox_add(c.layBox, c.layStageNext, 0, 8)
    c.layHead = text(MENU_BODY, C.head, 900)
    vbox_add(c.layBox, c.layHead, 0, 8)
    -- 0.12.0: "X patches of Y mounds" and what to start each with (farm.layout d.patchesText).
    c.layPatches = text(MENU_BODY, C.plain, 900)
    vbox_add(c.layBox, c.layPatches, 0, 8)
    -- 0.12.2: on Deliveries, what the Cannon still needs.
    c.layDeliver = text(MENU_BODY, C.plain, 900)
    vbox_add(c.layBox, c.layDeliver, 0, 4)
    -- 1.0.0 (the tester: "clean up the needed for delivery section... put it in a table with
    -- icons"): one row per crop the Cannon still needs, in the patch table's style.
    local dg = new("GridPanel")
    c.dlvGrid = dg
    vbox_add(c.layBox, dg, 0, 8)
    local function dcell(w, r, col, l, rr)
        local s = dg:AddChildToGrid(w, r, col)
        local tb = (r == 0) and 2 or LIST_PAD
        pad(s, l or 0, tb, rr or 24, (r == 0) and 6 or tb)
        pcall(function() s:SetVerticalAlignment(2) end)
        return s
    end
    -- (tester: "split it into multiple lists going across the page instead of just down the
    -- page ... That way the actual layout is brought up"): DLV_GROUPS lists side by side,
    -- each Crop | Normal | Mutated, filled down then across (ui.show_control).
    c.dlvRows = {}
    for g = 0, DLV_GROUPS - 1 do
        local c0 = g * 4
        local gap = (g < DLV_GROUPS - 1) and 48 or 24   -- space between the lists
        for col, h in ipairs({ "", "Crop", "Normal", "Mutated" }) do
            if h ~= "" then local t = text(MENU_SMALL, C.head); set(t, h); dcell(t, 0, c0 + col - 1, 0, (col == 4) and gap or nil) end
        end
        for r = 1, DLV_ROWS do
            local row = {}
            row.bar = new("Border")
            pcall(function() row.bar:SetBrushColor(C.bar); row.bar:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
            local bs = dg:AddChildToGrid(row.bar, r, c0)
            pcall(function() bs:SetColumnSpan(4) end)
            pad(bs, 0, 2, gap - 24, 2)
            row.iconBox, row.icon = icon(MENU_ICON)
            dcell(row.iconBox, r, c0, 12, 8)
            row.name = text(MENU_BODY, C.plain); dcell(row.name, r, c0 + 1)
            row.normal = text(MENU_BODY, C.plain); dcell(row.normal, r, c0 + 2)
            row.mutated = text(MENU_BODY, C.plain); dcell(row.mutated, r, c0 + 3, 0, gap)
            row.cells = { row.bar, row.iconBox, row.name, row.normal, row.mutated }
            for _, w in ipairs(row.cells) do vis(w, false) end
            c.dlvRows[#c.dlvRows + 1] = row
        end
    end
    vis(dg, false)
    -- 0.10.0: unlocked crops that no patch takes next (plain, not a warning).
    c.layUnplaced = text(MENU_SMALL, C.secondary, 900)
    vbox_add(c.layBox, c.layUnplaced, 0, 8)
    -- 0.13.4: mounds on their own (farm.layout d.lone; copy review's wording). Plain, not a warning.
    c.layLone = text(MENU_SMALL, C.secondary, 900)
    vbox_add(c.layBox, c.layLone, 0, 8)
    local body = new("HorizontalBox")
    vbox_add(c.layBox, body, 4, 0)
    local left = new("VerticalBox")
    local ls = body:AddChildToHorizontalBox(left); pad(ls, 0, 0, 20, 0)
    -- The drawing.
    local mapSize = new("SizeBox")
    pcall(function() mapSize:SetWidthOverride(M.MAP_W); mapSize:SetHeightOverride(M.MAP_H) end)
    local mapBg = new("Border")
    pcall(function() mapBg:SetBrushColor(LAY.map) end)
    pcall(function() mapBg:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
    mapSize:SetContent(mapBg)
    local canvas = new("CanvasPanel")
    mapBg:SetContent(canvas)
    vbox_add(left, mapSize, 0, 2)
    -- 0.9.9 (tester, 0.9.8 run: "We need to define what the numbers show on the icons").
    local cap = text(MENU_SMALL, C.secondary, M.MAP_W)
    c.mapCap = cap      -- 0.11.3: set on each draw (a big farm draws several mounds per square)
    vbox_add(left, cap, 0, 10)
    -- 0.9.8: one square per mound (fields can be any shape), then each patch's
    -- icon + number on top (added after, so drawn over the squares).
    c.layDots = {}
    for r = 1, DOTS do
        local b = new("Border")
        pcall(function() b:SetBrushColor(LAY.dot) end)
        c.layDots[r] = { box = b, slot = canvas:AddChildToCanvas(b) }
        vis(b, false)
    end
    c.layMarks = {}
    for r = 1, LAY_ROWS do
        local m = {}
        m.box = new("Border")
        pcall(function() m.box:SetBrushColor(LAY.mark) end)
        pcall(function() m.box:SetPadding({ Left = 2, Top = 1, Right = 3, Bottom = 1 }) end)
        local h = new("HorizontalBox")
        m.box:SetContent(h)
        m.iconBox, m.icon = icon(ICON_SMALL)
        hbox_add(h, m.iconBox, 0, 2)
        m.num = text(MENU_SMALL, C.plain); hbox_add(h, m.num, 0, 0)
        m.slot = canvas:AddChildToCanvas(m.box)
        pcall(function() m.slot:SetAutoSize(true) end)
        pcall(function() m.slot:SetAlignment({ X = 0.5, Y = 0.5 }) end)
        vis(m.box, false)
        c.layMarks[r] = m
    end
    -- The recommended plan.
    c.layPlanHead = text(MENU_SMALL, C.head)
    vbox_add(left, c.layPlanHead, 0, 4)
    c.layPlan = {}
    for r = 1, PLAN_ROWS do
        local b = {}
        -- A plain list: a field "could be anything that someone in game builds", so
        -- the plan gives sizes only, never a shape.
        local h = new("HorizontalBox")
        b.box = h
        b.iconBox, b.icon = icon(ICON_SMALL)
        hbox_add(h, b.iconBox, 0, 6)
        b.name = text(MENU_BODY, C.plain); hbox_add(h, b.name, 0, 10)
        b.size = text(MENU_BODY, C.secondary); hbox_add(h, b.size, 0, 0)
        vbox_add(left, b.box, 0, 2)
        vis(b.box, false)
        c.layPlan[r] = b
    end
    -- The patch table.
    local lg = new("GridPanel")
    c.layGrid = lg
    local lgS = body:AddChildToHorizontalBox(lg)
    pcall(function() lgS:SetSize({ SizeRule = 1, Value = 1 }) end)   -- 0.11.3: bars run to the panel edge
    pcall(function() lg:SetColumnFill(4, 1) end)
    local function lcell(w, r, col, l, rr)
        local s = lg:AddChildToGrid(w, r, col)
        local tb = (r == 0) and 2 or LIST_PAD
        pad(s, l or 0, tb, rr or 14, (r == 0) and 6 or tb)
        pcall(function() s:SetVerticalAlignment(2) end)
        return s
    end
    for col, h in ipairs({ "#", "", "Patch", "Mounds", "Recommended Next" }) do
        if h ~= "" then local t = text(MENU_SMALL, C.head); set(t, h); lcell(t, 0, col - 1, (col == 1) and 12 or 0) end
    end
    c.layRows = {}
    for r = 1, LAY_ROWS do
        local row = {}
        row.bar = bar(lg, r, 5)
        row.num = text(MENU_BODY, C.secondary); lcell(row.num, r, 0, 12, 8)
        row.iconBox, row.icon = icon(MENU_ICON)
        lcell(row.iconBox, r, 1, 0, 8)
        row.name = text(MENU_BODY, C.plain); lcell(row.name, r, 2)
        row.mounds = text(MENU_BODY, C.plain); lcell(row.mounds, r, 3)
        row.nextIconBox, row.nextIcon = icon(ICON_SMALL)
        local nh = new("HorizontalBox")
        hbox_add(nh, row.nextIconBox, 0, 4)
        row.next = text(MENU_BODY, C.plain); hbox_add(nh, row.next, 0, 0)
        lcell(nh, r, 4, 0, 0)
        row.cells = { row.bar, row.num, row.iconBox, row.name, row.mounds, nh }
        c.layRows[r] = row
    end
    vis(c.layBox, false)
    -- Settings page (0.8): one row per setting. 0.11.3: each row IS the button, like the
    -- game's Settings - a red bar (yellow outline on hover), the name at the left, the
    -- value at the right with the game's arrow: "< On" / "Off >". A click flips it.
    local sg = new("VerticalBox")
    c.setGrid = sg
    vbox_add(v, sg, 0, 0)
    c.setRows = {}
    for r = 1, SET_ROWS do
        local row = {}
        local b = new("Button")
        button_art(b)
        pcall(function() b:SetVisibility(0) end)
        local h = new("HorizontalBox")
        fill_content(b, h)
        row.label = text(MENU_BODY, C.plain)
        local lbl = h:AddChildToHorizontalBox(row.label)
        pcall(function() lbl:SetSize({ SizeRule = 1, Value = 1 }) end)
        pad(lbl, 12, 0, 12, 0); valign(lbl)
        row.arrowL = text(MENU_BODY, C.head, nil, "Bold"); set(row.arrowL, "<"); hbox_add(h, row.arrowL, 0, 10)
        local val = text(MENU_BODY, C.plain); hbox_add(h, val, 0, 10)
        row.arrowR = text(MENU_BODY, C.head, nil, "Bold"); set(row.arrowR, ">"); hbox_add(h, row.arrowR, 0, 12)
        row.e = { btn = b, label = val, id = "set:" .. r, wasPressed = false, active = nil }
        c.buttons[#c.buttons + 1] = row.e
        row.box = sized(b, OPT_W, OPT_H)
        local rs = vbox_add(sg, row.box, 0, OPT_GAP)
        pcall(function() rs:SetHorizontalAlignment(1) end)   -- Left: keep the game's row width
        c.setRows[r] = row
    end
    -- 0.11.5 (tester, 0.11.4 run: "a box under the settings buttons to check/uncheck what
    -- shows on the panel"; "All seven"): a box of rows, one per part of the side panel.
    -- 0.11.6 (tester: "if there aren't actual check boxes that show a check in the game
    -- let's switch it to on/off with the arrows"): each row is a toggle like the option
    -- rows above - the name at the left, "< On" / "Off >" at the right. The game's Settings
    -- has no check box.
    local showBox = new("Border")
    art_border(showBox, C.panel, 256)
    pcall(function() showBox:SetPadding({ Left = 14, Top = 10, Right = 14, Bottom = 12 }) end)
    local sbS = vbox_add(sg, sized(showBox, OPT_W, nil), 10, 0)
    pcall(function() sbS:SetHorizontalAlignment(1) end)
    local sv = new("VerticalBox")
    showBox:SetContent(sv)
    local sh = text(MENU_BODY, C.head, nil, "Medium"); set(sh, "Show on the Side Panel")
    vbox_add(sv, sh, 0, 8)
    c.showRows = {}
    for r = 1, SHOW_ROWS do
        local row = {}
        local b = new("Button")
        button_art(b)
        pcall(function() b:SetVisibility(0) end)
        local h = new("HorizontalBox")
        fill_content(b, h)
        row.label = text(MENU_BODY, C.plain)
        local lbl = h:AddChildToHorizontalBox(row.label)
        pcall(function() lbl:SetSize({ SizeRule = 1, Value = 1 }) end)
        pad(lbl, 12, 0, 12, 0); valign(lbl)
        row.arrowL = text(MENU_BODY, C.head, nil, "Bold"); set(row.arrowL, "<"); hbox_add(h, row.arrowL, 0, 10)
        row.value = text(MENU_BODY, C.plain); hbox_add(h, row.value, 0, 10)
        row.arrowR = text(MENU_BODY, C.head, nil, "Bold"); set(row.arrowR, ">"); hbox_add(h, row.arrowR, 0, 12)
        row.e = { btn = b, label = row.value, id = "show:" .. r, wasPressed = false, active = nil }
        c.buttons[#c.buttons + 1] = row.e
        row.box = sized(b, nil, SHOW_H)
        vbox_add(sv, row.box, 0, OPT_GAP)
        vis(row.box, false)
        c.showRows[r] = row
    end
    vis(sg, false)
    -- 0.11.7 (tester: "write the help content ... it should be a separate page in the menu
    -- bar"): the Help tab. A one-line amber heading and a body that wraps, per section.
    -- The words live in help.lua (copy review reviews them).
    c.helpBox = new("VerticalBox")
    vbox_add(v, c.helpBox, 0, 0)
    c.helpRows = {}
    for r = 1, HELP_ROWS do
        local row = {}
        row.head = text(MENU_BODY, C.head, nil, "Medium")
        vbox_add(c.helpBox, row.head, (r == 1) and 0 or 14, 4)
        row.body = text(MENU_BODY, C.plain, 1300)
        vbox_add(c.helpBox, row.body, 0, 0)
        c.helpRows[r] = row
    end
    vis(c.helpBox, false)
    c.note = text(MENU_BODY, C.plain, 1300)   -- 0.11.1: wraps; 0.11.3: body colour, a size up (art review)
    vbox_add(v, c.note, 10, 0)
    -- 0.11.6 (0.11.5 run: "The objective text is now bleeding through the background of
    -- the menu on all screens" - the game's quest tracker drew ON TOP, sharp): the menu
    -- goes above the game's HUD. 60 was the side panel's neighbourhood; the tracker is
    -- (re)added at or above that during play.
    c.widget:AddToViewport(MENU_Z)
    vis(c.widget, false); c.shown = false
    return c
end

-- 0.11.0: our logo, a PNG shipped in the mod's Assets folder, made into a texture
-- by the engine's own KismetRenderingLibrary.ImportFileAsTexture2D. Loaded once per
-- world and kept alive like the icons (see texture()). The path never goes in the
-- log: it holds the Windows user name.
local logoFile, logoTex = nil, nil   -- logoTex: nil = not tried, false = failed
function M.set_logo_file(path) logoFile = path end
local function logo_texture()
    if logoTex ~= nil then return logoTex or nil end
    logoTex = false
    if not logoFile then log("logo: no file set"); return nil end
    local f = io.open(logoFile, "rb")
    if not f then log("logo: file missing from the mod's Assets folder"); return nil end
    f:close()
    local lib = class("/Script/Engine.Default__KismetRenderingLibrary")
    local pc = player_controller()
    local ok, t = pcall(function() return lib:ImportFileAsTexture2D(pc, logoFile) end)
    if ok and valid(t) and keep(t, "Almanac.logo") then logoTex = t end
    log("logo: " .. (logoTex and "loaded" or ("NOT LOADED (" .. (ok and "no texture" or "call failed") .. ")")))
    return logoTex or nil
end

-- 0.11.4 (0.11.3 run: on Layout the page note drew over the map caption and the patch
-- table, where the page ended before the newly shown rows were counted; right after a
-- scroll): show the menu, then have the engine measure the whole menu again now.
local prepassLogged = false
local headerTries = 0
local function finish_show()
    if not control.shown then vis_hit(control.widget, true); control.shown = true end
    local ok = pcall(function() control.widget:ForceLayoutPrepass() end)
    if not prepassLogged then prepassLogged = true; log("layout prepass: " .. (ok and "ok" or "NOT AVAILABLE")) end
    headerTries = headerTries + 1
    if headerTries <= 20 then
        -- 0.11.7: four tabs make the header row tight (estimated 1644 of ~1650 units).
        -- Measure it: the row's own wanted width vs the width the panel gives it.
        local okH, wantW, haveW = pcall(function()
            local want = control.head:GetDesiredSize()
            local geo = control.head:GetCachedGeometry()
            local lib = class("/Script/UMG.Default__SlateBlueprintLibrary")
            local have = lib:GetLocalSize(geo)
            return want.X, have.X
        end)
        -- The geometry is 0 until the menu has been drawn once: try on later shows too.
        if okH and haveW and haveW > 0 then
            headerTries = 99
            log("header row: wants " .. string.format("%.0f", wantW) .. ", has " .. string.format("%.0f", haveW)
                .. ((wantW > haveW + 1) and " - TOO NARROW" or " - fits"))
        elseif not okH then
            headerTries = 99
            log("header row: not measured (" .. tostring(wantW) .. ")")
        end
    end
end
-- d = { keyName, page, rows = farm.seed_rows(...), note } or nil to close.
function M.show_control(d, iconPath, _rowsText)   -- 0.13.4: rowsText no longer used (Mounds = count)
    if not M.ensure() then return false end
    if not control or not valid(control.widget) then
        local c, e = (function() local ok, r = pcall(build_control); if ok then return r end; return nil, tostring(r) end)()
        if not c then log("control panel UNAVAILABLE - " .. tostring(e)); return false end
        control = c
        log("control panel built (" .. n .. " widgets)")
    end
    if not d then
        if control.shown then vis(control.widget, false); control.shown = false end
        return true
    end
    set(control.closeKey, d.keyName)
    set(control.version, d.version and ("Version " .. d.version) or "")
    if (d.status or "") ~= "" then set(control.status, d.status); vis(control.status, true) else vis(control.status, false) end
    local lt = logo_texture()
    if lt then pcall(function() control.logo:SetBrushFromTexture(lt, false) end); vis(control.logoBox, true)
    else vis(control.logoBox, false) end
    set(control.page, d.page)
    for pg, e in pairs(control.tabs) do
        set_active(e, pg == d.page)
    end
    local seeds, layout = d.page == "Seeds", d.page == "Layout"
    if seeds then vis_hit(control.seedGrid, true) else vis(control.seedGrid, false) end
    if control.seedHead then if seeds then vis(control.seedHead, true) else vis(control.seedHead, false) end end
    if d.page == "Settings" then vis_hit(control.setGrid, true) else vis(control.setGrid, false) end
    if layout then vis_hit(control.layBox, true) else vis(control.layBox, false) end
    if d.page == "Help" then
        vis(control.helpBox, true)
        for r, row in ipairs(control.helpRows) do
            local x = d.help and d.help[r]
            if x then set(row.head, x.head); set(row.body, x.body); vis(row.head, true); vis(row.body, true)
            else vis(row.head, false); vis(row.body, false) end
        end
        set(control.note, d.note or "")
        finish_show()
        return true
    end
    vis(control.helpBox, false)
    if layout then
        for m, e in pairs(control.layModes) do
            set_active(e, m == (d.choice or d.mode))
        end
        for m, e in pairs(control.layFlips) do
            local on = (m == "x") and d.flipX or ((m == "y") and d.flipY)
            set_active(e, on and true or false)
        end
        for g, e in pairs(control.layGoals) do
            set_active(e, g == d.goal)
        end
        set(control.layUnplaced, d.unplaced or "")
        vis(control.layUnplaced, (d.unplaced or "") ~= "")
        set(control.layLone, d.lone or "")
        vis(control.layLone, (d.lone or "") ~= "")
        local st = d.stage or {}
        set(control.layStage, st.head or "")
        set(control.layStageNow, st.now or "")
        set(control.layStageNext, st.next or "")
        vis(control.layStageNow, (st.now or "") ~= "")
        vis(control.layStageNext, (st.next or "") ~= "")
        set(control.layHead, d.headline or "")
        set(control.layPatches, d.patchesText or "")
        vis(control.layPatches, (d.patchesText or "") ~= "")
        set(control.layDeliver, d.deliverText or "")
        vis(control.layDeliver, (d.deliverText or "") ~= "")
        local dr = d.deliverRows or {}
        vis(control.dlvGrid, #dr > 0)
        -- Down then across: perList = rows in each list, so the lists come out even.
        local perList = math.max(1, math.ceil(#dr / DLV_GROUPS))
        for i, row in ipairs(control.dlvRows) do
            local g, r = (i - 1) // DLV_ROWS, (i - 1) % DLV_ROWS + 1
            local x = (r <= perList) and dr[g * perList + r] or nil
            if x then
                set_icon(row.iconBox, row.icon, x.plant and iconPath(x.plant) or nil)
                set(row.name, x.name)
                set(row.normal, (x.normal > 0) and tostring(x.normal) or "-"); color(row.normal, (x.normal > 0) and C.plain or C.muted)
                set(row.mutated, (x.mutated > 0) and tostring(x.mutated) or "-"); color(row.mutated, (x.mutated > 0) and C.plain or C.muted)
                for _, w in ipairs(row.cells) do if w ~= row.iconBox then vis(w, true) end end
            else
                for _, w in ipairs(row.cells) do vis(w, false) end
            end
        end
        -- The drawing: d.draw = farm.map_draw(d, M.MAP_W, M.MAP_H).
        local draw = d.draw or { dots = {}, marks = {} }
        -- 0.11.3 (0.11.2 run: a 648-mound farm drew only 500): past M.DOTS squares,
        -- farm.map_draw puts several mounds in each square, and the caption says so.
        local per = draw.per or 1
        set(control.mapCap, "Seen from above, north up (flip it to match how you face your farm). "
            .. ((per > 1) and ("Your farm is big, so each square is up to " .. per .. " mounds") or "Each square is a mound")
            .. "; the number on a patch is its # in the table.")
        for r, dot in ipairs(control.layDots) do
            local q = draw.dots[r]
            if q then
                pcall(function() dot.slot:SetPosition({ X = q.x, Y = q.y }) end)
                pcall(function() dot.slot:SetSize({ X = q.s, Y = q.s }) end)
                pcall(function() dot.box:SetBrushColor((q.n % 2 == 0) and LAY.dot2 or LAY.dot) end)
                vis(dot.box, true)
            else
                vis(dot.box, false)
            end
        end
        local marks = {}
        for _, q in ipairs(draw.marks) do marks[q.n] = q end
        for r, m in ipairs(control.layMarks) do
            local x, q = d.rows and d.rows[r], marks[r]
            if x and q then
                pcall(function() m.slot:SetPosition({ X = q.x, Y = q.y }) end)
                local mp = x.mapPlant or x.plant
                set_icon(m.iconBox, m.icon, mp and iconPath(mp) or nil)
                set(m.num, tostring(x.n))
                vis(m.box, true)
            else
                vis(m.box, false)
            end
        end
        set(control.layPlanHead, (d.mode == "field")
            and "Recommended Field: Mounds per Crop"
            or "Your Patches: Mounds per Crop")
        for r, b in ipairs(control.layPlan) do
            local x = d.plan and d.plan[r]
            if x then
                set_icon(b.iconBox, b.icon, iconPath(x.plant))
                set(b.name, x.name)
                set(b.size, x.text)
                vis(b.box, true)
            else
                vis(b.box, false)
            end
        end
        if d.plan and #d.plan == 0 then set(control.layPlanHead, (d.mode == "field")
            and "Recommended Field: No Seeds Yet" or "Recommended Patches: No Crops Yet") end
        for r, row in ipairs(control.layRows) do
            local x = d.rows and d.rows[r]
            if x then
                set(row.num, tostring(x.n))
                set_icon(row.iconBox, row.icon, x.plant and iconPath(x.plant) or nil)
                set(row.name, x.name)
                set(row.mounds, tostring(x.mounds))
                local first = x.next and x.next[1]
                set_icon(row.nextIconBox, row.nextIcon, first and iconPath(first.plant) or nil)
                set(row.next, x.nextText or "-")
                for _, w in ipairs(row.cells) do if w ~= row.iconBox then vis(w, true) end end
            else
                for _, w in ipairs(row.cells) do vis(w, false) end
            end
        end
        set(control.note, d.note or "")
        finish_show()
        return true
    end
    if not seeds then
        for r, row in ipairs(control.setRows) do
            local x = d.settings and d.settings[r]
            if x then
                set(row.label, x.label)
                set(row.e.label, x.on and "On" or "Off")
                vis(row.arrowL, x.on and true or false); vis(row.arrowR, not x.on)
                vis_hit(row.box, true)
            else
                vis(row.box, false)
            end
        end
        for r, row in ipairs(control.showRows) do
            local x = d.show and d.show[r]
            if x then
                set(row.label, x.label)
                set(row.value, x.on and "On" or "Off")
                vis(row.arrowL, x.on and true or false); vis(row.arrowR, not x.on)
                vis_hit(row.box, true)
            else
                vis(row.box, false)
            end
        end
        set(control.note, d.note or "")
        finish_show()
        return true
    end
    -- 0.13.4: a crop-row cell and its ghost in the heading grid get the same text.
    local function S(row, k, v)
        set(row[k], v)
        if row.ghost and row.ghost[k] then set(row.ghost[k], v) end
    end
    local function ghosts(row, on)       -- 2 Hidden: laid out, not drawn; 1 Collapsed
        for _, b in ipairs(row.ghostBoxes or {}) do pcall(function() b:SetVisibility(on and 2 or 1) end) end
    end
    for r, row in ipairs(control.rows) do
        local x = d.rows[r]
        if x then
            set_icon(row.iconBox, row.icon, iconPath(x.plant))
            S(row, "name", x.name)
            S(row, "carried", x.unknown and "-" or tostring(x.carried))
            S(row, "stored", x.unknown and "-" or tostring(x.stored or 0))
            S(row, "ground", x.unknown and "-" or tostring(x.groundAll or x.ground or 0))   -- 0.13.4
            S(row, "coming", x.unknown and "-" or tostring(x.coming or 0))
            S(row, "spliced", x.unknown and "-" or tostring(x.splicedHeld or x.spliced or 0))   -- 0.13.4
            S(row, "splicing", x.unknown and "-" or tostring(x.splicing or 0))
            -- 0.7.3 run (Q2): "30 mounds, all empty, 3 rows of 10" read badly.
            -- 0.13.4 (0.13.1 run Q2, the tester: "The text is overlapping"): "5 rows of 20 (100)"
            -- ran into To Fill - with 14 columns this one gets ~13 characters. Now the count
            -- only, then ", N empty" / ", all empty" (15 characters at most). The row sizes
            -- stay on the Layout page. copy review approved.
            local pl = "not planted"
            if x.mounds > 0 then
                pl = tostring(x.mounds)
                if x.unknown or (x.empty and x.empty == x.mounds) then pl = pl .. ", all empty"
                elseif x.empty and x.empty > 0 then pl = pl .. ", " .. x.empty .. " empty" end
            end
            S(row, "planted", pl)
            S(row, "per", (x.perReplant > 0 and not x.unknown) and tostring(x.perReplant) or "-")
            if x.replants == nil then
                S(row, "make", "-"); color(row.make, C.muted)
                S(row, "items", "-"); color(row.items, C.muted)
                S(row, "splice", "-"); color(row.splice, C.muted)
                S(row, "left", "-"); color(row.left, C.muted)
            else
                S(row, "make", tostring(x.short)); color(row.make, (x.short > 0) and C.warn or C.good)
                S(row, "items", tostring(math.ceil((x.short or 0) / 2))); color(row.items, C.plain)
                -- An option, never a warning: plain colour whatever the number.
                S(row, "splice", tostring(x.splice or 0)); color(row.splice, C.secondary)
                S(row, "left", tostring(x.replants)); color(row.left, C.plain)
            end
            for _, w in ipairs(row.cells) do if w ~= row.iconBox then vis(w, true) end end
            ghosts(row, true)
        else
            for _, w in ipairs(row.cells) do vis(w, false) end
            ghosts(row, false)
        end
    end
    set(control.note, d.note or "")
    finish_show()
    return true
end
function M.control_shown() return control ~= nil and control.shown == true end

-- 0.8: clicks on the control panel's buttons. A click = pressed on the last poll,
-- released now, mouse still over it. Returns a list of button ids.
function M.poll_clicks()
    local out = {}
    if not (control and control.shown and valid(control.widget)) then return out end
    for _, e in ipairs(control.buttons) do
        local okP, pr = pcall(function() return e.btn:IsPressed() end)
        local okH, hv = pcall(function() return e.btn:IsHovered() end)
        pr = okP and pr == true; hv = okH and hv == true
        if e.wasPressed and not pr and hv then out[#out + 1] = e.id end
        e.wasPressed = pr
    end
    return out
end

-- 0.8 (tester: "Option 1: F6 frees mouse"): while the control panel is
-- open the mouse belongs to it, UIOnly input (LYFProbe 0.11: clicks worked, game
-- keys stopped, GameOnly restored control). Returns true when the call worked.
local mouseTaken = false
function M.set_mouse(on)
    local pc = player_controller()
    local lib = class("/Script/UMG.Default__WidgetBlueprintLibrary")
    if not (pc and lib) then return false, "no player controller" end
    if on then
        if not (control and valid(control.widget)) then return false, "no control panel" end
        local ok, e = pcall(function()
            pc.bShowMouseCursor = true
            lib:SetInputMode_UIOnlyEx(pc, control.widget, 0)
        end)
        mouseTaken = ok
        return ok, e
    end
    local ok, e = pcall(function()
        pc.bShowMouseCursor = false
        lib:SetInputMode_GameOnly(pc)
    end)
    mouseTaken = false
    return ok, e
end
function M.mouse_taken() return mouseTaken end

-- 0.8: the side panel can be switched off in Settings.
function M.hide_farm()
    if farm and valid(farm.widget) then vis(farm.widget, false); farm.shown = false end
end

-- 0.9.5: while one of the game's menus is open (pause, inventory, map, storage,
-- crafting: LYFProbe 0.13), the side panel AND the card are COVERED:
-- collapsed, whatever main.lua asks to show. Their content keeps updating, and
-- each comes back as it was when the menu closes. Returns true when it changed.
local covered = false
function M.set_covered(on)
    on = on == true
    if on == covered then return false end
    covered = on
    if farm and valid(farm.widget) then vis(farm.widget, farm.shown == true and not on) end
    if mound and valid(mound.widget) then vis(mound.widget, mound.shown == true and not on) end
    return true
end
function M.covered() return covered end

local function build(fn, name)
    local ok, res = pcall(fn)
    if ok then return res end
    return nil, name .. ": " .. tostring(res)
end

function M.ensure()
    if M.available == false then return false end
    if farm and valid(farm.widget) and mound and valid(mound.widget) then return true end
    if not player_controller() then return false end      -- too early; retry later
    log("building panels")
    -- 0.7.3 run (Q4): after a reload the cached textures were stale and every
    -- icon drew white. New panels mean a new world: look the textures up again.
    textures, texLogged, keeper = {}, {}, nil
    logoTex, outfit = nil, nil   -- 0.11.0: the logo and the font are looked up again too
    local f, e1 = build(build_farm, "farm panel")
    if not f then M.available, M.reason = false, e1; log("UNAVAILABLE - " .. e1); return false end
    local m, e2 = build(build_mound, "mound card")
    if not m then M.available, M.reason = false, e2; log("UNAVAILABLE - " .. e2); return false end
    farm, mound = f, m
    keeper = { box = m.keep, tree = m.tree, n = 0 }
    M.available = true
    log("panels built (" .. n .. " widgets)")
    return true
end

-- 0.11.5 (tester, 0.11.4 run: "a box under the settings buttons to check/uncheck what
-- shows on the panel"; "All seven"): which parts of the side panel show. Set by
-- main.lua from settings.txt; a change redraws the panel and the seeds list from what
-- they last showed, so it takes effect at once.
local show = { day = true, chips = true, yield = true, harvest = true, water = true, note = true, seeds = true }
function M.set_show(t)
    for k in pairs(show) do if t[k] ~= nil then show[k] = t[k] and true or false end end
    if farm and valid(farm.widget) and farm.shown and farm.lastD then
        pcall(M.show_farm, farm.lastD, farm.lastIcon, farm.lastWater)
        pcall(M.show_seeds, farm.lastSd, farm.lastIcon)
    end
end
-- d = farm.panel_data(...)
function M.show_farm(d, iconPath, waterIcon)
    if not M.ensure() then return false end
    farm.lastD, farm.lastIcon, farm.lastWater = d, iconPath, waterIcon
    farm.shown = true
    vis(farm.widget, not covered)
    -- 0.11.0: a farm with no crops has no day to read (the day comes from the crops).
    if show.day and d.day and d.day > 0 then set(farm.day, "Day " .. tostring(d.day)); vis(farm.day, true) else vis(farm.day, false) end
    vis(farm.chipsBox, show.chips)
    vis(farm.heads.Yield, show.yield); vis(farm.heads.Harvest, show.harvest); vis(farm.heads.Water, show.water)
    for i, ch in ipairs(farm.chips) do
        local c = d.chips[i]
        if c then
            local pal = C.chip[c.kind] or C.chip.good
            pcall(function() ch.box:SetBrushColor(pal.bg) end)
            color(ch.text, pal.fg); set(ch.text, c.text); vis(ch.box, true)
        else vis(ch.box, false) end
    end
    for r, row in ipairs(farm.rows) do
        local p = d.rows[r]
        if p then
            set_icon(row.iconBox, row.icon, iconPath(p.plant))
            set(row.name, p.name); color(row.name, C.plain)
            set(row.yield, p.yield.text); color(row.yield, C[p.yield.kind] or C.plain)
            set(row.harvest, p.harvest.text); color(row.harvest, C[p.harvest.kind] or C.plain)
            set(row.water, p.water.text); color(row.water, C[p.water.kind] or C.plain)
            for _, w in ipairs(row.cells) do if w ~= row.iconBox and w ~= row.wBox then vis(w, true) end end
            if p.water.icon and show.water then set_icon(row.wBox, row.wIcon, waterIcon) else vis(row.wBox, false) end
            vis(row.yield, show.yield); vis(row.harvest, show.harvest); vis(row.water, show.water)
        else
            for _, w in ipairs(row.cells) do vis(w, false) end
        end
    end
    if d.note and show.note then set(farm.note, d.note); vis(farm.note, true) else vis(farm.note, false) end
    return true
end

-- 0.11.0: the seeds-to-replant list under the side panel. sd = { rows =
-- farm.seeds_needed(...).rows, note } or nil to hide the section.
function M.show_seeds(sd, iconPath)
    if not M.ensure() or not farm.seedBox then return false end
    farm.lastSd = sd
    if not sd or not show.seeds then vis(farm.seedBox, false); return true end
    for r, row in ipairs(farm.seedRows) do
        local x = sd.rows[r]
        if x then
            set_icon(row.iconBox, row.icon, iconPath(x.plant))
            set(row.name, x.name)
            set(row.carried, tostring(x.carried))
            set(row.stored, tostring(x.stored))
            set(row.spliced, tostring(x.spliced or 0))
            set(row.extract, tostring(x.extract)); color(row.extract, (x.extract > 0) and C.warn or C.good)
            set(row.splice, tostring(x.splice or 0))   -- 0.11.10: an option, plain colour
            for _, w in ipairs(row.cells) do if w ~= row.iconBox then vis(w, true) end end
        else
            for _, w in ipairs(row.cells) do vis(w, false) end
        end
    end
    set(farm.seedNote, sd.note or ""); vis(farm.seedNote, (sd.note or "") ~= "")
    vis(farm.seedBox, true)
    return true
end

-- md = farm.mound_data(...) or nil to hide
function M.show_mound(md, iconPath, waterIcon)
    if not M.ensure() then return false end
    if not md then
        if mound.shown then vis(mound.widget, false); mound.shown = false end
        return true
    end
    set_icon(mound.iconBox, mound.icon, md.plant and iconPath(md.plant) or nil)
    set(mound.title, md.title)
    if md.effect then set(mound.effect, md.effect.text); color(mound.effect, C[md.effect.kind] or C.plain); vis(mound.effect, true)
    else vis(mound.effect, false) end
    set(mound.soil, md.soil)
    if md.harvest and md.water then
        set(mound.harvest, md.harvest.text); color(mound.harvest, C[md.harvest.kind] or C.plain)
        set(mound.water, md.water.text); color(mound.water, C[md.water.kind] or C.plain)
        set_icon(mound.wBox, mound.wIcon, waterIcon)
        vis(mound.status, true)
    else vis(mound.status, false) end
    local function fill(cells, list)
        for i, c in ipairs(cells) do
            local item = list[i]
            if item then
                set(c.text, item.name)
                set_icon(c.box, c.img, iconPath(item.plant))
                vis(c.cell, true)
            else vis(c.cell, false) end
        end
    end
    if md.next then
        set(mound.nextText, md.next.text)
        set_icon(mound.nextBox, mound.nextIcon, iconPath(md.next.plant))
        vis(mound.nextLine, true)
    else vis(mound.nextLine, false) end
    fill(mound.high, md.high)
    fill(mound.mutate, md.mutate)
    if not mound.shown then vis(mound.widget, not covered); mound.shown = true end
    return true
end

-- Offline tests only (_devtools/test_ui_keeper.lua): the two root widgets.
function M._roots() return farm and farm.widget, mound and mound.widget end

-- For the offline checks only (_devtools/test_ui_keeper.lua).
M._scroll_art, M._button_art = scroll_art, button_art
return M
