-- Alts, invitations, the Blizzard friend picker and the friend who appears offline.

return {
    { "invitation: the hidden friend adds me, I accept, we see each other", function(w, t)
        w:befriend("me", "luk")
        w:account("luk").appearOffline = true -- appears offline on Battle.net
        local me = w:login("me", "Monra")
        local luk = w:login("luk", "Kaelen", { zone = "Ironforge" })
        w:advance(10)
        -- I cannot see him among my Blizzard friends
        t.eq(#me.ns.BlizzardFriends(), 0, "hidden friend is not in my picker")
        -- he sees me and picks me
        local mine = luk.ns.BlizzardFriends()
        t.eq(#mine, 1)
        t.eq(mine[1].full, "Monra-Testrealm")
        luk.ns.AddAndInvite(mine[1].full)
        w:advance(5)
        t.eq(#me.popups, 1, "invitation pop-up")
        t.has(me.popups[1].text, "Kaelen")
        w.answerPopup(me, "accept")
        w:advance(10)
        t.eq(me:status("Kaelen"), "online")
        t.eq(luk:status("Monra"), "online")
        t.has(me:chatText(), "Ironforge")
        t.eq(#luk.popups, 0, "no pop-up back for the one who invited")
    end },

    { "ignoring an invitation adds nobody and does not ask again", function(w, t)
        local me = w:login("me", "Monra")
        local luk = w:login("luk", "Kaelen")
        luk:slash("/pfl add Monra")
        w:advance(5)
        w.answerPopup(me, "ignore")
        luk.ns.SendHeader("Monra", "I")
        w:advance(20)
        t.eq(#me.popups, 0)
        t.eq(me:status("Kaelen"), "missing")
        t.eq(luk:status("Monra"), "silent", "I am in game but do not answer him")
    end },

    { "picker ticks friends who have the addon", function(w, t)
        w:befriend("me", "luk")
        local me = w:login("me", "Monra")
        w:login("luk", "Kaelen")
        w:advance(5)
        me.ns.TogglePicker(me.env.UIParent)
        w:advance(5)
        t.ok(me.ns.HasAddon("kaelen-testrealm"), "Kaelen answered the question")
    end },

    { "a stranger gets no answer and no data", function(w, t)
        local me = w:login("me", "Monra")
        local stranger = w:login("str", "Stranger")
        w:advance(5)
        stranger.ns.PingChar("Monra")
        stranger.ns.SendHeader("Monra", "Q")
        w:advance(20)
        for _, d in ipairs(w.delivered) do
            t.ok(d.from ~= "Monra", "Monra must not send anything to a stranger: " .. d.text)
        end
    end },

    { "an alt of a friend is recognised automatically", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        local luk = w:login("luk", "Kaelen")
        luk:slash("/pfl add Monra")
        w:advance(10)
        t.eq(#me.popups, 0, "already on my list: no pop-up")
        t.eq(me:status("Kaelen"), "online")
        -- he switches to an alt: same account, same saved list
        w:logout(luk)
        w:advance(3)
        w:login("luk", "Kaelalt", { class = "PRIEST", level = 12 })
        w:advance(10)
        t.eq(me:status("Kaelen"), "online")
        t.has(me:row("Kaelen").char.name, "Kaelalt")
        t.has(me:chatText(), "nową postacią")
        t.lacks(me:chatText(), "wylogował", "switching characters is not a logout")
        -- both characters are now known for the next time
        local n = 0
        for _ in pairs(me:row("Kaelen").person.chars) do n = n + 1 end
        t.eq(n, 2)
    end },

    { "Polish letters: adding żaneta finds Żaneta", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Żaneta")
        me:slash("/pfl add żaneta")
        t.has(me:chatText(), "już jest na liście")
        me:slash("/pfl del ŻANETA")
        t.has(me:chatText(), "Usunięto")
    end },

    { "two entries of the same person are merged when the account id shows it", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        me:slash("/pfl add Kaelalt")
        w:advance(20)
        local luk = w:login("luk", "Kaelen")
        luk:slash("/pfl add Monra")
        w:advance(10)
        w:logout(luk)
        w:login("luk", "Kaelalt")
        w:advance(10)
        local rows = me.ns.Rows()
        t.eq(#rows, 1, "one person")
        t.eq(rows[1].status, "online")
    end },

    { "text codes from another player are neutralised", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Kaelen")
        w:advance(20)
        local luk = w:login("luk", "Kaelen")
        luk:slash("/pfl add Monra")
        w:advance(20)
        -- a crafted message with a texture and a link, sent around the addon's own cleaning
        luk.env.C_ChatInfo.SendAddonMessage("PFL", "D~1~" .. luk.env.PrivateFriendsListDB.me.id
            .. "~ROGUE~1~|TInterface/Icons/x:64|t~10~~|Hitem:1|h[evil]|h", "WHISPER", "Monra")
        w:advance(5)
        local r = me:row("Kaelen")
        t.lacks(r.char.guild, "|", "guild")
        t.lacks(r.note, "|", "note")
    end },

    { "nobody can flood the screen with invitations", function(w, t)
        local me = w:login("me", "Monra")
        for i = 1, 8 do
            local name = "Spam" .. string.char(96 + i)
            local c = w:login("spam" .. i, name)
            c.ns.SendHeader("Monra", "I")
        end
        w:advance(10)
        t.eq(#me.popups, 1, "one pop-up at a time")
        local shown = 0
        while #me.popups > 0 do
            w.answerPopup(me, "ignore")
            w:advance(1)
            shown = shown + 1
        end
        t.ok(shown <= 5, "at most 5 waiting invitations, got " .. shown)
    end },
}
