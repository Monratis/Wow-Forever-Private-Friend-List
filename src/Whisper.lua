-- Private Friends List: conversations that survive switching characters.
-- 1. A friend switched characters: a whisper typed to their old character (the open whisper box, /r, a name link)
--    goes to the character they play now, through the hook Blizzard gives addons for final edits before sending
--    ("ChatFrame.OnEditBoxPreSendText"). One line in chat says so, once per switch.
-- 2. We switched characters: the people we were whispering a moment ago are put back as the reply targets, so /r and
--    the reply key carry on the same conversation on the new character.
local _, ns = ...

local L, IsSecret, CharKey = ns.L, ns.IsSecret, ns.CharKey

local KEEP_TELLS = 5 -- reply targets carried over to the next character
local TELL_WINDOW = 30 * 60 -- seconds: an older whisper is not a running conversation any more

local told = {} -- old character key -> the character we last said it moved to (one chat line per switch)

local function Plain(v)
    return type(v) == "string" and not IsSecret(v) and v ~= ""
end

local function Locked()
    if not (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown) then return false end
    local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
    return ok and locked == true
end

-- ----- 1. whispers follow a friend to the character they play now -----
local function OnPreSend(_, editBox)
    if not (ns.db and editBox and editBox.GetChatType and editBox.GetTellTarget and editBox.SetTellTarget) then return end
    if Locked() then return end -- boss fight: leave the game's chat box alone
    local chatType = editBox:GetChatType()
    if not Plain(chatType) or chatType ~= "WHISPER" then return end
    local target = editBox:GetTellTarget()
    if not Plain(target) then return end
    local nowKey, nowName, p, oldKey = ns.SwitchedChar(target)
    if not nowKey then return end
    local to = ns.WhisperTarget(nowName)
    editBox:SetTellTarget(to)
    if editBox.UpdateHeader then pcall(editBox.UpdateHeader, editBox) end
    if told[oldKey] ~= nowKey then
        told[oldKey] = nowKey
        ns.Print(L("whisper_moved", ns.PersonName(p), ns.PlayerLink(nowName, ns.DisplayName(nowName))))
    end
end

-- ----- 2. reply targets carried over to our next character -----
-- Every whisper in or out: the newest partners, with the time, kept in the account-wide saved variables.
local function NoteTell(name)
    if not (Plain(name) and ns.db) then return end
    local full = ns.FullName(name)
    local ckey = CharKey(full)
    if not ckey or ckey == CharKey(ns.MyFullName()) then return end
    local list = type(ns.db.tells) == "table" and ns.db.tells or {}
    ns.db.tells = list
    for i = #list, 1, -1 do
        if type(list[i]) ~= "table" or CharKey(list[i].name) == ckey then table.remove(list, i) end
    end
    table.insert(list, 1, { name = full, at = time() })
    while #list > KEEP_TELLS do table.remove(list) end
end

local function SetLastTell(target)
    if ChatFrameUtil and ChatFrameUtil.SetLastTellTarget then
        pcall(ChatFrameUtil.SetLastTellTarget, target, "WHISPER")
    elseif ChatEdit_SetLastTellTarget then
        pcall(ChatEdit_SetLastTellTarget, target, "WHISPER")
    end
end

-- After login: the friends from the list we were whispering lately become the reply targets again (oldest first,
-- so the newest one ends on top and is what /r answers). Whispers to someone not on the list are not carried over.
local function RestoreTells()
    local list = ns.db and ns.db.tells
    if type(list) ~= "table" then return end
    local now = time()
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) == "table" and Plain(e.name) and type(e.at) == "number" and now - e.at <= TELL_WINDOW
            and ns.ListedCharOf(e.name) then
            SetLastTell(ns.WhisperTarget(e.name))
        end
    end
end

local function StartWhispers()
    if EventRegistry and EventRegistry.RegisterCallback then
        pcall(EventRegistry.RegisterCallback, EventRegistry, "ChatFrame.OnEditBoxPreSendText",
            function(...) ns.Guard("whisper", OnPreSend, ...) end, told)
    end
    RestoreTells()
end

ns.NoteTell = NoteTell
ns.StartWhispers = StartWhispers
