-- Private Friends List: the main window - tab "List" (everyone on the private list: status, class, level, race, zone,
-- group, note, last seen) and tab "Settings". Right-click a person for their own options.
local _, ns = ...

local L, Theme, W = ns.L, ns.Theme, ns.W

local MIN_W, MAX_W = 440, 760
local MIN_SCALE, MAX_SCALE = 0.7, 1.5
local ROW_FULL, ROW_SHORT = 40, 24
local MAX_ROWS = 10 -- more people scroll with the mouse wheel
local DEFAULT_POS = { point = "CENTER", relPoint = "CENTER", x = 0, y = 80 }

local win
local rows = {}
local offset = 0
local menu

local function Ago(seconds)
    if seconds < 60 then return L("ago_now") end
    if seconds < 3600 then return L("ago_min", math.floor(seconds / 60)) end
    if seconds < 86400 then return L("ago_hour", math.floor(seconds / 3600)) end
    return L("ago_day", math.floor(seconds / 86400))
end

local INSTANCE = { p = "inst_party", r = "inst_raid", b = "inst_bg", a = "inst_arena", s = "inst_scenario" }

local function GroupText(group)
    if not group then return nil end
    local kind, n = group:match("^(%a)(%d+)$")
    if kind == "R" then return L("grp_raid", tonumber(n)) end
    if kind == "P" then return L("grp_party", tonumber(n)) end
    return nil
end

local function RaceClass(ch)
    local race, class = ns.RaceName(ch.raceID), ns.ClassName(ch.class)
    if race and class then return race .. " " .. class end
    return class or race
end

-- "Name  lvl 42  Human Warrior" (class-colored name; grey for someone offline).
local function CharLine(ch, dim)
    local parts = { dim and ns.DisplayName(ch.name) or ns.ColorName(ns.DisplayName(ch.name), ch.class) }
    if ch.level and ch.level > 0 then parts[#parts + 1] = L("lv", ch.level) end
    local rc = RaceClass(ch)
    if rc then parts[#parts + 1] = rc end
    local text = table.concat(parts, "  ")
    return dim and ("|cff8c8c8c" .. text .. "|r") or text
end

local function Where(ch)
    if not ch.zone then return nil end
    return ch.subzone and (ch.zone .. " - " .. ch.subzone) or ch.zone
end

-- Second line of a row: what the person is doing, or when they were last seen.
local function DetailText(r)
    local ch, p = r.char, r.person
    if ns.IsPresent(r.status) or r.status == "silent" then
        local parts = {}
        if r.status ~= "online" then parts[#parts + 1] = "|cffff9933" .. ns.StatusText(r.status) .. "|r" end
        if ch and ch.dead then parts[#parts + 1] = "|cffff5555" .. L("dead") .. "|r" end
        local where = ch and Where(ch)
        if where then parts[#parts + 1] = where end
        local inst = ch and ch.inst and INSTANCE[ch.inst]
        local grp = ch and GroupText(ch.group)
        if inst or grp then
            local bits = {}
            if inst then bits[#bits + 1] = L(inst) end
            if grp then bits[#bits + 1] = grp end
            parts[#parts + 1] = "|cff88bbff" .. table.concat(bits, ", ") .. "|r"
        end
        if r.note and r.note ~= "" then parts[#parts + 1] = "|cffd6c27a\"" .. r.note .. "\"|r" end
        return table.concat(parts, "  ·  ")
    end
    if r.status == "unknown" then
        return ns.StatusText("unknown")
    end
    if p.lastSeen then
        return L("last_seen", Ago(time() - p.lastSeen)) .. (p.lastZone and (" - " .. p.lastZone) or "")
    end
    return L("never_seen")
end

-- ----- tooltip with everything we know -----
local function AddLine(left, right)
    GameTooltip:AddDoubleLine(left, right, 0.7, 0.7, 0.7, 1, 1, 1)
end

local function RowTooltip(row)
    local r = row.data
    if not r or not GameTooltip then return end
    local ch = r.char
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddDoubleLine(r.name, ns.StatusText(r.status), 1, 0.82, 0, 0.8, 0.8, 0.8)
    if ch then
        AddLine(L("tt_char"), ns.ColorName(ns.DisplayName(ch.name), ch.class))
        if ch.level then
            local lvl = tostring(ch.level)
            local maxLevel = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
            if ch.xp and ns.IsPresent(r.status) and ch.level < maxLevel then
                lvl = lvl .. "  " .. L("tt_xp", ch.xp)
            end
            AddLine(L("tt_level"), lvl)
        end
        local rc = RaceClass(ch)
        if rc then AddLine(L("tt_raceclass"), rc) end
        if ch.guild then AddLine(L("tt_guild"), "<" .. ch.guild .. ">") end
        if ch.ilvl then AddLine(L("tt_ilvl"), tostring(ch.ilvl)) end
        if ch.profs then AddLine(L("tt_profs"), ch.profs) end
        if ch.version then AddLine(L("tt_version"), ch.version) end
        if ns.IsPresent(r.status) or r.status == "silent" then
            local where = Where(ch)
            if where then AddLine(L("tt_where"), where) end
            if ch.inst and INSTANCE[ch.inst] then AddLine(L("tt_inst"), L(INSTANCE[ch.inst])) end
            local grp = GroupText(ch.group)
            if grp then AddLine(L("tt_group"), grp) end
        end
    end
    if r.note and r.note ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("\"" .. r.note .. "\"", 0.84, 0.76, 0.48, true)
    end
    local others = {}
    for ckey, info in pairs(r.person.chars) do
        if not ch or ckey ~= ch.key then others[#others + 1] = info end
    end
    if #others > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("tip_chars"), 1, 0.82, 0)
        for _, info in ipairs(others) do
            local label = ns.ColorName(ns.DisplayName(info.name), info.class)
            GameTooltip:AddDoubleLine(label, info.level and L("lv", info.level) or "", 1, 1, 1, 0.7, 0.7, 0.7)
        end
    end
    GameTooltip:AddLine(" ")
    if ns.IsPresent(r.status) then GameTooltip:AddLine(L("tip_click"), 0.5, 0.8, 1) end
    GameTooltip:AddLine(L("tip_right"), 0.5, 0.8, 1)
    if r.person.muted then GameTooltip:AddLine(L("tip_muted"), 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

-- ----- per-person menu (right-click) -----
local function CreateMenu()
    menu = CreateFrame("Frame", nil, win, "BackdropTemplate")
    menu:SetSize(220, 150)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    Theme.Panel(menu)
    menu.title = W.Header(menu, "")
    menu.title:SetPoint("TOPLEFT", 10, -10)
    local close = Theme.CloseButton(menu)
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() menu:Hide() end)

    local lbl = W.Text(menu, 12)
    lbl:SetPoint("TOPLEFT", 10, -34)
    lbl:SetText(L("menu_label"))
    menu.label = W.EditBox(menu, 196, 24)
    menu.label:SetPoint("TOPLEFT", 12, -50)
    menu.label:SetScript("OnEnterPressed", function(self)
        ns.SetLabel(menu.pkey, self:GetText())
        self:ClearFocus()
    end)
    menu.label:SetScript("OnEditFocusLost", function(self)
        if menu.pkey then ns.SetLabel(menu.pkey, self:GetText()) end
    end)

    menu.notify = W.Checkbox(menu, L("menu_notify"),
        function()
            local p = menu.pkey and ns.db.people[menu.pkey]
            return p ~= nil and not p.muted
        end,
        function(v) ns.SetMuted(menu.pkey, not v) end)
    menu.notify:SetPoint("TOPLEFT", 8, -78)

    menu.whisper = W.Button(menu, L("menu_whisper"), 96)
    menu.whisper:SetPoint("BOTTOMLEFT", 10, 10)
    menu.whisper:SetScript("OnClick", function()
        local p = ns.db.people[menu.pkey]
        local status, ckey = ns.PersonState(menu.pkey)
        if p and ckey and ns.IsPresent(status) and ChatFrame_SendTell then
            ChatFrame_SendTell(ns.WhisperTarget(p.chars[ckey].name))
        end
        menu:Hide()
    end)
    menu.remove = W.Button(menu, L("menu_remove"), 96)
    menu.remove:SetPoint("BOTTOMRIGHT", -10, 10)
    menu.remove:SetScript("OnClick", function(self)
        if self.armed then
            ns.Print(L("removed", ns.PersonName(ns.db.people[menu.pkey])))
            ns.RemovePerson(menu.pkey)
            menu:Hide()
        else
            self.armed = true -- second click removes: no accidental removal
            self:SetText(L("menu_sure"))
        end
    end)
    menu:SetScript("OnHide", function()
        menu.remove.armed = false
        menu.remove:SetText(L("menu_remove"))
    end)
    menu:Hide()
end

local function OpenMenu(row)
    local r = row.data
    if not r or r.demo then return end
    if not menu then CreateMenu() end
    menu.pkey = r.key
    menu.title:SetText(r.name)
    menu.label:SetText(r.person.label or "")
    menu.notify.Refresh()
    menu.whisper:SetEnabled(ns.IsPresent(r.status))
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", win, "TOPRIGHT", 4, select(5, row:GetPoint(1)) - 38) -- beside the window, level with the row
    menu:Show()
end

-- ----- rows -----
local function MakeRow(i)
    local row = CreateFrame("Button", nil, win.list)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    W.Bar(row)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    -- line 1 lives in a strip across the top of the row, so all its parts share one vertical middle (anchors that
    -- disagree in height make the game stretch a text)
    local line1 = CreateFrame("Frame", nil, row)
    line1:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    line1:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    line1:SetHeight(24)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(12, 12)
    row.icon:SetPoint("LEFT", line1, "LEFT", 9, 0)
    row.class = row:CreateTexture(nil, "ARTWORK")
    row.class:SetSize(16, 16)
    row.class:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.name = W.Text(row, 13, "GameFontNormal")
    row.name:SetPoint("LEFT", row.class, "RIGHT", 6, 0)
    row.name:SetJustifyH("LEFT")
    row.char = W.Text(row, 12)
    row.char:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
    row.char:SetPoint("RIGHT", line1, "RIGHT", -8, 0)
    row.char:SetJustifyH("LEFT")
    row.char:SetWordWrap(false)
    row.detail = W.Text(row, 11, "GameFontDisableSmall")
    row.detail:SetPoint("TOPLEFT", row, "TOPLEFT", 47, -24)
    row.detail:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -24)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)
    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    row:SetScript("OnClick", function(self, button)
        local r = self.data
        if not r or r.demo then return end
        if button == "RightButton" then
            OpenMenu(self)
        elseif r.charKey and ns.IsPresent(r.status) and ChatFrame_SendTell then
            ChatFrame_SendTell(ns.WhisperTarget(r.person.chars[r.charKey].name))
        end
    end)
    rows[i] = row
    return row
end

local function VisibleRows()
    local out = {}
    for _, r in ipairs(ns.Rows()) do
        if ns.db.showOffline or ns.IsPresent(r.status) or r.status == "silent" or r.status == "unknown" then
            out[#out + 1] = r
        end
    end
    return out
end

local function UpdateList()
    local data = VisibleRows()
    local rowH = ns.db.showDetails and ROW_FULL or ROW_SHORT
    local maxRows = MAX_ROWS
    if win.docked and win.dockHeight then
        maxRows = math.max(2, math.floor((win.dockHeight - 122) / rowH)) -- glued: as tall as the Blizzard window
    end
    local visible = math.min(#data, maxRows)
    offset = math.max(0, math.min(offset, #data - visible))
    for i = 1, visible do
        local row = rows[i] or MakeRow(i)
        local r = data[i + offset]
        row.data = r
        row:SetHeight(rowH)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        ns.SetStatusIcon(row.icon, r.status)
        ns.SetClassIcon(row.class, r.char and r.char.class)
        local present = ns.IsPresent(r.status) or r.status == "silent"
        W.PaintBar(row, r.char and r.char.class, present)
        row.class:SetDesaturated(not present)
        row.name:SetText(r.name)
        if present then row.name:SetTextColor(1, 0.82, 0) else row.name:SetTextColor(0.55, 0.55, 0.55) end
        row.char:SetText(r.char and CharLine(r.char, not present) or "")
        row.detail:SetText(DetailText(r))
        row.detail:SetShown(ns.db.showDetails)
        row:Show()
    end
    for i = visible + 1, #rows do
        rows[i]:Hide()
        rows[i].data = nil
    end
    win.empty:SetShown(#data == 0)
    local listH = math.max(visible, 2) * rowH
    win.list:SetHeight(listH)
    return listH
end

local function UpdateUI()
    if ns.UpdateBroker then ns.UpdateBroker() end
    if not (win and win:IsShown()) then return end
    local n, total = ns.CountOnline()
    win.count:SetText(n .. "/" .. total .. (ns.demoRows and ("  |cffff9933" .. L("demo_tag") .. "|r") or ""))
    if win.tab == "settings" then
        win:SetHeight(math.max(win.settings:GetHeight() + 50, win.docked and win.dockHeight or 0))
    else
        local listH = UpdateList()
        win:SetHeight(win.docked and win.dockHeight or (listH + 122))
    end
end

-- ----- window -----
local function PlaceWindow()
    if not win or win.moverOwned or win.docked then return end
    local p = type(ns.db.window) == "table" and ns.db.window.point and ns.db.window or DEFAULT_POS
    win:ClearAllPoints()
    win:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
end

local function StoreWindowPos(point, relPoint, x, y)
    ns.db.window = { point = point, relPoint = relPoint, x = x, y = y }
end

local function SelectTab(which)
    win.tab = which
    local list = which == "list"
    win.listPage:SetShown(list)
    win.settings:SetShown(not list)
    win.tabList:SetSelected(list)
    win.tabSettings:SetSelected(not list)
    if not list and win.settings.RefreshAll then win.settings.RefreshAll() end
    if menu then menu:Hide() end
    UpdateUI()
end

local function AddFromBox()
    if ns.AddAndInvite(win.addBox:GetText()) then
        win.addBox:SetText("")
        win.addBox:ClearFocus()
    end
end

local function CreateListPage()
    local page = CreateFrame("Frame", nil, win)
    page:SetPoint("TOPLEFT", 0, -34)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    win.listPage = page

    win.list = CreateFrame("Frame", nil, page)
    win.list:SetPoint("TOPLEFT", 8, -4)
    win.list:SetPoint("TOPRIGHT", -8, -4)
    win.list:SetHeight(ROW_FULL * 2)
    win.list:EnableMouseWheel(true)
    win.list:SetScript("OnMouseWheel", function(_, delta) ns.WindowWheel(delta) end)
    win.empty = W.Text(win.list, 12, "GameFontDisable")
    win.empty:SetPoint("TOPLEFT", 8, -8)
    win.empty:SetPoint("TOPRIGHT", -8, -8)
    win.empty:SetJustifyH("LEFT")
    win.empty:SetText(L("nobody"))

    -- bottom: add a character / pick from the Blizzard friends
    local pick = W.Button(page, L("from_friends"), 98)
    pick:SetPoint("RIGHT", page, "BOTTOMRIGHT", -16, 53)
    pick:SetScript("OnClick", function() ns.TogglePicker(win) end)
    local add = W.Button(page, L("add"), 86)
    add:SetPoint("RIGHT", pick, "LEFT", -4, 0)
    add:SetScript("OnClick", AddFromBox)
    win.addBox = W.EditBox(page, 200, 48)
    win.addBox:SetPoint("LEFT", page, "BOTTOMLEFT", 18, 53)
    win.addBox:SetPoint("RIGHT", add, "LEFT", -8, 0)
    win.addBox:SetScript("OnEnterPressed", AddFromBox)
    win.addHint = W.Text(win.addBox, 11, "GameFontDisableSmall")
    win.addHint:SetPoint("LEFT", 6, 0)
    win.addHint:SetText(L("add_hint"))
    win.addBox:SetScript("OnTextChanged", function(self) win.addHint:SetShown(self:GetText() == "") end)
    ns.AttachSuggestions(win.addBox, function(name) ns.AddAndInvite(name) end)

    -- bottom: my note, shown to everyone on my list
    local noteLabel = W.Text(page, 12, "GameFontNormalSmall")
    noteLabel:SetPoint("LEFT", page, "BOTTOMLEFT", 14, 24)
    noteLabel:SetText(L("my_note"))
    win.noteBox = W.EditBox(page, 100, 80)
    win.noteBox:SetPoint("LEFT", noteLabel, "RIGHT", 10, 0)
    win.noteBox:SetPoint("RIGHT", page, "BOTTOMRIGHT", -14, 24)
    win.noteBox:SetScript("OnEnterPressed", function(self)
        ns.SetMyNote(self:GetText())
        self:ClearFocus()
    end)
    win.noteBox:SetScript("OnEscapePressed", function(self)
        self:SetText(ns.db.me.note)
        self:ClearFocus()
    end)
end

-- Esc closes the window. Elsewhere through UISpecialFrames; on WoW Forever with a handler of its own, because
-- Forever's protected Group Finder starts from the same UISpecialFrames close stack, and an addon frame there taints
-- it (C_LFGList.Search stops working) - the way Better Friend List does it. Keyboard propagation cannot change in
-- combat: then the window just closes and the key goes on as well.
local function CloseOnEscape(frame)
    if not ns.IsForever() then
        if UISpecialFrames then table.insert(UISpecialFrames, frame:GetName()) end
        return
    end
    if not (frame.EnableKeyboard and frame.SetPropagateKeyboardInput) then return end
    local function propagate(on)
        if InCombatLockdown and InCombatLockdown() then return false end
        frame:SetPropagateKeyboardInput(on)
        return true
    end
    frame:EnableKeyboard(true)
    propagate(true)
    frame:HookScript("OnShow", function() propagate(true) end)
    frame:SetScript("OnKeyDown", function(self, key)
        if key ~= "ESCAPE" then return end
        local swallowed = propagate(false)
        self:Hide()
        if swallowed then ns.After(0, function() propagate(true) end) end
    end)
end
ns.CloseOnEscape = CloseOnEscape

local function SetWindowScale(scale)
    scale = math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(scale * 20 + 0.5) / 20))
    ns.db.scale = scale
    if win then win:SetScale(scale) end
end

-- Mouse wheel over the window: Ctrl = window size (like the roll window in Who Won That), otherwise scroll the list.
local function WindowWheel(delta)
    if IsControlKeyDown and IsControlKeyDown() then
        SetWindowScale((ns.db.scale or 1) + (delta > 0 and 0.05 or -0.05))
    else
        offset = offset - delta
        UpdateUI()
    end
end

-- The corner grip: drag to change the width (the height follows the list by itself).
local function BuildGrip()
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() win:StartSizing("RIGHT") end)
    grip:SetScript("OnMouseUp", function()
        win:StopMovingOrSizing()
        ns.db.width = math.floor(math.max(MIN_W, math.min(MAX_W, win:GetWidth())) + 0.5)
        win:SetWidth(ns.db.width)
        UpdateUI()
    end)
    W.Tooltip(grip, L("opt_scale"), L("tip_resize"))
end

local function CreateWindow()
    win = CreateFrame("Frame", "PrivateFriendsListFrame", UIParent, "BackdropTemplate")
    win:SetSize(math.max(MIN_W, math.min(MAX_W, ns.db.width or MIN_W)), 200)
    win:SetResizable(true)
    if win.SetResizeBounds then
        win:SetResizeBounds(MIN_W, 100, MAX_W, 2000)
    end
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta) WindowWheel(delta) end)
    win:SetFrameStrata("MEDIUM")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self)
        if not ns.db.lockWindow and not self.moverOwned and not self.docked then self:StartMoving() end
    end)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.moverOwned or self.docked then return end
        local point, _, relPoint, x, y = self:GetPoint(1)
        if point then StoreWindowPos(point, relPoint, x, y) end
    end)
    Theme.Panel(win)
    win:SetScale(ns.db.scale or 1)
    PlaceWindow()
    ns.CloseOnEscape(win)

    local logo = win:CreateTexture(nil, "ARTWORK")
    logo:SetSize(20, 20)
    logo:SetPoint("TOPLEFT", 10, -8)
    logo:SetTexture(ns.ICON)
    win.tabList = W.Tab(win, L("tab_list"), function() SelectTab("list") end)
    win.tabList:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    win.tabSettings = W.Tab(win, L("tab_settings"), function() SelectTab("settings") end)
    win.tabSettings:SetPoint("LEFT", win.tabList, "RIGHT", 2, 0)
    win.count = W.Text(win, 12)
    win.count:SetPoint("LEFT", win.tabSettings, "RIGHT", 10, 0)

    local close = Theme.CloseButton(win)
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() win:Hide() end)

    CreateListPage()
    BuildGrip()
    win.settings = ns.BuildSettings(win)
    win.settings:SetPoint("TOPLEFT", 0, -38)
    win.settings:SetPoint("TOPRIGHT", 0, -38)

    win:SetScript("OnShow", function(self)
        self.noteBox:SetText(ns.db.me.note or "")
        UpdateUI()
    end)
    win:SetScript("OnHide", function()
        if menu then menu:Hide() end
        if ns.demoRows then ns.ToggleDemo() end -- closing the window ends the demo
    end)
    -- "last seen 5 min ago" has to move on while the window is open
    local elapsed = 0
    win:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 30 then
            elapsed = 0
            UpdateUI()
        end
    end)
    SelectTab("list")
    win:Hide()
end

local function EnsureWindow()
    if not win then CreateWindow() end
    return win
end

local function ShowWindow(tab)
    EnsureWindow()
    win:Show()
    if tab then SelectTab(tab) else UpdateUI() end
end

local function ToggleWindow()
    if win and win:IsShown() then
        win:Hide()
    else
        ShowWindow()
    end
end

ns.UpdateUI = UpdateUI
ns.ShowWindow = ShowWindow
ns.ToggleWindow = ToggleWindow
ns.EnsureWindow = EnsureWindow
ns.PlaceWindow = PlaceWindow
ns.StoreWindowPos = StoreWindowPos
ns.SetWindowScale = SetWindowScale
ns.WindowWheel = WindowWheel

-- ----- /pfl demo: a sample list, so the window can be seen (and placed) before anyone is added -----
local function DemoRows()
    local now = time()
    local function row(key, name, status, ch, note, lastSeen, lastZone)
        return { key = key, demo = true, name = name, status = status, charKey = key, char = ch, note = note,
            person = { chars = {}, lastSeen = lastSeen, lastZone = lastZone } }
    end
    return {
        row("d1", "Kaelen", "online", { key = "d1", name = "Kaelen", class = "ROGUE", raceID = 1, level = 42, xp = 63,
            zone = "Stranglethorn Vale", subzone = "Booty Bay", inst = "p", group = "P3", guild = "Nocne Wilki", ilvl = 37,
            profs = "Alchemia 150, Zielarstwo 175", version = ns.VERSION }, "tylko na chwilę"),
        row("d2", "Kasia", "afk", { key = "d2", name = "Mrozna", class = "MAGE", raceID = 7, level = 60,
            zone = "Ironforge", subzone = "The Commons" }),
        row("d3", "Tomek", "dnd", { key = "d3", name = "Grubytom", class = "WARRIOR", raceID = 3, level = 57,
            zone = "Blackrock Mountain", inst = "r", group = "R32" }),
        row("d4", "Ania", "offline", { key = "d4", name = "Leafy", class = "DRUID", raceID = 4, level = 31 }, nil,
            now - 7200, "Ashenvale"),
        row("d5", "Michał", "offline", { key = "d5", name = "Holymike", class = "PRIEST", raceID = 1, level = 60 }, nil,
            now - 3 * 86400, "Stormwind City"),
    }
end

local function ToggleDemo()
    if ns.demoRows then
        ns.demoRows = nil
        ns.Print(L("demo_off"))
        UpdateUI()
        return
    end
    EnsureWindow() -- first: building the window hides it, and hiding the window ends a running demo
    ns.demoRows = DemoRows()
    ns.Print(L("demo_on"))
    ShowWindow("list")
    ns.Notify(L("n_online", "Kaelen", ns.ColorName("Kaelen", "ROGUE") .. " (" .. L("lv", 42) .. ") - Stranglethorn Vale"),
        "online")
    ns.After(1.5, function() if ns.demoRows then ns.Notify(L("n_afk", "Kasia"), "afk", true) end end)
end
ns.ToggleDemo = ToggleDemo
