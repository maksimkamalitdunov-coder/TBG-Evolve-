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
            sampAddChatMessage("[TBG] Некорректный UPDATE_VERSION_URL в TBGevolve.lua.", 0xFF4444)
        end
        return
    end

    UPDATE_CHECK_BUSY = true
    lua_thread.create(function()
        if not doesDirectoryExist(CONFIG_DIR) then
            createDirectory(CONFIG_DIR)
        end

        os.remove(UPDATE_TMP_JSON)
        wait(150)

        local json_done, json_status = false, -1
        local ok_json = pcall(function()
            downloadUrlToFile(UPDATE_VERSION_URL, UPDATE_TMP_JSON, function(_, status)
                json_status = status
                json_done = true
            end)
        end)

        if not ok_json then
            UPDATE_CHECK_BUSY = false
            if force then
                sampAddChatMessage("[TBG] Ошибка запуска загрузки version.json.", 0xFF4444)
            end
            return
        end

        local waited = 0
        while not json_done and waited < 10000 do
            wait(100)
            waited = waited + 100
        end

        if not json_done or (json_status ~= 6 and json_status ~= 58) then
            UPDATE_CHECK_BUSY = false
            if force then
                sampAddChatMessage("[TBG] Не удалось загрузить version.json (код " .. tostring(json_status) .. ").", 0xFF4444)
            end
            return
        end

        local f = io.open(UPDATE_TMP_JSON, "r")
        if not f then
            UPDATE_CHECK_BUSY = false
            return
        end
        local raw = f:read("*a")
        f:close()
        os.remove(UPDATE_TMP_JSON)

        local info = decodeJson(raw)
        if type(info) ~= "table" or not info.version then
            UPDATE_CHECK_BUSY = false
            if force then
                sampAddChatMessage("[TBG] Ошибка чтения version.json (проверьте ветку/JSON).", 0xFF4444)
            end
            return
        end

        local remote_ver = parse_ver(info.version)
        local local_ver  = parse_ver(thisScript().version)
        if not force and remote_ver <= local_ver then
            UPDATE_CHECK_BUSY = false
            return
        end
        if force and remote_ver == local_ver then
            UPDATE_CHECK_BUSY = false
            sampAddChatMessage("[TBG] Установлена актуальная версия (" .. tostring(thisScript().version) .. ").", 0x00FF88)
            return
        end

        local url = (info.url and info.url:match("^https?://")) and info.url or UPDATE_SCRIPT_URL
        sampAddChatMessage(string.format("[TBG] Обновление %s -> %s...", thisScript().version, info.version), 0x00FF88)

        wait(400)
        os.remove(UPDATE_TMP_SCRIPT)
        wait(150)

        local dl_done, dl_status = false, -1
        local ok_dl = pcall(function()
            downloadUrlToFile(url, UPDATE_TMP_SCRIPT, function(_, status)
                dl_status = status
                dl_done = true
            end)
        end)

        if not ok_dl then
            UPDATE_CHECK_BUSY = false
            if force then
                sampAddChatMessage("[TBG] Ошибка запуска загрузки TBGevolve.lua.", 0xFF4444)
            end
            return
        end

        waited = 0
        while not dl_done and waited < 20000 do
            wait(100)
            waited = waited + 100
        end

        if not dl_done or (dl_status ~= 6 and dl_status ~= 58) then
            UPDATE_CHECK_BUSY = false
            if force then
                sampAddChatMessage("[TBG] Ошибка скачивания TBGevolve.lua (код " .. tostring(dl_status) .. ").", 0xFF4444)
            end
            return
        end

        local check = io.open(UPDATE_TMP_SCRIPT, "r")
        local content = check and check:read("*a") or ""
        if check then check:close() end

        if #content < 1000 or not content:find("script_name", 1, true) then
            os.remove(UPDATE_TMP_SCRIPT)
            UPDATE_CHECK_BUSY = false
            if force then
                sampAddChatMessage("[TBG] Скачан некорректный файл, обновление отменено.", 0xFF4444)
            end
            return
        end

        local target = thisScript().path
        os.remove(target)
        os.rename(UPDATE_TMP_SCRIPT, target)
        wait(300)
        sampAddChatMessage("[TBG] Файл обновлён, перезагрузка...", 0x00FF88)
        UPDATE_CHECK_BUSY = false
        thisScript():reload()
    end)
end

-- Единый конфиг всех модулей
local cfg = {
    -- Модуль 1: выдача оружия /fsafe
    weapon_delay_ms = 1300,
    key1 = 0x42, -- B
    key2 = 0x31, -- 1 (0 если одна клавиша)
    weapon_commands = {
        "/fsafe de 35",
        "/fsafe m4 250",
        "/fsafe ri 10",
        "/fsafe drug 50",
    },

    -- Модуль 2: авто-реклама семьи
    ad_active       = true,
    ad_interval_min = 60,
    ad_delay_ms     = 1300,
    ad_messages     = {
        "/fc Ищу человека который желает продвинуться в семье и заработать денег!",
        "/fc Нужно выполнять ежедневно контракты или же участвовать на войнах контейнеров.",
        "/fc Телеграм канал семьи: https://t.me/+uPa93fQNwTtjNmMy",
    },

    -- Модуль 3: авто-еда
    eat_enabled      = true,
    eat_priority     = { "/eat 4", "/eat 1", "/eat 2", "/eat 3" },
    eat_portions     = 2,
    eat_delay_ms     = 1200,
    eat_cooldown_sec = 10,

    -- Модуль 4: авто-инвайт (/finvite) и состав
    invite_enabled      = false,
    invite_max_dist     = 300.0,
    invite_delay_ms     = 1300,
    my_rank             = 7,
    required_rank       = 5,
    manage_rank         = 6, -- 6 ранг: Заместитель
    boss_rank           = 7, -- 7 ранг: Босс
    auto_offfmembers    = false,
    rank_fambank        = 7,
    rank_fblacklist_mod = 7,
    rank_fgiverank      = 6,
    rank_finvite        = 5,
    rank_fsafe_weap     = 6,
    rank_funinvite      = 6,
    rank_offfuninvite   = 7,
    family_salary       = "0$",

    -- Модуль 5: Telegram-оповещения о контейнерах
    tg_enabled          = false,
    tg_bot_token        = "",
    tg_chat_id          = "",
    tg_cooldown_sec     = 60,
}

local weapon_running = false
local ad_running     = false
local ad_last_time   = 0

local eat_running      = false
local eat_last_time    = 0
local out_of_cur_food  = false

local invite_last_time = 0
local last_invite_id   = -1

local FINVITE_ADMINS = {
    ["aitesu_matsumoto"] = true, ["aleksei_kuznetcov"] = true, ["alikhanio_franxxz"] = true,
    ["arteezy_adalwolf"] = true, ["august_midtgaard"] = true, ["bartolo_correnti"] = true,
    ["brady_tracey"] = true, ["carlo_barbero"] = true, ["cillian_savage"] = true,
    ["daniel_salaru"] = true, ["dave_teller"] = true, ["diego_aminatore"] = true,
    ["diego_bailey"] = true, ["dmitriy_renaissance"] = true, ["donatello_roos"] = true,
    ["edward_thawne"] = true, ["emily_raylonds"] = true, ["ennio_morricone"] = true,
    ["faust_casso"] = true, ["flash_fawkess"] = true, ["gracie_ludvig"] = true,
    ["impressive_plitts"] = true, ["jayden_henderson"] = true, ["jenifer_henderson"] = true,
    ["joe_armstrong"] = true, ["kennedy_oldridge"] = true, ["kira_yukimura"] = true,
    ["laymont_murray"] = true, ["lisa_saotome"] = true, ["marco_mazzini"] = true,
    ["nick_rich"] = true, ["nicolas_pereira"] = true, ["nik_chao"] = true,
    ["rikuto_yashida"] = true, ["sashenka_yakovlev"] = true, ["sky_whitish"] = true,
    ["sofiya_murphy"] = true, ["stanislav_mansory"] = true, ["thomas_basters"] = true,
    ["wilion_walker"] = true, ["yuliya_ermak"] = true,
}

local invited_ids = {}
local declined_invite_ids = {}
local last_player_pos = nil
local teleport_grace_until = 0
local SINVI_TELEPORT_DIST = 45.0

-- Модуль поиска банкоматов (FindATM)
local atm_id, atm_style, atm_title, atm_ok, atm_cancel, atm_text = nil
local currentJob = nil

local atmCoords = {
    [1] = {1154.210, -1771.170, 15.599}, [2] = {1802.210, -1899.170, 12.403},
    [3] = {1836.210, -1682.170, 20.000}, [4] = {1187.210, -1323.170, 20.000},
    [5] = {455.210, -1503.639, 20.000}, [6] = {-1968.790, 117.830, 20.000},
    [7] = {2153.944, 942.830, 20.000}, [8] = {-1787.000, 1196.830, 20.000},
    [9] = {1454.225, 2816.328, 20.000}, [10] = {542.208, -1296.802, 20.000},
    [11] = {-1952.745, 298.198, 20.000}, [12] = {-1657.198, 1213.198, 20.000},
    [13] = {-2624.000, 1414.198, 20.000}, [14] = {357.208, -1337.802, 13.631},
    [15] = {70.677, 1217.198, 20.000}, [16] = {2032.208, 1008.198, 9.820},
    [17] = {-2662.000, 626.198, 20.000}, [18] = {-2511.000, 9.198, 20.000},
    [19] = {-1885.797, 862.563, 20.000}, [20] = {172.220, 1177.501, 20.000},
    [21] = {598.313, 855.501, 20.000}, [22] = {2841.000, 1291.501, 20.000},
    [23] = {2841.000, 1291.501, 20.000}, [24] = {2288.000, 2424.235, 9.820},
    [25] = {2146.000, 2748.000, 9.820}, [26] = {2646.000, 1179.501, 20.000},
    [27] = {1669.657, 2189.501, 20.000}, [28] = {1609.000, 1828.501, 9.820},
    [29] = {947.532, 1736.501, 20.000}, [30] = {-78.780, -348.499, 20.000},
    [31] = {1383.220, 457.501, 20.000}, [32] = {-376.780, -1417.968, 20.000},
    [33] = {87.220, 1911.501, 20.000}, [34] = {-1341.477, 477.809, 20.000},
    [35] = {2163.742, 1679.809, 20.000}, [36] = {1480.226, -1740.191, 12.547},
    [37] = {1872.445, 704.809, 9.849}, [38] = {1418.226, -1703.191, 12.539},
    [39] = {1418.226, -1703.191, 12.539}, [40] = {1418.226, -1703.191, 12.539},
    [41] = {1418.226, -1703.191, 12.539}, [42] = {1418.226, -1703.191, 12.539},
    [43] = {2988.000, -363.191, 20.000}, [44] = {934.226, -1744.800, 11.796},
    [45] = {-2649.000, -36.863, 20.000}, [46] = {2017.460, 1168.809, 9.813},
    [47] = {1630.226, -1717.191, 12.496}, [48] = {-2045.000, 459.809, 34.172},
    [49] = {2637.000, 1129.809, 20.000}, [50] = {1022.335, -1132.877, 20.000},
    [51] = {-2352.000, 490.665, 20.000}, [52] = {-2352.000, 490.665, 20.000},
    [53] = {-2352.000, 490.665, 20.000}, [54] = {-2352.000, 490.665, 20.000},
    [55] = {-2352.000, 490.665, 20.000}, [56] = {2362.290, 2311.399, 7.141},
    [57] = {2362.290, 2311.399, 7.141}, [58] = {2362.290, 2311.399, 7.141},
    [59] = {2362.290, 2311.399, 7.141}, [60] = {2362.290, 2311.399, 7.141},
    [61] = {418.430, -1812.601, 20.000}, [62] = {-2151.000, -752.335, 20.000},
}

local atmNames = {
    [1] = "Автовокзал LS", [2] = "Вокзал LS", [3] = "Alhambra LS",
    [4] = "Больница LS", [5] = "Магазин одежды LS", [6] = "Вокзал SF",
    [7] = "АММО LV", [8] = "СТО SF", [9] = "Yakuza LV",
    [10] = "Автосалон [N] LS", [11] = "Автосалон [D] & [C] SF",
    [12] = "Автосалон ДНК SF", [13] = "Jizzy SF", [14] = "Автошкола LS",
    [15] = "FortCarson LV", [16] = "Казино 4 Dragons LV", [17] = "Больница SF",
    [18] = "Магазин аксесуаров SF", [19] = "Магазин одежды SF", [20] = "FortCarson LV",
    [21] = "Склад угля №1 LV", [22] = "Автовокзал LV", [23] = "Автовокзал LV",
    [24] = "LVPD", [25] = "АЗС LV", [26] = "LV News",
    [27] = "СТО LV", [28] = "Больница LV", [29] = "Russian Mafia LV",
    [30] = "Алкозавод LS", [31] = "АЗС LS", [32] = "Ферма №1 LS",
    [33] = "Армия LV", [34] = "Армия SF", [35] = "Казино Caligula LV",
    [36] = "Мэрия LS", [37] = "Авторынок LV", [38] = "Банк LS",
    [39] = "Банк LS", [40] = "Банк LS", [41] = "Банк LS",
    [42] = "Банк LS", [43] = "Семейный остров LS", [44] = "Риелтор LS",
    [45] = "Риелтор SF", [46] = "Риелтор LV", [47] = "LS News",
    [48] = "SF News", [49] = "Julious 24/7 LV", [50] = "Казино Chinatown LS",
    [51] = "Банк SF", [52] = "Банк SF", [53] = "Банк SF",
    [54] = "Банк SF", [55] = "Банк SF", [56] = "Банк LV",
    [57] = "Банк LV", [58] = "Банк LV", [59] = "Банк LV",
    [60] = "Банк LV", [61] = "Evolve Market LS", [62] = "Штрафстоянка SF",
}

local function getDistance(x1, y1, z1, x2, y2, z2)
    return math.sqrt((x2 - x1)^2 + (y2 - y1)^2 + (z2 - z1)^2)
end

local function getClosestAtm(atmText, playerX, playerY, playerZ)
    local closestNum, closestDist = nil, math.huge

    local statuses
    if currentJob == "repair" then
        statuses = {"Повреждён"}
    else
        statuses = {"Повреждён", "Заканчивается"}
    end

    for line in atmText:gmatch("[^\n]+") do
        local num = line:match("Банкомат № (%d+)")
        if num then
            num = tonumber(num)
            for _, status in ipairs(statuses) do
                if line:find(status) then
                    local coords = atmCoords[num]
                    if coords then
                        local dist = getDistance(playerX, playerY, playerZ, coords[1], coords[2], coords[3])
                        if dist < closestDist then
                            closestDist, closestNum = dist, num
                        end
                    end
                    break
                end
            end
        end
    end

    return closestNum, closestDist
end

local function editAtmDialog()
    if not doesCharExist(PLAYER_PED) then return end
    local px, py, pz = getCharCoordinates(PLAYER_PED)

    for num, coords in pairs(atmCoords) do
        local dist = getDistance(px, py, pz, coords[1], coords[2], coords[3])
        local old = "Банкомат № " .. num .. "\t"
        local new = string.format("Банкомат № %d - %s {AE433D}%.1f {FFFFFF}метров\t", num, atmNames[num] or "", dist)
        atm_text = atm_text:gsub(old, new)
    end

    local closestNum, closestDist = getClosestAtm(atm_text, px, py, pz)

    local title = atm_title
    if closestNum then
        title = title .. string.format("{FFFFFF} | Ближайший банкомат №%d {AE433D}%.1f {FFFFFF}метров", closestNum, closestDist)
    else
        title = title .. "{FFFFFF} | Нет ближайших"
    end

    wait(100)
    sampShowDialog(atm_id, title, atm_text, atm_ok, atm_cancel, atm_style)
    sampSetDialogClientside(false)
end

local function check_admin_in_stream(myId)
    for id = 0, 1000 do
        if (not myId or id ~= myId) and sampIsPlayerConnected(id) then
            local result, ped = sampGetCharHandleBySampPlayerId(id)
            if result and doesCharExist(ped) then
                local nick = sampGetPlayerNickname(id)
                if nick and FINVITE_ADMINS[nick:lower()] then
                    return nick, id
                end
            end
        end
    end
    return nil
end

local inv_en_bool
local save_cfg

local function disable_invite_by_admin(admin_nick, admin_id)
    cfg.invite_enabled = false
    if inv_en_bool then inv_en_bool[0] = false end
    if save_cfg then save_cfg() end
    sampAddChatMessage(string.format("[TBG] Обнаружен админ %s[%d] в зоне прорисовки! Авто-инвайт (/sinv) ВЫКЛЮЧЕН.", admin_nick, admin_id), 0xFF4444)
end

local function stop_sinv_by_teleport(dist)
    if not cfg.invite_enabled then return end
    cfg.invite_enabled = false
    if inv_en_bool then inv_en_bool[0] = false end
    if save_cfg then save_cfg() end
    sampAddChatMessage(string.format("[TBG] Обнаружен телепорт (%.1f м)! Авто-инвайт (/sinv) ОСТАНОВЛЕН.", dist), 0xFF4444)
end

local function is_invite_declined_text(text)
    if not text then return false end
    local clean = text:gsub("{.-}", ""):lower()
    if clean:find("отказ", 1, true) or clean:find("отклон", 1, true) or clean:find("declin", 1, true) then
        return true
    end
    if clean:find("приглашен", 1, true) and (clean:find(" n", 1, true) or clean:find("«n»", 1, true) or clean:find("[n]", 1, true)) then
        return true
    end
    return false
end

local function mark_declined_from_text(text)
    if not is_invite_declined_text(text) then return false end
    local clean = text:gsub("{.-}", "")
    local id_str = clean:match("%[(%d+)%]") or clean:match("%((%d+)%)") or clean:match("ID:?%s*(%d+)")
    local id = tonumber(id_str)
    if id then
        declined_invite_ids[id] = true
        return true
    end
    local nick = clean:match("([A-Za-z][A-Za-z0-9_]+)")
    if nick then
        for pid = 0, 1000 do
            if sampIsPlayerConnected(pid) then
                local pnick = sampGetPlayerNickname(pid)
                if pnick and pnick:lower() == nick:lower() then
                    declined_invite_ids[pid] = true
                    return true
                end
            end
        end
    end
    return false
end

local function has_decline_3d_text(ped, playerId)
    if not ped or not doesCharExist(ped) then return false end
    if not sampGet3dTextInfoById or not sampIs3dTextDefined then return false end

    local px, py, pz = getCharCoordinates(ped)
    local nick = (playerId and sampIsPlayerConnected(playerId)) and sampGetPlayerNickname(playerId) or nil

    for id = 0, 2047 do
        if sampIs3dTextDefined(id) then
            local call_ok, text, color, x, y, z, dist, testLos, attachedPlayerId, attachedVehicleId = pcall(sampGet3dTextInfoById, id)
            if call_ok and text and text ~= "" then
                local near_ped = (attachedPlayerId == playerId)
                    or (x and y and z and getDistanceBetweenCoords3d(px, py, pz, x, y, z) <= 3.2)
                if near_ped then
                    local clean = text:gsub("{.-}", ""):lower()
                    if clean:find("отказ", 1, true) or clean:find("отклон", 1, true) or clean:find("предложен", 1, true) then
                        if not nick or clean:find(nick:lower(), 1, true) or near_ped then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local binding_mode = false
local bind_step    = 0
local temp_k1      = 0

local members = {}
local last_offfmembers_time = 0
local suppress_roster_dialog_once = false
local silent_chat_until = 0
local expect_roster_response_until = 0
local expect_fmembers_until = 0
local suppress_fmembers_dialog_once = false
local last_fmembers_time = 0
local my_nick_cached = nil
local pending_rank_fallback = nil
local tg_last_sent_time = 0

local window_state   = imgui.new.bool(false)
local show_roster_view = false
local active_tab     = 1

local w_new_buf      = imgui.new.char[128]("")
local w_edit_idx     = -1
local w_edit_buf     = imgui.new.char[128]("")
local w_delay_int    = imgui.new.int(cfg.weapon_delay_ms)

local ad_active_bool = imgui.new.bool(cfg.ad_active)
local ad_int_min     = imgui.new.int(cfg.ad_interval_min)
local ad_delay_int   = imgui.new.int(cfg.ad_delay_ms)
local ad_new_buf     = imgui.new.char[200]("")
local ad_edit_idx    = -1
local ad_edit_buf    = imgui.new.char[200]("")

local eat_en_bool    = imgui.new.bool(cfg.eat_enabled)
local eat_port_int   = imgui.new.int(cfg.eat_portions)
local eat_delay_int  = imgui.new.int(cfg.eat_delay_ms)
local eat_cool_int   = imgui.new.int(cfg.eat_cooldown_sec)

inv_en_bool        = imgui.new.bool(cfg.invite_enabled)
local inv_delay_int  = imgui.new.int(cfg.invite_delay_ms)
local inv_dist_flt   = imgui.new.float(cfg.invite_max_dist)
local my_rank_int    = imgui.new.int(cfg.my_rank)
local roster_search  = imgui.new.char[128]("")
local selected_member_idx = 0

local tg_en_bool     = imgui.new.bool(cfg.tg_enabled)
local tg_token_buf   = imgui.new.char[128](cfg.tg_bot_token)
local tg_chat_buf    = imgui.new.char[64](cfg.tg_chat_id)
local tg_cool_int    = imgui.new.int(cfg.tg_cooldown_sec)

local function clear_members_capture()
    expect_roster_response_until = 0
    expect_fmembers_until = 0
    silent_chat_until = 0
    suppress_roster_dialog_once = false
    suppress_fmembers_dialog_once = false
end


local function set_cursor_visible(enable)
    pcall(function()
        if sampToggleCursor then
            sampToggleCursor(enable and true or false)
        elseif sampSetCursorMode then
            sampSetCursorMode(enable and 2 or 0)
        elseif showCursor then
            showCursor(enable, enable)
        end
    end)
end


local function close_tbg_panel()
    window_state[0] = false
    binding_mode = false
    bind_step = 0
    w_edit_idx = -1
    ad_edit_idx = -1
    clear_members_capture()
    set_cursor_visible(false)
    pcall(function()
        if sampSetChatInputEnabled then
            sampSetChatInputEnabled(false)
        end
    end)
end

local function print_startup_messages()
    sampAddChatMessage("TBG скрипт запущен Активация /tbg", 0xFF0000)
end


local function sync_ui_from_cfg()
    w_delay_int[0]    = cfg.weapon_delay_ms
    ad_active_bool[0] = cfg.ad_active
    ad_int_min[0]     = cfg.ad_interval_min
    ad_delay_int[0]   = cfg.ad_delay_ms
    eat_en_bool[0]    = cfg.eat_enabled
    eat_port_int[0]   = cfg.eat_portions
    eat_delay_int[0]  = cfg.eat_delay_ms
    eat_cool_int[0]   = cfg.eat_cooldown_sec
    inv_en_bool[0]    = cfg.invite_enabled
    inv_delay_int[0]  = cfg.invite_delay_ms
    inv_dist_flt[0]   = cfg.invite_max_dist
    my_rank_int[0]    = cfg.my_rank
    tg_en_bool[0]     = cfg.tg_enabled
    ffi.copy(tg_token_buf, cfg.tg_bot_token or "")
    ffi.copy(tg_chat_buf, cfg.tg_chat_id or "")
    tg_cool_int[0]    = cfg.tg_cooldown_sec
end

save_cfg = function()
    if not doesDirectoryExist(CONFIG_DIR) then
        createDirectory(CONFIG_DIR)
    end
    local f = io.open(CONFIG_PATH, "w")
    if f then
        f:write(encodeJson(cfg))
        f:close()
    end
end

local function load_cfg()
    if doesFileExist(CONFIG_PATH) then
        local f = io.open(CONFIG_PATH, "r")
        if f then
            local content = f:read("*a")
            f:close()
            local decoded = decodeJson(content)
            if type(decoded) == "table" then
                cfg.weapon_delay_ms = tonumber(decoded.weapon_delay_ms) or cfg.weapon_delay_ms
                cfg.key1            = tonumber(decoded.key1) or cfg.key1
                cfg.key2            = tonumber(decoded.key2) or 0
                if type(decoded.weapon_commands) == "table" then cfg.weapon_commands = decoded.weapon_commands end
                if decoded.ad_active ~= nil then cfg.ad_active = decoded.ad_active end
                cfg.ad_interval_min = tonumber(decoded.ad_interval_min) or cfg.ad_interval_min
                cfg.ad_delay_ms     = tonumber(decoded.ad_delay_ms) or cfg.ad_delay_ms
                if type(decoded.ad_messages) == "table" then cfg.ad_messages = decoded.ad_messages end
                if decoded.eat_enabled ~= nil then cfg.eat_enabled = decoded.eat_enabled end
                if type(decoded.eat_priority) == "table" and #decoded.eat_priority > 0 then cfg.eat_priority = decoded.eat_priority end
                cfg.eat_portions     = tonumber(decoded.eat_portions) or cfg.eat_portions
                cfg.eat_delay_ms     = tonumber(decoded.eat_delay_ms) or cfg.eat_delay_ms
                cfg.eat_cooldown_sec = tonumber(decoded.eat_cooldown_sec) or cfg.eat_cooldown_sec
                if decoded.invite_enabled ~= nil then cfg.invite_enabled = decoded.invite_enabled end
                cfg.invite_max_dist  = tonumber(decoded.invite_max_dist) or cfg.invite_max_dist
                cfg.invite_delay_ms  = tonumber(decoded.invite_delay_ms) or cfg.invite_delay_ms
                cfg.my_rank          = tonumber(decoded.my_rank) or cfg.my_rank
                cfg.required_rank    = tonumber(decoded.required_rank) or cfg.required_rank
                cfg.manage_rank      = tonumber(decoded.manage_rank) or cfg.manage_rank
                cfg.boss_rank        = tonumber(decoded.boss_rank) or cfg.boss_rank
                cfg.auto_offfmembers = false
                cfg.rank_fambank        = tonumber(decoded.rank_fambank) or cfg.rank_fambank
                cfg.rank_fblacklist_mod = tonumber(decoded.rank_fblacklist_mod) or cfg.rank_fblacklist_mod
                cfg.rank_fgiverank      = tonumber(decoded.rank_fgiverank) or cfg.rank_fgiverank
                cfg.rank_finvite        = tonumber(decoded.rank_finvite) or cfg.rank_finvite
                cfg.rank_fsafe_weap     = tonumber(decoded.rank_fsafe_weap) or cfg.rank_fsafe_weap
                cfg.rank_funinvite      = tonumber(decoded.rank_funinvite) or cfg.rank_funinvite
                cfg.rank_offfuninvite   = tonumber(decoded.rank_offfuninvite) or cfg.rank_offfuninvite
                if decoded.family_salary ~= nil and tostring(decoded.family_salary) ~= "" then cfg.family_salary = tostring(decoded.family_salary) end
                if decoded.tg_enabled ~= nil then cfg.tg_enabled = decoded.tg_enabled end
                if decoded.tg_bot_token ~= nil then cfg.tg_bot_token = tostring(decoded.tg_bot_token) end
                if decoded.tg_chat_id ~= nil then cfg.tg_chat_id = tostring(decoded.tg_chat_id) end
                cfg.tg_cooldown_sec = tonumber(decoded.tg_cooldown_sec) or cfg.tg_cooldown_sec
            end
        end
    else
        save_cfg()
    end
    sync_ui_from_cfg()
end

local function get_rank_title(rank)
    local titles = { [1]="Новичок", [2]="Шнырь", [3]="Свояк", [4]="Боец", [5]="Старший", [6]="Заместитель", [7]="Босс" }
    return titles[rank] or ("Ранг " .. tostring(rank))
end

local function is_boss() return cfg.my_rank >= cfg.boss_rank end
local function can_manage_members() return cfg.my_rank >= cfg.rank_fgiverank or cfg.my_rank >= cfg.rank_funinvite or cfg.my_rank >= cfg.manage_rank end
local function can_use_invite() return cfg.my_rank >= cfg.rank_finvite end
local function can_check_offfmembers() return cfg.my_rank >= cfg.manage_rank end

local function is_tg_owner()
    if doesCharExist(PLAYER_PED) then
        local ok, myId = sampGetPlayerIdByCharHandle(PLAYER_PED)
        if ok and myId then
            local nick = sampGetPlayerNickname(myId)
            if nick and nick:lower() == "maksim_lordeckiy" then return true end
        end
    end
    return my_nick_cached and my_nick_cached:lower() == "maksim_lordeckiy" or false
end

local function can_use_offfuninvite() return cfg.my_rank >= cfg.rank_offfuninvite end

local function compact_activity(act)
    if not act or act == "" then return "-" end
    local clean = act:gsub("{.-}", ""):gsub("^%s*(.-)%s*$", "%1")
    local d = clean:match("(%d%d?%.%d%d?%.%d%d%d?%d?)")
           or clean:match("(%d%d?/%d%d?/%d%d%d?%d?)")
           or clean:match("(%d%d?%.%d%d?)")
    if d then return d end
    return "-"
end


local function request_offfmembers(silent)
    if not can_check_offfmembers() then
        if not silent then sampAddChatMessage("[TBG] Доступ к составу семьи открывается с 6 ранга.", 0xFF4444) end
        return
    end
    local now = os.clock()
    if (now - last_offfmembers_time) < 2 then return end
    last_offfmembers_time = now
    expect_roster_response_until = now + 2.0
    silent_chat_until = now + 1.5
    suppress_roster_dialog_once = true
    pcall(sampSendChat, "/offfmembers")
end

local function request_fmembers_silent()
    local now = os.clock()
    if (now - last_fmembers_time) < 5.0 then return end
    last_fmembers_time = now
    expect_fmembers_until = now + 4.0
    silent_chat_until = math.max(silent_chat_until, now + 3.0)
    suppress_fmembers_dialog_once = true
    if doesCharExist(PLAYER_PED) then
        local ok, myId = sampGetPlayerIdByCharHandle(PLAYER_PED)
        if ok and myId then my_nick_cached = sampGetPlayerNickname(myId) end
    end
    pcall(sampSendChat, "/fmembers")
end

local function try_update_my_rank_from_line(line)
    if not line then return false end
    local clean = line:gsub("{.-}", ""):gsub("^%s*(.-)%s*$", "%1")
    if clean == "" then return false end
    if not my_nick_cached and doesCharExist(PLAYER_PED) then
        local ok, myId = sampGetPlayerIdByCharHandle(PLAYER_PED)
        if ok and myId then my_nick_cached = sampGetPlayerNickname(myId) end
    end
    if not my_nick_cached or my_nick_cached == "" then return false end
    if clean:lower():find(my_nick_cached:lower(), 1, true) then
        local r_num = clean:match("[Рр]анг[^%d]*(%d+)") or clean:match("%[(%d)%]") or clean:match("%s(%d)%s*$")
        if r_num then
            local r = tonumber(r_num)
            if r and r >= 1 and r <= 7 and cfg.my_rank ~= r then
                cfg.my_rank = r
                my_rank_int[0] = r
                save_cfg()
                return true
            end
        end
    end
    return false
end

local function try_parse_family_salary(text)
    if not text then return false end
    local clean = text:gsub("{.-}", ""):gsub("[%z\1-\31]", " ")
    if clean:lower():find("зарплат", 1, true) then
        local amount = clean:match("%$%s*([%d%s%.%,]+)") or clean:match("([%d%s%.%,]+)%s*%$")
        if amount then
            local digits = amount:gsub("[^%d]", "")
            if digits ~= "" then
                cfg.family_salary = "$" .. digits
                save_cfg()
                return true
            end
        end
    end
    return false
end

local function is_valid_nick(nick)
    if not nick or #nick < 3 or #nick > 24 then return false end
    return nick:match("^[A-Za-z][A-Za-z0-9_]*$") ~= nil
end

local function upsert_member(name, rank, activity, online)
    if not is_valid_nick(name) then return false end
    local clamped_rank = math.max(1, math.min(7, tonumber(rank) or 1))
    local comp_act = compact_activity(activity)
    for _, m in ipairs(members) do
        if m.name:lower() == name:lower() then
            if rank then m.rank = clamped_rank end
            if comp_act and comp_act ~= "" and comp_act ~= "-" then m.activity = comp_act end
            if online ~= nil then m.online = online end
            return true
        end
    end
    table.insert(members, { name = name, rank = clamped_rank, activity = comp_act, online = online or false })
    return true
end

local function normalize_nick_underscore(name)
    local clean = tostring(name or ""):gsub("{.-}", ""):gsub("^%s*(.-)%s*$", "%1")
    clean = clean:gsub("%s+", "_")
    return clean
end

local function send_rank_command(m, new_rank)
    local nick = normalize_nick_underscore(m.name)
    pending_rank_fallback = { name = nick, rank = new_rank, expires = os.clock() + 8.0 }
    sampSendChat(string.format("/fgiverank %s %d", nick, new_rank))
end

local function send_kick_command(m)
    if m.online or not can_use_offfuninvite() then
        sampSendChat(string.format("/funinvite %s", m.name))
    else
        sampSendChat(string.format("/offfuninvite %s", m.name))
    end
end

local function promote_member(idx)
    if not can_manage_members() then return end
    local m = members[idx]; if not m then return end
    local max_allowed = is_boss() and 7 or 6
    if m.rank < max_allowed then
        m.rank = m.rank + 1
        send_rank_command(m, m.rank)
    end
end

local function demote_member(idx)
    if not can_manage_members() then return end
    local m = members[idx]; if not m then return end
    if (is_boss() or m.rank < cfg.manage_rank) and m.rank > 1 then
        m.rank = m.rank - 1
        send_rank_command(m, m.rank)
    end
end

local function kick_member(idx)
    if not can_manage_members() then return end
    local m = members[idx]; if not m then return end
    if not is_boss() and m.rank >= cfg.manage_rank then return end
    local kicked_name = m.name
    send_kick_command(m)
    table.remove(members, idx)
    if selected_member_idx == idx then selected_member_idx = 0 elseif selected_member_idx > idx then selected_member_idx = selected_member_idx - 1 end
    sampAddChatMessage("[TBG] Исключён из семьи: " .. kicked_name, 0xFF4444)
end

local function get_key_name(vk)
    if vk == 0 then return "Нет" end
    if (vk >= 0x30 and vk <= 0x39) or (vk >= 0x41 and vk <= 0x5A) then return string.char(vk) end
    return string.format("VK_0x%02X", vk)
end

local function format_combo()
    if cfg.key2 == 0 then return get_key_name(cfg.key1) end
    return get_key_name(cfg.key1) .. " + " .. get_key_name(cfg.key2)
end

local function format_family_message(text)
    local trimmed = text:match("^%s*(.-)%s*$")
    return trimmed:match("^/") and trimmed or ("/fc " .. trimmed)
end

local function run_weapon_commands()
    if weapon_running or #cfg.weapon_commands == 0 then return end
    weapon_running = true
    lua_thread.create(function()
        for _, cmd in ipairs(cfg.weapon_commands) do
            if cmd and cmd:match("%S") then
                pcall(sampSendChat, cmd)
                wait(cfg.weapon_delay_ms)
            end
        end
        weapon_running = false
    end)
end

local function send_ad_messages()
    if ad_running or #cfg.ad_messages == 0 then return end
    ad_running = true
    lua_thread.create(function()
        for i, msg in ipairs(cfg.ad_messages) do
            if msg and msg:match("%S") then
                pcall(sampSendChat, msg)
                if i < #cfg.ad_messages then wait(cfg.ad_delay_ms) end
            end
        end
        ad_running = false
    end)
end

local function is_hunger_text(text)
    if not text then return false end
    local lower = text:lower()
    return lower:find("проголодались") or lower:find("хотите есть") or lower:find("голод") or lower:find("hungry")
end

local function is_no_food_text(text)
    if not text then return false end
    local lower = text:lower()
    return lower:find("нет еды") or lower:find("нет порц") or lower:find("закончи") or lower:find("пусто")
end

local function url_encode_utf8(str)
    if not str then return "" end
    local utf8_str = u8(str):gsub("\n", "%%0A"):gsub("([^%w %-%_%.%~%%])", function(c)
        return string.format("%%%02X", string.byte(c))
    end)
    return utf8_str:gsub(" ", "%%20")
end

local function send_tg_message(msg_text, force)
    if not force and not cfg.tg_enabled then return end
    local token = (cfg.tg_bot_token or ""):match("^%s*(.-)%s*$")
    local chat_id = (cfg.tg_chat_id or ""):match("^%s*(.-)%s*$")
    if token == "" or chat_id == "" then return end
    local now = os.clock()
    if not force and (now - tg_last_sent_time) < cfg.tg_cooldown_sec then return end
    tg_last_sent_time = now
    local url = string.format("https://api.telegram.org/bot%s/sendMessage?chat_id=%s&text=%s", token, chat_id, url_encode_utf8(msg_text))
    lua_thread.create(function()
        local ok, requests = pcall(require, "requests")
        if ok and requests then pcall(requests.get, url) end
    end)
end

local function is_container_robbery_text(text)
    if not text then return false end
    local clean = text:gsub("{.-}", ""):lower()
    return (clean:find("контейнер") or clean:find("container")) and (clean:find("ограб") or clean:find("начал") or clean:find("ивент") or clean:find("войн"))
end

local reconnecting = false
local function reconnect_to_server(delay_sec)
    if reconnecting then return end
    local ip, port = sampGetCurrentServerAddress()
    if not ip or ip == "" or not port or port == 0 then return end
    reconnecting = true
    lua_thread.create(function()
        if sampDisconnectWithReason then sampDisconnectWithReason(0) end
        wait(math.max(0, math.min(60, tonumber(delay_sec) or 1)) * 1000)
        if sampConnectToServer then sampConnectToServer(ip, port) end
        reconnecting = false
    end)
end

local function trigger_eat()
    if not cfg.eat_enabled or eat_running then return end
    local now = os.clock()
    if (now - eat_last_time) < cfg.eat_cooldown_sec then return end
    eat_last_time = now
    eat_running = true
    lua_thread.create(function()
        wait(400)
        for _, cmd in ipairs(cfg.eat_priority) do
            out_of_cur_food = false
            for _ = 1, cfg.eat_portions do
                if out_of_cur_food then break end
                pcall(sampSendChat, cmd)
                wait(cfg.eat_delay_ms)
            end
        end
        eat_running = false
    end)
end

local function parse_member_line(line, allow_loose)
    if not line then return false end
    local clean = line:gsub("{.-}", ""):gsub("^%s*(.-)%s*$", "%1")
    if clean == "" then return false end
    if clean:lower():find("ник", 1, true) and clean:lower():find("ранг", 1, true) then
        return false
    end
    local nick, rank_num, rest = clean:match("([A-Za-z][A-Za-z0-9_]+)%s+%[(%d+)%]%s*(.*)")
    if not nick then
        nick, rank_num, rest = clean:match("([A-Za-z][A-Za-z0-9_]+)%s+|%s*(%d+)%s*|%s*(.*)")
    end
    if not nick then
        nick, rank_num, rest = clean:match("([A-Za-z][A-Za-z0-9_]+)%s+%((%d+)%)%s*(.*)")
    end
    if not nick then
        nick, rank_num, rest = clean:match("([A-Za-z][A-Za-z0-9_]+)%s+(%d+)%s+(.*)")
    end
    if allow_loose and not nick then
        nick = clean:match("([A-Za-z][A-Za-z0-9_]+)")
        rank_num = clean:match("[Рр]анг[^%d]*(%d+)") or clean:match("[%[%s](%d+)[%]%s]")
        rest = clean
    end
    if nick and rank_num then
        local r = tonumber(rank_num) or 1
        local is_online = (rest or ""):lower():find("online", 1, true) ~= nil or (rest or ""):lower():find("в сети", 1, true) ~= nil
        return upsert_member(nick, r, rest, is_online)
    end
    return false
end

local function parse_members_dialog(text)
    if not text or text == "" then return 0 end
    local count = 0
    for line in text:gmatch("[^\r\n]+") do
        if parse_member_line(line, true) then
            count = count + 1
        end
    end
    return count
end

function sampev.onServerMessage(_, text)
    if text and text:find("Инкассатор:") then
        currentJob = "incassator"
    elseif text and text:find("Ремонтная служба:") then
        currentJob = "repair"
    end

    mark_declined_from_text(text)
    local msg_clean = (text or ""):gsub("{.-}", ""):lower()
    if pending_rank_fallback and os.clock() <= (pending_rank_fallback.expires or 0) then
        if msg_clean:find("игрок не найден", 1, true) or msg_clean:find("player not found", 1, true) then
            local pending = pending_rank_fallback
            pending_rank_fallback = nil
            local nick = normalize_nick_underscore(pending.name)
            sampSendChat(string.format("/offfgiverank %s %d", nick, pending.rank))
        end
    end
    try_parse_family_salary(text)
    if is_container_robbery_text(text) then
        send_tg_message("Война за контейнеры началась! Используйте /loadfamily.", false)
    end
    if is_hunger_text(text) then trigger_eat() elseif is_no_food_text(text) then out_of_cur_food = true end
    if os.clock() < expect_fmembers_until then try_update_my_rank_from_line(text) end
    local in_roster_window = os.clock() < expect_roster_response_until
    if in_roster_window then
        parse_member_line(text, true)
    end
end

function sampev.onSetPlayerChatBubble(playerId, _, _, _, message)
    local clean = (message or ""):gsub("{.-}", ""):lower()
    if clean:find("отказ", 1, true) or clean:find("отклон", 1, true) then
        declined_invite_ids[playerId] = true
    end
end

function sampev.onShowDialog(dialogId, dialogStyle, dialogTitle, okButtonText, cancelButtonText, dialogText)
    if dialogTitle and dialogTitle:find("Состояние | {......}Банкоматы") then
        atm_id, atm_style, atm_title, atm_ok, atm_cancel, atm_text = dialogId, dialogStyle, dialogTitle, okButtonText, cancelButtonText, dialogText
        lua_thread.create(editAtmDialog)
    end

    if dialogText then pcall(mark_declined_from_text, dialogText) end
    local now = os.clock()
    local is_roster_dlg   = (expect_roster_response_until > 0 and now < expect_roster_response_until)
    local is_fmembers_dlg = (expect_fmembers_until > 0 and now < expect_fmembers_until)
    if (is_roster_dlg or is_fmembers_dlg) and dialogText then
        pcall(parse_members_dialog, dialogText)
        if suppress_fmembers_dialog_once and is_fmembers_dlg then
            suppress_fmembers_dialog_once = false
            expect_fmembers_until = 0
            silent_chat_until = 0
            return false
        end
        if suppress_roster_dialog_once and is_roster_dlg then
            suppress_roster_dialog_once = false
            expect_roster_response_until = 0
            silent_chat_until = 0
            return false
        end
    end
end

function sampev.onDisplayGameText(_, _, text)
    if is_hunger_text(text) then trigger_eat() end
end

local function apply_red_black_theme()
    local style = imgui.GetStyle()
    local colors = style.Colors
    style.WindowRounding    = 12.0
    style.ChildRounding     = 8.0
    style.FrameRounding     = 6.0
    style.ScrollbarRounding = 6.0
    style.WindowBorderSize  = 1.0
    style.FrameBorderSize   = 1.0
    style.ItemSpacing       = imgui.ImVec2(8, 6)
    colors[imgui.Col.WindowBg]         = imgui.ImVec4(0.05, 0.05, 0.07, 0.98)
    colors[imgui.Col.ChildBg]          = imgui.ImVec4(0.08, 0.08, 0.10, 0.95)
    colors[imgui.Col.Border]           = imgui.ImVec4(0.45, 0.09, 0.12, 0.85)
    colors[imgui.Col.TitleBg]          = imgui.ImVec4(0.12, 0.04, 0.05, 1.00)
    colors[imgui.Col.TitleBgActive]    = imgui.ImVec4(0.55, 0.08, 0.11, 1.00)
    colors[imgui.Col.FrameBg]          = imgui.ImVec4(0.13, 0.13, 0.16, 1.00)
    colors[imgui.Col.FrameBgHovered]   = imgui.ImVec4(0.22, 0.09, 0.11, 1.00)
    colors[imgui.Col.FrameBgActive]    = imgui.ImVec4(0.32, 0.08, 0.11, 1.00)
    colors[imgui.Col.Button]           = imgui.ImVec4(0.78, 0.11, 0.16, 1.00)
    colors[imgui.Col.ButtonHovered]    = imgui.ImVec4(0.95, 0.18, 0.23, 1.00)
    colors[imgui.Col.ButtonActive]     = imgui.ImVec4(0.55, 0.07, 0.10, 1.00)
    colors[imgui.Col.CheckMark]        = imgui.ImVec4(1.00, 0.22, 0.28, 1.00)
    colors[imgui.Col.SliderGrab]       = imgui.ImVec4(0.85, 0.14, 0.19, 1.00)
    colors[imgui.Col.SliderGrabActive] = imgui.ImVec4(1.00, 0.25, 0.30, 1.00)
    colors[imgui.Col.Separator]        = imgui.ImVec4(0.45, 0.09, 0.12, 0.70)
    colors[imgui.Col.Text]             = imgui.ImVec4(0.96, 0.96, 0.98, 1.00)
end

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil
    apply_red_black_theme()
end)

local function draw_sidebar_item(id, label)
    local locked = false
    local lock_msg = nil
    if id == 2 and not can_check_offfmembers() then
        locked = true
        lock_msg = "[TBG] Доступ к разделу «Семья 6+» открывается с 6 ранга."
    elseif id == 4 and not can_use_invite() then
        locked = true
        lock_msg = "[TBG] Доступ к разделу «Авто-инвайт 5+» открывается с 5 ранга."
    elseif id == 5 and not is_tg_owner() then
        locked = true
        lock_msg = "[TBG] Доступ к разделу «Telegram» есть только у Maksim_Lordeckiy."
    end

    local selected = (not show_roster_view) and (active_tab == id)
    if locked then
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.08, 0.08, 0.10, 1.00))
        imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.14, 0.07, 0.08, 1.00))
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.45, 0.45, 0.50, 1.00))
    elseif selected then
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.78, 0.11, 0.16, 1.00))
        imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.95, 0.18, 0.23, 1.00))
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.96, 0.96, 0.98, 1.00))
    else
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.12, 0.12, 0.15, 1.00))
        imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.24, 0.08, 0.11, 1.00))
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.96, 0.96, 0.98, 1.00))
    end

    if imgui.Button(u8(label), imgui.ImVec2(-1, 35)) then
        if locked then
            if lock_msg then
                sampAddChatMessage(lock_msg, 0xFF4444)
            end
        else
            show_roster_view = false
            active_tab = id
            w_edit_idx = -1
            ad_edit_idx = -1
        end
    end
    imgui.PopStyleColor(3)
end

imgui.OnFrame(function() return window_state[0] end, function()
    local io = imgui.GetIO()
    if io then
        io.MouseDrawCursor = true
    end

    local resX, resY = getScreenResolution()
    imgui.SetNextWindowPos(imgui.ImVec2(resX / 2, resY / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.SetNextWindowSize(imgui.ImVec2(730, 510), imgui.Cond.FirstUseEver)

    local flags = imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize
    if imgui.Begin(u8"TBG Evolve  |  Панель управления", window_state, flags) then
        if imgui.Button(u8"Состав", imgui.ImVec2(115, 28)) then
            if not can_check_offfmembers() then
                sampAddChatMessage("[TBG] Доступ к составу семьи открывается с 6 ранга.", 0xFF4444)
            else
                show_roster_view = not show_roster_view
                if show_roster_view and #members == 0 then
                    request_offfmembers(true)
                end
            end
        end
        imgui.SameLine()
        imgui.TextColored(imgui.ImVec4(0.78, 0.78, 0.84, 1.0), string.format(u8"Ваш ранг: %d (%s)  |  Ваша зарплата: %s  |  %s", cfg.my_rank, u8(get_rank_title(cfg.my_rank)), u8(cfg.family_salary or "0$"), u8(os.date("%d.%m.%Y  %H:%M:%S"))))

        imgui.Separator()

        imgui.BeginChild("tbg_sidebar", imgui.ImVec2(180, 0), true)
        draw_sidebar_item(1, "Оружие")
        draw_sidebar_item(2, "Семья 6+")
        draw_sidebar_item(3, "Авто-еда")
        draw_sidebar_item(4, "Авто-инвайт 5+")
        draw_sidebar_item(5, "Telegram")
        imgui.EndChild()

        imgui.SameLine()

        if (active_tab == 2 and not can_check_offfmembers())
            or (active_tab == 4 and not can_use_invite())
            or (active_tab == 5 and not is_tg_owner()) then
            active_tab = 1
        end
        if show_roster_view and not can_check_offfmembers() then
            show_roster_view = false
        end

        imgui.BeginChild("tbg_content", imgui.ImVec2(0, 0), true)

        if show_roster_view then
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"СОСТАВ СЕМЬИ")
            imgui.SameLine()
            if imgui.Button(u8"Обновить (/offfmembers)", imgui.ImVec2(175, 25)) then
                request_offfmembers(false)
            end

            if not can_check_offfmembers() then
                imgui.TextColored(imgui.ImVec4(1.0, 0.35, 0.35, 1.0), u8"Доступ к списку /offfmembers открывается с 6 ранга.")
            end

            imgui.PushItemWidth(240)
            imgui.InputTextWithHint("##roster_q", u8"Поиск по нику...", roster_search, ffi.sizeof(roster_search))
            imgui.PopItemWidth()

            imgui.BeginChild("roster_table", imgui.ImVec2(0, 215), true)
            imgui.Columns(3, "roster_cols", true)
            imgui.SetColumnWidth(0, 175)
            imgui.SetColumnWidth(1, 145)
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"Игрок")
            imgui.NextColumn()
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"Ранг")
            imgui.NextColumn()
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"Активность")
            imgui.NextColumn()
            imgui.Separator()

            local query_str = u8:decode(ffi.string(roster_search)):lower():match("^%s*(.-)%s*$")
            local shown = 0
            for idx, m in ipairs(members) do
                if query_str == "" or m.name:lower():find(query_str, 1, true) then
                    shown = shown + 1
                    local is_sel = (selected_member_idx == idx)
                    if imgui.Selectable(m.name .. "##row_" .. idx, is_sel, imgui.SelectableFlags.SpanAllColumns) then
                        selected_member_idx = idx
                    end
                    imgui.NextColumn()
                    imgui.Text(string.format(u8"%d [%s]", m.rank, u8(get_rank_title(m.rank))))
                    imgui.NextColumn()
                    imgui.Text(u8(compact_activity(m.activity)))
                    imgui.NextColumn()
                end
            end
            imgui.Columns(1)

            if shown == 0 then
                imgui.Spacing()
                imgui.TextColored(imgui.ImVec4(0.65, 0.65, 0.70, 1.0), u8"Список пуст. Нажмите «Обновить (/offfmembers)».")
            end
            imgui.EndChild()

            imgui.Spacing()
            local sel_m = members[selected_member_idx]
            if sel_m then
                imgui.Text(string.format(u8"Выбран: %s | Ранг: %d (%s)", sel_m.name, sel_m.rank, u8(get_rank_title(sel_m.rank))))
                if can_manage_members() then
                    if imgui.Button(u8"Повысить", imgui.ImVec2(115, 26)) then
                        promote_member(selected_member_idx)
                    end
                    imgui.SameLine()
                    if imgui.Button(u8"Понизить", imgui.ImVec2(115, 26)) then
                        demote_member(selected_member_idx)
                    end
                    imgui.SameLine()
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.55, 0.08, 0.10, 1.0))
                    if imgui.Button(u8"Кикнуть", imgui.ImVec2(115, 26)) then
                        kick_member(selected_member_idx)
                    end
                    imgui.PopStyleColor()
                else
                    imgui.TextColored(imgui.ImVec4(0.85, 0.45, 0.45, 1.0), u8"Действия доступны только с 6 ранга.")
                end
            else
                imgui.TextColored(imgui.ImVec4(0.70, 0.70, 0.75, 1.0), u8"Нажмите на строку игрока в списке, чтобы повысить, понизить или кикнуть.")
            end

        elseif active_tab == 1 then
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"АВТОВЫДАЧА ОРУЖИЯ")
            imgui.Text(u8"Клавиша активации: " .. u8(format_combo()))
            if imgui.Button(u8"Изменить активацию", imgui.ImVec2(190, 30)) then
                binding_mode = true
                bind_step = 1
                window_state[0] = false
                set_cursor_visible(false)
                sampAddChatMessage("[TBG] Ожидаю новую клавишу. Esc — отмена.", 0xFF3333)
            end
            if binding_mode then
                imgui.TextColored(imgui.ImVec4(1.0, 0.35, 0.35, 1.0), u8"Нажмите клавишу... Esc — отмена")
            end
            imgui.Separator()

            imgui.PushItemWidth(280)
            if imgui.SliderInt(u8"Задержка##w", w_delay_int, 100, 3000, u8"%d мс") then
                cfg.weapon_delay_ms = w_delay_int[0]
                save_cfg()
            end
            imgui.PopItemWidth()

            imgui.Separator()

            imgui.PushItemWidth(315)
            imgui.InputTextWithHint("##w_new", u8"Например: /fsafe sg 30", w_new_buf, ffi.sizeof(w_new_buf))
            imgui.PopItemWidth()
            imgui.SameLine()
            if imgui.Button(u8"+ Добавить##w", imgui.ImVec2(115, 26)) then
                local val = u8:decode(ffi.string(w_new_buf)):match("^%s*(.-)%s*$")
                if val ~= "" then
                    table.insert(cfg.weapon_commands, val)
                    save_cfg()
                    ffi.copy(w_new_buf, "")
                end
            end

            imgui.Spacing()
            imgui.BeginChild("w_list_box", imgui.ImVec2(0, 220), true)
            for i, cmd in ipairs(cfg.weapon_commands) do
                if w_edit_idx == i then
                    imgui.PushItemWidth(235)
                    imgui.InputText("##w_ed_" .. i, w_edit_buf, ffi.sizeof(w_edit_buf))
                    imgui.PopItemWidth()
                    imgui.SameLine()
                    if imgui.Button(u8"ОК##w_ok_" .. i, imgui.ImVec2(55, 24)) then
                        local upd = u8:decode(ffi.string(w_edit_buf)):match("^%s*(.-)%s*$")
                        if upd ~= "" then
                            cfg.weapon_commands[i] = upd
                            save_cfg()
                        end
                        w_edit_idx = -1
                    end
                    imgui.SameLine()
                    if imgui.Button(u8"Отм.##w_cn_" .. i, imgui.ImVec2(65, 24)) then
                        w_edit_idx = -1
                    end
                else
                    imgui.Text(string.format("%d. %s", i, u8(cmd)))
                    imgui.SameLine(300)
                    if imgui.Button(u8"Изм.##w_e_" .. i, imgui.ImVec2(55, 24)) then
                        w_edit_idx = i
                        ffi.copy(w_edit_buf, u8(cmd))
                    end
                    imgui.SameLine()
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.45, 0.08, 0.10, 1.0))
                    if imgui.Button(u8"Удал.##w_d_" .. i, imgui.ImVec2(65, 24)) then
                        table.remove(cfg.weapon_commands, i)
                        save_cfg()
                        w_edit_idx = -1
                    end
                    imgui.PopStyleColor()
                end
            end
            imgui.EndChild()

        elseif active_tab == 2 then
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"СЕМЬЯ 6+")
            if not can_check_offfmembers() then
                imgui.TextColored(imgui.ImVec4(1.0, 0.30, 0.35, 1.0), u8"Раздел доступен только с 6 ранга в семье.")
            else
                if imgui.Checkbox(u8"Включить авто-отправку##ad", ad_active_bool) then
                    cfg.ad_active = ad_active_bool[0]
                    if cfg.ad_active then
                        ad_last_time = os.clock() * 1000
                    end
                    save_cfg()
                end
                imgui.SameLine()
                if imgui.Button(u8"Отправить сейчас", imgui.ImVec2(145, 26)) then
                    send_ad_messages()
                    ad_last_time = os.clock() * 1000
                end

                imgui.PushItemWidth(175)
                if imgui.InputInt(u8"Интервал (мин)##ad", ad_int_min, 1, 5) then
                    if ad_int_min[0] < 1 then ad_int_min[0] = 1 end
                    cfg.ad_interval_min = ad_int_min[0]
                    ad_last_time = os.clock() * 1000
                    save_cfg()
                end
                imgui.SameLine()
                if imgui.InputInt(u8"Пауза (мс)##ad", ad_delay_int, 100, 500) then
                    if ad_delay_int[0] < 0 then ad_delay_int[0] = 0 end
                    cfg.ad_delay_ms = ad_delay_int[0]
                    save_cfg()
                end
                imgui.PopItemWidth()

                imgui.Separator()
                imgui.PushItemWidth(315)
                imgui.InputTextWithHint("##ad_new", u8"Текст (без / подставится /fc)", ad_new_buf, ffi.sizeof(ad_new_buf))
                imgui.PopItemWidth()
                imgui.SameLine()
                if imgui.Button(u8"+ Добавить##ad", imgui.ImVec2(115, 26)) then
                    local val = u8:decode(ffi.string(ad_new_buf)):match("^%s*(.-)%s*$")
                    if val ~= "" then
                        table.insert(cfg.ad_messages, format_family_message(val))
                        save_cfg()
                        ffi.copy(ad_new_buf, "")
                    end
                end

                imgui.Spacing()
                imgui.BeginChild("ad_list_box", imgui.ImVec2(0, 200), true)
                for i, msg in ipairs(cfg.ad_messages) do
                    if ad_edit_idx == i then
                        imgui.PushItemWidth(235)
                        imgui.InputText("##ad_ed_" .. i, ad_edit_buf, ffi.sizeof(ad_edit_buf))
                        imgui.PopItemWidth()
                        imgui.SameLine()
                        if imgui.Button(u8"ОК##ad_ok_" .. i, imgui.ImVec2(55, 24)) then
                            local upd = u8:decode(ffi.string(ad_edit_buf)):match("^%s*(.-)%s*$")
                            if upd ~= "" then
                                cfg.ad_messages[i] = format_family_message(upd)
                                save_cfg()
                            end
                            ad_edit_idx = -1
                        end
                        imgui.SameLine()
                        if imgui.Button(u8"Отм.##ad_cn_" .. i, imgui.ImVec2(65, 24)) then
                            ad_edit_idx = -1
                        end
                    else
                        imgui.TextWrapped(string.format("%d. %s", i, u8(msg)))
                        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.45, 0.08, 0.10, 1.0))
                        if imgui.Button(u8"Удалить строку##ad_d_" .. i, imgui.ImVec2(125, 22)) then
                            table.remove(cfg.ad_messages, i)
                            save_cfg()
                            ad_edit_idx = -1
                        end
                        imgui.PopStyleColor()
                        imgui.SameLine()
                        if imgui.Button(u8"Изменить##ad_e_" .. i, imgui.ImVec2(105, 22)) then
                            ad_edit_idx = i
                            ffi.copy(ad_edit_buf, u8(msg))
                        end
                        imgui.Separator()
                    end
                end
                imgui.EndChild()
            end

        elseif active_tab == 3 then
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"АВТОПОЕДАНИЕ ПРИ ГОЛОДЕ")
            if imgui.Checkbox(u8"Включить авто-еду##eat", eat_en_bool) then
                cfg.eat_enabled = eat_en_bool[0]
                save_cfg()
            end

            imgui.PushItemWidth(240)
            if imgui.InputInt(u8"Порций на команду", eat_port_int, 1, 1) then
                if eat_port_int[0] < 1 then eat_port_int[0] = 1 end
                if eat_port_int[0] > 10 then eat_port_int[0] = 10 end
                cfg.eat_portions = eat_port_int[0]
                save_cfg()
            end
            if imgui.InputInt(u8"Задержка между командами (мс)", eat_delay_int, 100, 500) then
                if eat_delay_int[0] < 200 then eat_delay_int[0] = 200 end
                cfg.eat_delay_ms = eat_delay_int[0]
                save_cfg()
            end
            if imgui.InputInt(u8"Кулдаун срабатывания (сек)", eat_cool_int, 1, 5) then
                if eat_cool_int[0] < 1 then eat_cool_int[0] = 1 end
                cfg.eat_cooldown_sec = eat_cool_int[0]
                save_cfg()
            end
            imgui.PopItemWidth()

            imgui.Separator()
            imgui.TextColored(imgui.ImVec4(0.85, 0.85, 0.90, 1.0), u8"Приоритет команд: " .. table.concat(cfg.eat_priority, " -> "))
            imgui.TextWrapped(u8"Срабатывает автоматически при сообщениях о голоде в чате или на экране.")

        elseif active_tab == 4 then
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"АВТО-ИНВАЙТ 5+")
            imgui.Text(string.format(u8"Требуемый ранг: %d+ | Активация: /sinv", cfg.required_rank))

            if not can_use_invite() then
                imgui.TextColored(imgui.ImVec4(1.0, 0.30, 0.35, 1.0), u8"Раздел доступен только с 5 ранга в семье.")
            else
                if imgui.Checkbox(u8"Включить авто-инвайт (/sinv)##inv", inv_en_bool) then
                    cfg.invite_enabled = inv_en_bool[0]
                    save_cfg()
                end
                imgui.PushItemWidth(220)
                if imgui.InputInt(u8"Задержка инвайта (мс)", inv_delay_int, 100, 500) then
                    if inv_delay_int[0] < 500 then inv_delay_int[0] = 500 end
                    cfg.invite_delay_ms = inv_delay_int[0]
                    save_cfg()
                end
                if imgui.InputFloat(u8"Дистанция (м)", inv_dist_flt, 10.0, 50.0, "%.1f") then
                    if inv_dist_flt[0] < 5.0 then inv_dist_flt[0] = 5.0 end
                    cfg.invite_max_dist = inv_dist_flt[0]
                    save_cfg()
                end
                imgui.PopItemWidth()
            end

        elseif active_tab == 5 then
            imgui.TextColored(imgui.ImVec4(1.0, 0.25, 0.28, 1.0), u8"TELEGRAM ОПОВЕЩЕНИЯ (КОНТЕЙНЕРЫ)")
            if imgui.Checkbox(u8"Включить оповещения о контейнерах##tg", tg_en_bool) then
                cfg.tg_enabled = tg_en_bool[0]
                save_cfg()
            end

            imgui.PushItemWidth(340)
            if imgui.InputTextWithHint(u8"Bot Token##tg_t", u8"Например: 123456:ABC-DEF...", tg_token_buf, ffi.sizeof(tg_token_buf)) then
                cfg.tg_bot_token = ffi.string(tg_token_buf):match("^%s*(.-)%s*$")
                save_cfg()
            end
            if imgui.InputTextWithHint(u8"Chat ID##tg_c", u8"ID чата или канала (например: -1001234567890)", tg_chat_buf, ffi.sizeof(tg_chat_buf)) then
                cfg.tg_chat_id = ffi.string(tg_chat_buf):match("^%s*(.-)%s*$")
                save_cfg()
            end
            imgui.PopItemWidth()

            imgui.PushItemWidth(180)
            if imgui.InputInt(u8"Кулдаун отправки (сек)##tg_cd", tg_cool_int, 5, 15) then
                if tg_cool_int[0] < 5 then tg_cool_int[0] = 5 end
                cfg.tg_cooldown_sec = tg_cool_int[0]
                save_cfg()
            end
            imgui.PopItemWidth()

            imgui.Spacing()
            if imgui.Button(u8"Отправить тестовое сообщение", imgui.ImVec2(240, 28)) then
                send_tg_message("[TBG] Тестовое уведомление: бот для оповещений о контейнерах работает!", true)
                sampAddChatMessage("[TBG] Тестовое сообщение отправлено в Telegram.", 0x00FF88)
            end

            imgui.Separator()
            imgui.TextWrapped(u8"При появлении в чате сообщений о контейнерах (ограбление, начало, война, аукцион, порт) скрипт автоматически перешлёт текст в указанный Telegram-чат или канал.")
        end

        imgui.EndChild()
        imgui.End()
    end
end)

function sampev.onSendSpawn()
    last_player_pos = nil
    teleport_grace_until = os.clock() + 2.5
end

function main()
    while not isSampAvailable() do wait(100) end
    load_cfg()
    wait(3000)
    download_latest_lua(false)
    ad_last_time = os.clock() * 1000

    sampRegisterChatCommand("tbg", function()
        pcall(function()
            window_state[0] = not window_state[0]
            if window_state[0] then
                set_cursor_visible(true)
            else
                close_tbg_panel()
            end
        end)
    end)

    sampRegisterChatCommand("tbgupdate", function()
        download_latest_lua(true)
    end)


    sampRegisterChatCommand("res", function(arg)
        reconnect_to_server(tonumber((arg or ""):match("^%s*(%d+)")) or 1)
    end)

    sampRegisterChatCommand("sinv", function(arg)
        local sub = (arg or ""):lower():match("^%s*(.-)%s*$")
        if sub == "reset" or sub == "clear" then
            invited_ids = {}; declined_invite_ids = {}
            sampAddChatMessage("[TBG] Список отказов очищен.", 0x00FF88)
            return
        end
        cfg.invite_enabled = not cfg.invite_enabled
        if inv_en_bool then inv_en_bool[0] = cfg.invite_enabled end
        save_cfg()
        sampAddChatMessage(cfg.invite_enabled and "[TBG] Авто-инвайт (/sinv): ВКЛ" or "[TBG] Авто-инвайт (/sinv): ВЫКЛ", cfg.invite_enabled and 0x00FF88 or 0xFF4444)
    end)

    print_startup_messages()

    local prev_win_state = false
    while true do
        wait(0)
        if prev_win_state and not window_state[0] then
            clear_members_capture()
            set_cursor_visible(false)
        end
        prev_win_state = window_state[0]
        if (expect_roster_response_until > 0 and os.clock() > expect_roster_response_until)
            or (expect_fmembers_until > 0 and os.clock() > expect_fmembers_until) then
            clear_members_capture()
        end

        if window_state[0] and not sampIsChatInputActive() and not isSampfuncsConsoleActive() and wasKeyPressed(0x1B) then
            close_tbg_panel()
        end

        if not window_state[0] and not sampIsChatInputActive() and not isSampfuncsConsoleActive() then
            local triggered = (cfg.key2 == 0) and wasKeyPressed(cfg.key1) or (isKeyDown(cfg.key1) and wasKeyPressed(cfg.key2))
            if triggered then run_weapon_commands() end
        end

        if cfg.ad_active and #cfg.ad_messages > 0 and not ad_running then
            local now_ms = os.clock() * 1000
            if (now_ms - ad_last_time) >= (cfg.ad_interval_min * 60000) then
                send_ad_messages()
                ad_last_time = now_ms
            end
        end

        if doesCharExist(PLAYER_PED) then
            local px, py, pz = getCharCoordinates(PLAYER_PED)
            if last_player_pos and os.clock() > teleport_grace_until then
                local moved = getDistanceBetweenCoords3d(last_player_pos.x, last_player_pos.y, last_player_pos.z, px, py, pz)
                if moved >= SINVI_TELEPORT_DIST and cfg.invite_enabled then stop_sinv_by_teleport(moved) end
            end
            last_player_pos = { x = px, y = py, z = pz }
        else
            last_player_pos = nil
        end

        if cfg.invite_enabled and can_use_invite() and doesCharExist(PLAYER_PED) then
            local okId, myId = sampGetPlayerIdByCharHandle(PLAYER_PED)
            if not okId then myId = -1 end
            local adm_nick, adm_id = check_admin_in_stream(myId)
            if adm_nick then
                disable_invite_by_admin(adm_nick, adm_id)
            else
                local now_ms = os.clock() * 1000
                if (now_ms - invite_last_time) >= cfg.invite_delay_ms then
                    local myX, myY, myZ = getCharCoordinates(PLAYER_PED)
                    for step = 1, 1001 do
                        local id = (last_invite_id + step) % 1001
                        if id ~= myId and sampIsPlayerConnected(id) and not declined_invite_ids[id] then
                            local res, ped = sampGetCharHandleBySampPlayerId(id)
                            if res and doesCharExist(ped) and not has_decline_3d_text(ped, id) then
                                if not (isCharInAnyCar and isCharInAnyCar(ped)) then
                                    local pX, pY, pZ = getCharCoordinates(ped)
                                    if getDistanceBetweenCoords3d(myX, myY, myZ, pX, pY, pZ) <= cfg.invite_max_dist then
                                        sampSendChat(string.format("/finvite %d", id))
                                        invite_last_time = os.clock() * 1000
                                        last_invite_id = id
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end
