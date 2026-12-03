-- Opening together with Blizzard's friend list (O key), docking next to it, the default language.

-- A fake Blizzard friend list: FriendsFrame with the FriendsListFrame tab inside (both start closed).
local function blizzardFriends(env, client)
    env.FriendsFrame = client.makeFrame("Frame", "FriendsFrame", env.UIParent)
    env.FriendsListFrame = client.makeFrame("Frame", "FriendsListFrame", env.FriendsFrame)
    env.FriendsFrame._shown = false
end

-- Showing / hiding the Blizzard window: the game fires OnShow / OnHide on every shown child, ours included.
local function children(c, parent, script)
    for _, f in ipairs(c.frames) do
        if f._parent == parent and f._shown then
            local h = f._scripts[script]
            if h then h(f) end
        end
    end
end

local function openO(c)
    c.env.FriendsFrame:Show()
    children(c, c.env.FriendsListFrame, "OnShow")
end

local function closeO(c)
    c.env.FriendsFrame:Hide()
    children(c, c.env.FriendsListFrame, "OnHide")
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
        me:fire("ADDON_LOADED", "Blizzard_FriendsFrame")
        openO(me)
        t.ok(me.env.PrivateFriendsListFrame:IsShown())
    end },

    { "the Social UI (SocialUIFrame.FriendsList, WoW Forever) opens and closes ours too", function(w, t)
        local me = w:login("me", "Monra")
        local env = me.env
        env.SocialUIFrame = me.makeFrame("Frame", "SocialUIFrame", env.UIParent)
        env.SocialUIFrame._shown, env.SocialUIFrame._h = false, 500
        env.SocialUIFrame.FriendsList = me.makeFrame("Frame", nil, env.SocialUIFrame)
        me:fire("ADDON_LOADED", "Blizzard_SocialUI")
        local win = env.PrivateFriendsListFrame
        env.SocialUIFrame:Show()
        children(me, env.SocialUIFrame.FriendsList, "OnShow")
        t.ok(win:IsShown(), "opened with the Social UI")
        t.ok(win.docked, "glued to it")
        t.ok(win:GetHeight() < 500, "empty list takes only the space it needs, got " .. tostring(win:GetHeight()))
        env.SocialUIFrame:Hide()
        children(me, env.SocialUIFrame.FriendsList, "OnHide")
        t.ok(not win:IsShown(), "closed with it")
        me:slash("/pfl test")
        t.has(me:chatText(), "Social UI")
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

    { "glued: shrinks to its rows, caps at the Blizzard window, flips left when needed", function(w, t)
        local me = w:login("me", "Monra", { setup = function(env, client)
            blizzardFriends(env, client)
            env.FriendsFrame._h, env.FriendsFrame._right = 430, 700
            env.UIParent._right = 1920
        end })
        local win = me.env.PrivateFriendsListFrame
        -- 1 friend: only 1 row + chrome (162 px), not the full 430 px
        me.env.PrivateFriendsListDB.people["p1"] = { nick = "P1", chars = {} }
        me.ns.RosterRebuild()
        openO(me)
        t.eq(win.dockSide, "right")
        t.eq(win:GetHeight(), 162, "1 friend takes only 1 row")
        closeO(me)
        -- 30 friends: capped within the Blizzard window height and scrolls
        for i = 2, 30 do me.env.PrivateFriendsListDB.people["p" .. i] = { nick = "P" .. i, chars = {} } end
        me.ns.RosterRebuild()
        openO(me)
        t.ok(win:GetHeight() <= 430 and win:GetHeight() >= 400, "capped within Blizzard window, got " .. win:GetHeight())
        closeO(me)
        me.env.FriendsFrame._right = 1800
        openO(me)
        t.eq(win.dockSide, "left", "no room on the right")
        closeO(me)
        t.ok(not win.docked, "undocked again")
    end },

    { "glued window cannot be dragged away", function(w, t)
        local me = w:login("me", "Monra", { setup = blizzardFriends })
        local win = me.env.PrivateFriendsListFrame
        openO(me)
        win:GetScript("OnDragStart")(win)
        t.ok(not win._moving, "not moving")
    end },

    { "glued window stands clear of Blizzard's buttons sticking out of its window", function(w, t)
        local me = w:login("me", "Monra", { setup = function(env, client)
            blizzardFriends(env, client)
            env.FriendsFrame:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 20, -100)
            env.FriendsFrame:SetSize(380, 600)
            env.FriendsFrame._right = nil
            -- a column of side tabs outside the right edge (like the Social UI)
            local tabs = client.makeFrame("Frame", nil, env.FriendsFrame)
            tabs:SetPoint("TOPLEFT", env.FriendsFrame, "TOPRIGHT", 0, -40)
            tabs:SetSize(46, 200)
        end })
        local win = me.env.PrivateFriendsListFrame
        openO(me)
        local Layout = require("layout")
        local L = Layout.new(me)
        local r = L.rect(win)
        t.ok(r.l >= 20 + 380 + 46, "starts right of the side tabs, got " .. tostring(r.l))
        t.ok(r.l <= 20 + 380 + 46 + 6, "and stays glued, got " .. tostring(r.l))
    end },
}
