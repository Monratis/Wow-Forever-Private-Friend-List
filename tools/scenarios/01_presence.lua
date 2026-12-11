-- Online / offline / status between two friends who have each other on the list.

-- Me (Monra) and Kaelen, already on each other's lists; Kaelen is not logged in yet.
local function pair(w)
    local me = w:login("me", "Monra", { class = "MAGE" })
    me:slash("/pfl add Kaelen")
    w:advance(30)
    w:logout(me)
    local luk = w:login("luk", "Kaelen", { class = "ROGUE", level = 42, zone = "Stranglethorn Vale" })
    luk:slash("/pfl add Monra")
    w:advance(30)
    w:logout(luk)
    me = w:login("me", "Monra", { class = "MAGE" })
    w:advance(30)
    return me
end

return {
    { "a friend logging in is noticed with character, level and zone", function(w, t)
        local me = pair(w)
        t.eq(me:status("Kaelen"), "offline", "before login")
        local luk = w:login("luk", "Kaelen", { class = "ROGUE", level = 42, zone = "Stranglethorn Vale" })
        w:advance(10)
        t.eq(me:status("Kaelen"), "online")
        t.has(me:chatText(), "Kaelen jest online")
        t.has(me:chatText(), "poz. 42")
        t.has(me:chatText(), "Stranglethorn Vale")
        -- and he sees me too (his login check asked me, I answered)
        t.eq(luk:status("Monra"), "online")
        t.eq(me.broker.text, "1/1")
        t.eq(me.minimapButton.icon._desaturated, false, "icon in color when someone is online")
    end },

    { "AFK, DND and back are passed on (when switched on)", function(w, t)
        local me = pair(w)
        me.env.PrivateFriendsListDB.afkNotes = true
        local luk = w:login("luk", "Kaelen")
        w:advance(10)
        luk:setAFK(true)
        w:advance(5)
        t.eq(me:status("Kaelen"), "afk")
        t.has(me:chatText(), "Kaelen jest AFK")
        luk:setAFK(false)
        luk:setDND(true)
        w:advance(5)
        t.eq(me:status("Kaelen"), "dnd")
        luk:setDND(false)
        w:advance(5)
        t.eq(me:status("Kaelen"), "online")
        t.has(me:chatText(), "Kaelen wrócił(a)")
    end },

    { "logging out: offline after the grace time, with a notice", function(w, t)
        local me = pair(w)
        local luk = w:login("luk", "Kaelen")
        w:advance(10)
        w:logout(luk)
        w:advance(5)
        t.eq(me:status("Kaelen"), "online", "still inside the grace time")
        w:advance(15)
        t.eq(me:status("Kaelen"), "offline")
        t.has(me:chatText(), "Kaelen wylogował(a) się")
    end },

    { "a /reload does not announce a logout", function(w, t)
        local me = pair(w)
        local luk = w:login("luk", "Kaelen")
        w:advance(10)
        local before = #me.chat
        w:logout(luk)
        w:login("luk", "Kaelen")
        w:advance(40)
        t.eq(me:status("Kaelen"), "online")
        for i = before + 1, #me.chat do
            t.lacks(me.chat[i], "wylogował", "no logout notice for a reload")
            t.lacks(me.chat[i], "jest online", "no second login notice for a reload")
        end
    end },

    { "a crash (no bye) is found by the heartbeat; the server line is hidden", function(w, t)
        local me = pair(w)
        local luk = w:login("luk", "Kaelen")
        w:advance(10)
        w:logout(luk, true)
        w:advance(130) -- a friend who spoke lately is asked again within two minutes
        t.eq(me:status("Kaelen"), "offline")
        t.has(me:chatText(), "wylogował(a) się")
        t.lacks(me:chatText(), "No player named", "the system line must not reach the chat")
    end },

    { "the TargetOffline send result also means offline", function(w, t)
        local me = pair(w)
        w.offlineResult = true
        local luk = w:login("luk", "Kaelen")
        w:advance(10)
        w:logout(luk, true)
        w:advance(130) -- a friend who spoke lately is asked again within two minutes
        t.eq(me:status("Kaelen"), "offline")
    end },

    { "nobody online at my login: everyone offline, no system spam", function(w, t)
        local me = pair(w)
        me:slash("/pfl add Somebody")
        w:advance(30)
        t.eq(me:status("Kaelen"), "offline")
        t.eq(me:status("Somebody"), "offline")
        t.lacks(me:chatText(), "No player named")
        t.eq(me.broker.text, "0/2")
        t.eq(me.minimapButton.icon._desaturated, true, "grey icon when nobody is online")
    end },

    { "note, level and zone changes", function(w, t)
        local me = pair(w)
        local db = me.env.PrivateFriendsListDB
        db.zoneNotes, db.levelNotes, db.noteNotes = true, true, true
        local luk = w:login("luk", "Kaelen", { level = 42 })
        w:advance(10)
        luk:slash("/pfl note tylko na chwilę")
        luk:levelUp()
        luk:setZone("Booty Bay")
        w:advance(10)
        t.has(me:chatText(), "tylko na chwilę")
        t.has(me:chatText(), "poziom 43")
        t.has(me:chatText(), "Booty Bay")
        t.eq(me:row("Kaelen").note, "tylko na chwilę")
    end },

    { "boss lockdown: answers wait and the friend stays online", function(w, t)
        local me = pair(w)
        local luk = w:login("luk", "Kaelen")
        w:advance(10)
        me.locked = true
        luk:setAFK(true)
        w:advance(70)
        me.locked = false
        w:advance(70)
        t.eq(me:status("Kaelen"), "afk")
    end },


    { "by default only logging in, logging off and switching characters are announced", function(w, t)
        local me = pair(w)
        local luk = w:login("luk", "Kaelen", { level = 42 })
        w:advance(10)
        t.has(me:chatText(), "Kaelen jest online")
        local before = #me.chat
        luk:setAFK(true)
        luk:levelUp()
        luk:setZone("Booty Bay")
        luk:slash("/pfl note brb")
        w:advance(20)
        t.eq(#me.chat, before, "AFK, level, zone and note stay quiet")
        w:logout(luk)
        w:advance(3)
        w:login("luk", "Kaelalt")
        w:advance(10)
        t.has(me:chatText(), "nową postacią", "switching characters is announced")
        w:logout(w.online["kaelalt-testrealm"])
        w:advance(30)
        t.has(me:chatText(), "wylogował", "logging off is announced")
    end },
}
