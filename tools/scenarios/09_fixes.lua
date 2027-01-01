-- Bug fixes and network fixes: reload grace vs heartbeat, crashed-alt cleanup, version spoofing protection,
-- urgent broadcast scheduling, AddOnMessageLockdown retry, toast fade cleanup, focus-lost edits, secret overhang.

local function friends(w)
    local me = w:login("me", "Monra", { class = "MAGE" })
    me:slash("/pfl add Kaelen")
    w:advance(20)
    local luk = w:login("luk", "Kaelen", { class = "ROGUE", level = 42, zone = "Orgrimmar" })
    luk:slash("/pfl add Monra")
    w:advance(20)
    return me, luk
end

return {
    { "heartbeat during a friend's /reload does not prematurely announce offline", function(w, t)
        local me, luk = friends(w)
        local before = #me.chat
        -- Advance to just before the 60s heartbeat, then luk starts a /reload (logs out cleanly)
        w:advance(39)
        w:logout(luk)
        -- Heartbeat fires 1s later while Kaelen is mid-reload (status = leaving)
        w:advance(3)
        t.eq(me:status("Kaelen"), "online", "still inside reload grace despite heartbeat")
        w:login("luk", "Kaelen", { class = "ROGUE", level = 42, zone = "Orgrimmar" })
        w:advance(20)
        t.eq(me:status("Kaelen"), "online")
        for i = before + 1, #me.chat do
            t.lacks(me.chat[i], "wylogował", "no false logout notice during reload")
        end
    end },

    { "switching to an alt after a crash clears the crashed character", function(w, t)
        local me, luk = friends(w)
        w:logout(luk, true) -- crash: no bye message
        w:advance(5)
        local alt = w:login("luk", "Kaelalt", { class = "PRIEST", level = 15 })
        w:advance(10)
        t.eq(me:status("Kaelen"), "online")
        t.has(me:row("Kaelen").char.name, "Kaelalt")
        -- Now alt logs out cleanly: must go offline, not revert to crashed Kaelen
        w:logout(alt)
        w:advance(20)
        t.eq(me:status("Kaelen"), "offline")
    end },

    { "stranger cannot spoof a newer version notice via S, Y, or I", function(w, t)
        local me = w:login("me", "Monra")
        local stranger = w:login("str", "Stranger", { version = "99.0.0" })
        stranger.env.C_ChatInfo.SendAddonMessage("PFL", "S~1~fakeid~Stranger~WARRIOR~60~~flags~~~~0~99.0.0",
            "WHISPER", "Monra")
        stranger.env.C_ChatInfo.SendAddonMessage("PFL", "Y~1~fakeid~Stranger~99.0.0", "WHISPER", "Monra")
        stranger.env.C_ChatInfo.SendAddonMessage("PFL", "I~1~fakeid~Stranger~99.0.0", "WHISPER", "Monra")
        w:advance(5)
        t.eq(me.env.PrivateFriendsListDB.newestVersion, nil)
        t.lacks(me:chatText(), "99.0.0")
    end },

    { "urgent AFK broadcast supersedes a pending 10s subzone delay", function(w, t)
        local me, luk = friends(w)
        luk:fire("ZONE_CHANGED") -- 10s delay
        w:advance(1)
        luk:setAFK(true) -- 2s delay: should send AFK within 3s, not wait 9s more
        w:advance(3)
        t.eq(me:status("Kaelen"), "afk")
    end },

    { "AddOnMessageLockdown send result re-queues and delivers after combat", function(w, t)
        local me, luk = friends(w)
        local realSend = me.env.C_ChatInfo.SendAddonMessage
        local block = true
        me.env.C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
            if block then return 11 end -- AddOnMessageLockdown
            return realSend(prefix, text, channel, target)
        end
        me.ns.PingChar("Kaelen-Testrealm")
        w:advance(1)
        block = false
        w:advance(10)
        t.eq(me:status("Kaelen"), "online")
        t.eq(luk:status("Monra"), "online")
    end },

    { "the note box saves on focus lost; pooled toast cancels fade", function(w, t)
        local me = w:login("me", "Monra")
        local removed = {}
        me.env.UIFrameFadeOut = function() end
        me.env.UIFrameFadeRemoveFrame = function(f) removed[f] = (removed[f] or 0) + 1 end
        me.env.PrivateFriendsListDB.toastTime = 3
        for i = 1, 5 do
            me.ns.Notify("Msg " .. i, "online")
        end
        t.ok(next(removed) ~= nil, "UIFrameFadeRemoveFrame called on release")

        me.ns.ShowWindow()
        local win = me.env.PrivateFriendsListFrame
        win.noteBox:SetFocus()
        win.noteBox:SetText("szukam grupy")
        win.noteBox:ClearFocus()
        t.eq(me.env.PrivateFriendsListDB.me.note, "szukam grupy")
    end },

    { "secret child frame in Blizzard window does not break overhang detection", function(w, t)
        local me = w:login("me", "Monra", { setup = function(env, client)
            env.FriendsFrame = client.makeFrame("Frame", "FriendsFrame", env.UIParent)
            env.FriendsListFrame = client.makeFrame("Frame", "FriendsListFrame", env.FriendsFrame)
            env.FriendsFrame._shown = false
            env.FriendsFrame:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 20, -100)
            env.FriendsFrame:SetSize(380, 500)
            local secretChild = client.makeFrame("Frame", nil, env.FriendsFrame)
            secretChild.GetLeft = function() return "<secret>" end
            local tabs = client.makeFrame("Frame", nil, env.FriendsFrame)
            tabs:SetPoint("TOPLEFT", env.FriendsFrame, "TOPRIGHT", 0, -40)
            tabs:SetSize(46, 200)
        end })
        me.env.FriendsFrame:Show()
        for _, f in ipairs(me.frames) do
            if f._parent == me.env.FriendsListFrame and f._shown and f._scripts.OnShow then
                f._scripts.OnShow(f)
            end
        end
        local Layout = require("layout")
        local r = Layout.new(me).rect(me.env.PrivateFriendsListFrame)
        t.ok(r.l >= 20 + 380 + 46, "still avoids side tabs after secret sibling")
    end },
    { "secret player flags, level and item level do not stop the state and details exchange", function(w, t)
        local me = w:login("me", "Monra", { class = "MAGE" })
        me:slash("/pfl add Kaelen")
        w:advance(20)
        local luk = w:login("luk", "Kaelen", { class = "ROGUE", level = 42, zone = "Orgrimmar" })
        luk.afk, luk.dnd, luk.ilvl, luk.guild, luk.level = "<secret>", "<secret>", "<secret>", "<secret>", "<secret>"
        luk:fire("PLAYER_FLAGS_CHANGED", "player")
        luk:slash("/pfl add Monra")
        w:advance(30)
        t.eq(me:status("Kaelen"), "online", "state still arrives, no AFK from a secret flag")
        t.eq(#(luk.env.PrivateFriendsListDB.errors or {}), 0, "no Lua error recorded")
    end },
    { "a whisper from a secret sender is not compared or remembered", function(w, t)
        local me = w:login("me", "Monra", { class = "MAGE" })
        me:fire("CHAT_MSG_WHISPER", "hi", "<secret>")
        me:fire("CHAT_MSG_WHISPER_INFORM", "hi", "<secret>")
        for _, n in ipairs(me.env.PrivateFriendsListDB.recent or {}) do
            t.lacks(n, "secret", "secret sender not remembered")
        end
        t.eq(#(me.env.PrivateFriendsListDB.errors or {}), 0, "no Lua error recorded")
    end },
    { "source: the secret check comes before comparing the same value with a string", function(w, t)
        -- In game even v ~= "" on a secret string throws ("attempt to compare ... a secret string value").
        -- The simulator's "<secret>" is a plain string and never throws, so the order is checked in the source.
        local bad = {}
        for _, file in ipairs({ "Core", "Locale", "Theme", "Widgets", "Movers", "Roster", "Comm", "Friends", "Quests",
            "Attune", "Suggest", "Toast", "UI", "Panel", "FriendsDock", "Minimap", "Settings", "Main" }) do
            local fh = io.open("src/" .. file .. ".lua", "r")
            if fh then
                local n = 0
                for line in fh:lines() do
                    n = n + 1
                    for var in line:gmatch("IsSecret%(([%w_]+)%)") do
                        local before = line:sub(1, line:find("IsSecret(" .. var .. ")", 1, true) - 1)
                        if before:find("%f[%w_]" .. var .. "%s*[~=]=%s*\"") then
                            bad[#bad + 1] = file .. ".lua:" .. n
                        end
                    end
                end
                fh:close()
            end
        end
        t.eq(table.concat(bad, ", "), "", "string comparison before IsSecret")
    end },
    { "friends share quest logs: shared quest notice, help list in the tooltip, message size", function(w, t)
        local me = w:login("me", "Monra", { class = "MAGE" })
        me.log, me.quests = { 100, 200 }, { [300] = true }
        me:slash("/pfl add Kaelen")
        w:advance(20)
        local luk = w:login("luk", "Kaelen", { class = "ROGUE", level = 42, zone = "Orgrimmar" })
        luk.log = { 200, 300, 400 }
        luk:slash("/pfl add Monra")
        w:advance(30)
        local joined = table.concat(me.chat, " | ")
        t.has(joined, "Quest 200", "shared quest announced")
        local r = me:row("Kaelen")
        local text = {}
        for _, l in ipairs(me.ns.RowTooltipLines(r)) do text[#text + 1] = tostring(l[1]) .. tostring(l[2] or "") end
        local all = table.concat(text, " | ")
        t.has(all, "Quest 200", "shared quest in the tooltip")
        t.has(all, "Quest 300", "quest I finished listed as help")
        t.ok(not all:find("Quest 400", 1, true), "unrelated quest not shown")
    end },

    { "chat notices carry clickable quests and names, pop-ups keep plain quest names", function(w, t)
        local me = w:login("me", "Monra")
        me.log = { 100 }
        me:slash("/pfl add Kaelen")
        w:advance(20)
        local luk = w:login("luk", "Kaelen")
        luk.log = { 100 }
        luk:slash("/pfl add Monra")
        w:advance(40)
        local chat = table.concat(me.chat, "\n")
        t.has(chat, "|Hquest:100:", "quest link in the chat line")
        t.has(chat, "Quest 100]|h|r")
        t.has(chat, "|Hplayer:Kaelen|h", "name link in the chat line")
        t.lacks(me.ns.lastNotice, "|Hquest:", "the pop-up text has no quest link")
        t.eq(#me.errors, 0, table.concat(me.errors, "\n"))
    end },

    { "turning quest sharing off clears our quests at friends", function(w, t)
        local me = w:login("me", "Monra", { class = "MAGE" })
        me.log = { 200 }
        me:slash("/pfl add Kaelen")
        w:advance(20)
        local luk = w:login("luk", "Kaelen", { class = "ROGUE" })
        luk.log = { 200, 300 }
        luk:slash("/pfl add Monra")
        w:advance(30)
        local function tip()
            local text = {}
            for _, l in ipairs(me.ns.RowTooltipLines(me:row("Kaelen"))) do
                text[#text + 1] = tostring(l[1]) .. tostring(l[2] or "")
            end
            return table.concat(text, " | ")
        end
        t.has(tip(), "Quest 200", "shared while on")
        -- the settings checkbox: save, then tell friends
        luk.env.PrivateFriendsListDB.shareQuests = false
        luk.ns.BroadcastQuestsSoon()
        w:advance(10)
        t.lacks(tip(), "Quest 200", "friend's quests gone after they stop sharing")
        luk.env.PrivateFriendsListDB.shareQuests = true
        luk.ns.BroadcastQuestsSoon()
        w:advance(10)
        t.has(tip(), "Quest 200", "back when sharing again")
    end },

    { "Q, Y and I carry no account id; the empty field still parses for picker and invitations", function(w, t)
        w:befriend("me", "luk")
        local me = w:login("me", "Monra")
        local luk = w:login("luk", "Kaelen")
        local myId = me.env.PrivateFriendsListDB.me.id
        local lukId = luk.env.PrivateFriendsListDB.me.id
        me.ns.TogglePicker(me.env.UIParent)
        w:advance(5)
        t.ok(me.ns.HasAddon("kaelen-testrealm"), "Kaelen answered Q with an empty id field")
        me:slash("/pfl add Kaelen")
        w:advance(5)
        t.eq(#luk.popups, 1, "invitation I with an empty id field arrived")
        local headers = 0
        for _, d in ipairs(w.delivered) do
            local kind = d.text:match("^(%u)~")
            if kind == "Q" or kind == "Y" or kind == "I" then
                headers = headers + 1
                t.eq(d.text:match("^%u~%d+~([^~]*)~") or "?", "", kind .. " carries an empty id: " .. d.text)
                t.lacks(d.text, myId, "my account id leaked in " .. d.text)
                t.lacks(d.text, lukId, "luk's account id leaked in " .. d.text)
            end
        end
        t.ok(headers >= 3, "saw Q, Y and I, got " .. headers)
        w.answerPopup(luk, "accept")
        w:advance(10)
        t.eq(me:status("Kaelen"), "online")
        t.eq(luk:status("Monra"), "online")
    end },

    { "R is answered only to a listed character, never by a leaked account id", function(w, t)
        local me, luk = friends(w)
        local kaelenId = luk.env.PrivateFriendsListDB.me.id
        local stranger = w:login("str", "Stranger")
        w:advance(1)
        stranger.env.C_ChatInfo.SendAddonMessage("PFL", "R~1~" .. kaelenId, "WHISPER", "Monra")
        w:advance(10)
        for _, d in ipairs(w.delivered) do
            if d.from == "Monra" and d.to == "Stranger" then
                t.fail("Monra answered R from an unlisted character: " .. d.text)
            end
        end
        local mark = #w.delivered
        luk.env.C_ChatInfo.SendAddonMessage("PFL", "R~1~~", "WHISPER", "Monra")
        w:advance(5)
        local gotD, gotW = false, false
        for i = mark + 1, #w.delivered do
            local d = w.delivered[i]
            if d.from == "Monra" and d.to == "Kaelen" then
                local kind = d.text:match("^(%u)~")
                if kind == "D" then gotD = true elseif kind == "W" then gotW = true end
            end
        end
        t.ok(gotD and gotW, "the listed character still gets D and W on R")
    end },
}
