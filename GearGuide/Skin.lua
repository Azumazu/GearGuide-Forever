local _, ns = ...

-- Flat, dark, compact skin used by every GearGuide frame.
-- Look: warm near-black translucent panels, 1px faint borders, one warm accent color,
-- condensed font, dense rows. No Blizzard visual templates (only BackdropTemplate).

local Skin = {}
ns.Skin = Skin

local WHITE = "Interface\\Buttons\\WHITE8x8"

---------------------------------------------------------------------------
-- Palette ({r, g, b, a}, 0-1)
---------------------------------------------------------------------------
Skin.C = {
    bg        = { 0.105, 0.085, 0.066, 0.97 }, -- window background (warm dark brown; edges darken via vignette)
    panel     = { 0.060, 0.053, 0.046, 0.55 }, -- inset panels, edit boxes (backdrop shows through)
    header    = { 0.020, 0.017, 0.014, 0.45 }, -- window title bar (darker band over the backdrop)
    border    = { 1.000, 1.000, 1.000, 0.09 }, -- 1px hairline
    accent    = { 0.863, 0.655, 0.498, 1.00 }, -- warm copper (#DCA77F)
    text      = { 0.925, 0.910, 0.890, 1.00 },
    textDim   = { 0.580, 0.560, 0.530, 1.00 },
    hover     = { 1.000, 1.000, 1.000, 0.06 },
    selected  = { 0.863, 0.655, 0.498, 0.18 },
    done      = { 0.380, 0.800, 0.460, 1.00 },
    partial   = { 0.950, 0.760, 0.320, 1.00 },
    upgrade   = { 0.330, 0.850, 0.420, 1.00 },
    downgrade = { 0.920, 0.360, 0.320, 1.00 },
    -- extras (not part of the contract, used internally)
    button       = { 0.070, 0.061, 0.052, 0.55 }, -- outlined buttons: translucent fill + warm edge
    edge         = { 0.420, 0.335, 0.260, 0.70 }, -- warm 1px outline (window, buttons, inputs)
    borderStrong = { 1.000, 1.000, 1.000, 0.22 },
    stripe       = { 1.000, 1.000, 1.000, 0.025 },
    track        = { 1.000, 1.000, 1.000, 0.05 },
    thumb        = { 0.580, 0.560, 0.530, 0.60 },
    menu         = { 0.055, 0.049, 0.043, 0.98 }, -- dropdown menus (nearly opaque)
    -- bar rows (EllesmereUI-style lists): near-black fill, slightly lighter at the left edge
    -- Rows are see-through so the window backdrop and watermark show behind them.
    listBg       = { 0.000, 0.000, 0.000, 0.00 }, -- list area backing (transparent: backdrop shows)
    row          = { 0.043, 0.039, 0.035, 0.32 }, -- #0B0A09, see-through
    rowLight     = { 0.100, 0.090, 0.080, 0.40 },
    rowHeader    = { 0.060, 0.049, 0.039, 0.40 }, -- slot headers: warm accent-tinted
    rowHeaderLight = { 0.170, 0.132, 0.096, 0.50 },
    rowHover     = { 1.000, 1.000, 1.000, 0.06 },
    vignette     = { 0.000, 0.000, 0.000, 0.75 }, -- window edge darkening
}
local C = Skin.C

-- The palette as shipped; themes start from it (Skin:ApplyTheme changes C in place).
local DEFAULT = {}
for k, v in pairs(C) do DEFAULT[k] = { v[1], v[2], v[3], v[4] } end

-- Color themes (Settings > General > Appearance): the window colors each one changes; the rest
-- (text, upgrade green, quality colors) stays. "selected" always follows the accent.
local function tint(bg, edge, accent, headerLight)
    -- bg: window background rgb; edge: outline rgb; accent: rgb; headerLight: slot header rgb
    return {
        bg = { bg[1], bg[2], bg[3], 0.97 },
        panel = { bg[1] * 0.6, bg[2] * 0.6, bg[3] * 0.6, 0.55 },
        header = { bg[1] * 0.2, bg[2] * 0.2, bg[3] * 0.2, 0.45 },
        button = { bg[1] * 0.7, bg[2] * 0.7, bg[3] * 0.7, 0.55 },
        menu = { bg[1] * 0.55, bg[2] * 0.55, bg[3] * 0.55, 0.98 },
        edge = { edge[1], edge[2], edge[3], 0.70 },
        accent = { accent[1], accent[2], accent[3], 1 },
        rowHeader = { headerLight[1] * 0.38, headerLight[2] * 0.38, headerLight[3] * 0.38, 0.40 },
        rowHeaderLight = { headerLight[1], headerLight[2], headerLight[3], 0.50 },
    }
end
Skin.THEMES = {
    { value = "copper", text = "Copper (default)", colors = {} },
    { value = "slate", text = "Slate blue", colors = tint({ 0.075, 0.085, 0.105 }, { 0.30, 0.36, 0.46 }, { 0.47, 0.70, 0.96 }, { 0.10, 0.13, 0.18 }) },
    { value = "forest", text = "Forest green", colors = tint({ 0.070, 0.090, 0.070 }, { 0.30, 0.42, 0.28 }, { 0.55, 0.85, 0.45 }, { 0.11, 0.16, 0.10 }) },
    { value = "crimson", text = "Crimson", colors = tint({ 0.100, 0.062, 0.060 }, { 0.48, 0.25, 0.24 }, { 0.93, 0.42, 0.38 }, { 0.19, 0.09, 0.09 }) },
    { value = "violet", text = "Violet", colors = tint({ 0.080, 0.066, 0.100 }, { 0.38, 0.30, 0.48 }, { 0.72, 0.55, 0.95 }, { 0.15, 0.11, 0.19 }) },
    { value = "graphite", text = "Graphite and gold", colors = tint({ 0.070, 0.070, 0.070 }, { 0.36, 0.36, 0.36 }, { 1.00, 0.82, 0.00 }, { 0.13, 0.13, 0.13 }) },
}

-- Colors the player can pick by hand (Settings > Appearance). Each one overrides only that color
-- on top of the chosen theme; GearGuideDB.skin.colors[key] = {r, g, b} (the theme keeps alpha).
Skin.CUSTOM_COLORS = {
    { key = "accent", text = "Accent", tip = "Titles, the active tab, selections and scroll bars." },
    { key = "bg", text = "Background", tip = "The window background. Panels, buttons and menus follow it." },
    { key = "header", text = "Title bar", tip = "The band at the top of the windows." },
    { key = "text", text = "Text", tip = "Normal text (after a reload)." },
    { key = "textDim", text = "Dim text", tip = "Notes, hints and secondary text (after a reload)." },
    { key = "edge", text = "Border", tip = "The window border and the outlines of buttons and boxes." },
}

-- Window border styles (main window, mini tracker). Buttons, inputs and lists keep 1px lines.
-- size: 1-6 (Settings "Border size"); def: the style's own size. Solid: line width in screen
-- pixels. Textured game borders: edge size 8 + 2 * size (3 = the tooltip's 14, 4 = the dialog's 16).
Skin.BORDERS = {
    { value = "solid", text = "Solid line (default)", def = 1 },
    { value = "tooltip", text = "Tooltip border", file = "Interface\\Tooltips\\UI-Tooltip-Border", def = 3 },
    { value = "dialog", text = "Dialog border", file = "Interface\\DialogFrame\\UI-DialogBox-Border", def = 4 },
    { value = "none", text = "No border" },
}
Skin.BORDER_SIZE_MIN, Skin.BORDER_SIZE_MAX = 1, 6
-- The border in use: { value, size, file, edge (textured edge size), inset (title bar offset) }.
local function borderFor(value, size)
    local s = Skin.BORDERS[1]
    for _, b in ipairs(Skin.BORDERS) do if b.value == value then s = b end end
    size = math.floor(math.max(Skin.BORDER_SIZE_MIN, math.min(Skin.BORDER_SIZE_MAX, tonumber(size) or s.def or 1)))
    if s.value == "none" then return { value = "none", inset = 0 } end
    if s.file then
        local edge = 8 + 2 * size
        return { value = s.value, size = size, file = s.file, edge = edge, inset = math.floor(edge * 0.22 + 0.5) }
    end
    return { value = "solid", size = size, inset = size }
end
local borderStyle = borderFor("solid")

-- Arial Narrow is the client font closest to a modern condensed UI font.
-- Locales whose glyphs it lacks fall back to the client's standard font.
do
    local locale = GetLocale and GetLocale() or "enUS"
    if locale == "koKR" or locale == "zhCN" or locale == "zhTW" then
        Skin.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    else
        Skin.FONT = "Fonts\\ARIALN.TTF"
    end
end
Skin.SIZE = { small = 11, normal = 12, header = 13 }

local function col(key)
    if type(key) == "table" then return key end
    return C[key] or C.text
end
Skin.Color = function(_, key) return col(key) end

local function setTex(tex, key, alphaMul)
    local c = col(key)
    tex:SetColorTexture(c[1], c[2], c[3], (c[4] or 1) * (alphaMul or 1))
end

local function setTextColor(fs, key, alphaMul)
    local c = col(key)
    fs:SetTextColor(c[1], c[2], c[3], (c[4] or 1) * (alphaMul or 1))
end

-- Two-color gradient with feature detection: newer clients take ColorMixins (CreateColor),
-- older ones SetGradientAlpha. orient "HORIZONTAL" goes left (min) -> right (max), "VERTICAL"
-- bottom (min) -> top (max). Returns false when neither API works; then `fallback`
-- (a color key) is applied flat, or the texture is hidden when there is no fallback.
local function setGradient(tex, orient, minKey, maxKey, fallback)
    local a, b = col(minKey), col(maxKey)
    tex:SetColorTexture(1, 1, 1, 1)
    if tex.SetGradient and CreateColor then
        local ok = pcall(tex.SetGradient, tex, orient,
            CreateColor(a[1], a[2], a[3], a[4] or 1), CreateColor(b[1], b[2], b[3], b[4] or 1))
        if ok then return true end
    end
    if tex.SetGradientAlpha then
        local ok = pcall(tex.SetGradientAlpha, tex, orient,
            a[1], a[2], a[3], a[4] or 1, b[1], b[2], b[3], b[4] or 1)
        if ok then return true end
    end
    if fallback then setTex(tex, fallback) else tex:Hide() end
    return false
end

local function setGradientH(tex, leftKey, rightKey)
    return setGradient(tex, "HORIZONTAL", leftKey, rightKey, rightKey)
end

function Skin:Hex(key)
    local c = col(key)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

---------------------------------------------------------------------------
-- Backdrops and text
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Hairlines: borders, dividers and outlines are exactly one screen pixel. A line of 1 UI unit is
-- less than a pixel when the UI scale (the game's, times the window's) is below 1, and the game
-- then rounds some of them away depending on where they land (a box missing its left edge).
-- One pixel is computed per frame from its effective scale, and redone when a scale changes.
---------------------------------------------------------------------------
local edgeFrames = setmetatable({}, { __mode = "k" })  -- frames with a skin border -> true
local hairLines = setmetatable({}, { __mode = "k" })   -- textures -> "h" (height) or "v" (width)
local lineSize = setmetatable({}, { __mode = "k" })    -- texture -> size last set

local function onePixel(frame)
    local _, h = nil, nil
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    local scale = frame and frame.GetEffectiveScale and frame:GetEffectiveScale()
    if not h or h <= 0 or not scale or scale <= 0 then return 1 end
    return 768 / (h * scale)
end
Skin.Pixel = function(_, frame) return onePixel(frame) end

local backdrops = {}  -- edge size -> backdrop table (shared)
local function backdropFor(px)
    local b = backdrops[px]
    if not b then
        b = { bgFile = WHITE, edgeFile = WHITE, edgeSize = px }
        backdrops[px] = b
    end
    return b
end

local function sizeLine(tex)
    local axis = hairLines[tex]
    local px = onePixel(tex:GetParent())
    if not axis or lineSize[tex] == px then return end
    lineSize[tex] = px
    if axis == "h" then tex:SetHeight(px) else tex:SetWidth(px) end
end

-- Marks a texture as a 1px line ("h": horizontal, sized by height; "v": vertical).
local function hairline(tex, axis)
    hairLines[tex] = axis
    sizeLine(tex)
    return tex
end
Skin.Hairline = function(_, tex, axis) return hairline(tex, axis) end

-- Windows (WindowBackdrop) take the chosen border style; everything else a 1px line.
local styled = {}  -- border style value -> backdrop table (shared)
local function backdropOf(frame, px)
    local s = rawget(frame, "ggWindow") and borderStyle
    if not s or (s.value == "solid" and s.size == 1) then return backdropFor(px) end
    if s.value == "solid" then return backdropFor(px * s.size) end
    local key = s.value .. (s.edge or "")
    local b = styled[key]  -- shared per style and size (applyEdge compares identity)
    if not b then
        if s.file then
            local i = s.inset
            b = { bgFile = WHITE, edgeFile = s.file, edgeSize = s.edge,
                  insets = { left = i, right = i, top = i, bottom = i } }
        else
            b = { bgFile = WHITE }  -- no edge at all (a 0-alpha 1px edge can still show)
        end
        styled[key] = b
    end
    return b
end

-- Re-sizes a frame's border for its current scale, keeping its colors.
local function applyEdge(frame)
    if rawget(frame, "ggNoBackdrop") then return end  -- the mini tracker at 0% opacity
    local bd = backdropOf(frame, onePixel(frame))
    if frame.ggBackdrop == bd then return end
    frame.ggBackdrop = bd
    if frame.SetBackdrop then
        local r, g, b, a
        if frame.GetBackdropColor then r, g, b, a = frame:GetBackdropColor() end
        local er, eg, eb, ea
        if frame.GetBackdropBorderColor then er, eg, eb, ea = frame:GetBackdropBorderColor() end
        frame:SetBackdrop(bd)
        if r then frame:SetBackdropColor(r, g, b, a) end
        if er then frame:SetBackdropBorderColor(er, eg, eb, ea) end
    end
end

-- After a scale change (game UI scale, resolution, a window's own scale): every hairline again.
function Skin:RefreshPixels()
    for frame in pairs(edgeFrames) do applyEdge(frame) end
    for tex in pairs(hairLines) do sizeLine(tex) end
end

do
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function()
        -- After the client has applied the new scale.
        if C_Timer and C_Timer.After then C_Timer.After(0, function() Skin:RefreshPixels() end)
        else Skin:RefreshPixels() end
    end)
end

function Skin:SetBackdrop(frame, bgKey, borderKey)
    local bg, border = col(bgKey or "bg"), col(borderKey or "border")
    edgeFrames[frame] = true
    frame.ggBgKey, frame.ggBorderKey = bgKey or "bg", borderKey or "border"  -- for a theme change
    if frame.SetBackdrop then
        local bd = backdropOf(frame, onePixel(frame))
        frame.ggBackdrop = bd
        frame:SetBackdrop(bd)
        frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        -- A textured border is drawn at full strength; its texture has its own shading.
        local ba = bd.insets and 1 or (border[4] or 1)
        frame:SetBackdropBorderColor(border[1], border[2], border[3], ba)
        return
    end
    -- Fallback for frames created without BackdropTemplate: plain textures.
    local t = frame.ggFlat
    if not t then
        t = { bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8) }
        t.bg:SetAllPoints()
        for i = 1, 4 do t[i] = frame:CreateTexture(nil, "BORDER") end
        t[1]:SetPoint("TOPLEFT"); t[1]:SetPoint("TOPRIGHT"); hairline(t[1], "h")
        t[2]:SetPoint("BOTTOMLEFT"); t[2]:SetPoint("BOTTOMRIGHT"); hairline(t[2], "h")
        t[3]:SetPoint("TOPLEFT"); t[3]:SetPoint("BOTTOMLEFT"); hairline(t[3], "v")
        t[4]:SetPoint("TOPRIGHT"); t[4]:SetPoint("BOTTOMRIGHT"); hairline(t[4], "v")
        frame.ggFlat = t
    end
    setTex(t.bg, bg)
    for i = 1, 4 do setTex(t[i], border) end
end

-- Border-only color change (used for hover/focus states).
local function setBorder(frame, key)
    local c = col(key)
    if frame.SetBackdropBorderColor then
        frame:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
    elseif frame.ggFlat then
        for i = 1, 4 do setTex(frame.ggFlat[i], c) end
    end
end
Skin.SetBorderColor = function(_, frame, key) setBorder(frame, key) end

-- A font size scaled by the Text size setting (Skin.textScale, 0.85-1.25).
function Skin.FontSize(size)
    return math.floor((size or Skin.SIZE.normal) * (Skin.textScale or 1) + 0.5)
end

local function applyFont(obj, size, flags)
    size = Skin.FontSize(size)
    obj:SetFont(Skin.FONT, size, flags or "")
    if not obj:GetFont() and STANDARD_TEXT_FONT then
        obj:SetFont(STANDARD_TEXT_FONT, size, flags or "")
    end
    if not flags or flags == "" then
        obj:SetShadowColor(0, 0, 0, 0.85)
        obj:SetShadowOffset(1, -1)
    else
        obj:SetShadowOffset(0, 0)
    end
end

function Skin:Text(parent, size, colorKey, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    applyFont(fs, size, flags)
    setTextColor(fs, colorKey or "text")
    fs:SetJustifyH("LEFT")
    return fs
end

-- Extra: a word in spaced capitals (the client has no letter spacing, so one FontString per
-- letter). Friz Quadrata, the game's title font. Returns a frame sized to the letters.
Skin.TITLE_FONT = "Fonts\\FRIZQT__.TTF"
function Skin:Wordmark(parent, text, size, track, colorKey)
    local f = CreateFrame("Frame", nil, parent)
    local px, prev, w, h = Skin.FontSize(size), nil, 0, 0
    f.letters = {}
    for ch in text:gmatch(".") do
        local fs = self:Text(f, size, colorKey or "accent")
        fs:SetFont(self.TITLE_FONT, px, "")
        if not fs:GetFont() then applyFont(fs, size) end  -- client without the font: the skin font
        fs:SetText(ch)
        if prev then fs:SetPoint("LEFT", prev, "RIGHT", track, 0) else fs:SetPoint("LEFT", f, "LEFT", 0, 0) end
        w = w + (fs:GetStringWidth() or 0) + (prev and track or 0)
        h = math.max(h, fs:GetStringHeight() or px)
        f.letters[#f.letters + 1] = fs
        prev = fs
    end
    f:SetSize(math.ceil(w), math.ceil(math.max(h, px)))
    f.text = text
    return f
end

-- Extra: a Wordmark filled with a vertical gradient (top -> bottom), like the game's gold titles.
-- FontStrings take one color, so the word is drawn again in horizontal bands: each band is a
-- clipping frame showing only its slice of the letters, in its own color. The base letters
-- (bottom color, with the shadow) show below the last band. Flat middle color on a client
-- that can't clip.
Skin.GOLD_TOP, Skin.GOLD_BOTTOM = { 1, 0.925, 0.667 }, { 0.839, 0.627, 0.275 }
local GRADIENT_BANDS = 6
function Skin:GradientWordmark(parent, text, size, track, top, bottom)
    top, bottom = top or self.GOLD_TOP, bottom or self.GOLD_BOTTOM
    local function mix(t)
        return top[1] + (bottom[1] - top[1]) * t, top[2] + (bottom[2] - top[2]) * t,
            top[3] + (bottom[3] - top[3]) * t
    end
    local f = self:Wordmark(parent, text, size, track)
    local clips = f.SetClipsChildren and true or false
    for _, fs in ipairs(f.letters) do fs:SetTextColor(mix(clips and 1 or 0.5)) end
    if not clips then return f end
    local n = GRADIENT_BANDS
    local bandH = f:GetHeight() / n
    f.bands = {}
    for i = 1, n - 1 do
        local band = CreateFrame("Frame", nil, f)
        band:SetClipsChildren(true)
        band:SetPoint("TOPLEFT", f, "TOPLEFT", -2, -(i - 1) * bandH)
        band:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, -(i - 1) * bandH)
        band:SetHeight(bandH)
        local r, g, b = mix((i - 1) / (n - 1))
        for _, base in ipairs(f.letters) do
            local fs = band:CreateFontString(nil, "OVERLAY")
            fs:SetFont(base:GetFont())
            fs:SetShadowOffset(0, 0)
            fs:SetText(base:GetText())
            fs:SetTextColor(r, g, b)
            fs:SetPoint("CENTER", base, "CENTER", 0, 0)
        end
        f.bands[i] = band
    end
    return f
end

-- Extra: plain skinned container frame.
function Skin:Panel(parent, bgKey, borderKey)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    self:SetBackdrop(f, bgKey or "panel", borderKey or "border")
    return f
end

-- Extra: 1px horizontal line.
function Skin:Divider(parent, colorKey)
    local t = parent:CreateTexture(nil, "ARTWORK")
    setTex(t, colorKey or "border")
    return hairline(t, "h")
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local function isEnabled(b)
    local e = b:IsEnabled()
    return e and e ~= 0
end

local function updateButton(b)
    if not isEnabled(b) then
        setTextColor(b.text, "textDim", 0.5)
        b.activeBar:Hide()
    elseif b.active then
        setTextColor(b.text, "accent")
        b.activeBar:Show()
    else
        setTextColor(b.text, "text")
        b.activeBar:Hide()
    end
end

-- Control sizing: every clickable control is at least CONTROL_H tall; outlined buttons get
-- BUTTON_PAD px of horizontal text padding. width = nil sizes the button to its text.
Skin.CONTROL_H, Skin.BUTTON_PAD, Skin.GAP = 24, 10, 8

function Skin:Button(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width or 80, height or Skin.CONTROL_H)
    b.autoWidth = (width == nil)
    self:SetBackdrop(b, "button", "edge")

    -- HIGHLIGHT layer textures show automatically while the mouse is over the button,
    -- so hover works even if the caller replaces OnEnter/OnLeave.
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    setTex(hl, "hover")
    b.highlight = hl

    local bar = b:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("BOTTOMLEFT", 1, 1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetHeight(2)
    setTex(bar, "accent")
    bar:Hide()
    b.activeBar = bar

    local pad = Skin.BUTTON_PAD
    local fs = self:Text(b, Skin.SIZE.normal, "text")
    fs:SetPoint("LEFT", pad, 0)
    fs:SetPoint("RIGHT", -pad, 0)
    fs:SetJustifyH("CENTER")
    fs:SetWordWrap(false)
    b.text = fs

    function b:SetText(t)
        self.text:SetText(t or "")
        if self.autoWidth then self:FitText() end
    end
    -- Width = text + padding on both sides (at least minW).
    function b:FitText(minW)
        local w = math.ceil(self.text:GetStringWidth() or 0) + pad * 2
        self:SetWidth(math.max(minW or 0, w))
    end
    function b:GetText() return self.text:GetText() end
    function b:SetActive(on)
        self.active = on and true or false
        updateButton(self)
    end
    function b:IsActive() return self.active end

    -- Small press feedback: nudge the label while held.
    b:SetScript("OnMouseDown", function(self)
        if isEnabled(self) then self.text:SetPoint("LEFT", pad + 1, -1); self.text:SetPoint("RIGHT", -pad + 1, -1) end
    end)
    b:SetScript("OnMouseUp", function(self)
        self.text:SetPoint("LEFT", pad, 0); self.text:SetPoint("RIGHT", -pad, 0)
    end)
    b:SetScript("OnEnable", updateButton)
    b:SetScript("OnDisable", updateButton)

    b:SetText(text)
    updateButton(b)
    return b
end

function Skin:IconButton(parent, glyph, size)
    size = size or 20
    local b = self:Button(parent, glyph, size, size)
    applyFont(b.text, math.max(9, math.floor(size * 0.75 + 0.5)))
    b.text:ClearAllPoints()
    b.text:SetPoint("CENTER", 0, 1)
    b:SetScript("OnMouseDown", function(self)
        if isEnabled(self) then self.text:SetPoint("CENTER", 1, 0) end
    end)
    b:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER", 0, 1) end)
    return b
end

---------------------------------------------------------------------------
-- Script chaining: lets a widget keep its built-in behaviour for some scripts
-- even when the caller later calls SetScript for the same script.
---------------------------------------------------------------------------
local function chainScripts(obj, internal)
    local rawSetScript = obj.SetScript
    function obj:SetScript(script, fn)
        local base = internal[script]
        if base and fn then
            rawSetScript(self, script, function(...) base(...); return fn(...) end)
        elseif base then
            rawSetScript(self, script, base)
        else
            rawSetScript(self, script, fn)
        end
    end
    for script in pairs(internal) do obj:SetScript(script, nil) end
end

---------------------------------------------------------------------------
-- Edit box
---------------------------------------------------------------------------
function Skin:EditBox(parent, width, numeric)
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(width or 120, Skin.CONTROL_H)
    eb:SetAutoFocus(false)
    eb:SetMultiLine(false)
    applyFont(eb, Skin.SIZE.normal)
    setTextColor(eb, "text")
    eb:SetTextInsets(8, 8, 0, 0)
    if numeric then eb:SetNumeric(true) end
    self:SetBackdrop(eb, "panel", "edge")

    local ph = self:Text(eb, Skin.SIZE.normal, "textDim")
    ph:SetPoint("LEFT", 9, 0)
    ph:SetPoint("RIGHT", -8, 0)
    ph:SetWordWrap(false)
    ph:Hide()
    eb.placeholder = ph

    local function update(self)
        local empty = (self:GetText() or "") == ""
        ph:SetShown(empty and not self:HasFocus() and (ph:GetText() or "") ~= "")
        setBorder(self, self:HasFocus() and "accent" or "edge")
    end
    local function unfocus(self) self:ClearFocus() end

    chainScripts(eb, {
        OnTextChanged = update,
        OnEditFocusGained = update,
        OnEditFocusLost = update,
        OnEscapePressed = unfocus,
        OnEnterPressed = unfocus,
    })

    function eb:SetPlaceholder(t)
        ph:SetText(t or "")
        update(self)
    end
    return eb
end

---------------------------------------------------------------------------
-- Checkbox
---------------------------------------------------------------------------
function Skin:Checkbox(parent, label)
    local cb = CreateFrame("Button", nil, parent)
    cb:SetHeight(Skin.CONTROL_H)  -- box + label are one button: the label is clickable too

    local box = CreateFrame("Frame", nil, cb, "BackdropTemplate")
    box:SetSize(18, 18)
    box:SetPoint("LEFT", 0, 0)
    self:SetBackdrop(box, "panel", "borderStrong")
    cb.box = box

    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", 4, -4)
    mark:SetPoint("BOTTOMRIGHT", -4, 4)
    setTex(mark, "accent")
    mark:Hide()
    cb.mark = mark

    local hl = cb:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", box, 1, -1)
    hl:SetPoint("BOTTOMRIGHT", box, -1, 1)
    setTex(hl, "hover")

    local fs = self:Text(cb, Skin.SIZE.normal, "text")
    fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
    fs:SetWordWrap(false)
    cb.text = fs

    local function resize()
        cb:SetWidth(18 + 6 + math.ceil(fs:GetStringWidth() or 0) + 4)
    end
    function cb:SetText(t) fs:SetText(t or ""); resize() end
    function cb:GetText() return fs:GetText() end
    function cb:GetChecked() return self.checked == true end
    function cb:SetChecked(on)
        self.checked = on and true or false
        mark:SetShown(self.checked)
    end

    local function refreshEnabled(self)
        local on = isEnabled(self)
        setTextColor(fs, on and "text" or "textDim", on and 1 or 0.6)
        mark:SetAlpha(on and 1 or 0.4)
    end

    chainScripts(cb, {
        OnClick = function(self, ...)
            self:SetChecked(not self.checked)
            if self.onToggle then self.onToggle(self, self.checked) end
        end,
        OnEnable = refreshEnabled,
        OnDisable = refreshEnabled,
    })

    cb:SetChecked(false)
    cb:SetText(label)
    return cb
end

---------------------------------------------------------------------------
-- Resize grip
---------------------------------------------------------------------------
local function setBounds(frame, minW, minH, maxW, maxH)
    if frame.SetResizeBounds then
        if maxW and maxH then
            frame:SetResizeBounds(minW, minH, maxW, maxH)
        else
            frame:SetResizeBounds(minW, minH)
        end
    else
        if frame.SetMinResize then frame:SetMinResize(minW, minH) end
        if frame.SetMaxResize and maxW and maxH then frame:SetMaxResize(maxW, maxH) end
    end
end

function Skin:ResizeGrip(frame, minW, minH, maxW, maxH, onResized)
    minW, minH = minW or 100, minH or 60
    frame:SetResizable(true)
    setBounds(frame, minW, minH, maxW, maxH)

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(15, 15)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)

    -- Triangle of six 2px dots in the corner.
    grip.dots = {}
    local spots = { {0, 0}, {4, 0}, {8, 0}, {0, 4}, {4, 4}, {0, 8} }
    for i, p in ipairs(spots) do
        local d = grip:CreateTexture(nil, "OVERLAY")
        d:SetSize(2, 2)
        d:SetPoint("BOTTOMRIGHT", -2 - p[1], 2 + p[2])
        setTex(d, "textDim")
        grip.dots[i] = d
    end
    local function tint(key) for _, d in ipairs(grip.dots) do setTex(d, key) end end

    local function stop()
        if not grip.sizing then return end
        grip.sizing = false
        frame:StopMovingOrSizing()
        -- Manual clamp for clients without resize bounds.
        local w, h = frame:GetWidth(), frame:GetHeight()
        local cw = math.max(minW, maxW and math.min(w, maxW) or w)
        local ch = math.max(minH, maxH and math.min(h, maxH) or h)
        if cw ~= w or ch ~= h then frame:SetSize(cw, ch) end
        tint(grip:IsMouseOver() and "accent" or "textDim")
        if onResized then onResized(frame) end
    end

    grip:SetScript("OnEnter", function() tint("accent") end)
    grip:SetScript("OnLeave", function() if not grip.sizing then tint("textDim") end end)
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        grip.sizing = true
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", stop)
    grip:SetScript("OnHide", stop)
    return grip
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local HEADER_H, PAD = 24, 6

-- Window backdrop like EllesmereUI's options window: warm near-black base with a warm 1px
-- edge, darkened edges (vignette, so the middle reads softly lighter) and an optional faint
-- watermark emblem (f.watermark; the caller anchors and sizes it).
-- opts = { vignette = 70 (band size px, false = none), watermark = texturePath, watermarkAlpha = 0.07 }
function Skin:WindowBackdrop(f, opts)
    opts = opts or {}
    f.ggWindow = true  -- takes the border style setting
    self:SetBackdrop(f, "bg", "edge")
    local band = opts.vignette
    if band == nil then band = 70 end
    if band then
        local clear = { 0, 0, 0, 0 }
        -- { anchor1, anchor2, orientation, min color, max color, horizontal band? }
        local bands = {
            { "TOPLEFT", "TOPRIGHT", "VERTICAL", clear, "vignette" },              -- top (dark at top)
            { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", "vignette", clear },        -- bottom
            { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", "vignette", clear, true },    -- left
            { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", clear, "vignette", true },  -- right
        }
        local v = {}
        for i, b in ipairs(bands) do
            local t = f:CreateTexture(nil, "BACKGROUND", nil, 1)
            local x1 = b[1]:find("LEFT") and 1 or -1
            local y1 = b[1]:find("TOP") and -1 or 1
            local x2 = b[2]:find("LEFT") and 1 or -1
            local y2 = b[2]:find("TOP") and -1 or 1
            t:SetPoint(b[1], x1, y1)
            t:SetPoint(b[2], x2, y2)
            if b[6] then t:SetWidth(math.floor(band * 1.4)) else t:SetHeight(band) end
            -- Hidden when the client has no gradient API; only working bands are listed, so
            -- callers that show/hide them (mini tracker fade) never reveal a plain white texture.
            if setGradient(t, b[3], b[4], b[5]) then v[#v + 1] = t end
        end
        f.vignette = v
    end
    if opts.watermark then
        local w = f:CreateTexture(nil, "BACKGROUND", nil, 2)
        w:SetTexture(opts.watermark)
        if w.SetDesaturated then w:SetDesaturated(true) end
        w:SetAlpha(opts.watermarkAlpha or 0.07)
        w:SetSize(220, 220)
        w:SetPoint("CENTER")
        f.watermark = w
    end
    return f
end

-- A window's title bar sits just inside its border (wider for the textured border styles).
function Skin:PlaceHeader(f)
    local header, i = rawget(f, "header"), borderStyle.inset or 1
    if not header then return end
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", f, "TOPLEFT", i, -i)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -i, -i)
end

-- Saved settings from before custom colors and border sizes: accent -> colors.accent,
-- "thin"/"thick" -> a 1 or 2 pixel solid line.
local function migrate(cfg)
    if type(cfg.colors) ~= "table" then cfg.colors = {} end
    if type(cfg.accent) == "table" then
        if not cfg.colors.accent then cfg.colors.accent = cfg.accent end
        cfg.accent = nil
    end
    if cfg.border == "thin" then cfg.border = "solid"
    elseif cfg.border == "thick" then cfg.border, cfg.borderSize = "solid", cfg.borderSize or 2 end
end

-- A hand-picked color ({r, g, b}) or nil.
function Skin:CustomColor(key)
    local cfg = GearGuideDB and GearGuideDB.skin
    local c = cfg and type(cfg.colors) == "table" and cfg.colors[key]
    if type(c) == "table" and tonumber(c[1]) and tonumber(c[2]) and tonumber(c[3]) then return c end
end

-- The window border in use ({ value, size, inset, ... }; see borderFor).
function Skin:BorderStyle() return borderStyle end

-- Colors and window border from GearGuideDB.skin = { theme, colors = {key = {r, g, b}}, border,
-- borderSize }. Changes the palette in place, then re-colors every skinned backdrop. Text, tabs and
-- other textures colored when they were built pick the new colors up after a /reload.
function Skin:ApplyTheme(loading)  -- loading: at ADDON_LOADED (no tracker to refresh yet)
    local cfg = GearGuideDB and GearGuideDB.skin or {}
    migrate(cfg)
    local theme = self.THEMES[1]
    for _, t in ipairs(self.THEMES) do if t.value == cfg.theme then theme = t end end
    for k, v in pairs(DEFAULT) do
        local c, o = C[k], theme.colors[k] or v
        c[1], c[2], c[3], c[4] = o[1], o[2], o[3], o[4]
    end
    -- Hand-picked colors win over the theme (the theme's alpha stays). A picked background also
    -- sets the panels, buttons and menus, which a theme derives from its background the same way.
    for _, slot in ipairs(self.CUSTOM_COLORS) do
        local p = self:CustomColor(slot.key)
        if p then
            local c = C[slot.key]
            c[1], c[2], c[3] = p[1], p[2], p[3]
            if slot.key == "bg" then
                for k, f in pairs({ panel = 0.6, button = 0.7, menu = 0.55 }) do
                    C[k][1], C[k][2], C[k][3] = p[1] * f, p[2] * f, p[3] * f
                end
            end
        end
    end
    C.selected[1], C.selected[2], C.selected[3] = C.accent[1], C.accent[2], C.accent[3]
    -- Colorblind-friendly upgrade numbers: blue for better, orange for worse (not green/red).
    if cfg.colorblind then
        C.upgrade[1], C.upgrade[2], C.upgrade[3] = 0.35, 0.65, 1.00
        C.downgrade[1], C.downgrade[2], C.downgrade[3] = 1.00, 0.60, 0.15
    end
    -- Text size: read once at load, so a window never mixes two sizes (changes need a reload).
    if loading then
        self.textScale = math.max(0.85, math.min(1.25, tonumber(cfg.textScale) or 1))
    end
    borderStyle = borderFor(cfg.border, cfg.borderSize)
    for frame in pairs(edgeFrames) do
        if rawget(frame, "ggBgKey") and not rawget(frame, "ggNoBackdrop") then
            self:SetBackdrop(frame, frame.ggBgKey, frame.ggBorderKey)
        end
        if rawget(frame, "ggWindow") then self:PlaceHeader(frame) end
    end
    if not loading and ns.RefreshMini then ns:RefreshMini() end  -- its opacity scales the backdrop colors
end

-- Flat text tab: soft white label, full white on hover, copper text + 2px copper underline when
-- active. t:SetActive(on), t:IsActive(); width follows the label (+ 15px padding per side).
-- Tab labels: a real bold font. Inter Bold ships with GearGuide (Media/Fonts, SIL Open Font
-- License); Friz Quadrata is the game's own title font. Settings > Appearance (skin.tabFont).
Skin.TAB_FONTS = {
    { value = "inter", text = "Inter Bold (default)", file = "Interface\\AddOns\\GearGuide\\Media\\Fonts\\Inter-Bold.ttf", size = 12 },
    { value = "friz", text = "Friz Quadrata (the game's title font)", file = "Fonts\\FRIZQT__.TTF", size = 13 },
}
function Skin:TabFont()
    local want = GearGuideDB and GearGuideDB.skin and GearGuideDB.skin.tabFont
    for _, f in ipairs(self.TAB_FONTS) do if f.value == want then return f end end
    return self.TAB_FONTS[1]
end

-- Text in Inter Bold (shipped with the addon): easier to read than Arial Narrow in small, dense
-- lists such as the build simulator's stats. Falls back to the normal font if the file is missing.
Skin.STRONG_FONT = "Interface\\AddOns\\GearGuide\\Media\\Fonts\\Inter-Bold.ttf"
function Skin:StrongText(parent, size, colorKey)
    local fs = self:Text(parent, size, colorKey)
    local ok = fs:SetFont(Skin.STRONG_FONT, Skin.FontSize(size), "")
    if ok == false or not fs:GetFont() then applyFont(fs, size) end
    return fs
end

local tabsMade = setmetatable({}, { __mode = "k" })
local function applyTabFont(t)
    local f = Skin:TabFont()
    local ok = t.text:SetFont(f.file, Skin.FontSize(f.size), "")
    if ok == false or not t.text:GetFont() then applyFont(t.text, Skin.SIZE.header + 1) end  -- file missing
    t.text:SetShadowColor(0, 0, 0, 0.85)
    t.text:SetShadowOffset(1, -1)
    t:SetText(t:GetText())  -- the width follows the font
end
function Skin:RefreshTabFonts()
    for t in pairs(tabsMade) do applyTabFont(t) end
end

function Skin:Tab(parent, text, height)
    local t = CreateFrame("Button", nil, parent)
    t:SetHeight(height or 30)
    t:RegisterForClicks("LeftButtonUp")
    local fs = self:Text(t, Skin.SIZE.header + 1, "text")
    -- A whole-pixel offset from the left, not CENTER: centering puts the text on a half pixel
    -- whenever the tab's width is odd, which blurs it.
    fs:SetPoint("LEFT", t, "LEFT", 15, 1)
    fs:SetWordWrap(false)
    t.text = fs
    local bar = t:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("BOTTOMLEFT", 4, 0)
    bar:SetPoint("BOTTOMRIGHT", -4, 0)
    bar:SetHeight(2)
    setTex(bar, "accent")
    bar:Hide()
    t.underline = bar
    t.active, t.hovered = false, false
    local function look(self)
        setTextColor(fs, self.active and "accent" or "text", (self.active or self.hovered) and 1 or 0.8)
        bar:SetShown(self.active)
    end
    function t:SetText(s)
        fs:SetText(s or "")
        self:SetWidth(math.ceil(fs:GetStringWidth() or 0) + 30)  -- 15px padding per side
    end
    function t:GetText() return fs:GetText() end
    function t:SetActive(on) self.active = on and true or false; look(self) end
    function t:IsActive() return self.active end
    t:SetScript("OnEnter", function(self) self.hovered = true; look(self) end)
    t:SetScript("OnLeave", function(self) self.hovered = false; look(self) end)
    t:SetText(text)
    tabsMade[t] = true
    applyTabFont(t)
    look(t)
    return t
end

function Skin:CreateWindow(name, opts)
    opts = opts or {}
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(opts.width or 400, opts.height or 300)
    f:SetPoint("CENTER")
    -- MEDIUM like Blizzard's own panels, so the dressing room and bags can still come to the front.
    f:SetFrameStrata(opts.strata or "MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    -- Position is persisted by the addon (onMoved), not by the client's layout cache.
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    self:WindowBackdrop(f, { vignette = opts.vignette, watermark = opts.watermark,
        watermarkAlpha = opts.watermarkAlpha })

    -- opts (extras): headerHeight, titleSize, subtitle (dim line under the title; f.subtitle).
    local headerH = opts.headerHeight or HEADER_H
    local header = CreateFrame("Frame", nil, f)
    f.header = header
    self:PlaceHeader(f)
    header:SetHeight(headerH)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    local hbg = header:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    setTex(hbg, "header")
    local line = self:Divider(header, "edge")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetAlpha(0.6)
    local mark = header:CreateTexture(nil, "ARTWORK")
    mark:SetSize(2, math.min(headerH - 12, 22))
    mark:SetPoint("LEFT", 7, 0)
    setTex(mark, "accent")
    f.titleMark = mark
    f.header = header

    local title = self:Text(header, opts.titleSize or Skin.SIZE.header, "text")
    title:SetWordWrap(false)
    title:SetText(opts.title or "")
    f.title = title
    if opts.subtitle ~= nil then
        title:SetPoint("BOTTOMLEFT", mark, "RIGHT", 6, 1)
        local sub = self:Text(header, Skin.SIZE.small, "textDim")
        sub:SetPoint("LEFT", mark, "RIGHT", 6, -8)  -- right edge: see the close button below
        sub:SetWordWrap(false)
        sub:SetText(opts.subtitle or "")
        f.subtitle = sub
    else
        title:SetPoint("LEFT", mark, "RIGHT", 6, 0)
    end

    local close = self:IconButton(header, "x", headerH >= 32 and Skin.CONTROL_H or 18)
    close:SetPoint("RIGHT", headerH >= 32 and -8 or -3, 0)
    close:SetScript("OnClick", function() f:Hide() end)
    f.closeButton = close
    if f.subtitle then
        f.subtitle:SetPoint("RIGHT", close, "LEFT", -6, -8)
    else
        title:SetPoint("RIGHT", close, "LEFT", -6, 0)
    end

    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", PAD, -PAD)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1 - PAD, 1 + PAD)
    f.content = content

    header:SetScript("OnDragStart", function()
        f.isDragging = true
        f:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        if not f.isDragging then return end
        f.isDragging = false
        f:StopMovingOrSizing()
        if opts.onMoved then opts.onMoved(f) end
    end)
    f:HookScript("OnHide", function()
        if f.isDragging then
            f.isDragging = false
            f:StopMovingOrSizing()
            if opts.onMoved then opts.onMoved(f) end
        end
    end)

    function f:SetTitle(t) title:SetText(t or "") end

    -- Optional (not in contract): close on Escape.
    if opts.escClose and name and UISpecialFrames then
        table.insert(UISpecialFrames, name)
    end
    return f
end

---------------------------------------------------------------------------
-- Virtual scrolling list
---------------------------------------------------------------------------
local BAR_W, BAR_GAP, THUMB_MIN = 6, 2, 16

function Skin:List(parent, opts)
    opts = opts or {}
    -- rowHeight is the row pitch; rowGap (extra, default 0) leaves that many px between rows.
    -- barRows (extra) decorates rows with Skin:BarRow (selection = accent tint + outline).
    local rowH = opts.rowHeight or 20
    local rowGap = opts.rowGap or 0
    local list = { data = {}, offset = 0, rows = {}, numVisible = 0, opts = opts }

    local frame = CreateFrame("Frame", nil, parent)
    frame:EnableMouseWheel(true)
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    list.frame = frame

    -- Scrollbar --------------------------------------------------------
    local track = CreateFrame("Frame", nil, frame)
    track:SetWidth(BAR_W)
    track:SetPoint("TOPRIGHT")
    track:SetPoint("BOTTOMRIGHT")
    track:EnableMouse(true)
    local ttex = track:CreateTexture(nil, "BACKGROUND")
    ttex:SetAllPoints()
    setTex(ttex, "track")
    track:Hide()
    list.scrollBar = track

    local thumb = CreateFrame("Frame", nil, track)
    thumb:SetWidth(BAR_W)
    thumb:EnableMouse(true)
    local thtex = thumb:CreateTexture(nil, "ARTWORK")
    thtex:SetAllPoints()
    setTex(thtex, "thumb")
    list.thumb = thumb

    local barShown = false

    local function maxOffset()
        return math.max(0, #list.data - list.numVisible)
    end

    local function updateThumb()
        if not barShown then return end
        local trackH = track:GetHeight()
        local total = #list.data
        if trackH <= 0 or total <= 0 then return end
        local thumbH = math.max(THUMB_MIN, math.floor(trackH * list.numVisible / total + 0.5))
        thumbH = math.min(thumbH, trackH)
        thumb:SetHeight(thumbH)
        local mo = maxOffset()
        local y = (mo > 0) and (trackH - thumbH) * list.offset / mo or 0
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -math.floor(y + 0.5))
        list.thumbH = thumbH
    end

    local function anchorRow(row, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", barShown and -(BAR_W + BAR_GAP) or 0, -(i - 1) * rowH)
    end

    -- Rows ---------------------------------------------------------------
    local function createRow(i)
        local row = CreateFrame("Button", nil, frame)
        row:SetHeight(rowH - rowGap)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.list = list

        if opts.barRows then
            Skin:BarRow(row, rowH - rowGap)
        else
            local stripe = row:CreateTexture(nil, "BACKGROUND", nil, -2)
            stripe:SetAllPoints()
            setTex(stripe, "stripe")
            stripe:Hide()
            row.stripe = stripe

            local sel = row:CreateTexture(nil, "BACKGROUND", nil, -1)
            sel:SetAllPoints()
            setTex(sel, "selected")
            sel:Hide()
            row.selectedTexture = sel

            local selBar = row:CreateTexture(nil, "BORDER")
            selBar:SetPoint("TOPLEFT")
            selBar:SetPoint("BOTTOMLEFT")
            selBar:SetWidth(2)
            setTex(selBar, "accent")
            selBar:Hide()
            row.selectedBar = selBar

            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            setTex(hl, "hover")
            row.highlight = hl
        end

        row:SetScript("OnClick", function(self, button)
            if self.data ~= nil and opts.onClick then opts.onClick(self, self.data, button) end
        end)
        row:SetScript("OnEnter", function(self)
            self.hovered = true
            if self.data ~= nil and opts.onEnter then opts.onEnter(self, self.data) end
        end)
        row:SetScript("OnLeave", function(self)
            self.hovered = false
            if self.data ~= nil and opts.onLeave then opts.onLeave(self, self.data) end
        end)

        list.rows[i] = row
        anchorRow(row, i)
        if opts.createRow then opts.createRow(row) end
        return row
    end

    -- Core refresh ---------------------------------------------------------
    function list:Refresh()
        local data = self.data
        local mo = maxOffset()
        if self.offset > mo then self.offset = mo end
        if self.offset < 0 then self.offset = 0 end

        local needBar = #data > self.numVisible and self.numVisible > 0
        if needBar ~= barShown then
            barShown = needBar
            track:SetShown(needBar)
            for i, row in ipairs(self.rows) do anchorRow(row, i) end
        end
        updateThumb()

        local selectFn = self.selectFn
        for i = 1, math.max(self.numVisible, #self.rows) do
            local row = self.rows[i]
            local index = self.offset + i
            local d = (i <= self.numVisible) and data[index] or nil
            if d == nil then
                if row then
                    if row.hovered and row.data ~= nil and opts.onLeave then opts.onLeave(row, row.data) end
                    row.data, row.index, row.hovered = nil, nil, false
                    row:Hide()
                end
            else
                row = row or createRow(i)
                local old = row.data
                local swapped = row.hovered and row:IsShown() and old ~= d
                if swapped and old ~= nil and opts.onLeave then opts.onLeave(row, old) end
                row.data, row.index = d, index
                local isSel = selectFn and selectFn(d) and true or false
                row.selected = isSel
                if opts.barRows then
                    row:SetBarSelected(isSel)
                else
                    row.selectedTexture:SetShown(isSel)
                    row.selectedBar:SetShown(isSel)
                    row.stripe:SetShown(not isSel and index % 2 == 0)
                end
                if opts.fillRow then opts.fillRow(row, d, index) end
                row:Show()
                if swapped and opts.onEnter then opts.onEnter(row, d) end
            end
        end
    end

    -- Recompute how many rows fit (called on size changes).
    local function layout()
        local h = frame:GetHeight() or 0
        local n = (h > 0) and math.max(1, math.floor(h / rowH + 0.001)) or 0
        list.numVisible = n
        if list.pendingIndex and n > 0 then
            local i = list.pendingIndex
            list.pendingIndex = nil
            list:ScrollToIndex(i)
        else
            list:Refresh()
        end
    end
    frame:SetScript("OnSizeChanged", layout)
    frame:SetScript("OnShow", layout)
    track:SetScript("OnSizeChanged", updateThumb)

    function list:SetOffset(o)
        o = math.floor((o or 0) + 0.5)
        local mo = maxOffset()
        if o > mo then o = mo end
        if o < 0 then o = 0 end
        if o ~= self.offset then
            self.offset = o
            self:Refresh()
        end
    end
    function list:GetOffset() return self.offset end

    function list:SetData(arr)
        self.data = arr or {}
        if self.numVisible == 0 then
            local h = frame:GetHeight() or 0
            if h > 0 then self.numVisible = math.max(1, math.floor(h / rowH + 0.001)) end
        end
        self:Refresh() -- clamps offset when the new data is shorter
    end

    function list:GetData() return self.data end

    -- quiet: don't redraw (SetData right after does; saves a second pass over the rows)
    function list:SetSelected(fn, quiet)
        self.selectFn = fn
        if not quiet then self:Refresh() end
    end

    function list:ScrollToIndex(i)
        local n = #self.data
        if n == 0 or not i then return end
        if i < 1 then i = 1 elseif i > n then i = n end
        if self.numVisible == 0 then
            self.pendingIndex = i -- not laid out yet; apply once the frame has a size
            return
        end
        local o = self.offset
        if i <= o then
            o = i - 1
        elseif i > o + self.numVisible then
            o = i - self.numVisible
        end
        self.offset = -1 -- force a refresh even if the offset is unchanged
        self:SetOffset(o)
    end

    function list:ScrollToTop() self:SetOffset(0) end

    -- Input ----------------------------------------------------------------
    frame:SetScript("OnMouseWheel", function(_, delta)
        list:SetOffset(list.offset - delta)
    end)

    local function cursorY()
        local _, y = GetCursorPosition()
        return y / track:GetEffectiveScale()
    end

    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self.dragging = true
        self.startY = cursorY()
        self.startOffset = list.offset
        setTex(thtex, "accent")
        self:SetScript("OnUpdate", function()
            local range = track:GetHeight() - (list.thumbH or THUMB_MIN)
            local mo = maxOffset()
            if range <= 0 or mo <= 0 then return end
            local dy = self.startY - cursorY()
            list:SetOffset(self.startOffset + dy / range * mo)
        end)
    end)
    local function endDrag(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        setTex(thtex, self:IsMouseOver() and "accent" or "thumb")
    end
    thumb:SetScript("OnMouseUp", endDrag)
    thumb:SetScript("OnHide", function(self) if self.dragging then endDrag(self) end end)
    thumb:SetScript("OnEnter", function() setTex(thtex, "accent") end)
    thumb:SetScript("OnLeave", function(self) if not self.dragging then setTex(thtex, "thumb") end end)

    -- Clicking the empty track pages up/down.
    track:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local top = track:GetTop()
        local thumbTop = thumb:GetTop()
        if not top or not thumbTop then return end
        local page = math.max(1, list.numVisible - 1)
        if cursorY() > thumbTop then
            list:SetOffset(list.offset - page)
        else
            list:SetOffset(list.offset + page)
        end
    end)

    return list
end

---------------------------------------------------------------------------
-- Scroll grip: makes a thin scroll thumb (a texture) clickable and draggable. The grip is an
-- invisible column the caller anchors over the thumb's track; clicking it moves the thumb's
-- middle to the cursor (then keeps following it while held), dragging the thumb moves it from
-- where it was grabbed. The thumb widens and lights up while hovered or dragged.
--   opts.get() -> scroll position 0-1; opts.set(f) scrolls to position f (0-1);
--   opts.wheel(delta) optional: mouse wheel over the grip; opts.idle: the thumb's color when not
--   hovered (a palette key or {r, g, b, a}; default "thumb").
-- grip:Sync() shows the grip only while the thumb is shown (call after updating the thumb).
---------------------------------------------------------------------------
function Skin:ScrollGrip(parent, thumb, opts)
    local grip = CreateFrame("Frame", nil, parent)
    grip:SetWidth(10)
    grip:EnableMouse(true)
    grip:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)
    local baseW = thumb:GetWidth() or 2
    if baseW <= 0 then baseW = 2 end
    local function look(on)
        thumb:SetWidth(on and baseW * 2 or baseW)
        setTex(thumb, on and "accent" or (opts.idle or "thumb"))
    end
    local function cursorY()
        local _, y = GetCursorPosition()
        return y / (grip:GetEffectiveScale() or 1)
    end
    local function follow(self, grabFromTop)
        -- grabFromTop: cursor distance below the thumb's top when it was grabbed.
        self:SetScript("OnUpdate", function()
            local top, h, th = grip:GetTop(), grip:GetHeight() or 0, thumb:GetHeight() or 0
            if not top or h - th <= 0 then return end
            local f = (top - cursorY() - grabFromTop) / (h - th)
            opts.set(math.max(0, math.min(1, f)))
        end)
    end
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not thumb:IsShown() then return end
        self.dragging = true
        look(true)
        local y, tTop, tBottom = cursorY(), thumb:GetTop(), thumb:GetBottom()
        if tTop and tBottom and y <= tTop and y >= tBottom then
            follow(self, tTop - y)  -- grabbed the thumb: keep the grab point under the cursor
        else
            follow(self, (thumb:GetHeight() or 0) / 2)  -- the track: jump there, centered
        end
    end)
    local function stop(self)
        if not self.dragging then return end
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        look(self:IsMouseOver())
    end
    grip:SetScript("OnMouseUp", stop)
    grip:SetScript("OnHide", stop)
    grip:SetScript("OnEnter", function() look(true) end)
    grip:SetScript("OnLeave", function(self) if not self.dragging then look(false) end end)
    if opts.wheel then
        grip:EnableMouseWheel(true)
        grip:SetScript("OnMouseWheel", function(_, delta) opts.wheel(delta) end)
    end
    function grip:Sync() self:SetShown(thumb:IsShown()) end
    grip:Hide()
    return grip
end

---------------------------------------------------------------------------
-- Favorite star
---------------------------------------------------------------------------
-- The raid-target "star" icon: shipped by every client since vanilla (chat's {star} uses it),
-- unlike FavoritesIcon/ReputationStar which only some clients have.
Skin.STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"

-- Inline markup for a star in a FontString ("|T...|t").
function Skin:StarMarkup(size)
    return "|T" .. Skin.STAR .. ":" .. (size or 0) .. "|t"
end

-- on = gold star; off = grey, faint (brighter while hovered).
function Skin:StyleStar(tex, on, hover)
    if tex.SetDesaturated then tex:SetDesaturated(not on) end
    if on then
        tex:SetVertexColor(1, 1, 1)
        tex:SetAlpha(1)
    else
        tex:SetVertexColor(0.7, 0.7, 0.7)
        tex:SetAlpha(hover and 0.85 or 0.25)
    end
end

-- Small star toggle. size = hit area, texSize = drawn star (default = size).
-- b:SetFavorite(on); b.onToggle = function(b) end is called on click; b.tooltip = {title, line}.
function Skin:StarButton(parent, size, texSize)
    size = size or 16
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:RegisterForClicks("LeftButtonUp")
    local t = b:CreateTexture(nil, "OVERLAY")
    t:SetSize(texSize or size, texSize or size)
    t:SetPoint("CENTER")
    t:SetTexture(Skin.STAR)
    b.tex, b.on, b.hovered, b.onToggle, b.tooltip = t, false, false, false, false

    function b:SetFavorite(on)
        self.on = on and true or false
        Skin:StyleStar(t, self.on, self.hovered)
    end
    b:SetScript("OnEnter", function(self)
        self.hovered = true
        Skin:StyleStar(t, self.on, true)
        if self.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(self.tooltip[1] or "", 1, 1, 1)
            if self.tooltip[2] then GameTooltip:AddLine(self.tooltip[2], 0.7, 0.7, 0.7, true) end
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hovered = false
        Skin:StyleStar(t, self.on, false)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self)
        if self.onToggle then self.onToggle(self) end
    end)
    b:SetFavorite(false)
    return b
end

---------------------------------------------------------------------------
-- Bar rows (EllesmereUI-style list lines; used by the main list and the mini tracker)
---------------------------------------------------------------------------
-- Horizontal gradient (left -> right) with feature detection; flat right color as fallback.
local BAR_Q_W = 3

-- Decorates a Button of height `height` as a bar row:
--   [3px quality bar][1px][square icon, full row height][content ... values]
-- Adds: row:SetBarStyle("item" | "header" | "plain"), row:SetBarQuality(q, fallbackKey),
--       row:SetBarIcon(texture | nil, coords?), row:SetBarSelected(on), row:SetBarDimmed(on).
-- row.barContentX = x offset where text content should start.
function Skin:BarRow(row, height)
    height = math.floor(height or row:GetHeight() or 24)

    local bg = row:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    row.barBg = bg

    -- Selected: accent tint + 1px accent outline (the left edge stays the quality bar).
    local sel = row:CreateTexture(nil, "BACKGROUND", nil, -6)
    sel:SetAllPoints()
    setTex(sel, "selected")
    sel:Hide()
    row.barSel = sel
    local outline = {}
    for i = 1, 4 do
        local t = row:CreateTexture(nil, "OVERLAY")
        setTex(t, "accent")
        t:Hide()
        outline[i] = t
    end
    outline[1]:SetPoint("TOPLEFT"); outline[1]:SetPoint("TOPRIGHT"); hairline(outline[1], "h")
    outline[2]:SetPoint("BOTTOMLEFT"); outline[2]:SetPoint("BOTTOMRIGHT"); hairline(outline[2], "h")
    outline[3]:SetPoint("TOPRIGHT"); outline[3]:SetPoint("BOTTOMRIGHT"); hairline(outline[3], "v")
    outline[4]:SetPoint("TOPLEFT", BAR_Q_W, 0); outline[4]:SetPoint("BOTTOMLEFT", BAR_Q_W, 0); hairline(outline[4], "v")
    row.barOutline = outline

    local q = row:CreateTexture(nil, "ARTWORK")
    q:SetPoint("TOPLEFT")
    q:SetPoint("BOTTOMLEFT")
    q:SetWidth(BAR_Q_W)
    row.barQ = q

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", row, "TOPLEFT", BAR_Q_W + 1, 0)
    icon:SetSize(height, height)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.barIcon = icon

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    setTex(hl, "rowHover")
    row.barHighlight = hl

    row.barContentX = BAR_Q_W + 1 + height + 7
    row.barStyle = false

    function row:SetBarStyle(kind)
        if kind == self.barStyle then return end
        self.barStyle = kind
        if kind == "plain" then
            bg:Hide(); q:Hide(); icon:Hide()
            return
        end
        bg:Show(); q:Show(); icon:Show()
        if kind == "header" then
            setGradientH(bg, "rowHeaderLight", "rowHeader")
        else
            setGradientH(bg, "rowLight", "row")
        end
    end

    function row:SetBarQuality(quality, fallbackKey)
        local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if c and c.r then
            q:SetColorTexture(c.r, c.g, c.b, 1)
        else
            setTex(q, fallbackKey or "textDim")
        end
    end

    function row:SetBarIcon(tex, coords)
        if not tex then icon:Hide() return end
        icon:SetTexture(tex)
        if coords then
            icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        else
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        icon:Show()
    end

    function row:SetBarSelected(on)
        on = on and true or false
        sel:SetShown(on)
        for i = 1, 4 do outline[i]:SetShown(on) end
    end

    -- Shifts the whole bar (background, quality bar, icon, highlight, selection) right by `px`,
    -- e.g. to nest item rows under a group header. Text columns read row.barIndent.
    function row:SetBarIndent(px)
        px = px or 0
        if self.barIndent == px then return end
        self.barIndent = px
        for _, t in ipairs({ bg, sel, hl }) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", self, "TOPLEFT", px, 0)
            t:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
        end
        q:ClearAllPoints()
        q:SetPoint("TOPLEFT", self, "TOPLEFT", px, 0)
        q:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", px, 0)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", self, "TOPLEFT", px + BAR_Q_W + 1, 0)
        outline[1]:ClearAllPoints(); outline[1]:SetPoint("TOPLEFT", px, 0); outline[1]:SetPoint("TOPRIGHT")
        outline[2]:ClearAllPoints(); outline[2]:SetPoint("BOTTOMLEFT", px, 0); outline[2]:SetPoint("BOTTOMRIGHT")
        outline[4]:ClearAllPoints()
        outline[4]:SetPoint("TOPLEFT", px + BAR_Q_W, 0); outline[4]:SetPoint("BOTTOMLEFT", px + BAR_Q_W, 0)
    end

    function row:SetBarDimmed(on)
        if icon.SetDesaturated then icon:SetDesaturated(on and true or false) end
        icon:SetAlpha(on and 0.45 or 1)
        q:SetAlpha(on and 0.45 or 1)
    end

    row:SetBarStyle("item")
    row:SetBarQuality(nil)
    return row
end

---------------------------------------------------------------------------
-- Dropdown (flat skinned; no UIDropDownMenu / Blizzard templates)
---------------------------------------------------------------------------
-- Skin:Dropdown(parent, width, opts) -> button `dd`
-- opts = {
--   getItems   = function() return { {value=, text=, icon=?, iconCoords=?, note=?, disabled=?}, ... } end,
--   getValue   = function() return value end,
--   onSelect   = function(value) end,
--   maxVisible = 12,
--   prefix     = "Sort",              -- optional dim label shown before the value on the button
--   tooltip    = { "Title", "line" }, -- optional hover tooltip for the button
-- }
-- Item extras (optional): iconCoords {l,r,t,b} for atlas-style icons, note = dim right-aligned menu text,
--   checked = true/false (marker shown from this instead of value == getValue(): toggles, menus),
--   header = true (dim section label, not clickable), keepOpen = true (menu stays open on click).
-- dd:Refresh() re-reads getValue/getItems for the label; dd:Open(), dd:Close(), dd:IsOpen().
local DD_H, DD_ITEM_H, DD_PAD, DD_ICON, DD_MAX_W = 24, 22, 3, 14, 340
local ddMenu   -- one shared menu: only one dropdown can be open at a time

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function setPropagate(f, on)
    if f.SetPropagateKeyboardInput and not inCombat() then
        pcall(f.SetPropagateKeyboardInput, f, on)
    end
end

local function menuThumb(m)
    local total = #m.items
    if total <= m.numVisible then m.thumb:Hide(); m.grip:Sync() return end
    m.grip:Show()
    local trackH = m.numVisible * DD_ITEM_H
    local thumbH = math.max(10, math.floor(trackH * m.numVisible / total + 0.5))
    local maxOff = total - m.numVisible
    local y = (trackH - thumbH) * m.offset / maxOff
    m.thumb:ClearAllPoints()
    m.thumb:SetPoint("TOPRIGHT", m, "TOPRIGHT", -2, -(DD_PAD + math.floor(y + 0.5)))
    m.thumb:SetHeight(thumbH)  -- width: the grip's (wider while hovered)
    m.thumb:Show()
end

local function fillMenu(m)
    local scroll = #m.items > m.numVisible
    for i, b in ipairs(m.buttons) do
        local it = (i <= m.numVisible) and m.items[m.offset + i] or nil
        b.item = it or false
        if not it then
            b:Hide()
        else
            local y = -(DD_PAD + (i - 1) * DD_ITEM_H)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", m, "TOPLEFT", 1, y)
            b:SetPoint("TOPRIGHT", m, "TOPRIGHT", scroll and -6 or -1, y)
            b.text:SetText(it.text or tostring(it.value))
            b.note:SetText(it.note or "")
            if it.icon then
                b.icon:SetTexture(it.icon)
                local c = it.iconCoords
                if c then b.icon:SetTexCoord(c[1], c[2], c[3], c[4]) else b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
                b.icon:Show()
            else
                b.icon:Hide()
            end
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT", b, "LEFT", m.hasIcons and (6 + DD_ICON + 5) or 8, 0)
            b.text:SetPoint("RIGHT", b.note, "LEFT", -6, 0)
            local cur
            if it.checked ~= nil then cur = it.checked and true or false else cur = (it.value == m.value) end
            if it.header then cur = false end
            b.sel:SetShown(cur and it.checked == nil)  -- toggles only get the marker, not the row tint
            b.bar:SetShown(cur and it.checked == nil)
            b.mark:SetShown(cur)
            if it.disabled or it.header then b:Disable() else b:Enable() end
            if it.header then
                setTextColor(b.text, "accent", 0.9)
            else
                setTextColor(b.text, it.disabled and "textDim" or "text", it.disabled and 0.6 or 1)
            end
            b.icon:SetAlpha(it.disabled and 0.4 or 1)
            b:Show()
        end
    end
    menuThumb(m)
end

local function createMenuButton(m, i)
    local b = CreateFrame("Button", nil, m)
    b:SetHeight(DD_ITEM_H)
    b:RegisterForClicks("LeftButtonUp")

    b.sel = b:CreateTexture(nil, "BACKGROUND")
    b.sel:SetAllPoints()
    setTex(b.sel, "selected")
    b.bar = b:CreateTexture(nil, "BORDER")
    b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(2)
    setTex(b.bar, "accent")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    setTex(hl, "hover")

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(DD_ICON, DD_ICON)
    b.icon:SetPoint("LEFT", 6, 0)

    -- Current-value marker: small accent square (same language as Skin:Checkbox).
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetSize(6, 6)
    b.mark:SetPoint("RIGHT", -7, 0)
    setTex(b.mark, "accent")

    b.note = Skin:Text(b, Skin.SIZE.small, "textDim")
    b.note:SetPoint("RIGHT", b.mark, "LEFT", -6, 0)
    b.note:SetJustifyH("RIGHT")
    b.note:SetWordWrap(false)

    b.text = Skin:Text(b, Skin.SIZE.normal, "text")
    b.text:SetWordWrap(false)

    b:SetScript("OnClick", function(self)
        local it, owner = self.item, m.owner
        if not it or it.disabled or it.header or not owner then return end
        local onSelect = owner.opts.onSelect
        if onSelect then onSelect(it.value, it) end
        if m:IsShown() and m.owner == owner then
            if it.keepOpen then  -- re-read the items so toggles/markers show their new state
                local o = owner.opts
                m.items = (o.getItems and o.getItems()) or m.items
                m.value = o.getValue and o.getValue()
                fillMenu(m)
            else
                m:Hide()
            end
        end
        owner:Refresh()
    end)
    m.buttons[i] = b
    return b
end

local function getMenu()
    if ddMenu then return ddMenu end

    -- Invisible full-screen click catcher just below the menu: any click outside closes it.
    local catcher = CreateFrame("Frame", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(1)
    catcher:EnableMouse(true)
    catcher:EnableMouseWheel(true)
    catcher:Hide()

    local m = CreateFrame("Frame", "GearGuideDropdownMenu", UIParent, "BackdropTemplate")
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetFrameLevel(catcher:GetFrameLevel() + 10)
    m:SetToplevel(true)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:EnableMouseWheel(true)
    Skin:SetBackdrop(m, "menu", "borderStrong")
    m:Hide()
    m.catcher, m.buttons, m.items, m.offset, m.numVisible = catcher, {}, {}, 0, 0
    m.owner, m.value, m.hasIcons = false, false, false

    m.thumb = m:CreateTexture(nil, "OVERLAY")
    setTex(m.thumb, "thumb")
    m.thumb:SetWidth(2)
    m.thumb:Hide()
    local function scrollTo(o)
        local maxOff = math.max(0, #m.items - m.numVisible)
        o = math.max(0, math.min(maxOff, math.floor(o + 0.5)))
        if o ~= m.offset then m.offset = o; fillMenu(m) end
    end
    m.grip = Skin:ScrollGrip(m, m.thumb, {
        get = function() local mo = #m.items - m.numVisible return mo > 0 and m.offset / mo or 0 end,
        set = function(f) scrollTo(f * (#m.items - m.numVisible)) end,
        wheel = function(delta) scrollTo(m.offset - delta) end,
    })
    m.grip:SetPoint("TOPRIGHT", m, "TOPRIGHT", 0, -DD_PAD)
    m.grip:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", 0, DD_PAD)

    m.measure = Skin:Text(m, Skin.SIZE.normal, "text")
    m.measure:Hide()
    m.measureSmall = Skin:Text(m, Skin.SIZE.small, "text")
    m.measureSmall:Hide()

    catcher:SetScript("OnMouseDown", function() m:Hide() end)
    catcher:SetScript("OnMouseWheel", function() m:Hide() end)

    m:SetScript("OnMouseWheel", function(self, delta)
        local maxOff = math.max(0, #self.items - self.numVisible)
        local o = math.max(0, math.min(maxOff, self.offset - delta))
        if o ~= self.offset then
            self.offset = o
            fillMenu(self)
        end
    end)
    m:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            setPropagate(self, false)
            self:Hide()
        else
            setPropagate(self, true)
        end
    end)
    m:SetScript("OnHide", function(self)
        self.catcher:Hide()
        if self.EnableKeyboard and not inCombat() then self:EnableKeyboard(false) end
        local owner = self.owner
        self.owner = false
        if owner then owner:UpdateLook() end
    end)

    -- In combat the keyboard handler can't stop Escape from propagating; the game's Escape
    -- handling (UISpecialFrames) still closes the menu then.
    if UISpecialFrames then table.insert(UISpecialFrames, "GearGuideDropdownMenu") end

    ddMenu = m
    return m
end

local function measure(fs, text)
    fs:SetText(text or "")
    return math.ceil(fs:GetStringWidth() or 0)
end

local function openMenu(dd)
    local m = getMenu()
    if m:IsShown() then m:Hide() end  -- only one open at a time
    local opts = dd.opts
    local items = (opts.getItems and opts.getItems()) or {}
    if #items == 0 then return end

    m.owner, m.items = dd, items
    m.value = opts.getValue and opts.getValue()
    m.numVisible = math.min(#items, math.max(1, opts.maxVisible or 12))
    m.offset = 0
    m.hasIcons = false
    local textW, noteW = 0, 0
    for i, it in ipairs(items) do
        if it.icon then m.hasIcons = true end
        textW = math.max(textW, measure(m.measure, it.text or tostring(it.value)))
        if it.note and it.note ~= "" then noteW = math.max(noteW, measure(m.measureSmall, it.note)) end
        if it.value == m.value and i > m.numVisible then
            m.offset = math.min(#items - m.numVisible, i - math.ceil(m.numVisible / 2))
        end
    end
    for i = #m.buttons + 1, m.numVisible do createMenuButton(m, i) end

    local scroll = #items > m.numVisible
    local w = (m.hasIcons and (6 + DD_ICON + 5) or 8) + textW + (noteW > 0 and (6 + noteW) or 0)
        + 6 + 6 + 7 + (scroll and 5 or 0) + 2
    w = math.max(dd:GetWidth() or 0, math.min(DD_MAX_W, w))

    -- Match the owner's scale, so the menu looks the same size as the button.
    local ui = UIParent:GetEffectiveScale() or 1
    if ui > 0 then m:SetScale((dd:GetEffectiveScale() or ui) / ui) end
    applyEdge(m)
    m:SetSize(w, m.numVisible * DD_ITEM_H + DD_PAD * 2)

    -- Open below the button, or above it when there is no room below.
    m:ClearAllPoints()
    local bottom = (dd:GetBottom() or 0) * (dd:GetEffectiveScale() or 1)
    local need = (m:GetHeight() or 0) * (m:GetEffectiveScale() or 1)
    if bottom - need - 4 < 0 then
        m:SetPoint("BOTTOMLEFT", dd, "TOPLEFT", 0, 2)
    else
        m:SetPoint("TOPLEFT", dd, "BOTTOMLEFT", 0, -2)
    end

    if GameTooltip:IsOwned(dd) then GameTooltip:Hide() end
    m.catcher:Show()
    m:Show()
    m:SetFrameLevel(m.catcher:GetFrameLevel() + 10)
    m:Raise()
    if m.EnableKeyboard and not inCombat() then
        m:EnableKeyboard(true)
        setPropagate(m, true)
    end
    fillMenu(m)
    dd:UpdateLook()
end

-- Small flat down-arrow made of 1px rows (7, 5, 3, 1 px wide).
local function makeArrow(parent)
    local rows = {}
    for i = 1, 4 do
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:SetSize(9 - i * 2, 1)
        if i == 1 then
            t:SetPoint("RIGHT", parent, "RIGHT", -7, 2)
        else
            t:SetPoint("TOP", rows[i - 1], "BOTTOM", 0, 0)
        end
        rows[i] = t
    end
    return rows
end

-- Skin:MenuButton(parent, glyph, size, opts) -> icon button that opens the shared menu with
-- opts.getItems() (same item format as Dropdown; use checked/header/keepOpen) and calls
-- opts.onSelect(value, item). opts.tooltip = { "Title", "line" } is shown while the menu is closed.
-- opts.width: a text button of that width (label = glyph) instead of a square icon button.
function Skin:MenuButton(parent, glyph, size, opts)
    local b = self:IconButton(parent, glyph, size)
    b.opts = opts or {}
    if b.opts.width then
        b:SetWidth(b.opts.width)
        applyFont(b.text, Skin.SIZE.normal)
    end
    b.hovered = false
    function b:IsOpen()
        return ddMenu ~= nil and ddMenu:IsShown() and ddMenu.owner == self or false
    end
    function b:UpdateLook()
        setBorder(self, (self:IsOpen() or self.hovered) and "accent" or "edge")
    end
    function b:Refresh()
        if self:IsOpen() then
            ddMenu.items = (self.opts.getItems and self.opts.getItems()) or ddMenu.items
            fillMenu(ddMenu)
        end
        self:UpdateLook()
    end
    function b:Open() openMenu(self) end
    function b:Close() if self:IsOpen() then ddMenu:Hide() end end
    b:SetScript("OnClick", function(self)
        if self:IsOpen() then self:Close() else openMenu(self) end
    end)
    b:HookScript("OnEnter", function(self)
        self.hovered = true
        self:UpdateLook()
        local tip = self.opts.tooltip
        if tip and not self:IsOpen() then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(tip[1] or "", 1, 1, 1)
            if tip[2] then GameTooltip:AddLine(tip[2], 0.7, 0.7, 0.7, true) end
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function(self)
        self.hovered = false
        self:UpdateLook()
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:HookScript("OnHide", function(self) self:Close() end)
    return b
end

function Skin:Dropdown(parent, width, opts)
    opts = opts or {}
    local dd = CreateFrame("Button", nil, parent, "BackdropTemplate")
    dd:SetSize(width or 120, DD_H)
    dd:RegisterForClicks("LeftButtonUp")
    self:SetBackdrop(dd, "button", "edge")
    dd.opts = opts
    dd.hovered = false

    local hl = dd:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    setTex(hl, "hover")

    dd.icon = dd:CreateTexture(nil, "ARTWORK")
    dd.icon:SetSize(DD_ICON, DD_ICON)
    dd.icon:SetPoint("LEFT", 5, 0)
    dd.icon:Hide()

    dd.arrow = makeArrow(dd)

    dd.text = self:Text(dd, Skin.SIZE.normal, "text")
    dd.text:SetWordWrap(false)

    function dd:IsOpen()
        return ddMenu ~= nil and ddMenu:IsShown() and ddMenu.owner == self or false
    end

    function dd:UpdateLook()
        local open = self:IsOpen()
        local on = isEnabled(self)
        setBorder(self, open and "accent" or (self.hovered and on and "accent" or "edge"))
        for _, t in ipairs(self.arrow) do setTex(t, (open or self.hovered) and on and "accent" or "textDim") end
        setTextColor(self.text, on and "text" or "textDim", on and 1 or 0.6)
        self.icon:SetAlpha(on and 1 or 0.4)
    end

    function dd:Refresh()
        local o = self.opts
        local value = o.getValue and o.getValue()
        local found
        for _, it in ipairs((o.getItems and o.getItems()) or {}) do
            if it.value == value then found = it break end
        end
        local label = found and (found.text or tostring(found.value)) or (value ~= nil and tostring(value) or "")
        if o.prefix then label = Skin:Hex("textDim") .. o.prefix .. ":|r " .. label end
        self.text:SetText(label)
        self.text:ClearAllPoints()
        self.text:SetPoint("RIGHT", self, "RIGHT", -18, 0)
        if found and found.icon then
            self.icon:SetTexture(found.icon)
            local c = found.iconCoords
            if c then self.icon:SetTexCoord(c[1], c[2], c[3], c[4]) else self.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
            self.icon:Show()
            self.text:SetPoint("LEFT", self.icon, "RIGHT", 4, 0)
        else
            self.icon:Hide()
            self.text:SetPoint("LEFT", self, "LEFT", 6, 0)
        end
        -- Keep an open menu in sync too.
        if self:IsOpen() then
            ddMenu.value = value
            fillMenu(ddMenu)
        end
        self:UpdateLook()
    end

    function dd:Open() openMenu(self) end
    function dd:Close() if self:IsOpen() then ddMenu:Hide() end end

    dd:SetScript("OnClick", function(self)
        if self:IsOpen() then self:Close() else openMenu(self) end
    end)
    dd:SetScript("OnEnter", function(self)
        self.hovered = true
        self:UpdateLook()
        local tip = self.opts.tooltip
        if tip and not self:IsOpen() then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(tip[1] or "", 1, 1, 1)
            if tip[2] then GameTooltip:AddLine(tip[2], 0.7, 0.7, 0.7, true) end
            GameTooltip:Show()
        end
    end)
    dd:SetScript("OnLeave", function(self)
        self.hovered = false
        self:UpdateLook()
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    dd:SetScript("OnEnable", function(self) self:UpdateLook() end)
    dd:SetScript("OnDisable", function(self) self:Close(); self:UpdateLook() end)
    dd:HookScript("OnHide", function(self) self:Close() end)

    dd:Refresh()
    return dd
end
