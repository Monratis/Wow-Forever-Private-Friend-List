-- Private Friends List: the page in Esc > Options > AddOns. It holds the same settings as the window's Settings tab
-- (both read and write the same saved values, and re-read them whenever they are shown).
local _, ns = ...

local W = ns.W

local function RegisterPanel()
    if MonraHub and MonraHub.OpenAt then return end -- the hub is the only settings window then
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then
        return
    end
    local frame = CreateFrame("Frame")
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Private Friends List  |cff888888" .. ns.VERSION .. "|r")
    local open = W.Button(frame, ns.L("tab_list"), 120, 22)
    open:SetPoint("TOPRIGHT", -16, -12)
    open:SetScript("OnClick", function()
        if SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel) end
        ns.ShowWindow("list")
    end)
    local page = ns.BuildSettings(frame)
    page:SetPoint("TOPLEFT", 0, -44)
    page:SetPoint("TOPRIGHT", 0, -44)
    page:Show()
    frame:SetScript("OnShow", function() page.RefreshAll() end)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, frame, "Private Friends List")
    if ok and category then
        Settings.RegisterAddOnCategory(category)
        ns.settingsCategory = category
    end
end

ns.RegisterPanel = RegisterPanel

-- The same settings as pages of the Monra Addons hub, drawn with the hub's own controls.
local function FillHub(api)
    local L, S = ns.L, api.Settings
    local page, layout

    local function Page(title)
        page, layout = S.RegisterVerticalLayoutSubcategory(nil, title)
    end
    local function Header(key)
        layout:AddInitializer(api.CreateSettingsListSectionHeaderInitializer(L(key)))
    end
    local function Proxy(kind, label, get, set)
        return S.RegisterProxySetting(page, "PFL_" .. label, kind, L(label), nil, get, set)
    end
    local function Check(key, label, tip, after)
        S.CreateCheckbox(page, Proxy(S.VarType.Boolean, label, function() return ns.db[key] and true or false end,
            function(v)
                ns.db[key] = v
                if after then after(v) end
            end), tip and L(tip))
    end
    local function Slider(label, min, max, step, get, set, format, tip)
        local options = S.CreateSliderOptions(min, max, step)
        options:SetLabelFormatter(nil, format)
        S.CreateSlider(page, Proxy(S.VarType.Number, label, get, set), options, tip and L(tip))
    end
    local function Button(label, onClick, tip)
        layout:AddInitializer(api.CreateSettingsButtonInitializer(L(label), L(label), onClick, tip and L(tip)))
    end
    local function Shared()
        ns.BroadcastSoon()
        ns.BroadcastDetailsSoon()
        ns.BroadcastQuestsSoon()
    end

    Page(L("set_notify"))
    Header("set_notify")
    Check("toasts", "opt_toasts", "opt_toasts_tip")
    Check("sound", "opt_sound")
    Check("chatNotes", "opt_chat", "opt_chat_tip")
    Slider("opt_time", 3, 20, 1, function() return ns.db.toastTime end, function(v) ns.db.toastTime = v end,
        function(v) return L("seconds", v) end)
    Button("btn_test", function() ns.TestToast() end)
    Button("btn_move", function()
        local on = not ns.ToastsUnlocked()
        ns.SetToastsUnlocked(on)
        if on then ns.TestToast() end
    end, "btn_move_tip")
    Header("set_when")
    Check("loginNotes", "opt_login")
    Check("afkNotes", "opt_afk")
    Check("switchNotes", "opt_switch")
    Check("levelNotes", "opt_level")
    Check("zoneNotes", "opt_zone", "opt_zone_tip")
    Check("noteNotes", "opt_note")
    Check("questNotes", "opt_quest")

    Page(L("set_window"))
    Check("showOffline", "opt_offline", nil, function() ns.UpdateUI() end)
    Check("showDetails", "opt_details", nil, function() ns.UpdateUI() end)
    Check("lockWindow", "opt_lock", "opt_lock_tip")
    Check("withFriends", "opt_withfriends", "opt_withfriends_tip")
    Check("dockFriends", "opt_dock", "opt_dock_tip")
    S.CreateCheckbox(page, Proxy(S.VarType.Boolean, "opt_minimap", function() return not ns.db.minimap.hide end,
        function(v) ns.ToggleMinimapButton(v) end))
    Slider("opt_scale", 70, 150, 5, function() return math.floor((ns.db.scale or 1) * 100 + 0.5) end,
        function(v) ns.SetWindowScale(v / 100) end, function(v) return v .. "%" end, "opt_scale_tip")
    S.CreateDropdown(page, Proxy(S.VarType.String, "opt_lang", function() return ns.db.lang end, function(v)
        ns.db.lang = v
        ns.db.langPicked = true -- a real choice: never replaced by a new default
        ns.Print(L("lang_reload"))
    end), function()
        local choices = S.CreateControlTextContainer()
        choices:Add("auto", L("lang_auto"))
        for _, l in ipairs(ns.LANGUAGES) do choices:Add(l[1], l[2]) end
        return choices:GetData()
    end)

    Page(L("set_share"))
    Check("shareZone", "opt_share_zone", "opt_share_tip", Shared)
    Check("shareGroup", "opt_share_group", "opt_share_tip", Shared)
    Check("shareGuild", "opt_share_guild", "opt_share_tip", Shared)
    Check("shareGear", "opt_share_gear", "opt_share_tip", Shared)
    Check("shareQuests", "opt_share_quests", "opt_share_tip", Shared)
    layout:AddInitializer(api.CreateEditInitializer(L("opt_nick"), function() return ns.db.me.nick end,
        function(v) ns.SetMyNick(v) end))
end

if MonraHub then MonraHub:Register("PrivateFriendsList", FillHub) end
