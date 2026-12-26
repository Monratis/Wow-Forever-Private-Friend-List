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
    afkNotes = false, -- AFK / DND / back
    switchNotes = true, -- switches characters
    levelNotes = false,
    zoneNotes = false, -- zone changes are frequent, so off by default
    noteNotes = false, -- changes the note
    questNotes = true, -- a friend takes a quest we are on too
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
    shareQuests = true, -- the quests in our log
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
        if cp == 0x178 then return 0xFF end
        -- in these two blocks the capital is the odd code point, everywhere else the even one
        if (cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E) then
            if cp % 2 == 1 then return cp + 1 end
        elseif cp ~= 0x138 and cp ~= 0x149 and cp % 2 == 0 then
            return cp + 1
        end
    end
    if cp == 0x401 then return 0x451 end
    if cp >= 0x410 and cp <= 0x42F then return cp + 32 end
    return cp
end

-- Names are lowered all the time (every key, every sort, every typed letter): plain ASCII takes the fast built-in
-- path, and results are remembered (the cache is emptied when it grows, so it never holds more than a few hundred).
local lowerCache, lowerCount = {}, 0
local function LowerUTF8(s)
    -- (no zero byte in the pattern: WoW's Lua 5.1 cannot read one there; names never contain it)
    return (s:gsub("[\1-\127\194-\244][\128-\191]*", function(ch)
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

local function Lower(s)
    local hit = lowerCache[s]
    if hit then return hit end
    local out = s:find("[\128-\255]") and LowerUTF8(s) or s:lower()
    if lowerCount >= 500 then
        lowerCache, lowerCount = {}, 0
    end
    lowerCache[s] = out
    lowerCount = lowerCount + 1
    return out
end

-- First letter upper-case (ASCII only), the rest as typed: the server finds names case-insensitively anyway.
local function Capitalize(s)
    return (s:gsub("^%l", string.upper))
end

-- Our realm without spaces. Never empty: a client that names no realm (WoW Forever may not) gets a stand-in, so
-- every "Name-Realm" key still has its two parts.
local NO_REALM = "Realm"
local function MyRealm()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(realm) ~= "string" or IsSecret(realm) or realm == "" then
        realm = GetRealmName and GetRealmName()
        realm = (type(realm) == "string" and not IsSecret(realm)) and realm:gsub("[%s%-]", "") or ""
    end
    return realm ~= "" and realm or NO_REALM
end

-- "Name" or "Name-Realm" -> "Name-Realm" (realm without spaces, like the game sends it in addon messages)
-- ----- character names -----
-- Two worlds. Classic WoW: a name is one word plus a realm, "Name-Realm". WoW Forever ("regional unique names",
-- RegionalUniqueNamesEnabled()): a character is a first name plus a surname, unique in the region, and there is no
-- realm in a name at all. The game joins the two parts with its surname separator ("Braxigar-Stonehoof"); that full
-- name is what whispers and addon messages use, while the game shows "Braxigar Stonehoof" with a space (Battle.net
-- reports it that way too).

local function IsForever()
    local build = GetBuildInfo and select(4, GetBuildInfo())
    build = tonumber(build) or 0
    return (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) or (build >= 16000 and build < 17000)
end

local regionalCache
local function Regional()
    if regionalCache == nil then
        local ok, on = false, false
        if type(RegionalUniqueNamesEnabled) == "function" then ok, on = pcall(RegionalUniqueNamesEnabled) end
        if ok and not IsSecret(on) and on ~= nil then
            regionalCache = on == true
        else
            return IsForever() -- not answered yet: assume what the client is
        end
    end
    return regionalCache
end

local function SurnameSeparator()
    local consts = Constants and Constants.CharacterNameSeparatorConsts
    local sep = consts and consts.CHARACTERNAME_SURNAME_SEPARATOR
    return (type(sep) == "string" and not IsSecret(sep) and sep ~= "") and sep or "-"
end

local function Trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "))
end

-- First name + surname -> the game's full name ("Braxigar" + "Stonehoof" -> "Braxigar-Stonehoof").
local function JoinSurname(first, surname)
    if not surname or surname == "" then return first end
    if NameUtil and type(NameUtil.GetFullNameWithoutRealm) == "function" then
        local ok, full = pcall(NameUtil.GetFullNameWithoutRealm, first, surname)
        if ok and type(full) == "string" and not IsSecret(full) and full ~= "" and full ~= first then
            return full
        end
    end
    return first .. SurnameSeparator() .. surname
end

-- Any spelling of a character -> the one the game uses for whispers and keys:
-- Forever: "Braxigar Stonehoof" / "Braxigar-Stonehoof" -> "Braxigar-Stonehoof" (a lone first name stays as it is);
-- elsewhere: "Name" / "Name-Realm" -> "Name-Realm" (realm without spaces).
local function FullName(name, surnameOrRealm)
    if type(name) ~= "string" or IsSecret(name) or name == "" then
        return nil
    end
    if surnameOrRealm ~= nil and (type(surnameOrRealm) ~= "string" or IsSecret(surnameOrRealm)) then
        surnameOrRealm = nil
    end
    name = Trim(name)
    if name == "" then return nil end
    if Regional() then
        local first, last = name:match("^(%S+)%s+(%S+)$")
        if not first then first, last = name:match("^([^%s%-]+)%s*%-%s*([^%s%-]+)$") end
        if first then return JoinSurname(first, last) end
        if surnameOrRealm and surnameOrRealm ~= "" then return JoinSurname(name, Trim(surnameOrRealm)) end
        return name
    end
    local short, realm = name:match("^([^%-]-)%s*%-%s*(.+)$")
    short = short and Trim(short) or name
    realm = (realm or surnameOrRealm or ""):gsub("%s", "")
    return short .. "-" .. (realm ~= "" and realm or MyRealm())
end

-- The key every character is stored under: its full name in lower case.
local function CharKey(name, surnameOrRealm)
    local full = FullName(name, surnameOrRealm)
    return full and Lower(full) or nil
end

-- What a whisper is addressed to. Forever: the full name. Elsewhere: just the name on our own realm.
local function WhisperTarget(full)
    if Regional() then return tostring(full) end
    local short, realm = tostring(full):match("^([^%-]+)%-(.+)$")
    if short and Lower(realm) == Lower(MyRealm()) then
        return short
    end
    return full
end

-- A clickable character name for the chat (left click: whisper, right click: the game's menu). `text` is shown as it
-- is; where links cannot be clicked (our pop-ups) it looks like plain text.
local function PlayerLink(full, text)
    return "|Hplayer:" .. WhisperTarget(full) .. "|h" .. text .. "|h"
end

-- How a name is shown: Forever "Braxigar Stonehoof"; elsewhere the name, plus the realm when it is not ours.
local function DisplayName(full)
    full = tostring(full)
    if Regional() then
        local sep = SurnameSeparator()
        local first, last = full:match("^(.-)" .. sep:gsub("%p", "%%%0") .. "(.+)$")
        return first and (first .. " " .. last) or full
    end
    local short, realm = full:match("^([^%-]+)%-(.+)$")
    if short and Lower(realm) == Lower(MyRealm()) then
        return short
    end
    return full
end

-- The name part for matching what is typed (Forever: first name and surname with a space).
local function ShortName(full)
    if Regional() then return DisplayName(full) end
    return (tostring(full):match("^([^%-]+)")) or tostring(full)
end

-- Of two spellings of the same character, keep the longer (it carries the surname).
local function BetterName(old, new)
    if not old then return new end
    if not new then return old end
    return #tostring(new) >= #tostring(old) and new or old
end

-- A unit's full name (Forever: with the surname, from UnitNameUnmodified).
local function UnitFullName(unit)
    if Regional() and type(UnitNameUnmodified) == "function" then
        local ok, name, surname = pcall(UnitNameUnmodified, unit)
        if ok and type(name) == "string" and not IsSecret(name) then
            return FullName(name, surname)
        end
    end
    local name, realm = UnitName(unit)
    return FullName(name, realm)
end

local function MyFullName()
    return UnitFullName("player")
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
local hexCache = setmetatable({}, { __mode = "k" }) -- color table -> "ffrrggbb" (a recolored table gets a new entry)
local function ClassColorHex(class)
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and colors and colors[class] or CLASS_FALLBACK
    local hit = hexCache[c]
    if hit and hit.r == c.r and hit.g == c.g and hit.b == c.b then return hit.hex end
    local hex = string.format("ff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5),
        math.floor(c.b * 255 + 0.5))
    hexCache[c] = { r = c.r, g = c.g, b = c.b, hex = hex }
    return hex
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
-- Errors of this addon are kept in the saved variables (and said once in chat), because the game hides Lua errors by
-- default and WoW Forever cannot be tested anywhere else. ns.Guard(name, fn, ...) runs fn and catches its error.
local errorSaid = false
local function RecordError(where, err)
    local db = ns.db
    local text = tostring(err)
    if db then
        db.errors = type(db.errors) == "table" and db.errors or {}
        table.insert(db.errors, 1, string.format("%s %s: %s", date and date("%H:%M:%S") or "", where, text))
        while #db.errors > 15 do table.remove(db.errors) end
    end
    if MonraErrors and MonraErrors.Report then
        local nl = text:find("\n", 1, true)
        local msg = "PrivateFriendsList (" .. tostring(where) .. "): " .. (nl and text:sub(1, nl - 1) or text)
        local stack = nl and text:sub(nl + 1) or ""
        MonraErrors.Report(msg, stack, true)
        return
    end
    if not errorSaid then
        errorSaid = true
        Print("|cffff5555" .. tostring(where) .. ": " .. text .. "|r")
    end
end

-- WoW runs Lua 5.1: its xpcall takes no arguments for the function, so they travel in a closure.
local function Guard(where, fn, ...)
    local args, n = { ... }, select("#", ...)
    local ok, err = xpcall(function() return fn(unpack(args, 1, n)) end, function(e)
        return tostring(e) .. (debugstack and ("\n" .. (debugstack(2, 1000, 0) or "")) or "")
    end)
    if not ok then RecordError(where, err) end
    return ok
end

-- What the client says about us (written at login; read back from the saved variables when something misbehaves).
local function Diagnose()
    local function v(f, ...)
        if type(f) ~= "function" then return "n/a" end
        local ok, a = pcall(f, ...)
        if not ok then return "error" end
        return IsSecret(a) and "<secret>" or tostring(a)
    end
    ns.db.client = {
        unitName = v(UnitName, "player"), realm = v(GetRealmName), normalizedRealm = v(GetNormalizedRealmName),
        realmID = v(GetRealmID), project = tostring(WOW_PROJECT_ID), foreverProject = tostring(WOW_PROJECT_CAMELOT),
        bnetFriends = v(BNGetNumFriends), version = ns.VERSION, me = tostring(ns.MyFullName()),
        socialUI = tostring(type(_G.SocialUIFrame)), friendsListFrame = tostring(type(_G.FriendsListFrame)),
    }
end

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
        db.me.nick = DisplayName(MyFullName() or "?")
    end
    if type(db.me.note) ~= "string" then db.me.note = "" end
    -- 1.4: by default only logging in / off and switching characters are announced; earlier versions saved AFK, level
    -- and note notices as on by default - turned off once (a later choice in the settings stays)
    if not db.notifyDefaults14 then
        db.notifyDefaults14 = true
        db.afkNotes, db.levelNotes, db.noteNotes = false, false, false
    end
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
ns.WhisperTarget = WhisperTarget
ns.ShortName = ShortName
ns.CharKey = CharKey
ns.BetterName = BetterName
ns.IsForever = IsForever
ns.Regional = Regional
ns.UnitFullName = UnitFullName
ns.MyFullName = MyFullName
ns.DisplayName = DisplayName
ns.PlayerLink = PlayerLink
ns.Print = Print
ns.After = After
ns.Truncate = Truncate
ns.ColorName = ColorName
ns.InitDB = InitDB
ns.Guard = Guard
ns.RecordError = RecordError
ns.Diagnose = Diagnose
ns.ClassName = ClassName
ns.RaceName = RaceName
ns.SetClassIcon = SetClassIcon
