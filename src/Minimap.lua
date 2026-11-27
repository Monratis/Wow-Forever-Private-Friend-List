-- Private Friends List: the minimap button (LibDBIcon, so minimap addons like EllesmereUI can collect it) and the
-- entry in the minimap addon menu. Shows "online/total"; the icon turns grey when nobody is online.
local ADDON, ns = ...

local L = ns.L

local broker, icon

local function TooltipLines(tt)
    tt:AddLine(L("title"))
    local any = false
    for _, r in ipairs(ns.Rows()) do
        if ns.IsPresent(r.status) or r.status == "silent" then
            any = true
            local ch = r.char
            local right = ""
            if ch then
                right = ns.ColorName(ns.DisplayName(ch.name), ch.class)
                if ch.level then right = right .. " " .. L("lv", ch.level) end
                if ch.zone then right = right .. " |cffaaaaaa" .. ch.zone .. "|r" end
            end
            local name = r.name
            if r.status ~= "online" then name = name .. " |cffaaaaaa(" .. ns.StatusText(r.status) .. ")|r" end
            tt:AddDoubleLine(name, right, 1, 0.82, 0, 1, 1, 1)
        end
    end
    if not any then
        tt:AddLine(L("mm_none"), 0.6, 0.6, 0.6)
    end
    tt:AddLine(" ")
    tt:AddLine(L("mm_left"), 0.5, 0.8, 1)
    tt:AddLine(L("mm_right"), 0.5, 0.8, 1)
end

local function UpdateBroker()
    if not broker then return end
    local n, total = ns.CountOnline()
    broker.text = n .. "/" .. total
    local button = icon and icon.GetMinimapButton and icon:GetMinimapButton(ADDON)
    if button and button.icon and button.icon.SetDesaturated then
        button.icon:SetDesaturated(n == 0)
    end
end

local function SetupMinimap()
    local LibStub = _G.LibStub
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    icon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not ldb then return end
    broker = ldb:NewDataObject(ADDON, {
        type = "data source",
        label = "Private Friends List",
        text = "0/0",
        icon = ns.ICON,
        OnClick = function(_, button)
            if button == "RightButton" then
                ns.OpenOptions()
            else
                ns.ToggleWindow()
            end
        end,
        OnTooltipShow = TooltipLines,
    })
    if icon then
        icon:Register(ADDON, broker, ns.db.minimap)
        if icon.AddButtonToCompartment and icon.IsButtonCompartmentAvailable and icon:IsButtonCompartmentAvailable()
            and not icon:IsButtonInCompartment(ADDON) then
            icon:AddButtonToCompartment(ADDON)
        end
    end
    UpdateBroker()
end

local function ToggleMinimapButton(show)
    if show == nil then show = ns.db.minimap.hide == true end
    ns.db.minimap.hide = not show
    if not icon then return end
    if show then icon:Show(ADDON) else icon:Hide(ADDON) end
end

ns.SetupMinimap = SetupMinimap
ns.UpdateBroker = UpdateBroker
ns.ToggleMinimapButton = ToggleMinimapButton
