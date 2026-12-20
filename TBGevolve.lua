script_name("TBGevolve")
script_author("TBG")
script_version("1.0.1")

local sampev   = require("lib.samp.events")
local imgui    = require("mimgui")
local encoding = require("encoding")
local ffi      = require("ffi")

encoding.default = "CP1251"
local u8 = encoding.UTF8

local CONFIG_DIR  = getWorkingDirectory() .. "\\config"
local CONFIG_PATH = CONFIG_DIR .. "\\TBGevolve.json"

-- Единый блок автообновления для всех игроков (репозиторий maksimkamalitdunov-coder/TBG-Evolve-)
local UPDATE_VERSION_URL = "https://raw.githubusercontent.com/maksimkamalitdunov-coder/TBG-Evolve-/main/version.json"
local UPDATE_SCRIPT_URL  = "https://raw.githubusercontent.com/maksimkamalitdunov-coder/TBG-Evolve-/main/TBGevolve.lua"
local UPDATE_TMP_JSON    = CONFIG_DIR .. "\\tbg_update_version.json"
local UPDATE_TMP_SCRIPT  = CONFIG_DIR .. "\\TBGevolve_new.lua"
local UPDATE_CHECK_BUSY  = false

local function parse_ver(v)
    local a, b, c = tostring(v or "0.0.0"):match("(%d+)%.?(%d*)%.?(%d*)")
    return (tonumber(a) or 0) * 10000 + (tonumber(b) or 0) * 100 + (tonumber(c) or 0)
end

local function download_latest_lua(force)
    if UPDATE_CHECK_BUSY then
        if force then
            sampAddChatMessage("[TBG] Проверка обновления уже идёт...", 0xFFAA00)
        end
        return
    end
    if not UPDATE_VERSION_URL:match("^https?://") or UPDATE_VERSION_URL:find("<", 1, true) then
        if force then
            sampAddChatMessage("[TBG] Некорректный UPDATE_VERSION_URL в TBGevolve.lua.",
