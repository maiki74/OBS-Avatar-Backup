local obs = obslua
local bonk = dofile(script_path() .. 'Bonk.lua')
local config, animation, hotkey
local queued = 0
local scene_change_callback
local HOTKEY = 'cabelo_no_obs.disparar'
local expression_filters = {'Rosto meme', 'Olhos saltados - sem pausa'}

local function log(message, level)
    obs.script_log(level or obs.LOG_INFO, message)
end

local function stop()
    bonk.restore()
    local run = animation
    if not run then return end
    animation = nil
    for _, layer in ipairs(run.layers) do
        if layer.hidden then obs.obs_sceneitem_set_visible(layer.original, true) end
        if layer.hair then obs.obs_sceneitem_remove(layer.hair) end
        if layer.body then obs.obs_sceneitem_remove(layer.body) end
        obs.obs_sceneitem_release(layer.original)
    end
    if run.scenes then obs.source_list_release(run.scenes) end
    for _, avatar in ipairs(run.avatars) do
        for _, filter in ipairs(avatar.filters) do
            obs.obs_source_release(filter.original)
            obs.obs_source_release(filter.body)
        end
        if avatar.hair_source then obs.obs_source_release(avatar.hair_source) end
        if avatar.body_source then obs.obs_source_release(avatar.body_source) end
    end
    if run.suspended then obs.obs_frontend_defer_save_end() end
end

local function read_png_size(path)
    local file = io.open(path, 'rb')
    if not file then return end
    local header = file:read(24)
    file:close()
    if not header or #header ~= 24 or header:sub(1, 8) ~= '\137PNG\r\n\26\n' or header:sub(13, 16) ~= 'IHDR' then return end
    local function uint32(offset)
        local a, b, c, d = header:byte(offset, offset + 3)
        return ((a * 256 + b) * 256 + c) * 256 + d
    end
    return uint32(17), uint32(21)
end

local function avatar_names()
    if config.source == 'Image Reaction' or config.source == 'Image Reaction 2' then
        return {config.source, config.source == 'Image Reaction' and 'Image Reaction 2' or 'Image Reaction'}
    end
    return {config.source}
end

local function sync_filters(avatar)
    for _, pair in ipairs(avatar.filters) do
        local enabled = obs.obs_source_enabled(pair.original)
        if enabled then
            local settings = obs.obs_source_get_settings(pair.original)
            local started = obs.obs_data_get_int(settings, 'redeem_started_ns')
            if not pair.enabled or pair.started ~= started then
                obs.obs_source_set_enabled(pair.body, false)
                local update = obs.obs_data_create()
                if obs.obs_data_has_user_value(settings, 'face_duration') then
                    obs.obs_data_set_double(update, 'face_duration', obs.obs_data_get_double(settings, 'face_duration'))
                end
                -- Keep the running redemption's phase when the avatar swaps to the bald artwork.
                local elapsed = started > 0 and tonumber(obs.os_gettime_ns() - started) / 1e9 or 0
                obs.obs_data_set_double(update, 'redeem_offset', math.max(0, elapsed))
                obs.obs_source_update(pair.body, update)
                obs.obs_data_release(update)
                obs.obs_source_set_enabled(pair.body, true)
            end
            pair.started = started
            obs.obs_data_release(settings)
        elseif pair.enabled then
            obs.obs_source_set_enabled(pair.body, false)
        end
        pair.enabled = enabled
    end
end

local function create_layers(run, avatar, original)
    local width, height = obs.obs_source_get_width(original), obs.obs_source_get_height(original)
    local expected_width = obs.obs_source_get_base_width(original)
    local expected_height = obs.obs_source_get_base_height(original)
    for _, key in ipairs({'quiet', 'talk', 'hair'}) do
        local w, h = read_png_size(run.settings[key])
        if w ~= expected_width or h ~= expected_height then
            return string.format('Confira o PNG %s. Use a mesma tela do avatar: %d × %d px.', key, expected_width, expected_height)
        end
    end

    local original_settings = obs.obs_source_get_settings(original)
    local body_settings = obs.obs_data_create_from_json(obs.obs_data_get_json(original_settings))
    obs.obs_data_release(original_settings)
    obs.obs_data_set_string(body_settings, 'file1', run.settings.quiet)
    obs.obs_data_set_string(body_settings, 'file2', run.settings.talk)
    obs.obs_data_set_bool(body_settings, 'unload', false)
    avatar.body_source = obs.obs_source_create_private('image_reaction_source', 'Efeito cabelo · Corpo', body_settings)
    obs.obs_data_release(body_settings)

    local hair_settings = obs.obs_data_create()
    obs.obs_data_set_string(hair_settings, 'file', run.settings.hair)
    obs.obs_data_set_bool(hair_settings, 'unload', false)
    avatar.hair_source = obs.obs_source_create_private('image_source', 'Efeito cabelo · Cabelo', hair_settings)
    obs.obs_data_release(hair_settings)
    if not avatar.body_source or not avatar.hair_source then return 'O OBS não conseguiu carregar as camadas.' end
    if obs.obs_source_get_width(avatar.body_source) ~= expected_width or
       obs.obs_source_get_height(avatar.hair_source) ~= expected_height then
        return 'O OBS não conseguiu decodificar os PNGs.'
    end
    obs.obs_source_copy_filters(avatar.body_source, original)
    obs.obs_source_copy_filters(avatar.hair_source, original)
    for _, name in ipairs(expression_filters) do
        local hair_filter = obs.obs_source_get_filter_by_name(avatar.hair_source, name)
        if hair_filter then
            obs.obs_source_filter_remove(avatar.hair_source, hair_filter)
            obs.obs_source_release(hair_filter)
        end
        local base = obs.obs_source_get_filter_by_name(original, name)
        local body = obs.obs_source_get_filter_by_name(avatar.body_source, name)
        if base and body then
            if name == 'Rosto meme' then
                local face = obs.obs_data_create()
                local directory = script_path() .. '../Rosto meme/'
                obs.obs_data_set_string(face, 'face_colors', directory .. 'rosto-careca-cores.png')
                obs.obs_data_set_string(face, 'face_mask', directory .. 'rosto-careca-mascara.png')
                obs.obs_source_update(body, face)
                obs.obs_data_release(face)
            end
            avatar.filters[#avatar.filters + 1] = {original = base, body = body, enabled = obs.obs_source_enabled(body)}
        else
            if base then obs.obs_source_release(base) end
            if body then obs.obs_source_release(body) end
        end
    end
    sync_filters(avatar)
    avatar.width, avatar.height = width, height
end

local function scene_layers(run, avatar, original)
    for _, source in ipairs(run.scenes or {}) do
        local scene = obs.obs_scene_from_source(source)
        local items = scene and obs.obs_scene_enum_items(scene)
        for _, item in ipairs(items or {}) do
            local item_source = obs.obs_sceneitem_get_source(item)
            if obs.obs_source_get_name(item_source) == obs.obs_source_get_name(original) and obs.obs_sceneitem_visible(item) then
                local info, crop = obs.obs_transform_info(), obs.obs_sceneitem_crop()
                obs.obs_sceneitem_get_info2(item, info)
                obs.obs_sceneitem_get_crop(item, crop)
                if info.bounds_type == obs.OBS_BOUNDS_NONE and info.rot == 0 and info.scale.x > 0 and info.scale.y > 0 and
                   crop.left == 0 and crop.top == 0 and crop.right == 0 and crop.bottom == 0 then
                    obs.obs_sceneitem_addref(item)
                    run.layers[#run.layers + 1] = {original = item, scene = scene, info = info, avatar = avatar}
                end
            end
        end
        if items then obs.sceneitem_list_release(items) end
    end
end

local function point(a, b, c, d, t)
    local p = 1 - t
    return p^3*a + 3*p*p*t*b + 3*p*t*t*c + t^3*d
end

local function travel(layer, run, t, returning)
    local x, y = layer.x, layer.y
    local margin = layer.radius + 25
    local sign = run.settings.corner == 'left' and -1 or 1
    local edge = sign == -1 and -margin or run.canvas_width + margin
    local position = obs.vec2()
    local angle
    if returning then
        local progress = t*t*(3 - 2*t)
        position.x = point(edge, x - sign*170, x - sign*90, x, progress)
        position.y = point(-margin, -margin*0.25, y - 165, y, progress)
        angle = sign * (-32*(1 - progress) + 8*math.sin(progress*math.pi*2)*(1 - progress))
    else
        local progress = t*t
        local exit = x > run.canvas_width / 2 and run.canvas_width + margin or -margin
        local direction = x > run.canvas_width / 2 and 1 or -1
        position.x = point(x, x - direction*90, x + direction*150, exit, progress)
        position.y = point(y, y - 220, -margin*0.45, -margin, progress)
        angle = direction * 120 * progress
    end
    obs.obs_sceneitem_set_pos(layer.hair, position)
    obs.obs_sceneitem_set_rot(layer.hair, angle)
end

local function prepare(run)
    for _, layer in ipairs(run.layers) do
        local info, scene = layer.info, layer.scene
        local avatar = layer.avatar
        layer.body = obs.obs_scene_add(scene, avatar.body_source)
        layer.hair = obs.obs_scene_add(scene, avatar.hair_source)
        if not layer.body or not layer.hair then error('O OBS recusou uma camada temporária.') end

        local order = obs.obs_sceneitem_get_order_position(layer.original)
        obs.obs_sceneitem_set_order_position(layer.body, order + 1)
        obs.obs_sceneitem_set_info2(layer.body, info)
        obs.obs_sceneitem_set_scale_filter(layer.body, obs.obs_sceneitem_get_scale_filter(layer.original))

        local width, height = info.scale.x*avatar.width, info.scale.y*avatar.height
        local align = info.alignment
        local horizontal = align % 4
        local vertical = math.floor(align / 4) % 4
        local x = horizontal == 1 and width/2 or (horizontal == 2 and -width/2 or 0)
        local y = vertical == 1 and height/2 or (vertical == 2 and -height/2 or 0)
        layer.x = info.pos.x + x + run.settings.offset_x * info.scale.x
        layer.y = info.pos.y + y + run.settings.offset_y * info.scale.y
        local scale = obs.vec2()
        scale.x = info.scale.x * run.settings.hair_scale
        scale.y = info.scale.y * run.settings.hair_scale
        layer.radius = math.sqrt(width^2 + height^2) * run.settings.hair_scale / 2
        obs.obs_sceneitem_set_alignment(layer.hair, 0)
        obs.obs_sceneitem_set_scale(layer.hair, scale)
        obs.obs_sceneitem_set_scale_filter(layer.hair, obs.obs_sceneitem_get_scale_filter(layer.original))
        travel(layer, run, 0, false)
    end
    for _, layer in ipairs(run.layers) do
        obs.obs_sceneitem_set_visible(layer.original, false)
        layer.hidden = true
    end
    run.started = obs.os_gettime_ns()
    log('Animação iniciada em ' .. #run.layers .. ' cena(s).')
end

local function start()
    local run = {layers = {}, avatars = {}, settings = config, scenes = obs.obs_frontend_get_scenes()}
    animation = run
    local video = obs.obs_video_info()
    if not obs.obs_get_video_info(video) then error('O OBS ainda está carregando o vídeo.') end
    run.canvas_width = video.base_width
    for _, name in ipairs(avatar_names()) do
        local original = obs.obs_get_source_by_name(name)
        if original then
            local avatar = {filters = {}}
            run.avatars[#run.avatars + 1] = avatar
            local ok, problem = pcall(function()
                if obs.obs_source_get_id(original) ~= 'image_reaction_source' then error('Escolha uma fonte do tipo Image Reaction.') end
                local before = #run.layers
                scene_layers(run, avatar, original)
                if #run.layers > before then
                    local invalid = create_layers(run, avatar, original)
                    if invalid then error(invalid) end
                end
            end)
            obs.obs_source_release(original)
            if not ok then error(problem) end
        end
    end
    if #run.layers == 0 then error('Deixe o avatar visível diretamente em uma cena, sem recorte, giro ou caixa delimitadora.') end
    -- Evita salvar a coleção enquanto a fonte original está oculta temporariamente.
    obs.obs_frontend_defer_save_begin()
    run.suspended = true
    prepare(run)
end

local function update()
    local run = animation
    if not run then
        if queued > 0 then
            queued = queued - 1
            start()
        end
        return
    end
    local elapsed = tonumber(obs.os_gettime_ns() - run.started) / 1e9
    local settings = run.settings
    local recover_at = settings.out + settings.hold
    if elapsed >= recover_at + settings.back then
        stop()
        log('Cabelo devolvido ao avatar.')
        return
    end
    for _, avatar in ipairs(run.avatars) do sync_filters(avatar) end
    for _, layer in ipairs(run.layers) do
        if elapsed < settings.out then
            travel(layer, run, elapsed / settings.out, false)
        elseif elapsed < recover_at then
            if not run.hair_hidden then obs.obs_sceneitem_set_visible(layer.hair, false) end
        else
            travel(layer, run, (elapsed - recover_at) / settings.back, true)
            if run.hair_hidden then obs.obs_sceneitem_set_visible(layer.hair, true) end
        end
    end
    run.hair_hidden = elapsed >= settings.out and elapsed < recover_at
end

local function tick()
    bonk.restore()
    if queued > 0 or animation then
        local ok, message = pcall(update)
        if not ok then
            stop()
            queued = 0
            log(message, obs.LOG_ERROR)
        end
    end
    bonk.tick(avatar_names)
end

local function request()
    queued = queued + 1
end

function script_description()
    return '<b>Cabelo voador e Bonk</b><br>Troque os PNGs, ajuste o encaixe e clique em Testar. As três camadas do cabelo precisam ter o tamanho do avatar original. No fim do painel ficam o taco, o som, a intensidade e o teste do Bonk.'
end

function script_defaults(settings)
    obs.obs_data_set_default_string(settings, 'source', 'Image Reaction')
    obs.obs_data_set_default_string(settings, 'quiet', script_path() .. 'careca-calado.png')
    obs.obs_data_set_default_string(settings, 'talk', script_path() .. 'careca-falando.png')
    obs.obs_data_set_default_string(settings, 'hair', script_path() .. 'cabelo.png')
    obs.obs_data_set_default_string(settings, 'corner', 'left')
    obs.obs_data_set_default_double(settings, 'out', 0.85)
    obs.obs_data_set_default_double(settings, 'hold', 60)
    obs.obs_data_set_default_double(settings, 'back', 1.45)
    obs.obs_data_set_default_double(settings, 'hair_scale', 1)
    bonk.defaults(settings, script_path())
end

function script_properties()
    local props = obs.obs_properties_create()
    local sources = obs.obs_properties_add_list(props, 'source', 'Fonte do avatar', obs.OBS_COMBO_TYPE_EDITABLE, obs.OBS_COMBO_FORMAT_STRING)
    local list = obs.obs_enum_sources()
    for _, source in ipairs(list or {}) do
        if obs.obs_source_get_id(source) == 'image_reaction_source' then
            local name = obs.obs_source_get_name(source)
            obs.obs_property_list_add_string(sources, name, name)
        end
    end
    if list then obs.source_list_release(list) end
    obs.obs_properties_add_path(props, 'quiet', 'Careca · boca fechada', obs.OBS_PATH_FILE, 'PNG (*.png)', script_path())
    obs.obs_properties_add_path(props, 'talk', 'Careca · boca aberta', obs.OBS_PATH_FILE, 'PNG (*.png)', script_path())
    obs.obs_properties_add_path(props, 'hair', 'Cabelo separado', obs.OBS_PATH_FILE, 'PNG (*.png)', script_path())
    obs.obs_properties_add_float(props, 'out', 'Saída (s)', 0.2, 5, 0.05)
    obs.obs_properties_add_float(props, 'hold', 'Tempo careca (s)', 0, 300, 0.5)
    obs.obs_properties_add_float(props, 'back', 'Volta (s)', 0.2, 8, 0.05)
    local corners = obs.obs_properties_add_list(props, 'corner', 'Canto de retorno', obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(corners, 'Superior esquerdo', 'left')
    obs.obs_property_list_add_string(corners, 'Superior direito', 'right')
    obs.obs_properties_add_int(props, 'offset_x', 'Encaixe do cabelo · X (px da imagem)', -1000, 1000, 1)
    obs.obs_properties_add_int(props, 'offset_y', 'Encaixe do cabelo · Y (px da imagem)', -1000, 1000, 1)
    obs.obs_properties_add_float(props, 'hair_scale', 'Escala do cabelo (1 = original)', 0.25, 3, 0.01)
    obs.obs_properties_add_button(props, 'test', 'Testar voo do cabelo', function() request(); return false end)
    obs.obs_properties_add_button(props, 'cancel', 'Parar e devolver o cabelo', function() queued = 0; stop(); return false end)
    bonk.properties(props, script_path())
    return props
end

function script_update(settings)
    local next_config = {}
    for _, key in ipairs({'source', 'quiet', 'talk', 'hair', 'corner'}) do
        next_config[key] = obs.obs_data_get_string(settings, key)
    end
    for _, key in ipairs({'out', 'hold', 'back', 'hair_scale'}) do
        next_config[key] = obs.obs_data_get_double(settings, key)
    end
    next_config.offset_x = obs.obs_data_get_int(settings, 'offset_x')
    next_config.offset_y = obs.obs_data_get_int(settings, 'offset_y')
    config = next_config
    bonk.configure(settings, script_path())
end

function script_load(settings)
    script_update(settings)
    hotkey = obs.obs_hotkey_register_frontend(HOTKEY, 'Cabelo voador: disparar efeito', function(pressed)
        if pressed then request() end
    end)
    local saved = obs.obs_data_get_array(settings, 'hotkey')
    obs.obs_hotkey_load(hotkey, saved)
    obs.obs_data_array_release(saved)
    bonk.load(settings)
    scene_change_callback = function(event)
        if event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CHANGING or event == obs.OBS_FRONTEND_EVENT_EXIT then
            queued = 0
            bonk.cancel()
            stop()
        end
    end
    obs.obs_frontend_add_event_callback(scene_change_callback)
    obs.timer_add(tick, 12)
end

function script_save(settings)
    local saved = obs.obs_hotkey_save(hotkey)
    obs.obs_data_set_array(settings, 'hotkey', saved)
    obs.obs_data_array_release(saved)
    bonk.save(settings)
end

function script_unload()
    obs.timer_remove(tick)
    obs.obs_frontend_remove_event_callback(scene_change_callback)
    queued = 0
    bonk.cancel()
    stop()
end
