-- Fake WoW world for Private Friends List: several accounts / characters run the REAL addon files against a stub of the
-- game. Modelled for real: one shared virtual clock and timers, events, addon whispers between online characters,
-- the server's "No player named ..." line (or the TargetOffline send result) for offline ones, chat filters,
-- account-wide saved variables, AFK/DND flags, zones, levels, the chat lockdown during boss fights.
-- UI frames accept any method (visual only) so the windows can be built and read.
local World = {}
World.__index = World

-- Lua 5.1 (WoW) cannot use a zero byte inside a pattern. The string functions - called directly or as methods
-- ("x"):match(...) through the shared string metatable - refuse such a pattern here too, so it fails in the tests
-- the way it fails in the game.
do
    local checked = {}
    for k, v in pairs(string) do checked[k] = v end
    local plainFind = string.find
    for _, name in ipairs({ "find", "match", "gmatch", "gsub" }) do
        local orig = string[name]
        checked[name] = function(s, pattern, ...)
            if type(pattern) == "string" and plainFind(pattern, "\0", 1, true) then
                error("malformed pattern (a zero byte in a pattern does not work in WoW's Lua 5.1)", 2)
            end
            return orig(s, pattern, ...)
        end
    end
    getmetatable("").__index = checked
    World.string51 = checked
end

local OFFLINE_FMT = "No player named '%s' is currently playing."
local RESULT = { Success = 0, AddonMessageThrottle = 3, AddOnMessageLockdown = 11, TargetOffline = 12 }

local function lower(s) return (s:lower()) end

function World.new(opts)
    opts = opts or {}
    return setmetatable({ now = 0, epoch = 1800000000, seq = 0, timers = {}, online = {}, accounts = {},
        clients = {}, realm = "Testrealm", root = opts.root or ".", offlineResult = false, delivered = {} }, World)
end

function World:schedule(delay, fn, owner, interval)
    self.seq = self.seq + 1
    local t = { at = self.now + delay, fn = fn, seq = self.seq, owner = owner, interval = interval }
    self.timers[#self.timers + 1] = t
    return t
end

function World:advance(seconds)
    local target = self.now + seconds
    while true do
        local best
        for _, t in ipairs(self.timers) do
            if not t.cancelled and t.at <= target and (not best or t.at < best.at or (t.at == best.at and t.seq < best.seq)) then
                best = t
            end
        end
        if not best then break end
        self.now = math.max(self.now, best.at)
        if best.interval then
            self.seq = self.seq + 1
            best.at, best.seq = best.at + best.interval, self.seq
        else
            best.cancelled = true
        end
        local ok, err = pcall(best.fn)
        if not ok then
            local c = best.owner
            if c then c.errors[#c.errors + 1] = tostring(err) else error(err) end
        end
    end
    self.now = target
    local keep = {}
    for _, t in ipairs(self.timers) do if not t.cancelled then keep[#keep + 1] = t end end
    self.timers = keep
end

-- The addon's .toc in the root folder (its name follows the addon's folder name).
function World:tocFile()
    if not self.toc then
        local windows = package.config:sub(1, 1) == "\\"
        local cmd = windows and ('dir /b "' .. self.root:gsub("/", "\\") .. '\\*.toc" 2>nul')
            or ('ls -1 "' .. self.root .. '"')
        for name in io.popen(cmd):lines() do
            if name:match("%.toc$") then self.toc = name end
        end
    end
    return self.toc
end

function World:account(name)
    local a = self.accounts[name]
    if not a then
        a = { name = name, db = nil }
        self.accounts[name] = a
    end
    return a
end

-- ===== one logged-in character =====
local function tolerantFrames(client)
    local Frame = {}
    local function make(kind, name, parent)
        local f = setmetatable({ _kind = kind, _shown = kind ~= "GameTooltip", _scripts = {}, _events = {},
            _text = "", _parent = parent, _alpha = 1 }, Frame)
        if name then client.env[name] = f end
        client.frames[#client.frames + 1] = f
        return f
    end
    Frame.__index = function(_, key)
        local m = rawget(Frame, key)
        if m then return m end
        if type(key) ~= "string" or not key:match("^%u") then return nil end
        return function(self)
            if key:sub(1, 3) == "Get" then return nil end
            if key:sub(1, 2) == "Is" then return false end
            return self
        end
    end
    function Frame:Show() local was = self._shown; self._shown = true
        local h = self._scripts.OnShow; if not was and h then h(self) end end
    function Frame:Hide()
        local was = self._shown
        self._shown = false
        local h = self._scripts.OnHide
        if was and h then h(self) end
    end
    function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
    function Frame:IsShown() return self._shown end
    function Frame:SetText(t)
        self._text = t == nil and "" or tostring(t)
        if self._fontString then self._fontString._text = self._text end
    end
    function Frame:GetText() return self._text end
    function Frame:SetScript(n, fn) self._scripts[n] = fn end
    function Frame:HookScript(n, fn)
        local old = self._scripts[n]
        self._scripts[n] = old and function(...) old(...); fn(...) end or fn
    end
    function Frame:GetParent() return self._parent end
    function Frame:HasFocus() return self._focus == true end
    function Frame:SetFocus()
        self._focus = true
        local h = self._scripts.OnEditFocusGained
        if h then h(self) end
    end
    function Frame:ClearFocus()
        local was = self._focus
        self._focus = false
        local h = self._scripts.OnEditFocusLost
        if was and h then h(self) end
    end
    function Frame:IsVisible()
        local x = self
        while x do
            if not x._shown then return false end
            x = x._parent
        end
        return true
    end
    function Frame:GetScript(n) return self._scripts[n] end
    function Frame:RegisterEvent(ev) self._events[ev] = true end
    function Frame:UnregisterEvent(ev) self._events[ev] = nil end
    function Frame:CreateTexture() return make("Texture", nil, self) end
    function Frame:CreateFontString(_, _, template)
        local f = make("FontString", nil, self)
        f._template = template
        return f
    end

    -- ----- geometry: anchors and sizes are stored the way the game takes them (tools/sim/layout.lua reads them) ----
    function Frame:SetPoint(point, rel, relPoint, x, y)
        if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
        if type(rel) == "string" then rel = client.env[rel] end
        self._pts = self._pts or {}
        self._pts[point] = { rel = rel or self._parent, relPoint = relPoint or point, x = x or 0, y = y or 0 }
        self._ptOrder = self._ptOrder or {}
        self._ptOrder[#self._ptOrder + 1] = point
    end
    function Frame:ClearAllPoints() self._pts, self._ptOrder = nil, nil end
    function Frame:SetAllPoints(rel)
        rel = rel or self._parent
        self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0)
        self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
    end
    function Frame:GetPoint(i)
        local name = self._ptOrder and self._ptOrder[i or 1]
        local p = name and self._pts[name]
        if not p then return "CENTER", nil, "CENTER", 0, 0 end
        return name, p.rel, p.relPoint, p.x, p.y
    end
    function Frame:SetFont(_, size) self._fontSize = size end
    function Frame:SetFontObject(obj) self._template = obj end
    function Frame:SetWordWrap(v) self._wrap = v end
    function Frame:SetFontString(fs) self._fontString = fs end
    function Frame:SetNormalTexture(t) self._texture = t end
    function Frame:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
    function Frame:SetAlpha(a) self._alpha = a end
    function Frame:GetAlpha() return self._alpha end
    function Frame:SetTexture(t) self._texture = t end
    function Frame:SetDesaturated(v) self._desaturated = v end
    function Frame:SetTextColor(r, g, b) self._color = { r, g, b } end
    function Frame:SetWidth(w) self._w = w end
    function Frame:SetHeight(h) self._h = h end
    function Frame:SetSize(w, h) self._w, self._h = w, h end
    function Frame:GetWidth() return self._w or 0 end
    local function Rect(f)
        local Layout = require("layout")
        return Layout.new(client).rect(f)
    end
    function Frame:GetRight() local r = Rect(self); return self._right or (r and r.r) end
    function Frame:GetLeft() local r = Rect(self); return r and r.l end
    function Frame:GetTop() local r = Rect(self); return r and r.t end
    function Frame:GetBottom() local r = Rect(self); return r and r.b end
    function Frame:GetChildren()
        local out = {}
        for _, f in ipairs(client.frames) do
            if f._parent == self and f._kind ~= "Texture" and f._kind ~= "FontString" then out[#out + 1] = f end
        end
        return table.unpack(out)
    end
    function Frame:GetEffectiveScale() return 1 end
    function Frame:GetHeight() return self._h or 0 end
    function Frame:GetStringWidth() return #self._text * 6 end
    function Frame:GetStringHeight()
        local Layout = require("layout")
        local r = Layout.new(client).rect(self)
        return r and (r.t - r.b) or 14
    end
    function Frame:SetChecked(v) self._checked = v end
    function Frame:GetChecked() return self._checked end
    function Frame:SetValue(v) self._value = v end
    function Frame:GetValue() return self._value or 0 end
    function Frame:GetFont() return "Fonts/FRIZQT__.TTF", 12, "" end
    function Frame:Click(button) local h = self._scripts.OnClick; if h then h(self, button or "LeftButton") end end
    client.makeFrame = make
end

function World:login(accountName, charName, opts)
    opts = opts or {}
    local world = self
    local account = self:account(accountName)
    if account.db == nil and not opts.fresh then
        -- the older scenarios read Polish texts: their accounts start as if Polish had been picked in the settings
        account.db = { lang = "plPL", langPicked = true }
    end
    local client = { name = charName, realm = opts.realm or self.realm, class = opts.class or "WARRIOR",
        level = opts.level or 60, version = opts.version, zone = opts.zone or "Orgrimmar", afk = false, dnd = false, locked = false,
        frames = {}, errors = {}, chat = {}, sent = {}, filters = {}, account = account, world = self }
    setmetatable(client, World.clientMeta)
    -- WoW Forever (world.regional): a character is "First-Surname", unique, no realm; the server finds it only by
    -- that full name. Elsewhere: "Name-Realm".
    client.surname = opts.surname
    if self.regional then
        client.full = opts.surname and (charName .. "-" .. opts.surname) or charName
        client.key = lower(client.full)
    else
        client.full = charName .. "-" .. client.realm
        client.key = lower(client.full)
    end
    local env = {}
    client.env = env
    tolerantFrames(client)
    for _, k in ipairs({ "type", "pcall", "xpcall", "ipairs", "pairs", "next", "select", "tostring", "tonumber",
        "string", "table", "math", "error", "assert", "setmetatable", "getmetatable", "rawget", "rawset", "unpack" }) do
        env[k] = _G[k]
    end
    env._G = env
    -- WoW's Lua 5.1, where it differs from the Lua 5.4 running the simulator:
    env.xpcall = function(f, handler) return xpcall(f, handler) end -- no arguments for f
    env.unpack = table.unpack
    env.string = World.string51
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    setmetatable(env, { __index = function() return nil end })

    env.GetTime = function() return world.now end
    env.time = function() return world.epoch + math.floor(world.now) end
    env.C_Timer = {
        After = function(d, fn) world:schedule(d, fn, client) end,
        NewTicker = function(d, fn)
            local t = world:schedule(d, fn, client, d)
            return { Cancel = function() t.cancelled = true end }
        end,
    }
    env.issecretvalue = function(v) return v == "<secret>" end -- the simulator's stand-in for a secret value
    env.GetRealmID = function() return 7 end
    env.UIParent = client.makeFrame("Frame", "UIParent")
    env.CreateFrame = function(kind, name, parent) return client.makeFrame(kind, name, parent) end
    env.GameTooltip = client.makeFrame("GameTooltip", "GameTooltip")
    env.UISpecialFrames = {}
    env.SOUNDKIT = { UI_BNET_TOAST = 18019 }
    env.PlaySound = function() client.sounds = (client.sounds or 0) + 1 end
    env.IsShiftKeyDown = function() return client.shift == true end
    env.IsControlKeyDown = function() return client.ctrl == true end
    env.GetLocale = function() return client.locale or "enUS" end
    env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
    env.ERR_CHAT_PLAYER_NOT_FOUND_S = OFFLINE_FMT
    env.Enum = { SendAddonMessageResult = RESULT }
    env.SlashCmdList = {}
    for k, v in pairs(world.globals or {}) do env[k] = v end -- a scenario's stand-ins for other addons
    env.ChatFrame_SendTell = function(name) client.tellTarget = name end
    -- the chat box hook for addons (fired right before a typed message is sent) and the reply-target list
    client.callbacks = {}
    env.EventRegistry = { RegisterCallback = function(_, event, fn, owner)
        client.callbacks[event] = client.callbacks[event] or {}
        table.insert(client.callbacks[event], { fn = fn, owner = owner })
    end }
    client.lastTells = {} -- newest first, like the game's chatEditLastTell (cleared on every login)
    env.ChatFrameUtil = {
        SetLastTellTarget = function(target, chatType)
            for i = #client.lastTells, 1, -1 do
                if client.lastTells[i]:lower() == target:lower() then table.remove(client.lastTells, i) end
            end
            table.insert(client.lastTells, 1, target)
        end,
        GetLastTellTarget = function() return client.lastTells[1], client.lastTells[1] and "WHISPER" end,
    }
    env.C_PartyInfo = { InviteUnit = function(name) client.invited = name end }

    -- Battle.net friends = other accounts (World:befriend); an account that appears offline shows as offline
    local function bnetList()
        local out = {}
        for _, other in ipairs(account.friends or {}) do out[#out + 1] = world:account(other) end
        return out
    end
    env.BNGetNumFriends = function() return #bnetList() end
    env.BNET_CLIENT_WOW = "WoW"
    env.C_BattleNet = {
        GetFriendAccountInfo = function(i)
            local a = bnetList()[i]
            if not a then return nil end
            local info = { accountName = a.name }
            if a.noGameAccounts then info.gameAccountInfo = env.C_BattleNet.GameInfo(a) end
            return info
        end,
        GetFriendNumGameAccounts = function(i)
            local a = bnetList()[i]
            return (a and a.noGameAccounts) and 0 or 1
        end,
        GetFriendGameAccountInfo = function(i) return env.C_BattleNet.GameInfo(bnetList()[i]) end,
        -- one friend's game account the way the client reports it (WoW Forever: an internal realm name)
        GameInfo = function(a)
            local c = a and world:onlineChar(a)
            if not c or a.appearOffline then return { isOnline = false, clientProgram = "BSAp" } end
            local surname = a.surname or c.surname
            local shown = surname and (c.name .. " " .. surname) or c.name -- Forever: shown with a space
            return { isOnline = true, clientProgram = "WoW", characterName = a.secretName and "<secret>" or shown,
                realmName = a.internalRealm or c.realm, realmID = 7, wowProjectID = a.project or 99 }
        end,
    }
    -- the character friend list: opts.charFriends = { { name =, connected = }, ... }
    local charFriends = opts.charFriends or {}
    env.C_FriendList = {
        GetNumFriends = function() return #charFriends end,
        GetFriendInfoByIndex = function(i) return charFriends[i] end,
    }
    -- the guild: opts.guild = { { name =, online =, class = }, ... }
    local guild = opts.guild
    env.IsInGuild = function() return guild ~= nil end
    env.GetNumGuildMembers = function() return guild and #guild or 0 end
    env.GetGuildRosterInfo = function(i)
        local m = guild and guild[i]
        if not m then return nil end
        return m.name, "Member", 1, 60, m.class, "Orgrimmar", "", "", m.online, 0, m.class
    end
    env.WOW_PROJECT_ID = 99
    client.popups = {}
    env.StaticPopupDialogs = {}
    env.StaticPopup_Show = function(which, text)
        local d = { which = which, text = text }
        client.popups[#client.popups + 1] = d
        return d
    end

    -- Monra - Libraries' question boxes: the same stand-in
    env.MonraPopup = { Dialogs = env.StaticPopupDialogs, Show = function(...) return env.StaticPopup_Show(...) end }

    env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) client.chat[#client.chat + 1] = text end }
    env.ChatFrame_AddMessageEventFilter = function(ev, fn)
        client.filters[ev] = client.filters[ev] or {}
        table.insert(client.filters[ev], fn)
    end

    env.UnitName = function(u) if u == "player" then return client.name end end -- Forever too: the first name only
    if self.regional then
        env.RegionalUniqueNamesEnabled = function() return true end
        env.UnitNameUnmodified = function(u) if u == "player" then return client.name, client.surname end end
        env.GetNormalizedRealmName = function() return nil end
        env.GetRealmName = function() return "" end
        env.WOW_PROJECT_CAMELOT, env.WOW_PROJECT_ID = 18, 18
    end
    env.UnitClass = function(u) if u == "player" then return client.class, client.class end end
    env.UnitLevel = function(u) if u == "player" then return client.level end end
    env.UnitIsAFK = function(u) return u == "player" and client.afk end
    env.UnitIsDND = function(u) return u == "player" and client.dnd end
    env.GetRealZoneText = function() return client.zone end
    env.GetSubZoneText = function() return client.subzone or "" end
    env.UnitXP = function() return client.xp or 0 end
    env.UnitXPMax = function() return 1000 end
    env.UnitIsDeadOrGhost = function() return client.dead == true end
    env.UnitRace = function() return "Human", "Human", client.raceID or 1 end
    env.GetGuildInfo = function() return client.guild end
    env.GetAverageItemLevel = function() return client.ilvl or 0, client.ilvl or 0 end
    env.C_QuestLog = {
        IsQuestFlaggedCompleted = function(id) return client.quests ~= nil and client.quests[id] == true end,
        GetNumQuestLogEntries = function() return #(client.log or {}) end,
        GetInfo = function(i) return { questID = client.log[i], isHeader = false } end,
        GetTitleForQuestID = function(id) return "Quest " .. id end,
    }
    env.GetProfessions = function() return client.prof1 and 1 or nil end
    env.GetProfessionInfo = function() return client.prof1, 0, client.prof1rank end
    env.IsInInstance = function() return client.instance ~= nil, client.instance or "none" end
    env.IsInGroup = function() return (client.groupSize or 0) > 0 end
    env.IsInRaid = function() return false end
    env.GetNumGroupMembers = function() return client.groupSize or 0 end
    env.GetMaxPlayerLevel = function() return 60 end
    env.LOCALIZED_CLASS_NAMES_MALE = { ROGUE = "Łotrzyk", WARRIOR = "Wojownik", MAGE = "Mag", PRIEST = "Kapłan",
        SHAMAN = "Szaman" }
    env.CLASS_ICON_TCOORDS = setmetatable({}, { __index = function() return { 0, 1, 0, 1 } end })
    env.C_CreatureInfo = { GetRaceInfo = function(id) return { raceName = id == 1 and "Człowiek" or "Ork" } end }
    env.HideUIPanel = function() end
    env.GetNormalizedRealmName = function() return client.realm end
    env.GetRealmName = function() return client.realm end

    -- LibDataBroker / LibDBIcon stand-ins (the real libraries are only load-tested)
    local broker = {}
    client.broker = broker
    local button = { icon = client.makeFrame("Texture") }
    env.LibStub = function(name)
        if name == "LibDataBroker-1.1" then
            return { NewDataObject = function(_, _, obj) for k, v in pairs(obj) do broker[k] = v end return broker end }
        elseif name == "LibDBIcon-1.0" then
            return { Register = function() end, GetMinimapButton = function() return button end,
                Show = function() client.minimapShown = true end, Hide = function() client.minimapShown = false end }
        end
    end
    client.minimapButton = button

    env.C_AddOns = { GetAddOnMetadata = function(_, field)
        if field == "Version" then return client.version or world.tocVersion end
    end }

    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return true end,
        InChatMessagingLockdown = function() return client.locked end,
        SendAddonMessage = function(prefix, text, channel, target)
            return world:sendAddon(client, prefix, text, channel, target)
        end,
    }

    -- Monra Addons (MonraLibraries): remembers what was asked to open and how to fill our pages
    env.MonraHub = {
        OpenAt = function(_, folder) client.hubOpened = folder end,
        Register = function(_, _, build) client.hubBuild = build end,
    }

    if opts.setup then opts.setup(env, client) end -- a test can add globals (e.g. a fake ElvUI) before loading

    -- load the addon (.toc order, libraries skipped)
    local ns = {}
    client.ns = ns
    if not world.tocVersion then
        for line in io.lines(self.root .. "/" .. world:tocFile()) do
            world.tocVersion = world.tocVersion or line:match("^## Version:%s*(%S+)")
        end
    end
    for line in io.lines(self.root .. "/" .. world:tocFile()) do
        local f = line:match("^(%S+%.lua)%s*$")
        if f and not f:find("/libs/", 1, true) then
            local chunk, err = loadfile(self.root .. "/" .. f, "t", env)
            if not chunk then error(err) end
            chunk("PrivateFriendsList", ns)
        end
    end
    env.PrivateFriendsListDB = account.db
    self.clients[#self.clients + 1] = client
    self.online[client.key] = client
    client:fire("ADDON_LOADED", "PrivateFriendsList")
    client:fire("PLAYER_LOGIN")
    account.db = env.PrivateFriendsListDB
    return client
end

local Client = {}
function Client.fire(client, event, ...)
    for _, f in ipairs(client.frames) do
        if f._events[event] and f._scripts.OnEvent then
            local ok, err = pcall(f._scripts.OnEvent, f, event, ...)
            if not ok then client.errors[#client.errors + 1] = event .. ": " .. tostring(err) end
        end
    end
end
function Client.slash(client, text)
    local cmd, rest = text:match("^(/%S+)%s*(.*)$")
    for key, fn in pairs(client.env.SlashCmdList) do
        for i = 1, 3 do
            if client.env["SLASH_" .. key .. i] == cmd then fn(rest); return true end
        end
    end
    error("unknown slash command " .. text)
end
-- The player types into an edit box (the game calls OnTextChanged with userInput = true).
function Client.type(client, box, text)
    if not box:HasFocus() then box:SetFocus() end
    box:SetText(text)
    local h = box:GetScript("OnTextChanged")
    if h then h(box, true) end
end
-- The player sends a whisper from the chat box: to a name, or "/r" (the newest reply target). The addon's pre-send
-- hook runs first and may change the target; the server delivers it to an online character or answers "No player
-- named ...". Returns the name the whisper finally went to.
function Client.whisper(client, target, text)
    if target == "/r" then target = client.lastTells[1] end
    assert(target, "nobody to reply to")
    local box = { chatType = "WHISPER", tellTarget = target }
    function box:GetChatType() return self.chatType end
    function box:GetTellTarget() return self.tellTarget end
    function box:SetTellTarget(t) self.tellTarget = t end
    for _, cb in ipairs(client.callbacks["ChatFrame.OnEditBoxPreSendText"] or {}) do cb.fn(cb.owner, box) end
    local to = box.tellTarget
    client.env.ChatFrameUtil.SetLastTellTarget(to, "WHISPER")
    local world = client.world
    local other = world.online[lower(to)]
    if not other and not world.regional and not to:find("-", 1, true) then
        other = world.online[lower(to .. "-" .. client.realm)] -- a name on our own realm
    end
    if not other and world.regional then
        for key, c in pairs(world.online) do
            if not to:find("-", 1, true) and key:match("^([^%-]+)") == lower(to) then other = c end
        end
    end
    client.whispers = client.whispers or {}
    client.whispers[#client.whispers + 1] = { to = to, text = text, delivered = other ~= nil }
    if other then
        client:fire("CHAT_MSG_WHISPER_INFORM", text, other.full)
        other.env.ChatFrameUtil.SetLastTellTarget(client.full, "WHISPER")
        other:fire("CHAT_MSG_WHISPER", text, client.full)
    else
        client:fire("CHAT_MSG_SYSTEM", OFFLINE_FMT:format(to))
    end
    return to, other ~= nil
end
-- What the chat shows: links reduced to their visible text (client.chat keeps the raw lines).
function Client.chatText(client) return (table.concat(client.chat, "\n"):gsub("|H.-|h(.-)|h", "%1")) end
-- All text of the addon's frames that are visible on screen right now (a frame and all its parents shown).
function Client.screen(client)
    local out = {}
    for _, f in ipairs(client.frames) do
        local visible, x = true, f
        while x do
            if not x._shown then visible = false break end
            x = x._parent
        end
        if visible and f._text ~= "" then out[#out + 1] = f._text end
    end
    return table.concat(out, "\n")
end
function Client.setAFK(client, v) client.afk = v; client:fire("PLAYER_FLAGS_CHANGED", "player") end
function Client.setDND(client, v) client.dnd = v; client:fire("PLAYER_FLAGS_CHANGED", "player") end
function Client.setZone(client, z) client.zone = z; client:fire("ZONE_CHANGED_NEW_AREA") end
function Client.levelUp(client) client.level = client.level + 1; client:fire("PLAYER_LEVEL_UP", client.level) end
-- the row the window / tooltip would show for a person (by display name)
function Client.row(client, name)
    for _, r in ipairs(client.ns.Rows()) do
        if r.name == name then return r end
    end
    return nil
end
function Client.status(client, name)
    local r = client:row(name)
    return r and r.status or "missing"
end
World.clientMeta = { __index = Client }

function World:onlineChar(account)
    for _, c in pairs(self.online) do
        if c.account == account then return c end
    end
    return nil
end

-- Both accounts see each other on their Battle.net friend list.
function World:befriend(a, b)
    local A, B = self:account(a), self:account(b)
    A.friends = A.friends or {}
    B.friends = B.friends or {}
    table.insert(A.friends, b)
    table.insert(B.friends, a)
end

-- Clicks a button of the oldest open invitation pop-up ("accept" or "ignore").
function World.answerPopup(client, choice)
    local d = table.remove(client.popups, 1)
    assert(d, "no pop-up open")
    local def = client.env.MonraPopup.Dialogs[d.which]
    if choice == "accept" then def.OnAccept(d, d.data) else def.OnCancel(d, d.data) end
    def.OnHide(d)
    return d
end

-- Logging out: PLAYER_LOGOUT (the addon may still send), then the character is gone. crash = no PLAYER_LOGOUT.
function World:logout(client, crash)
    if not crash then
        client:fire("PLAYER_LOGOUT")
    end
    client.account.db = client.env.PrivateFriendsListDB
    self.online[client.key] = nil
    client.gone = true
    for _, t in ipairs(self.timers) do
        if t.owner == client then t.cancelled = true end
    end
end

function World:sendAddon(from, prefix, text, channel, target)
    if from.gone then return RESULT.Success end
    if from.locked then return RESULT.AddOnMessageLockdown end
    -- the game's per-prefix throttle: a burst of 10, then one message a second
    local bucket = from.bucket or { tokens = 10, at = self.now }
    from.bucket = bucket
    bucket.tokens = math.min(10, bucket.tokens + (self.now - bucket.at))
    bucket.at = self.now
    if bucket.tokens < 1 then
        from.throttled = (from.throttled or 0) + 1
        return RESULT.AddonMessageThrottle
    end
    bucket.tokens = bucket.tokens - 1
    assert(channel == "WHISPER", "only whispers expected, got " .. tostring(channel))
    assert(#text <= 255, "addon message longer than 255 bytes")
    from.sent[#from.sent + 1] = { prefix = prefix, text = text, target = target, t = self.now }
    local key
    if self.regional then
        key = lower(target) -- only the exact "First-Surname" reaches anyone
    else
        key = lower(target:find("-", 1, true) and target or (target .. "-" .. from.realm))
    end
    local to = self.online[key]
    if to then
        self:schedule(0.2, function()
            if to.gone or to.locked then return end -- in a boss fight the addon only sees secret values
            self.delivered[#self.delivered + 1] = { from = from.name, to = to.name, text = text }
            to:fire("CHAT_MSG_ADDON", prefix, text, "WHISPER", from.full)
        end, to)
        return RESULT.Success
    end
    if self.offlineResult then
        return RESULT.TargetOffline
    end
    self:schedule(0.1, function()
        local msg = OFFLINE_FMT:format(target)
        local hidden = false
        for _, fn in ipairs(from.filters.CHAT_MSG_SYSTEM or {}) do
            if fn(nil, "CHAT_MSG_SYSTEM", msg) then hidden = true end
        end
        if not hidden then from.chat[#from.chat + 1] = "[system] " .. msg end
        from:fire("CHAT_MSG_SYSTEM", msg)
    end, from)
    return RESULT.Success
end

return World
