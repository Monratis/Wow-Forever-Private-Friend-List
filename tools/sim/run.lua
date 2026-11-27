-- Scenario runner: lua tools/sim/run.lua [name-filter]   (run from the addon folder)
-- Every tools/scenarios/*.lua returns a list of { name, fn(world, t) }. A scenario fails on an assertion, a Lua
-- error, or any error the addon raised inside an event or timer (the simulator records them).
package.path = "tools/sim/?.lua;" .. package.path
local World = require("world")

local filter = arg and arg[1]
local passed, failed = 0, 0

local T = {}
function T.fail(msg) error({ assertion = msg }, 0) end
function T.ok(v, msg) if not v then T.fail(msg or "expected a true value") end end
function T.eq(a, b, msg)
    if a ~= b then T.fail((msg and msg .. ": " or "") .. "expected " .. tostring(b) .. ", got " .. tostring(a)) end
end
function T.has(text, needle, msg)
    if not tostring(text):find(needle, 1, true) then
        T.fail((msg or "text does not contain") .. " '" .. needle .. "' in:\n" .. tostring(text))
    end
end
function T.lacks(text, needle, msg)
    if tostring(text):find(needle, 1, true) then
        T.fail((msg or "text must not contain") .. " '" .. needle .. "' in:\n" .. tostring(text))
    end
end

local dir = "tools/scenarios"
local function ListFiles(dir, ext)
    local windows = package.config:sub(1, 1) == "\\"
    local cmd = windows and ('dir /b "' .. dir:gsub("/", "\\") .. '\\*' .. ext .. '" 2>nul')
        or ('ls -1 "' .. dir .. '" 2>/dev/null')
    local out = {}
    for name in io.popen(cmd):lines() do
        if name:sub(-#ext) == ext then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end
local files = ListFiles(dir, ".lua")

for _, file in ipairs(files) do
    local suite = dofile(dir .. "/" .. file)
    for _, test in ipairs(suite) do
        local label = file:gsub("%.lua$", "") .. ": " .. test[1]
        if not filter or label:find(filter, 1, true) then
            local world = World.new({ root = "." })
            local ok, err = pcall(test[2], world, T)
            for _, c in ipairs(world.clients) do
                if ok and #c.errors > 0 then
                    ok, err = false, { assertion = "addon error on " .. c.name .. ": " .. c.errors[1] }
                end
                -- errors the addon caught itself (ns.Guard) count as failures too
                local db = c.env.PrivateFriendsListDB
                if ok and db and type(db.errors) == "table" and db.errors[1] and not c.expectErrors then
                    ok, err = false, { assertion = "addon error (caught) on " .. c.name .. ": " .. db.errors[1] }
                end
            end
            if ok then
                passed = passed + 1
                print("PASS  " .. label)
            else
                failed = failed + 1
                print("FAIL  " .. label)
                print("      " .. (type(err) == "table" and err.assertion or tostring(err)):gsub("\n", "\n      "))
            end
        end
    end
end
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
