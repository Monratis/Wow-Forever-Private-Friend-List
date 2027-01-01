-- Private Friends List: hidden addon whispers between friends' characters. They never show in chat and do not touch
-- the Battle.net status, so a friend who appears offline there is still visible to the people on their list.
--
-- Messages (fields separated by "~", every one starts with kind~protocol~accountId):
--   S~1~id~nick~class~level~xp~flags~zone~subzone~instance~group~want~version
--        what changes often. flags: A = AFK, D = DND, X = dead. want = "1": please answer with your own S
--   D~1~id~class~raceID~guild~ilvl~professions~note~attunes
--        what changes rarely (sent on request and when it changes). attunes: one letter per raid (see Attune.lua)
--   R~1~id            please send me your D (id is empty; only a listed character is answered)
--   B~1~id            I am logging out (or reloading)
--   Q~1~~nick~version / Y~1~~nick~version   "do you have the addon?" / "yes"
--   I~1~~nick~version   "please add me to your list" (invitation)
-- Q, Y and I can reach players outside the list, so their id field is always empty: the account id stays private.
-- New fields are only ever added at the end, so older versions keep reading what they know.
-- Offline is noticed three ways: the send result TargetOffline (Midnight engine), the server's "No player named ..."
-- system line (hidden from chat), or no answer at all.
local _, ns = ...

local CharKey, After, Truncate = ns.CharKey, ns.After, ns.Truncate

-- The game lets one prefix send a burst of 10 messages, then one a second. We keep our own count a little below
-- that (and leave room for the goodbyes at logout), so a message is never refused and retried.
local BURST, RATE = 7, 0.9 -- messages, messages per second
local SEND_SPACING = 0.25 -- seconds between two messages even when the budget allows more
local ANSWER_WAIT = 15 -- seconds to wait for an answer before deciding "in game but silent"
local HEARTBEAT = 60 -- about this often, ask everyone we see online whether they are still there...
local HEARD_RECENTLY = 50 -- ...unless they spoke to us this recently (their own check or news): no need to ask
local SLOW_CHECK = 300 -- ask everyone we do not see (finds a hello we missed, e.g. during a boss lockdown)
local HIDE_WINDOW = 10 -- "No player named X" is hidden only if we whispered X this many seconds ago
local DETAILS_RETRY = 60 -- do not ask the same character for its details more often than this

local queue = {}
local pumping = false
local lastSent = {} -- charKey -> GetTime() of our last message to it
local askedDetails = {} -- charKey -> GetTime() of our last R to it
local notFoundPattern
local lockedAt -- GetTime() when we last saw our own chat lockdown (answers sent to us then are lost)
local budget, budgetAt = BURST, 0 -- messages we may still send right now, and when that was worked out

local function Budget()
    local now = GetTime()
    budget = math.min(BURST, budget + (now - budgetAt) * RATE)
    budgetAt = now
    return budget
end
local lastStateCore, lastDetails, lastQuests

local function Locked()
    if not (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown) then return false end
    local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
    if not ok or ns.IsSecret(locked) then return false end
    if locked then lockedAt = GetTime() end
    return locked and true or false
end

local function Field(v, maxBytes)
    local s = tostring(v or ""):gsub("~", "-"):gsub("|", "/")
    return maxBytes and Truncate(s, maxBytes) or s
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g end
    return nil
end

-- True only for a readable `true`; a secret boolean (tainted/restricted API result) counts as false.
local function SafeBool(v)
    if ns.IsSecret(v) then return false end
    return v == true
end

local function SafeNum(v)
    if ns.IsSecret(v) then return nil end
    return tonumber(v)
end

local function SafeString(v)
    if type(v) ~= "string" or ns.IsSecret(v) then return "" end
    return v
end

-- ----- our own character -----
local function GroupText()
    if IsInRaid and SafeBool(SafeCall(IsInRaid)) then
        return "R" .. (SafeNum(SafeCall(GetNumGroupMembers)) or 0)
    elseif IsInGroup and SafeBool(SafeCall(IsInGroup)) then
        return "P" .. (SafeNum(SafeCall(GetNumGroupMembers)) or 0)
    end
    return ""
end

local INSTANCE_CODE = { party = "p", raid = "r", pvp = "b", arena = "a", scenario = "s" }
local function InstanceCode()
    local inside, kind = SafeCall(IsInInstance)
    if not SafeBool(inside) or type(kind) ~= "string" or ns.IsSecret(kind) then return "" end
    return INSTANCE_CODE[kind] or ""
end

local function StateCore()
    local db = ns.db
    local _, class = SafeCall(UnitClass, "player")
    if ns.IsSecret(class) then class = nil end
    local level = SafeNum(SafeCall(UnitLevel, "player")) or 0
    local xp, xpMax = SafeNum(SafeCall(UnitXP, "player")), SafeNum(SafeCall(UnitXPMax, "player"))
    local xpPct = (xp and xpMax and xpMax > 0) and math.floor(xp * 100 / xpMax) or ""
    local flags = ""
    if SafeBool(SafeCall(UnitIsAFK, "player")) then flags = flags .. "A" end
    if SafeBool(SafeCall(UnitIsDND, "player")) then flags = flags .. "D" end
    if SafeBool(SafeCall(UnitIsDeadOrGhost, "player")) then flags = flags .. "X" end
    local zone, subzone, inst = "", "", ""
    if db.shareZone then
        zone = SafeString(SafeCall(GetRealZoneText))
        subzone = SafeString(SafeCall(GetSubZoneText))
        if subzone == zone then subzone = "" end
        inst = InstanceCode()
    end
    return table.concat({ "S", ns.PROTOCOL, Field(db.me.id), Field(db.me.nick, 24), Field(class), level, xpPct,
        flags, Field(zone, 40), Field(subzone, 40), inst, db.shareGroup and GroupText() or "" }, "~")
end

local function MyState(want)
    return StateCore() .. "~" .. (want and "1" or "0") .. "~" .. Field(ns.VERSION, 16)
end

local newerNoticed = false
local UPDATE_COLOR = "|cffff9933"
-- Someone runs a newer version than ours: say so once per session, and remember the version so the next logins
-- remind us too (until we update), even when nobody with it is online.
local function CheckVersion(full, version)
    if type(version) ~= "string" or version == "" then return end
    version = Field(version, 16)
    if version == "" then return end
    local ckey = CharKey(full)
    if ckey and ns.IsListedChar(ckey) then ns.LiveOf(ckey).version = version end
    if ns.CompareVersions(version, ns.VERSION) <= 0 then return end
    local db = ns.db
    if db and (not db.newestVersion or ns.CompareVersions(version, db.newestVersion) > 0) then
        db.newestVersion = version
    end
    if not newerNoticed then
        newerNoticed = true
        ns.Print(UPDATE_COLOR .. ns.L("newer_version", ns.DisplayName(full), version, ns.VERSION) .. "|r")
    end
end

-- At login: a newer version seen earlier and still not installed gets a reminder; once updated it is forgotten.
local function RemindUpdate()
    local db = ns.db
    local newest = db and db.newestVersion
    if type(newest) ~= "string" then return end
    if ns.CompareVersions(newest, ns.VERSION) <= 0 then
        db.newestVersion = nil
    elseif not newerNoticed then
        newerNoticed = true
        ns.Print(UPDATE_COLOR .. ns.L("update_reminder", newest, ns.VERSION) .. "|r")
    end
end

-- Professions with their skill: the modern API first, then the classic skill list.
local function Professions()
    local out = {}
    local list = { SafeCall(GetProfessions) }
    for i = 1, 5 do
        local idx = list[i]
        if idx then
            local name, _, rank = SafeCall(GetProfessionInfo, idx)
            if type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
                out[#out + 1] = name .. " " .. (SafeNum(rank) or "")
            end
        end
    end
    if #out == 0 and GetNumSkillLines and GetSkillLineInfo then
        local wanted = { [TRADE_SKILLS or "Professions"] = true, [SECONDARY_SKILLS or "Secondary Skills"] = true }
        local inside = false
        for i = 1, SafeNum(SafeCall(GetNumSkillLines)) or 0 do
            local name, isHeader, _, rank = SafeCall(GetSkillLineInfo, i)
            if type(name) == "string" and not ns.IsSecret(name) then -- an unreadable line is skipped
                if SafeBool(isHeader) then
                    inside = wanted[name] == true
                elseif inside then
                    out[#out + 1] = name .. " " .. (SafeNum(rank) or "")
                end
            end
        end
    end
    return table.concat(out, ", ")
end

local function MyDetails()
    local db = ns.db
    local _, class = SafeCall(UnitClass, "player")
    if type(class) ~= "string" or ns.IsSecret(class) then class = nil end
    local _, _, raceID = SafeCall(UnitRace, "player")
    raceID = SafeNum(raceID)
    local guild = db.shareGuild and SafeString(SafeCall(GetGuildInfo, "player")) or ""
    local ilvl, profs, attunes = "", "", ""
    if db.shareGear then
        local _, equipped = SafeCall(GetAverageItemLevel)
        if type(equipped) == "number" and not ns.IsSecret(equipped) and equipped > 0 then ilvl = math.floor(equipped + 0.5) end
        profs = Professions()
        attunes = ns.MyAttunes()
    end
    return table.concat({ "D", ns.PROTOCOL, Field(db.me.id), Field(class), raceID or "", Field(guild, 32),
        ilvl, Field(profs, 70), Field(db.me.note, 80), Field(attunes, 8) }, "~")
end

-- Our quests as one message. Not shared: an empty list, so friends also forget what they were sent before.
local function MyQuests()
    local ids = ns.db.shareQuests and table.concat(ns.MyQuestIDs(), ",") or ""
    local msg = table.concat({ "W", ns.PROTOCOL, Field(ns.db.me.id), ids }, "~")
    while #msg > 255 and msg:find(",", 1, true) do msg = msg:match("^(.*),") end -- long ids: the last ones stay out
    return msg
end

-- ----- sending -----
local function IsOfflineResult(result)
    local enum = Enum and Enum.SendAddonMessageResult
    return type(result) == "number" and enum ~= nil and enum.TargetOffline ~= nil and result == enum.TargetOffline
end

local function IsThrottleResult(result)
    local enum = Enum and Enum.SendAddonMessageResult
    return type(result) == "number" and enum ~= nil and result == enum.AddonMessageThrottle
end

local function IsLockdownResult(result)
    local enum = Enum and Enum.SendAddonMessageResult
    return type(result) == "number" and enum ~= nil
        and ((enum.AddOnMessageLockdown ~= nil and result == enum.AddOnMessageLockdown)
            or (enum.AddonMessageLockdown ~= nil and result == enum.AddonMessageLockdown))
end

local function WaitForAnswer(ckey)
    local c = ns.LiveOf(ckey)
    if c.pendingSince then return end
    local mark = GetTime()
    c.pendingSince = mark
    After(ANSWER_WAIT, function()
        if c.pendingSince == mark then
            c.pendingSince = nil
            -- a lockdown on our side during the wait may have eaten the answer: that says nothing about them
            if not Locked() and not (lockedAt and lockedAt >= mark) then
                ns.OnNoAnswer(ckey)
            end
        end
    end)
end

local Pump
Pump = function()
    if Locked() then
        After(5, Pump) -- a boss fight blocks addon messages; try again afterwards
        return
    end
    if not queue[1] then
        pumping = false
        return
    end
    if Budget() < 1 then
        After((1 - budget) / RATE + 0.05, Pump) -- wait until the game takes the next one
        return
    end
    local item = table.remove(queue, 1)
    local ckey = item.ckey
    lastSent[ckey] = GetTime()
    local text = type(item.text) == "function" and item.text() or item.text -- built at send time: always fresh
    if not text then
        After(0, Pump)
        return
    end
    budget = budget - 1
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, ns.PREFIX, text, "WHISPER", ns.WhisperTarget(item.target))
    if ok and IsThrottleResult(result) then -- another sender used our prefix's budget: start counting again
        budget = 0
        table.insert(queue, 1, item)
        After(2, Pump)
        return
    end
    if ok and IsLockdownResult(result) then
        table.insert(queue, 1, item)
        After(5, Pump)
        return
    end
    if ok and IsOfflineResult(result) then
        ns.MarkOffline(ckey)
    elseif ok and item.want then
        WaitForAnswer(ckey)
    end
    After(SEND_SPACING, Pump)
end

-- Queues a message to one character. A queued message of the same kind to the same character is merged into it.
-- urgent (an answer someone waits for) goes to the front, so a long queue of our own never makes us look silent.
local function Send(target, kind, text, want, urgent)
    if not ns.commReady then return end
    local ckey = CharKey(target)
    if not ckey or ckey == CharKey(ns.MyFullName()) then return end
    for i, item in ipairs(queue) do
        if item.kind == kind and item.ckey == ckey then
            item.target = ns.BetterName(item.target, target)
            item.want = item.want or want
            if kind == "S" then
                item.text = function() return MyState(item.want) end
            end
            if urgent and i > 1 then
                table.remove(queue, i)
                table.insert(queue, 1, item)
            end
            return
        end
    end
    local item = { target = target, ckey = ckey, kind = kind, want = want }
    if kind == "S" then
        item.text = function() return MyState(item.want) end
    elseif kind == "D" then
        item.text = MyDetails
    elseif kind == "W" then
        item.text = MyQuests
    else
        item.text = text
    end
    if urgent then
        table.insert(queue, 1, item)
    else
        queue[#queue + 1] = item
    end
    if not pumping then
        pumping = true
        Pump()
    end
end

local function SendHeader(target, kind)
    -- Never put our account id in a header: Q, Y and I go to players who are not on our list. The empty field stays
    -- so older versions keep parsing the message (and R answers only a listed character, never by id).
    Send(target, kind, table.concat({ kind, ns.PROTOCOL, "", Field(ns.db.me.nick, 24),
        Field(ns.VERSION, 16) }, "~"), false)
end

local function SendStateTo(list, want)
    for _, entry in ipairs(list) do
        Send(entry[2], "S", nil, want)
    end
end

local stateDue, stateToken, detailsPending, questsPending = nil, 0, false, false
-- Our state changed (AFK, zone, level, group ...): tell everyone we see online, once things settle; nothing is sent
-- when the result is the same as last time. An urgent short delay supersedes a longer pending one.
local function BroadcastSoon(delay)
    delay = delay or 2
    local due = GetTime() + delay
    if stateDue and stateDue <= due then return end
    stateDue = due
    stateToken = stateToken + 1
    local token = stateToken
    After(delay, function()
        if stateToken ~= token then return end
        stateDue = nil
        local core = StateCore()
        if core == lastStateCore then return end
        lastStateCore = core
        SendStateTo(ns.PresentChars(), false)
    end)
end

local function BroadcastDetailsSoon()
    if detailsPending then return end
    detailsPending = true
    After(5, function()
        detailsPending = false
        local d = MyDetails()
        if d == lastDetails then return end
        lastDetails = d
        for _, entry in ipairs(ns.PresentChars()) do
            Send(entry[2], "D")
        end
    end)
end

local function BroadcastQuestsSoon()
    if questsPending then return end
    questsPending = true
    After(5, function()
        questsPending = false
        local q = MyQuests()
        if q == lastQuests then return end
        lastQuests = q
        for _, entry in ipairs(ns.PresentChars()) do
            Send(entry[2], "W")
        end
    end)
end

-- The regular "still there?": only to those who have not spoken to us lately. Both sides run it, so between two
-- friends it settles to one question and one answer a minute instead of two of each. Every character uses its own
-- interval (56-64 s, from its name), so two friends' checks drift apart instead of crossing every minute.
local function HeartbeatInterval()
    local name, sum = ns.MyFullName() or "", 0
    for i = 1, #name do sum = sum + name:byte(i) * i end
    return HEARTBEAT - 4 + sum % 9
end

local function Heartbeat()
    local now = GetTime()
    for _, entry in ipairs(ns.PresentChars()) do
        local heard = ns.LiveOf(entry[1]).heardAt
        if not heard or now - heard >= HEARD_RECENTLY then
            Send(entry[2], "S", nil, true)
        end
    end
end

local function CheckEveryone()
    stateDue = nil
    stateToken = stateToken + 1
    lastStateCore = StateCore()
    if not detailsPending then lastDetails = MyDetails() end
    if not questsPending then lastQuests = MyQuests() end
    SendStateTo(ns.AllChars(), true)
    ns.ResendInvites()
end

local function SayBye()
    if not ns.commReady or Locked() then return end
    local text = table.concat({ "B", ns.PROTOCOL, Field(ns.db.me.id) }, "~")
    for _, entry in ipairs(ns.PresentChars()) do
        -- the goodbyes may also use the reserve we keep below the game's burst; past that the game would refuse
        -- them anyway, and those friends notice by their next check
        if Budget() < 1 - (10 - BURST) then break end
        budget = budget - 1
        pcall(C_ChatInfo.SendAddonMessage, ns.PREFIX, text, "WHISPER", ns.WhisperTarget(entry[2]))
    end
end

-- ----- receiving -----
-- Splits a message into its fields. "|" starts the game's text codes (colors, textures, links): a field from another
-- player must never carry one into our windows, tooltips or pop-ups, so it is replaced.
local function Split(text)
    local out = {}
    for part in (text .. "~"):gmatch("([^~]*)~") do
        out[#out + 1] = (part:gsub("|", "/"))
    end
    return out
end

local function Blank(v)
    return v ~= "" and v or nil
end

local function OnAddonMessage(prefix, text, channel, sender)
    if ns.IsSecret(prefix) or ns.IsSecret(text) or ns.IsSecret(sender) or ns.IsSecret(channel) then
        return
    end
    if prefix ~= ns.PREFIX or channel ~= "WHISPER" or type(text) ~= "string" then
        return
    end
    local full = ns.FullName(sender)
    local senderKey = full and CharKey(full)
    if not senderKey or senderKey == CharKey(ns.MyFullName()) then
        return
    end
    local f = Split(text)
    local kind, id = f[1], f[3]
    if kind == "S" then
        local state = { id = id, nick = f[4], class = Blank(f[5]), level = tonumber(f[6]), xp = tonumber(f[7]),
            flags = f[8] or "", zone = Blank(f[9]), subzone = Blank(f[10]), inst = Blank(f[11]), group = Blank(f[12]) }
        local pkey, needDetails = ns.OnState(full, state)
        if not pkey then return end -- not on our list: no answer
        CheckVersion(full, f[14])
        if f[13] == "1" then
            Send(full, "S", nil, false, true)
        end
        local ckey = senderKey
        if needDetails and GetTime() - (askedDetails[ckey] or -DETAILS_RETRY) >= DETAILS_RETRY then
            askedDetails[ckey] = GetTime()
            SendHeader(full, "R")
        end
    elseif kind == "D" then
        ns.OnDetails(full, { id = id, class = Blank(f[4]), raceID = tonumber(f[5]), guild = Blank(f[6]),
            ilvl = tonumber(f[7]), profs = Blank(f[8]), note = f[9] or "", attunes = f[10] or "" })
    elseif kind == "W" then
        local ids = {}
        for n in (f[4] or ""):gmatch("%d+") do
            if #ids < 35 and #n <= 7 then ids[#ids + 1] = tonumber(n) end
        end
        ns.OnQuests(full, { id = id, ids = ids })
    elseif kind == "R" then
        if ns.IsListedChar(senderKey) then
            Send(full, "D")
            Send(full, "W")
        end
    elseif kind == "B" then
        ns.OnBye(full)
    elseif kind == "Q" then
        ns.OnProbe(full, id)
    elseif kind == "Y" then
        if ns.OnProbeReply(full, id) then
            CheckVersion(full, f[5])
        end
    elseif kind == "I" then
        ns.OnInvite(full, id, f[4] or "")
        if ns.IsListedChar(senderKey) then
            CheckVersion(full, f[5])
        end
    end
end

local function BuildNotFoundPattern()
    local fmt = ERR_CHAT_PLAYER_NOT_FOUND_S
    if type(fmt) ~= "string" or ns.IsSecret(fmt) then
        fmt = "No player named '%s' is currently playing."
    end
    local escaped = fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    notFoundPattern = "^" .. escaped:gsub("%%%%s", "(.+)") .. "$"
end

-- The name from a "No player named X" line if we whispered X a moment ago, else nil.
local function OurNotFound(msg)
    if type(msg) ~= "string" or ns.IsSecret(msg) then return nil end
    if not notFoundPattern then BuildNotFoundPattern() end
    local name = msg:match(notFoundPattern)
    local ckey = name and CharKey(name)
    if ckey and lastSent[ckey] and GetTime() - lastSent[ckey] <= HIDE_WINDOW then
        return ckey
    end
    return nil
end

local function OnSystemMessage(msg)
    local ckey = OurNotFound(msg)
    if ckey then
        ns.MarkOffline(ckey)
    end
end

local function ChatFilter(_, _, msg)
    return OurNotFound(msg) ~= nil
end

local function StartComm()
    if not (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix and C_ChatInfo.SendAddonMessage) then
        return false
    end
    local ok = pcall(C_ChatInfo.RegisterAddonMessagePrefix, ns.PREFIX)
    ns.commReady = ok and true or false
    if not ns.commReady then return false end
    if ChatFrame_AddMessageEventFilter then
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", ChatFilter)
    end
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(HeartbeatInterval(), Heartbeat)
        C_Timer.NewTicker(SLOW_CHECK, function()
            SendStateTo(ns.AbsentChars(), true)
            ns.ResendInvites()
        end)
    end
    return true
end

ns.StartComm = StartComm
ns.CheckEveryone = CheckEveryone
ns.RemindUpdate = RemindUpdate
ns.BroadcastSoon = BroadcastSoon
ns.BroadcastDetailsSoon = BroadcastDetailsSoon
ns.BroadcastQuestsSoon = BroadcastQuestsSoon
ns.SayBye = SayBye
ns.SendHeader = SendHeader
ns.OnAddonMessage = OnAddonMessage
ns.OnSystemMessage = OnSystemMessage
ns.PingChar = function(full) Send(full, "S", nil, true) end
ns.MyDetails = MyDetails
