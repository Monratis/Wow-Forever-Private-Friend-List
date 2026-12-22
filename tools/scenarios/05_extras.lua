-- What Who Won That also has: version check, welcome, Ctrl + wheel size, width grip, demo, test, languages, the
-- options page and live accent changes.

local function friends(w, lukOpts)
    local me = w:login("me", "Monra")
    me:slash("/pfl add Kaelen")
    w:advance(20)
    local luk = w:login("luk", "Kaelen", lukOpts)
    luk:slash("/pfl add Monra")
    w:advance(20)
    return me, luk
end

local function db(c) return c.env.PrivateFriendsListDB end

return {
    { "a friend with a newer version: one notice, version in the tooltip data", function(w, t)
        local me, luk = friends(w, { version = "99.0.0" })
        t.has(me:chatText(), "nowszą wersję addonu (99.0.0")
        t.eq(me:row("Kaelen").char.version, "99.0.0")
        luk:setAFK(true)
        w:advance(70)
        local n = 0
        for _, line in ipairs(me.chat) do if line:find("nowszą wersję", 1, true) then n = n + 1 end end
        t.eq(n, 1, "only once per session")
        t.lacks(luk:chatText(), "nowszą wersję", "the newer side says nothing")
    end },

    { "a newer version seen once is remembered: reminder at the next logins until updated", function(w, t)
        local me, luk = friends(w, { version = "99.0.0" })
        t.has(me:chatText(), "CurseForge", "says where to get it")
        w:logout(luk)
        w:logout(me)
        w:advance(30)
        me = w:login("me", "Monra")
        w:advance(10)
        t.has(me:chatText(), "Dostępna jest nowsza wersja addonu: 99.0.0", "reminded with nobody online")
        local n = 0
        for _, line in ipairs(me.chat) do if line:find("99.0.0", 1, true) then n = n + 1 end end
        t.eq(n, 1, "one line per session")
        -- after updating, nothing more is said and the version is forgotten
        w:logout(me)
        w:advance(30)
        me = w:login("me", "Monra", { version = "99.0.0" })
        w:advance(10)
        t.lacks(me:chatText(), "nowsza wersja")
        t.eq(db(me).newestVersion, nil)
    end },

    { "welcome once, on the first login only", function(w, t)
        local me = w:login("me", "Monra")
        w:advance(5)
        t.has(me:chatText(), "Dzięki za instalację")
        w:logout(me)
        me = w:login("me", "Monra")
        w:advance(5)
        t.lacks(me:chatText(), "Dzięki za instalację")
    end },

    { "Ctrl + mouse wheel changes the size, the plain wheel does not", function(w, t)
        local me = w:login("me", "Monra")
        me.ns.ShowWindow()
        local win = me.env.PrivateFriendsListFrame
        win:GetScript("OnMouseWheel")(win, 1)
        t.eq(db(me).scale, 1, "no Ctrl: no change")
        me.ctrl = true
        win:GetScript("OnMouseWheel")(win, 1)
        win:GetScript("OnMouseWheel")(win, 1)
        t.eq(db(me).scale, 1.1)
        for _ = 1, 20 do win:GetScript("OnMouseWheel")(win, -1) end
        t.eq(db(me).scale, 0.7, "stops at 70%")
    end },

    { "the corner grip stores the width within limits", function(w, t)
        local me = w:login("me", "Monra")
        me.ns.ShowWindow()
        local win = me.env.PrivateFriendsListFrame
        local grip
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f._parent == win and f:GetScript("OnMouseDown") then grip = f end
        end
        t.ok(grip, "grip exists")
        win._w = 2000
        grip:GetScript("OnMouseUp")(grip)
        t.eq(db(me).width, 760, "capped")
        win._w = 500
        grip:GetScript("OnMouseUp")(grip)
        t.eq(db(me).width, 500)
    end },

    { "demo shows a sample list without touching the real one", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl demo")
        local screen = me:screen()
        t.has(screen, "DEMO")
        t.has(screen, "Kasia")
        t.has(screen, "Stranglethorn Vale - Booty Bay")
        local n = 0
        for _ in pairs(db(me).people) do n = n + 1 end
        t.eq(n, 0, "nobody added for real")
        me.env.PrivateFriendsListFrame:Hide()
        t.eq(me.ns.demoRows, nil, "closing the window ends the demo")
    end },

    { "test prints what works", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl test")
        local chat = me:chatText()
        t.has(chat, "Ukryte wiadomości: działają")
        t.has(chat, "Osób na liście: 0")
        t.has(chat, "Wygląd: blizzard")
    end },

    { "languages: German by choice, game language for auto, Polish by default", function(w, t)
        local me = w:login("me", "Monra")
        t.eq(me.ns.L("tab_list"), "Lista", "default Polish")
        db(me).lang = "deDE"
        t.eq(me.ns.L("tab_list"), "Liste")
        db(me).lang = "auto"
        me.locale = "frFR"
        t.eq(me.ns.L("tab_list"), "Liste")
        me.locale = "koKR"
        t.eq(me.ns.L("tab_list"), "List", "no translation: English")
    end },

    { "old language setting is carried over", function(w, t)
        w:account("me").db = { lang = "en" }
        local me = w:login("me", "Monra")
        t.eq(db(me).lang, "enUS")
    end },

    { "the options page holds the same settings", function(w, t)
        local registered
        local me = w:login("me", "Monra", { setup = function(env)
            env.Settings = {
                RegisterCanvasLayoutCategory = function(frame, name) registered = { frame = frame, name = name } return {} end,
                RegisterAddOnCategory = function() end,
            }
        end })
        t.ok(registered, "page registered")
        t.has(registered.name, "Private Friends List")
        db(me).toasts = false
        registered.frame:GetScript("OnShow")(registered.frame)
        local box
        for _, f in ipairs(me.frames) do
            local inPage, x = false, f
            while x do
                if x == registered.frame then inPage = true end
                x = x._parent
            end
            if inPage and f._kind == "CheckButton" and f.text and f.text._text == "Na ekranie" then box = f end
        end
        t.eq(box:GetChecked(), false, "shows the saved value")
    end },

    { "EllesmereUI's skin gets a frame of its own, so it cannot fade the window's textures", function(w, t)
        local skinned = {}
        local me = w:login("me", "Monra", { setup = function(env)
            env.EllesmereUI = { RegisterSkin = function(_, fn)
                fn({ Panel = function(f) skinned[#skinned + 1] = f end })
            end }
        end })
        me.ns.ShowWindow()
        t.ok(#skinned > 0, "the skin is asked for the look")
        local own = true
        for _, f in ipairs(skinned) do
            for _, window in ipairs(me.frames) do
                if window.skinBack == f then f = nil break end
            end
            if f then own = false end
        end
        t.ok(own, "every panel it got is a backdrop child")
    end },

    { "EllesmereUI accent change repaints without /reload", function(w, t)
        local accent, looksChanged = { 0.2, 0.6, 1 }, nil
        local me = w:login("me", "Monra", { setup = function(env)
            env.EllesmereUI = {
                RegisterSkin = function(_, fn)
                    fn({ GetAccentColor = function() return accent[1], accent[2], accent[3] end, Panel = function() end,
                        GetFont = function() return "Fonts/EUI.ttf", "" end,
                        OnLooksChanged = function(cb) looksChanged = cb end })
                end,
            }
        end })
        me.ns.ShowWindow("settings")
        t.ok(looksChanged, "listens for look changes")
        accent = { 1, 0, 0 }
        looksChanged()
        local repainted = false
        for _, f in ipairs(me.frames) do
            if f._kind == "FontString" and f._color and f._color[1] == 1 and f._color[2] == 0 then repainted = true end
        end
        t.ok(repainted, "headers use the new accent")
    end },
}
