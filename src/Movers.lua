-- Private Friends List: the window and the notification pop-ups can be moved from the layout editors players already
-- use - Blizzard's Edit Mode, EllesmereUI's Unlock Mode, ElvUI / TukUI (/moveui) and SpartanUI. Each editor is
-- skipped quietly when it is not installed. Same approach as in Who Won That.
local _, ns = ...

local function ValidPos(p)
    if type(p) == "table" and type(p.point) == "string" and type(p.relPoint) == "string"
        and type(p.x) == "number" and type(p.y) == "number" then
        return { point = p.point, relPoint = p.relPoint, x = p.x, y = p.y }
    end
    return nil
end

local windowPreviewed = false

-- What every editor needs to know about one movable frame.
local MOVABLES = {
    {
        key = "PFL_Window", raw = "window", owner = "PrivateFriendsListWindow", moverName = "PrivateFriendsListWindow",
        frame = "PrivateFriendsListFrame", -- the window itself; the two above name its saved mover
        label = "Private Friends List", order = 950,
        ensure = function() return ns.EnsureWindow() end,
        preview = function()
            local w = ns.EnsureWindow()
            if not w:IsShown() then
                windowPreviewed = true
                ns.ShowWindow()
            end
        end,
        unpreview = function()
            if windowPreviewed then
                windowPreviewed = false
                ns.EnsureWindow():Hide()
            end
        end,
        size = function()
            local w = ns.EnsureWindow()
            return w:GetWidth(), w:GetHeight()
        end,
        store = function(point, relPoint, x, y) ns.StoreWindowPos(point, relPoint, x, y) end,
        saved = function() return ns.db and ns.db.window end,
        clear = function() ns.db.window = nil end,
        apply = function() ns.PlaceWindow() end,
        default = ns.WINDOW_DEFAULT_POS,
    },
    {
        key = "PFL_Toasts", raw = "toastPos", owner = "PrivateFriendsListToasts", moverName = "PrivateFriendsListToasts",
        label = "Private Friends List - notifications", order = 951,
        ensure = function() return ns.EnsureToastHolder() end,
        preview = function() ns.TestToast() end,
        unpreview = function() end,
        size = function() return ns.TOAST_W, ns.TOAST_H end,
        store = function(point, relPoint, x, y) ns.StoreToastPos(point, relPoint, x, y) end,
        saved = function() return ns.db and ns.db.toastPos end,
        clear = function() ns.db.toastPos = nil end,
        apply = function() ns.PlaceToastHolder() end,
        default = ns.TOAST_DEFAULT_POS,
    },
}

-- Blizzard's Edit Mode, through the embedded LibEditMode (src/libs): the frame gets the usual selection box.
local function RegisterEditMode(m)
    local lib = ns.LibEditMode
    local f = lib and lib.AddFrame and lib.RegisterCallback and m.ensure()
    if not f then return end
    local added = pcall(lib.AddFrame, lib, f, function(_, _, point, x, y)
        m.store(point, point, x, y) -- the library anchors to UIParent with the same point on both sides
    end, { point = m.default.point, x = m.default.x, y = m.default.y }, m.label)
    if added then
        lib:RegisterCallback("enter", m.preview)
        lib:RegisterCallback("exit", m.unpreview)
    end
end

-- The Monra edit mode (MonraLibraries 1.4.1.11): it also shows the frame while the game's Edit Mode is open, so
-- LibEditMode is left out then.
local function RegisterMonra(m)
    local M = _G.MonraEditMode
    local f = M and M.RegisterPoint and m.ensure()
    if not f then return false end
    local previewed
    M.RegisterPoint({
        key = "PrivateFriendsList:" .. m.key, group = "Private Friends List", label = m.label, frame = f,
        anchor = m.default.point,
        get = function() return m.saved() end,
        put = function(saved) ns.db[m.raw] = saved end, -- as it was, nothing else touched
        set = function(point, x, y)
            f:ClearAllPoints() -- (a store may read where the frame stands, as after a drag)
            f:SetPoint(point, UIParent, point, x, y)
            m.store(point, point, x, y)
        end,
        place = m.apply,
        preview = function(on)
            -- what is on screen for real is left alone: the preview would take it away
            if on and not f:IsShown() then
                previewed = true
                m.preview()
            elseif not on and previewed then
                previewed = false
                m.unpreview()
            end
        end,
        noAttach = true, -- (the place is shared by the account, attachments are per character)
        placed = function() return not f.docked end,
        shown = function() return not f.docked end,
    })
    return true
end

-- EllesmereUI passes and expects offsets in UIParent units; our stores take the frame's own.
local function FrameScales(m)
    local f = _G[m.frame or m.moverName] -- (only a frame that is there: asking must not build one)
    local scale = f and f.GetScale and f:GetScale() or 1
    local factor = f and MonraScale and MonraScale.FactorOf(f) or 1
    return scale, factor
end

-- EllesmereUI's Unlock Mode.
local function RegisterEllesmereUI(m)
    local E = _G.EllesmereUI
    if not (E and E.RegisterUnlockElements and E.MakeUnlockElement) then return end
    pcall(E.RegisterUnlockElements, E, {
        E.MakeUnlockElement({
            key = m.key,
            label = m.label,
            group = "Private Friends List",
            order = m.order,
            noResize = true,
            getFrame = m.ensure,
            getSize = m.size,
            isHidden = function() return false end,
            savePos = function(_, point, relPoint, x, y)
                local scale = FrameScales(m)
                m.store(point, relPoint, x and x / scale, y and y / scale)
            end,
            loadPos = function()
                local p = ValidPos(m.saved())
                if p then
                    local scale, factor = FrameScales(m)
                    p.x, p.y = p.x * scale / factor, p.y * scale / factor
                end
                return p
            end,
            clearPos = m.clear,
            applyPos = m.apply,
        }),
    }, m.owner)
    if E.RegisterUnlockModeListener then
        pcall(E.RegisterUnlockModeListener, E, m.owner, function(active)
            if active then m.preview() else m.unpreview() end
        end)
    end
end

-- ElvUI (/moveui), TukUI (/moveui) and SpartanUI (move mode) take over the frame's anchor and keep the position
-- in their own profile, so our own placing and dragging step aside (frame.moverOwned).
local function TakeOver(f, m, register)
    f:ClearAllPoints()
    f:SetPoint(m.default.point, UIParent, m.default.point, m.default.x, m.default.y) -- where the mover starts
    if register() then
        f.moverOwned = true
        return true
    end
    m.apply() -- refused: back to our own position
    return false
end

local function RegisterElvUI(m)
    local registry = _G.ElvUI
    local E = type(registry) == "table" and registry[1]
    local f = type(E) == "table" and E.CreateMover and m.ensure()
    if not f then return false end
    return TakeOver(f, m, function()
        return pcall(E.CreateMover, E, f, m.moverName .. "Mover", m.label, nil, nil, nil, "ALL,GENERAL")
    end)
end

local function RegisterTukUI(m)
    local registry = _G.Tukui
    local T = type(registry) == "table" and registry[1]
    local movers = type(T) == "table" and T.Movers
    local f = movers and movers.RegisterFrame and m.ensure()
    if not f then return false end
    return TakeOver(f, m, function()
        return pcall(movers.RegisterFrame, movers, f, m.label) -- TukUI needs a global frame name: both have one
    end)
end

local function RegisterSpartanUI(m)
    local SUI = _G.SUI
    local moveIt = type(SUI) == "table" and SUI.GetModule and SUI:GetModule("MoveIt", true)
    local f = moveIt and moveIt.CreateMover and m.ensure()
    if not f then return false end
    return TakeOver(f, m, function()
        return pcall(moveIt.CreateMover, moveIt, f, m.moverName, m.label, nil, "Private Friends List")
    end)
end

-- Called once after login, when every UI addon has loaded. Only one addon may own a frame's position, so the
-- first full UI suite that takes it wins; the position-free editors (Edit Mode, EllesmereUI) always join.
local function RegisterMovers()
    for _, m in ipairs(MOVABLES) do
        local ok = pcall(function()
            local owned = RegisterElvUI(m) or RegisterTukUI(m) or RegisterSpartanUI(m)
            RegisterEllesmereUI(m)
            if owned or not RegisterMonra(m) then
                RegisterEditMode(m)
            end
        end)
        if not ok then m.apply() end
    end
end

ns.RegisterMovers = RegisterMovers
