-- Private Friends List: events and slash commands. Loads last.
local ADDON, ns = ...

local L = ns.L

local function Clean(text, maxBytes)
    return ns.Truncate((tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[~|]", "")), maxBytes)
end

local function SetMyNote(text)
    text = Clean(text, 80)
    if text == ns.db.me.note then return end
    ns.db.me.note = text
    local win = _G.PrivateFriendsListFrame
    if win and win.noteBox and not win.noteBox:HasFocus() then win.noteBox:SetText(text) end
    ns.Print(text == "" and L("note_cleared") or L("note_set", text))
    ns.BroadcastDetailsSoon()
end

local function SetMyNick(text)
    text = Clean(text, 24)
    if text == "" or text == ns.db.me.nick then return end
    ns.db.me.nick = text
    ns.Print(L("nick_set", text))
    ns.BroadcastSoon()
end

-- /pfl test: what works and what does not, in plain words.
local function RunTest()
    local locked = false
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local ok, v = pcall(C_ChatInfo.InChatMessagingLockdown)
        locked = ok and not ns.IsSecret(v) and v
    end
    local n, total = ns.CountOnline()
    ns.Print(L("test_head"))
    ns.Print(L("test_version", ns.VERSION))
    ns.Print(L("test_comm", ns.commReady and L("works") or ("|cffff5555" .. L("broken") .. "|r")))
    ns.Print(L("test_lock", locked and L("yes") or L("no")))
    ns.Print(L("test_people", total, n))
    local found = #ns.BlizzardFriends()
    local scan = ns.LastFriendScan()
    ns.Print(L("test_bnet", found))
    ns.Print(L("test_bnet_scan", scan.total or 0, scan.online or 0, scan.wow or 0, scan.added or 0, scan.other or 0,
        scan.failed or 0))
    ns.Print(L("test_look", ns.Theme.Kind()))
    local lists = ns.WatchedFriendsLists()
    ns.Print(L("test_friendslist", lists ~= "" and lists or ("|cffff5555" .. L("test_none") .. "|r")))
    local errs = ns.db.errors
    if type(errs) == "table" and errs[1] then
        ns.Print("|cffff5555" .. errs[1]:match("^[^\n]*") .. "|r")
    end
    ns.TestToast()
end

local function Welcome()
    ns.db.hintSeen = true
    ns.Print(L("welcome"))
end

local function Slash(msg)
    msg = tostring(msg or "")
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" or cmd == "show" then
        ns.ToggleWindow()
    elseif cmd == "add" then
        ns.AddAndInvite(rest)
    elseif cmd == "del" or cmd == "remove" then
        local pkey = ns.FindPerson(rest)
        if not pkey then
            ns.Print(L("not_found", rest))
            return
        end
        ns.Print(L("removed", ns.PersonName(ns.db.people[pkey])))
        ns.RemovePerson(pkey)
    elseif cmd == "note" then
        SetMyNote(rest)
    elseif cmd == "nick" and rest ~= "" then
        SetMyNick(rest)
    elseif cmd == "check" or cmd == "ping" then
        ns.Print(L("checking"))
        ns.CheckEveryone()
    elseif cmd == "demo" then
        ns.ToggleDemo()
    elseif cmd == "test" then
        RunTest()
    elseif cmd == "minimap" then
        ns.ToggleMinimapButton()
    elseif cmd == "options" or cmd == "opcje" or cmd == "config" then
        ns.ShowWindow("settings")
    else
        ns.Print(L("help"))
    end
end

-- Our state (sent quickly) and its delay in seconds: subzones change often while running, so they wait longer.
local STATE_DELAY = {
    ZONE_CHANGED_NEW_AREA = 2, ZONE_CHANGED = 10, ZONE_CHANGED_INDOORS = 10, PLAYER_LEVEL_UP = 2,
    GROUP_ROSTER_UPDATE = 5, PLAYER_DEAD = 2, PLAYER_ALIVE = 2, PLAYER_UNGHOST = 2,
}
local STATE_EVENTS = { "PLAYER_FLAGS_CHANGED" }
for ev in pairs(STATE_DELAY) do STATE_EVENTS[#STATE_EVENTS + 1] = ev end
-- Our details (class, guild, item level, professions, raid attunements): sent rarely, only when the result changes.
local DETAIL_EVENTS = { "PLAYER_GUILD_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "SKILL_LINES_CHANGED", "QUEST_TURNED_IN" }
local QUEST_EVENTS = { "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }
local IS_QUEST = {}
for _, ev in ipairs(QUEST_EVENTS) do IS_QUEST[ev] = true end
local IS_DETAIL = {}
for _, ev in ipairs(DETAIL_EVENTS) do IS_DETAIL[ev] = true end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
local function OnEvent(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON then
            ns.InitDB()
            ns.RosterRebuild()
        elseif ns.db and ns.loggedIn then
            ns.WatchFriendsList() -- a Blizzard friend list may load on demand (Social UI / FriendsFrame)
        end
    elseif event == "PLAYER_LOGIN" then
        if ns.db.me.nick == "?" then
            local me = ns.MyFullName()
            if me then ns.db.me.nick = ns.DisplayName(me) end
        end
        ns.RegisterPanel()
        ns.SetupMinimap()
        ns.RegisterMovers() -- after every addon has loaded, so the UI suites' mover screens exist
        ns.loggedIn = true
        if ns.IsForever() then
            self:RegisterEvent("PLAYER_ENTERING_WORLD")
        end
        ns.WatchFriendsList()
        ns.StartWhispers()
        ns.Diagnose()
        if ns.StartComm() then
            for _, ev in ipairs(STATE_EVENTS) do pcall(self.RegisterEvent, self, ev) end
            for _, ev in ipairs(DETAIL_EVENTS) do pcall(self.RegisterEvent, self, ev) end
            for _, ev in ipairs(QUEST_EVENTS) do pcall(self.RegisterEvent, self, ev) end
            self:RegisterEvent("CHAT_MSG_ADDON")
            self:RegisterEvent("CHAT_MSG_SYSTEM")
            self:RegisterEvent("CHAT_MSG_WHISPER")
            self:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
            self:RegisterEvent("PLAYER_LOGOUT")
            -- a moment after login: the zone is known and the chat throttle is not busy with the login burst
            ns.After(5, ns.CheckEveryone)
        end
        ns.After(8, ns.RemindUpdate) -- after the login chat spam, like the welcome
        if not ns.db.hintSeen then
            ns.After(4, Welcome) -- after the login chat spam, so it is not buried
        end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        ns.OnAddonMessage(prefix, text, channel, sender)
    elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
        local _, who = ...
        ns.RememberWhisper(who)
        ns.NoteTell(who)
    elseif event == "CHAT_MSG_SYSTEM" then
        ns.OnSystemMessage((...))
    elseif event == "PLAYER_FLAGS_CHANGED" then
        local unit = ...
        if not ns.IsSecret(unit) and unit == "player" then ns.BroadcastSoon() end
    elseif STATE_DELAY[event] then
        ns.BroadcastSoon(STATE_DELAY[event])
    elseif IS_DETAIL[event] or IS_QUEST[event] then
        if IS_DETAIL[event] then ns.BroadcastDetailsSoon() end
        if IS_QUEST[event] then
            ns.QuestsChanged()
            ns.BroadcastQuestsSoon()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        ns.After(0, ns.WriteBindingLabels) -- a timer runs after every PLAYER_ENTERING_WORLD handler
    elseif event == "PLAYER_LOGOUT" then
        ns.SayBye()
    end
end
f:SetScript("OnEvent", function(self, event, ...) ns.Guard(event, OnEvent, self, event, ...) end)

-- Esc > Options > Keybindings > AddOns: a key of its own (Bindings.xml calls the slash command). On WoW Forever the
-- labels are written only after PLAYER_ENTERING_WORLD has finished: the protected Group Finder starts there and reads
-- the binding labels, and an addon-written one would taint it (learned from Better Friend List).
local function WriteBindingLabels()
    BINDING_HEADER_PRIVATEFRIENDSLIST = "Private Friends List"
    BINDING_NAME_PRIVATEFRIENDSLIST_TOGGLE = L("bind_toggle")
end
if not ns.IsForever() then WriteBindingLabels() end
ns.WriteBindingLabels = WriteBindingLabels

SLASH_PRIVATEFRIENDSLIST1 = "/pfl"
SLASH_PRIVATEFRIENDSLIST2 = "/privatefriends"
SlashCmdList.PRIVATEFRIENDSLIST = function(msg) ns.Guard("/pfl", Slash, msg) end

ns.SetMyNote = SetMyNote
ns.SetMyNick = SetMyNick
ns.Slash = Slash
