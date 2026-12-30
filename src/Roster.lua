-- Private Friends List: the private list (people and their characters) and what we know about each one right now.
-- A "person" is one friend; they can have many characters. Saved: db.people[personKey] = { nick, label, id, muted,
-- note, chars = { [charKey] = { name, class, raceID, level, guild, ilvl, profs, attunes } }, lastSeen, lastChar, lastZone }.
-- The live state of every character (online / offline / zone ...) is only kept for this session.
local _, ns = ...

local L, CharKey, FullName, Capitalize, ShortName, DisplayName = ns.L, ns.CharKey, ns.FullName, ns.Capitalize,
    ns.ShortName, ns.DisplayName

local LEAVE_GRACE = 15 -- seconds a "bye" waits before it counts: a /reload says bye and hello again right away
local SILENT_AFTER = 300 -- an online character is called silent only after this long without a word (boss fights)

local charIndex = {} -- charKey -> personKey
local idIndex = {} -- account id -> personKey
local live = {} -- charKey -> { status, flags, zone, subzone, inst, group, level, xp, class, seenAt, details ... }
local shown = {} -- personKey -> last state we told the player about (to notice changes)

local function People()
    return ns.db.people
end

local function Rebuild()
    wipe(charIndex)
    wipe(idIndex)
    for pkey, p in pairs(People()) do
        if type(p.chars) ~= "table" then p.chars = {} end
        for ckey in pairs(p.chars) do
            charIndex[ckey] = pkey
        end
        if type(p.id) == "string" then
            idIndex[p.id] = pkey
        end
    end
end

local function LiveOf(ckey)
    local c = live[ckey]
    if not c then
        c = { status = "unknown", flags = "" }
        live[ckey] = c
    end
    return c
end

local function PersonName(p)
    return p.label or p.nick or "?"
end

-- The state of a person = the state of their best character: online beats "in game but silent", which beats
-- "still checking", which beats offline. Among online characters the one heard from last wins.
local RANK = { online = 4, leaving = 4, silent = 3, unknown = 2, offline = 1 }
local function PersonState(pkey)
    local p = People()[pkey]
    if not p then return nil end
    local bestKey, best
    for ckey in pairs(p.chars) do
        local c = LiveOf(ckey)
        if not best or RANK[c.status] > RANK[best.status]
            or (RANK[c.status] == RANK[best.status] and (c.seenAt or 0) > (best.seenAt or 0)) then
            bestKey, best = ckey, c
        end
    end
    if not best then
        return "offline", nil, nil
    end
    local status = best.status
    if status == "online" or status == "leaving" then
        if best.flags:find("D", 1, true) then
            status = "dnd"
        elseif best.flags:find("A", 1, true) then
            status = "afk"
        else
            status = "online"
        end
    end
    return status, bestKey, best
end

local function IsPresent(status)
    return status == "online" or status == "afk" or status == "dnd"
end

-- "Name (lvl 42)" in class color.
local function CharLabel(p, ckey)
    local info = p.chars[ckey]
    if not info then return "" end
    local text = ns.PlayerLink(info.name or ckey, ns.ColorName(DisplayName(info.name or ckey), info.class))
    if info.level and info.level > 0 then
        text = text .. " (" .. L("lv", info.level) .. ")"
    end
    return text
end

-- Everything we know about one character, live data merged over the saved data. Used by the window and tooltips.
local function CharInfo(p, ckey)
    local info, c = p.chars[ckey] or {}, live[ckey] or {}
    return {
        key = ckey, name = info.name or ckey, class = info.class, raceID = info.raceID, level = info.level,
        guild = info.guild, ilvl = info.ilvl, profs = info.profs, attunes = info.attunes, xp = c.xp, zone = c.zone, subzone = c.subzone,
        inst = c.inst, group = c.group, dead = c.flags and c.flags:find("X", 1, true) ~= nil,
        status = c.status or "unknown", version = c.version,
    }
end

-- The person's name in a notice: a link to the character they are on.
local function PersonLink(p, ckey)
    local info = ckey and p.chars[ckey]
    if not info then return PersonName(p) end
    return ns.PlayerLink(info.name or ckey, PersonName(p))
end

local function Notify(p, setting, text, status, minor, chatText)
    if p.muted or (setting and not ns.db[setting]) then return end
    ns.Notify(text, status, minor, chatText)
end

-- Compares what the person looks like now with what we last told the player, and notifies about the difference.
local function Refresh(pkey)
    local p = People()[pkey]
    if not p then
        shown[pkey] = nil
        return
    end
    local status, ckey, c = PersonState(pkey)
    local info = ckey and p.chars[ckey]
    local old = shown[pkey] or { status = "unknown" }
    local now = { status = status, char = ckey, level = info and info.level, zone = c and c.zone, note = p.note,
        announced = old.announced }
    local who = IsPresent(status) and PersonLink(p, ckey) or PersonName(p)
    if IsPresent(status) then
        if not old.announced then
            local where = now.zone and (" - " .. now.zone) or ""
            Notify(p, "loginNotes", L("n_online", who, CharLabel(p, ckey) .. where), "online")
            now.announced = true
        elseif old.char ~= ckey and old.char then
            Notify(p, "switchNotes", L("n_switch", who, CharLabel(p, ckey)), "online")
        else
            if status ~= old.status then
                if status == "afk" then
                    Notify(p, "afkNotes", L("n_afk", who), "afk")
                elseif status == "dnd" then
                    Notify(p, "afkNotes", L("n_dnd", who), "dnd")
                elseif status == "online" and (old.status == "afk" or old.status == "dnd") then
                    Notify(p, "afkNotes", L("n_back", who), "online")
                end
            end
            if old.level and now.level and now.level > old.level then
                Notify(p, "levelNotes", L("n_level", who, now.level), "online")
            end
            if old.zone and now.zone and now.zone ~= old.zone then
                Notify(p, "zoneNotes", L("n_zone", who, now.zone), "online", true)
            end
        end
    elseif status == "offline" then
        if old.announced then
            Notify(p, "loginNotes", L("n_offline", who), "offline")
        end
        now.announced = false
    end
    if old.note ~= nil and now.note ~= nil and now.note ~= "" and now.note ~= old.note then
        Notify(p, "noteNotes", L("n_note", who, now.note), status, true)
    end
    shown[pkey] = now
    if ns.UpdateUISoon then ns.UpdateUISoon() end
end

local function RefreshAll()
    for pkey in pairs(People()) do
        Refresh(pkey)
    end
end

local function AttachChar(pkey, full)
    local p = People()[pkey]
    local ckey = CharKey(full)
    if not (p and ckey) then return nil end
    if not p.chars[ckey] then
        p.chars[ckey] = { name = full }
    end
    charIndex[ckey] = pkey
    return ckey
end

-- Two entries turned out to be the same person (both alts were added by hand): keep one, move the characters.
local function Merge(keepKey, dropKey)
    local keep, drop = People()[keepKey], People()[dropKey]
    if not (keep and drop) or keepKey == dropKey then return end
    for ckey, info in pairs(drop.chars) do
        keep.chars[ckey] = keep.chars[ckey] or info
        charIndex[ckey] = keepKey
    end
    keep.label = keep.label or drop.label
    keep.muted = keep.muted or drop.muted
    if not keep.note or keep.note == "" then keep.note = drop.note end
    if drop.id and idIndex[drop.id] == dropKey then idIndex[drop.id] = nil end -- never an id that leads to nobody
    if (drop.lastSeen or 0) > (keep.lastSeen or 0) then
        keep.lastSeen, keep.lastChar, keep.lastZone = drop.lastSeen, drop.lastChar, drop.lastZone
    end
    People()[dropKey] = nil
    shown[keepKey] = shown[keepKey] or shown[dropKey]
    shown[dropKey] = nil
end

-- Adds a character typed by the player. Returns the person key, or nil plus the reason text.
local function AddByName(input)
    input = type(input) == "string" and input:gsub("^%s+", ""):gsub("%s+$", "") or ""
    -- letters and apostrophes; WoW Forever: first name and surname (space or separator between them)
    local check = ns.Regional() and input or (input:match("^([^%-]+)") or "")
    if check == "" or check:find("[%d%c]") or check:gsub("['%s%-]", ""):find("%p") then
        return nil, L("bad_name")
    end
    local full = FullName(Capitalize(input))
    local ckey = CharKey(full)
    if not ckey or ckey == CharKey(ns.MyFullName()) then
        return nil, L("bad_name")
    end
    if charIndex[ckey] then
        return nil, L("already", DisplayName(full))
    end
    local pkey = ckey
    People()[pkey] = { nick = ShortName(full), chars = {} }
    AttachChar(pkey, full)
    shown[pkey] = { status = "unknown" }
    return pkey
end

local function FindPerson(input)
    local ckey = CharKey(type(input) == "string" and input:gsub("%s", "") or "")
    if ckey and charIndex[ckey] then
        return charIndex[ckey]
    end
    local wanted = ns.Lower(tostring(input))
    for pkey, p in pairs(People()) do
        if ns.Lower(PersonName(p)) == wanted or (p.nick and ns.Lower(p.nick) == wanted) then
            return pkey
        end
    end
    return nil
end

local function Remove(pkey)
    local p = People()[pkey]
    if not p then return end
    for ckey in pairs(p.chars) do
        charIndex[ckey] = nil
        live[ckey] = nil
    end
    if p.id then idIndex[p.id] = nil end
    People()[pkey] = nil
    shown[pkey] = nil
    if ns.UpdateUISoon then ns.UpdateUISoon() end
end

-- Finds the person a message from `senderFull` belongs to (by character, else by account id: a new alt), links the
-- account id, and merges duplicates. nil for strangers.
local function Identify(senderFull, id)
    local ckey = CharKey(senderFull)
    if not ckey then return nil end
    local pkey = charIndex[ckey]
    local byId = id and id ~= "" and idIndex[id] or nil
    if not pkey and not byId then
        return nil
    end
    local newChar = false
    if not pkey then
        pkey = byId
        AttachChar(pkey, senderFull)
        newChar = true
    elseif byId and byId ~= pkey then
        Merge(byId, pkey)
        pkey = byId
    end
    local p = People()[pkey]
    if id and id ~= "" and p.id ~= id then
        if p.id then idIndex[p.id] = nil end
        p.id = id
        idIndex[id] = pkey
    end
    return pkey, ckey, newChar
end

-- A state message arrived. Returns the person key (nil for a stranger: ignored) and whether we still lack the
-- character's details (class, race, guild ... for this session).
local function OnState(senderFull, s)
    local pkey, ckey, newChar = Identify(senderFull, s.id)
    if not pkey then return nil end
    local p = People()[pkey]
    if s.nick and s.nick ~= "" then
        p.nick = s.nick
    end
    local info = p.chars[ckey]
    info.name = ns.BetterName(info.name, senderFull) -- the game's spelling, keeping a known surname
    info.class = s.class or info.class
    info.level = s.level or info.level

    local c = LiveOf(ckey)
    c.status, c.flags, c.xp = "online", s.flags or "", s.xp
    c.zone, c.subzone, c.inst, c.group = s.zone, s.subzone, s.inst, s.group
    c.seenAt = GetTime()
    c.heardAt = c.seenAt -- the last time this character really spoke to us (seenAt also moves when it goes silent)
    c.leaveToken = nil
    c.pendingSince, c.missed = nil, 0
    -- one account plays one character at a time: any other character of this person is offline now
    for other in pairs(p.chars) do
        local oc = live[other]
        if other ~= ckey and oc and oc.status ~= "offline" then
            oc.status, oc.leaveToken, oc.pendingSince = "offline", nil, nil
        end
    end
    p.lastSeen, p.lastChar, p.lastZone = time(), ckey, s.zone
    p.invitePending, p.inviteSentAt = nil, nil -- they answered: they have us on their list
    if newChar then
        Notify(p, "switchNotes", L("n_newchar", PersonLink(p, ckey), CharLabel(p, ckey)), "online", true)
    end
    Refresh(pkey)
    return pkey, not c.gotDetails
end

local function OnDetails(senderFull, d)
    local pkey, ckey = Identify(senderFull, d.id)
    if not pkey then return end
    local p = People()[pkey]
    local info = p.chars[ckey]
    info.class = d.class or info.class
    info.raceID = d.raceID or info.raceID
    info.guild, info.ilvl, info.profs = d.guild, d.ilvl, d.profs
    info.attunes = d.attunes ~= "" and d.attunes or nil
    LiveOf(ckey).gotDetails = true
    p.note = d.note or ""
    Refresh(pkey)
end

-- The quests in a friend's log. Quests we are on too are announced once per session and quest.
local function OnQuests(senderFull, d)
    local pkey, ckey = Identify(senderFull, d.id)
    if not pkey then return end
    local p = People()[pkey]
    local c = LiveOf(ckey)
    c.quests = d.ids
    local shared = ns.QuestRelations(d.ids)
    c.notedQuests = c.notedQuests or {}
    local fresh = {}
    for _, id in ipairs(shared) do
        if not c.notedQuests[id] then
            c.notedQuests[id] = true
            fresh[#fresh + 1] = id
        end
    end
    if #fresh > 0 and ns.IsPresent(c.status) then
        local titles, links = {}, {}
        for i, id in ipairs(fresh) do titles[i], links[i] = ns.QuestTitle(id), ns.QuestLink(id) end
        local who = PersonLink(p, ckey)
        Notify(p, "questNotes", L("n_quest_shared", who, table.concat(titles, ", ")), "online", true,
            L("n_quest_shared", who, table.concat(links, ", ")))
    end
    if ns.UpdateUISoon then ns.UpdateUISoon() end
end

local function MarkOffline(ckey, fromLeave)
    local pkey = ckey and charIndex[ckey]
    if not pkey then return end
    local c = LiveOf(ckey)
    if c.status == "leaving" and not fromLeave then return end
    if c.status ~= "offline" then
        local p = People()[pkey]
        if c.status == "online" or c.status == "leaving" or c.status == "silent" then
            p.lastSeen = time()
        end
        c.status, c.leaveToken, c.pendingSince = "offline", nil, nil
    end
    Refresh(pkey)
end

-- "Bye" from a character: wait a moment, a /reload or switching characters says hello again right away.
local function OnBye(senderFull)
    local ckey = CharKey(senderFull)
    if not (ckey and charIndex[ckey]) then return end
    local c = LiveOf(ckey)
    local token = {}
    c.status, c.leaveToken = "leaving", token
    ns.After(LEAVE_GRACE, function()
        if c.leaveToken == token then
            MarkOffline(ckey, true)
        end
    end)
end

-- We asked a character to answer and nothing came back (and no "player not found" either): they are in game but
-- cannot or will not answer (fight lockdown in an instance, addon off, we are not on their list).
local function OnNoAnswer(ckey)
    local pkey = charIndex[ckey]
    if not pkey then return end
    local c = LiveOf(ckey)
    c.missed = (c.missed or 0) + 1
    -- a logout says bye or bounces our whisper, so an online friend who only went quiet is still in game: a boss
    -- fight (chat lockdown) or a busy moment. Call them silent only after a long time without a word.
    local quietFor = GetTime() - (c.seenAt or 0)
    if c.status == "unknown" or (c.status == "online" and c.missed >= 2 and quietFor >= SILENT_AFTER) then
        c.status = "silent"
        c.seenAt = GetTime()
        Refresh(pkey)
    end
end

-- Every character of every person, as { charKey, fullName } (for the login check).
local function AllChars()
    local out = {}
    for _, p in pairs(People()) do
        for ckey, info in pairs(p.chars) do
            out[#out + 1] = { ckey, info.name or ckey }
        end
    end
    return out
end

-- The character each present person is on right now (where our status updates and pings go).
local function PresentChars()
    local out = {}
    for pkey, p in pairs(People()) do
        local status, ckey, c = PersonState(pkey)
        if ckey and (IsPresent(status) or status == "silent") and c and c.status ~= "leaving" then
            out[#out + 1] = { ckey, p.chars[ckey].name or ckey }
        end
    end
    return out
end

-- Characters of people we do not see in game right now (the slow re-check finds hellos we missed).
local function AbsentChars()
    local out = {}
    for pkey, p in pairs(People()) do
        local status = PersonState(pkey)
        if status == "offline" or status == "unknown" then
            for ckey, info in pairs(p.chars) do
                out[#out + 1] = { ckey, info.name or ckey }
            end
        end
    end
    return out
end

-- The listed character a whisper target names: its key, or (a lone first name on Forever, a short name elsewhere)
-- the one listed character it can only mean.
local function ListedCharOf(target)
    local ckey = CharKey(target)
    if ckey and charIndex[ckey] then return ckey end
    local typed = ns.Lower((tostring(target):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")))
    local found
    for key, pkey in pairs(charIndex) do
        local info = People()[pkey].chars[key]
        local full = info and info.name or key
        local short = ns.Lower(ShortName(full))
        if typed == short or typed == ns.Lower(DisplayName(full)) or typed == short:match("^(%S+)") then
            if found and found ~= key then return nil end -- two characters fit: do not guess
            found = key
        end
    end
    return found
end

-- A whisper to a listed character that is not in game, while the same friend plays another one right now: that
-- other character (key and full name), so the conversation follows the friend. Nil = leave the whisper alone.
local function SwitchedChar(target)
    local ckey = ListedCharOf(target)
    if not ckey or LiveOf(ckey).status == "online" then return nil end
    local pkey = charIndex[ckey]
    local _, nowKey, now = PersonState(pkey)
    if not nowKey or nowKey == ckey or not now or now.status ~= "online" then return nil end
    local p = People()[pkey]
    return nowKey, p.chars[nowKey].name or nowKey, p, ckey
end

-- Rows for the window / tooltip: present people first, then by name.
local ORDER = { online = 1, afk = 2, dnd = 3, silent = 4, unknown = 5, offline = 6 }
local function SortRows(a, b)
    if a.order ~= b.order then return a.order < b.order end
    if a.sortName ~= b.sortName then return a.sortName < b.sortName end
    return a.key < b.key -- same name twice: still a stable order
end
local function Rows()
    if ns.demoRows then return ns.demoRows end -- /pfl demo: a sample list, nothing of the real one is touched
    local rows = {}
    for pkey, p in pairs(People()) do
        local status, ckey = PersonState(pkey)
        local shownKey = ckey
        if not (IsPresent(status) or status == "silent") then
            shownKey = p.lastChar and p.chars[p.lastChar] and p.lastChar or nil -- offline: the last character seen
        end
        local name = PersonName(p)
        rows[#rows + 1] = { key = pkey, person = p, name = name, status = status, charKey = ckey,
            char = shownKey and CharInfo(p, shownKey) or nil, note = p.note, order = ORDER[status] or 9,
            sortName = ns.Lower(name) }
    end
    table.sort(rows, SortRows)
    return rows
end

local function CountOnline()
    if ns.demoRows then
        local n = 0
        for _, r in ipairs(ns.demoRows) do
            if IsPresent(r.status) then n = n + 1 end
        end
        return n, #ns.demoRows
    end
    local n, total = 0, 0
    for pkey in pairs(People()) do
        total = total + 1
        local status = PersonState(pkey)
        if IsPresent(status) or status == "silent" then
            n = n + 1
        end
    end
    return n, total
end

ns.RosterRebuild = Rebuild
ns.AddByName = AddByName
ns.FindPerson = FindPerson
ns.RemovePerson = Remove
ns.SetLabel = function(pkey, label)
    local p = People()[pkey]
    if not p then return end
    label = type(label) == "string" and label:gsub("^%s+", ""):gsub("%s+$", "") or ""
    p.label = label ~= "" and label or nil
    if ns.UpdateUISoon then ns.UpdateUISoon() end
end
ns.SetMuted = function(pkey, muted) if People()[pkey] then People()[pkey].muted = muted or nil end end
ns.OnState = OnState
ns.OnDetails = OnDetails
ns.OnQuests = OnQuests
ns.OnBye = OnBye
ns.MarkOffline = MarkOffline
ns.OnNoAnswer = OnNoAnswer
ns.AllChars = AllChars
ns.PresentChars = PresentChars
ns.AbsentChars = AbsentChars
ns.Rows = Rows
ns.CountOnline = CountOnline
ns.PersonState = PersonState
ns.PersonName = PersonName
ns.CharInfo = CharInfo
ns.LiveOf = LiveOf
ns.IsListedChar = function(ckey) return ckey ~= nil and charIndex[ckey] ~= nil end
ns.IsListedId = function(id) return type(id) == "string" and id ~= "" and idIndex[id] ~= nil end
ns.RefreshAll = RefreshAll
ns.IsPresent = IsPresent
ns.ListedCharOf = ListedCharOf
ns.SwitchedChar = SwitchedChar
