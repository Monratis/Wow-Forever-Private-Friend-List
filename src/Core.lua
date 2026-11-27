-- Private Friends List: shared helpers, constants and saved-variable defaults.
local ADDON, ns = ...

ns.ADDON = ADDON
ns.PREFIX = "PFL" -- hidden addon-message prefix; only addons that know it ever see our whispers
ns.PROTOCOL = "1"
ns.ICON = "Interface/AddOns/PrivateFriendsList/icon.tga"
ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "0"

-- -1 if version a is older than b, 0 if the same, 1 if newer ("1.2.0" style; missing parts count as 0).
local function CompareVersions(a, b)
    local pa, pb = {}, {}
    for n in tostring(a):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
    for n in tostring(b):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end
ns.CompareVersions = CompareVersions

local DEFAULTS = {
    -- how to notify
    toasts = true, -- small pop-up on screen
    sound = true,
    chatNotes = true, -- one line in chat, only for you
    toastTime = 6, -- seconds a pop-up stays
    -- what to notify about
    loginNotes = true, -- logs in / logs off
    afkNotes = true, -- AFK / DND / back
    switchNotes = true, -- switches characters
    levelNotes = true,
    zoneNotes = false, -- zone changes are frequent, so off by default
    noteNotes = true, -- changes the note
    -- the window
    showOffline = true,
    showDetails = true, -- second line under each name (zone, note / last seen)
    scale = 1,
    lockWindow = false,
    lang = "enUS", -- "auto" = the game's language
    withFriends = true, -- open together with Blizzard's friend list (O key)
    dockFriends = true, -- ... and sit right next to it
    width = 440,
    hintSeen = false, -- the first-run welcome was shown
    -- what our friends get about us
    shareZone = true,
    shareGroup = true,
    shareGuild = true,
    shareGear = true, -- item level and professions
}

local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

-- Lowercase that also understands accented Latin letters (Ł, Ś, Ż, Ó ...) and Cyrillic, because character names
-- may use them and string.lower only knows ASCII.
local function LowerCodepoint(cp)
    if cp >= 65 and cp <= 90 then return cp + 32 end
    if cp >= 0xC0 and cp <= 0xDE and cp ~= 0xD7 then return cp + 32 end
    if cp >= 0x100 and cp <= 0x17F then
        -- in these two blocks the capital is the odd code point, everywhere else the even one
        if (cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E) then
            if cp % 2 == 1 then return cp + 1 end
        elseif cp ~= 0x138 and cp ~= 0x149 and cp % 2 == 0 then
            return cp + 1
        end
    end
    if cp >= 0x410 and cp <= 0x42F then return cp + 32 end
    return cp
end

local function Lower(s)
    return (s:gsub("[\0-\127\194-\244][\128-\191]*", function(ch)
        local b1, b2 = ch:byte(1, 2)
        if #ch == 1 then
            return string.char(LowerCodepoint(b1))
        elseif #ch == 2 then
            local cp = LowerCodepoint((b1 - 0xC0) * 64 + (b2 - 0x80))
            return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
        end
        return ch
    end))
end

-- First letter upper-case (ASCII only), the rest as typed: the server finds names case-insensitively anyway.
local function Capitalize(s)
    return (s:gsub("^%l", string.upper))
end

local function MyRealm()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(realm) ~= "string" or realm == "" then
        realm = (GetRealmName and GetRealmName() or ""):gsub("[%s%-]", "")
    end
    return realm
end

-- "Name" or "Name-Realm" -> "Name-Realm" (realm without spaces, like the game sends it in addon messages)
local function FullName(name)
    if type(name) ~= "string" or name == "" or IsSecret(name) then
        return nil
    end
    name = name:gsub("%s", "")
    local short, realm = name:match("^([^%-]+)%-(.+)$")
    if short then
        return short .. "-" .. realm
    end
    return name .. "-" .. MyRealm()
end

local function ShortName(full)
    return (tostring(full):match("^([^%-]+)")) or tostring(full)
end

-- The key every character is stored under: full name, lower-case.
local function CharKey(name)
    local full = FullName(name)
    return full and Lower(full) or nil
end

local function MyFullName()
    local name = UnitName("player")
    return FullName(name)
end

-- Same realm as ours -> just the name (that is how the player knows them); other realm -> Name-Realm.
local function DisplayName(full)
    local short, realm = tostring(full):match("^([^%-]+)%-(.+)$")
    if short and Lower(realm) == Lower(MyRealm()) then
        return short
    end
    return tostring(full)
end

local function Print(msg)
    local frame = DEFAULT_CHAT_FRAME
    if frame and frame.AddMessage then
        frame:AddMessage("|cff4fd16bPrivate Friends List|r: " .. tostring(msg))
    end
end

local function After(delay, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, fn)
    end
end

local function NewId()
    local parts = {}
    for i = 1, 4 do
        parts[i] = string.format("%02x", math.random(0, 255))
    end
    return table.concat(parts)
end

-- Cuts a UTF-8 string to at most maxBytes without splitting a letter.
local function Truncate(s, maxBytes)
    if #s <= maxBytes then
        return s
    end
    s = s:sub(1, maxBytes)
    return (s:gsub("[\194-\244][\128-\191]*$", function(tail)
        local b = tail:byte(1)
        local need = b >= 0xF0 and 4 or b >= 0xE0 and 3 or 2
        return #tail == need and tail or ""
    end))
end

local CLASS_FALLBACK = { r = 0.9, g = 0.9, b = 0.9 }
local function ClassColorHex(class)
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and colors and colors[class] or CLASS_FALLBACK
    return string.format("ff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5),
        math.floor(c.b * 255 + 0.5))
end

local function ColorName(text, class)
    return "|c" .. ClassColorHex(class) .. text .. "|r"
end

-- Localized class name from the class token ("WARRIOR" -> "Wojownik"); the token itself when unknown.
local function ClassName(token)
    if type(token) ~= "string" or token == "" then return nil end
    local names = LOCALIZED_CLASS_NAMES_MALE
    return names and names[token] or (token:sub(1, 1) .. token:sub(2):lower())
end

-- Localized race name from the race id the sender's client gave us (ids are the same in every language).
local function RaceName(raceID)
    raceID = tonumber(raceID)
    if not raceID or raceID <= 0 or not (C_CreatureInfo and C_CreatureInfo.GetRaceInfo) then return nil end
    local ok, info = pcall(C_CreatureInfo.GetRaceInfo, raceID)
    return ok and type(info) == "table" and info.raceName or nil
end

local CLASS_ICONS = "Interface\\TargetingFrame\\UI-Classes-Circles"
-- Puts the round class icon on a texture (hidden when the class is unknown).
local function SetClassIcon(tex, token)
    local coords = token and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
    if coords then
        tex:SetTexture(CLASS_ICONS)
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        tex:Show()
    else
        tex:Hide()
    end
end

-- Loads (or creates) the account-wide saved variables and fills in what is missing.
local function InitDB()
    local db = PrivateFriendsListDB
    if type(db) ~= "table" then
        db = {}
        PrivateFriendsListDB = db
    end
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then
            db[k] = v
        end
    end
    if type(db.people) ~= "table" then db.people = {} end
    if type(db.minimap) ~= "table" then db.minimap = {} end
    if type(db.me) ~= "table" then db.me = {} end
    if type(db.me.id) ~= "string" or db.me.id == "" then
        db.me.id = NewId() -- tells our friends that all characters of this account are the same person
    end
    if type(db.me.nick) ~= "string" or db.me.nick == "" then
        db.me.nick = ShortName(MyFullName() or "?")
    end
    if type(db.me.note) ~= "string" then db.me.note = "" end
    local OLD_LANG = { pl = "plPL", en = "enUS" } -- 1.0 / 1.1 stored short codes
    db.lang = OLD_LANG[db.lang] or db.lang
    -- up to 1.2 Polish was the default and was saved like a choice; English is the default now, a real choice stays
    if not db.langPicked and db.lang == "plPL" then db.lang = "enUS" end
    ns.db = db
    return db
end

ns.DEFAULTS = DEFAULTS
ns.IsSecret = IsSecret
ns.Lower = Lower
ns.Capitalize = Capitalize
ns.MyRealm = MyRealm
ns.FullName = FullName
ns.ShortName = ShortName
ns.CharKey = CharKey
ns.MyFullName = MyFullName
ns.DisplayName = DisplayName
ns.Print = Print
ns.After = After
ns.Truncate = Truncate
ns.ColorName = ColorName
ns.InitDB = InitDB
ns.ClassName = ClassName
ns.RaceName = RaceName
ns.SetClassIcon = SetClassIcon
