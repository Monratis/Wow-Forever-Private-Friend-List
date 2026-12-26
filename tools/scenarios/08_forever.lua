-- WoW Forever: regional unique names ("First-Surname", no realm), project 18, secret Battle.net counts, no realm name.
-- Every world here is a Forever world (w.regional = true).

local function forever(w)
    w.regional = true
    return w
end

return {
    { "two friends with surnames see each other; whispers go to First-Surname", function(w, t)
        forever(w)
        local me = w:login("me", "Monra", { surname = "Greytusk" })
        me:slash("/pfl add Braxigar Stonehoof")
        w:advance(20)
        local brax = w:login("brax", "Braxigar", { surname = "Stonehoof", zone = "Searing Gorge" })
        brax:slash("/pfl add Monra Greytusk")
        w:advance(20)
        t.eq(me:status("Braxigar Stonehoof"), "online")
        t.eq(brax:status("Monra Greytusk"), "online")
        local targets = {}
        for _, m in ipairs(me.sent) do targets[m.target] = true end
        t.ok(targets["Braxigar-Stonehoof"], "whispered to First-Surname")
        t.ok(not targets["Braxigar Stonehoof"], "never to the spelling with a space")
        -- logging off without a bye is noticed; the server line names the full name and is hidden
        w:logout(brax, true)
        w:advance(130) -- a friend who spoke lately is asked again within two minutes
        t.eq(me:status("Braxigar Stonehoof"), "offline")
        t.lacks(me:chatText(), "No player named")
        -- the window shows the name with a space
        me.ns.ShowWindow()
        t.has(me:screen(), "Braxigar Stonehoof")
    end },

    { "Battle.net friends in Forever are listed with their full name, retail friends are not", function(w, t)
        forever(w)
        w:befriend("me", "a1")
        w:befriend("me", "a2")
        w:befriend("me", "a3")
        w:account("a1").project = 18
        w:account("a2").project = 18
        w:account("a2").noGameAccounts = true -- only gameAccountInfo, like a secret count
        w:account("a3").project = 1
        local me = w:login("me", "Monra", { surname = "Greytusk" })
        w:login("a1", "Braxigar", { surname = "Stonehoof" })
        w:login("a2", "Naarosh", { surname = "Stormbringer" })
        w:login("a3", "Retailguy")
        local names = {}
        for _, f in ipairs(me.ns.BlizzardFriends()) do names[#names + 1] = f.full end
        local all = table.concat(names, ",")
        t.has(all, "Braxigar-Stonehoof")
        t.has(all, "Naarosh-Stormbringer")
        t.lacks(all, "Retailguy")
        -- picking one adds and invites the right character
        me.ns.TogglePicker(me.env.PrivateFriendsListFrame)
        w:advance(3)
        me.ns.AddAndInvite("Braxigar-Stonehoof")
        w:advance(3)
        local brax = w.online["braxigar-stonehoof"]
        t.eq(#brax.popups, 1, "the invitation arrived")
        t.has(brax.popups[1].text, "Monra")
    end },

    { "a secret number of game accounts does not empty the list", function(w, t)
        forever(w)
        w:befriend("me", "a1")
        w:account("a1").project = 18
        local me = w:login("me", "Monra", { surname = "Greytusk", setup = function(env)
            env.C_BattleNet.GetFriendNumGameAccounts = function() return "<secret>" end
            local realInfo = env.C_BattleNet.GetFriendAccountInfo
            env.C_BattleNet.GetFriendAccountInfo = function(i)
                local info = realInfo(i)
                if info then info.gameAccountInfo = env.C_BattleNet.GameInfo(w:account("a1")) end
                return info
            end
        end })
        w:login("a1", "Braxigar", { surname = "Stonehoof" })
        local list = me.ns.BlizzardFriends()
        t.eq(#list, 1)
        t.eq(list[1].full, "Braxigar-Stonehoof")
    end },

    { "Esc closes the window without UISpecialFrames; binding labels wait for the world", function(w, t)
        forever(w)
        local me = w:login("me", "Monra", { surname = "Greytusk", setup = function(env)
            env.GetBuildInfo = function() return "1.16.0", "1", "", 16001 end
        end })
        local env = me.env
        t.eq(#env.UISpecialFrames, 0, "not in UISpecialFrames")
        me.ns.ShowWindow()
        env.PrivateFriendsListFrame:GetScript("OnKeyDown")(env.PrivateFriendsListFrame, "ESCAPE")
        t.ok(not env.PrivateFriendsListFrame:IsShown(), "Esc closed it")
        t.eq(env.BINDING_NAME_PRIVATEFRIENDSLIST_TOGGLE, nil, "label not written during login")
        me:fire("PLAYER_ENTERING_WORLD", true, false)
        w:advance(0.1)
        t.ok(env.BINDING_NAME_PRIVATEFRIENDSLIST_TOGGLE ~= nil, "written right after")
    end },

    { "a window first opened in a fight leaves the keyboard to the game", function(w, t)
        forever(w)
        local fighting = true
        local me = w:login("me", "Monra", { surname = "Greytusk", setup = function(env)
            env.GetBuildInfo = function() return "1.16.0", "1", "", 16001 end
            env.InCombatLockdown = function() return fighting end
            local make = env.CreateFrame
            env.CreateFrame = function(...)
                local f = make(...)
                f.EnableKeyboard = function(self, on) self.keyboard = on end
                f.SetPropagateKeyboardInput = function(self, on) assert(not fighting, "blocked in a fight"); self.propagate = on end
                return f
            end
        end })
        me.ns.ShowWindow()
        local win = me.env.PrivateFriendsListFrame
        t.eq(win.keyboard, false, "no key is taken in a fight")
        fighting = false
        me:fire("PLAYER_REGEN_ENABLED")
        t.eq(win.keyboard, true, "Esc works again after it")
        t.eq(win.propagate, true, "every other key goes to the game")
        me:fire("PLAYER_REGEN_DISABLED")
        t.eq(win.keyboard, false, "given back before the next fight")
    end },

    { "client facts are kept for diagnosis", function(w, t)
        forever(w)
        local me = w:login("me", "Monra", { surname = "Greytusk" })
        local db = me.env.PrivateFriendsListDB
        t.eq(db.client.me, "Monra-Greytusk")
        t.eq(db.client.unitName, "Monra")
    end },

    { "I add someone, they click Add: both lists have each other, nothing else to do", function(w, t)
        forever(w)
        local me = w:login("me", "Monra", { surname = "Greytusk" })
        local brax = w:login("brax", "Braxigar", { surname = "Stonehoof" })
        me:slash("/pfl add Braxigar Stonehoof")
        w:advance(5)
        t.eq(#brax.popups, 1, "he gets the invitation")
        t.eq(brax:status("Monra Greytusk"), "missing", "not on his list before he answers")
        w.answerPopup(brax, "accept")
        w:advance(20)
        t.eq(brax:status("Monra Greytusk"), "online", "I am on his list now")
        t.eq(me:status("Braxigar Stonehoof"), "online", "and he is on mine, both see each other")
        t.eq(#me.popups, 0, "no invitation back to me")
        -- after a relog both still have each other
        w:logout(brax)
        w:advance(30)
        brax = w:login("brax", "Braxigar", { surname = "Stonehoof" })
        w:advance(20)
        t.eq(brax:status("Monra Greytusk"), "online")
        t.eq(me:status("Braxigar Stonehoof"), "online")
    end },
}
