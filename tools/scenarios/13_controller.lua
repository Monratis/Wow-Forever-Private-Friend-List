-- With a controller (Monra - Libraries' MonraGamepad) the whole window is walked with the D-pad, and B closes a
-- person's menu before it closes the window.
local function recorder()
    local seen = {}
    return seen, {
        CreatePromptBar = function() return nil end,
        AttachNav = function(frame, opts)
            seen.frame, seen.opts = frame, opts
            return { Refresh = function() end }
        end,
    }
end

return {
    { "the window attaches the automatic controller navigation", function(w, t)
        local seen, pad = recorder()
        w.globals = { MonraGamepad = pad }
        local me = w:login("me", "Monra")
        me:slash("/pfl")
        w:advance(1)
        t.ok(seen.opts and seen.opts.auto, "walked by the D-pad")
        t.eq(seen.opts.getRoot(), seen.frame, "no menu open: the window")
        seen.opts.onCancel()
        t.eq(seen.frame:IsShown(), false, "B closes the window")
        t.eq(#me.errors, 0, table.concat(me.errors, "\n"))
    end },
}
