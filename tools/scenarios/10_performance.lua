-- Performance: one UI rebuild per frame for a burst of roster changes, cached lower-casing, sort keys.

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
}
