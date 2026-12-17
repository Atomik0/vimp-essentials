-- vimp-phone (server)
-- Persistencia en SQLite mediante @oxmysql/lib/MySQL.lua (vimp.db)
-- Gestión de números de teléfono únicos, contactos, llamadas con voz, mensajes SMS, notas y ajustes.

local PREFIX = (GetConvar('vimp_phone_prefix', Config.PhonePrefix or '555'):gsub('%D', ''))
if #PREFIX < 2 or #PREFIX > 5 then PREFIX = '555' end
local RING_TIMEOUT = math.max(10, math.min(90, GetConvarInt('vimp_phone_ring_timeout', Config.RingTimeoutSeconds or 30)))
local STARTING_BALANCE = math.max(0, GetConvarInt('vimp_phone_starting_balance', Config.StartingBalance or 5000))

local dbReady = false
local accountsBySrc = {}   -- [src] = { identifier, phone_number, owner_name, wallpaper, finish, ringtone, silent, dark_mode }
local srcByNumber = {}     -- [phone_number] = src

local nextCallId = 1
local activeCalls = {}     -- [callId] = { id, channel, callerSrc, callerNumber, calleeSrc, calleeNumber, state, createdAt, answeredAt }
local playerCall = {}      -- [src] = callId

-- ---- utilidades ------------------------------------------------------------------------------------

local function nowSec()
    return os.time()
end

local function trim(s, maxLen)
    s = tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if maxLen and #s > maxLen then
        s = s:sub(1, maxLen)
    end
    return s
end

local function normalizeNumber(raw)
    local digits = tostring(raw or ''):gsub('%D', '')
    if #digits == 7 then
        return digits:sub(1, 3) .. '-' .. digits:sub(4, 7)
    end
    if #digits >= 4 and #digits <= 12 then
        if #digits > #PREFIX and digits:sub(1, #PREFIX) == PREFIX then
            return PREFIX .. '-' .. digits:sub(#PREFIX + 1)
        end
        return digits
    end
    return ''
end

local function getPlayerStableId(src)
    if type(GetPlayerIdentifiers) == 'function' then
        local ids = GetPlayerIdentifiers(src)
        if type(ids) == 'table' then
            for _, pref in ipairs({ 'license:', 'license2:', 'discord:', 'steam:', 'fivem:', 'ip:' }) do
                for _, id in ipairs(ids) do
                    if type(id) == 'string' and id:sub(1, #pref) == pref then
                        return id
                    end
                end
            end
            if ids[1] then return tostring(ids[1]) end
        end
    end
    if type(GetPlayerIdentifierByType) == 'function' then
        for _, kind in ipairs({ 'license', 'discord', 'steam', 'ip' }) do
            local ok, id = pcall(GetPlayerIdentifierByType, src, kind)
            if ok and id and id ~= '' then return tostring(id) end
        end
    end
    local name = GetPlayerName(src) or ('player_' .. tostring(src))
    return 'name:' .. name:lower():gsub('%s+', '_')
end

local function generateUniquePhoneNumber()
    for _ = 1, 80 do
        local num = ('%s-%04d'):format(PREFIX, math.random(1000, 9999))
        local exists = MySQL.scalar.await('SELECT 1 FROM vimp_phone_accounts WHERE phone_number = ? LIMIT 1', { num })
        if not exists then
            return num
        end
    end
    -- Fallback con 5 dígitos si el rango de 4 dígitos estuviera saturado
    for _ = 1, 50 do
        local num = ('%s-%05d'):format(PREFIX, math.random(10000, 99999))
        local exists = MySQL.scalar.await('SELECT 1 FROM vimp_phone_accounts WHERE phone_number = ? LIMIT 1', { num })
        if not exists then
            return num
        end
    end
    return ('%s-%04d'):format(PREFIX, (nowSec() % 8999) + 1000)
end

-- ---- base de datos ---------------------------------------------------------------------------------

local function initDatabase()
    if dbReady then return end
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_accounts (
            identifier TEXT PRIMARY KEY,
            phone_number TEXT UNIQUE NOT NULL,
            owner_name TEXT NOT NULL,
            wallpaper TEXT NOT NULL DEFAULT 'titanium-desert',
            finish TEXT NOT NULL DEFAULT 'desert',
            ringtone TEXT NOT NULL DEFAULT 'reflection',
            silent INTEGER NOT NULL DEFAULT 0,
            dark_mode INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_contacts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner_number TEXT NOT NULL,
            contact_name TEXT NOT NULL,
            contact_number TEXT NOT NULL,
            favorite INTEGER NOT NULL DEFAULT 0,
            notes TEXT NOT NULL DEFAULT '',
            avatar_color TEXT NOT NULL DEFAULT '#0A84FF',
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_calls (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            caller_number TEXT NOT NULL,
            callee_number TEXT NOT NULL,
            status TEXT NOT NULL,
            duration INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sender_number TEXT NOT NULL,
            receiver_number TEXT NOT NULL,
            body TEXT NOT NULL,
            is_read INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_notes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner_number TEXT NOT NULL,
            title TEXT NOT NULL,
            content TEXT NOT NULL,
            updated_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_photos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner_number TEXT NOT NULL,
            thumb TEXT NOT NULL,
            data TEXT NOT NULL,
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_youtube (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner_number TEXT NOT NULL,
            video_id TEXT NOT NULL,
            title TEXT NOT NULL,
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_ads (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner_number TEXT NOT NULL,
            author_name TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT 'Otros',
            title TEXT NOT NULL,
            description TEXT NOT NULL,
            price INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_places (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner_number TEXT NOT NULL,
            name TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT 'Punto',
            x REAL NOT NULL,
            y REAL NOT NULL,
            z REAL NOT NULL,
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_alerts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            caller_number TEXT NOT NULL,
            caller_name TEXT NOT NULL,
            service TEXT NOT NULL,
            message TEXT NOT NULL,
            x REAL NOT NULL,
            y REAL NOT NULL,
            z REAL NOT NULL,
            status TEXT NOT NULL DEFAULT 'open',
            created_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_wallets (
            phone_number TEXT PRIMARY KEY,
            balance INTEGER NOT NULL DEFAULT 5000,
            updated_at INTEGER NOT NULL
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vimp_phone_transactions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            from_number TEXT NOT NULL,
            to_number TEXT NOT NULL,
            amount INTEGER NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL
        )
    ]])

    dbReady = true
    print('^2[vimp-phone] Tablas de base de datos listas (oxmysql/SQLite).^7')
end

MySQL.ready(function()
    math.randomseed(os.time() + math.floor(os.clock() * 1000))
    initDatabase()
end)

-- ---- cuentas y carga de datos ----------------------------------------------------------------------

local function ensureAccount(src)
    if not dbReady then initDatabase() end
    src = tonumber(src)
    if not src then return nil end

    local cached = accountsBySrc[src]
    if cached then
        srcByNumber[cached.phone_number] = src
        return cached
    end

    local identifier = getPlayerStableId(src)
    local playerName = trim(GetPlayerName(src) or ('Jugador ' .. tostring(src)), 48)

    local row = MySQL.single.await(
        'SELECT identifier, phone_number, owner_name, wallpaper, finish, ringtone, silent, dark_mode, created_at FROM vimp_phone_accounts WHERE identifier = ?',
        { identifier }
    )

    if not row then
        local newNumber = generateUniquePhoneNumber()
        local ts = nowSec()
        MySQL.insert.await([[
            INSERT INTO vimp_phone_accounts (identifier, phone_number, owner_name, wallpaper, finish, ringtone, silent, dark_mode, created_at)
            VALUES (?, ?, ?, 'titanium-desert', 'desert', 'reflection', 0, 1, ?)
        ]], { identifier, newNumber, playerName, ts })

        row = {
            identifier = identifier,
            phone_number = newNumber,
            owner_name = playerName,
            wallpaper = 'titanium-desert',
            finish = 'desert',
            ringtone = 'reflection',
            silent = 0,
            dark_mode = 1,
            created_at = ts,
        }
        print(('^3[vimp-phone] Nuevo número asignado a %s (%s): %s^7'):format(playerName, identifier, newNumber))
    elseif row.owner_name ~= playerName and playerName ~= '' then
        row.owner_name = playerName
        MySQL.update.await('UPDATE vimp_phone_accounts SET owner_name = ? WHERE identifier = ?', { playerName, identifier })
    end

    row.silent = tonumber(row.silent) == 1
    row.dark_mode = tonumber(row.dark_mode) ~= 0

    accountsBySrc[src] = row
    srcByNumber[row.phone_number] = src
    return row
end

local function fetchContacts(ownerNumber)
    local rows = MySQL.query.await([[
        SELECT id, contact_name AS name, contact_number AS number, favorite, notes, avatar_color AS color
        FROM vimp_phone_contacts
        WHERE owner_number = ?
        ORDER BY favorite DESC, contact_name ASC
        LIMIT ?
    ]], { ownerNumber, Config.MaxContacts or 200 }) or {}
    for _, r in ipairs(rows) do
        r.favorite = tonumber(r.favorite) == 1
    end
    return rows
end

local function fetchCallHistory(ownerNumber)
    return MySQL.query.await([[
        SELECT id, caller_number, callee_number, status, duration, created_at
        FROM vimp_phone_calls
        WHERE caller_number = ? OR callee_number = ?
        ORDER BY created_at DESC, id DESC
        LIMIT ?
    ]], { ownerNumber, ownerNumber, Config.MaxCallHistory or 60 }) or {}
end

local function fetchMessages(ownerNumber)
    -- The newest ones (a player with more than the limit kept seeing the oldest), shown oldest first.
    local newest = MySQL.query.await([[
        SELECT id, sender_number, receiver_number, body, is_read, created_at
        FROM vimp_phone_messages
        WHERE sender_number = ? OR receiver_number = ?
        ORDER BY created_at DESC, id DESC
        LIMIT ?
    ]], { ownerNumber, ownerNumber, Config.MaxMessages or 200 }) or {}
    local rows = {}
    for i = #newest, 1, -1 do
        local r = newest[i]
        r.is_read = tonumber(r.is_read) == 1
        rows[#rows + 1] = r
    end
    return rows
end

local function fetchNotes(ownerNumber)
    return MySQL.query.await([[
        SELECT id, title, content, updated_at
        FROM vimp_phone_notes
        WHERE owner_number = ?
        ORDER BY updated_at DESC, id DESC
        LIMIT ?
    ]], { ownerNumber, Config.MaxNotes or 50 }) or {}
end

local function fetchYoutube(ownerNumber)
    return MySQL.query.await([[
        SELECT id, video_id, title, created_at
        FROM vimp_phone_youtube
        WHERE owner_number = ?
        ORDER BY created_at DESC, id DESC
        LIMIT 60
    ]], { ownerNumber }) or {}
end

local function fetchAds()
    return MySQL.query.await([[
        SELECT id, owner_number, author_name, category, title, description, price, created_at
        FROM vimp_phone_ads
        ORDER BY created_at DESC, id DESC
        LIMIT ?
    ]], { Config.MaxAds or 60 }) or {}
end

local function fetchPlaces(ownerNumber)
    return MySQL.query.await([[
        SELECT id, name, category, x, y, z, created_at
        FROM vimp_phone_places
        WHERE owner_number = ?
        ORDER BY created_at DESC, id DESC
        LIMIT ?
    ]], { ownerNumber, Config.MaxPlaces or 80 }) or {}
end

local function canSeeDispatch(src)
    if Config.ServicesOpenDispatch ~= false then return true end
    return IsPlayerAceAllowed(src, 'vimp.phone.dispatch') or IsPlayerAceAllowed(src, 'command.notify')
end

local function fetchAlerts(src, ownerNumber)
    if canSeeDispatch(src) then
        return MySQL.query.await([[
            SELECT id, caller_number, caller_name, service, message, x, y, z, status, created_at
            FROM vimp_phone_alerts
            ORDER BY created_at DESC, id DESC
            LIMIT 40
        ]]) or {}
    end
    return MySQL.query.await([[
        SELECT id, caller_number, caller_name, service, message, x, y, z, status, created_at
        FROM vimp_phone_alerts
        WHERE caller_number = ?
        ORDER BY created_at DESC, id DESC
        LIMIT 20
    ]], { ownerNumber }) or {}
end

local function ensureWalletBalance(phoneNumber)
    local bal = MySQL.scalar.await('SELECT balance FROM vimp_phone_wallets WHERE phone_number = ?', { phoneNumber })
    if bal ~= nil then return tonumber(bal) or 0 end
    MySQL.insert.await(
        'INSERT INTO vimp_phone_wallets (phone_number, balance, updated_at) VALUES (?, ?, ?)',
        { phoneNumber, STARTING_BALANCE, nowSec() }
    )
    return STARTING_BALANCE
end

local function fetchTransactions(ownerNumber)
    return MySQL.query.await([[
        SELECT id, from_number, to_number, amount, note, created_at
        FROM vimp_phone_transactions
        WHERE from_number = ? OR to_number = ?
        ORDER BY created_at DESC, id DESC
        LIMIT ?
    ]], { ownerNumber, ownerNumber, Config.MaxTransactions or 60 }) or {}
end

local function lookupContactName(ownerNumber, targetNumber)
    local name = MySQL.scalar.await(
        'SELECT contact_name FROM vimp_phone_contacts WHERE owner_number = ? AND contact_number = ? LIMIT 1',
        { ownerNumber, targetNumber }
    )
    return name
end

local function buildSyncPayload(src)
    local acc = ensureAccount(src)
    if not acc then return nil end
    return {
        account = {
            number = acc.phone_number,
            ownerName = acc.owner_name,
            wallpaper = acc.wallpaper,
            finish = acc.finish,
            ringtone = acc.ringtone,
            silent = acc.silent,
            darkMode = acc.dark_mode,
        },
        contacts = fetchContacts(acc.phone_number),
        calls = fetchCallHistory(acc.phone_number),
        messages = fetchMessages(acc.phone_number),
        notes = fetchNotes(acc.phone_number),
        youtube = fetchYoutube(acc.phone_number),
        ads = fetchAds(),
        places = fetchPlaces(acc.phone_number),
        alerts = fetchAlerts(src, acc.phone_number),
        canDispatch = canSeeDispatch(src),
        wallet = {
            enabled = Config.EnableWallet ~= false,
            balance = ensureWalletBalance(acc.phone_number),
            transactions = fetchTransactions(acc.phone_number),
        },
    }
end

-- ---- llamadas telefónicas --------------------------------------------------------------------------

local function recordCall(call, status, duration)
    MySQL.insert.await([[
        INSERT INTO vimp_phone_calls (caller_number, callee_number, status, duration, created_at)
        VALUES (?, ?, ?, ?, ?)
    ]], { call.callerNumber, call.calleeNumber, status, duration or 0, call.createdAt })
end

local function pushCallHistory(src)
    local acc = accountsBySrc[src]
    if not acc then return end
    TriggerClientEvent('vimp-phone:callsUpdated', src, fetchCallHistory(acc.phone_number))
end

local function endCall(callId, status, reason)
    local call = activeCalls[callId]
    if not call then return end
    activeCalls[callId] = nil

    if playerCall[call.callerSrc] == callId then playerCall[call.callerSrc] = nil end
    if playerCall[call.calleeSrc] == callId then playerCall[call.calleeSrc] = nil end

    local duration = 0
    if call.answeredAt then
        duration = math.max(1, nowSec() - call.answeredAt)
    end
    recordCall(call, status, duration)

    if call.callerSrc and GetPlayerName(call.callerSrc) then
        TriggerClientEvent('vimp-phone:callEnded', call.callerSrc, {
            callId = callId,
            status = status,
            duration = duration,
            reason = reason or status,
        })
        pushCallHistory(call.callerSrc)
    end

    if call.calleeSrc and GetPlayerName(call.calleeSrc) then
        TriggerClientEvent('vimp-phone:callEnded', call.calleeSrc, {
            callId = callId,
            status = status,
            duration = duration,
            reason = reason or status,
        })
        pushCallHistory(call.calleeSrc)
    end
end

local function findOnlineSourceByNumber(targetNumber, excludeSrc)
    local targetSrc = srcByNumber[targetNumber]
    if targetSrc and GetPlayerName(targetSrc) then
        return targetSrc
    end
    for _, pid in ipairs(GetPlayers()) do
        local p = tonumber(pid)
        if p and p ~= excludeSrc then
            local pAcc = ensureAccount(p)
            if pAcc and pAcc.phone_number == targetNumber then
                return p
            end
        end
    end
    return nil
end

-- ---- eventos de red --------------------------------------------------------------------------------

local holdingBySrc  -- [src] = phone state (filled further down)

RegisterNetEvent('vimp-phone:requestSync', function()
    local src = source
    local payload = buildSyncPayload(src)
    if payload then
        TriggerClientEvent('vimp-phone:syncData', src, payload)
    end
    -- Who already holds a phone, for a player that just came (string keys: msgpack keeps a sparse table).
    local list = {}
    for id, state in pairs(holdingBySrc or {}) do list[tostring(id)] = state end
    if next(list) then TriggerClientEvent('vimp-phone:peersHolding', src, list) end
end)

-- Iniciar llamada
RegisterNetEvent('vimp-phone:callStart', function(rawNumber)
    local src = source
    local acc = ensureAccount(src)
    if not acc then return end

    if playerCall[src] then
        TriggerClientEvent('vimp-phone:toast', src, 'Ya estás en una llamada activa.', 'error')
        return
    end

    local targetNumber = normalizeNumber(rawNumber)
    if targetNumber == '' then
        TriggerClientEvent('vimp-phone:toast', src, 'Número de teléfono no válido.', 'error')
        return
    end

    if targetNumber == acc.phone_number then
        TriggerClientEvent('vimp-phone:toast', src, 'No puedes llamarte a ti mismo.', 'error')
        return
    end

    local targetSrc = findOnlineSourceByNumber(targetNumber, src)

    if not targetSrc or not GetPlayerName(targetSrc) then
        -- Registrar intento fallido para el historial
        MySQL.insert.await([[
            INSERT INTO vimp_phone_calls (caller_number, callee_number, status, duration, created_at)
            VALUES (?, ?, 'missed', 0, ?)
        ]], { acc.phone_number, targetNumber, nowSec() })
        pushCallHistory(src)
        TriggerClientEvent('vimp-phone:toast', src, 'El número ' .. targetNumber .. ' está apagado o fuera de cobertura.', 'error')
        return
    end

    if playerCall[targetSrc] then
        TriggerClientEvent('vimp-phone:toast', src, 'La línea está ocupada en este momento.', 'error')
        return
    end

    local callId = nextCallId
    nextCallId = nextCallId + 1
    local channel = (Config.VoiceChannelBase or 10000) + (callId % 50000)

    local call = {
        id = callId,
        channel = channel,
        callerSrc = src,
        callerNumber = acc.phone_number,
        calleeSrc = targetSrc,
        calleeNumber = targetNumber,
        state = 'ringing',
        createdAt = nowSec(),
        answeredAt = nil,
    }

    activeCalls[callId] = call
    playerCall[src] = callId
    playerCall[targetSrc] = callId

    local calleeNameForCaller = lookupContactName(acc.phone_number, targetNumber) or targetNumber
    local callerNameForCallee = lookupContactName(targetNumber, acc.phone_number) or acc.phone_number

    TriggerClientEvent('vimp-phone:callOutgoing', src, {
        callId = callId,
        number = targetNumber,
        name = calleeNameForCaller,
    })

    TriggerClientEvent('vimp-phone:callIncoming', targetSrc, {
        callId = callId,
        number = acc.phone_number,
        name = callerNameForCallee,
    })

    -- Timeout automático si nadie contesta
    SetTimeout(RING_TIMEOUT * 1000, function()
        local current = activeCalls[callId]
        if current and current.state == 'ringing' then
            endCall(callId, 'missed', 'Sin respuesta')
        end
    end)
end)

-- Aceptar llamada entrante
RegisterNetEvent('vimp-phone:callAccept', function(callId)
    local src = source
    local id = tonumber(callId) or playerCall[src]
    local call = id and activeCalls[id]
    if not call or call.state ~= 'ringing' or call.calleeSrc ~= src then return end

    call.state = 'active'
    call.answeredAt = nowSec()

    local calleeNameForCaller = lookupContactName(call.callerNumber, call.calleeNumber) or call.calleeNumber
    local callerNameForCallee = lookupContactName(call.calleeNumber, call.callerNumber) or call.callerNumber

    TriggerClientEvent('vimp-phone:callConnected', call.callerSrc, {
        callId = call.id,
        channel = call.channel,
        peerServerId = call.calleeSrc,
        number = call.calleeNumber,
        name = calleeNameForCaller,
    })

    TriggerClientEvent('vimp-phone:callConnected', call.calleeSrc, {
        callId = call.id,
        channel = call.channel,
        peerServerId = call.callerSrc,
        number = call.callerNumber,
        name = callerNameForCallee,
    })
end)

-- Rechazar llamada entrante
RegisterNetEvent('vimp-phone:callDecline', function(callId)
    local src = source
    local id = tonumber(callId) or playerCall[src]
    local call = id and activeCalls[id]
    if not call or call.state ~= 'ringing' then return end
    if call.calleeSrc ~= src and call.callerSrc ~= src then return end

    local status = (call.calleeSrc == src) and 'declined' or 'cancelled'
    local reason = (call.calleeSrc == src) and 'Llamada rechazada' or 'Llamada cancelada'
    endCall(call.id, status, reason)
end)

-- Colgar llamada activa o saliente
RegisterNetEvent('vimp-phone:callHangup', function(callId)
    local src = source
    local id = tonumber(callId) or playerCall[src]
    local call = id and activeCalls[id]
    if not call then return end
    if call.callerSrc ~= src and call.calleeSrc ~= src then return end

    local status = (call.state == 'active') and 'answered' or 'cancelled'
    local reason = (call.state == 'active') and 'Llamada finalizada' or 'Llamada cancelada'
    endCall(call.id, status, reason)
end)

-- ---- contactos -------------------------------------------------------------------------------------

local AVATAR_COLORS = { '#0A84FF', '#30D158', '#FF9F0A', '#FF375F', '#BF5AF2', '#64D2FF', '#FF6961', '#5E5CE6' }

RegisterNetEvent('vimp-phone:contactSave', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    local name = trim(data.name, 48)
    local number = normalizeNumber(data.number)
    local notes = trim(data.notes, 180)
    local favorite = data.favorite and 1 or 0
    local color = trim(data.color, 16)
    if not color:match('^#%x%x%x%x%x%x$') then
        color = AVATAR_COLORS[math.random(1, #AVATAR_COLORS)]
    end

    if name == '' or number == '' then
        TriggerClientEvent('vimp-phone:toast', src, 'Introduce un nombre y un número válidos.', 'error')
        return
    end

    local editId = tonumber(data.id)
    if editId and editId > 0 then
        MySQL.update.await([[
            UPDATE vimp_phone_contacts
            SET contact_name = ?, contact_number = ?, favorite = ?, notes = ?, avatar_color = ?
            WHERE id = ? AND owner_number = ?
        ]], { name, number, favorite, notes, color, editId, acc.phone_number })
    else
        local existing = MySQL.scalar.await(
            'SELECT id FROM vimp_phone_contacts WHERE owner_number = ? AND contact_number = ? LIMIT 1',
            { acc.phone_number, number }
        )
        if existing then
            MySQL.update.await([[
                UPDATE vimp_phone_contacts
                SET contact_name = ?, favorite = ?, notes = ?, avatar_color = ?
                WHERE id = ? AND owner_number = ?
            ]], { name, favorite, notes, color, existing, acc.phone_number })
        else
            MySQL.insert.await([[
                INSERT INTO vimp_phone_contacts (owner_number, contact_name, contact_number, favorite, notes, avatar_color, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
            ]], { acc.phone_number, name, number, favorite, notes, color, nowSec() })
        end
    end

    TriggerClientEvent('vimp-phone:contactsUpdated', src, fetchContacts(acc.phone_number))
    TriggerClientEvent('vimp-phone:toast', src, 'Contacto guardado: ' .. name, 'success')
end)

RegisterNetEvent('vimp-phone:contactDelete', function(contactId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(contactId)
    if not acc or not id then return end

    MySQL.update.await('DELETE FROM vimp_phone_contacts WHERE id = ? AND owner_number = ?', { id, acc.phone_number })
    TriggerClientEvent('vimp-phone:contactsUpdated', src, fetchContacts(acc.phone_number))
    TriggerClientEvent('vimp-phone:toast', src, 'Contacto eliminado.', 'info')
end)

RegisterNetEvent('vimp-phone:contactToggleFavorite', function(contactId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(contactId)
    if not acc or not id then return end

    MySQL.update.await([[
        UPDATE vimp_phone_contacts
        SET favorite = CASE WHEN favorite = 1 THEN 0 ELSE 1 END
        WHERE id = ? AND owner_number = ?
    ]], { id, acc.phone_number })
    TriggerClientEvent('vimp-phone:contactsUpdated', src, fetchContacts(acc.phone_number))
end)

-- ---- mensajes SMS ----------------------------------------------------------------------------------

RegisterNetEvent('vimp-phone:messageSend', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    local toNumber = normalizeNumber(data.to)
    local body = trim(data.body, 400)
    if toNumber == '' or body == '' then
        TriggerClientEvent('vimp-phone:toast', src, 'Número o mensaje inválido.', 'error')
        return
    end
    if toNumber == acc.phone_number then
        TriggerClientEvent('vimp-phone:toast', src, 'No puedes enviarte mensajes a ti mismo.', 'error')
        return
    end

    local ts = nowSec()
    local msgId = MySQL.insert.await([[
        INSERT INTO vimp_phone_messages (sender_number, receiver_number, body, is_read, created_at)
        VALUES (?, ?, ?, 0, ?)
    ]], { acc.phone_number, toNumber, body, ts })

    local msg = {
        id = msgId,
        sender_number = acc.phone_number,
        receiver_number = toNumber,
        body = body,
        is_read = false,
        created_at = ts,
    }

    TriggerClientEvent('vimp-phone:messageReceived', src, msg, false)

    local targetSrc = findOnlineSourceByNumber(toNumber, src)
    if targetSrc and GetPlayerName(targetSrc) then
        local senderName = lookupContactName(toNumber, acc.phone_number) or acc.phone_number
        TriggerClientEvent('vimp-phone:messageReceived', targetSrc, msg, true, senderName)
    end
end)

RegisterNetEvent('vimp-phone:messagesMarkRead', function(peerNumber)
    local src = source
    local acc = ensureAccount(src)
    local peer = normalizeNumber(peerNumber)
    if not acc or peer == '' then return end

    MySQL.update.await([[
        UPDATE vimp_phone_messages
        SET is_read = 1
        WHERE sender_number = ? AND receiver_number = ? AND is_read = 0
    ]], { peer, acc.phone_number })
end)

-- ---- fotos (app Cámara y Galería) -------------------------------------------------------------------
-- A picture comes from the client's TakeVimpScreenshot as a JPEG data URI, with the thumbnail the page made of it.
-- The list of thumbnails and each picture go back latent: they are too big for an ordinary event.

local JPEG_PREFIX = 'data:image/jpeg;base64,'
local MAX_PHOTO_CHARS = 1500000 -- about 1.1 MB of JPEG
local MAX_THUMB_CHARS = 60000
local lastPhotoAt = {}

local function isJpeg(s, maxChars)
    return type(s) == 'string' and #s > #JPEG_PREFIX and #s <= maxChars and s:sub(1, #JPEG_PREFIX) == JPEG_PREFIX
        and not s:find('[^%w%+/=]', #JPEG_PREFIX + 1)
end

local function sendPhotos(src, ownerNumber)
    local rows = MySQL.query.await([[
        SELECT id, thumb, created_at FROM vimp_phone_photos WHERE owner_number = ? ORDER BY id DESC LIMIT ?
    ]], { ownerNumber, Config.MaxPhotos or 30 }) or {}
    TriggerLatentClientEvent('vimp-phone:photosUpdated', src, 200000, rows)
end

RegisterNetEvent('vimp-phone:photoSave', function(data, thumb)
    local src = source
    local acc = ensureAccount(src)
    if not acc then return end
    if not isJpeg(data, MAX_PHOTO_CHARS) or not isJpeg(thumb, MAX_THUMB_CHARS) then
        TriggerClientEvent('vimp-phone:toast', src, 'La foto no es válida.', 'error')
        return
    end
    local now = GetGameTimer()
    if lastPhotoAt[src] and now - lastPhotoAt[src] < 1500 then return end
    lastPhotoAt[src] = now

    MySQL.insert.await([[
        INSERT INTO vimp_phone_photos (owner_number, thumb, data, created_at) VALUES (?, ?, ?, ?)
    ]], { acc.phone_number, thumb, data, nowSec() })
    -- Only the newest Config.MaxPhotos are kept.
    MySQL.update.await([[
        DELETE FROM vimp_phone_photos WHERE owner_number = ? AND id NOT IN (
            SELECT id FROM vimp_phone_photos WHERE owner_number = ? ORDER BY id DESC LIMIT ?
        )
    ]], { acc.phone_number, acc.phone_number, Config.MaxPhotos or 30 })
    TriggerClientEvent('vimp-phone:toast', src, 'Foto guardada en la Galería.', 'success')
    sendPhotos(src, acc.phone_number)
end)

RegisterNetEvent('vimp-phone:photosGet', function()
    local src = source
    local acc = ensureAccount(src)
    if acc then sendPhotos(src, acc.phone_number) end
end)

RegisterNetEvent('vimp-phone:photoGet', function(photoId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(photoId)
    if not acc or not id then return end
    local data = MySQL.scalar.await('SELECT data FROM vimp_phone_photos WHERE id = ? AND owner_number = ?',
        { id, acc.phone_number })
    if data then TriggerLatentClientEvent('vimp-phone:photo', src, 500000, id, data) end
end)

RegisterNetEvent('vimp-phone:photoDelete', function(photoId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(photoId)
    if not acc or not id then return end
    MySQL.update.await('DELETE FROM vimp_phone_photos WHERE id = ? AND owner_number = ?', { id, acc.phone_number })
    sendPhotos(src, acc.phone_number)
end)

-- ---- notas -----------------------------------------------------------------------------------------

RegisterNetEvent('vimp-phone:noteSave', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    local title = trim(data.title, 64)
    local content = trim(data.content, 2000)
    if title == '' and content == '' then return end
    if title == '' then title = 'Nota sin título' end

    local editId = tonumber(data.id)
    local ts = nowSec()
    if editId and editId > 0 then
        MySQL.update.await([[
            UPDATE vimp_phone_notes SET title = ?, content = ?, updated_at = ?
            WHERE id = ? AND owner_number = ?
        ]], { title, content, ts, editId, acc.phone_number })
    else
        MySQL.insert.await([[
            INSERT INTO vimp_phone_notes (owner_number, title, content, updated_at)
            VALUES (?, ?, ?, ?)
        ]], { acc.phone_number, title, content, ts })
    end

    TriggerClientEvent('vimp-phone:notesUpdated', src, fetchNotes(acc.phone_number))
    TriggerClientEvent('vimp-phone:toast', src, 'Nota guardada.', 'success')
end)

RegisterNetEvent('vimp-phone:noteDelete', function(noteId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(noteId)
    if not acc or not id then return end

    MySQL.update.await('DELETE FROM vimp_phone_notes WHERE id = ? AND owner_number = ?', { id, acc.phone_number })
    TriggerClientEvent('vimp-phone:notesUpdated', src, fetchNotes(acc.phone_number))
end)

-- ---- YouTube (videos guardados) --------------------------------------------------------------------

RegisterNetEvent('vimp-phone:youtubeSave', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    local videoId = trim(data.videoId, 16)
    local title = trim(data.title, 80)
    if not videoId:match('^[A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-][A-Za-z0-9_-]$') then
        TriggerClientEvent('vimp-phone:toast', src, 'ID de video de YouTube no válido.', 'error')
        return
    end
    if title == '' then title = 'Video ' .. videoId end

    local existing = MySQL.scalar.await(
        'SELECT id FROM vimp_phone_youtube WHERE owner_number = ? AND video_id = ? LIMIT 1',
        { acc.phone_number, videoId }
    )
    if existing then
        MySQL.update.await(
            'UPDATE vimp_phone_youtube SET title = ?, created_at = ? WHERE id = ? AND owner_number = ?',
            { title, nowSec(), existing, acc.phone_number }
        )
    else
        MySQL.insert.await([[
            INSERT INTO vimp_phone_youtube (owner_number, video_id, title, created_at)
            VALUES (?, ?, ?, ?)
        ]], { acc.phone_number, videoId, title, nowSec() })
    end

    TriggerClientEvent('vimp-phone:youtubeUpdated', src, fetchYoutube(acc.phone_number))
    TriggerClientEvent('vimp-phone:toast', src, 'Guardado en Videos: ' .. title, 'success')
end)

RegisterNetEvent('vimp-phone:youtubeDelete', function(itemId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(itemId)
    if not acc or not id then return end

    MySQL.update.await('DELETE FROM vimp_phone_youtube WHERE id = ? AND owner_number = ?', { id, acc.phone_number })
    TriggerClientEvent('vimp-phone:youtubeUpdated', src, fetchYoutube(acc.phone_number))
end)

-- ---- Anuncios / Mercado ----------------------------------------------------------------------------

local VALID_AD_CATS = { ['Vehículos'] = true, ['Servicios'] = true, ['Trabajo'] = true, ['Eventos'] = true, ['Otros'] = true }

RegisterNetEvent('vimp-phone:adCreate', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    local title = trim(data.title, 60)
    local desc = trim(data.description, 260)
    local cat = VALID_AD_CATS[data.category] and data.category or 'Otros'
    local price = math.max(0, math.min(999999999, math.floor(tonumber(data.price) or 0)))

    if title == '' or desc == '' then
        TriggerClientEvent('vimp-phone:toast', src, 'Completa el título y la descripción del anuncio.', 'error')
        return
    end

    MySQL.insert.await([[
        INSERT INTO vimp_phone_ads (owner_number, author_name, category, title, description, price, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
    ]], { acc.phone_number, acc.owner_name, cat, title, desc, price, nowSec() })

    local allAds = fetchAds()
    TriggerClientEvent('vimp-phone:adsUpdated', -1, allAds)
    TriggerClientEvent('vimp-phone:toast', src, 'Anuncio publicado.', 'success')
end)

RegisterNetEvent('vimp-phone:adDelete', function(adId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(adId)
    if not acc or not id then return end

    MySQL.update.await('DELETE FROM vimp_phone_ads WHERE id = ? AND owner_number = ?', { id, acc.phone_number })
    TriggerClientEvent('vimp-phone:adsUpdated', -1, fetchAds())
    TriggerClientEvent('vimp-phone:toast', src, 'Anuncio eliminado.', 'info')
end)

-- ---- Mapas / Lugares guardados ---------------------------------------------------------------------

local VALID_PLACE_CATS = { Casa = true, Trabajo = true, Taller = true, Punto = true, Otro = true }

RegisterNetEvent('vimp-phone:placeSave', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    local name = trim(data.name, 48)
    local cat = VALID_PLACE_CATS[data.category] and data.category or 'Punto'
    local x, y, z = tonumber(data.x), tonumber(data.y), tonumber(data.z)
    if name == '' or not x or not y or not z then
        TriggerClientEvent('vimp-phone:toast', src, 'Nombre o coordenadas inválidas.', 'error')
        return
    end

    MySQL.insert.await([[
        INSERT INTO vimp_phone_places (owner_number, name, category, x, y, z, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
    ]], { acc.phone_number, name, cat, x, y, z, nowSec() })

    TriggerClientEvent('vimp-phone:placesUpdated', src, fetchPlaces(acc.phone_number))
    TriggerClientEvent('vimp-phone:toast', src, 'Ubicación guardada: ' .. name, 'success')
end)

RegisterNetEvent('vimp-phone:placeDelete', function(placeId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(placeId)
    if not acc or not id then return end

    MySQL.update.await('DELETE FROM vimp_phone_places WHERE id = ? AND owner_number = ?', { id, acc.phone_number })
    TriggerClientEvent('vimp-phone:placesUpdated', src, fetchPlaces(acc.phone_number))
end)

-- ---- Servicios / Emergencias -----------------------------------------------------------------------

local VALID_SERVICES = {
    police = 'Policía (911)',
    ems = 'EMS / Ambulancia',
    mechanic = 'Mecánico',
    taxi = 'Taxi',
    staff = 'Staff',
}

RegisterNetEvent('vimp-phone:serviceAlert', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    local svcKey = tostring(data.service or '')
    if not VALID_SERVICES[svcKey] then return end
    local msg = trim(data.message, 220)
    if msg == '' then msg = 'Solicitud de asistencia en mi ubicación.' end
    local x, y, z = tonumber(data.x) or 0.0, tonumber(data.y) or 0.0, tonumber(data.z) or 0.0

    MySQL.insert.await([[
        INSERT INTO vimp_phone_alerts (caller_number, caller_name, service, message, x, y, z, status, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, 'open', ?)
    ]], { acc.phone_number, acc.owner_name, svcKey, msg, x, y, z, nowSec() })

    for _, pid in ipairs(GetPlayers()) do
        local p = tonumber(pid)
        if p then
            local pAcc = accountsBySrc[p]
            if canSeeDispatch(p) then
                TriggerClientEvent('vimp-phone:alertsUpdated', p, fetchAlerts(p, pAcc and pAcc.phone_number or ''))
                if p ~= src then
                    TriggerClientEvent('vimp-phone:serviceIncoming', p, {
                        service = svcKey,
                        serviceLabel = VALID_SERVICES[svcKey],
                        callerName = acc.owner_name,
                        callerNumber = acc.phone_number,
                        message = msg,
                    })
                end
            elseif p == src then
                TriggerClientEvent('vimp-phone:alertsUpdated', p, fetchAlerts(p, acc.phone_number))
            end
        end
    end

    TriggerClientEvent('vimp-phone:toast', src, 'Alerta enviada a ' .. VALID_SERVICES[svcKey], 'success')
end)

RegisterNetEvent('vimp-phone:serviceResolve', function(alertId)
    local src = source
    local acc = ensureAccount(src)
    local id = tonumber(alertId)
    if not acc or not id or not canSeeDispatch(src) then return end

    MySQL.update.await("UPDATE vimp_phone_alerts SET status = 'done' WHERE id = ?", { id })
    for _, pid in ipairs(GetPlayers()) do
        local p = tonumber(pid)
        if p and canSeeDispatch(p) then
            local pAcc = accountsBySrc[p]
            TriggerClientEvent('vimp-phone:alertsUpdated', p, fetchAlerts(p, pAcc and pAcc.phone_number or ''))
        end
    end
end)

-- ---- Cartera (VI:MP Pay) -----------------------------------------------------------------------------

local function pushWallet(src, phoneNumber)
    TriggerClientEvent('vimp-phone:walletUpdated', src, {
        balance = ensureWalletBalance(phoneNumber),
        transactions = fetchTransactions(phoneNumber),
    })
end

local transferring = {}  -- [src] = true while one transfer of that player runs

RegisterNetEvent('vimp-phone:walletTransfer', function(data)
    local src = source
    if Config.EnableWallet == false or transferring[src] then return end
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end
    transferring[src] = true
    local ok, err = pcall(function()

    local toNumber = normalizeNumber(data.to)
    local amount = math.floor(tonumber(data.amount) or 0)
    local note = trim(data.note, 80)

    if toNumber == '' or toNumber == acc.phone_number then
        TriggerClientEvent('vimp-phone:toast', src, 'Número de destino no válido.', 'error')
        return
    end
    if amount <= 0 or amount > 100000000 then
        TriggerClientEvent('vimp-phone:toast', src, 'Cantidad no válida.', 'error')
        return
    end

    local destExists = MySQL.scalar.await('SELECT 1 FROM vimp_phone_accounts WHERE phone_number = ? LIMIT 1', { toNumber })
    if not destExists then
        TriggerClientEvent('vimp-phone:toast', src, 'El número ' .. toNumber .. ' no existe.', 'error')
        return
    end

    local myBal = ensureWalletBalance(acc.phone_number)
    if myBal < amount then
        TriggerClientEvent('vimp-phone:toast', src, 'Saldo insuficiente.', 'error')
        return
    end

    ensureWalletBalance(toNumber)
    local ts = nowSec()
    -- The money leaves first, and only if it is there: two transfers at once (or a script taking money meanwhile)
    -- can no longer both pass the check above and pay out twice.
    local taken = MySQL.update.await('UPDATE vimp_phone_wallets SET balance = balance - ?, updated_at = ? WHERE phone_number = ? AND balance >= ?',
        { amount, ts, acc.phone_number, amount })
    if (tonumber(taken) or 0) < 1 then
        TriggerClientEvent('vimp-phone:toast', src, 'Saldo insuficiente.', 'error')
        return
    end
    local ok = MySQL.transaction.await({
        { query = 'UPDATE vimp_phone_wallets SET balance = balance + ?, updated_at = ? WHERE phone_number = ?', values = { amount, ts, toNumber } },
        { query = 'INSERT INTO vimp_phone_transactions (from_number, to_number, amount, note, created_at) VALUES (?, ?, ?, ?, ?)', values = { acc.phone_number, toNumber, amount, note, ts } },
    })

    if not ok then
        MySQL.update.await('UPDATE vimp_phone_wallets SET balance = balance + ? WHERE phone_number = ?', { amount, acc.phone_number })
        TriggerClientEvent('vimp-phone:toast', src, 'No se pudo completar la transferencia.', 'error')
        return
    end

    pushWallet(src, acc.phone_number)
    TriggerClientEvent('vimp-phone:toast', src, ('Enviaste $%d a %s'):format(amount, toNumber), 'success')

    local targetSrc = findOnlineSourceByNumber(toNumber, src)
    if targetSrc and GetPlayerName(targetSrc) then
        pushWallet(targetSrc, toNumber)
        local senderName = lookupContactName(toNumber, acc.phone_number) or acc.phone_number
        TriggerClientEvent('vimp-phone:toast', targetSrc, ('Recibiste $%d de %s'):format(amount, senderName), 'success')
    end
    end)
    transferring[src] = nil
    if not ok then print(('^1[vimp-phone] wallet transfer of %s failed: %s^7'):format(tostring(src), tostring(err))) end
end)

-- ---- ajustes ---------------------------------------------------------------------------------------

local VALID_WALLPAPERS = {
    ['titanium-desert'] = true, ['midnight-aurora'] = true, ['deep-ocean'] = true,
    ['sunset-silk'] = true, ['emerald-nebula'] = true, ['obsidian-gold'] = true,
}
local VALID_FINISHES = { desert = true, natural = true, black = true, blue = true }
local VALID_RINGTONES = { reflection = true, radial = true, silk = true, arpeggio = true }

RegisterNetEvent('vimp-phone:settingsSave', function(data)
    local src = source
    local acc = ensureAccount(src)
    if not acc or type(data) ~= 'table' then return end

    if data.wallpaper and VALID_WALLPAPERS[data.wallpaper] then acc.wallpaper = data.wallpaper end
    if data.finish and VALID_FINISHES[data.finish] then acc.finish = data.finish end
    if data.ringtone and VALID_RINGTONES[data.ringtone] then acc.ringtone = data.ringtone end
    if data.silent ~= nil then acc.silent = data.silent and true or false end
    if data.darkMode ~= nil then acc.dark_mode = data.darkMode and true or false end

    MySQL.update.await([[
        UPDATE vimp_phone_accounts
        SET wallpaper = ?, finish = ?, ringtone = ?, silent = ?, dark_mode = ?
        WHERE identifier = ?
    ]], { acc.wallpaper, acc.finish, acc.ringtone, acc.silent and 1 or 0, acc.dark_mode and 1 or 0, acc.identifier })

    TriggerClientEvent('vimp-phone:settingsUpdated', src, {
        wallpaper = acc.wallpaper,
        finish = acc.finish,
        ringtone = acc.ringtone,
        silent = acc.silent,
        darkMode = acc.dark_mode,
    })
end)

-- ---- the phone in the hand -------------------------------------------------------------------------
-- Who holds the game's phone now, and with which state: everyone's game shows it on that player's copy.

holdingBySrc = {}  -- [src] = phone state (declared above requestSync)

RegisterNetEvent('vimp-phone:holding', function(state)
    local src = source
    state = math.floor(tonumber(state) or -1)
    if state < -1 or state > 64 then return end
    if state < 0 then
        if holdingBySrc[src] == nil then return end
        holdingBySrc[src] = nil
    else
        if holdingBySrc[src] == state then return end
        holdingBySrc[src] = state
    end
    TriggerClientEvent('vimp-phone:peerHolding', -1, src, state)
end)

-- ---- ciclo de vida del jugador ---------------------------------------------------------------------

AddEventHandler('playerDropped', function()
    local src = source
    local callId = playerCall[src]
    if callId then
        local call = activeCalls[callId]
        local status = (call and call.state == 'active') and 'answered' or 'missed'
        endCall(callId, status, 'El otro jugador se desconectó')
    end
    local acc = accountsBySrc[src]
    if acc and srcByNumber[acc.phone_number] == src then
        srcByNumber[acc.phone_number] = nil
    end
    accountsBySrc[src] = nil
    transferring[src] = nil
    lastPhotoAt[src] = nil
    if holdingBySrc[src] then
        holdingBySrc[src] = nil
        TriggerClientEvent('vimp-phone:peerHolding', -1, src, -1)
    end
end)

-- ---- exports para otros recursos -------------------------------------------------------------------

exports('GetPlayerPhoneNumber', function(src)
    local acc = ensureAccount(src)
    return acc and acc.phone_number or nil
end)

exports('GetSourceByPhoneNumber', function(number)
    local norm = normalizeNumber(number)
    if norm == '' then return nil end
    return findOnlineSourceByNumber(norm)
end)

exports('GetBalance', function(src)
    local acc = ensureAccount(src)
    return acc and ensureWalletBalance(acc.phone_number) or 0
end)

exports('AddMoney', function(src, amount, note)
    local acc = ensureAccount(src)
    amount = math.floor(tonumber(amount) or 0)
    if not acc or amount <= 0 then return false end
    ensureWalletBalance(acc.phone_number)
    local ts = nowSec()
    MySQL.update.await('UPDATE vimp_phone_wallets SET balance = balance + ?, updated_at = ? WHERE phone_number = ?', { amount, ts, acc.phone_number })
    MySQL.insert.await('INSERT INTO vimp_phone_transactions (from_number, to_number, amount, note, created_at) VALUES (?, ?, ?, ?, ?)', { 'SYSTEM', acc.phone_number, amount, trim(note or 'Depósito', 80), ts })
    pushWallet(src, acc.phone_number)
    return true
end)

exports('RemoveMoney', function(src, amount, note)
    local acc = ensureAccount(src)
    amount = math.floor(tonumber(amount) or 0)
    if not acc or amount <= 0 then return false end
    local bal = ensureWalletBalance(acc.phone_number)
    if bal < amount then return false end
    local ts = nowSec()
    MySQL.update.await('UPDATE vimp_phone_wallets SET balance = balance - ?, updated_at = ? WHERE phone_number = ?', { amount, ts, acc.phone_number })
    MySQL.insert.await('INSERT INTO vimp_phone_transactions (from_number, to_number, amount, note, created_at) VALUES (?, ?, ?, ?, ?)', { acc.phone_number, 'SYSTEM', amount, trim(note or 'Pago', 80), ts })
    pushWallet(src, acc.phone_number)
    return true
end)
