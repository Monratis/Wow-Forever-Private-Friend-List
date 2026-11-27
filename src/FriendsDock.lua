-- Private Friends List: opens together with Blizzard's friend list (the O key, the micro menu, EllesmereUI's friends
-- skin - they all show the same FriendsListFrame) and sits right next to it. Closing the Blizzard list closes ours if
-- it was opened that way. Only HookScript is used on Blizzard's frames, which keeps them untainted.
local _, ns = ...

local hooked = false
local openedWithFriends = false -- our window was opened by the Blizzard list (so it also closes with it)

-- The window the friend list lives in (FriendsFrame, or the Social UI container on newer clients).
local function BlizzardWindow()
    local f = FriendsListFrame
    while f and f.GetParent and f:GetParent() and f:GetParent() ~= UIParent do
        f = f:GetParent()
    end
    return f
end

local function Undock(win)
    if win.docked then
        win.docked = false
        ns.PlaceWindow()
    end
end

local function OnFriendsShow()
    if not ns.db.withFriends then return end
    local win = ns.EnsureWindow()
    if win:IsShown() and not openedWithFriends then
        return -- already opened by the player: leave it where it is
    end
    openedWithFriends = true
    local anchor = BlizzardWindow()
    if ns.db.dockFriends and anchor and not win.moverOwned then
        win.docked = true
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
    end
    ns.ShowWindow("list")
end

local function OnFriendsHide()
    local win = ns.EnsureWindow()
    if openedWithFriends then
        openedWithFriends = false
        win:Hide()
    end
    Undock(win)
end

-- Our window was closed by the player while docked: back to its own place next time.
local function OnOurHide()
    openedWithFriends = false
    Undock(ns.EnsureWindow())
end

-- Blizzard's friend list may load later (load-on-demand UI), so this is tried again on every ADDON_LOADED.
local function TryHook()
    if hooked or type(FriendsListFrame) ~= "table" or not FriendsListFrame.HookScript then
        return hooked
    end
    hooked = true
    FriendsListFrame:HookScript("OnShow", OnFriendsShow)
    FriendsListFrame:HookScript("OnHide", OnFriendsHide)
    ns.EnsureWindow():HookScript("OnHide", OnOurHide)
    if FriendsListFrame:IsVisible() then OnFriendsShow() end
    return true
end

ns.TryHookFriendsList = TryHook
ns.IsDocked = function() local w = ns.EnsureWindow(); return w.docked == true end
