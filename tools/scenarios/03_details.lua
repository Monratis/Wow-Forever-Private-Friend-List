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
        t.has(screen, "Człowiek")
        t.has(screen, "poz. 42")
        t.has(screen, "Stranglethorn Vale - Booty Bay")
        t.has(screen, "Lochy, drużyna 3/5")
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
        t.has(screen, "poz. 42")
        t.has(screen, "ostatnio")
        t.has(screen, "Duskwood")
    end },

    { "every message fits into 255 bytes even with long texts", function(w, t)
        local me, luk = friends(w, { zone = string.rep("Ż", 60) })
        luk.subzone = string.rep("ą", 60)
        luk.guild = string.rep("G", 60)
        luk.prof1, luk.prof1rank = string.rep("P", 90), 300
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
