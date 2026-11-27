-- Layout engine for the simulator: works out where every frame of a client sits on a 1920x1080 screen from its
-- anchors (SetPoint / SetAllPoints) and sizes, the way the game does, and estimates text widths. Used by
-- tools/layout.lua to find texts that are cut off, controls that stick out of their window or overlap, and to dump
-- the screen for tools/render_layout.py.
local Layout = {}

-- Font sizes of the game's font objects (Blizzard look).
local TEMPLATE_SIZE = {
    GameFontNormal = 12, GameFontHighlight = 12, GameFontDisable = 12, GameFontNormalLarge = 16,
    GameFontHighlightSmall = 10, GameFontNormalSmall = 10, GameFontDisableSmall = 10, ChatFontNormal = 14,
}

local function FontSize(f)
    return f._fontSize or TEMPLATE_SIZE[f._template] or 12
end

-- Visible text without the game's codes; inline textures count as one wide letter.
local function PlainText(t)
    t = tostring(t or "")
    t = t:gsub("|T.-|t", "\1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
    return t
end

-- Estimated width of a text in the game's default font (Friz Quadrata): about 0.56 of the font size per letter,
-- Cyrillic a little wider. Deliberately on the generous side, so a "fits" here fits in the game.
function Layout.TextWidth(text, size)
    local w = 0
    for _, cp in utf8.codes(PlainText(text)) do
        if cp == 1 then w = w + size
        elseif cp == 32 then w = w + size * 0.3
        elseif cp >= 0x400 and cp <= 0x4FF then w = w + size * 0.62
        elseif cp >= 65 and cp <= 90 then w = w + size * 0.64 -- capitals
        else w = w + size * 0.54 end
    end
    return w
end

local H = { TOPLEFT = "l", LEFT = "l", BOTTOMLEFT = "l", TOPRIGHT = "r", RIGHT = "r", BOTTOMRIGHT = "r",
    TOP = "c", BOTTOM = "c", CENTER = "c" }
local V = { TOPLEFT = "t", TOP = "t", TOPRIGHT = "t", BOTTOMLEFT = "b", BOTTOM = "b", BOTTOMRIGHT = "b",
    LEFT = "c", RIGHT = "c", CENTER = "c" }

-- Rectangles: { l, r, t, b } with y growing upwards like in the game (screen: 0..1920 x 0..1080).
function Layout.new(client)
    local self = { client = client, cache = {} }
    local env = client.env
    local screen = { l = 0, r = 1920, t = 1080, b = 0 }

    local function natural(f)
        local w, h = f._w or 0, f._h or 0
        if f._kind == "FontString" then
            local size = FontSize(f)
            if w == 0 then w = Layout.TextWidth(f._text, size) end
            if h == 0 then h = size + 2 end
        end
        return w, h
    end

    local rect
    rect = function(f, depth)
        if f == env.UIParent or f == nil then return screen end
        if self.cache[f] ~= nil then return self.cache[f] or nil end
        depth = (depth or 0) + 1
        if depth > 60 or not f._pts then
            self.cache[f] = false
            return nil
        end
        local w, h = natural(f)
        local l, r, cx, t, b, cy
        local seen = { l = {}, r = {}, c = {}, t = {}, b = {}, cy = {} }
        for point, p in pairs(f._pts) do
            local rr = rect(p.rel, depth)
            if rr then
                local ax = ({ l = rr.l, r = rr.r, c = (rr.l + rr.r) / 2 })[H[p.relPoint]] + p.x
                local ay = ({ t = rr.t, b = rr.b, c = (rr.t + rr.b) / 2 })[V[p.relPoint]] + p.y
                local hk, vk = H[point], V[point]
                if hk == "l" then l = ax elseif hk == "r" then r = ax else cx = ax end
                if vk == "t" then t = ay elseif vk == "b" then b = ay else cy = ay end
                table.insert(seen[hk], ax)
                table.insert(seen[vk == "c" and "cy" or vk], ay)
            end
        end
        -- Two anchors that disagree (e.g. TOPLEFT 23 px below the top plus RIGHT = the vertical middle) make the
        -- game stretch or squash the frame: a real layout bug, reported by Layout.check.
        local function differ(list) return #list > 1 and math.abs(list[1] - list[2]) > 1 end
        if differ(seen.t) or differ(seen.b) or differ(seen.cy) or differ(seen.l) or differ(seen.r)
            or (#seen.cy > 0 and (#seen.t > 0 or #seen.b > 0) and f._kind ~= "Texture")
            or (#seen.c > 0 and (#seen.l > 0 or #seen.r > 0)) then
            f._conflict = true
        end
        if l and not r then r = l + w elseif r and not l then l = r - w elseif not l then
            if not cx then self.cache[f] = false return nil end
            l, r = cx - w / 2, cx + w / 2
        end
        -- a text whose width is set (two side anchors or SetWidth) wraps: it grows by whole lines
        local widthSet = (#seen.l > 0 and #seen.r > 0) or (f._w and f._w > 0)
        if f._kind == "FontString" and f._wrap ~= false and not f._h and widthSet and (r - l) > 0 then
            local need = Layout.TextWidth(f._text, FontSize(f))
            h = math.max(1, math.ceil(need / (r - l) - 0.001)) * (FontSize(f) + 2)
        end
        if t and not b then b = t - h elseif b and not t then t = b + h elseif not t then
            if not cy then self.cache[f] = false return nil end
            t, b = cy + h / 2, cy - h / 2
        end
        local out = { l = l, r = r, t = t, b = b }
        self.cache[f] = out
        return out
    end
    self.rect = function(f) return rect(f) end

    function self.visible(f)
        local x = f
        while x do
            if not x._shown then return false end
            x = x._parent
        end
        return true
    end

    -- Text of a frame as the player sees it (a button shows its label).
    function self.text(f)
        if f._kind == "FontString" then return f._text end
        if (f._kind == "Button" or f._kind == "CheckButton") and not f._fontString then return f._text end
        return ""
    end
    self.fontSize = FontSize
    return self
end

-- Everything visible, as plain data (for the renderer).
function Layout.dump(L, windows)
    local out = {}
    for _, f in ipairs(L.client.frames) do
        local r = L.visible(f) and L.rect(f)
        if r then
            local win
            local x = f
            while x and not win do
                if windows[x] then win = windows[x] end
                x = x._parent
            end
            if win then
                local text = L.text(f)
                out[#out + 1] = { kind = f._kind, l = r.l, r = r.r, t = r.t, b = r.b, text = text ~= "" and text or nil,
                    size = L.fontSize(f), win = win, color = f._color, checked = f._checked,
                    texture = type(f._texture) == "string" and f._texture or nil, cut = f._cut }
            end
        end
    end
    return out
end

-- Problems a player would see: cut texts, things outside their window, texts on top of each other.
function Layout.check(L, windows)
    local problems = {}
    local function add(msg) problems[#problems + 1] = msg end
    local texts = {}
    for _, f in ipairs(L.client.frames) do
        local r = L.visible(f) and L.rect(f)
        local win, winFrame
        local x = f
        while x and not win do
            if windows[x] then win, winFrame = windows[x], x end
            x = x._parent
        end
        local text = r and L.text(f) or ""
        if r and win and winFrame ~= f then
            local wr = L.rect(winFrame)
            local size = L.fontSize(f)
            local need = text ~= "" and Layout.TextWidth(text, size) or 0
            if f._conflict and not f._conflictReported then
                f._conflictReported = true
                local where = {}
                for point, pt in pairs(f._pts) do where[#where + 1] = point .. ">" .. tostring(pt.relPoint) end
                table.sort(where)
                add(string.format("%s: %s with anchors that disagree (%s)%s", win, f._kind, table.concat(where, ","),
                    text ~= "" and (": " .. string.format("%q", text)) or ""))
            end
            -- a button's label must fit inside the button
            if (f._kind == "Button" or f._kind == "CheckButton") and not f._fontString and need > 0 then
                if f._kind == "Button" and need > (r.r - r.l) - 8 then
                    f._cut = true
                    add(string.format("%s: button text cut (%.0f > %.0f): %q", win, need, r.r - r.l - 8, text))
                end
            end
            -- a single-line text with a fixed width must fit it
            if f._kind == "FontString" and need > 0 and f._pts then
                local fixedWidth = 0
                for point in pairs(f._pts) do
                    local hk = ({ TOPLEFT = "l", LEFT = "l", BOTTOMLEFT = "l", TOPRIGHT = "r", RIGHT = "r",
                        BOTTOMRIGHT = "r" })[point]
                    if hk then fixedWidth = fixedWidth + (hk == "l" and 1 or 2) end
                end
                -- list rows cut long lines with "..." on purpose (the tooltip shows everything)
                local inRow = f._parent and (f._parent.data or f._parent.c or f._parent.full ~= nil)
                if fixedWidth == 3 and f._wrap == false and need > (r.r - r.l) + 1 and not inRow then
                    f._cut = true
                    add(string.format("%s: text cut (%.0f > %.0f): %q", win, need, r.r - r.l, text))
                end
                if f._wrap ~= false and fixedWidth == 3 and need > (r.r - r.l) + 1 then
                    -- wraps: grows downwards by whole lines
                    local lines = math.ceil(need / math.max(1, r.r - r.l))
                    r = { l = r.l, r = r.r, t = r.t, b = r.t - lines * (size + 2) }
                end
            end
            -- nothing sticks out of its window (2 px of slack for borders)
            if text ~= "" or f._kind ~= "FontString" then
                local right = r.r
                if f._kind == "FontString" and text ~= "" and not (f._pts and (f._pts.RIGHT or f._pts.TOPRIGHT
                    or f._pts.BOTTOMRIGHT)) then
                    right = math.max(right, r.l + Layout.TextWidth(text, L.fontSize(f)))
                end
                if f._kind ~= "Texture" and (r.l < wr.l - 2 or right > wr.r + 2 or r.t > wr.t + 2 or r.b < wr.b - 2) then
                    add(string.format("%s: %s outside the window%s", win, f._kind,
                        text ~= "" and (": " .. string.format("%q", text)) or ""))
                end
            end
            if f._kind == "FontString" and text ~= "" then
                texts[#texts + 1] = { win = win, r = r, text = text, f = f }
            end
        end
    end
    -- texts on top of each other
    for i = 1, #texts do
        for j = i + 1, #texts do
            local a, b = texts[i], texts[j]
            if a.win == b.win then
                local ow = math.min(a.r.r, b.r.r) - math.max(a.r.l, b.r.l)
                local oh = math.min(a.r.t, b.r.t) - math.max(a.r.b, b.r.b)
                if ow > 2 and oh > 2 then
                    add(string.format("%s: texts overlap: %q [%.0f,%.0f,%.0f,%.0f] / %q [%.0f,%.0f,%.0f,%.0f]", a.win, a.text, a.r.l, a.r.r, a.r.t, a.r.b, b.text, b.r.l, b.r.r, b.r.t, b.r.b))
                end
            end
        end
    end
    return problems
end

return Layout
