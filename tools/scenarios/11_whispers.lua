-- Conversations that survive switching characters: whispers to a friend's old character go to the one they play
-- now, and after we switch characters /r still answers the friend we were talking to.

local function friends(w)
    local me = w:login("me", "Monra", { class = "MAGE" })
    me:slash("/pfl add Kaelen")
    w:advance(20)
    local luk = w:login("luk", "Kaelen", { class = "ROGUE", level = 42 })
    luk:slash("/pfl add Monra")
    w:advance(20)
    return me, luk
end

-- The friend leaves Kaelen and logs in on an alt that we learn belongs to them.
local function switchToAlt(w, luk)
    w:logout(luk)
    w:advance(5)
    local alt = w:login("luk", "Kaelalt", { class = "PRIEST", level = 15 })
    w:advance(20)
    return alt
end

return {
    { "a whisper to a friend's old character goes to the one they play now", function(w, t)
        local me, luk = friends(w)
        t.eq(me:whisper("Kaelen", "hi"), "Kaelen", "same character: left alone")
        local alt = switchToAlt(w, luk)
        t.has(me:row("Kaelen").char.name, "Kaelalt")
        local to, delivered = me:whisper("Kaelen", "still there?")
        t.eq(to, "Kaelalt")
        t.ok(delivered, "the friend got it")
        t.lacks(me:chatText(), "No player named")
        t.has(me:chatText(), "Kaelalt")
        -- one chat line per switch, not one per whisper
        local before = #me.chat
        me:whisper("Kaelen", "again")
        t.eq(#me.chat, before, "no second line for the same switch")
        t.eq(#me.errors + #alt.errors, 0, table.concat(me.errors, "\n"))
    end },

    { "/r to the old character follows the friend too", function(w, t)
        local me, luk = friends(w)
        luk:whisper("Monra", "hey")
        t.eq(me.lastTells[1], luk.full)
        switchToAlt(w, luk)
        t.eq(me:whisper("/r", "answer"), "Kaelalt")
    end },

    { "whispers to people not on the list, or to a friend fully offline, are left alone", function(w, t)
        local me, luk = friends(w)
        w:login("x", "Stranger")
        t.eq(me:whisper("Stranger", "yo"), "Stranger")
        w:logout(luk)
        w:advance(30)
        local to, delivered = me:whisper("Kaelen", "you there?")
        t.eq(to, "Kaelen")
        t.ok(not delivered)
    end },

    { "after we switch characters /r still answers the friend we were talking to", function(w, t)
        local me, luk = friends(w)
        luk:whisper("Monra", "hey")
        me:whisper("/r", "hi")
        w:logout(me)
        w:advance(10)
        local alt = w:login("me", "Monalt", { class = "PRIEST" })
        t.eq(alt.lastTells[1], "Kaelen", "the reply target came back")
        local to, delivered = alt:whisper("/r", "it's me on my alt")
        t.eq(to, "Kaelen")
        t.ok(delivered)
        t.eq(#alt.errors, 0, table.concat(alt.errors, "\n"))
    end },

    { "...and to their current character when they switched too", function(w, t)
        local me, luk = friends(w)
        luk:whisper("Monra", "hey")
        switchToAlt(w, luk) -- we learn their alt while we are still on
        w:logout(me)
        w:advance(10)
        local alt = w:login("me", "Monalt", { class = "PRIEST" })
        w:advance(20)
        local to, delivered = alt:whisper("/r", "both switched")
        t.eq(to, "Kaelalt")
        t.ok(delivered)
    end },

    { "only recent conversations with friends from the list come back", function(w, t)
        local me, luk = friends(w)
        local stranger = w:login("x", "Stranger")
        luk:whisper("Monra", "old")
        w:advance(31 * 60)
        stranger:whisper("Monra", "not a friend")
        w:logout(me)
        local alt = w:login("me", "Monalt")
        t.eq(#alt.lastTells, 0, "neither the old friend whisper nor the stranger")
    end },

    { "Forever: a whisper to First-Surname follows the friend to their alt", function(w, t)
        w.regional = true
        local me = w:login("me", "Monra", { surname = "Greytusk" })
        me:slash("/pfl add Braxigar Stonehoof")
        w:advance(20)
        local brax = w:login("brax", "Braxigar", { surname = "Stonehoof" })
        brax:slash("/pfl add Monra Greytusk")
        w:advance(20)
        w:logout(brax)
        w:advance(5)
        local alt = w:login("brax", "Grimm", { surname = "Ashjaw" })
        w:advance(20)
        t.eq(me:whisper("Braxigar-Stonehoof", "hi"), "Grimm-Ashjaw")
        t.eq(me:whisper("Braxigar Stonehoof", "hi"), "Grimm-Ashjaw", "spelled with a space")
        t.eq(me:whisper("Braxigar", "hi"), "Grimm-Ashjaw", "the first name alone")
        t.eq(#alt.errors, 0)
    end },
}
