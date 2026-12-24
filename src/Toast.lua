-- Private Friends List: notifications - a small stack of pop-ups (in the look of the player's UI, movable), a chat
-- line, a sound.
local _, ns = ...

local L, Theme, W = ns.L, ns.Theme, ns.W

local MAX_TOASTS = 4
local TOAST_W, TOAST_H, GAP = 320, 28, 4
local MIN_W, MAX_W = 200, 560 -- a pop-up grows with its text between these
local FADE = 0.8
local DEFAULT_POS = { point = "TOP", relPoint = "TOP", x = 0, y = -60 }
ns.TOAST_DEFAULT_POS = DEFAULT_POS -- the movers reset to this too

local STATUS_ICON = {
    online = "Interface\\FriendsFrame\\StatusIcon-Online",
    afk = "Interface\\FriendsFrame\\StatusIcon-Away",
    dnd = "Interface\\FriendsFrame\\StatusIcon-DnD",
    silent = "Interface\\FriendsFrame\\StatusIcon-Online",
    offline = "Interface\\FriendsFrame\\StatusIcon-Offline",
    unknown = "Interface\\FriendsFrame\\StatusIcon-Offline",
}

-- Puts the friend-list status dot for `status` on a texture.
local function SetStatusIcon(tex, status)
    tex:SetTexture(STATUS_ICON[status] or STATUS_ICON.offline)
    if status == "silent" then
        tex:SetVertexColor(0.55, 0.75, 0.55)
        tex:SetAlpha(1)
    elseif status == "unknown" then
        tex:SetVertexColor(1, 1, 1)
        tex:SetAlpha(0.4)
    else
        tex:SetVertexColor(1, 1, 1)
        tex:SetAlpha(1)
    end
end

local holder
local toasts = {}
local pool = {}

local function PlaceHolder()
    if holder.moverOwned then return end -- ElvUI / TukUI keep the position in their own profile
    local p = type(ns.db.toastPos) == "table" and ns.db.toastPos or DEFAULT_POS
    local x, y = p.x, p.y
    if MonraScale then x, y = MonraScale.FromSaved(holder, x, y) end
    holder:ClearAllPoints()
    holder:SetPoint(p.point, UIParent, p.relPoint, x, y)
end

local function StorePos(point, relPoint, x, y)
    if MonraScale and holder then x, y = MonraScale.ToSaved(holder, x, y) end
    ns.db.toastPos = { point = point, relPoint = relPoint, x = x, y = y }
end

-- The anchor all pop-ups hang from. While "unlocked" it shows a box that can be dragged.
local function EnsureHolder()
    if holder then return holder end
    holder = CreateFrame("Frame", "PrivateFriendsListToasts", UIParent)
    holder:SetSize(TOAST_W, TOAST_H)
    holder:SetFrameStrata("HIGH")
    holder:SetClampedToScreen(true)
    holder:SetMovable(true)
    holder.box = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    holder.box:SetAllPoints()
    Theme.Panel(holder.box)
    holder.box.text = W.Text(holder.box, 12)
    holder.box.text:SetPoint("CENTER")
    holder.box.text:SetText(L("toast_mover"))
    holder.box:Hide()
    holder:SetScript("OnMouseDown", function(self)
        if self.unlocked and not self.moverOwned then self:StartMoving() end
    end)
    holder:SetScript("OnMouseUp", function(self)
        self:StopMovingOrSizing()
        if self.unlocked and not self.moverOwned then
            local point, _, relPoint, x, y = self:GetPoint(1)
            if point then StorePos(point, relPoint, x, y) end
        end
    end)
    PlaceHolder()
    if MonraScale then MonraScale.Register(holder, { place = PlaceHolder }) end -- the pop-ups are its children
    -- with a controller the messages are reached when the player hands the pad over (Monra - Libraries' key
    -- binding, or /mlib pad): A opens what a message is about, B hands the pad back
    local pad = _G.MonraGamepad
    if pad and pad.AttachNav then
        holder.gamepadNav = pad.AttachNav(holder, { auto = true, beside = true, hint = false })
    end
    return holder
end

local function SetUnlocked(on)
    EnsureHolder()
    holder.unlocked = on
    holder:EnableMouse(on)
    holder.box:SetShown(on)
end

local function Layout()
    for i, t in ipairs(toasts) do
        t:ClearAllPoints()
        t:SetPoint("TOP", holder, "TOP", 0, -(i - 1) * (TOAST_H + GAP))
    end
end

local function Release(t)
    if UIFrameFadeRemoveFrame then pcall(UIFrameFadeRemoveFrame, t) end
    for i, x in ipairs(toasts) do
        if x == t then
            table.remove(toasts, i)
            break
        end
    end
    t:Hide()
    t.inUse = false
    Layout()
end

local function Acquire()
    for _, t in ipairs(pool) do
        if not t.inUse then
            return t
        end
    end
    local t = CreateFrame("Button", nil, holder, "BackdropTemplate")
    t:SetSize(TOAST_W, TOAST_H)
    t:SetFrameStrata("HIGH")
    Theme.Panel(t)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(14, 14)
    t.icon:SetPoint("LEFT", 8, 0)
    t.text = W.Text(t, 12)
    t.text:SetPoint("LEFT", t.icon, "RIGHT", 6, 0)
    t.text:SetPoint("RIGHT", -8, 0)
    t.text:SetJustifyH("LEFT")
    t.text:SetWordWrap(false)
    t:SetScript("OnClick", function(self)
        if ns.ShowWindow then ns.ShowWindow() end
        Release(self)
    end)
    pool[#pool + 1] = t
    return t
end

local function Fade(t, token)
    if t.token ~= token then return end
    if UIFrameFadeOut then
        UIFrameFadeOut(t, FADE, 1, 0)
    end
    ns.After(FADE, function()
        if t.token == token then
            Release(t)
        end
    end)
end

local function ShowToast(text, status)
    EnsureHolder()
    if #toasts >= MAX_TOASTS then
        Release(toasts[1])
    end
    local t = Acquire()
    t.inUse = true
    local token = {}
    t.token = token
    SetStatusIcon(t.icon, status)
    t.text:SetText(text)
    local need = (t.text:GetStringWidth() or 0) + 36 -- icon and margins
    t:SetWidth(math.max(MIN_W, math.min(MAX_W, need)))
    t:SetAlpha(1)
    t:Show()
    toasts[#toasts + 1] = t
    Layout()
    ns.After(ns.db.toastTime or 6, function() Fade(t, token) end)
end

local SOUND_FALLBACK = 18019 -- the Battle.net friend toast sound
local SOUND_GAP = 3 -- seconds: a burst of news (everyone answering right after our login) plays the sound once
local lastSound
local function PlayNotifySound(always)
    local now = GetTime()
    if not always and lastSound and now - lastSound < SOUND_GAP then return end
    lastSound = now
    local id = SOUNDKIT and SOUNDKIT.UI_BNET_TOAST or SOUND_FALLBACK
    pcall(PlaySound, id, "Master")
end

-- `minor` = smaller news (zone, note, a new character): no sound. `chatText`: the chat line, when it carries links
-- that would only look clickable on a pop-up.
local function Notify(text, status, minor, chatText)
    local db = ns.db
    ns.lastNotice = text -- read by the tests
    if db.chatNotes then
        ns.Print(chatText or text)
    end
    if db.toasts then
        ShowToast(text, status)
    end
    if db.sound and not minor then
        PlayNotifySound()
    end
end

-- A sample pop-up (settings "Test" button and the layout editors' preview).
local function TestToast()
    ShowToast(L("n_online", "Kaelen", ns.ColorName("Kaelen", "ROGUE") .. " (" .. L("lv", 60) .. ") - Orgrimmar"),
        "online")
    if ns.db.sound then PlayNotifySound(true) end
end

ns.Notify = Notify
ns.SetStatusIcon = SetStatusIcon
ns.StatusText = function(status) return L("st_" .. status) end
ns.EnsureToastHolder = EnsureHolder
ns.PlaceToastHolder = function() if holder then PlaceHolder() end end
ns.StoreToastPos = StorePos
ns.SetToastsUnlocked = SetUnlocked
ns.ToastsUnlocked = function() return holder ~= nil and holder.unlocked == true end
ns.TestToast = TestToast
ns.TOAST_W, ns.TOAST_H = TOAST_W, TOAST_H
