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
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    local n, total = ns.CountOnline()
    ns.Print(L("test_head"))
    ns.Print(L("test_version", ns.VERSION))
    ns.Print(L("test_comm", ns.commReady and L("works") or ("|cffff5555" .. L("broken") .. "|r")))
    ns.Print(L("test_lock", locked and L("yes") or L("no")))
    ns.Print(L("test_people", total, n))
    ns.Print(L("test_bnet", #ns.BlizzardFriends()))
    ns.Print(L("test_look", ns.Theme.Kind()))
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
-- Our details (class, guild, item level, professions): sent rarely, only when the result changes.
local DETAIL_EVENTS = { "PLAYER_GUILD_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "SKILL_LINES_CHANGED" }
local IS_DETAIL = {}
for _, ev in ipairs(DETAIL_EVENTS) do IS_DETAIL[ev] = true end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON then
            ns.InitDB()
            ns.RosterRebuild()
        elseif ns.db and ns.TryHookFriendsList() then
            self:UnregisterEvent("ADDON_LOADED") -- the Blizzard friend list (load-on-demand) is hooked: done
        end
    elseif event == "PLAYER_LOGIN" then
        ns.RegisterPanel()
        ns.SetupMinimap()
        ns.RegisterMovers() -- after every addon has loaded, so the UI suites' mover screens exist
        if ns.TryHookFriendsList() then self:UnregisterEvent("ADDON_LOADED") end
        if ns.StartComm() then
            for _, ev in ipairs(STATE_EVENTS) do pcall(self.RegisterEvent, self, ev) end
            for _, ev in ipairs(DETAIL_EVENTS) do pcall(self.RegisterEvent, self, ev) end
            self:RegisterEvent("CHAT_MSG_ADDON")
            self:RegisterEvent("CHAT_MSG_SYSTEM")
            self:RegisterEvent("PLAYER_LOGOUT")
            -- a moment after login: the zone is known and the chat throttle is not busy with the login burst
            ns.After(5, ns.CheckEveryone)
        end
        if not ns.db.hintSeen then
            ns.After(4, Welcome) -- after the login chat spam, so it is not buried
        end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        ns.OnAddonMessage(prefix, text, channel, sender)
    elseif event == "CHAT_MSG_SYSTEM" then
        ns.OnSystemMessage((...))
    elseif event == "PLAYER_FLAGS_CHANGED" then
        if ... == "player" then ns.BroadcastSoon() end
    elseif STATE_DELAY[event] then
        ns.BroadcastSoon(STATE_DELAY[event])
    elseif IS_DETAIL[event] then
        ns.BroadcastDetailsSoon()
    elseif event == "PLAYER_LOGOUT" then
        ns.SayBye()
    end
end)

-- Esc > Options > Keybindings > AddOns: a key of its own (Bindings.xml calls the slash command; no extra global)
BINDING_HEADER_PRIVATEFRIENDSLIST = "Private Friends List"
BINDING_NAME_PRIVATEFRIENDSLIST_TOGGLE = L("bind_toggle")

SLASH_PRIVATEFRIENDSLIST1 = "/pfl"
SLASH_PRIVATEFRIENDSLIST2 = "/privatefriends"
SlashCmdList.PRIVATEFRIENDSLIST = Slash

ns.SetMyNote = SetMyNote
ns.SetMyNick = SetMyNick
ns.Slash = Slash
