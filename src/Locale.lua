-- Private Friends List: translations. Texts follow the language chosen in the settings: Polish by default (the game has
-- no Polish client, so the game's language cannot tell), or "auto" = the game's language. Missing texts fall back to
-- English. Usage: L("id") or L("id", a, b) for a format string. Same layout as in Who Won That.
local _, ns = ...

ns.locales = {} -- [locale] = { id = text, ... }, filled by src/locales/*.lua; enUS is the complete base

local SAME_AS = { enGB = "enUS", esMX = "esES" }

-- The languages offered in the settings, each named in itself
local LANGUAGES = {
    { "plPL", "Polski" }, { "enUS", "English" }, { "deDE", "Deutsch" }, { "frFR", "Fran\195\167ais" },
    { "esES", "Espa\195\177ol" }, { "ruRU", "\208\160\209\131\209\129\209\129\208\186\208\184\208\185" },
}

local function GameLocale()
    local key = GetLocale and GetLocale() or "enUS"
    return SAME_AS[key] or key
end

-- The locale in use: the setting, or the game's language for "auto"; English when there is no translation.
local function Active()
    local chosen = ns.db and ns.db.lang
    if not chosen or chosen == "auto" then
        chosen = GameLocale()
    end
    chosen = SAME_AS[chosen] or chosen
    return ns.locales[chosen] and chosen or "enUS"
end

local function L(id, ...)
    local texts = ns.locales[Active()]
    local text = texts and texts[id]
    if text == nil then
        text = ns.locales.enUS and ns.locales.enUS[id] or id
    end
    if select("#", ...) > 0 then
        return string.format(text, ...)
    end
    return text
end

ns.L = L
ns.LANGUAGES = LANGUAGES
ns.ActiveLocale = Active
