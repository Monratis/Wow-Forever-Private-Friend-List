-- A friend who is busy sending (a long list, many alts to check) still answers us in time: answers jump the queue,
-- and a friend we already see online is not called silent after a single late or lost answer.

local function busyFriend(w)
    local luk = w:login("luk", "Kaelen")
    luk:slash("/pfl add Monra")
    for i = 1, 30 do
        luk:slash("/pfl add Offline" .. string.char(96 + (i % 26) + 1) .. string.char(96 + math.floor(i / 26) + 1))
    end
    return luk
end

return {
    { "a friend with a long queue answers our hello before we give up", function(w, t)
        local luk = busyFriend(w)
        w:advance(1)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        for _ = 1, 30 do
            w:advance(1)
            t.ok(me:status("Kaelen") ~= "silent", "never shown as not answering")
        end
        t.eq(me:status("Kaelen"), "online")
        t.eq(#me.errors + #luk.errors, 0, table.concat(me.errors, "\n"))
    end },

    { "an online friend in a long boss fight stays online", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        local luk = w:login("luk", "Kaelen")
        luk:slash("/pfl add Monra")
        w:advance(20)
        t.eq(me:status("Kaelen"), "online")
        luk.locked = true -- the addon neither sends nor receives during the fight
        w:advance(150)
        t.eq(me:status("Kaelen"), "online", "two missed heartbeats are not enough")
        luk.locked = false
        w:advance(70)
        t.eq(me:status("Kaelen"), "online")
    end },

    { "a long list never runs into the game's message throttle", function(w, t)
        local luk = busyFriend(w)
        w:advance(120)
        t.eq(luk.throttled or 0, 0, "every message went out on the first try")
    end },

    { "two quiet friends keep in touch with one question and one answer a minute", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        local luk = w:login("luk", "Kaelen")
        luk:slash("/pfl add Monra")
        w:advance(60)
        local before = #me.sent + #luk.sent
        w:advance(600)
        local sent = #me.sent + #luk.sent - before
        t.ok(sent <= 22, "messages in 10 minutes: " .. sent)
        t.eq(me:status("Kaelen"), "online")
        t.eq(luk:status("Monra"), "online")
        -- and a friend who stops answering is still noticed
        luk.locked = true
        w:advance(400)
        t.eq(me:status("Kaelen"), "silent")
        luk.locked = false
        w:advance(70)
        t.eq(me:status("Kaelen"), "online")
    end },
}
