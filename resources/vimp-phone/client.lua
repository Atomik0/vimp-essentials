-- vimp-phone (client)
-- Puente NUI del VI:MP Phone, voz de llamadas con la voz propia de VI:MP (o pma-voice) y telemetría local.

-- The first word only: a server.cfg line like `setr vimp_phone_key M # the phone` gives "M # the phone".
local function firstWord(s, default)
    return tostring(s or ''):match('^%s*(%S+)') or default
end

local PHONE_KEY = firstWord(GetConvar('vimp_phone_key', Config.DefaultKey or 'M'), 'M'):upper()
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
local VOICE_RANGE = tonumber(firstWord(GetConvar('vimp_phone_voice_range', tostring(Config.VoiceRange or 15)))) or 15
local PTT_KEY = firstWord(GetConvar('vimp_phone_ptt_key', Config.PushToTalkKey or 'N'), 'N')
local CALL_VOLUME = 0.95
local SPEAKER_VOLUME = 1.0  -- MumbleSetVolumeOverrideByServerId takes 0.0..1.0

local pttHeld = false
local touchedVoice = false  -- we only hand VI:MP's voice back to proximity if we ever took it
local voiceRun = 0          -- one refresh thread per call

local function hasPmaVoice()
    return type(GetResourceState) == 'function' and GetResourceState('pma-voice') == 'started'
end

local function hasVoiceResource()
    return type(GetResourceState) == 'function' and GetResourceState('voice') == 'started'
end

-- The key the player talks with: VI:MP's own (the launcher's voice_key) once voice runs, else the server's setting.
local function currentPttKey()
    local vs = type(GetVimpVoiceState) == 'function' and GetVimpVoiceState() or nil
    if type(vs) == 'table' and type(vs.key) == 'string' and vs.key ~= '' then return vs.key end
    return PTT_KEY
end

-- VI:MP keeps one voice setup: that of the resource that set it last. After a call it is ours, so hand back what
-- the server's voice gives: its `voice_range` with the voice resource, and a closed microphone without one.
local function voiceAfterCall()
    if hasVoiceResource() then
        call(MumbleSetTalkerProximity, tonumber(firstWord(GetConvar('voice_range', '15'))) or 15)
        call(MumbleSetActive, true)
    else
        call(MumbleSetTalkerProximity, VOICE_RANGE)
        call(MumbleSetActive, false)
    end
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
    voiceRun = voiceRun + 1
    local run = voiceRun
    CreateThread(function()
        while activeVoice.active and run == voiceRun do
            Wait(500)
            if activeVoice.active and run == voiceRun then refreshCallTarget() end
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

    -- Back to plain proximity chat, as the server's voice has it.
    call(MumbleSetVoiceTarget, 0)
    call(MumbleClearVoiceTarget, CALL_TARGET)
    if oldPeer > 0 then
        call(MumbleSetVolumeOverrideByServerId, oldPeer, -1.0)
    end
    voiceAfterCall()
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

-- ---- the phone in the hand -------------------------------------------------------------------------
-- While the phone is open our ped holds the game's own phone, and so does its copy in the other players' games.
-- The game's MOBILE natives, named by rage.tools for this build (1.0.2.1) and called by hash:
--   _CREATE_MOBILE_PHONE_FOR_PED    (0x2EFDEBB5CEDC5AA1) (ped, unused, state, float, bool, any, bool): gives the ped
--                                   the phone in its hand, in that state. Read in the exe: the third argument is the
--                                   state it is created in (the same value _SET_MOBILE_PHONE_STATE_FOR_PED takes)
--   _SET_MOBILE_PHONE_STATE_FOR_PED (0xC0E4642E65478112) (ped, state): changes the state of a phone the ped already
--                                   has, and does nothing without one (in the exe); -1 puts it away
--   _DESTROY_MOBILE_PHONE_FOR_PED   (0x90BBF18029130F9D) (ped, bool, bool): puts the phone away
--   _GET_MOBILE_PHONE_STATE_FOR_PED (0xA0567FFC02A30D36) (ped) -> state, -1 without a phone
--   _IS_PED_MOBILE_PHONE_ACTIVE     (0x7030AF245D52AA90) (ped) -> bool
-- Seen in the game (staging, 2026-12-17): neither the create nor the state setter takes the phone out of our ped's
-- pocket; the game's own phone (the arrow up) does, and the game then reports it with state -1 and
-- IS_PED_RUNNING_MOBILE_PHONE_TASK true. Once it is out, the state setter works on it (state 5 read back) and the
-- destroy puts it away. INPUT_PHONE (0x4CF871D0) pressed with SET_CONTROL_VALUE_NEXT_FRAME did not take it out either
-- (third test). So our ped takes it out with VI:MP's PressVimpPhoneButton (VI-MP/VI-MP#284), which makes the game see
-- the arrow up pressed; on a VI:MP without it the phone opens without the game's phone in the hand.
-- `/phonestate <n>` tries another state on the phone in the hand.

local HOLD_STATE = tonumber(Config.PhoneHoldState) or 5
local CAMERA_STATE = tonumber(Config.CameraState) or 10
local holding = -1           -- the state we asked for our ped (-1: none)
local peers = {}             -- [server id] = state the other players' peds hold

local function native(name, ...)
    local fn = _G[name]
    if type(fn) ~= 'function' then return nil end
    local ok, res = pcall(fn, ...)
    if ok then return res end
    return nil
end

local function phoneStateOf(ped)
    return tonumber(native('N_0xa0567ffc02a30d36', ped)) or -1
end

local function setPhoneState(ped, state)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    if state < 0 then
        native('N_0x90bbf18029130f9d', ped, false, false)
    elseif phoneStateOf(ped) == -1 then
        native('N_0x2efdebb5cedc5aa1', ped, false, state, -1.0, false, 0, false)
    else
        native('N_0xc0e4642e65478112', ped, state)
    end
end

local function logPhone(what)
    local ped = PlayerPedId()
    SetTimeout(500, function()
        print(('[vimp-phone] %s: the game says state %d, phone active %s, phone task %s'):format(what, phoneStateOf(ped),
            tostring(native('N_0x7030af245d52aa90', ped)), tostring(native('IsPedRunningMobilePhoneTask', ped, false))))
    end)
end

local function hasPhone(ped)
    return native('IsPedRunningMobilePhoneTask', ped, false) == true
end

-- The game's phone button, as the arrow up presses it (VI:MP's PressVimpPhoneButton); then_(out) once the game had
-- a moment to take it out.
local pressedAt, closedAt = -100000, -100000
local function pressPhone(then_)
    pressedAt = GetGameTimer()
    if type(PressVimpPhoneButton) ~= 'function' then
        print('[vimp-phone] this VI:MP has no PressVimpPhoneButton: the phone opens without the game\'s phone in the hand')
        return
    end
    if not PressVimpPhoneButton() then
        print('[vimp-phone] PressVimpPhoneButton could not press the phone button')
        return
    end
    CreateThread(function()
        local untilAt = GetGameTimer() + 1500
        while GetGameTimer() < untilAt and not hasPhone(PlayerPedId()) do Wait(50) end
        if then_ then then_(hasPhone(PlayerPedId())) end
    end)
end

-- Our ped: take the phone out (state) or put it away (-1), and tell the server so the others see it.
local function holdPhone(state)
    if state == holding then return end
    holding = state
    local me = PlayerPedId()
    TriggerServerEvent('vimp-phone:holding', state)
    if state < 0 then
        closedAt = GetGameTimer()
        setPhoneState(me, -1)
        logPhone('phone put away')
    elseif hasPhone(me) then
        native('N_0xc0e4642e65478112', me, state)
        logPhone('phone already out, state ' .. state)
    else
        pressPhone(function(out)
            if not out then
                print('[vimp-phone] the game did not take its phone out after PressVimpPhoneButton')
                return
            end
            if holding ~= state then return end
            if state ~= HOLD_STATE then native('N_0xc0e4642e65478112', PlayerPedId(), state) end
            logPhone('phone taken out with PressVimpPhoneButton, state ' .. state)
        end)
    end
end

-- `/phonestate <n>`: holds the phone with state n (and -1 puts it away), to find the right one in the game.
RegisterCommand('phonestate', function(_, args)
    local n = tonumber(args[1])
    if not n then
        print(('[vimp-phone] /phonestate <n>: now %d (open: %d, camera: %d)'):format(phoneStateOf(PlayerPedId()), HOLD_STATE, CAMERA_STATE))
        return
    end
    holding = nil
    holdPhone(math.floor(n))
end, false)

-- The other players: the server says who holds a phone; their copies here hold it too. A copy that comes into range
-- (a new ped) or that the sync put back gets it again.
local function applyPeer(serverId, state)
    serverId = tonumber(serverId)
    if not serverId or serverId == GetPlayerServerId(PlayerId()) then return end
    state = tonumber(state) or -1
    local p = GetPlayerFromServerId(serverId)
    local ped = (p and p ~= -1) and GetPlayerPed(p) or 0
    if state < 0 then
        peers[serverId] = nil
        setPhoneState(ped, -1)
    else
        peers[serverId] = state
        setPhoneState(ped, state)
    end
end

RegisterNetEvent('vimp-phone:peerHolding', applyPeer)

RegisterNetEvent('vimp-phone:peersHolding', function(list)
    if type(list) ~= 'table' then return end
    for id, state in pairs(list) do applyPeer(id, state) end
end)

CreateThread(function()
    while true do
        Wait(1000)
        for id, state in pairs(peers) do
            local p = GetPlayerFromServerId(id)
            local ped = (p and p ~= -1) and GetPlayerPed(p) or 0
            if ped ~= 0 and DoesEntityExist(ped) and phoneStateOf(ped) ~= state then setPhoneState(ped, state) end
        end
    end
end)

-- ---- the camera ------------------------------------------------------------------------------------
-- The game's phone camera on our ped (rage.tools, MOBILE): _CAN_PED_START_CELL_CAM (0x954E99E9B5AD21EC),
-- _START_CELL_CAM_FOR_PED (0x9D116AD25640C507), _IS_CELL_CAM_ACTIVE_FOR_PED (0xE2EB7E2EB1B8BA6C),
-- _EXIT_CELL_CAM_FOR_PED (0x63F2CFDEDA1DC8D3), _CYCLE_CELL_CAM_FILTER_FOR_PED (0x53FA6326711A0183, ped, forward),
-- _SELECT_NEXT_CELL_CAM_LENS_FOR_PED (0x6ACBD6952CABDC9E), _SELECT_PREVIOUS_CELL_CAM_LENS_FOR_PED (0x024B350665F335D4).
-- The page steps aside and gives the keyboard back: Enter takes the picture, Backspace goes back to the phone, the
-- arrows change the filter (left, right) and the lens (up, down).

local cameraOn = false

local function stopCamera(backToPhone)
    if not cameraOn then return end
    cameraOn = false
    local ped = PlayerPedId()
    if native('N_0xe2eb7e2eb1b8ba6c', ped) then native('N_0x63f2cfdeda1dc8d3', ped) end
    SendNUIMessage({ type = 'cameraOff' })
    if backToPhone and phoneOpen then
        holdPhone(HOLD_STATE)
        SetNuiFocus(true, true)
    end
end

-- The game's camera on the phone in the hand: first as the phone is, then in Config.CameraState (in the third test
-- state 10 brought the phone close to the face but the game still said it could not start the camera).
local function tryCamera(ped, how)
    local can = native('N_0x954e99e9b5ad21ec', ped)
    local started = can and native('N_0x9d116ad25640c507', ped)
    print(('[vimp-phone] camera (%s): can start %s, started %s, active %s (phone state %d, phone task %s)'):format(how,
        tostring(can), tostring(started), tostring(native('N_0xe2eb7e2eb1b8ba6c', ped)), phoneStateOf(ped),
        tostring(hasPhone(ped))))
    return started
end

local function startCamera()
    if cameraOn then return end
    local ped = PlayerPedId()
    cameraOn = true
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'cameraOn' })
    SetTimeout(300, function()
        if not cameraOn then return end
        if tryCamera(ped, 'phone as it is') then return end
        holdPhone(CAMERA_STATE)
        SetTimeout(400, function()
            if not cameraOn or tryCamera(ped, 'state ' .. CAMERA_STATE) then return end
            SendNUIMessage({ type = 'toast', text = 'La cámara del juego no se abrió.', kind = 'error' })
        end)
    end)
end

local function cameraKey(name, vk, fn)
    if type(RegisterRawKeymap) ~= 'function' then return end
    RegisterRawKeymap('vimp-phone-cam-' .. name, function() if cameraOn then fn() end end, function() end, vk)
end

-- The picture: TakeVimpScreenshot (VI:MP's client) copies the game's frame without the pages on it, so the camera's
-- hints are not in it. The page makes the thumbnail and hands both back (photoSave), sent to the server latent.
local shooting = false
cameraKey('shot', 0x0D, function()
    local canSave = type(TakeVimpScreenshot) == 'function'
    SendNUIMessage({ type = 'cameraShot', canSave = canSave })
    if not canSave or shooting then return end
    shooting = true
    TakeVimpScreenshot({ width = Config.PhotoWidth or 1280, quality = Config.PhotoQuality or 0.85 }, function(data, err)
        shooting = false
        if data then
            SendNUIMessage({ type = 'photoTaken', data = data })
        else
            print('[vimp-phone] camera: no picture: ' .. tostring(err))
            SendNUIMessage({ type = 'cameraError', text = 'No se pudo guardar la foto.' })
        end
    end)
end)

RegisterNUICallback('photoSave', function(data, cb)
    if type(data) == 'table' and type(data.data) == 'string' and type(data.thumb) == 'string' then
        TriggerLatentServerEvent('vimp-phone:photoSave', 200000, data.data, data.thumb)
    end
    cb({ ok = true })
end)

RegisterNUICallback('photosGet', function(_, cb)
    TriggerServerEvent('vimp-phone:photosGet')
    cb({ ok = true })
end)

RegisterNUICallback('photoGet', function(data, cb)
    if type(data) == 'table' and tonumber(data.id) then TriggerServerEvent('vimp-phone:photoGet', tonumber(data.id)) end
    cb({ ok = true })
end)

RegisterNUICallback('photoDelete', function(data, cb)
    if type(data) == 'table' and tonumber(data.id) then TriggerServerEvent('vimp-phone:photoDelete', tonumber(data.id)) end
    cb({ ok = true })
end)

RegisterNetEvent('vimp-phone:photosUpdated', function(photos)
    SendNUIMessage({ type = 'photos', photos = photos })
end)

RegisterNetEvent('vimp-phone:photo', function(id, data)
    SendNUIMessage({ type = 'photo', id = id, data = data })
end)
cameraKey('back', 0x08, function() stopCamera(true) end)
cameraKey('left', 0x25, function() native('N_0x53fa6326711a0183', PlayerPedId(), false) end)
cameraKey('right', 0x27, function() native('N_0x53fa6326711a0183', PlayerPedId(), true) end)
cameraKey('up', 0x26, function() native('N_0x6acbd6952cabdc9e', PlayerPedId()) end)
cameraKey('down', 0x28, function() native('N_0x024b350665f335d4', PlayerPedId()) end)

RegisterNUICallback('cameraStart', function(_, cb)
    startCamera()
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
        pttKey = currentPttKey(),
    }
end

-- ---- abrir / cerrar teléfono -----------------------------------------------------------------------

local lastToggle = -100000
local function setPhoneOpen(state)
    lastToggle = GetGameTimer()
    phoneOpen = state and true or false
    if not phoneOpen then
        pttHeld = false
        stopCamera(false)
    end
    holdPhone(phoneOpen and HOLD_STATE or -1)
    if phoneOpen then
        TriggerServerEvent('vimp-phone:requestSync')
    end
    SendNUIMessage({
        type = phoneOpen and 'open' or 'close',
        telemetry = getGameTelemetry(),
    })
    SetNuiFocus(phoneOpen, phoneOpen)
end

-- One press of the phone key reaches both the page (which closes the phone) and this key mapping (once the page let
-- the keyboard go), so a toggle within 400 ms of the last one is the same press.
RegisterCommand(Config.Command or 'phone', function()
    if GetGameTimer() - lastToggle < 400 then return end
    setPhoneOpen(not phoneOpen)
end, false)

RegisterKeyMapping(Config.Command or 'phone', 'Abrir / cerrar el VI:MP Phone', 'keyboard', PHONE_KEY)

-- The game's own phone (the arrow up) is this phone: when it comes out with ours closed, ours opens on it; when the
-- game puts it away (the arrow up again, a car, a fall) after it was out, ours closes. Ours closing (its key, Escape)
-- puts the game's away too.
CreateThread(function()
    local sawPhone, goneSince = false, nil
    while true do
        Wait(250)
        local me = PlayerPedId()
        local out = hasPhone(me)
        local now = GetGameTimer()
        if not phoneOpen then
            sawPhone, goneSince = false, nil
            if holding == -1 and out and now - closedAt > 1000 then
                print('[vimp-phone] the game took its phone out: the VI:MP Phone opens on it')
                holding = HOLD_STATE
                TriggerServerEvent('vimp-phone:holding', HOLD_STATE)
                setPhoneOpen(true)
                sawPhone = true
            end
        elseif out then
            sawPhone, goneSince = true, nil
        elseif sawPhone and not cameraOn and now - pressedAt > 2000 then
            goneSince = goneSince or now
            if now - goneSince >= 750 then
                print('[vimp-phone] the game put its phone away: the VI:MP Phone closes')
                sawPhone, goneSince = false, nil
                setPhoneOpen(false)
            end
        end
    end
end)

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
    stopCamera(false)
    if holding and holding >= 0 then setPhoneState(PlayerPedId(), -1) end
    for id in pairs(peers) do applyPeer(id, -1) end
    if phoneOpen then
        SetNuiFocus(false, false)
    end
end)
