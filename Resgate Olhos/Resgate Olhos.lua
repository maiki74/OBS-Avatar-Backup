local obs = obslua
local hotkey, active_filters, started, pending
local duration = 450
local filter_name = 'Olhos saltados - sem pausa'
local reset_on_load

local function collect_filters(quiet)
    local result = {}
    for _, name in ipairs({'Image Reaction', 'Image Reaction 2'}) do
        local source = obs.obs_get_source_by_name(name)
        local filter = source and obs.obs_source_get_filter_by_name(source, filter_name)
        if source then obs.obs_source_release(source) end
        if not filter then
            for _, f in ipairs(result) do obs.obs_source_release(f) end
            if not quiet then obs.script_log(obs.LOG_ERROR, 'Filtro de olhos ausente em ' .. name) end
            return nil
        end
        result[#result+1] = filter
    end
    return result
end

local function stop()
    if not active_filters then return end
    for _, filter in ipairs(active_filters) do
        obs.obs_source_set_enabled(filter, false)
        obs.obs_source_release(filter)
    end
    active_filters, started = nil, nil
end

local function start()
    -- Repeated redemptions extend the effect without restarting the animation.
    if active_filters then started = obs.os_gettime_ns(); return end
    local filters = collect_filters()
    if not filters then return end
    active_filters = filters
    started = obs.os_gettime_ns()
    for _, filter in ipairs(filters) do
        local settings = obs.obs_source_get_settings(filter)
        obs.obs_data_set_int(settings, 'redeem_started_ns', started)
        obs.obs_source_update(filter, settings)
        obs.obs_data_release(settings)
        obs.obs_source_set_enabled(filter, true)
    end
end

local function tick()
    if reset_on_load then
        local filters = collect_filters(true)
        if not filters then return end
        for _, filter in ipairs(filters) do
            obs.obs_source_set_enabled(filter, false)
            obs.obs_source_release(filter)
        end
        reset_on_load = false
    end
    if pending then pending = false; start() end
    if started and tonumber(obs.os_gettime_ns() - started) / 1e9 >= duration then stop() end
end

function script_description()
    return 'Olhos saltados por 450 segundos. A animação original do avatar continua durante o efeito.'
end

function script_properties()
    local p = obs.obs_properties_create()
    obs.obs_properties_add_button(p, 'test', 'Testar resgate', function() pending=true; return false end)
    obs.obs_properties_add_button(p, 'stop', 'Parar resgate', function() pending=false; stop(); return false end)
    return p
end

function script_load(settings)
    reset_on_load = true
    hotkey = obs.obs_hotkey_register_frontend('resgate_olhos.disparar', 'Resgate: olhos saltados',
        function(pressed) if pressed then pending=true end end)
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
