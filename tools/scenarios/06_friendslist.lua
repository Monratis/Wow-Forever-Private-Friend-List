-- Opening together with Blizzard's friend list (O key), docking next to it, the default language.

-- A fake Blizzard friend list: FriendsFrame with the FriendsListFrame tab inside (both start closed).
local function blizzardFriends(env, client)
    env.FriendsFrame = client.makeFrame("Frame", "FriendsFrame", env.UIParent)
    env.FriendsListFrame = client.makeFrame("Frame", "FriendsListFrame", env.FriendsFrame)
    env.FriendsFrame._shown = false
end

local function openO(c)
    c.env.FriendsFrame:Show()
    c.env.FriendsListFrame:GetScript("OnShow")(c.env.FriendsListFrame)
end

local function closeO(c)
    c.env.FriendsFrame:Hide()
    c.env.FriendsListFrame:GetScript("OnHide")(c.env.FriendsListFrame)
end

return {
    { "O opens our list docked next to Blizzard's, closing it closes ours", function(w, t)
        local me = w:login("me", "Monra", { setup = blizzardFriends })
        local win = me.env.PrivateFriendsListFrame
        openO(me)
        t.ok(win:IsShown(), "opened with the friend list")
        t.ok(win.docked, "docked")
        closeO(me)
        t.ok(not win:IsShown(), "closed with the friend list")
        t.ok(not win.docked, "undocked again")
    end },

    { "a window the player opened stays open when the friend list closes", function(w, t)
        local me = w:login("me", "Monra", { setup = blizzardFriends })
        local win = me.env.PrivateFriendsListFrame
        me:slash("/pfl")
        openO(me)
        closeO(me)
        t.ok(win:IsShown(), "still open")
    end },

    { "switches: not with the friend list, or open but not docked", function(w, t)
        local me = w:login("me", "Monra", { setup = blizzardFriends })
        local win = me.env.PrivateFriendsListFrame
        me.env.PrivateFriendsListDB.withFriends = false
        openO(me)
        t.ok(not win:IsShown(), "does not open")
        closeO(me)
        me.env.PrivateFriendsListDB.withFriends = true
        me.env.PrivateFriendsListDB.dockFriends = false
        openO(me)
        t.ok(win:IsShown(), "opens")
        t.ok(not win.docked, "but stays in its own place")
    end },

    { "the friend list loading later (load-on-demand) is still hooked", function(w, t)
        local me = w:login("me", "Monra")
        blizzardFriends(me.env, me)
        me:fire("ADDON_LOADED", "Blizzard_SocialUI")
        openO(me)
        t.ok(me.env.PrivateFriendsListFrame:IsShown())
    end },

    { "a key binding of its own", function(w, t)
        local me = w:login("me", "Monra")
        t.eq(me.env.BINDING_HEADER_PRIVATEFRIENDSLIST, "Private Friends List")
        t.ok(me.env.BINDING_NAME_PRIVATEFRIENDSLIST_TOGGLE ~= nil)
        local xml = io.open("Bindings.xml"):read("a")
        t.has(xml, 'SlashCmdList.PRIVATEFRIENDSLIST("")')
        me.env.SlashCmdList.PRIVATEFRIENDSLIST("")
        t.ok(me.env.PrivateFriendsListFrame:IsShown())
    end },

    { "English by default; an old default Polish turns English; a chosen language stays", function(w, t)
        local fresh = w:login("new", "Newbie", { fresh = true })
        t.eq(fresh.ns.L("tab_list"), "List")
        w:account("old").db = { lang = "plPL" }
        local old = w:login("old", "Oldie", { fresh = true })
        t.eq(old.env.PrivateFriendsListDB.lang, "enUS")
        w:account("pl").db = { lang = "plPL", langPicked = true }
        local pl = w:login("pl", "Polak", { fresh = true })
        t.eq(pl.ns.L("tab_list"), "Lista")
    end },
}
