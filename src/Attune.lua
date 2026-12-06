-- Private Friends List: raid attunements. Every client looks at its own finished quests and sends a short code, one
-- letter per raid it is attuned to, with its details; the list shows those raids as small icons.
local _, ns = ...

-- A raid counts as done when any of its quests is finished (one quest per faction, or one of several versions).
-- Quest ids as in the Attune addon's data for WoW Forever.
local RAIDS = {
    { code = "M", name = "raid_mc", icon = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", quests = { 7848 } },
    { code = "O", name = "raid_ony", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", quests = { 6502, 6602 } },
    { code = "B", name = "raid_bwl", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black", quests = { 7761 } },
    { code = "N", name = "raid_naxx", icon = "Interface\\Icons\\INV_Trinket_Naxxramas06",
        quests = { 9121, 9122, 9123 } },
}

local function QuestDone(id)
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    if type(fn) ~= "function" then return false end
    local ok, done = pcall(fn, id)
    return ok and not (issecretvalue and issecretvalue(done)) and done == true
end

-- Our own attunements as a code like "MOB".
local function MyAttunes()
    local out = {}
    for _, raid in ipairs(RAIDS) do
        for _, id in ipairs(raid.quests) do
            if QuestDone(id) then
                out[#out + 1] = raid.code
                break
            end
        end
    end
    return table.concat(out)
end

-- The raids of a received code, in our fixed order; unknown letters (a newer version's raids) are skipped.
local function AttuneRaids(code)
    local out = {}
    if type(code) ~= "string" or code == "" then return out end
    for _, raid in ipairs(RAIDS) do
        if code:find(raid.code, 1, true) then out[#out + 1] = raid end
    end
    return out
end

ns.ATTUNE_MAX = #RAIDS
ns.MyAttunes = MyAttunes
ns.AttuneRaids = AttuneRaids
