-- Private Friends List: the main window - tab "List" (everyone on the private list: status, class, level, race, zone,
-- group, note, last seen) and a "Settings" tab that opens Monra Addons. Right-click a person for their own options.
local _, ns = ...

local L, Theme, W = ns.L, ns.Theme, ns.W

local MIN_W, MAX_W = 440, 760
local MIN_SCALE, MAX_SCALE = 0.7, 1.5
local ROW_FULL, ROW_SHORT = 40, 30 -- short rows still fit the level under the status dot
local INVITE_W = 28 -- room kept at the right end of a row for its invite button
local ATTUNE_SIZE = 16 -- raid attunement icons at the right end of a row
local MAX_ROWS = 10 -- more people scroll with the mouse wheel
local DEFAULT_POS = { point = "CENTER", relPoint = "CENTER", x = 0, y = 80 }
ns.WINDOW_DEFAULT_POS = DEFAULT_POS -- the movers reset to this too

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

-- "Name  Warrior" (class-colored name; grey for someone offline). The level has its own column under the status
-- dot and the race is in the tooltip, so the line stays short. When the character has the person's name, the name
-- is not said twice: only the class, in its color.
local function CharLine(r, dim)
    local ch = r.char
    local name = ns.DisplayName(ch.name)
    local class = ns.ClassName(ch.class)
    if name == r.name then
        if not class then return "" end
        return dim and ("|cff8c8c8c" .. class .. "|r") or ns.ColorName(class, ch.class)
    end
    if dim then
        return "|cff8c8c8c" .. name .. (class and ("  " .. class) or "") .. "|r"
    end
    return ns.ColorName(name, ch.class) .. (class and ("  |cffc8c8c8" .. class .. "|r") or "")
end
ns.RowCharLine = CharLine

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
-- Values carry their own colors (labels stay grey), so the tooltip reads at a glance.
local STATUS_COLOR = {
    online = "ff4dff4d", silent = "ff8cbf8c", afk = "ffff9933", dnd = "ffff5555", offline = "ff8c8c8c",
    unknown = "ff8c8c8c",
}
-- the game's "disabled" grey is hard to read on a tinted theme: its own dim colour, which keeps its contrast
local function Readable(fs)
    local look = ns.Theme.Palette()
    if look then fs:SetTextColor(look.dim[1], look.dim[2], look.dim[3]) end
end

local C_GOLD, C_XP, C_GUILD, C_ILVL, C_ATTUNE = "ffffd100", "ffb48cff", "ff40ff40", "ff66ccff", "ffcc8cff"
local C_PROFS, C_VERSION, C_ZONE, C_GROUP, C_HINT = "ffe0c080", "ff9d9d9d", "ffffe680", "ff88bbff", "ff80ccff"

local function Paint(color, text) return "|c" .. color .. text .. "|r" end

-- The tooltip as data: { left, right } pairs, { text } for a single line (" " is a gap).
local function TooltipLines(r)
    local out = {}
    local function pair(left, right) out[#out + 1] = { left, right } end
    local ch = r.char
    pair(Paint(C_GOLD, r.name), Paint(STATUS_COLOR[r.status] or STATUS_COLOR.offline, ns.StatusText(r.status)))
    if ch then
        pair(L("tt_char"), ns.ColorName(ns.DisplayName(ch.name), ch.class))
        if ch.level then
            local lvl = Paint(C_GOLD, tostring(ch.level))
            local maxLevel = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
            if ch.xp and ns.IsPresent(r.status) and ch.level < maxLevel then
                lvl = lvl .. "  " .. Paint(C_XP, L("tt_xp", ch.xp))
            end
            pair(L("tt_level"), lvl)
        end
        local race, class = ns.RaceName(ch.raceID), ns.ClassName(ch.class)
        if race or class then
            local bits = {}
            if race then bits[#bits + 1] = race end
            if class then bits[#bits + 1] = ns.ColorName(class, ch.class) end
            pair(L("tt_raceclass"), table.concat(bits, " "))
        end
        if ch.guild then pair(L("tt_guild"), Paint(C_GUILD, "<" .. ch.guild .. ">")) end
        if ch.ilvl then pair(L("tt_ilvl"), Paint(C_ILVL, tostring(ch.ilvl))) end
        if ch.profs then pair(L("tt_profs"), Paint(C_PROFS, ch.profs)) end
        local raids = ns.AttuneRaids(ch.attunes)
        if #raids > 0 then
            local names = {}
            for _, raid in ipairs(raids) do
                names[#names + 1] = "|T" .. raid.icon .. ":14:14:0:0:64:64:5:59:5:59|t " .. L(raid.name)
            end
            pair(L("tt_attune"), Paint(C_ATTUNE, table.concat(names, ", ")))
        end
        local live = r.charKey and ns.LiveOf(r.charKey)
        if live and live.quests and (ns.IsPresent(r.status) or r.status == "silent") then
            local shared, helpable = ns.QuestRelations(live.quests)
            local function list(title, ids, color)
                if #ids == 0 then return end
                out[#out + 1] = { " " }
                out[#out + 1] = { Paint(color, L(title, #ids)) }
                for i = 1, math.min(#ids, 5) do out[#out + 1] = { "  " .. ns.QuestTitle(ids[i]) } end
                if #ids > 5 then out[#out + 1] = { Paint(C_VERSION, "  " .. L("tt_quest_more", #ids - 5)) } end
            end
            list("tt_quests_shared", shared, C_GROUP)
            list("tt_quests_help", helpable, C_GUILD)
        end
        if ch.version then pair(L("tt_version"), Paint(C_VERSION, ch.version)) end
        if ns.IsPresent(r.status) or r.status == "silent" then
            local where = Where(ch)
            if where then pair(L("tt_where"), Paint(C_ZONE, where)) end
            if ch.inst and INSTANCE[ch.inst] then pair(L("tt_inst"), Paint(C_GROUP, L(INSTANCE[ch.inst]))) end
            local grp = GroupText(ch.group)
            if grp then pair(L("tt_group"), Paint(C_GROUP, grp)) end
        end
    end
    if r.note and r.note ~= "" then
        out[#out + 1] = { " " }
        out[#out + 1] = { Paint("ffd6c27a", "\"" .. r.note .. "\"") }
    end
    local others = {}
    for ckey, info in pairs(r.person.chars) do
        if not ch or ckey ~= ch.key then others[#others + 1] = info end
    end
    if #others > 0 then
        out[#out + 1] = { " " }
        out[#out + 1] = { Paint(C_GOLD, L("tip_chars")) }
        for _, info in ipairs(others) do
            local bits = {}
            if info.level then bits[#bits + 1] = Paint(C_GOLD, tostring(info.level)) end
            local class = ns.ClassName(info.class)
            if class then bits[#bits + 1] = ns.ColorName(class, info.class) end
            pair(ns.ColorName(ns.DisplayName(info.name), info.class), table.concat(bits, "  "))
        end
    end
    out[#out + 1] = { " " }
    if ns.IsPresent(r.status) then out[#out + 1] = { Paint(C_HINT, L("tip_click")) } end
    out[#out + 1] = { Paint(C_HINT, L("tip_right")) }
    if r.person.muted then out[#out + 1] = { Paint(C_VERSION, L("tip_muted")) } end
    return out
end
ns.RowTooltipLines = TooltipLines

local function RowTooltip(row)
    local r = row.data
    if not r or not GameTooltip then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    for _, line in ipairs(TooltipLines(r)) do
        if line[2] then
            GameTooltip:AddDoubleLine(line[1], line[2], 0.7, 0.7, 0.7, 1, 1, 1)
        else
            GameTooltip:AddLine(line[1], 1, 1, 1, true)
        end
    end
    GameTooltip:Show()
end

-- Invite the character a person is online with to our group.
local function InvitePerson(pkey)
    local p = ns.db.people[pkey]
    local status, ckey = ns.PersonState(pkey)
    if p and ckey and ns.IsPresent(status) then
        local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
        if invite then pcall(invite, ns.WhisperTarget(p.chars[ckey].name)) end
    end
end

-- ----- per-person menu (right-click) -----
local function CreateMenu()
    menu = CreateFrame("Frame", nil, win, "BackdropTemplate")
    menu:SetSize(220, 208)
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
    menu.invite = W.Button(menu, L("menu_invite"), 202)
    menu.invite:SetPoint("BOTTOM", 0, 38)
    menu.invite:SetScript("OnClick", function()
        InvitePerson(menu.pkey)
        menu:Hide()
    end)
    menu.help = W.Button(menu, L("menu_help"), 202)
    menu.help:SetPoint("BOTTOM", 0, 66)
    menu.help:SetScript("OnClick", function()
        local _, ckey = ns.PersonState(menu.pkey)
        local live = ckey and ns.LiveOf(ckey)
        local shared, helpable = ns.QuestRelations(live and live.quests)
        local ids = #helpable > 0 and helpable or shared
        if #ids > 0 then
            local names = {}
            for i = 1, math.min(#ids, 3) do names[#names + 1] = ns.QuestLink(ids[i]) end
            local p = ns.db.people[menu.pkey]
            if not (p and p.chars[ckey]) then menu:Hide() return end -- gone while the menu was open
            local who = ns.PlayerLink(p.chars[ckey].name or ckey, ns.PersonName(p))
            ns.Print(L("help_started", who, table.concat(names, ", ")))
            InvitePerson(menu.pkey)
            ns.OpenQuest(ids[1])
        end
        menu:Hide()
    end)
    menu.remove = W.Button(menu, L("menu_remove"), 96)
    menu.remove:SetPoint("BOTTOMRIGHT", -10, 10)
    menu.remove:SetScript("OnClick", function(self)
        if not ns.db.people[menu.pkey] then
            menu:Hide()
        elseif self.armed then
            ns.Print(L("removed", ns.PersonName(ns.db.people[menu.pkey])))
            ns.RemovePerson(menu.pkey)
            menu:Hide()
        else
            self.armed = true -- second click removes: no accidental removal
            self:SetText(L("menu_sure"))
        end
    end)
    menu:SetScript("OnHide", function()
        menu.label:ClearFocus()
        menu.pkey = nil
        menu.remove.armed = false
        menu.remove:SetText(L("menu_remove"))
    end)
    menu:Hide()
end

local function OpenMenu(row)
    local r = row.data
    if not r or r.demo then return end
    if not menu then CreateMenu() end
    menu.label:ClearFocus()
    menu.pkey = r.key
    menu.title:SetText(r.name)
    menu.label:SetText(r.person.label or "")
    menu.notify.Refresh()
    menu.whisper:SetEnabled(ns.IsPresent(r.status))
    menu.invite:SetEnabled(ns.IsPresent(r.status))
    local _, helpKey = ns.PersonState(r.key)
    local helpLive = helpKey and ns.LiveOf(helpKey)
    local hs, hh = ns.QuestRelations(helpLive and helpLive.quests)
    menu.help:SetEnabled(ns.IsPresent(r.status) and (#hs + #hh) > 0)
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
    -- left column: the status dot with the level under it, then a big class icon across the row
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(12, 12)
    row.level = W.Text(row, 10)
    row.level:SetPoint("TOP", row.icon, "BOTTOM", 0, -2)
    row.level:SetJustifyH("CENTER")
    row.class = row:CreateTexture(nil, "ARTWORK")
    row.class:SetPoint("LEFT", row, "LEFT", 30, 0)
    -- line 1 lives in a strip across the top of the row, so all its parts share one vertical middle (anchors that
    -- disagree in height make the game stretch a text)
    local line1 = CreateFrame("Frame", nil, row)
    line1:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    line1:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    row.line1 = line1
    row.name = W.Text(row, 13, "GameFontNormal")
    row.name:SetPoint("LEFT", line1, "LEFT", 68, 0)
    row.name:SetJustifyH("LEFT")
    -- right end of line 1: the item level, then one small icon per raid attunement (placed in UpdateList)
    row.attune = {}
    for k = 1, ns.ATTUNE_MAX do
        local tex = row:CreateTexture(nil, "ARTWORK")
        tex:SetSize(ATTUNE_SIZE, ATTUNE_SIZE)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tex:Hide()
        row.attune[k] = tex
    end
    row.ilvl = W.Text(row, 11)
    row.ilvl:SetJustifyH("RIGHT")
    row.char = W.Text(row, 12)
    row.char:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
    row.char:SetPoint("RIGHT", row.ilvl, "LEFT", -8, 0)
    row.char:SetJustifyH("LEFT")
    row.char:SetWordWrap(false)
    row.detail = W.Text(row, 11, "GameFontDisableSmall")
    Readable(row.detail)
    row.detail:SetPoint("TOPLEFT", row, "TOPLEFT", 68, -24)
    row.detail:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8 - INVITE_W, -24)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)
    -- invite button at the right end of the row, like the one on a Blizzard friend card
    row.invite = W.Button(row, "+", INVITE_W - 6, 22)
    row.invite:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.invite:SetScript("OnClick", function(self)
        local r = self:GetParent().data
        if r and not r.demo then InvitePerson(r.key) end
    end)
    row.invite:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L("menu_invite"))
            GameTooltip:Show()
        end
    end)
    row.invite:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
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

-- Geometry that depends on the row height (full rows have a detail line under line 1); done when it changes.
local function LayoutRow(row, rowH)
    if row.layoutH == rowH then return end
    row.layoutH = rowH
    local full = rowH == ROW_FULL
    row:SetHeight(rowH)
    row.line1:SetHeight(full and 24 or rowH)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 10, full and -6 or -3)
    local size = full and 32 or 24
    row.class:SetSize(size, size)
    row.detail:SetShown(full)
end

-- Item level and attunement icons at the right end of line 1; the character text ends where they start.
local function PaintGear(row, ch, present)
    local raids = ns.AttuneRaids(ch and ch.attunes)
    local x = -8 - INVITE_W
    for k = ns.ATTUNE_MAX, 1, -1 do
        local tex = row.attune[k]
        local raid = raids[k - (ns.ATTUNE_MAX - #raids)]
        if raid then
            tex:SetTexture(raid.icon)
            tex:SetDesaturated(not present)
            tex:ClearAllPoints()
            tex:SetPoint("RIGHT", row.line1, "RIGHT", x, 0)
            tex:Show()
            x = x - ATTUNE_SIZE - 2
        else
            tex:Hide()
        end
    end
    row.ilvl:ClearAllPoints()
    row.ilvl:SetPoint("RIGHT", row.line1, "RIGHT", #raids > 0 and x - 4 or x, 0)
    row.ilvl:SetText(ch and ch.ilvl and L("row_ilvl", ch.ilvl) or "")
    if present then row.ilvl:SetTextColor(0.4, 0.8, 1) else row.ilvl:SetTextColor(0.55, 0.55, 0.55) end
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
        maxRows = math.max(2, math.floor((win.dockHeight - 122) / rowH)) -- glued: never taller than the Blizzard window
    end
    local visible = math.min(#data, maxRows)
    offset = math.max(0, math.min(offset, #data - visible))
    for i = 1, visible do
        local row = rows[i] or MakeRow(i)
        local r = data[i + offset]
        row.data = r
        LayoutRow(row, rowH)
        local y = -(i - 1) * rowH
        if row.placedY ~= y then -- anchors only change with the row height
            row.placedY = y
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, y)
            row:SetPoint("TOPRIGHT", 0, y)
        end
        ns.SetStatusIcon(row.icon, r.status)
        ns.SetClassIcon(row.class, r.char and r.char.class)
        local present = ns.IsPresent(r.status) or r.status == "silent"
        local lvl = r.char and r.char.level
        row.level:SetText(lvl and lvl > 0 and tostring(lvl) or "")
        local cr, cg, cb = 0.55, 0.55, 0.55 -- name and level: gold in game, grey otherwise
        if present then cr, cg, cb = 1, 0.82, 0 end
        row.level:SetTextColor(cr, cg, cb)
        W.PaintBar(row, r.char and r.char.class, present)
        row.class:SetDesaturated(not present)
        row.name:SetText(r.name)
        row.name:SetTextColor(cr, cg, cb)
        PaintGear(row, r.char, present)
        row.char:SetText(r.char and CharLine(r, not present) or "")
        row.detail:SetText(DetailText(r))
        row.invite:SetShown(ns.IsPresent(r.status) and not r.demo)
        row:Show()
    end
    for i = visible + 1, #rows do
        rows[i]:Hide()
        rows[i].data = nil
    end
    win.empty:SetShown(#data == 0)
    local listH = (#data == 0 and 2 or visible) * rowH
    win.list:SetHeight(listH)
    return listH
end

local function UpdateUI()
    if ns.UpdateBroker then ns.UpdateBroker() end
    if not (win and win:IsShown()) then return end
    local n, total = ns.CountOnline()
    win.count:SetText(n .. "/" .. total .. (ns.demoRows and ("  |cffff9933" .. L("demo_tag") .. "|r") or ""))
    win:SetHeight(UpdateList() + 122)
    -- one piece with the game window in Monra UI's look: the same height
    if win.docked and win.dockHeight and ns.Theme.InMonraUI() and win:GetHeight() < win.dockHeight then
        win:SetHeight(win.dockHeight)
    end
end

-- ----- window -----
local function PlaceWindow()
    if not win or win.moverOwned or win.docked then return end
    local p = type(ns.db.window) == "table" and ns.db.window.point and ns.db.window or DEFAULT_POS
    local x, y = p.x, p.y
    if MonraScale then x, y = MonraScale.FromSaved(win, x, y) end
    win:ClearAllPoints()
    win:SetPoint(p.point, UIParent, p.relPoint, x, y)
end

-- (saved offsets are in the units of the window's own size, without the shared Monra one)
local function StoreWindowPos(point, relPoint, x, y)
    if MonraScale and win then x, y = MonraScale.ToSaved(win, x, y) end
    ns.db.window = { point = point, relPoint = relPoint, x = x, y = y }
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
    Readable(win.empty)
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
    Readable(win.addHint)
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
    win.noteBox:SetScript("OnEditFocusLost", function(self)
        ns.SetMyNote(self:GetText())
    end)
    win.noteBox:SetScript("OnEscapePressed", function(self)
        self:SetText(ns.db.me.note)
        self:ClearFocus()
    end)
end

-- Esc closes the window. Elsewhere through UISpecialFrames; on WoW Forever with a handler of its own, because
-- Forever's protected Group Finder starts from the same UISpecialFrames close stack, and an addon frame there taints
-- it (C_LFGList.Search stops working). Which keys go on to the game cannot be changed
-- during a fight, so the window takes the keyboard out of a fight only: otherwise one built in a fight would
-- swallow every key.
local function CloseOnEscape(frame)
    if not ns.IsForever() then
        if UISpecialFrames then table.insert(UISpecialFrames, frame:GetName()) end
        return
    end
    if not (frame.EnableKeyboard and frame.SetPropagateKeyboardInput) then return end
    local function inCombat() return InCombatLockdown and InCombatLockdown() and true or false end
    local function listen()
        local on = not inCombat()
        if on then frame:SetPropagateKeyboardInput(true) end
        frame:EnableKeyboard(on)
    end
    listen()
    frame:HookScript("OnShow", listen)
    frame:SetScript("OnKeyDown", function(self, key)
        if inCombat() then return end
        self:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key ~= "ESCAPE" then return end
        self:Hide()
        ns.After(0, listen)
    end)
    -- PLAYER_REGEN_DISABLED comes just before the lockdown; a frame of its own, so the window's events stay its own
    local combat = CreateFrame("Frame")
    combat:RegisterEvent("PLAYER_REGEN_DISABLED")
    combat:RegisterEvent("PLAYER_REGEN_ENABLED")
    combat:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then frame:EnableKeyboard(false) else listen() end
    end)
end
ns.CloseOnEscape = CloseOnEscape

local function SetWindowScale(scale)
    scale = math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(scale * 20 + 0.5) / 20))
    ns.db.scale = scale
    if win then
        if MonraScale then MonraScale.Update(win) else win:SetScale(scale) end
        if win.docked and ns.RedockWindow then
            ns.RedockWindow()
            UpdateUI()
        end
    end
end

-- Mouse wheel over the window scrolls the list.
local function WindowWheel(delta)
    if menu then menu:Hide() end
    offset = offset - delta
    UpdateUI()
end

-- The corner grip: drag to change the width (the height follows the list by itself).
local function BuildGrip()
    local grip = CreateFrame("Button", nil, win)
    grip.padSkip = true -- resizing is a mouse drag
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        win._resizing = true
        win:StartSizing("RIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        win:StopMovingOrSizing()
        win._resizing = nil
        ns.db.width = math.floor(math.max(MIN_W, math.min(MAX_W, win:GetWidth())) + 0.5)
        win:SetWidth(ns.db.width)
        if win.docked and ns.RedockWindow then ns.RedockWindow() end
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
    if ns.Theme.InMonraUI() then
        -- the title strip of Monra UI's windows
        local look = MonraUI.UI.STYLE
        local bar = win:CreateTexture(nil, "BACKGROUND", nil, -7)
        bar:SetPoint("TOPLEFT", 1, -1)
        bar:SetPoint("TOPRIGHT", -1, -1)
        bar:SetHeight(35)
        bar:SetColorTexture(look.bar[1], look.bar[2], look.bar[3], 1)
        local line = win:CreateTexture(nil, "BACKGROUND", nil, -6)
        line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
        line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
        line:SetHeight(1)
        line:SetColorTexture(look.trim[1], look.trim[2], look.trim[3], 0.8)
    end
    win:SetScale(ns.db.scale or 1)
    PlaceWindow()
    ns.CloseOnEscape(win)

    local logo = win:CreateTexture(nil, "ARTWORK")
    logo:SetSize(20, 20)
    logo:SetPoint("TOPLEFT", 10, -8)
    logo:SetTexture(ns.ICON)
    win.tabList = W.Tab(win, L("tab_list"), function() end)
    win.tabList:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    win.tabSettings = W.Tab(win, L("tab_settings"), function() ns.OpenOptions() end) -- in Monra Addons
    win.tabSettings:SetPoint("LEFT", win.tabList, "RIGHT", 4, 0)
    win.count = W.Text(win, 12)
    win.count:SetPoint("LEFT", win.tabSettings, "RIGHT", 10, 0)

    local close = Theme.CloseButton(win)
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() win:Hide() end)

    CreateListPage()
    BuildGrip()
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
    win.tabList:SetSelected(true)
    win.tabSettings:SetSelected(false)
    if type(_G.MonraGamepad) == "table" and type(_G.MonraGamepad.AttachNav) == "function" then
        local padBar = _G.MonraGamepad.CreatePromptBar and _G.MonraGamepad.CreatePromptBar(win, {
            { key = "A", label = L("pad_select") },
            { key = "X", label = L("pad_menu") },
            { key = "LT/RT", label = L("pad_scroll") },
            { key = "B", label = L("pad_back") },
        }, { height = 24, below = true })
        win.gamepadNav = _G.MonraGamepad.AttachNav(win, {
            promptBar = padBar,
            auto = true, -- rows and buttons: D-pad, A, and X for a person's menu
            -- docked beside the game's friends window the pad is that window's until the player hands it over
            beside = function() return win.docked == true end,
            getRoot = function()
                local pick = _G.PrivateFriendsListPicker
                return menu and menu:IsShown() and menu or pick and pick:IsShown() and pick or win
            end,
            onPage = function(delta)
                if menu then menu:Hide() end
                offset = offset + delta * 3
                UpdateUI()
            end,
            onCancel = function()
                local pick = _G.PrivateFriendsListPicker
                if menu and menu:IsShown() then menu:Hide()
                elseif pick and pick:IsShown() then pick:Hide()
                else win:Hide() end
            end,
        })
    end
    win:Hide()
    if MonraScale then
        MonraScale.Register(win, {
            own = function() return ns.db.scale or 1 end,
            fit = true,
            place = function()
                if win.docked then
                    if ns.RedockWindow then ns.RedockWindow() end
                else
                    PlaceWindow()
                end
            end,
        })
    end
end

local function EnsureWindow()
    if not win then CreateWindow() end
    return win
end

local function ShowWindow()
    EnsureWindow()
    win:Show()
    UpdateUI()
end

local function ToggleWindow()
    if win and win:IsShown() then
        win:Hide()
    else
        ShowWindow()
    end
end

-- Roster changes (every state message, every person of a RefreshAll) ask for a redraw; many of them in one frame
-- end up as a single rebuild of the list and the minimap text on the next frame.
local uiQueued = false
local listeners = {} -- other addons showing the list (Monra UI's social window)
local function UpdateUISoon()
    if uiQueued then return end
    uiQueued = true
    ns.After(0, function()
        uiQueued = false
        UpdateUI()
        for _, listener in ipairs(listeners) do ns.Guard("List shown elsewhere", listener) end
    end)
end

ns.UpdateUI = UpdateUI
ns.UpdateUISoon = UpdateUISoon
ns.ShowWindow = ShowWindow
ns.ToggleWindow = ToggleWindow
ns.EnsureWindow = EnsureWindow
ns.PlaceWindow = PlaceWindow
ns.StoreWindowPos = StoreWindowPos
ns.SetWindowScale = SetWindowScale
ns.WindowWheel = WindowWheel

-- For other addons of ours: read the list, hear that it changed, open it.
PrivateFriendsListAPI = {
    Rows = function() return ns.Rows() end,
    OnChange = function(listener) listeners[#listeners + 1] = listener end,
    Show = ShowWindow,
}

-- ----- /pfl demo: a sample list, so the window can be seen (and placed) before anyone is added -----
local function DemoRows()
    local now = time()
    local function row(key, name, status, ch, note, lastSeen, lastZone)
        return { key = key, demo = true, name = name, status = status, charKey = key, char = ch, note = note,
            person = { chars = {}, lastSeen = lastSeen, lastZone = lastZone } }
    end
    return {
        row("d1", "Kaelen", "online", { key = "d1", name = "Kaelen", class = "ROGUE", raceID = 1, level = 42, xp = 63,
            zone = "Stranglethorn Vale", subzone = "Booty Bay", inst = "p", group = "P3", guild = "Night Wolves", ilvl = 37,
            profs = "Alchemy 150, Herbalism 175", version = ns.VERSION }, "back in a moment"),
        row("d2", "Kasia", "afk", { key = "d2", name = "Mrozna", class = "MAGE", raceID = 7, level = 60,
            zone = "Ironforge", subzone = "The Commons", ilvl = 66, attunes = "MOBN" }),
        row("d3", "Tomek", "dnd", { key = "d3", name = "Grubytom", class = "WARRIOR", raceID = 3, level = 57,
            zone = "Blackrock Mountain", inst = "r", group = "R32", ilvl = 52, attunes = "M" }),
        row("d4", "Ania", "offline", { key = "d4", name = "Leafy", class = "DRUID", raceID = 4, level = 31 }, nil,
            now - 7200, "Ashenvale"),
        row("d5", "Michael", "offline", { key = "d5", name = "Holymike", class = "PRIEST", raceID = 1, level = 60,
            ilvl = 61, attunes = "MO" }, nil,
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
    ShowWindow()
    ns.Notify(L("n_online", "Kaelen", ns.ColorName("Kaelen", "ROGUE") .. " (" .. L("lv", 42) .. ") - Stranglethorn Vale"),
        "online")
    ns.After(1.5, function() if ns.demoRows then ns.Notify(L("n_afk", "Kasia"), "afk", true) end end)
end
ns.ToggleDemo = ToggleDemo
