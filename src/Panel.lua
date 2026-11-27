-- Private Friends List: the page in Esc > Options > AddOns. It holds the same settings as the window's Settings tab
-- (both read and write the same saved values, and re-read them whenever they are shown).
local _, ns = ...

local W = ns.W

local function RegisterPanel()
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
    page:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    page:Show()
    frame:SetScript("OnShow", function() page.RefreshAll() end)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, frame, "Private Friends List")
    if ok and category then
        Settings.RegisterAddOnCategory(category)
        ns.settingsCategory = category
    end
end

ns.RegisterPanel = RegisterPanel
ns.OpenOptions = function() ns.ShowWindow("settings") end
