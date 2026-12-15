-- vimp-iphone18pro (client)
-- Puente NUI del iPhone 18 Pro, voz de llamadas con la voz propia de VI:MP (o pma-voice) y telemetría local.

local PHONE_KEY = GetConvar('vimp_phone_key', Config.DefaultKey or 'M')
local phoneOpen = false
local synced = false

local activeVoice = {
    active = false,
    channel = 0,
    peerServerId = 0,
    muted = false,
    speaker = false,
}

-- ---- call voice -------------------------------------------------------------------------------------
-- Calls use VI:MP's own voice: the same microphone and connection as proximity chat, nothing else to
-- install. While a call is connected our voice goes two ways at once: to the other caller, wherever they
-- are (heard flat, as a phone), and to the players near us, as without a call. With pma-voice running,
-- its call channel is used instead and pma-voice keeps everything else.
--
-- Why calls were silent before: the phone takes the keyboard (SetNuiFocus) while it is open, and the
-- game does not read the push-to-talk key while a page has the keyboard. The page now passes that key
-- on (pttDown / pttUp below), and VI:MP's script push-to-talk (control 249) talks for it.

local CALL_TARGET = 1
local VOICE_RANGE = tonumber(GetConvar('vimp_phone_voice_range', tostring(Config.VoiceRange or 15))) or 15
local PTT_KEY = GetConvar('vimp_phone_ptt_key', Config.PushToTalkKey or 'N')
local CALL_VOLUME = 0.95
local SPEAKER_VOLUME = 1.35

local pttHeld = false
local touchedVoice = false  -- we only hand VI:MP's voice back to proximity if we ever took it

local function hasPmaVoice()
    return type(GetResourceState) == 'function' and GetResourceState('pma-voice') == 'started'
end

local function call(fn, ...)
    if type(fn) == 'function' then pcall(fn, ...) end
end

-- Players near us (server ids), so a call does not cut us off from them.
local function nearbyServerIds()
    local ids = {}
    local me = PlayerPedId()
    if not me or me == 0 then return ids end
    local here = GetEntityCoords(me)
    for _, p in ipairs(GetActivePlayers()) do
        if p ~= PlayerId() then
            local ped = GetPlayerPed(p)
            if ped and ped ~= 0 and DoesEntityExist(ped) and #(GetEntityCoords(ped) - here) <= VOICE_RANGE then
                ids[#ids + 1] = GetPlayerServerId(p)
            end
        end
    end
    return ids
end

-- Who our voice goes to: the other caller and the players near us.
local function refreshCallTarget()
    call(MumbleClearVoiceTargetPlayers, CALL_TARGET)
    if activeVoice.peerServerId > 0 then
        call(MumbleAddVoiceTargetPlayerByServerId, CALL_TARGET, activeVoice.peerServerId)
    end
    for _, id in ipairs(nearbyServerIds()) do
        if id ~= activeVoice.peerServerId then
            call(MumbleAddVoiceTargetPlayerByServerId, CALL_TARGET, id)
        end
    end
end

local function joinCallVoice(channel, peerServerId)
    activeVoice.active = true
    activeVoice.channel = tonumber(channel) or 0
    activeVoice.peerServerId = tonumber(peerServerId) or 0
    activeVoice.muted = false
    activeVoice.speaker = false

    if hasPmaVoice() then
        pcall(function() exports['pma-voice']:setCallChannel(activeVoice.channel) end)
        return
    end

    touchedVoice = true
    call(MumbleSetTalkerProximity, VOICE_RANGE)
    call(MumbleClearVoiceTarget, CALL_TARGET)
    refreshCallTarget()
    call(MumbleSetVoiceTarget, CALL_TARGET)
    if activeVoice.peerServerId > 0 then
        call(MumbleSetVolumeOverrideByServerId, activeVoice.peerServerId, CALL_VOLUME)
    end
    call(MumbleSetActive, true)

    -- Players walk in and out of range during a call: keep the list current.
    CreateThread(function()
        while activeVoice.active do
            Wait(500)
            if activeVoice.active then refreshCallTarget() end
        end
    end)
end

local function leaveCallVoice()
    pttHeld = false
    if not activeVoice.active then return end
    local oldPeer = activeVoice.peerServerId

    activeVoice.active = false
    activeVoice.channel = 0
    activeVoice.peerServerId = 0
    activeVoice.muted = false
    activeVoice.speaker = false

    if hasPmaVoice() then
        pcall(function() exports['pma-voice']:setCallChannel(0) end)
        return
    end
    if not touchedVoice then return end

    -- Back to plain proximity chat, at the range we were heard at before the call.
    call(MumbleSetVoiceTarget, 0)
    call(MumbleClearVoiceTarget, CALL_TARGET)
    call(MumbleSetTalkerProximity, VOICE_RANGE)
    if oldPeer > 0 then
        call(MumbleSetVolumeOverrideByServerId, oldPeer, -1.0)
    end
    call(MumbleSetActive, true)
end

local function setCallMute(muted)
    activeVoice.muted = muted and true or false
    if not activeVoice.active then return end
    if activeVoice.muted then pttHeld = false end
    if hasPmaVoice() then return end
    call(MumbleSetActive, not activeVoice.muted)
end

local function setCallSpeaker(speaker)
    activeVoice.speaker = speaker and true or false
    if not activeVoice.active or activeVoice.peerServerId <= 0 or hasPmaVoice() then return end
    call(MumbleSetVolumeOverrideByServerId, activeVoice.peerServerId, activeVoice.speaker and SPEAKER_VOLUME or CALL_VOLUME)
end

-- Push-to-talk while the phone has the keyboard: the page tells us the key is held.
RegisterNUICallback('pttDown', function(_, cb)
    if activeVoice.active and not activeVoice.muted and not pttHeld then
        pttHeld = true
        CreateThread(function()
            while pttHeld and activeVoice.active do
                SetControlNormal(0, 249, 1.0)
                Wait(50)
            end
        end)
    end
    cb({ ok = true })
end)

RegisterNUICallback('pttUp', function(_, cb)
    pttHeld = false
    cb({ ok = true })
end)

-- ---- utilidades del juego --------------------------------------------------------------------------

local function getGameTelemetry()
    local ped = PlayerPedId()
    local x, y, z = 0.0, 0.0, 0.0
    local speedKmh = 0
    local inVehicle = false
    local heading = 0
    local health = 100

    if ped and ped ~= 0 and DoesEntityExist(ped) then
        local coords = GetEntityCoords(ped)
        if coords then
            x, y, z = coords.x, coords.y, coords.z
        end
        pcall(function()
            if type(GetEntityHeading) == 'function' then
                heading = math.floor((GetEntityHeading(ped) or 0) % 360)
            end
        end)
        local veh = 0
        pcall(function()
            if type(GetVehiclePedIsIn) == 'function' then
                veh = GetVehiclePedIsIn(ped, false) or 0
            end
        end)
        inVehicle = veh ~= 0 and DoesEntityExist(veh)
        pcall(function()
            if type(GetEntitySpeed) == 'function' then
                local speed = GetEntitySpeed(inVehicle and veh or ped) or 0.0
                speedKmh = math.floor(speed * 3.6 + 0.5)
            end
        end)
        pcall(function()
            if type(GetEntityHealth) == 'function' then
                health = math.max(0, math.min(100, (GetEntityHealth(ped) or 200) - 100))
            end
        end)
    end

    local hour, minute = 12, 0
    pcall(function()
        if type(GetClockHours) == 'function' then hour = GetClockHours() end
        if type(GetClockMinutes) == 'function' then minute = GetClockMinutes() end
    end)

    return {
        hour = hour,
        minute = minute,
        x = tonumber(string.format('%.1f', x)),
        y = tonumber(string.format('%.1f', y)),
        z = tonumber(string.format('%.1f', z)),
        heading = heading,
        speedKmh = speedKmh,
        inVehicle = inVehicle,
        health = health,
        keyHint = PHONE_KEY,
        pttKey = PTT_KEY,
    }
end

-- ---- abrir / cerrar teléfono -----------------------------------------------------------------------

local function setPhoneOpen(state)
    phoneOpen = state and true or false
    if not phoneOpen then pttHeld = false end
    if phoneOpen then
        TriggerServerEvent('vimp-phone:requestSync')
    end
    SendNUIMessage({
        type = phoneOpen and 'open' or 'close',
        telemetry = getGameTelemetry(),
    })
    SetNuiFocus(phoneOpen, phoneOpen)
end

RegisterCommand(Config.Command or 'phone', function()
    setPhoneOpen(not phoneOpen)
end, false)

RegisterKeyMapping(Config.Command or 'phone', 'Abrir / cerrar iPhone 18 Pro', 'keyboard', PHONE_KEY)

-- Sincronización inicial al cargar el recurso
CreateThread(function()
    Wait(1200)
    TriggerServerEvent('vimp-phone:requestSync')
    synced = true
end)

-- Actualizar reloj/telemetría mientras el teléfono está abierto
CreateThread(function()
    while true do
        Wait(phoneOpen and 1000 or 4000)
        if phoneOpen then
            SendNUIMessage({
                type = 'telemetry',
                telemetry = getGameTelemetry(),
            })
        end
    end
end)

-- ---- callbacks desde el NUI ------------------------------------------------------------------------

RegisterNUICallback('close', function(_, cb)
    setPhoneOpen(false)
    cb({ ok = true })
end)

RegisterNUICallback('callStart', function(data, cb)
    if type(data) == 'table' and data.number then
        TriggerServerEvent('vimp-phone:callStart', tostring(data.number))
    end
    cb({ ok = true })
end)

RegisterNUICallback('callAccept', function(data, cb)
    TriggerServerEvent('vimp-phone:callAccept', type(data) == 'table' and data.callId or nil)
    cb({ ok = true })
end)

RegisterNUICallback('callDecline', function(data, cb)
    TriggerServerEvent('vimp-phone:callDecline', type(data) == 'table' and data.callId or nil)
    cb({ ok = true })
end)

RegisterNUICallback('callHangup', function(data, cb)
    TriggerServerEvent('vimp-phone:callHangup', type(data) == 'table' and data.callId or nil)
    cb({ ok = true })
end)

RegisterNUICallback('callMute', function(data, cb)
    setCallMute(type(data) == 'table' and data.muted)
    cb({ ok = true, muted = activeVoice.muted })
end)

RegisterNUICallback('callSpeaker', function(data, cb)
    setCallSpeaker(type(data) == 'table' and data.speaker)
    cb({ ok = true, speaker = activeVoice.speaker })
end)

RegisterNUICallback('contactSave', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('vimp-phone:contactSave', data)
    end
    cb({ ok = true })
end)

RegisterNUICallback('contactDelete', function(data, cb)
    if type(data) == 'table' and data.id then
        TriggerServerEvent('vimp-phone:contactDelete', data.id)
    end
    cb({ ok = true })
end)

RegisterNUICallback('contactToggleFavorite', function(data, cb)
    if type(data) == 'table' and data.id then
        TriggerServerEvent('vimp-phone:contactToggleFavorite', data.id)
    end
    cb({ ok = true })
end)

RegisterNUICallback('messageSend', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('vimp-phone:messageSend', data)
    end
    cb({ ok = true })
end)

RegisterNUICallback('messagesMarkRead', function(data, cb)
    if type(data) == 'table' and data.peer then
        TriggerServerEvent('vimp-phone:messagesMarkRead', data.peer)
    end
    cb({ ok = true })
end)

RegisterNUICallback('shareLocation', function(data, cb)
    if type(data) == 'table' and data.to then
        local t = getGameTelemetry()
        local body = ('[GPS:%.1f,%.1f] Mi ubicación actual'):format(t.x, t.y)
        TriggerServerEvent('vimp-phone:messageSend', { to = data.to, body = body })
    end
    cb({ ok = true })
end)

RegisterNUICallback('setWaypoint', function(data, cb)
    if type(data) == 'table' and tonumber(data.x) and tonumber(data.y) then
        pcall(function()
            if type(SetNewWaypoint) == 'function' then
                SetNewWaypoint(tonumber(data.x) + 0.0, tonumber(data.y) + 0.0)
            end
        end)
        SendNUIMessage({ type = 'toast', text = 'Ruta marcada en el GPS.', kind = 'success' })
    end
    cb({ ok = true })
end)

RegisterNUICallback('noteSave', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('vimp-phone:noteSave', data)
    end
    cb({ ok = true })
end)

RegisterNUICallback('noteDelete', function(data, cb)
    if type(data) == 'table' and data.id then
        TriggerServerEvent('vimp-phone:noteDelete', data.id)
    end
    cb({ ok = true })
end)

RegisterNUICallback('youtubeSave', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('vimp-phone:youtubeSave', data)
    end
    cb({ ok = true })
end)

RegisterNUICallback('youtubeDelete', function(data, cb)
    if type(data) == 'table' and data.id then
        TriggerServerEvent('vimp-phone:youtubeDelete', data.id)
    end
    cb({ ok = true })
end)

RegisterNUICallback('adCreate', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('vimp-phone:adCreate', data)
    end
    cb({ ok = true })
end)

RegisterNUICallback('adDelete', function(data, cb)
    if type(data) == 'table' and data.id then
        TriggerServerEvent('vimp-phone:adDelete', data.id)
    end
    cb({ ok = true })
end)

RegisterNUICallback('placeSaveCurrent', function(data, cb)
    if type(data) == 'table' then
        local t = getGameTelemetry()
        TriggerServerEvent('vimp-phone:placeSave', {
            name = data.name,
            category = data.category,
            x = t.x,
            y = t.y,
            z = t.z,
        })
    end
    cb({ ok = true })
end)

RegisterNUICallback('placeDelete', function(data, cb)
    if type(data) == 'table' and data.id then
        TriggerServerEvent('vimp-phone:placeDelete', data.id)
    end
    cb({ ok = true })
end)

RegisterNUICallback('serviceAlert', function(data, cb)
    if type(data) == 'table' then
        local t = getGameTelemetry()
        TriggerServerEvent('vimp-phone:serviceAlert', {
            service = data.service,
            message = data.message,
            x = t.x,
            y = t.y,
            z = t.z,
        })
    end
    cb({ ok = true })
end)

RegisterNUICallback('serviceResolve', function(data, cb)
    if type(data) == 'table' and data.id then
        TriggerServerEvent('vimp-phone:serviceResolve', data.id)
    end
    cb({ ok = true })
end)

RegisterNUICallback('walletTransfer', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('vimp-phone:walletTransfer', data)
    end
    cb({ ok = true })
end)

RegisterNUICallback('settingsSave', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('vimp-phone:settingsSave', data)
    end
    cb({ ok = true })
end)

-- ---- eventos desde el servidor ---------------------------------------------------------------------

RegisterNetEvent('vimp-phone:syncData', function(payload)
    SendNUIMessage({
        type = 'sync',
        data = payload,
        telemetry = getGameTelemetry(),
    })
end)

RegisterNetEvent('vimp-phone:contactsUpdated', function(contacts)
    SendNUIMessage({ type = 'contacts', contacts = contacts })
end)

RegisterNetEvent('vimp-phone:callsUpdated', function(calls)
    SendNUIMessage({ type = 'calls', calls = calls })
end)

RegisterNetEvent('vimp-phone:notesUpdated', function(notes)
    SendNUIMessage({ type = 'notes', notes = notes })
end)

RegisterNetEvent('vimp-phone:youtubeUpdated', function(videos)
    SendNUIMessage({ type = 'youtube', videos = videos })
end)

RegisterNetEvent('vimp-phone:adsUpdated', function(ads)
    SendNUIMessage({ type = 'ads', ads = ads })
end)

RegisterNetEvent('vimp-phone:placesUpdated', function(places)
    SendNUIMessage({ type = 'places', places = places })
end)

RegisterNetEvent('vimp-phone:alertsUpdated', function(alerts)
    SendNUIMessage({ type = 'alerts', alerts = alerts })
end)

RegisterNetEvent('vimp-phone:serviceIncoming', function(alert)
    SendNUIMessage({ type = 'serviceIncoming', alert = alert, keyHint = PHONE_KEY })
end)

RegisterNetEvent('vimp-phone:walletUpdated', function(wallet)
    SendNUIMessage({ type = 'wallet', wallet = wallet })
end)

RegisterNetEvent('vimp-phone:settingsUpdated', function(settings)
    SendNUIMessage({ type = 'settings', settings = settings })
end)

RegisterNetEvent('vimp-phone:messageReceived', function(msg, incoming, senderName)
    SendNUIMessage({
        type = 'message',
        message = msg,
        incoming = incoming and true or false,
        senderName = senderName,
        keyHint = PHONE_KEY,
    })
end)

RegisterNetEvent('vimp-phone:callOutgoing', function(call)
    SendNUIMessage({ type = 'callOutgoing', call = call })
end)

RegisterNetEvent('vimp-phone:callIncoming', function(call)
    SendNUIMessage({ type = 'callIncoming', call = call, keyHint = PHONE_KEY })
end)

RegisterNetEvent('vimp-phone:callConnected', function(call)
    joinCallVoice(call.channel, call.peerServerId)
    SendNUIMessage({ type = 'callConnected', call = call })
end)

RegisterNetEvent('vimp-phone:callEnded', function(info)
    leaveCallVoice()
    SendNUIMessage({ type = 'callEnded', info = info })
end)

RegisterNetEvent('vimp-phone:toast', function(text, kind)
    SendNUIMessage({ type = 'toast', text = text, kind = kind or 'info' })
end)

-- ---- limpieza al detener el recurso ----------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    leaveCallVoice()
    if phoneOpen then
        SetNuiFocus(false, false)
    end
end)
