local obs = obslua

local filter_name = 'PetPet'
local source_names = { 'Image Reaction', 'Image Reaction 2' }
local duration_ms = 7200

local function each_filter(callback)
    for _, source_name in ipairs(source_names) do
        local source = obs.obs_get_source_by_name(source_name)
        if source then
            local filter = obs.obs_source_get_filter_by_name(source, filter_name)
            if filter then
                callback(filter)
                obs.obs_source_release(filter)
            end
            obs.obs_source_release(source)
        end
    end
end

local function disable_all()
    each_filter(function(filter)
        obs.obs_source_set_enabled(filter, false)
    end)
end

local function stop_petpet()
    obs.timer_remove(start_enabled)
    obs.timer_remove(auto_stop)
    disable_all()
end

function auto_stop()
    obs.timer_remove(auto_stop)
    disable_all()
end

function start_enabled()
    obs.timer_remove(start_enabled)
    each_filter(function(filter)
        obs.obs_source_set_enabled(filter, true)
    end)
    obs.timer_add(auto_stop, duration_ms)
end

local function start_petpet()
    stop_petpet()
    obs.timer_add(start_enabled, 25)
end

local function start_button()
    start_petpet()
    return false
end

local function stop_button()
    stop_petpet()
    return false
end

function script_description()
    return 'Botoes de teste para ativar e parar o filtro PetPet.'
end

function script_properties()
    local props = obs.obs_properties_create()
    obs.obs_properties_add_button(props, 'petpet_start_test', 'Ativar PetPet (teste)', start_button)
    obs.obs_properties_add_button(props, 'petpet_stop_test', 'Parar PetPet', stop_button)
    return props
end

function script_unload()
    stop_petpet()
end
