local obs = obslua
local microphone = 'Meu microfone'
local status = 'Instale Image Reaction e ShaderFilter antes de criar a cena.'
local scene_name = 'Avatar restaurado'

local function exists(name)
    local source = obs.obs_get_source_by_name(name)
    if source then obs.obs_source_release(source); return true end
    return false
end

local function resolve(settings)
    for _, key in ipairs({'file1', 'file2', 'audio_source', 'face_colors', 'face_mask',
                          'eye_art', 'eye_pupils', 'paw_art', 'paw_motion'}) do
        local value = obs.obs_data_get_string(settings, key)
        if value == '@MIC' then
            obs.obs_data_set_string(settings, key, microphone)
        elseif value:sub(1, 2) == '@/' then
            obs.obs_data_set_string(settings, key, script_path() .. value:sub(3))
        end
    end
end

local function restore()
    if exists(scene_name) or exists('Image Reaction') or exists('Image Reaction 2') then
        status = 'Já existem fontes ou uma cena com esses nomes. Use uma coleção de cenas nova.'
        return
    end
    local file = io.open(script_path() .. 'obs-avatar.json', 'rb')
    if not file then status = 'Arquivo obs-avatar.json ausente.'; return end
    local json = file:read('*a')
    file:close()
    local manifest = obs.obs_data_create_from_json(json)
    if not manifest then status = 'Não foi possível ler a configuração.'; return end
    local inputs = obs.obs_data_get_array(manifest, 'inputs')
    local sources, scene = {}, nil
    local ok, err = pcall(function()
        if not inputs or obs.obs_data_array_count(inputs) ~= 2 then error('Lista de fontes inválida') end
        for i = 0, obs.obs_data_array_count(inputs) - 1 do
            local input = obs.obs_data_array_item(inputs, i)
            local settings = obs.obs_data_get_obj(input, 'settings')
            resolve(settings)
            local source = obs.obs_source_create(obs.obs_data_get_string(input, 'kind'),
                obs.obs_data_get_string(input, 'name'), settings, nil)
            obs.obs_data_release(settings)
            if not source then obs.obs_data_release(input); error('Image Reaction não está disponível') end
            sources[#sources + 1] = source
            local filters = obs.obs_data_get_array(input, 'filters')
            for j = 0, obs.obs_data_array_count(filters) - 1 do
                local entry = obs.obs_data_array_item(filters, j)
                local config = obs.obs_data_get_obj(entry, 'settings')
                resolve(config)
                local shader_path = obs.obs_data_get_string(entry, 'shader_file')
                if shader_path ~= '' then
                    local shader = io.open(script_path() .. shader_path, 'rb')
                    if not shader then
                        obs.obs_data_release(config)
                        obs.obs_data_release(entry)
                        obs.obs_data_array_release(filters)
                        obs.obs_data_release(input)
                        error('Shader ausente: ' .. shader_path)
                    end
                    local text = shader:read('*a')
                    shader:close()
                    obs.obs_data_set_string(config, 'shader_text', text)
                end
                local filter = obs.obs_source_create_private(obs.obs_data_get_string(entry, 'kind'),
                    obs.obs_data_get_string(entry, 'name'), config, nil)
                obs.obs_data_release(config)
                if not filter then
                    obs.obs_data_release(entry)
                    obs.obs_data_array_release(filters)
                    obs.obs_data_release(input)
                    error('Filtro indisponível. Confira o ShaderFilter e os filtros do OBS')
                end
                obs.obs_source_set_enabled(filter, obs.obs_data_get_bool(entry, 'enabled'))
                obs.obs_source_filter_add(source, filter)
                obs.obs_source_filter_set_index(source, filter, j)
                obs.obs_source_release(filter)
                obs.obs_data_release(entry)
            end
            obs.obs_data_array_release(filters)
            obs.obs_data_release(input)
        end
        scene = obs.obs_scene_create(scene_name)
        if not scene then error('Não foi possível criar a cena') end
        for i, source in ipairs(sources) do
            local item = obs.obs_scene_add(scene, source)
            if not item then error('Não foi possível adicionar o avatar à cena') end
            if i > 1 then obs.obs_sceneitem_set_visible(item, false) end
        end
    end)
    if scene then obs.obs_scene_release(scene) end
    for _, source in ipairs(sources) do obs.obs_source_release(source) end
    if inputs then obs.obs_data_array_release(inputs) end
    obs.obs_data_release(manifest)
    status = ok and 'Cena criada. Abra a cena Avatar restaurado e carregue os scripts dos efeitos.' or tostring(err)
    obs.script_log(ok and obs.LOG_INFO or obs.LOG_ERROR, status)
end

local function apply_layouts()
    local file = io.open(script_path() .. 'avatar-layouts.json', 'rb')
    if not file then obs.script_log(obs.LOG_ERROR, 'avatar-layouts.json ausente'); return end
    local json = file:read('*a')
    file:close()
    local manifest = obs.obs_data_create_from_json('{"layouts":' .. json .. '}')
    if not manifest then return end
    local layouts = obs.obs_data_get_array(manifest, 'layouts')
    local scenes = obs.obs_frontend_get_scenes()
    for i = 0, obs.obs_data_array_count(layouts) - 1 do
        local layout = obs.obs_data_array_item(layouts, i)
        local scene_name_saved = obs.obs_data_get_string(layout, 'scene')
        local source_name = obs.obs_data_get_string(layout, 'source')
        for _, scene_source in ipairs(scenes or {}) do
            if obs.obs_source_get_name(scene_source) == scene_name_saved then
                local scene = obs.obs_scene_from_source(scene_source)
                local source = obs.obs_get_source_by_name(source_name)
                if scene and source and not obs.obs_scene_find_source(scene, source_name) then
                    local item = obs.obs_scene_add(scene, source)
                    if item then
                        local info = obs.obs_transform_info()
                        obs.obs_sceneitem_get_info2(item, info)
                        info.pos.x = obs.obs_data_get_double(layout, 'x')
                        info.pos.y = obs.obs_data_get_double(layout, 'y')
                        info.scale.x = obs.obs_data_get_double(layout, 'scaleX')
                        info.scale.y = obs.obs_data_get_double(layout, 'scaleY')
                        info.rot = obs.obs_data_get_double(layout, 'rotation')
                        info.alignment = obs.obs_data_get_int(layout, 'alignment')
                        obs.obs_sceneitem_set_info2(item, info)
                        obs.obs_sceneitem_set_visible(item, obs.obs_data_get_bool(layout, 'visible'))
                    end
                end
                if source then obs.obs_source_release(source) end
                break
            end
        end
        obs.obs_data_release(layout)
    end
    if scenes then obs.source_list_release(scenes) end
    obs.obs_data_array_release(layouts)
    obs.obs_data_release(manifest)
    obs.script_log(obs.LOG_INFO, 'Posições aplicadas às cenas existentes sem essa fonte.')
end

function script_description()
    return 'Cria uma cena de avatar com os filtros do backup. Instale Image Reaction e ShaderFilter primeiro.'
end

function script_properties()
    local p = obs.obs_properties_create()
    obs.obs_properties_add_text(p, 'mic', 'Nome exato da fonte de microfone no OBS', obs.OBS_TEXT_DEFAULT)
    obs.obs_properties_add_text(p, 'status', status, obs.OBS_TEXT_INFO)
    obs.obs_properties_add_button(p, 'restore', 'Criar cena de avatar', function() restore(); return true end)
    obs.obs_properties_add_button(p, 'layouts', 'Adicionar avatar às cenas existentes', function() apply_layouts(); return false end)
    return p
end

function script_defaults(settings)
    obs.obs_data_set_default_string(settings, 'mic', 'Meu microfone')
end

function script_update(settings)
    microphone = obs.obs_data_get_string(settings, 'mic')
end
