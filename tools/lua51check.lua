-- WoW runs Lua 5.1, while the tools here run Lua 5.4: code that only Lua 5.2+ understands compiles fine here and
-- breaks in the game. This finds such syntax in the addon's own files (strings and comments are skipped):
-- integer division //, goto and labels, bitwise operators, <const>/<close>, the utf8 library, table.unpack.
-- Run from the addon folder: lua tools/lua51check.lua
local function files()
    local list = {}
    local windows = package.config:sub(1, 1) == "\\"
    local cmd = windows and 'dir /b /s src\\*.lua 2>nul' or 'find src -name "*.lua"'
    for f in io.popen(cmd):lines() do
        if not f:find("[/\\]libs[/\\]") then list[#list + 1] = f end
    end
    return list
end

-- The code with strings and comments blanked out (line numbers kept).
local function codeOnly(src)
    local out, i, n = {}, 1, #src
    while i <= n do
        local c = src:sub(i, i)
        local long = src:match("^%-%-%[(=*)%[", i)
        if long then
            local close = "]" .. long .. "]"
            local e = src:find(close, i, true) or n
            out[#out + 1] = src:sub(i, e + #close - 1):gsub("[^\n]", " ")
            i = e + #close
        elseif src:sub(i, i + 1) == "--" then
            local e = src:find("\n", i, true) or n + 1
            out[#out + 1] = string.rep(" ", e - i)
            i = e
        elseif c == '"' or c == "'" then
            local j = i + 1
            while j <= n do
                local d = src:sub(j, j)
                if d == "\\" then j = j + 2
                elseif d == c or d == "\n" then break
                else j = j + 1 end
            end
            out[#out + 1] = c .. string.rep(" ", j - i - 1) .. c
            i = j + 1
        elseif src:match("^%[=*%[", i) then
            local eq = src:match("^%[(=*)%[", i)
            local close = "]" .. eq .. "]"
            local e = src:find(close, i, true) or n
            out[#out + 1] = src:sub(i, e + #close - 1):gsub("[^\n]", " ")
            i = e + #close
        else
            out[#out + 1] = c
            i = i + 1
        end
    end
    return table.concat(out)
end

local RULES = {
    { "//", "integer division (Lua 5.3+): use math.floor(a / b)" },
    { "%f[%w_]goto%f[^%w_]", "goto (Lua 5.2+)" },
    { "::[%a_][%w_]*::", "label (Lua 5.2+)" },
    { "[^~=<>]~[^=]", "bitwise not/xor (Lua 5.3+)" },
    { "<<", "shift (Lua 5.3+)" }, { ">>", "shift (Lua 5.3+)" },
    { "[%w_%)%]]%s*&%s*[%w_%(]", "bitwise and (Lua 5.3+)" },
    { "[%w_%)%]]%s*|%s*[%w_%(]", "bitwise or (Lua 5.3+)" },
    { "<const>", "<const> (Lua 5.4)" }, { "<close>", "<close> (Lua 5.4)" },
    { "%f[%w_]utf8%.", "the utf8 library (Lua 5.3+)" },
    { "table%.unpack", "table.unpack (Lua 5.2+): use unpack" },
    { "table%.pack", "table.pack (Lua 5.2+)" },
}

local problems = 0
for _, path in ipairs(files()) do
    local src = io.open(path, "rb"):read("a")
    local code = codeOnly(src)
    local lineNo = 0
    for line in (code .. "\n"):gmatch("([^\n]*)\n") do
        lineNo = lineNo + 1
        for _, rule in ipairs(RULES) do
            if line:find(rule[1]) then
                problems = problems + 1
                print(string.format("%s:%d: %s", path, lineNo, rule[2]))
            end
        end
    end
    -- a zero byte in a string used as a pattern breaks in Lua 5.1
    local l = 0
    for line in (src .. "\n"):gmatch("([^\n]*)\n") do
        l = l + 1
        if line:find('"[^"]*\\0[^"]*"') and line:find("gsub") or (line:find("\\0", 1, true) and line:find("match")) then
            problems = problems + 1
            print(string.format("%s:%d: zero byte in a pattern (breaks in Lua 5.1)", path, l))
        end
    end
end
print(string.format("Lua 5.1 check: %d problem(s)", problems))
os.exit(problems == 0 and 0 or 1)
