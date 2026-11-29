-- Class, race, level, XP, location, instance, group, guild, item level, professions - and the privacy switches.

local function friends(w, lukOpts)
    local me = w:login("me", "Monra", { class = "MAGE" })
    me:slash("/pfl add Kaelen")
    w:advance(20)
    local luk = w:login("luk", "Kaelen", lukOpts)
    luk:slash("/pfl add Monra")
    w:advance(20)
    return me, luk
end

return {
    { "the details reach the friend", function(w, t)
        local me = friends(w, { class = "ROGUE", level = 42, zone = "Stranglethorn Vale" })
        local luk = w.online["kaelen-testrealm"]
        luk.subzone, luk.xp, luk.guild, luk.ilvl = "Booty Bay", 630, "Nocne Wilki", 37
        luk.prof1, luk.prof1rank = "Alchemia", 150
        luk.instance, luk.groupSize = "party", 3
        luk:fire("PLAYER_GUILD_UPDATE")
        luk:fire("ZONE_CHANGED")
        luk:fire("GROUP_ROSTER_UPDATE")
        w:advance(20)
        local ch = me:row("Kaelen").char
        t.eq(ch.class, "ROGUE")
        t.eq(ch.level, 42)
        t.eq(ch.raceID, 1)
        t.eq(ch.xp, 63)
        local tip = {}
        for _, l in ipairs(me.ns.RowTooltipLines(me:row("Kaelen"))) do tip[#tip + 1] = l[2] or "" end
        t.has(table.concat(tip, "\n"), "(63% XP)", "XP is how much of the level is done")
        t.eq(ch.zone, "Stranglethorn Vale")
        t.eq(ch.subzone, "Booty Bay")
        t.eq(ch.inst, "p")
        t.eq(ch.group, "P3")
        t.eq(ch.guild, "Nocne Wilki")
        t.eq(ch.ilvl, 37)
        t.eq(ch.profs, "Alchemia 150")
        -- and the window shows it
        me.ns.ShowWindow()
        local screen = me:screen()
        t.has(screen, "Łotrzyk")
        t.lacks(screen, "Człowiek", "the row shows the class only; the race is in the tooltip")
        t.lacks(screen, "poz. 42", "the level sits in its own column")
        t.has(screen, "\n42\n")
        t.has(screen, "Stranglethorn Vale - Booty Bay")
        t.has(screen, "Lochy, drużyna 3/5")
    end },

    { "row: class only, level under the status dot, colored tooltip", function(w, t)
        local me = friends(w, { class = "SHAMAN", level = 57, zone = "Mount Hyjal" })
        local luk = w.online["kaelen-testrealm"]
        luk.guild = "Nocne Wilki"
        luk:fire("PLAYER_GUILD_UPDATE")
        w:advance(20)
        me.ns.ShowWindow()
        local r = me:row("Kaelen")
        local line = me.ns.RowCharLine(r, false)
        t.has(line, "Szaman")
        t.lacks(line, "Kaelen", "the same name is not said twice")
        me.ns.SetLabel(r.key, "Ziomek")
        t.has(me.ns.RowCharLine(me:row("Ziomek"), false), "Kaelen", "a different name (label or alt) stays")
        me.ns.SetLabel(r.key, "")
        t.lacks(line, "Człowiek", "no race in the row")
        t.lacks(line, "57", "no level in the row")
        local tip = {}
        for _, l in ipairs(me.ns.RowTooltipLines(r)) do tip[#tip + 1] = l[1] .. " = " .. (l[2] or "") end
        tip = table.concat(tip, "\n")
        t.has(tip, "|cff4dff4d", "status in green")
        t.has(tip, "|cffffd10057|r", "level in gold")
        t.has(tip, "|cff40ff40<Nocne Wilki>|r", "guild in green")
        t.has(tip, "Człowiek", "race in the tooltip")
        t.has(tip, "|cffffe680Mount Hyjal|r", "zone colored")
    end },

    { "privacy switches keep zone, group, guild and gear to yourself", function(w, t)
        local me, luk = friends(w, { zone = "Ironforge" })
        luk.guild, luk.ilvl, luk.groupSize = "Sekret", 50, 2
        local db = luk.env.PrivateFriendsListDB
        db.shareZone, db.shareGroup, db.shareGuild, db.shareGear = false, false, false, false
        luk.ns.BroadcastSoon()
        luk.ns.BroadcastDetailsSoon()
        w:advance(20)
        local ch = me:row("Kaelen").char
        t.eq(ch.zone, nil, "zone")
        t.eq(ch.group, nil, "group")
        t.eq(ch.guild, nil, "guild")
        t.eq(ch.ilvl, nil, "item level")
        t.eq(me:status("Kaelen"), "online", "status is always shared")
        t.eq(ch.level, 60, "level is always shared")
    end },

    { "offline: the last character, its level and when it was seen", function(w, t)
        local me, luk = friends(w, { class = "ROGUE", level = 42, zone = "Duskwood" })
        w:logout(luk)
        w:advance(30)
        me.ns.ShowWindow()
        local screen = me:screen()
        t.has(screen, "Kaelen")
        t.has(screen, "\n42\n", "the level under the status dot")
        t.has(screen, "ostatnio")
        t.has(screen, "Duskwood")
    end },

    { "item level and raid attunements: in the row, in the tooltip, updated on a quest turn-in", function(w, t)
        local me = friends(w, { class = "WARRIOR", level = 60, zone = "Burning Steppes" })
        local luk = w.online["kaelen-testrealm"]
        luk.ilvl = 58
        luk.quests = { [7848] = true, [6602] = true } -- Molten Core, Onyxia (Horde)
        luk:fire("PLAYER_EQUIPMENT_CHANGED")
        w:advance(20)
        local ch = me:row("Kaelen").char
        t.eq(ch.ilvl, 58)
        t.eq(ch.attunes, "MO")
        me.ns.ShowWindow()
        t.has(me:screen(), "ilvl 58", "the item level is in the row")
        local tip = {}
        for _, l in ipairs(me.ns.RowTooltipLines(me:row("Kaelen"))) do tip[#tip + 1] = l[1] .. " = " .. (l[2] or "") end
        tip = table.concat(tip, "\n")
        t.has(tip, "Dostęp do rajdów")
        t.has(tip, "Molten Core")
        t.has(tip, "Onyxia's Lair")
        t.lacks(tip, "Blackwing Lair")
        -- finishing Blackhand's Command sends the details again
        luk.quests[7761] = true
        luk:fire("QUEST_TURNED_IN", 7761)
        w:advance(20)
        t.eq(me:row("Kaelen").char.attunes, "MOB")
        t.has(table.concat((function()
            local o = {}
            for _, l in ipairs(me.ns.RowTooltipLines(me:row("Kaelen"))) do o[#o + 1] = l[2] or "" end
            return o
        end)(), "\n"), "Blackwing Lair")
        -- the row shows one icon per raid
        local icons = 0
        for _, f in ipairs(me.frames) do
            if f._shown and type(f._texture) == "string" and f._texture:find("INV_Misc_Head_Dragon", 1, true) then
                icons = icons + 1
            end
        end
        t.ok(icons >= 2, "Onyxia and BWL icons in the row: " .. icons)
        -- with gear sharing off, nothing is sent
        luk.env.PrivateFriendsListDB.shareGear = false
        luk.ns.BroadcastDetailsSoon()
        w:advance(20)
        t.eq(me:row("Kaelen").char.attunes, nil, "attunements stay private")
        t.eq(me:row("Kaelen").char.ilvl, nil)
    end },

    { "every message fits into 255 bytes even with long texts", function(w, t)
        local me, luk = friends(w, { zone = string.rep("Ż", 60) })
        luk.subzone = string.rep("ą", 60)
        luk.guild = string.rep("G", 60)
        luk.prof1, luk.prof1rank = string.rep("P", 90), 300
        luk.ilvl, luk.quests = 999, { [7848] = true, [6602] = true, [7761] = true, [9121] = true }
        luk:slash("/pfl note " .. string.rep("ł", 100))
        luk:slash("/pfl nick " .. string.rep("N", 40))
        luk:fire("ZONE_CHANGED")
        luk:fire("PLAYER_GUILD_UPDATE")
        w:advance(30)
        t.ok(me:row(string.rep("N", 24)) ~= nil, "nick cut to 24 letters")
        for _, m in ipairs(luk.sent) do
            t.ok(#m.text <= 255, "message too long: " .. #m.text)
        end
    end },
}
