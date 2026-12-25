-- Private Friends List: small controls (buttons, check boxes, sliders, text boxes, tabs) in the look of the player's UI.
-- Blizzard look = the game's templates; ElvUI / TukUI = the game's templates handed to their skinning; EllesmereUI
-- and fallbacks = flat dark controls with the UI's accent color.
local _, ns = ...

local Theme = ns.Theme

-- Everything drawn in the accent color registers a painter here, so a live accent change in EllesmereUI's options
-- repaints it without a /reload.
local painters = {}
local function OnAccent(fn)
    painters[#painters + 1] = fn
    fn(Theme.Accent())
end
Theme.OnRestyle(function()
    local r, g, b = Theme.Accent()
    for _, fn in ipairs(painters) do pcall(fn, r, g, b) end
end)

local function ElvSkins()
    local E = Theme.ElvEngine()
    if E and E.GetModule then
        local ok, S = pcall(E.GetModule, E, "Skins")
        if ok and type(S) == "table" then return S end
    end
    return nil
end

-- Runs the ElvUI / TukUI skin function for a control; true if one was applied.
local function SuiteSkin(frame, elvMethod, tukMethod)
    local kind = Theme.Kind()
    if kind == "elvui" then
        local S = ElvSkins()
        if S and type(S[elvMethod]) == "function" then
            return pcall(S[elvMethod], S, frame)
        end
    elseif kind == "tukui" and tukMethod and type(frame[tukMethod]) == "function" then
        return pcall(frame[tukMethod], frame)
    end
    return false
end

-- Own flat controls are used for EllesmereUI (it has no skinning calls for single controls), for the shared themes
-- (a red Blizzard button does not belong to any of them) and when a template is missing.
local function UseOwnFlat()
    local kind = Theme.Kind()
    return kind == "eui" or kind == "monra"
end

local function Text(parent, size, template, outline)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    if Theme.IsFlat() then
        Theme.SetFont(fs, size or 12, outline)
    end
    return fs
end

-- our flat controls, in the theme's colours; repainted when the theme changes
local boxes = setmetatable({}, { __mode = "k" })

local function SetEdgeColor(frame, r, g, b)
    for _, t in ipairs(frame.edges or {}) do
        t:SetColorTexture(r, g, b, 1)
    end
end

local function EdgeColor()
    local look = Theme.Palette()
    if look then return look.border[1], look.border[2], look.border[3] end
    return 0, 0, 0
end

local function PaintBox(frame)
    local look, box = Theme.Palette(), boxes[frame]
    if look then
        local c = look[box.role]
        box.bg:SetColorTexture(c[1], c[2], c[3], 1)
    else
        box.bg:SetColorTexture(box[1], box[2], box[3], box[4])
    end
    SetEdgeColor(frame, EdgeColor())
end

-- role: the theme colour that fills it ("panelHi" for a button, "field" for an input or a track)
local function FlatBox(frame, r, g, b, a, role)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    frame.edges = Theme.AddEdges(frame, "BORDER", 0, 0, 0, 1)
    boxes[frame] = { r or 0.1, g or 0.1, b or 0.12, a or 1, bg = bg, role = role or "field" }
    PaintBox(frame)
    return bg
end

if MonraTheme then
    MonraTheme.OnChanged(function()
        for frame in pairs(boxes) do PaintBox(frame) end
    end)
end

local function AccentHover(frame)
    frame:HookScript("OnEnter", function(self) SetEdgeColor(self, Theme.Accent()) end)
    frame:HookScript("OnLeave", function(self) SetEdgeColor(self, EdgeColor()) end)
end

local function Tooltip(frame, title, text)
    if not text then return end
    frame:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function Button(parent, text, width, height)
    height = height or 22
    local b
    if not UseOwnFlat() then
        local ok, made = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
        if ok and made then
            b = made
            b:SetSize(width, height)
            b:SetText(text)
            SuiteSkin(b, "HandleButton", "SkinButton")
            return b
        end
    end
    b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    FlatBox(b, 0.12, 0.12, 0.14, 1, "panelHi")
    local fs = Text(b, 12)
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetText(text)
    AccentHover(b)
    return b
end

-- get() returns the current value, set(value) stores it. cb:Refresh() re-reads it.
local function Checkbox(parent, label, get, set, tip)
    local cb
    if UseOwnFlat() then
        cb = CreateFrame("CheckButton", nil, parent)
        cb:SetSize(14, 14)
        FlatBox(cb, 0.1, 0.1, 0.12, 1)
        local mark = cb:CreateTexture(nil, "ARTWORK")
        mark:SetPoint("TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMRIGHT", -3, 3)
        OnAccent(function(r, g, b) mark:SetColorTexture(r, g, b) end)
        cb:SetCheckedTexture(mark)
        AccentHover(cb)
        cb.text = Text(cb, 12)
        cb.text:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    else
        cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        SuiteSkin(cb, "HandleCheckBox", "SkinCheckBox")
        local label = cb.Text or cb.text -- the template's label (name differs between game versions)
        cb.text = type(label) == "table" and label or Text(cb, 12)
        cb.text:ClearAllPoints()
        cb.text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.text:SetFontObject("GameFontHighlightSmall")
    end
    cb.text:SetText(label)
    cb.text:SetJustifyH("LEFT")
    cb:SetHitRectInsets(0, -math.min(cb.text:GetStringWidth() + 8, 190), 0, 0) -- the label is clickable too
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    function cb.Refresh() cb:SetChecked(get() and true or false) end
    Tooltip(cb, label, tip)
    cb.Refresh()
    return cb
end

-- A horizontal slider with its label and value. fmt(value) -> text shown on the right.
local function Slider(parent, label, minV, maxV, step, get, set, fmt, width)
    width = width or 180
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 34)
    holder.label = Text(holder, 12)
    holder.label:SetPoint("TOPLEFT", 0, 0)
    holder.label:SetText(label)
    holder.value = Text(holder, 12)
    holder.value:SetPoint("TOPRIGHT", 0, 0)

    local s = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(width, 12)
    s:SetPoint("BOTTOMLEFT", 0, 2)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local thumb = s:CreateTexture(nil, "OVERLAY")
    if Theme.IsFlat() then
        FlatBox(s, 0.1, 0.1, 0.12, 1)
        thumb:SetSize(8, 12)
        OnAccent(function(r, g, b) thumb:SetColorTexture(r, g, b) end)
    else
        if s.SetBackdrop then
            pcall(s.SetBackdrop, s, { bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
                edgeFile = "Interface\\Buttons\\UI-SliderBar-Border", tile = true, tileSize = 8, edgeSize = 8,
                insets = { left = 3, right = 3, top = 6, bottom = 6 } })
        end
        thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        thumb:SetSize(32, 32)
    end
    s:SetThumbTexture(thumb)
    local function Show(v) holder.value:SetText(fmt and fmt(v) or tostring(v)) end
    s:SetScript("OnValueChanged", function(_, v, userInput)
        v = math.floor(v / step + 0.5) * step
        Show(v)
        if userInput then set(v) end
    end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        local v = math.max(minV, math.min(maxV, self:GetValue() + delta * step))
        self:SetValue(v)
        set(v)
    end)
    function holder.Refresh()
        local v = get()
        s:SetValue(v)
        Show(v)
    end
    holder.slider = s
    holder.Refresh()
    return holder
end

local function EditBox(parent, width, maxLetters)
    local e
    if UseOwnFlat() then
        e = CreateFrame("EditBox", nil, parent)
        FlatBox(e, 0.08, 0.08, 0.1, 1)
        e:SetTextInsets(6, 6, 0, 0)
        e:SetFontObject("ChatFontNormal")
        Theme.SetFont(e, 12)
        AccentHover(e)
    else
        e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        SuiteSkin(e, "HandleEditBox", "SkinEditBox")
    end
    e:SetSize(width, 20)
    e:SetAutoFocus(false)
    if maxLetters then e:SetMaxLetters(maxLetters) end
    e:SetScript("OnEscapePressed", e.ClearFocus)
    return e
end

-- A button that steps through options: { { value, text }, ... }.
local function Cycle(parent, label, options, get, set, width)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width or 180, 22)
    holder.label = Text(holder, 12)
    holder.label:SetPoint("LEFT", 0, 0)
    holder.label:SetText(label)
    local b = Button(holder, "", 100, 20)
    b:SetPoint("RIGHT", 0, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function holder.Refresh()
        local v = get()
        for _, o in ipairs(options) do
            if o[1] == v then b:SetText(o[2]) end
        end
    end
    b:SetScript("OnClick", function(_, mouse)
        local v, idx = get(), 1
        for i, o in ipairs(options) do
            if o[1] == v then idx = i end
        end
        idx = mouse == "RightButton" and (idx - 2) % #options + 1 or idx % #options + 1
        set(options[idx][1])
        holder.Refresh()
    end)
    holder.button = b
    holder.Refresh()
    return holder
end

local function Header(parent, text)
    local fs = Text(parent, 13, "GameFontNormal")
    if Theme.IsFlat() then
        OnAccent(function(r, g, b) fs:SetTextColor(r, g, b) end)
    end
    fs:SetText(text)
    return fs
end

-- Tab buttons along the top of a window: text with a line under the selected one.
-- A tab that looks like a button: a filled box with an edge; the selected one is tinted with the accent color and has
-- an accent strip at the bottom, hovering lights a tab up.
local function Tab(parent, text, onClick)
    local t = CreateFrame("Button", nil, parent)
    t.bg = FlatBox(t, 0.1, 0.1, 0.12, 0.9)
    t.text = Text(t, 13, "GameFontNormal")
    t.text:SetPoint("CENTER", 0, 1)
    t.text:SetText(text)
    t:SetSize(t.text:GetStringWidth() + 28, 24)
    t.line = t:CreateTexture(nil, "ARTWORK")
    t.line:SetHeight(2)
    t.line:SetPoint("BOTTOMLEFT", 1, 1)
    t.line:SetPoint("BOTTOMRIGHT", -1, 1)
    local function Paint()
        local r, g, b = Theme.Accent()
        if t.selected then
            t.bg:SetColorTexture(r * 0.3 + 0.06, g * 0.3 + 0.06, b * 0.3 + 0.06, 1)
            SetEdgeColor(t, r, g, b)
            t.text:SetTextColor(1, 1, 1)
        elseif t.hover then
            t.bg:SetColorTexture(0.18, 0.18, 0.21, 1)
            SetEdgeColor(t, r * 0.7, g * 0.7, b * 0.7)
            t.text:SetTextColor(0.95, 0.95, 0.95)
        else
            t.bg:SetColorTexture(0.1, 0.1, 0.12, 0.9)
            SetEdgeColor(t, 0.25, 0.25, 0.28)
            t.text:SetTextColor(0.65, 0.65, 0.65)
        end
        t.line:SetColorTexture(r, g, b, 1)
        t.line:SetShown(t.selected == true)
    end
    t:SetScript("OnClick", onClick)
    t:SetScript("OnEnter", function() t.hover = true; Paint() end)
    t:SetScript("OnLeave", function() t.hover = false; Paint() end)
    t:SetScript("OnMouseDown", function() t.text:SetPoint("CENTER", 1, 0) end)
    t:SetScript("OnMouseUp", function() t.text:SetPoint("CENTER", 0, 1) end)
    OnAccent(Paint)
    function t.SetSelected(_, on)
        t.selected = on
        Paint()
    end
    return t
end

-- Every person gets a bar of their own: a dark background with a thin strip in their class color on the left.
local function Bar(row)
    row.bar = row:CreateTexture(nil, "BACKGROUND")
    row.bar:SetPoint("TOPLEFT", 0, -1)
    row.bar:SetPoint("BOTTOMRIGHT", 0, 1)
    row.strip = row:CreateTexture(nil, "BORDER")
    row.strip:SetPoint("TOPLEFT", 0, -1)
    row.strip:SetPoint("BOTTOMLEFT", 0, 1)
    row.strip:SetWidth(3)
end

-- class = token ("ROGUE") or nil; present = in game (offline bars are dimmer).
local function PaintBar(row, class, present)
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and colors and colors[class]
    local r, g, b = 0.5, 0.5, 0.5
    if c then r, g, b = c.r, c.g, c.b end
    if present then
        row.bar:SetColorTexture(r * 0.18 + 0.05, g * 0.18 + 0.05, b * 0.18 + 0.05, 0.85)
        row.strip:SetColorTexture(r, g, b, 1)
    else
        row.bar:SetColorTexture(0.07, 0.07, 0.08, 0.7)
        row.strip:SetColorTexture(r, g, b, 0.35)
    end
end

ns.W = {
    Text = Text, Button = Button, Checkbox = Checkbox, Slider = Slider, EditBox = EditBox, Cycle = Cycle,
    Header = Header, Tab = Tab, Tooltip = Tooltip, OnAccent = OnAccent, Bar = Bar, PaintBar = PaintBar,
}
