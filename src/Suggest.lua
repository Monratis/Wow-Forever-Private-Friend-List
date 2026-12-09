-- Private Friends List: name suggestions for the "add" box. Typing shows matching characters; an empty box shows
-- everyone it knows. Sources, best first: Battle.net friends in this game, the character friend list, the guild,
-- the group, and people whispered recently. A Battle.net account name ("Kasia") also finds that friend's character.
local _, ns = ...

local L, CharKey, FullName, Theme, W = ns.L, ns.CharKey, ns.FullName, ns.Theme, ns.W

local MAX_SHOWN = 8
local cached, cachedAt -- see Candidates
local MAX_RECENT = 20
local ROW_H = 20

local SOURCE_ORDER = { bnet = 1, friend = 2, group = 3, guild = 4, recent = 5 }
local SOURCE_ICON = {
    bnet = "Interface\\FriendsFrame\\Battlenet-Battleneticon",
    friend = "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon",
    group = "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon",
    guild = "Interface\\GossipFrame\\TabardGossipIcon",
    recent = "Interface\\ChatFrame\\UI-ChatWhisperIcon",
}

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j, k end
    return nil
end

local function Plain(v)
    -- the secret check comes first: comparing a secret string (even v ~= "") is itself an error
    return type(v) == "string" and not ns.IsSecret(v) and v ~= ""
end

-- ----- people whispered recently (kept between sessions, newest first) -----
local function RememberWhisper(name)
    if not (Plain(name) and ns.db) then return end
    local full = FullName(name)
    local ckey = CharKey(full)
    if not ckey or ckey == CharKey(ns.MyFullName()) then return end
    local list = ns.db.recent
    if type(list) ~= "table" then
        list = {}
        ns.db.recent = list
    end
    for i = #list, 1, -1 do
        if CharKey(list[i]) == ckey then table.remove(list, i) end
    end
    table.insert(list, 1, full)
    while #list > MAX_RECENT do table.remove(list) end
    cached = nil
end

-- ----- every character we could suggest: { full, key, label, source, online, class, lname, llabel } -----
-- Building the list reads the whole Battle.net list and guild roster, so while someone types it is reused for a
-- moment instead of being rebuilt on every letter (adding a person or a new whisper starts it over).
local CANDIDATE_TTL = 3
local function Candidates()
    local now = GetTime and GetTime() or 0
    if cached and cachedAt and now - cachedAt < CANDIDATE_TTL then return cached end
    local out, seen = {}, {}
    local me = CharKey(ns.MyFullName())
    local function add(name, source, label, online, class)
        if not Plain(name) then return end
        local full = FullName(name)
        local ckey = CharKey(full)
        if not ckey or ckey == me or seen[ckey] or ns.IsListedChar(ckey) then return end
        seen[ckey] = true
        label = Plain(label) and label or nil
        out[#out + 1] = { full = full, key = ckey, label = label, source = source,
            online = online and true or false, class = class, lname = ns.Lower(ns.ShortName(full)),
            llabel = label and ns.Lower(label) or "" }
    end

    for _, f in ipairs(ns.BlizzardFriends()) do
        add(f.full, f.bnet and "bnet" or "friend", f.label, f.online, f.class)
    end
    local inGroup = IsInGroup and SafeCall(IsInGroup)
    if inGroup ~= nil and not ns.IsSecret(inGroup) and inGroup then
        local raid = SafeCall(IsInRaid)
        if ns.IsSecret(raid) then raid = false end
        local members = SafeCall(GetNumGroupMembers)
        for i = 1, (type(members) == "number" and not ns.IsSecret(members)) and members or 0 do
            local unit = raid and ("raid" .. i) or ("party" .. i)
            local full = ns.UnitFullName(unit)
            local _, class = SafeCall(UnitClass, unit)
            if full then add(full, "group", nil, true, Plain(class) and class or nil) end
        end
    end
    local inGuild = IsInGuild and SafeCall(IsInGuild)
    if inGuild ~= nil and not ns.IsSecret(inGuild) and inGuild and GetGuildRosterInfo then
        local total = SafeCall(GetNumGuildMembers)
        for i = 1, (type(total) == "number" and not ns.IsSecret(total)) and total or 0 do
            local name, _, _, _, _, _, _, _, online, _, class = SafeCall(GetGuildRosterInfo, i)
            add(name, "guild", nil, not ns.IsSecret(online) and online or false, Plain(class) and class or nil)
        end
    end
    for _, name in ipairs(type(ns.db.recent) == "table" and ns.db.recent or {}) do
        add(name, "recent")
    end
    cached, cachedAt = out, now
    return out
end

local function ForgetCandidates()
    cached, cachedAt = nil, nil
end

-- Matches for what was typed (start of the name first, then anywhere in the name or the Battle.net name), online
-- people and better sources first.
local function Matches(text)
    local typed = ns.Lower((text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    local scored = {}
    for _, c in ipairs(Candidates()) do
        local name, label = c.lname, c.llabel
        local score
        if ns.IsListedChar(c.key) then
            score = nil -- added while the list was kept
        elseif typed == "" then
            score = 3
        elseif name:sub(1, #typed) == typed or label:sub(1, #typed) == typed then
            score = 1
        elseif name:find(typed, 1, true) or label:find(typed, 1, true) then
            score = 2
        end
        if score then
            c.score = score
            scored[#scored + 1] = c
        end
    end
    table.sort(scored, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        if a.online ~= b.online then return a.online end
        if SOURCE_ORDER[a.source] ~= SOURCE_ORDER[b.source] then
            return SOURCE_ORDER[a.source] < SOURCE_ORDER[b.source]
        end
        return a.full < b.full
    end)
    return scored
end

-- What was typed, turned into a character: the exact name of a known character (with its realm), or a Battle.net
-- account name ("Kasia") for that friend's character; anything else is taken as typed. No guessing from a start of
-- a name: "Kael" must not turn into "Kaelen".
local function Resolve(text)
    text = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if text == "" then return text end
    local typed, typedKey = ns.Lower(text), CharKey(text)
    local byLabel
    for _, c in ipairs(Candidates()) do
        if c.lname == typed or c.key == typedKey then
            return c.full -- the known spelling, with the surname
        end
        if c.label and c.llabel == typed and c.online then byLabel = byLabel or c.full end
    end
    return byLabel or text
end

-- ----- the list under the box -----
local function Attach(box, onPick)
    local list = CreateFrame("Frame", nil, box, "BackdropTemplate")
    list:SetFrameStrata("DIALOG")
    list:SetClampedToScreen(true)
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -4, -2)
    list:SetWidth(360)
    Theme.Panel(list)
    list.rows = {}
    list.selected = 0
    list:Hide()

    local function Pick(c)
        list:Hide()
        box:SetText("")
        box:ClearFocus()
        onPick(c.full)
    end

    for i = 1, MAX_SHOWN do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * ROW_H)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        row.sel = row:CreateTexture(nil, "BACKGROUND")
        row.sel:SetAllPoints()
        row.sel:SetColorTexture(1, 1, 1, 0.12)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(14, 14)
        row.icon:SetPoint("LEFT", 4, 0)
        row.text = W.Text(row, 12)
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.text:SetPoint("RIGHT", -70, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row.tag = W.Text(row, 11, "GameFontDisableSmall")
        row.tag:SetPoint("RIGHT", -4, 0)
        row:SetScript("OnClick", function(self) if self.c then Pick(self.c) end end)
        list.rows[i] = row
    end
    list.hint = W.Text(list, 11, "GameFontDisableSmall")
    list.hint:SetPoint("BOTTOMLEFT", 8, 5)
    list.hint:SetPoint("BOTTOMRIGHT", -8, 5)
    list.hint:SetJustifyH("LEFT")
    list.hint:SetText(L("sug_hint"))

    local function Paint()
        for i, row in ipairs(list.rows) do row.sel:SetShown(i == list.selected) end
    end

    local function Update()
        local matches = Matches(box:GetText())
        local n = math.min(#matches, MAX_SHOWN)
        for i, row in ipairs(list.rows) do
            local c = matches[i]
            row.c = c
            if c then
                row.icon:SetTexture(SOURCE_ICON[c.source])
                local name = ns.ColorName(ns.DisplayName(c.full), c.class)
                if not c.online then name = "|cff8c8c8c" .. ns.DisplayName(c.full) .. "|r" end
                row.text:SetText(c.label and (c.label .. "  " .. name) or name)
                row.tag:SetText(c.online and L("sug_" .. c.source) or L("st_offline"))
                row:Show()
            else
                row:Hide()
            end
        end
        list.matches = matches
        list.selected = n > 0 and math.min(list.selected, n) or 0
        Paint()
        list:SetHeight(4 + n * ROW_H + 22)
        list:SetShown(n > 0 and box:HasFocus())
    end

    box:HookScript("OnTextChanged", function(_, userInput)
        if userInput then list.selected = 0 end -- nothing highlighted until the arrows move: Enter keeps the typed name
        ns.Guard("Suggestions", Update)
    end)
    box:HookScript("OnEditFocusGained", function()
        list.selected = 0
        ForgetCandidates() -- a fresh look at who is online when typing starts
        ns.Guard("Suggestions", Update)
    end)
    box:HookScript("OnEditFocusLost", function()
        ns.After(0.2, function() if not box:HasFocus() then list:Hide() end end) -- let a click on a row land first
    end)
    box:HookScript("OnHide", function() list:Hide() end)
    if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end
    box:SetScript("OnArrowPressed", function(_, key)
        local n = math.min(#(list.matches or {}), MAX_SHOWN)
        if n == 0 then return end
        if key == "DOWN" then list.selected = list.selected % n + 1
        elseif key == "UP" then list.selected = (math.max(list.selected, 1) - 2) % n + 1 end
        Paint()
    end)
    -- Tab: the highlighted suggestion, or the first one
    box:SetScript("OnTabPressed", function()
        local c = list:IsShown() and list.matches and list.matches[math.max(list.selected, 1)]
        if c then Pick(c) end
    end)
    -- Enter: a suggestion picked with the arrows, else the typed name (or a Battle.net name, see Resolve)
    box:SetScript("OnEnterPressed", function()
        local c = list:IsShown() and list.selected > 0 and list.matches and list.matches[list.selected]
        if c then
            Pick(c)
            return
        end
        local text = box:GetText()
        list:Hide()
        box:ClearFocus()
        if text:match("%S") then
            box:SetText("")
            onPick(text)
        end
    end)
    return list
end

ns.RememberWhisper = RememberWhisper
ns.SuggestCandidates = Candidates
ns.SuggestMatches = Matches
ns.ResolveName = Resolve
ns.AttachSuggestions = Attach
