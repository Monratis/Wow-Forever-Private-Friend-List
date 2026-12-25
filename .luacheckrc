-- Luacheck configuration for WoW Forever (Midnight engine, Lua 5.1 - what WoW runs)
std = "lua51"
max_line_length = false
unused = false
allow_defined_top = true
exclude_files = { "src/libs", "tools" }
ignore = {
    "212", -- unused arguments (event handlers)
    "11", -- WoW API globals are not all listed
    "14", -- fields of WoW API globals
    "4", -- shadowing
    "131", -- SLASH_* globals are read by the game
}
globals = {
    "PrivateFriendsListDB",
    "SlashCmdList",
    "SLASH_PRIVATEFRIENDSLIST1",
    "SLASH_PRIVATEFRIENDSLIST2",
    "StaticPopupDialogs",
    "BINDING_HEADER_PRIVATEFRIENDSLIST",
    "BINDING_NAME_PRIVATEFRIENDSLIST_TOGGLE",
    "PrivateFriendsListFrame",
    "PrivateFriendsListAPI",
    "MonraErrors",
}
