local obs = obslua
local name = 'PetPet'
local duration = 7.2
local pending, started, hotkey
local filters = {}
local reset_on_load = true

local function normalize_filter(filter)
    local settings = obs.obs_source_get_settings(filter)
    local shader = obs.obs_data_get_string(settings, 'shader_text')
    local old_neck = 'float2 neck = float2(300.0, 449.0);'
    local new_neck = 'float2 neck = float2(364.0, 449.0);'
    local neck_at = string.find(shader, old_neck, 1, true)
    if neck_at then
        shader = string.sub(shader, 1, neck_at - 1) .. new_neck .. string.sub(shader, neck_at + #old_neck)
    end
    local old = 'float settle = 1.0 - smoothstep(6.87, 7.2, clock);'
    local new = 'float settle = (1.0 - smoothstep(6.87, 7.2, clock)) * smoothstep(0.55, 1.35, clock);'
    local at = string.find(shader, old, 1, true)
    if at then
        shader = string.sub(shader, 1, at - 1) .. new .. string.sub(shader, at + #old)
    end
    local old_edge = '? image.Sample(textureSampler, pixel * uv_pixel_interval)'
    local new_edge = '? float4(0.0, 0.0, 0.0, 0.0)'
    local edge_at = string.find(shader, old_edge, 1, true)
    if edge_at then
        shader = string.sub(shader, 1, edge_at - 1) .. new_edge .. string.sub(shader, edge_at + #old_edge)
    end
    obs.obs_data_set_string(settings, 'shader_text', shader)
    obs.obs_data_set_int(settings, 'expand_top', 0)
    obs.obs_data_set_int(settings, 'expand_left', 0)
    obs.obs_data_set_int(settings, 'expand_right', 0)
    obs.obs_source_update(filter, settings)
    obs.obs_data_release(settings)
end

local function collect()
    local result = {}
    for _, source_name in ipairs({'Image Reaction', 'Image Reaction 2'}) do
        local source = obs.obs_get_source_by_name(source_name)
        if source then
            local filter = obs.obs_source_get_filter_by_name(source, name)
            if filter then
                normalize_filter(filter)
                result[#result + 1] = filter
            end
            obs.obs_source_release(source)
        end
    end
    return result
end

local function stop()
    pending = false
    for _, filter in ipairs(filters) do
        obs.obs_source_set_enabled(filter, false)
        obs.obs_source_release(filter)
    end
    filters, started = {}, nil
end

local function tick()
    if reset_on_load then
        filters = collect()
        if #filters == 0 then return end
        local requested = pending
        stop()
        pending, reset_on_load = requested, false
    end
    if pending then
        stop()
        filters = collect()
        started = obs.os_gettime_ns()
        for _, filter in ipairs(filters) do
            local settings = obs.obs_source_get_settings(filter)
            obs.obs_data_set_int(settings, 'redeem_started_ns', started)
            obs.obs_source_update(filter, settings)
            obs.obs_data_release(settings)
            obs.obs_source_set_enabled(filter, true)
        end
    elseif started and tonumber(obs.os_gettime_ns() - started) / 1e9 >= duration then
        stop()
    end
end

function script_description()
    return 'PetPet com física. A luva desliza no cabelo e o avatar reage à pressão.'
end

function script_properties()
    local props = obs.obs_properties_create()
    obs.obs_properties_add_button(props, 'test', 'Testar PetPet', function() pending = true; return false end)
    obs.obs_properties_add_button(props, 'stop', 'Parar PetPet', function() stop(); return false end)
    return props
end

function script_load(settings)
    reset_on_load = true
    hotkey = obs.obs_hotkey_register_frontend('petpet.disparar', 'Resgate: PetPet',
        function(pressed) if pressed then pending = true end end)
    local keys = obs.obs_data_get_array(settings, 'hotkey')
    obs.obs_hotkey_load(hotkey, keys)
    obs.obs_data_array_release(keys)
    obs.timer_add(tick, 25)
end

function script_save(settings)
    local keys = obs.obs_hotkey_save(hotkey)
    obs.obs_data_set_array(settings, 'hotkey', keys)
    obs.obs_data_array_release(keys)
end

function script_unload()
    obs.timer_remove(tick)
    stop()
    if hotkey then obs.obs_hotkey_unregister(hotkey) end
end
