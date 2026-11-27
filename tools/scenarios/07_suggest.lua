-- Name suggestions in the add box and picking people from the Blizzard friend list.

local function box(c)
    c.ns.ShowWindow("list")
    return c.env.PrivateFriendsListFrame.addBox
end

local function shown(c)
    local out = {}
    for _, f in ipairs(c.frames) do
        if f._kind == "Button" and f.c and f._shown and f._parent and f._parent._shown then out[#out + 1] = f.c.full end
    end
    return table.concat(out, ",")
end

return {
    { "typing suggests Battle.net friends, Tab adds the first one", function(w, t)
        w:befriend("me", "kael")
        w:account("kael").project = 99
        local me = w:login("me", "Monra")
        w:login("kael", "Kaelen")
        local b = box(me)
        me:type(b, "ka")
        t.has(shown(me), "Kaelen-Testrealm")
        b:GetScript("OnTabPressed")(b)
        t.eq(me:status("Kaelen"), "unknown", "added")
        t.eq(b:GetText(), "", "box cleared")
    end },

    { "an empty box lists everyone it knows, friends from another WoW game are left out", function(w, t)
        w:befriend("me", "kael")
        w:befriend("me", "retail")
        w:account("retail").project = 1
        local me = w:login("me", "Monra", { charFriends = { { name = "Offy", connected = false } },
            guild = { { name = "Gildek-Testrealm", online = true, class = "PRIEST" } } })
        w:login("kael", "Kaelen")
        w:login("retail", "Retailguy")
        local b = box(me)
        b:SetFocus()
        local list = shown(me)
        t.has(list, "Kaelen-Testrealm")
        t.has(list, "Offy-Testrealm")
        t.has(list, "Gildek-Testrealm")
        t.lacks(list, "Retailguy", "retail friend")
    end },

    { "Enter keeps what was typed unless a suggestion was picked with the arrows", function(w, t)
        w:befriend("me", "Someone")
        local me = w:login("me", "Monra")
        w:login("Someone", "Kaelen")
        local b = box(me)
        me:type(b, "Kael")
        b:GetScript("OnEnterPressed")(b)
        t.eq(me:status("Kael"), "unknown", "the typed name, not a guess")
        t.eq(me:status("Kaelen"), "missing")
        me:type(b, "Kae")
        b:GetScript("OnArrowPressed")(b, "DOWN")
        b:GetScript("OnEnterPressed")(b)
        t.eq(me:status("Kaelen"), "unknown", "picked with the arrows")
    end },

    { "a Battle.net name finds that friend's character", function(w, t)
        w:befriend("me", "Kasia")
        local me = w:login("me", "Monra")
        w:login("Kasia", "Mrozna")
        me:slash("/pfl add kasia")
        t.eq(me:status("Mrozna"), "unknown")
    end },

    { "people whispered recently are suggested, even after a relog", function(w, t)
        local me = w:login("me", "Monra")
        me:fire("CHAT_MSG_WHISPER", "hej", "Szeptek-Testrealm")
        w:logout(me)
        me = w:login("me", "Monra")
        local b = box(me)
        me:type(b, "sze")
        t.has(shown(me), "Szeptek-Testrealm")
    end },

    { "an invitation to someone offline goes out again when they come online", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        w:advance(20)
        local kael = w:login("kael", "Kaelen")
        w:advance(1900) -- past the 30 min retry, inside a slow check
        t.ok(#kael.popups >= 1, "invitation arrived later")
        w.answerPopup(kael, "accept")
        w:advance(30)
        t.eq(me:status("Kaelen"), "online")
        t.eq(me.env.PrivateFriendsListDB.people["kaelen-testrealm"].invitePending, nil, "no more invitations")
    end },

    { "WoW Forever: internal realm names, a secret field and gameAccountInfo-only friends", function(w, t)
        for _, n in ipairs({ "a1", "a2", "a3", "a4" }) do w:befriend("me", n) end
        w:account("a1").internalRealm = "CAMWOWUS2Realm10RPPvP"
        w:account("a2").secretName = true
        w:account("a3").noGameAccounts = true
        local me = w:login("me", "Monra")
        w:login("a1", "Kaelen")
        w:login("a2", "Hidden")
        w:login("a3", "Onlyinfo")
        w:login("a4", "Normal")
        local list = me.ns.BlizzardFriends()
        local names = {}
        for _, f in ipairs(list) do names[#names + 1] = f.full end
        local all = table.concat(names, ",")
        t.has(all, "Kaelen-Testrealm", "internal realm name means our realm")
        t.lacks(all, "CAMWOW")
        t.has(all, "Onlyinfo-Testrealm", "read from gameAccountInfo")
        t.has(all, "Normal-Testrealm")
        t.lacks(all, "secret")
        local scan = me.ns.LastFriendScan()
        t.eq(scan.total, 4)
        t.eq(scan.added, 3)
        me:slash("/pfl test")
        t.has(me:chatText(), "Battle.net: 4 znajomych, 4 online, 4 w WoW, 3 w tej grze")
    end },

    { "WoW Forever: friends report project 18 while the client says 1 (retail engine)", function(w, t)
        w:befriend("me", "forever")
        w:befriend("me", "retail")
        w:account("forever").project = 18
        w:account("retail").project = 1
        local me = w:login("me", "Monra", { setup = function(env) env.WOW_PROJECT_ID = 1 end })
        w:account("forever").surname = "Stonehoof"
        w:login("forever", "Braxigar")
        w:login("retail", "Retailguy")
        local all = {}
        for _, f in ipairs(me.ns.BlizzardFriends()) do all[#all + 1] = f.full end
        all = table.concat(all, ",")
        t.has(all, "Braxigar Stonehoof-Testrealm", "Forever friend found, with the surname")
        t.ok(me.env.PrivateFriendsListDB.lastFriendScan.raw[1] ~= nil, "raw scan kept for diagnosis")
        t.lacks(all, "Retailguy", "retail friend left out")
    end },

}
