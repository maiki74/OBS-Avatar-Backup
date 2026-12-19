local obs = obslua

local source_name = ""
local on_ms = 35000
local off_ms = 90000
local visible = true

local function visit_items(items, action)
    for _, item in ipairs(items or {}) do
        local source = obs.obs_sceneitem_get_source(item)
        if source then
            action(item, obs.obs_source_get_name(source))
        end
        if obs.obs_sceneitem_is_group(item) then
            visit_items(obs.obs_sceneitem_group_enum_items(item), action)
        end
    end
    if items then
        obs.sceneitem_list_release(items)
    end
end

local function visit_scenes(action)
    local scenes = obs.obs_frontend_get_scenes()
    for _, source in ipairs(scenes or {}) do
        local scene = obs.obs_scene_from_source(source)
        if scene then
            visit_items(obs.obs_scene_enum_items(scene), action)
        end
    end
    if scenes then
        obs.source_list_release(scenes)
    end
end

local function apply_visibility()
    local found = false
    visit_scenes(function(item, name)
        if name == source_name then
            found = true
            obs.obs_sceneitem_set_visible(item, visible)
        end
    end)

    if not found then
        local source = obs.obs_get_source_by_name(source_name)
        if source then
            local flags = obs.obs_source_get_output_flags(source)
            if bit.band(flags, obs.OBS_SOURCE_AUDIO) ~= 0 then
                obs.obs_source_set_muted(source, not visible)
            end
            obs.obs_source_release(source)
        end
    end
end

local function next_phase()
    obs.timer_remove(next_phase)
    visible = not visible
    apply_visibility()
    obs.timer_add(next_phase, visible and on_ms or off_ms)
end

function script_description()
    return "Mostra e oculta uma fonte em ciclo. Escolha a fonte e os tempos em segundos. "
        .. "Quando a fonte é um áudio global, alterna entre ativar e silenciar."
end

function script_defaults(settings)
    obs.obs_data_set_default_int(settings, "time_show", 35)
    obs.obs_data_set_default_int(settings, "time_hide", 90)
end

function script_properties()
    local properties = obs.obs_properties_create()
    local choices = obs.obs_properties_add_list(properties, "source", "Fonte",
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(choices, "Nenhuma", "")

    local names = {}
    local sources = obs.obs_enum_sources()
    for _, source in ipairs(sources or {}) do
        local name = obs.obs_source_get_name(source)
        if name and name ~= "" then names[name] = true end
    end
    if sources then
        obs.source_list_release(sources)
    end
    visit_scenes(function(_, name)
        if name and name ~= "" then names[name] = true end
    end)

    local sorted = {}
    for name in pairs(names) do sorted[#sorted + 1] = name end
    table.sort(sorted)
    for _, name in ipairs(sorted) do
        obs.obs_property_list_add_string(choices, name, name)
    end
    obs.obs_properties_add_int(properties, "time_show", "Tempo ligada (segundos)", 1, 86400, 1)
    obs.obs_properties_add_int(properties, "time_hide", "Tempo desligada (segundos)", 1, 86400, 1)
    return properties
end

function script_update(settings)
    obs.timer_remove(next_phase)
    source_name = obs.obs_data_get_string(settings, "source") or ""
    on_ms = math.max(1, obs.obs_data_get_int(settings, "time_show")) * 1000
    off_ms = math.max(1, obs.obs_data_get_int(settings, "time_hide")) * 1000
    visible = true
    if source_name ~= "" then
        apply_visibility()
        obs.timer_add(next_phase, on_ms)
    end
end

function script_unload()
    obs.timer_remove(next_phase)
end
