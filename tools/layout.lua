-- Layout check: opens every window of the addon in every language on a simulated 1920x1080 screen and reports what
-- a player would see as broken - cut texts, things outside their window, texts on top of each other. Also writes
-- dist/layout/<language>-<window>.json for tools/render_layout.py (pictures to look at).
-- Run from the addon folder: lua tools/layout.lua [language]
package.path = "tools/sim/?.lua;" .. package.path
local World = require("world")
local Layout = require("layout")

local LANGS = { "enUS", "plPL", "deDE", "frFR", "esES", "ruRU" }
local only = arg and arg[1]

-- ----- tiny JSON writer -----
local function json(v)
    local t = type(v)
    if t == "table" then
        if #v > 0 or next(v) == nil then
            local parts = {}
            for _, x in ipairs(v) do parts[#parts + 1] = json(x) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = json(tostring(k)) .. ":" .. json(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then
        return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    elseif t == "number" then
        return string.format("%.1f", v)
    end
    return tostring(v)
end

local windows -- frame -> name, filled per state

local function findFrame(c, test)
    for _, f in ipairs(c.frames) do
        if test(f) then return f end
    end
end

-- A client with a realistic list: three friends online with full details, two offline.
local function withPeople(w, lang)
    w:account("me").db = { lang = lang, langPicked = true, hintSeen = true }
    local me = w:login("me", "Monra", { class = "MAGE" })
    local ns = me.ns
    local people = {
        { "Kaelen", "ROGUE", 1, 42, 63, "Stranglethorn Vale", "Booty Bay", "p", "P3", "Nocne Wilki", 37,
            "Alchemy 150, Herbalism 175", "only for a moment", "", "" },
        { "Mrozna", "MAGE", 7, 60, nil, "Ironforge", "The Commons", nil, nil, nil, 61, nil, "", "A", "MOBN" },
        { "Grubytom", "WARRIOR", 3, 57, 12, "Blackrock Mountain", nil, "r", "R32", "Ostatni Bastion", 55, nil, "", "D", "MO" },
    }
    for _, p in ipairs(people) do
        ns.AddByName(p[1])
        local full = p[1] .. "-Testrealm"
        ns.OnState(full, { id = "id" .. p[1], nick = p[1], class = p[2], level = p[4], xp = p[5], flags = p[14],
            zone = p[6], subzone = p[7], inst = p[8], group = p[9] })
        ns.OnDetails(full, { id = "id" .. p[1], class = p[2], raceID = p[3], guild = p[10], ilvl = p[11],
            profs = p[12], note = p[13], attunes = p[15] })
    end
    for _, name in ipairs({ "Leafy", "Holymike" }) do
        ns.AddByName(name)
        ns.MarkOffline(name:lower() .. "-testrealm")
    end
    me.chat = {}
    return me
end

local STATES = {
    { "list", function(w, lang)
        local me = withPeople(w, lang)
        me.ns.ShowWindow("list")
        return me
    end },
    { "settings", function(w, lang)
        local me = withPeople(w, lang)
        me.ns.ShowWindow("settings")
        return me
    end },
    { "menu", function(w, lang)
        local me = withPeople(w, lang)
        me.ns.ShowWindow("list")
        local row = findFrame(me, function(f) return f._kind == "Button" and f.data and f._shown end)
        row:GetScript("OnClick")(row, "RightButton")
        return me
    end },
    { "picker", function(w, lang)
        for _, n in ipairs({ "acc1", "acc2", "acc3" }) do w:befriend("me", n) end
        local me = withPeople(w, lang)
        w:login("acc1", "Shadowbart")
        w:login("acc2", "Zielonooka")
        w:login("acc3", "Bardzodlugieimie")
        me.ns.ShowWindow("list")
        me.ns.TogglePicker(me.env.PrivateFriendsListFrame)
        w:advance(3)
        return me
    end },
    { "suggest", function(w, lang)
        for _, n in ipairs({ "acc1", "acc2" }) do w:befriend("me", n) end
        local me = withPeople(w, lang)
        w:login("acc1", "Shadowbart")
        w:login("acc2", "Zielonooka")
        me.ns.ShowWindow("list")
        me.env.PrivateFriendsListFrame.addBox:SetFocus()
        return me
    end },
    { "toasts", function(w, lang)
        local me = withPeople(w, lang)
        local L = me.ns.L
        me.ns.Notify(L("n_online", "Kaelen", "Kaelen (" .. L("lv", 42) .. ") - Stranglethorn Vale"), "online")
        me.ns.Notify(L("n_dnd", "Grubytom"), "dnd")
        me.ns.Notify(L("n_switch", "Mrozna", "Mroznaalt (" .. L("lv", 12) .. ")"), "online")
        me.ns.Notify(L("n_offline", "Holymike"), "offline")
        return me
    end },
    { "invite", function(w, lang)
        local me = withPeople(w, lang)
        local other = w:login("x", "Zaproszony")
        other.ns.SendHeader("Monra", "I")
        w:advance(3)
        return me
    end },
}

local total = 0
os.execute(package.config:sub(1, 1) == "\\" and 'mkdir dist\\layout 2>nul' or 'mkdir -p dist/layout')
for _, lang in ipairs(LANGS) do
    if not only or only == lang then
        for _, st in ipairs(STATES) do
            local w = World.new({ root = "." })
            local me = st[2](w, lang)
            local env = me.env
            windows = {}
            windows[env.PrivateFriendsListFrame] = "window"
            if env.PrivateFriendsListPicker then windows[env.PrivateFriendsListPicker] = "picker" end
            local menu = findFrame(me, function(f) return f.remove and f.label and f.notify end)
            if menu then windows[menu] = "menu" end
            local sug = findFrame(me, function(f) return f.rows and f.hint and f.matches ~= nil end)
            if sug then windows[sug] = "suggest" end
            for _, f in ipairs(me.frames) do
                if f._parent == env.PrivateFriendsListToasts and f.text then windows[f] = "toast" end
            end
            local L = Layout.new(me)
            local problems = Layout.check(L, windows)
            for _, p in ipairs(problems) do
                print(string.format("%s %s: %s", lang, st[1], p))
                total = total + 1
            end
            local items = Layout.dump(L, windows)
            if st[1] == "invite" and me.popups[1] then
                items[#items + 1] = { kind = "Popup", text = me.popups[1].text, win = "popup" }
            end
            local fh = io.open(string.format("dist/layout/%s-%s.json", lang, st[1]), "w")
            fh:write(json(items))
            fh:close()
            for _, c in ipairs(w.clients) do
                local db = c.env.PrivateFriendsListDB
                for _, e in ipairs(db and db.errors or {}) do
                    print(lang .. " " .. st[1] .. ": addon error (caught): " .. e)
                    total = total + 1
                end
                for _, e in ipairs(c.errors) do
                    print(lang .. " " .. st[1] .. ": addon error: " .. e)
                    total = total + 1
                end
            end
        end
    end
end
print(string.format("layout check: %d problem(s)", total))
os.exit(total == 0 and 0 or 1)
