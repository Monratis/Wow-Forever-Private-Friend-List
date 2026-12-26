-- Private Friends List: finding friends who have the addon, and invitations.
-- - The picker lists Blizzard friends who are in WoW right now (Battle.net + character friend list); the addon
--   quietly asks each of them "do you have the addon?" and ticks those who answer.
-- - Adding someone sends them an invitation; they get "X wants to be on your list - Add / Ignore". That is how a
--   friend who appears offline on Battle.net gets onto our list: they can see us, so they add us.
-- Privacy: we answer "do you have the addon?" only to our Blizzard friends or people on our list. Invitations may come
-- from anyone with the addon (a friend who appears offline is not in our Blizzard list), but nothing is shared until
-- the player clicks Add.
local _, ns = ...
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }

local L, CharKey, FullName, Theme, W = ns.L, ns.CharKey, ns.FullName, ns.Theme, ns.W

local PICKER_ROWS = 12
local MAX_WAITING_INVITES = 5 -- more pending invitations than this are dropped (nobody can flood the screen)
local ROW_H = 36
local PICKER_W = 330

local hasAddon = {} -- charKey -> true once that character answered "yes, I have it"
local probed = {} -- charKey -> true once we sent a Q probe
local ignored = {} -- charKey -> true: invitations from it are not shown again this session
local picker

local INVITE_RETRY = 1800 -- seconds between invitations to someone who has not answered yet
-- Battle.net reports WoW Forever players with project id 18, while the client's own WOW_PROJECT_ID is the engine's
-- (it runs on the retail engine). The addon is made for WoW Forever, so 18 always counts as "this game".
local FOREVER_PROJECT_ID = WOW_PROJECT_CAMELOT or 18

-- "Krieger" / "Warrior" -> "WARRIOR": the friend APIs give the class in the game's language, colors need the token.
-- The reverse table is built once (the class names never change during a session).
local classTokens
local function ClassToken(localized)
    if type(localized) ~= "string" then return nil end
    if not classTokens then
        classTokens = {}
        for _, names in ipairs({ LOCALIZED_CLASS_NAMES_FEMALE, LOCALIZED_CLASS_NAMES_MALE }) do -- male wins
            if type(names) == "table" then
                for token, name in pairs(names) do
                    if type(name) == "string" then classTokens[name] = token end
                end
            end
        end
    end
    return classTokens[localized]
end

-- The Blizzard friend list as characters: Battle.net friends playing this game right now, and the character friend
-- list (offline ones too). { full, key, label = Battle.net name, bnet, online, class }.
-- A table we may read: not secret, not a secret table.
local function Readable(t)
    if ns.IsSecret(t) or type(t) ~= "table" then return false end
    if type(issecrettable) == "function" then
        local ok, secret = pcall(issecrettable, t)
        if not ok or ns.IsSecret(secret) or secret then return false end
    end
    return true
end

-- A plain, readable string (not a Midnight "secret" value, not empty); nil otherwise.
local function Plain(v)
    if type(v) ~= "string" or ns.IsSecret(v) or v == "" then return nil end
    return v
end

local lastScan = {} -- numbers from the last Battle.net scan, for /pfl test

-- The character of a Battle.net game account, spelled the way whispers need it. WoW Forever: "First Surname" ->
-- the game's full name, no realm (its realm names, like "CAMWOWUS2Realm10RPPvP", are internal). Elsewhere: the name
-- on our own realm (recognised by realm id), "Name-Realm" for another one.
local function CharacterOf(g)
    local name = Plain(g.characterName)
    if not name then return nil end
    if ns.Regional() then return FullName(name) end
    local myRealmID = GetRealmID and GetRealmID()
    if not ns.IsSecret(g.realmID) and g.realmID and myRealmID and g.realmID == myRealmID then return name end
    local realm = Plain(g.realmDisplayName) or Plain(g.realmName)
    if not realm or realm:find("^CAMWOW") or (GetRealmName and realm == GetRealmName()) then return name end
    return name .. "-" .. realm:gsub("[%s]", "")
end

-- The Blizzard friend list as characters: Battle.net friends playing this game right now, and the character friend
-- list (offline ones too). { full, key, label = Battle.net name, bnet, online, class }. Every friend is read on its
-- own (pcall): one odd entry cannot empty the whole list.
local function BlizzardFriends()
    local out, seen = {}, {}
    local me = CharKey(ns.MyFullName())
    local function add(name, label, bnet, online, class, extra)
        local ckey = CharKey(name)
        if ckey and not seen[ckey] and ckey ~= me then
            seen[ckey] = true
            local f = { full = FullName(name), key = ckey, label = label, bnet = bnet, online = online, class = class }
            for k, v in pairs(extra or {}) do f[k] = v end
            out[#out + 1] = f
        end
    end
    local function num(v) return (not ns.IsSecret(v) and tonumber(v)) or nil end
    local function status(online, afk, dnd)
        if not online then return "offline" end
        if not ns.IsSecret(dnd) and dnd then return "dnd" end
        if not ns.IsSecret(afk) and afk then return "afk" end
        return "online"
    end
    local scan = { total = 0, online = 0, wow = 0, other = 0, added = 0, failed = 0, at = time(), raw = {} }
    -- what the client really returned for the first friends: written to the saved variables so a problem on a
    -- client we cannot test (WoW Forever) can be read back after a /reload
    local function note(i, info)
        if #scan.raw < 25 then scan.raw[#scan.raw + 1] = info end
    end
    local function describe(g)
        if type(g) ~= "table" then return tostring(g) end
        local function v(x) return ns.IsSecret(x) and "<secret>" or tostring(x) end
        return string.format("online=%s program=%s project=%s char=%s realm=%s realmID=%s region=%s",
            v(g.isOnline), v(g.clientProgram), v(g.wowProjectID), v(g.characterName), v(g.realmName), v(g.realmID),
            v(g.isInCurrentRegion))
    end
    local bn = C_BattleNet
    if bn and bn.GetFriendAccountInfo and BNGetNumFriends then
        scan.total = tonumber((BNGetNumFriends())) or 0
        for i = 1, scan.total do
            local ok = pcall(function()
                local account = bn.GetFriendAccountInfo(i)
                if not Readable(account) then return end
                local who = Plain(account.accountName) or (Plain(account.battleTag) and account.battleTag:match("^[^#]+"))
                -- every game account of the friend; the API may also only fill account.gameAccountInfo
                local games = {}
                -- WoW Forever may hand out the number of game accounts as a secret: then only gameAccountInfo
                local n = bn.GetFriendNumGameAccounts and bn.GetFriendNumGameAccounts(i) or 0
                if ns.IsSecret(n) or type(n) ~= "number" or n < 0 or n > 20 or n % 1 ~= 0 then n = 0 end
                for j = 1, n do
                    local g = bn.GetFriendGameAccountInfo(i, j)
                    if Readable(g) then games[#games + 1] = g end
                end
                if #games == 0 and Readable(account.gameAccountInfo) then games[1] = account.gameAccountInfo end
                local desc = {}
                for _, g in ipairs(games) do desc[#desc + 1] = describe(g) end
                note(i, string.format("#%d games=%d info=%s | %s", i, n, account.gameAccountInfo and "yes" or "no",
                    table.concat(desc, " || ")))
                local counted = false
                for _, g in ipairs(games) do
                    local online = g and not ns.IsSecret(g.isOnline) and g.isOnline == true
                    if online then
                        if not counted then scan.online, counted = scan.online + 1, true end
                        local prog = Plain(g.clientProgram)
                        if prog == (BNET_CLIENT_WOW or "WoW") then
                            scan.wow = scan.wow + 1
                            -- only this game: retail or another Classic is "in WoW" too, but out of whisper reach
                            -- WOW_PROJECT_ID may be the engine's (1 = retail): retail players must not count
                            local proj = not ns.IsSecret(g.wowProjectID) and g.wowProjectID or nil
                            local sameGame = proj == nil or proj == FOREVER_PROJECT_ID
                                or (WOW_PROJECT_ID ~= nil and WOW_PROJECT_ID ~= 1 and proj == WOW_PROJECT_ID)
                            local inRegion = ns.IsSecret(g.isInCurrentRegion) or g.isInCurrentRegion ~= false
                            local char = sameGame and inRegion and CharacterOf(g)
                            if char then
                                add(char, who, true, true, ClassToken(Plain(g.className)), {
                                    level = num(g.characterLevel), zone = Plain(g.areaName),
                                    status = status(true, g.isGameAFK, g.isGameBusy) })
                                scan.added = scan.added + 1
                            else
                                scan.other = scan.other + 1
                            end
                        end
                    end
                end
            end)
            if not ok then
                scan.failed = scan.failed + 1
                note(i, "#" .. i .. " error")
            end
        end
    end
    local fl = C_FriendList
    if fl and fl.GetNumFriends and fl.GetFriendInfoByIndex then
        for i = 1, fl.GetNumFriends() or 0 do
            pcall(function()
                local info = fl.GetFriendInfoByIndex(i)
                local name = info and Plain(info.name)
                if name then
                    local online = info.connected and true or false
                    add(name, nil, false, online, ClassToken(Plain(info.className)), {
                        level = num(info.level), zone = online and Plain(info.area) or nil,
                        status = status(online, info.afk, info.dnd) })
                end
            end)
        end
    end
    lastScan = scan
    if ns.db then ns.db.lastFriendScan = scan end
    return out
end

-- The same list, reused for a moment: answers to the picker's "has addon?" and messages from strangers come in
-- bursts, and every full scan reads the whole Battle.net list. { list, byKey }.
local FRIENDS_TTL = 2
local friendsCache, friendsByKey, friendsAt
local function CachedFriends()
    local now = GetTime()
    if not friendsCache or now - friendsAt >= FRIENDS_TTL then
        friendsCache, friendsByKey, friendsAt = BlizzardFriends(), {}, now
        for _, f in ipairs(friendsCache) do friendsByKey[f.key] = true end
    end
    return friendsCache, friendsByKey
end

local function IsBlizzardFriend(ckey)
    local _, byKey = CachedFriends()
    return ckey ~= nil and byKey[ckey] == true
end

-- May this character ask us things / invite us?
local function Trusted(ckey, id)
    return ns.IsListedChar(ckey) or ns.IsListedId(id) or IsBlizzardFriend(ckey)
end

local function UpdatePickerNow() end -- replaced once the picker exists
-- Answers arrive one by one: a burst of them redraws the picker once, on the next frame.
local pickerQueued = false
local function UpdatePicker()
    if pickerQueued then return end
    pickerQueued = true
    ns.After(0, function()
        pickerQueued = false
        UpdatePickerNow()
    end)
end

local function SendInvites(p)
    p.invitePending, p.inviteSentAt = true, time()
    for _, info in pairs(p.chars) do
        ns.SendHeader(info.name, "I")
    end
end

local function AddAndInvite(input)
    local resolved = ns.ResolveName(input)
    local pkey, err = ns.AddByName(resolved)
    if not pkey then
        ns.Print(err)
        return nil
    end
    local p = ns.db.people[pkey]
    ns.Print(L("added", ns.PersonName(p)))
    SendInvites(p)
    for _, info in pairs(p.chars) do
        ns.PingChar(info.name)
    end
    ns.UpdateUI()
    UpdatePicker()
    return pkey
end

-- ----- messages -----
local function OnProbe(full, id)
    if Trusted(CharKey(full), id) then
        ns.SendHeader(full, "Y")
    end
end

local function OnProbeReply(full, id)
    local ckey = CharKey(full)
    if not ckey then return false end
    if not probed[ckey] and not Trusted(ckey, id) then return false end
    probed[ckey] = nil
    hasAddon[ckey] = true
    UpdatePicker()
    return true
end

local popupQueue = {}
local ShowNextInvite

local function AcceptInvite(full)
    if not ns.IsListedChar(CharKey(full)) then
        AddAndInvite(full)
    end
end

ShowNextInvite = function()
    local nextOne = popupQueue[1]
    if not nextOne then return end
    if not Popup.Dialogs.PRIVATEFRIENDSLIST_INVITE then
        Popup.Dialogs.PRIVATEFRIENDSLIST_INVITE = {
            text = "%s",
            unprompted = true, -- an invite arrives by itself: it takes neither keyboard nor controller
            button1 = L("accept"),
            button2 = L("ignore"),
            OnAccept = function(_, data) AcceptInvite(data) end,
            OnCancel = function(_, data)
                local ckey = CharKey(data)
                if ckey then ignored[ckey] = true end
            end,
            OnHide = function()
                table.remove(popupQueue, 1)
                ns.After(0.5, ShowNextInvite)
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
    end
    local dialog = Popup.Show("PRIVATEFRIENDSLIST_INVITE",
        L("invite_text", nextOne.nick, ns.DisplayName(nextOne.full)), nil, nextOne.full)
    if dialog then
        dialog.data = nextOne.full
    else
        nextOne.tries = (nextOne.tries or 0) + 1
        if nextOne.tries >= 5 then table.remove(popupQueue, 1) end -- another pop-up is blocking: retry a few times first
        ns.After(5, ShowNextInvite)
    end
end

local function OnInvite(full, id, nick)
    local ckey = CharKey(full)
    if not ckey or ignored[ckey] then return end
    if ns.IsListedChar(ckey) or ns.IsListedId(id) then
        ns.PingChar(full) -- already ours (we added each other at the same time): just say hello
        return
    end
    if #popupQueue >= MAX_WAITING_INVITES then return end
    for _, item in ipairs(popupQueue) do
        if CharKey(item.full) == ckey then return end
    end
    popupQueue[#popupQueue + 1] = { full = full, nick = nick ~= "" and nick or ns.ShortName(full) }
    if #popupQueue == 1 then
        ShowNextInvite()
    end
end

-- ----- the picker: Blizzard friends in WoW, with a tick for those who have the addon -----
local function CreatePicker(anchor)
    picker = CreateFrame("Frame", "PrivateFriendsListPicker", anchor, "BackdropTemplate")
    picker:SetSize(PICKER_W, 60)
    picker:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
    picker:EnableMouse(true)
    Theme.Panel(picker)
    local close = Theme.CloseButton(picker)
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() picker:Hide() end)
    picker.title = W.Header(picker, "")
    picker.title:SetPoint("TOPLEFT", 10, -10)
    picker.title:SetText(L("pick_title"))
    picker.hint = W.Text(picker, 11, "GameFontDisableSmall")
    picker.hint:SetPoint("TOPLEFT", 10, -30)
    picker.hint:SetPoint("TOPRIGHT", -10, -30)
    picker.hint:SetJustifyH("LEFT")
    picker.hint:SetText(L("pick_hint"))
    picker.rows = {}
    for i = 1, PICKER_ROWS do
        local row = CreateFrame("Button", nil, picker)
        row:SetHeight(ROW_H)
        local above = picker.rows[i - 1]
        if above then
            row:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, 0)
            row:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, 0)
        else
            row:SetPoint("TOPLEFT", picker.hint, "BOTTOMLEFT", -4, -6)
            row:SetPoint("TOPRIGHT", picker.hint, "BOTTOMRIGHT", 4, -6)
        end
        W.Bar(row)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        -- line 1: status, class icon, name in class color, level; the addon tick on the right
        local line1 = CreateFrame("Frame", nil, row)
        line1:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        line1:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
        line1:SetHeight(20)
        row.dot = row:CreateTexture(nil, "ARTWORK")
        row.dot:SetSize(10, 10)
        row.dot:SetPoint("LEFT", line1, "LEFT", 8, 0)
        row.class = row:CreateTexture(nil, "ARTWORK")
        row.class:SetSize(16, 16)
        row.class:SetPoint("LEFT", row.dot, "RIGHT", 4, 0)
        row.tag = W.Text(row, 11, "GameFontNormalSmall")
        row.tag:SetPoint("RIGHT", line1, "RIGHT", -6, 0)
        row.text = W.Text(row, 12)
        row.text:SetPoint("LEFT", row.class, "RIGHT", 6, 0)
        row.text:SetPoint("RIGHT", row.tag, "LEFT", -6, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        -- line 2: Battle.net name and zone
        row.sub = W.Text(row, 11, "GameFontDisableSmall")
        row.sub:SetPoint("TOPLEFT", row, "TOPLEFT", 38, -20)
        row.sub:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -20)
        row.sub:SetJustifyH("LEFT")
        row.sub:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            if self.full then ns.Guard("Friends pick", AddAndInvite, self.full) end
        end)
        row:Hide()
        picker.rows[i] = row
    end
    picker.empty = W.Text(picker, 12, "GameFontDisable")
    picker.empty:SetPoint("TOPLEFT", picker.hint, "BOTTOMLEFT", 0, -8)
    picker.empty:SetPoint("TOPRIGHT", picker.hint, "BOTTOMRIGHT", 0, -8)
    picker.empty:SetJustifyH("LEFT")
    picker.empty:SetText(L("pick_none"))
    picker:Hide() -- new frames start shown; the toggle below opens it
    anchor:HookScript("OnHide", function() if picker then picker:Hide() end end)
    picker:SetScript("OnShow", function() ns.Guard("Friends list", function()
        -- ask everyone shown whether they have the addon (answers tick the rows as they come in)
        friendsCache = nil -- opening the picker always reads the list fresh
        for _, f in ipairs(CachedFriends()) do
            if f.online and not ns.IsListedChar(f.key) and not hasAddon[f.key] then
                probed[f.key] = true
                ns.SendHeader(f.full, "Q")
            end
        end
        UpdatePickerNow()
    end) end)
end

UpdatePickerNow = function()
    if not (picker and picker:IsShown()) then return end
    local list = {}
    for _, f in ipairs(CachedFriends()) do
        if not ns.IsListedChar(f.key) then
            list[#list + 1] = f
        end
    end
    table.sort(list, function(a, b)
        local ha, hb = hasAddon[a.key] and 1 or 0, hasAddon[b.key] and 1 or 0
        if ha ~= hb then return ha > hb end
        if a.online ~= b.online then return a.online end
        return a.full < b.full
    end)
    local shownRows = math.min(#list, PICKER_ROWS)
    for i, row in ipairs(picker.rows) do
        local f = list[i]
        if f then
            row.full = f.full
            local char = ns.DisplayName(f.full)
            local name = f.online and ns.ColorName(char, f.class) or ("|cff8c8c8c" .. char .. "|r")
            if f.level and f.level > 0 then name = name .. "  |cffaaaaaa" .. L("lv", f.level) .. "|r" end
            row.text:SetText(name)
            local sub = {}
            if f.label then sub[#sub + 1] = f.label end
            if f.zone then sub[#sub + 1] = f.zone end
            if not f.online then sub[#sub + 1] = L("st_offline") end
            row.sub:SetText(table.concat(sub, "  ·  "))
            row.tag:SetText(hasAddon[f.key] and ("|cff4fd16b" .. L("pick_has") .. "|r") or "")
            ns.SetStatusIcon(row.dot, f.status or (f.online and "online" or "offline"))
            ns.SetClassIcon(row.class, f.class)
            row.class:SetDesaturated(not f.online)
            W.PaintBar(row, f.class, f.online)
            row:Show()
        else
            row.full = nil
            row:Hide()
        end
    end
    picker.empty:SetShown(#list == 0)
    local hintH = picker.hint:GetStringHeight() or 24
    picker:SetHeight(30 + hintH + 6 + math.max(shownRows, 1) * ROW_H + 10)
end

local function PlacePicker(anchor)
    if not (picker and anchor) then return end
    picker:ClearAllPoints()
    local right, screen = anchor:GetRight(), UIParent and UIParent:GetRight()
    local aScale = anchor.GetEffectiveScale and anchor:GetEffectiveScale() or 1
    local uScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local roomRight = anchor == UIParent or not (right and screen)
        or (right * aScale + (PICKER_W + 4) * aScale <= screen * uScale)
    if roomRight then
        picker:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
    else
        picker:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -4, 0)
    end
end

local function TogglePicker(anchor)
    ns.Guard("Friends button", function()
        if not picker then CreatePicker(anchor) end
        if picker:IsShown() then
            picker:Hide()
        else
            PlacePicker(anchor)
            picker:Show()
        end
    end)
end

-- An invitation to someone offline is lost, so it goes out again (at most every 30 minutes) until they answer.
local function ResendInvites()
    local now = time()
    for pkey, p in pairs(ns.db.people) do
        if p.invitePending and now - (p.inviteSentAt or 0) >= INVITE_RETRY and not ns.IsPresent(ns.PersonState(pkey)) then
            SendInvites(p)
        end
    end
end

ns.AddAndInvite = AddAndInvite
ns.ResendInvites = ResendInvites
ns.OnProbe = OnProbe
ns.OnProbeReply = OnProbeReply
ns.OnInvite = OnInvite
ns.TogglePicker = TogglePicker
ns.BlizzardFriends = BlizzardFriends
ns.LastFriendScan = function() return lastScan end
ns.HasAddon = function(ckey) return hasAddon[ckey] == true end
