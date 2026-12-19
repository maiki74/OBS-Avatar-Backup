local obs = obslua
local hotkey, filters, started, active_duration, pending
local reset_on_load = true
local duration = 120
local filter_name = 'Rosto meme'

local function collect_filters(quiet)
    local result = {}
    for _, name in ipairs({'Image Reaction', 'Image Reaction 2'}) do
        local source = obs.obs_get_source_by_name(name)
        local filter = source and obs.obs_source_get_filter_by_name(source, filter_name)
        if source then obs.obs_source_release(source) end
        if not filter then
            for _, f in ipairs(result) do obs.obs_source_release(f) end
            if not quiet then obs.script_log(obs.LOG_ERROR, 'Filtro Rosto meme ausente em ' .. name) end
            return nil
        end
        result[#result+1] = filter
    end
    return result
end

local function stop()
    pending = false
    local current = filters or collect_filters(true)
    for _, f in ipairs(current or {}) do
        obs.obs_source_set_enabled(f, false)
        obs.obs_source_release(f)
    end
    filters, started = nil, nil
end

local function start(seconds)
    filters = filters or collect_filters()
    if not filters then return end
    started, active_duration = obs.os_gettime_ns(), seconds
    for _, f in ipairs(filters) do
        obs.obs_source_set_enabled(f, false)
        local settings = obs.obs_source_get_settings(f)
        obs.obs_data_set_double(settings, 'face_duration', seconds)
        obs.obs_data_set_int(settings, 'redeem_started_ns', started)
        obs.obs_source_update(f, settings)
        obs.obs_data_release(settings)
        obs.obs_source_set_enabled(f, true)
    end
end

local function tick()
    if reset_on_load then
        local found = collect_filters(true)
        if not found then return end
        for _, f in ipairs(found) do
            obs.obs_source_set_enabled(f, false)
            obs.obs_source_release(f)
        end
        reset_on_load = false
    end
    if pending then
        local seconds = pending
        pending = nil
        start(seconds)
    end
    if started and tonumber(obs.os_gettime_ns()-started)/1e9 >= active_duration then stop() end
end

function script_description()
    return 'Troca somente o rosto pelo desenho. Mantém a respiração do avatar.'
end
function script_defaults(settings)
    obs.obs_data_set_default_int(settings, 'duration', 120)
end
function script_properties()
    local p = obs.obs_properties_create()
    obs.obs_properties_add_int(p, 'duration', 'Duração do teste (segundos)', 1, 3600, 1)
    obs.obs_properties_add_button(p, 'test', 'Testar rosto', function() pending=duration; return false end)
    obs.obs_properties_add_button(p, 'stop', 'Parar rosto', function() stop(); return false end)
    return p
end
function script_update(settings)
    duration = math.max(1, math.min(3600, obs.obs_data_get_int(settings, 'duration')))
end
function script_load(settings)
    reset_on_load = true
    hotkey = obs.obs_hotkey_register_frontend('rosto_meme.disparar', 'Resgate: rosto meme',
        function(pressed) if pressed then pending=120 end end)
    local a = obs.obs_data_get_array(settings, 'hotkey')
    obs.obs_hotkey_load(hotkey, a)
    obs.obs_data_array_release(a)
    obs.timer_add(tick, 30)
end
function script_save(settings)
    local a = obs.obs_hotkey_save(hotkey)
    obs.obs_data_set_array(settings, 'hotkey', a)
    obs.obs_data_array_release(a)
end
function script_unload()
    obs.timer_remove(tick)
    stop()
    if hotkey then obs.obs_hotkey_unregister(hotkey) end
end
