local obs = obslua
local bonk = {}
local run, pending, hotkey, settings
local hit_at, finish_at = 0.36, 1.24
local displaced = {}

local function log(message, level)
    obs.script_log(level or obs.LOG_INFO, message)
end

local function request()
    pending = (pending or 0) + 1
end

function bonk.restore()
    for _, saved in ipairs(displaced) do
        obs.obs_sceneitem_set_info2(saved.item, saved.info)
        obs.obs_sceneitem_release(saved.item)
    end
    displaced = {}
end

function bonk.stop()
    bonk.restore()
    if not run then return end
    for _, layer in ipairs(run.layers) do
        if layer.bat then obs.obs_sceneitem_remove(layer.bat) end
    end
    if run.sound_item then obs.obs_sceneitem_remove(run.sound_item) end
    if run.sound then
        obs.obs_source_media_stop(run.sound)
        obs.obs_source_release(run.sound)
    end
    if run.bat then obs.obs_source_release(run.bat) end
    if run.scenes then obs.source_list_release(run.scenes) end
    if run.suspended then obs.obs_frontend_defer_save_end() end
    run = nil
end

local function avatar(scene, names)
    local body = obs.obs_scene_find_source(scene, 'Efeito cabelo · Corpo')
    if body and obs.obs_sceneitem_visible(body) then return body end
    for _, name in ipairs(names) do
        local normal = obs.obs_scene_find_source(scene, name)
        if normal and obs.obs_sceneitem_visible(normal) then return normal end
    end
end

local function make_source(id, name, key, path, is_media)
    local file = io.open(path, 'rb')
    if not file then error('Arquivo ausente: ' .. path) end
    file:close()
    local props = obs.obs_data_create()
    obs.obs_data_set_string(props, key, path)
    if is_media then
        obs.obs_data_set_bool(props, 'is_local_file', true)
        obs.obs_data_set_bool(props, 'restart_on_activate', true)
        obs.obs_data_set_bool(props, 'close_when_inactive', false)
    end
    local source = obs.obs_source_create_private(id, name, props)
    obs.obs_data_release(props)
    if not source then error('Falha ao carregar ' .. name) end
    return source
end

local function draw_bat(layer, elapsed)
    local drop = math.min(1, elapsed / hit_at)^2.55
    local rebound = math.max(0, (elapsed - hit_at - 0.055) / 0.36)
    if rebound >= 1 then
        if not layer.bat_hidden then obs.obs_sceneitem_set_visible(layer.bat, false) end
        layer.bat_hidden = true
        return
    end
    local lift = 1 - (1 - rebound)^2
    local angle = -39 + 34 * drop - 24 * lift
    local rad = math.rad(angle)
    -- Encosta a lateral da parte larga do taco e tira o taco para cima após o impacto.
    local contact_x, contact_y = layer.size * 0.31, layer.size * 0.054
    local position = obs.vec2()
    position.x = layer.x - (math.cos(rad) * contact_x - math.sin(rad) * contact_y)
                 - layer.size * (0.42 * (1 - drop) + 0.30 * lift)
    position.y = layer.y - (math.sin(rad) * contact_x + math.cos(rad) * contact_y)
                 - layer.size * (0.67 * (1 - drop) + 0.62 * lift)
    obs.obs_sceneitem_set_pos(layer.bat, position)
    obs.obs_sceneitem_set_rot(layer.bat, angle + run.config.angle)
end

local function start(names)
    run = {layers = {}, names = names, config = settings}
    run.scenes = obs.obs_frontend_get_scenes()
    for _, source in ipairs(run.scenes or {}) do
        local scene = obs.obs_scene_from_source(source)
        local target = scene and avatar(scene, names)
        if target then
            local box = obs.matrix4()
            obs.obs_sceneitem_get_box_transform(target, box)
            local vx, vy, origin = box.x, box.y, box.t
            local width = math.sqrt(vx.x * vx.x + vx.y * vx.y)
            local height = math.sqrt(vy.x * vy.x + vy.y * vy.y)
            if width > 5 and height > 5 then
                run.layers[#run.layers + 1] = {
                    scene = scene, name = obs.obs_source_get_name(source),
                    x = origin.x + vx.x * 0.51 + vy.x * 0.125,
                    y = origin.y + vx.y * 0.51 + vy.y * 0.125,
                    size = math.max(110, math.min(400, width * 1.18)), height = height,
                }
            end
        end
    end
    if #run.layers == 0 then bonk.stop(); return end
    run.bat = make_source('image_source', 'Bonk · Taco', 'file', run.config.bat, false)
    local image_width = obs.obs_source_get_width(run.bat)
    if image_width <= 0 then error('Não foi possível abrir a imagem do taco.') end
    run.sound = make_source('ffmpeg_source', 'Bonk · Som', 'local_file', run.config.sound, true)
    obs.obs_source_set_volume(run.sound, run.config.volume / 100)
    if run.config.monitor then
        obs.obs_source_set_monitoring_type(run.sound, obs.OBS_MONITORING_TYPE_MONITOR_AND_OUTPUT)
    end

    -- Não salva a coleção com camadas temporárias ou com o avatar deslocado.
    obs.obs_frontend_defer_save_begin()
    run.suspended = true
    for _, layer in ipairs(run.layers) do
        layer.bat = obs.obs_scene_add(layer.scene, run.bat)
        if not layer.bat then error('O OBS recusou a camada do taco.') end
        local scale = obs.vec2()
        scale.x, scale.y = layer.size / (image_width * 0.86), layer.size / (image_width * 0.86)
        obs.obs_sceneitem_set_alignment(layer.bat, 0)
        obs.obs_sceneitem_set_scale(layer.bat, scale)
        draw_bat(layer, 0)
    end
    run.started = obs.os_gettime_ns()
    log('Bonk iniciado em ' .. #run.layers .. ' cena(s).')
end

local function shake(layer, time, amount)
    local item = avatar(layer.scene, run.names)
    if not item then return end
    local base, animated = obs.obs_transform_info(), obs.obs_transform_info()
    obs.obs_sceneitem_get_info2(item, base)
    obs.obs_sceneitem_get_info2(item, animated)
    obs.obs_sceneitem_addref(item)
    displaced[#displaced + 1] = {item = item, info = base}
    local push = 1.26 * math.exp(-12*time) * (1 - math.exp(-125*time))
    local ring = math.sin(41*time) * math.exp(-6*time)
    local bounce = math.abs(math.sin(18*time)) * math.exp(-8*time)
    animated.pos.x = base.pos.x + layer.height * amount * (0.055*push + 0.035*ring)
    animated.pos.y = base.pos.y + layer.height * amount * (0.067*push - 0.105*bounce)
    animated.rot = base.rot + amount * (7*push + 5.5*ring)
    animated.scale.x = base.scale.x * (1 + amount * (0.11*push - 0.035*ring))
    animated.scale.y = base.scale.y * (1 - amount * (0.16*push - 0.06*ring))
    obs.obs_sceneitem_set_info2(item, animated)
end

local function update(avatar_names)
    if not run then
        if (pending or 0) > 0 then
            pending = pending - 1
            start(avatar_names())
        end
        return
    end
    local elapsed = tonumber(obs.os_gettime_ns() - run.started) / 1e9
    if elapsed >= finish_at then
        bonk.stop()
        log('Bonk finalizado, avatar restaurado.')
        return
    end
    if elapsed >= hit_at and not run.hit then
        run.hit = true
        local program = obs.obs_frontend_get_current_scene()
        if program then
            local program_name = obs.obs_source_get_name(program)
            obs.obs_source_release(program)
            for _, layer in ipairs(run.layers) do
                if layer.name == program_name then
                    -- A própria ativação da fonte dispara o som uma vez.
                    run.sound_item = obs.obs_scene_add(layer.scene, run.sound)
                    if not run.sound_item then error('O OBS recusou a camada de áudio.') end
                    log('Bonk: impacto e disparo único do áudio.')
                    break
                end
            end
        end
    end
    for _, layer in ipairs(run.layers) do
        draw_bat(layer, elapsed)
        if run.hit then shake(layer, elapsed - hit_at, run.config.strength / 100) end
    end
end

function bonk.tick(avatar_names)
    if not run and (pending or 0) == 0 then return end
    local ok, reason = pcall(update, avatar_names)
    if not ok then
        bonk.cancel()
        log(reason, obs.LOG_ERROR)
    end
end

function bonk.cancel()
    pending = 0
    bonk.stop()
end

function bonk.defaults(data, directory)
    obs.obs_data_set_default_string(data, 'bonk_bat', directory .. 'taco-bonk.png')
    obs.obs_data_set_default_string(data, 'bonk_sound', directory .. 'bonk-som-tratado.wav')
    obs.obs_data_set_default_int(data, 'bonk_volume', 60)
    obs.obs_data_set_default_int(data, 'bonk_strength', 100)
    obs.obs_data_set_default_int(data, 'bonk_angle', 31)
    obs.obs_data_set_default_bool(data, 'bonk_monitor', true)
end

function bonk.properties(props, directory)
    obs.obs_properties_add_path(props, 'bonk_bat', 'Bonk · Taco', obs.OBS_PATH_FILE, 'PNG (*.png)', directory)
    obs.obs_properties_add_path(props, 'bonk_sound', 'Bonk · Som', obs.OBS_PATH_FILE, 'Áudio (*.wav *.mp3 *.ogg)', directory)
    obs.obs_properties_add_int(props, 'bonk_volume', 'Bonk · Volume (%)', 0, 100, 1)
    obs.obs_properties_add_int(props, 'bonk_strength', 'Bonk · Força do movimento (%)', 20, 150, 5)
    obs.obs_properties_add_int(props, 'bonk_angle', 'Bonk · Correção da âncora do taco (°)', -180, 180, 1)
    obs.obs_properties_add_bool(props, 'bonk_monitor', 'Bonk · Ouvir também pelo monitoramento do OBS')
    obs.obs_properties_add_button(props, 'bonk_test', 'Testar Bonk', function() request(); return false end)
end

function bonk.configure(data, directory)
    local sound = obs.obs_data_get_string(data, 'bonk_sound')
    settings = {
        bat = obs.obs_data_get_string(data, 'bonk_bat'),
        sound = sound,
        volume = obs.obs_data_get_int(data, 'bonk_volume'),
        strength = obs.obs_data_get_int(data, 'bonk_strength'),
        angle = obs.obs_data_get_int(data, 'bonk_angle'),
        monitor = obs.obs_data_get_bool(data, 'bonk_monitor'),
    }
end

function bonk.load(data)
    hotkey = obs.obs_hotkey_register_frontend('cabelo_no_obs.bonk', 'Bonk: taco e pancada', function(pressed)
        if pressed then request() end
    end)
    local saved = obs.obs_data_get_array(data, 'bonk_hotkey')
    obs.obs_hotkey_load(hotkey, saved)
    obs.obs_data_array_release(saved)
end

function bonk.save(data)
    local saved = obs.obs_hotkey_save(hotkey)
    obs.obs_data_set_array(data, 'bonk_hotkey', saved)
    obs.obs_data_array_release(saved)
end

return bonk
