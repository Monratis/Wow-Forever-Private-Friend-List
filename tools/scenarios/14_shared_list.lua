-- The list as other addons see it (Monra UI's social window shows it in a tab of its own).
return {
    { "another addon reads the list, hears changes and opens it", function(w, t)
        local me = w:login("me", "Monra")
        local api = me.env.PrivateFriendsListAPI
        local heard = 0
        api.OnChange(function() heard = heard + 1 end)
        me:slash("/pfl add Kaelen")
        w:advance(1)
        t.eq(#api.Rows(), 1, "one person on the list")
        t.ok(heard > 0, "told about the change")
        api.Show()
        t.ok(me.env.PrivateFriendsListFrame:IsShown(), "opened")
        t.eq(#me.errors, 0, table.concat(me.errors, "\n"))
    end },
}
