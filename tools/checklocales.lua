-- Checks the translation files: every language has exactly the ids of the English base, and each text keeps the
-- same format specifiers (%s / %d) as the English one, so string.format never fails. Run from the addon folder.
local ns = { locales = {} }
local function Load(path)
    assert(loadfile(path))("PrivateFriendsList", ns)
end

local function Specifiers(text)
    local list = {}
    for spec in text:gmatch("%%[%a%d%$%%]") do
        list[#list + 1] = spec
    end
    return table.concat(list, " ")
end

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

local tocName = ListFiles(".", ".toc")[1]
local toc = io.open(tocName):read("a")
Load("src/locales/enUS.lua")
local base = ns.locales.enUS

local problems, found = 0, 0
local function Problem(locale, id, message)
    problems = problems + 1
    print(string.format("  %s.%s: %s", locale, id, message))
end

for file in toc:gmatch("src/locales/(%a+)%.lua") do
    if file ~= "enUS" then
        found = found + 1
        Load("src/locales/" .. file .. ".lua")
        local texts = ns.locales[file]
        if not texts then
            Problem(file, "-", "the file does not define ns.locales." .. file)
        else
            for id, english in pairs(base) do
                local text = texts[id]
                if text == nil then
                    Problem(file, id, "missing")
                elseif Specifiers(english) ~= Specifiers(text) then
                    Problem(file, id, "format specifiers differ from English")
                end
            end
            for id in pairs(texts) do
                if base[id] == nil then Problem(file, id, "unknown id (not in enUS)") end
            end
        end
    end
end
print(string.format("locale check: %d languages, %d problem(s)", found, problems))
os.exit(problems == 0 and 0 or 1)
