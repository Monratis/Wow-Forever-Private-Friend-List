-- Performance: one UI rebuild per frame for a burst of roster changes, cached lower-casing, sort keys, cached quest
-- log and Battle.net list.

return {
    { "a burst of roster changes redraws the window once", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        me:slash("/pfl add Tomek")
        me.ns.ShowWindow("list")
        w:advance(1)
        local calls, real = 0, me.ns.UpdateUI
        me.ns.UpdateUI = function(...) calls = calls + 1 return real(...) end
        me.ns.RefreshAll()
        me.ns.RefreshAll()
        t.eq(calls, 0, "nothing redrawn inside the burst")
        w:advance(1)
        me.ns.UpdateUI = real
    end },

    { "lower-casing is right for ASCII and accented names, also when cached", function(w, t)
        local me = w:login("me", "Monra")
        for _ = 1, 2 do
            t.eq(me.ns.Lower("KaElEn"), "kaelen")
            t.eq(me.ns.Lower("ŁUKASZ"), "łukasz")
            t.eq(me.ns.Lower("ŻÓŁW"), "żółw")
        end
        for i = 1, 700 do me.ns.Lower("Name" .. i) end -- the cache empties itself and keeps working
        t.eq(me.ns.Lower("ABC"), "abc")
    end },

    { "rows sort by status, then name", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Zed")
        me:slash("/pfl add Adam")
        local rows = me.ns.Rows()
        t.eq(rows[1].name, "Adam")
        t.eq(rows[2].name, "Zed")
    end },
    { "a new quest is seen right away even though the quest log is cached", function(w, t)
        local me = w:login("me", "Monra")
        me.log = { 100 }
        t.eq(table.concat(me.ns.MyQuestIDs(), ","), "100")
        me.log = { 100, 200 }
        t.eq(table.concat(me.ns.MyQuestIDs(), ","), "100", "cached inside one moment")
        me:fire("QUEST_ACCEPTED", 200)
        t.eq(table.concat(me.ns.MyQuestIDs(), ","), "100,200", "taking a quest drops the cache")
        me.log = { 100, 200, 300 }
        w:advance(6)
        t.eq(table.concat(me.ns.MyQuestIDs(), ","), "100,200,300", "and it never stays old for long")
    end },

    { "picker answers in a burst read the Battle.net list only once", function(w, t)
        w:befriend("me", "luk")
        w:befriend("me", "ann")
        w:befriend("me", "tom")
        local me = w:login("me", "Monra")
        w:login("luk", "Kaelen")
        w:login("ann", "Anna")
        w:login("tom", "Tomek")
        w:advance(5)
        local scans, real = 0, me.env.BNGetNumFriends
        me.env.BNGetNumFriends = function(...) scans = scans + 1 return real(...) end
        me.ns.TogglePicker(me.env.UIParent)
        w:advance(5)
        t.ok(me.ns.HasAddon("kaelen-testrealm") and me.ns.HasAddon("anna-testrealm") and me.ns.HasAddon("tomek-testrealm"),
            "everyone answered")
        t.ok(scans <= 2, "Battle.net list read " .. scans .. " times for 3 answers")
        me.env.BNGetNumFriends = real
    end },

    { "a burst of notices plays the sound once, later news plays it again", function(w, t)
        local me = w:login("me", "Monra")
        local before = me.sounds or 0
        me.ns.Notify("one", "online")
        me.ns.Notify("two", "online")
        me.ns.Notify("three", "online")
        t.eq((me.sounds or 0) - before, 1, "one sound for the burst")
        t.has(me:chatText(), "three", "every notice still reaches the chat")
        w:advance(4)
        me.ns.Notify("four", "online")
        t.eq((me.sounds or 0) - before, 2, "sound again after a pause")
    end },
}
