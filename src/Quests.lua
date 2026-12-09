-- Private Friends List: quests. Every client sends the IDs of the quests in its log (message "W"); the receiver sees
-- which quests both of you are on, and which ones the friend is on that you have already finished (you can help).
local _, ns = ...
local L = ns.L

local MAX_QUESTS = 35 -- "W~1~xxxxxxxx~" + 35 ids of up to 5 digits stays far below 255 bytes

local function Plain(v)
    return v ~= nil and not ns.IsSecret(v)
end

local function QuestDone(id)
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    if type(fn) ~= "function" then return false end
    local ok, done = pcall(fn, id)
    return ok and Plain(done) and done == true
end

-- The IDs of the quests in our log, sorted (so an unchanged log gives an identical message). Read again when a quest
-- is taken, dropped or turned in (QuestsChanged), and at most every few seconds otherwise (the log fills in after
-- login). The returned list is shared: read it, do not change it.
local QUEST_TTL = 5
local myIDs, mySet, myAt
local function MyQuestIDs()
    local now = GetTime()
    if myIDs and now - myAt < QUEST_TTL then return myIDs, mySet end
    local out, seen = {}, {}
    local function add(id)
        if type(id) == "number" and Plain(id) and id > 0 and id < 1000000 and not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local ok, n = pcall(C_QuestLog.GetNumQuestLogEntries)
        n = ok and Plain(n) and tonumber(n) or 0
        for i = 1, n do
            local ok2, info = pcall(C_QuestLog.GetInfo, i)
            if ok2 and type(info) == "table" and not ns.IsSecret(info) and info.isHeader ~= true then add(info.questID) end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        local ok, n = pcall(GetNumQuestLogEntries)
        n = ok and Plain(n) and tonumber(n) or 0
        for i = 1, n do
            local ok2, _, _, _, isHeader, _, _, _, id = pcall(GetQuestLogTitle, i)
            if ok2 and Plain(isHeader) and not isHeader then add(id) end
        end
    end
    table.sort(out)
    while #out > MAX_QUESTS do out[#out] = nil end
    myIDs, myAt, mySet = out, now, {}
    for _, id in ipairs(out) do mySet[id] = true end
    return myIDs, mySet
end

local function QuestsChanged()
    myIDs = nil
end

local function QuestTitle(id)
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, title = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok and type(title) == "string" and not ns.IsSecret(title) and title ~= "" then return title end
    end
    local qdb = _G.LibQuestieDB
    if type(qdb) == "table" and type(qdb.Quest) == "table" and type(qdb.Quest.Get) == "function" then
        local ok, name = pcall(qdb.Quest.Get, id, "name")
        if ok and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then return name end
    end
    return "#" .. tostring(id)
end

-- What our quests have in common with a friend's list: quests we are both on, and quests they are on that we have
-- finished already (we can help them).
local function QuestRelations(theirs)
    local shared, helpable = {}, {}
    if type(theirs) ~= "table" or #theirs == 0 then return shared, helpable end
    local _, mine = MyQuestIDs()
    for _, id in ipairs(theirs) do
        if mine[id] then
            shared[#shared + 1] = id
        elseif QuestDone(id) then
            helpable[#helpable + 1] = id
        end
    end
    return shared, helpable
end

-- Quest Tracker Pro (when installed) opens its own details window for a quest.
local function OpenQuest(id)
    local api = _G.QuestTrackerProAPI
    if type(api) == "table" and type(api.OpenQuestDetails) == "function" then
        pcall(api.OpenQuestDetails, id)
        return true
    end
    return false
end

ns.MyQuestIDs = MyQuestIDs
ns.QuestsChanged = QuestsChanged
ns.QuestTitle = QuestTitle
ns.QuestRelations = QuestRelations
ns.OpenQuest = OpenQuest
