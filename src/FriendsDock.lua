-- Private Friends List: opens together with Blizzard's friend list (the O key, the micro menu, friends skins) and is
-- glued to it. Two Blizzard friend lists exist: the Social UI (SocialUIFrame.FriendsList, newer clients - WoW Forever
-- uses it when the server turns it on) and the classic FriendsFrame (FriendsListFrame). Either may load later.
-- We watch them through an invisible child frame of ours under the list view, whose OnShow /
-- OnHide follow the view's visibility. Blizzard's frames are not hooked or changed, so nothing gets tainted.
local _, ns = ...

local GAP = 2

local watched = {} -- view -> our driver frame
local activeView -- the Blizzard list view that opened our window
local openedWithFriends = false -- our window was opened by the Blizzard list (so it also closes with it)

-- The Blizzard list views that exist right now, with a name for /pfl test.
local function Views()
    local out = {}
    local social = _G.SocialUIFrame
    if type(social) == "table" and type(social.FriendsList) == "table" then
        out[#out + 1] = { view = social.FriendsList, kind = "Social UI" }
    end
    if type(_G.FriendsListFrame) == "table" then
        out[#out + 1] = { view = _G.FriendsListFrame, kind = "FriendsFrame" }
    end
    return out
end

-- The whole Blizzard window a view lives in (SocialUIFrame / FriendsFrame).
local function WindowOf(view)
    local f = view
    while f and f.GetParent and f:GetParent() and f:GetParent() ~= UIParent do
        f = f:GetParent()
    end
    return f
end

local function Undock(win)
    if win.docked then
        win.docked, win.dockHeight, win.dockSide, win.dockAnchor = false, nil, nil, nil
        ns.PlaceWindow()
    end
end

-- How far Blizzard's own buttons stick out of its window on one side (the Social UI has a column of tab buttons
-- outside its right edge): our window stands clear of them. Looks two levels deep, only at shown frames within the
-- window's height and at most 150 px out.
local function Overhang(anchor, side)
    local aL, aR, aT, aB = anchor:GetLeft(), anchor:GetRight(), anchor:GetTop(), anchor:GetBottom()
    if not (aL and aR and aT and aB) or ns.IsSecret(aL) or ns.IsSecret(aR) or ns.IsSecret(aT) or ns.IsSecret(aB) then
        return 0
    end
    local extra = 0
    local function checkChild(child, depth, scan)
        if not (child.IsShown and child:IsShown()) then return end
        local l, r, t, b = child:GetLeft(), child:GetRight(), child:GetTop(), child:GetBottom()
        if l and r and t and b and not (ns.IsSecret(l) or ns.IsSecret(r) or ns.IsSecret(t) or ns.IsSecret(b))
            and t <= aT + 4 and b >= aB - 4 then
            local over = side == "right" and (r - aR) or (aL - l)
            if over > extra and over < 150 then extra = over end
        end
        scan(child, depth + 1)
    end
    local function scan(frame, depth)
        if depth > 2 or not frame.GetChildren then return end
        local ok, children = pcall(function() return { frame:GetChildren() } end)
        if not ok or type(children) ~= "table" then return end
        for _, child in ipairs(children) do
            pcall(checkChild, child, depth, scan)
        end
    end
    pcall(scan, anchor, 1)
    return extra
end

-- Glues our window to the Blizzard one: same top, capped at its height, on its right (past any of its buttons
-- sticking out) - or on its left when the right side has no room, so it never runs off the screen.
local function Dock(win, anchor)
    local aScale = anchor:GetEffectiveScale() or 1
    local wScale = win:GetEffectiveScale() or 1
    win.docked = true
    win.dockAnchor = anchor
    win.dockHeight = (anchor:GetHeight() or 0) * aScale / wScale
    if win.dockHeight < 200 then win.dockHeight = nil end -- not a real window size (still loading): size by the list
    local right = anchor:GetRight()
    local screen = UIParent:GetRight()
    local overRight = Overhang(anchor, "right")
    local roomRight = not (right and screen) or ((right + overRight) * aScale + (win:GetWidth() + GAP) * wScale
        <= screen * (UIParent:GetEffectiveScale() or 1))
    win:ClearAllPoints()
    -- in Monra UI's look the two are one piece: the borders on top of each other
    local gap = ns.Theme.InMonraUI() and -1 or GAP
    if roomRight then
        win:SetPoint("TOPLEFT", anchor, "TOPRIGHT", (overRight + gap) * aScale / wScale, 0)
        win.dockSide = "right"
    else
        win:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -(Overhang(anchor, "left") + gap) * aScale / wScale, 0)
        win.dockSide = "left"
    end
end

local function RedockWindow()
    local win = ns.EnsureWindow()
    if win.docked and win.dockAnchor and not win.moverOwned then
        Dock(win, win.dockAnchor)
    end
end

local function OnFriendsShow(view)
    if not ns.db.withFriends then return end
    local win = ns.EnsureWindow()
    if win:IsShown() and not openedWithFriends then
        return -- already opened by the player: leave it where it is
    end
    openedWithFriends, activeView = true, view
    local anchor = WindowOf(view)
    if ns.db.dockFriends and anchor and not win.moverOwned then
        Dock(win, anchor)
    end
    ns.ShowWindow("list")
end

local function OnFriendsHide(view)
    if view ~= activeView then return end -- the other Blizzard list (not the one that opened us)
    activeView = nil
    local win = ns.EnsureWindow()
    if openedWithFriends then
        openedWithFriends = false
        win:Hide()
    end
    Undock(win)
end

-- Our window was closed by the player while glued: back to its own place next time.
local function OnOurHide()
    openedWithFriends, activeView = false, nil
    Undock(ns.EnsureWindow())
end

local ourHideHooked = false
-- Watches every Blizzard list view that exists and is not watched yet. Safe to call any number of times; called at
-- login and on every ADDON_LOADED (the Social UI and the classic friends window may both load on demand).
local function Watch()
    if not ourHideHooked then
        ourHideHooked = true
        ns.EnsureWindow():HookScript("OnHide", OnOurHide)
    end
    for _, v in ipairs(Views()) do
        local view = v.view
        if not watched[view] and view.IsVisible then
            local ok, driver = pcall(CreateFrame, "Frame", nil, view)
            if ok and driver then
                watched[view] = driver
                driver.kind = v.kind
                driver:SetScript("OnShow", function() ns.Guard("Friend list opened", OnFriendsShow, view) end)
                driver:SetScript("OnHide", function() ns.Guard("Friend list closed", OnFriendsHide, view) end)
                driver:Show()
                if view:IsVisible() then OnFriendsShow(view) end
            end
        end
    end
end

-- For /pfl test: which Blizzard friend lists are watched.
local function WatchedKinds()
    local kinds = {}
    for _, driver in pairs(watched) do kinds[#kinds + 1] = driver.kind end
    table.sort(kinds)
    return table.concat(kinds, ", ")
end

ns.WatchFriendsList = Watch
ns.WatchedFriendsLists = WatchedKinds
ns.RedockWindow = RedockWindow
