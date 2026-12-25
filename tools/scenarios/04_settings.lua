-- Settings: notification switches, per-person options, the window, the look and the layout editors.

local function friends(w, opts)
    local me = w:login("me", "Monra", opts)
    me:slash("/pfl add Kaelen")
    w:advance(20)
    local luk = w:login("luk", "Kaelen")
    luk:slash("/pfl add Monra")
    w:advance(20)
    return me, luk
end

return {
    { "notification switches", function(w, t)
        local me, luk = friends(w)
        local db = me.env.PrivateFriendsListDB
        db.afkNotes, db.loginNotes = false, false
        local before = #me.chat
        luk:setAFK(true)
        w:advance(5)
        w:logout(luk)
        w:advance(30)
        t.eq(#me.chat, before, "nothing announced")
        t.eq(me:status("Kaelen"), "offline", "but the list is still right")
    end },

    { "on-screen and sound switches", function(w, t)
        local me, luk = friends(w)
        local db = me.env.PrivateFriendsListDB
        db.toasts, db.sound, db.chatNotes = false, false, false
        local sounds = me.sounds or 0
        luk:setAFK(true)
        w:advance(5)
        t.eq(me.sounds or 0, sounds, "no sound")
        t.lacks(me:screen(), "jest AFK", "no pop-up")
        t.lacks(me:chatText(), "jest AFK", "no chat line")
    end },

    { "pop-ups show and fade after the chosen time", function(w, t)
        local me = w:login("me", "Monra")
        me.env.PrivateFriendsListDB.toastTime = 3
        me.ns.TestToast()
        t.has(me:screen(), "Kaelen jest online")
        w:advance(5)
        t.lacks(me:screen(), "Kaelen jest online")
    end },

    { "per person: own name and muting", function(w, t)
        local me, luk = friends(w)
        local pkey = me:row("Kaelen").key
        me.ns.SetLabel(pkey, "Kael z gildii")
        t.eq(me:status("Kael z gildii"), "online")
        me.ns.SetMuted(pkey, true)
        local before = #me.chat
        luk:setAFK(true)
        w:advance(5)
        t.eq(#me.chat, before, "muted person makes no noise")
        t.eq(me:status("Kael z gildii"), "afk")
    end },

    { "the settings are pages of Monra Addons and their switches change the settings", function(w, t)
        local me = w:login("me", "Monra")
        local rows, titles = {}, {}
        local function row(setting) return { setting = setting, SetParentInitializer = function() end } end
        me.hubBuild({
            Settings = {
                VarType = { Boolean = "boolean", Number = "number", String = "string" },
                RegisterVerticalLayoutSubcategory = function(_, title)
                    titles[#titles + 1] = title
                    return {}, { AddInitializer = function() end }
                end,
                RegisterProxySetting = function(_, id, _, name, _, get, set)
                    return { id = id, name = name, get = get, set = set }
                end,
                CreateCheckbox = function(_, setting) rows[setting.id] = setting return row(setting) end,
                CreateDropdown = function(_, setting) rows[setting.id] = setting return row(setting) end,
                CreateSlider = function(_, setting) rows[setting.id] = setting return row(setting) end,
                CreateSliderOptions = function() return { SetLabelFormatter = function() end } end,
                CreateControlTextContainer = function() return { Add = function() end, GetData = function() return {} end } end,
            },
            CreateSettingsListSectionHeaderInitializer = function() return {} end,
            CreateSettingsButtonInitializer = function() return {} end,
            CreateEditInitializer = function() return {} end,
        })
        t.eq(#titles, 3, "three pages")
        rows.PFL_opt_offline.set(false)
        t.eq(me.env.PrivateFriendsListDB.showOffline, false)
    end },

    { "the Settings tab, /pfl options and the minimap open Monra Addons", function(w, t)
        local me = w:login("me", "Monra")
        me.ns.ShowWindow()
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and rawget(f, "SetSelected") and f.text:GetText() == "Ustawienia" then f:Click() end
        end
        t.eq(me.hubOpened, "PrivateFriendsList")
        me.hubOpened = nil
        me:slash("/pfl options")
        t.eq(me.hubOpened, "PrivateFriendsList")
        me.hubOpened = nil
        me.ns.OpenOptions()
        t.eq(me.hubOpened, "PrivateFriendsList")
    end },

    { "hide offline people", function(w, t)
        local me = w:login("me", "Monra")
        me:slash("/pfl add Somebody")
        w:advance(20)
        me.ns.ShowWindow()
        t.has(me:screen(), "Somebody")
        me.env.PrivateFriendsListDB.showOffline = false
        me.ns.UpdateUI()
        t.lacks(me:screen(), "Somebody")
    end },

    { "right-click menu: remove needs two clicks", function(w, t)
        local me = friends(w)
        me.ns.ShowWindow()
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f.data and f.data.name == "Kaelen" then f:Click("RightButton") end
        end
        local remove
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f._text == "Usuń" then remove = f end
        end
        t.ok(remove, "menu has a remove button")
        remove:Click()
        t.eq(me:status("Kaelen"), "online", "first click only asks")
        remove:Click()
        t.eq(me:status("Kaelen"), "missing", "second click removes")
    end },

    { "right-click menu: invite to group", function(w, t)
        local me = friends(w)
        me.ns.ShowWindow()
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f.data and f.data.name == "Kaelen" then f:Click("RightButton") end
        end
        local invite
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f._text == "Zaproś do grupy" then invite = f end
        end
        t.ok(invite, "menu has an invite button")
        invite:Click()
        t.ok(me.invited and me.invited:find("Kaelen"), "invited the online character")
    end },

    { "invite button on the row of an online friend", function(w, t)
        local me = friends(w)
        me.ns.ShowWindow()
        local btn
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f._text == "+" and f._parent and f._parent.data
                and f._parent.data.name == "Kaelen" then btn = f end
        end
        t.ok(btn and btn:IsShown(), "online friend has an invite button on the row")
        btn:Click()
        t.ok(me.invited and me.invited:find("Kaelen"), "click invites the character")
    end },

    { "ElvUI: styled controls and /moveui movers for window and pop-ups", function(w, t)
        local movers = {}
        local me = w:login("me", "Monra", { setup = function(env)
            local skins = setmetatable({}, { __index = function() return function() end end })
            env.ElvUI = { {
                media = { normFont = "Fonts/ElvUI.ttf", rgbvaluecolor = { r = 0.1, g = 0.8, b = 0.3 } },
                CreateMover = function(_, frame, name) movers[name] = frame end,
                GetModule = function() return skins end,
            } }
        end })
        t.ok(movers.PrivateFriendsListWindowMover, "window mover")
        t.ok(movers.PrivateFriendsListToastsMover, "pop-up mover")
        t.ok(me.env.PrivateFriendsListFrame.moverOwned, "ElvUI owns the window position")
        me.ns.ShowWindow()
        me.ns.TestToast()
    end },

    { "EllesmereUI: skin and unlock mode", function(w, t)
        local elements = {}
        local me = w:login("me", "Monra", { setup = function(env)
            env.EllesmereUI = {
                RegisterSkin = function(_, fn)
                    fn({ GetAccentColor = function() return 0.2, 0.6, 1 end, Panel = function() end,
                        GetFont = function() return "Fonts/EUI.ttf", "" end })
                end,
                RegisterUnlockElements = function(_, list) for _, e in ipairs(list) do elements[e.key] = e end end,
                MakeUnlockElement = function(e) return e end,
            }
        end })
        t.ok(elements.PFL_Window, "window in unlock mode")
        t.ok(elements.PFL_Toasts, "pop-ups in unlock mode")
        elements.PFL_Window.savePos(nil, "TOPLEFT", "TOPLEFT", 50, -60)
        t.eq(me.env.PrivateFriendsListDB.window.x, 50)
        me.ns.ShowWindow()
        t.has(me:screen(), "Lista")
    end },

    { "the tabs are buttons: the list stays selected, hover works", function(w, t)
        local me = w:login("me", "Monra")
        me.ns.ShowWindow()
        local tabs = {}
        for _, f in ipairs(me.frames) do
            if rawget(f, "SetSelected") and rawget(f, "bg") and rawget(f, "text") then tabs[#tabs + 1] = f end
        end
        t.eq(#tabs, 2, "two tabs")
        for _, f in ipairs(tabs) do
            f._scripts.OnEnter(f)
            f._scripts.OnLeave(f)
        end
        local selected = {}
        for _, f in ipairs(tabs) do if f.selected then selected[#selected + 1] = f.text:GetText() end end
        t.eq(table.concat(selected, ","), "Lista")
    end },
}
