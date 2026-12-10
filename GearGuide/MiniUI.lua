local _, ns = ...

-- Compact, quest-tracker sized list of the best gear pieces for the player's level.
-- In a zone/instance where recommended items can be obtained it switches to a zone view
-- ("In <zone>": those items and where they come from), and can pop up on its own there.
-- Public: ns:ShowMini(), ns:HideMini(), ns:ToggleMini(), ns:SetMiniCount(n), ns:RefreshMini(),
--         ns:SetMiniAutoPopup(on), ns:SetMiniOpacity(0..1), ns:SetMiniScale(0.6..1.6),
--         ns:SetMiniHoverMode(on)

local WIDTH = 300     -- room for the zone view's source column and the header buttons
local HEADER_H = 28   -- fits the 20px header buttons with 4px margins
local ROW_H = 24      -- bar rows (Skin:BarRow): 3px quality bar, 24px icon
local ROW_GAP = 2
local PITCH = ROW_H + ROW_GAP
local PAD = 4
local MAX_ROWS = 20   -- visible rows (the +/- count sets the window height)
local LIST_MAX = 60   -- items fetched; the mouse wheel scrolls through those beyond the visible rows
local FONT_SIZE = 11
-- Background opacity (options menu or /gg mini opacity). Only the backdrop, frame edge, header band
-- and row stripes fade; text and icons stay readable.
local OPACITY_STEPS = { 1, 0.85, 0.7, 0.55, 0.4, 0.25, 0 }
-- Hover mode: header and background fade out unless the mouse is over the tracker, its options
-- menu is open, or the main window is open. Only the item rows stay.
local FADE_PER_SEC = 6     -- full fade in about 0.17 s
local HOVER_POLL = 0.05
local chrome = 1           -- 0 = header/background hidden, 1 = shown; fades in between

local SLOT_W, ZONE_SRC_W = 52, 104                   -- right-side dim column: slot / zone source

local frame          -- created lazily on first ShowMini
local rows = {}
local zoneMode = false     -- showing "In <zone>" picks instead of the top picks
local autoOpened = false   -- the mini was opened by the zone auto-popup (not by the user)
local list = {}            -- every pick currently listed (up to LIST_MAX)
local offset = 0           -- scroll position: index of the first visible pick, minus one

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function color(key)
    local c = ns.Skin.C[key]
    return c[1] or c.r, c[2] or c.g, c[3] or c.b, c[4] or c.a or 1
end

local function clampCount(n)
    n = math.floor(tonumber(n) or 10)
    if n < 1 then n = 1 elseif n > MAX_ROWS then n = MAX_ROWS end
    return n
end

local function simpleTooltip(owner, title, line)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(title)
    if line then GameTooltip:AddLine(line, 1, 1, 1, true) end
    GameTooltip:Show()
end

local function addTooltip(button, title, lineFn)
    button:HookScript("OnEnter", function(self)
        simpleTooltip(self, title, lineFn and lineFn())
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function savePosition(f)
    local point, _, relPoint, x, y = f:GetPoint(1)
    local db = GearGuideDB.mini
    db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
end

local MIN_SCALE, MAX_SCALE = 0.6, 1.6
local function miniScale()
    return math.max(MIN_SCALE, math.min(MAX_SCALE, tonumber(GearGuideDB.mini.scale) or 1))
end

local function restorePosition(f)
    local db = GearGuideDB.mini
    f:ClearAllPoints()
    if db.point then
        f:SetPoint(db.point, UIParent, db.relPoint or db.point, db.x or 0, db.y or 0)
    else
        f:SetPoint("RIGHT", UIParent, "RIGHT", -80, 120)
    end
end

-- Where in the zone, short: "Old Serra'kis" (drop), "Vendor: X", "Quest: Y", ...
local SOURCE_PREFIX = { vendor = "Vendor: ", quest = "Quest: ", craft = "Crafted: " }
local function zoneSourceText(src)
    if type(src) ~= "table" then return "" end
    local text = src.t == "world" and "World drop" or ((SOURCE_PREFIX[src.t] or "") .. (src.n or "?"))
    if src.dc then text = text .. " " .. ns.FormatChance(src.dc) end
    return text
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
-- The enchants row: each piece you wear that has no enchant or a weak one, and the best one.
local function enchantsTooltip(row)
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOPRIGHT", frame, "TOPLEFT", -6, 0)
    GameTooltip:AddLine("Enchants to improve", 1, 1, 1)
    for _, t in ipairs(row.pick.enchants) do
        local a = t.advice
        GameTooltip:AddDoubleLine(string.format("%s: %s", t.label, ns:EnchantName(a.best.id)),
            string.format("+%.1f", a.gain), 1, 0.82, 0, 0.4, 1, 0.4)
        GameTooltip:AddLine("   now: " .. (a.current and ns:EnchantName(a.current) or "no enchant"), 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine("Click: the Recommended tab's Enchants section", 0.4, 1, 0.6)
    GameTooltip:Show()
end

local function rowOnEnter(row)
    if not row.pick then return end
    if row.pick.enchants then enchantsTooltip(row) return end
    ns:ShowItemTooltip(row, row.pick.id, {
        score = row.pick.score, delta = row.pick.delta, beside = frame,  -- outside the tracker, never over it
    })
    local src = row.pick.zoneSource
    if type(src) == "table" and GameTooltip:IsOwned(row) then
        GameTooltip:AddLine("Here: " .. ns.FormatSource(src), 1, 0.82, 0, true)
        if ns.HasLocation and ns.HasLocation(src) then
            GameTooltip:AddLine("Ctrl-click: show on the map", 0.4, 1, 0.6)
        end
        GameTooltip:Show()
    end
end

local function rowOnLeave(row)
    ns:HideItemTooltip()
end

local function rowOnClick(row)
    local pick = row.pick
    if not pick then return end
    if pick.enchants then
        ns:ShowWindow("recommended")
        return
    end
    if IsAltKeyDown and IsAltKeyDown() then
        ns:ToggleFavorite(pick.id)  -- Core refreshes the tracker (favorites are listed first)
        return
    end
    if IsShiftKeyDown() then
        local link = select(2, ns.GetItemInfo(pick.id))
        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        return
    end
    if IsControlKeyDown and IsControlKeyDown() and type(pick.zoneSource) == "table" then
        ns:ShowSourceOnMap(pick.zoneSource)
        return
    end
    ns:ShowItem(pick.id)
end

local function createRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, -(HEADER_H + PAD + (index - 1) * PITCH))
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -PAD, -(HEADER_H + PAD + (index - 1) * PITCH))
    row:RegisterForClicks("LeftButtonUp")
    ns.Skin:BarRow(row, ROW_H)   -- quality bar, full-height icon, dark gradient, hover
    if row.barBg then row.barBg:SetAlpha(tonumber(GearGuideDB.mini.opacity) or 1) end  -- background opacity

    -- Right side: [slot] [mark] [+delta]
    row.delta = ns.Skin:Text(row, FONT_SIZE, "upgrade")
    row.delta:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.delta:SetWidth(34)
    row.delta:SetJustifyH("RIGHT")

    row.mark = ns.Skin:Text(row, 10)
    row.mark:SetPoint("RIGHT", row.delta, "LEFT", -2, 0)
    row.mark:SetWidth(18)
    row.mark:SetJustifyH("CENTER")

    row.slot = ns.Skin:Text(row, 10, "textDim")
    row.slot:SetPoint("RIGHT", row.mark, "LEFT", -2, 0)
    row.slot:SetWidth(SLOT_W)
    row.slot:SetJustifyH("RIGHT")
    row.slot:SetWordWrap(false)

    row.contentX = row.barContentX or (ROW_H + 11)

    -- Favorite star in front of the name (only on favorite rows; display only).
    row.star = row:CreateTexture(nil, "OVERLAY")
    row.star:SetSize(12, 12)
    row.star:SetPoint("LEFT", row, "LEFT", row.contentX - 2, 0)
    row.star:SetTexture(ns.Skin.STAR)
    row.star:Hide()

    row.name = ns.Skin:Text(row, FONT_SIZE + 1)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetShadowColor(0, 0, 0, 1)
    row.nameShifted = "init"  -- forces the first anchor in fillRow

    row:SetScript("OnEnter", rowOnEnter)
    row:SetScript("OnLeave", rowOnLeave)
    row:SetScript("OnClick", rowOnClick)
    return row
end

-- Uncached items show the "?" icon; ask for them and re-fill the rows when they arrive.
local pendingIcons = {}
local iconRefreshPending = false

local function rowIcon(id)
    local icon = ns.ItemIcon(id)
    if icon == ns.QUESTION_ICON then
        pendingIcons[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(id)
        else
            ns.GetItemInfo(id)
        end
    end
    return icon
end

local function fillRow(row, pick)
    row.pick = pick
    if pick.enchants then  -- "Enchant 3 pieces": missing or weak enchants on what you wear (Enchants.lua)
        local n = #pick.enchants
        row.mark:SetText("")
        row:SetBarQuality(nil, "accent")
        row:SetBarIcon(ns.ENCHANT_ICON)
        row:SetBarDimmed(false)
        row.star:SetShown(false)
        if row.nameShifted ~= false then
            row.nameShifted = false
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", row, "LEFT", row.contentX, 0)
            row.name:SetPoint("RIGHT", row.slot, "LEFT", -4, 0)
        end
        row.name:SetText(string.format("Enchant %d piece%s", n, n == 1 and "" or "s"))
        row.name:SetTextColor(color("text"))
        row.slot:SetWidth(SLOT_W)
        row.slot:SetText(n == 1 and pick.enchants[1].label or "")
        row.delta:SetText(string.format("+%.1f", pick.gain))
        row:Show()
        return
    end
    local item = pick.item or ns:GetItem(pick.id) or {}
    row.mark:SetText(ns:CompletionMarkup(pick.id))
    row:SetBarQuality(item.q)
    row:SetBarIcon(rowIcon(pick.id))
    local done = ns:GetCompletion(pick.id, ns:GetPlayerClass()) == "done"
    row:SetBarDimmed(done)
    local fav = pick.favorite and true or false
    row.star:SetShown(fav)
    if row.nameShifted ~= fav then  -- make room for the star
        row.nameShifted = fav
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row, "LEFT", row.contentX + (fav and 13 or 0), 0)
        row.name:SetPoint("RIGHT", row.slot, "LEFT", -4, 0)
    end
    row.name:SetText(item.n or ("item:" .. pick.id))
    row.name:SetTextColor(color(done and "textDim" or "text"))
    if pick.zoneSource then
        row.slot:SetWidth(ZONE_SRC_W)  -- zone view: where in this zone instead of the slot
        row.slot:SetText(zoneSourceText(pick.zoneSource))
    else
        row.slot:SetWidth(SLOT_W)
        row.slot:SetText(pick.groupLabel or (item.eq and ns.SlotLabel(item.eq)) or "")
    end
    if pick.delta and pick.delta > 0 then
        row.delta:SetText(string.format("+%.1f", pick.delta))
    else
        row.delta:SetText("")
    end
    row:Show()
end

local iconEvents = CreateFrame("Frame")
iconEvents:RegisterEvent("GET_ITEM_INFO_RECEIVED")
iconEvents:SetScript("OnEvent", function(_, _, itemID)
    itemID = tonumber(itemID)
    if not itemID or not pendingIcons[itemID] then return end
    pendingIcons[itemID] = nil
    if iconRefreshPending or not frame or not frame:IsShown() then return end
    iconRefreshPending = true
    C_Timer.After(0.2, function()
        iconRefreshPending = false
        if not frame or not frame:IsShown() then return end
        -- Re-fill the rows already shown; no need to rebuild the picks.
        for _, row in ipairs(rows) do
            if row.pick and row:IsShown() then fillRow(row, row.pick) end
        end
    end)
end)

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local function opacity()
    local o = tonumber(GearGuideDB.mini.opacity)
    if not o then return 1 end
    return math.max(0, math.min(1, o))
end

local function applyOpacity()
    local o = opacity() * chrome
    -- Fully hidden: drop the backdrop itself. Its 1px edge doesn't reliably honor the color's
    -- alpha in the game client, so a 0-alpha border color alone can leave the outline visible.
    if frame.SetBackdrop then
        local cleared = rawget(frame, "ggNoBackdrop")
        if o <= 0 and not cleared then
            frame:SetBackdrop(nil)
            frame.ggNoBackdrop = true
        elseif o > 0 and cleared then
            ns.Skin:SetBackdrop(frame, "bg", "edge")
            frame.ggNoBackdrop = nil
        end
        local r, g, b, a = color("bg")  -- no-op while cleared
        frame:SetBackdropColor(r, g, b, a * o)
        r, g, b, a = color("edge")
        frame:SetBackdropBorderColor(r, g, b, a * o)
    elseif rawget(frame, "ggFlat") then
        for _, t in pairs(frame.ggFlat) do t:SetAlpha(o); t:SetShown(o > 0) end
    end
    for _, t in ipairs(frame.vignette or {}) do t:SetShown(o > 0) end
    for _, t in ipairs(frame.vignette or {}) do t:SetAlpha(o) end
    frame.headerBg:SetAlpha(o)
    frame.track:SetAlpha(o)
    for _, row in ipairs(rows) do
        if row.barBg then row.barBg:SetAlpha(o) end
    end
    frame.header:SetAlpha(chrome)
    frame.header:SetShown(chrome > 0)  -- hidden: its buttons can't be clicked by accident
end

local function chromeWanted()
    if not GearGuideDB.mini.hoverMode then return true end
    if rawget(frame, "dragging") then return true end
    if frame.IsMouseOver and frame:IsMouseOver() then return true end
    if frame.menuBtn and frame.menuBtn:IsOpen() then return true end
    local main = rawget(_G, "GearGuideFrame")
    return main ~= nil and main:IsShown() and true or false
end

-- Runs while the tracker is shown (OnUpdate), throttled: moves `chrome` toward its target.
local hoverElapsed = 0
local function updateChrome(dt)
    hoverElapsed = hoverElapsed + (dt or 0)
    local fading = chrome > 0 and chrome < 1
    if not fading and hoverElapsed < HOVER_POLL then return end  -- idle: check ~20 times a second
    local step = hoverElapsed * FADE_PER_SEC                       -- mid-fade: every frame
    hoverElapsed = 0
    local target = chromeWanted() and 1 or 0
    if chrome == target then return end
    if target > chrome then chrome = math.min(target, chrome + step) else chrome = math.max(target, chrome - step) end
    applyOpacity()
end

-- The mouse-over check only runs in hover mode (otherwise the chrome is always shown: chrome = 1).
local function syncChromeWatch(f)
    f = f or frame
    if not f then return end
    if GearGuideDB.mini.hoverMode then
        f:SetScript("OnUpdate", function(_, dt) updateChrome(dt) end)
    else
        f:SetScript("OnUpdate", nil)
    end
end

local function updateHeader()
    local db = GearGuideDB.mini
    frame.countText:SetText(tostring(db.count))
    if db.count <= 1 then frame.minus:Disable() else frame.minus:Enable() end
    if db.count >= MAX_ROWS then frame.plus:Disable() else frame.plus:Enable() end
    applyOpacity()
    if frame.menuBtn then frame.menuBtn:Refresh() end
end

local function createFrame()
    local f = CreateFrame("Frame", "GearGuideMiniFrame", UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, HEADER_H + PAD * 2 + ROW_H)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    -- Same warm backdrop + 1px warm edge as the main window, with a lighter vignette, no watermark.
    ns.Skin:WindowBackdrop(f, { vignette = 22 })
    f:Hide()

    -- Header: drag handle + controls
    local header = CreateFrame("Frame", nil, f)
    f.header = header
    ns.Skin:PlaceHeader(f)  -- inside the window border
    header:SetHeight(HEADER_H)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f.dragging = true; f:StartMoving() end)
    header:SetScript("OnDragStop", function()
        f.dragging = false
        f:StopMovingOrSizing()
        savePosition(f)
    end)
    f.header = header

    local headerBg = header:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()
    headerBg:SetColorTexture(color("header"))
    f.headerBg = headerBg

    local title = ns.Skin:Text(header, 12, "accent")
    title:SetPoint("LEFT", header, "LEFT", 8, 0)
    title:SetWordWrap(false)
    title:SetText("GearGuide")
    f.title = title

    local BTN = 20
    local close = ns.Skin:IconButton(header, "x", BTN)
    close:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    close:SetScript("OnClick", function() ns:HideMini() end)
    addTooltip(close, "Close", function() return "Reopen with /gg mini or Shift-click the minimap icon." end)

    -- Settings and actions live in one menu, so the header keeps room for the zone name.
    local menu = ns.Skin:MenuButton(header, "", BTN, {
        tooltip = { "Options", "Open the main window, hide acquired items, auto-open in zones, background opacity." },
        getItems = function() return ns:MiniMenuItems() end,
        onSelect = function(value) ns:MiniMenuSelect(value) end,
    })
    menu:SetPoint("RIGHT", close, "LEFT", -4, 0)
    for i = 1, 3 do  -- three-line "hamburger" glyph from 1px-tall textures
        local line = menu:CreateTexture(nil, "OVERLAY")
        line:SetSize(10, 2)
        line:SetPoint("CENTER", 0, 4 - (i - 1) * 4)
        line:SetColorTexture(color("text"))
    end
    f.menuBtn = menu

    local plus = ns.Skin:IconButton(header, "+", BTN)
    plus:SetPoint("RIGHT", menu, "LEFT", -8, 0)
    plus:SetScript("OnClick", function() ns:SetMiniCount(GearGuideDB.mini.count + 1) end)
    addTooltip(plus, "Show more rows", function() return "Scroll with the mouse wheel to see the rest of the list." end)
    f.plus = plus

    local countText = ns.Skin:Text(header, FONT_SIZE, "text")
    countText:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    countText:SetWidth(18)
    countText:SetJustifyH("CENTER")
    f.countText = countText

    local minus = ns.Skin:IconButton(header, "-", BTN)
    minus:SetPoint("RIGHT", countText, "LEFT", -4, 0)
    minus:SetScript("OnClick", function() ns:SetMiniCount(GearGuideDB.mini.count - 1) end)
    addTooltip(minus, "Show fewer rows", function() return "Scroll with the mouse wheel to see the rest of the list." end)
    f.minus = minus
    title:SetPoint("RIGHT", minus, "LEFT", -8, 0)  -- long zone names truncate

    -- One-line note when there is nothing to list
    local note = ns.Skin:Text(f, FONT_SIZE, "textDim")
    note:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, -(HEADER_H + PAD))
    note:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 4, -(HEADER_H + PAD))
    note:SetHeight(ROW_H)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(false)
    note:Hide()
    f.note = note

    -- Scrolling: the mouse wheel anywhere over the tracker (rows don't take wheel input, so it
    -- reaches the frame). A 2px thumb in the right padding shows the position; no extra width.
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) ns:ScrollMini(-delta) end)
    local track = f:CreateTexture(nil, "ARTWORK")
    track:SetWidth(2)
    track:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -(HEADER_H + PAD))
    track:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, PAD)
    track:SetColorTexture(1, 1, 1, 0.08)
    f.track = track
    local thumb = f:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(2)
    thumb:SetColorTexture(color("accent"))
    f.thumb = thumb
    -- Click or drag the scroll bar (f.visibleRows: rows shown, set by updateScrollbar).
    local grip = ns.Skin:ScrollGrip(f, thumb, {
        idle = "accent",
        get = function()
            local most = #list - (f.visibleRows or 0)
            return most > 0 and offset / most or 0
        end,
        set = function(fr)
            local target = math.floor(fr * math.max(0, #list - (f.visibleRows or 0)) + 0.5)
            if target ~= offset then ns:ScrollMini(target - offset) end
        end,
        wheel = function(delta) ns:ScrollMini(-delta) end,
    })
    grip:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -(HEADER_H + PAD))
    f.grip = grip

    syncChromeWatch(f)
    f:SetScale(miniScale())  -- before positioning: the saved offsets are in the frame's scaled units
    ns.Skin:RefreshPixels()
    restorePosition(f)
    return f
end

-- Positions the scroll thumb for `visible` rows out of #list; hidden when everything fits.
local function updateScrollbar(visible)
    local total = #list
    frame.visibleRows = visible
    if total <= visible or visible == 0 then
        frame.track:Hide(); frame.thumb:Hide(); frame.grip:Sync()
        return
    end
    local trackH = visible * PITCH - ROW_GAP
    frame.grip:SetHeight(trackH)
    local thumbH = math.max(8, trackH * visible / total)
    local y = (trackH - thumbH) * offset / (total - visible)
    frame.thumb:SetHeight(thumbH)
    frame.thumb:ClearAllPoints()
    frame.thumb:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -(HEADER_H + PAD) - y)
    frame.track:Show(); frame.thumb:Show(); frame.grip:Sync()
end

local function emptyMessage()
    if #ns:AllItemIds() == 0 then
        return "Item database is empty."
    elseif GearGuideDB.mini.hideCompleted then
        return "Nothing left to get at your level."
    end
    return "No recommendations for your level."
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
-- Fills the visible rows from list[offset + 1 ...]. Scrolling only calls this, no re-fetch.
local function render()
    local db = GearGuideDB.mini
    local visible = math.min(db.count, #list)
    offset = math.max(0, math.min(offset, #list - visible))
    local n = visible
    for i = 1, n do
        rows[i] = rows[i] or createRow(frame, i)
        fillRow(rows[i], list[offset + i])
    end
    for i = n + 1, #rows do
        rows[i].pick = nil
        rows[i]:Hide()
    end

    if n == 0 then
        frame.note:SetText(emptyMessage())
        frame.note:Show()
        frame:SetHeight(HEADER_H + PAD * 2 + ROW_H + 2)
    else
        frame.note:Hide()
        frame:SetHeight(HEADER_H + PAD * 2 + n * PITCH - ROW_GAP + 2)
    end

    updateScrollbar(n)

    -- Keep the tooltip in sync if the list changed (or scrolled) under the cursor.
    for i = 1, n do
        if rows[i]:IsMouseOver() and GameTooltip:IsOwned(rows[i]) then rowOnEnter(rows[i]) end
    end
end

function ns:RefreshMini()
    if not frame or not frame:IsShown() then return end
    local db = GearGuideDB.mini
    db.count = clampCount(db.count)
    updateHeader()

    -- Zone view when recommended items can be obtained right here; otherwise the top picks.
    local picks, zoneName = {}, nil
    if self.GetZonePicks then picks, zoneName = self:GetZonePicks(LIST_MAX) end
    picks = picks or {}
    local wasZone = zoneMode
    zoneMode = #picks > 0
    if zoneMode then
        frame.title:SetText("In " .. (zoneName or "this zone"))
    else
        frame.title:SetText("GearGuide")
        picks = self:GetTopPicks(LIST_MAX, db.hideCompleted) or {}
        -- Pieces you wear with no enchant or a weak one: one row on top (the marks setting hides it).
        if self.EnchantTodo and self:EnchantMarksEnabled() then
            local ok, todo, gain = pcall(self.EnchantTodo, self)
            if ok and todo and todo[1] then table.insert(picks, 1, { enchants = todo, gain = gain }) end
        end
    end
    if zoneMode ~= wasZone then offset = 0 end  -- a different list: start at its top
    list = picks
    render()  -- clamps the scroll position to the new list
end

-- delta: +1 scrolls down a row, -1 up.
function ns:ScrollMini(delta)
    if not frame or not frame:IsShown() then return end
    local before = offset
    offset = offset + delta
    render()
    return offset ~= before
end

local function showFrame()
    if not frame then frame = createFrame() end
    frame:Show()
end

local function hideFrame()
    if frame then frame:Hide() end
    for k in pairs(pendingIcons) do pendingIcons[k] = nil end
    for _, row in ipairs(rows) do
        if GameTooltip:IsOwned(row) then ns:HideItemTooltip() break end
    end
end

function ns:ShowMini()
    autoOpened = false  -- the user's choice wins over the auto-popup
    GearGuideDB.mini.shown = true
    showFrame()
    self:RefreshMini()
    if self.RefreshUI then self:RefreshUI() end  -- keep the main window's "Mini" button in sync
end

function ns:HideMini()
    autoOpened = false
    GearGuideDB.mini.shown = false
    hideFrame()
    if self.RefreshUI then self:RefreshUI() end
end

function ns:ToggleMini()
    if frame and frame:IsShown() then self:HideMini() else self:ShowMini() end
end

function ns:SetMiniCount(n)
    GearGuideDB.mini.count = clampCount(n)
    self:RefreshMini()
end

---------------------------------------------------------------------------
-- Zone auto-popup
---------------------------------------------------------------------------
local zoneTimer
local popupDeferred = false   -- entered a zone with picks during combat: pop up afterwards

local function ready()
    return GearGuideDB ~= nil and GearGuideDB.mini ~= nil and GearGuideCharDB ~= nil and ns.GetZonePicks ~= nil
end

local function zoneHasPicks()
    local ok, picks = pcall(ns.GetZonePicks, ns, 1)
    return ok and type(picks) == "table" and #picks > 0
end

-- Battlegrounds and arenas: the tracker gets out of the way on entry and comes back on exit if
-- the player had it open (GearGuideDB.mini.shown is the player's choice and is never touched).
-- Only the transition hides it, so reopening it mid-match sticks until the next entry.
local wasPvP = false
local function inPvP()
    if not IsInInstance then return false end
    local _, kind = IsInInstance()
    return kind == "pvp" or kind == "arena"
end

local function handlePvP()
    local pvp = inPvP() and GearGuideDB.mini.pvpHide ~= false
    if pvp and not wasPvP then
        autoOpened, popupDeferred = false, false
        hideFrame()
    elseif not pvp and wasPvP and GearGuideDB.mini.shown and not (frame and frame:IsShown()) then
        showFrame()
        ns:RefreshMini()
    end
    wasPvP = pvp
    return pvp
end

-- Where the last zone check ran: walking in and out of buildings (ZONE_CHANGED_INDOORS) usually
-- keeps the zone, and then there is nothing to check again.
local lastZone
local function zoneSignature()
    local name, mapID, inInstance = ns:CurrentZone()
    return tostring(name) .. "|" .. tostring(mapID) .. "|" .. tostring(inInstance)
end

-- Runs (debounced) after zone changes and when combat ends.
function ns:CheckMiniZone()
    if not ready() then return end
    lastZone = zoneSignature()
    if handlePvP() then return end  -- no zone view or auto-popup in battlegrounds/arenas
    local shown = frame and frame:IsShown()
    if shown and not autoOpened then
        self:RefreshMini()      -- the user's tracker: just switch between zone view and top picks
        return
    end
    local has = zoneHasPicks()
    if shown then               -- auto-opened: follow the zone
        if has then
            self:RefreshMini()
        else
            autoOpened = false
            hideFrame()         -- mini.shown was never set, nothing to persist
        end
        return
    end
    if has and GearGuideDB.mini.autoPopup then
        if InCombatLockdown and InCombatLockdown() then
            popupDeferred = true
            return
        end
        showFrame()             -- not persisted: GearGuideDB.mini.shown stays false
        autoOpened = true
        self:RefreshMini()
    end
end

local function scheduleZoneCheck(delay)
    if zoneTimer then zoneTimer:Cancel() end
    zoneTimer = C_Timer.NewTimer(delay or 1, function()  -- zone name/map settle after loading
        zoneTimer = nil
        ns:CheckMiniZone()
    end)
end

-- Options menu (header button): actions, toggles and the opacity steps.
function ns:MiniMenuItems()
    local db = GearGuideDB.mini
    local items = {
        { value = "open", text = "Open main window" },
        { value = "settings", text = "All settings..." },
        { value = "done", text = "Hide acquired items", checked = db.hideCompleted and true or false, keepOpen = true },
        { value = "auto", text = "Auto-open in zones with upgrades", checked = db.autoPopup and true or false, keepOpen = true },
        { value = "hover", text = "Hover mode (header and background on mouse-over)", checked = db.hoverMode and true or false, keepOpen = true },
        { value = "opacity", text = "Background opacity", header = true },
    }
    local cur, best = opacity(), nil
    for _, step in ipairs(OPACITY_STEPS) do  -- mark the step closest to the current value
        if not best or math.abs(step - cur) < math.abs(best - cur) then best = step end
    end
    for _, step in ipairs(OPACITY_STEPS) do
        items[#items + 1] = { value = step, text = "    " .. math.floor(step * 100 + 0.5) .. "%",
                              checked = (step == best), keepOpen = true }
    end
    return items
end

function ns:MiniMenuSelect(value)
    if value == "open" then
        ns:ToggleWindow()
    elseif value == "settings" then
        ns:ShowWindow("settings")
    elseif value == "done" then
        GearGuideDB.mini.hideCompleted = not GearGuideDB.mini.hideCompleted
        ns:RefreshMini()
    elseif value == "auto" then
        ns:SetMiniAutoPopup(not GearGuideDB.mini.autoPopup)
    elseif value == "hover" then
        ns:SetMiniHoverMode(not GearGuideDB.mini.hoverMode)
    elseif type(value) == "number" then
        ns:SetMiniOpacity(value)
    end
end

function ns:SetMiniHoverMode(on)
    GearGuideDB.mini.hoverMode = on and true or false
    if not on then chrome = 1 end
    if frame then
        if on and not chromeWanted() then chrome = 0 end  -- turning it on away from the tracker: hide now
        applyOpacity()
        syncChromeWatch()
    end
end

-- Scales the whole tracker (text, icons, rows). The top-left corner stays where it is on screen.
function ns:SetMiniScale(s)
    s = math.max(MIN_SCALE, math.min(MAX_SCALE, tonumber(s) or 1))
    s = math.floor(s * 100 + 0.5) / 100
    GearGuideDB.mini.scale = s
    if not frame then return end
    local old = frame:GetScale() or 1
    local left, top = frame:GetLeft(), frame:GetTop()
    frame:SetScale(s)
    ns.Skin:RefreshPixels()
    if left and top and old ~= s then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / s, top * old / s)
        savePosition(frame)
    end
end

function ns:SetMiniOpacity(o)
    o = math.max(0, math.min(1, tonumber(o) or 1))
    GearGuideDB.mini.opacity = math.floor(o * 100 + 0.5) / 100
    if frame then applyOpacity() end
end

function ns:SetMiniAutoPopup(on)
    GearGuideDB.mini.autoPopup = on and true or false
    if frame then updateHeader() end
    if on then scheduleZoneCheck(0.1) end  -- pop up right away if this zone has picks
end

function ns:IsMiniAutoOpened() return autoOpened end

local zoneEvents = CreateFrame("Frame")
for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_INDOORS",
                     "PLAYER_REGEN_ENABLED" }) do
    pcall(zoneEvents.RegisterEvent, zoneEvents, e)
end
zoneEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if popupDeferred then
            popupDeferred = false
            ns:CheckMiniZone()
        end
        return
    end
    if event == "ZONE_CHANGED_INDOORS" and ready() and lastZone and zoneSignature() == lastZone then return end
    popupDeferred = false
    -- Hide right away on entering a battleground/arena (no 1s flash after the loading screen);
    -- IsInInstance is already valid at PLAYER_ENTERING_WORLD.
    if ready() then handlePvP() end
    scheduleZoneCheck(1)
end)
