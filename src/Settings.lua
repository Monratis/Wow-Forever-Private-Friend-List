-- Private Friends List: the "Settings" tab of the main window. Two columns: notifications on the left; the window, the
-- minimap and what friends get about us on the right.
local _, ns = ...

local L, W = ns.L, ns.W

local COL_W = 196
local LEFT_X, RIGHT_X = 16, 232
local LINE = 22

local function BuildSettings(parent)
    local page = CreateFrame("Frame", nil, parent)
    local controls = {}
    local cursor = { [LEFT_X] = -4, [RIGHT_X] = -4 }

    local function Place(widget, x, height, indent)
        widget:SetPoint("TOPLEFT", page, "TOPLEFT", x + (indent or 0), cursor[x])
        cursor[x] = cursor[x] - height
        if widget.Refresh then controls[#controls + 1] = widget end
        return widget
    end
    local function Header(x, key)
        cursor[x] = cursor[x] - 6
        Place(W.Header(page, L(key)), x, 20)
    end
    local function Check(x, key, label, tip, after)
        Place(W.Checkbox(page, L(label),
            function() return ns.db[key] end,
            function(v)
                ns.db[key] = v
                if after then after(v) end
            end, tip and L(tip) or nil), x, LINE)
    end
    local function Shared()
        ns.BroadcastSoon()
        ns.BroadcastDetailsSoon()
        ns.BroadcastQuestsSoon()
    end

    -- ----- left: notifications -----
    Header(LEFT_X, "set_notify")
    Check(LEFT_X, "toasts", "opt_toasts", "opt_toasts_tip")
    Check(LEFT_X, "sound", "opt_sound")
    Check(LEFT_X, "chatNotes", "opt_chat", "opt_chat_tip")
    Header(LEFT_X, "set_when")
    Check(LEFT_X, "loginNotes", "opt_login")
    Check(LEFT_X, "afkNotes", "opt_afk")
    Check(LEFT_X, "switchNotes", "opt_switch")
    Check(LEFT_X, "levelNotes", "opt_level")
    Check(LEFT_X, "zoneNotes", "opt_zone", "opt_zone_tip")
    Check(LEFT_X, "noteNotes", "opt_note")
    Check(LEFT_X, "questNotes", "opt_quest")
    cursor[LEFT_X] = cursor[LEFT_X] - 6
    Place(W.Slider(page, L("opt_time"), 3, 20, 1,
        function() return ns.db.toastTime end,
        function(v) ns.db.toastTime = v end,
        function(v) return L("seconds", v) end, COL_W - 8), LEFT_X, 42, 4)
    local test = Place(W.Button(page, L("btn_test"), 92), LEFT_X, 28, 4)
    test:SetScript("OnClick", ns.TestToast)
    local move = W.Button(page, L("btn_move"), 92)
    move:SetPoint("LEFT", test, "RIGHT", 6, 0)
    move:SetScript("OnClick", function(self)
        local on = not ns.ToastsUnlocked()
        ns.SetToastsUnlocked(on)
        self:SetText(on and L("btn_lock") or L("btn_move"))
        if on then ns.TestToast() end
    end)
    W.Tooltip(move, L("btn_move"), L("btn_move_tip"))
    page:SetScript("OnHide", function()
        if ns.ToastsUnlocked() then
            ns.SetToastsUnlocked(false)
            move:SetText(L("btn_move"))
        end
    end)

    -- ----- right: window, minimap, language -----
    Header(RIGHT_X, "set_window")
    Check(RIGHT_X, "showOffline", "opt_offline", nil, function() ns.UpdateUI() end)
    Check(RIGHT_X, "showDetails", "opt_details", nil, function() ns.UpdateUI() end)
    Check(RIGHT_X, "lockWindow", "opt_lock", "opt_lock_tip")
    Check(RIGHT_X, "withFriends", "opt_withfriends", "opt_withfriends_tip")
    Check(RIGHT_X, "dockFriends", "opt_dock", "opt_dock_tip")
    Place(W.Checkbox(page, L("opt_minimap"),
        function() return not ns.db.minimap.hide end,
        function(v) ns.ToggleMinimapButton(v) end), RIGHT_X, LINE)
    cursor[RIGHT_X] = cursor[RIGHT_X] - 6
    Place(W.Slider(page, L("opt_scale"), 70, 150, 5,
        function() return math.floor((ns.db.scale or 1) * 100 + 0.5) end,
        function(v)
            ns.SetWindowScale(v / 100)
        end,
        function(v) return v .. "%" end, COL_W - 8), RIGHT_X, 42, 4)
    W.Tooltip(controls[#controls].slider, L("opt_scale"), L("opt_scale_tip"))
    local langs = { { "auto", L("lang_auto") } }
    for _, l in ipairs(ns.LANGUAGES) do langs[#langs + 1] = l end
    Place(W.Cycle(page, L("opt_lang"), langs,
        function() return ns.db.lang end,
        function(v)
            ns.db.lang = v
            ns.db.langPicked = true -- a real choice: never replaced by a new default
            ns.Print(L("lang_reload"))
        end, COL_W - 8), RIGHT_X, 28, 4)

    -- ----- right: privacy -----
    Header(RIGHT_X, "set_share")
    Check(RIGHT_X, "shareZone", "opt_share_zone", "opt_share_tip", Shared)
    Check(RIGHT_X, "shareGroup", "opt_share_group", "opt_share_tip", Shared)
    Check(RIGHT_X, "shareGuild", "opt_share_guild", "opt_share_tip", Shared)
    Check(RIGHT_X, "shareGear", "opt_share_gear", "opt_share_tip", Shared)
    Check(RIGHT_X, "shareQuests", "opt_share_quests", "opt_share_tip", Shared)
    cursor[RIGHT_X] = cursor[RIGHT_X] - 4
    local nickLabel = Place(W.Text(page, 12), RIGHT_X, 16, 4)
    nickLabel:SetText(L("opt_nick"))
    local nick = Place(W.EditBox(page, COL_W - 16, 24), RIGHT_X, 26, 8)
    nick:SetScript("OnEnterPressed", function(self)
        ns.SetMyNick(self:GetText())
        self:SetText(ns.db.me.nick)
        self:ClearFocus()
    end)
    nick:SetScript("OnEditFocusLost", function(self)
        ns.SetMyNick(self:GetText())
        self:SetText(ns.db.me.nick)
    end)
    nick:SetScript("OnEscapePressed", function(self)
        self:SetText(ns.db.me.nick)
        self:ClearFocus()
    end)

    page:SetHeight(-math.min(cursor[LEFT_X], cursor[RIGHT_X]) + 12)
    function page.RefreshAll()
        for _, c in ipairs(controls) do c.Refresh() end
        nick:SetText(ns.db.me.nick or "")
    end
    page:Hide()
    return page
end

ns.BuildSettings = BuildSettings
