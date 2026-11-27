-- Private Friends List: finding friends who have the addon, and invitations.
-- - The picker lists Blizzard friends who are in WoW right now (Battle.net + character friend list); the addon
--   quietly asks each of them "do you have the addon?" and ticks those who answer.
-- - Adding someone sends them an invitation; they get "X wants to be on your list - Add / Ignore". That is how a
--   friend who appears offline on Battle.net gets onto our list: they can see us, so they add us.
-- Privacy: we answer "do you have the addon?" only to our Blizzard friends or people on our list. Invitations may come
-- from anyone with the addon (a friend who appears offline is not in our Blizzard list), but nothing is shared until
-- the player clicks Add.
local _, ns = ...

local L, CharKey, FullName, Theme, W = ns.L, ns.CharKey, ns.FullName, ns.Theme, ns.W

local PICKER_ROWS = 14
local MAX_WAITING_INVITES = 5 -- more pending invitations than this are dropped (nobody can flood the screen)
local ROW_H = 22

local hasAddon = {} -- charKey -> true once that character answered "yes, I have it"
local ignored = {} -- charKey -> true: invitations from it are not shown again this session
local picker

-- Blizzard friends who are in WoW now: { full = "Name-Realm", label = "BattleTag name or character" }.
local function BlizzardFriends()
    local out, seen = {}, {}
    local function add(full, label)
        local ckey = CharKey(full)
        if ckey and not seen[ckey] and ckey ~= CharKey(ns.MyFullName()) then
            seen[ckey] = true
            out[#out + 1] = { full = FullName(full), key = ckey, label = label }
        end
    end
    local bn = C_BattleNet
    if bn and bn.GetFriendNumGameAccounts and bn.GetFriendGameAccountInfo and BNGetNumFriends then
        local num = BNGetNumFriends() or 0
        for i = 1, num do
            local account = bn.GetFriendAccountInfo and bn.GetFriendAccountInfo(i)
            local who = account and (account.accountName or (account.battleTag and account.battleTag:match("^[^#]+")))
            for j = 1, bn.GetFriendNumGameAccounts(i) or 0 do
                local g = bn.GetFriendGameAccountInfo(i, j)
                if g and g.isOnline and g.clientProgram == (BNET_CLIENT_WOW or "WoW") and type(g.characterName) == "string"
                    and g.characterName ~= "" then
                    local realm = type(g.realmName) == "string" and g.realmName:gsub("[%s]", "") or nil
                    add(realm and realm ~= "" and (g.characterName .. "-" .. realm) or g.characterName, who)
                end
            end
        end
    end
    local fl = C_FriendList
    if fl and fl.GetNumFriends and fl.GetFriendInfoByIndex then
        for i = 1, fl.GetNumFriends() or 0 do
            local info = fl.GetFriendInfoByIndex(i)
            if info and info.connected and type(info.name) == "string" then
                add(info.name, nil)
            end
        end
    end
    return out
end

local function IsBlizzardFriend(ckey)
    for _, f in ipairs(BlizzardFriends()) do
        if f.key == ckey then return true end
    end
    return false
end

-- May this character ask us things / invite us?
local function Trusted(ckey, id)
    return ns.IsListedChar(ckey) or ns.IsListedId(id) or IsBlizzardFriend(ckey)
end

local function UpdatePicker() end -- replaced once the picker exists

local function AddAndInvite(input)
    local pkey, err = ns.AddByName(input)
    if not pkey then
        ns.Print(err)
        return nil
    end
    local p = ns.db.people[pkey]
    ns.Print(L("added", ns.PersonName(p)))
    for _, info in pairs(p.chars) do
        ns.SendHeader(info.name, "I")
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

local function OnProbeReply(full)
    local ckey = CharKey(full)
    if ckey then
        hasAddon[ckey] = true
        UpdatePicker()
    end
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
    if not nextOne or not (StaticPopup_Show and StaticPopupDialogs) then return end
    if not StaticPopupDialogs.PRIVATEFRIENDSLIST_INVITE then
        StaticPopupDialogs.PRIVATEFRIENDSLIST_INVITE = {
            text = "%s",
            button1 = L("accept"),
            button2 = L("ignore"),
            OnAccept = function(_, data) AcceptInvite(data) end,
            OnCancel = function(_, data) ignored[CharKey(data)] = true end,
            OnHide = function()
                table.remove(popupQueue, 1)
                ns.After(0.5, ShowNextInvite)
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
    end
    local dialog = StaticPopup_Show("PRIVATEFRIENDSLIST_INVITE",
        L("invite_text", nextOne.nick, ns.DisplayName(nextOne.full)), nil, nextOne.full)
    if dialog then
        dialog.data = nextOne.full
    else
        table.remove(popupQueue, 1) -- the game refused the pop-up (e.g. too many open): try the next one later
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
    picker:SetSize(270, 60)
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
    picker.hint:SetPoint("TOPLEFT", 10, -28)
    picker.hint:SetPoint("RIGHT", -10, 0)
    picker.hint:SetJustifyH("LEFT")
    picker.hint:SetText(L("pick_hint"))
    picker.rows = {}
    for i = 1, PICKER_ROWS do
        local row = CreateFrame("Button", nil, picker)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 6, -48 - (i - 1) * ROW_H)
        row:SetPoint("RIGHT", -6, 0)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        row.text = W.Text(row, 12)
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetPoint("RIGHT", -60, 0)
        row.text:SetJustifyH("LEFT")
        row.tag = W.Text(row, 11, "GameFontNormalSmall")
        row.tag:SetPoint("RIGHT", -4, 0)
        row:SetScript("OnClick", function(self)
            if self.full then AddAndInvite(self.full) end
        end)
        row:Hide()
        picker.rows[i] = row
    end
    picker.empty = W.Text(picker, 12, "GameFontDisable")
    picker.empty:SetPoint("TOPLEFT", 10, -52)
    picker.empty:SetPoint("RIGHT", -10, 0)
    picker.empty:SetJustifyH("LEFT")
    picker.empty:SetText(L("pick_none"))
    picker:Hide() -- new frames start shown; the toggle below opens it
    picker:SetScript("OnShow", function()
        -- ask everyone shown whether they have the addon (answers tick the rows as they come in)
        for _, f in ipairs(BlizzardFriends()) do
            if not ns.IsListedChar(f.key) and not hasAddon[f.key] then
                ns.SendHeader(f.full, "Q")
            end
        end
        UpdatePicker()
    end)
end

UpdatePicker = function()
    if not (picker and picker:IsShown()) then return end
    local list = {}
    for _, f in ipairs(BlizzardFriends()) do
        if not ns.IsListedChar(f.key) then
            list[#list + 1] = f
        end
    end
    table.sort(list, function(a, b)
        local ha, hb = hasAddon[a.key] and 1 or 0, hasAddon[b.key] and 1 or 0
        if ha ~= hb then return ha > hb end
        return a.full < b.full
    end)
    local shownRows = math.min(#list, PICKER_ROWS)
    for i, row in ipairs(picker.rows) do
        local f = list[i]
        if f then
            row.full = f.full
            local char = ns.DisplayName(f.full)
            row.text:SetText(f.label and (f.label .. " |cffaaaaaa(" .. char .. ")|r") or char)
            row.tag:SetText(hasAddon[f.key] and ("|cff4fd16b" .. L("pick_has") .. "|r") or "")
            row:Show()
        else
            row.full = nil
            row:Hide()
        end
    end
    picker.empty:SetShown(#list == 0)
    picker:SetHeight(56 + math.max(shownRows, 1) * ROW_H)
end

local function TogglePicker(anchor)
    if not picker then CreatePicker(anchor) end
    if picker:IsShown() then picker:Hide() else picker:Show() end
end

ns.AddAndInvite = AddAndInvite
ns.OnProbe = OnProbe
ns.OnProbeReply = OnProbeReply
ns.OnInvite = OnInvite
ns.TogglePicker = TogglePicker
ns.BlizzardFriends = BlizzardFriends
ns.HasAddon = function(ckey) return hasAddon[ckey] == true end
