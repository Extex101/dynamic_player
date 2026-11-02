function pmod.checkPlayer(player)
    local name = ""
    if type(player) == "string" then
        name = player
        player = core.get_player_by_name(player)
    elseif type(player) == "userdata" and player:is_player() then
        name = player:get_player_name()
    end
    if pmod.players[name] then
        return pmod.players[name]
    end
    local height = pmod.default_box.shape[5] - pmod.default_box.shape[2]
    pmod.players[name] = {
        box = {
            params = pmod.default_box,
            height = height,
            clearance = height,
            eye_target = pmod.default_box.eye_height,
            eye_height = pmod.default_box.eye_height,
            scale = 1
        },
        update_timer = 0,
        animations = {
            yaw = {
                old = player:get_look_horizontal(),
                body = 0,
                lock = false
            },
            previous_speed = 0,
            current = "idle",
            previous = "idle",
            stationary = false,
            poses = {
                crouch = false,
                jump = false
            },
            hand = {
                dominant_hand = "right",
                wasPunching = false,
                time_since_last_punch = 0
            },
        },
        scale = 1,
    }
    return pmod.players[name]
end

function pmod.get_animation(name, speed)
    local anim = pmod.animations[name] or {}
    if anim.static then
        return {speed = anim.static, loop = anim.loop or true, blend = anim.blend or 1}
    end
    return {speed = speed/(anim.speed or 1), loop = anim.loop or true, blend = anim.blend or 1}
end

function pmod.play_pose(player, pose)
    local data = pmod.get_player(player)
    if data.box.clearance < data.box.height * data.box.scale then
        return
    end
    data.animations.current = pose
    data.animations.stationary = true
end

function pmod.get_player(player)
    return pmod.checkPlayer(player)
end

----------------------------------------------------------------------
-- TODO: replace with onion_api

local speeds = {
    walk = 4,
    crouch = 1.35,
    fast = 20
}

local function getPhysicsModeSpeed(player, mode)
    local physics = player:get_physics_override()
    local speedMult = physics.speed
    local modeMult = physics["speed_" .. mode]
    return speedMult, modeMult
end

function pmod.get_mode_speed(player, mode)
    local speedMult, modeMult = getPhysicsModeSpeed(player, mode)
    return speeds[mode] * speedMult * modeMult
end

function pmod.speed_to_mode(player, speed, mode)
    local speedMult, modeMult = getPhysicsModeSpeed(player, mode)
    local newSpeed = speed / (speedMult * speeds[mode])
    return newSpeed
end
----------------------------------------------------------------------

---@param node string|table
---@return boolean
function pmod.is_walkable(node)
    if not node then
        return false
    end
    if type(node) == "string" then
        node = {name = node}
    end
    if node.x and node.y and node.z then
        node = core.get_node(node)
    end
    if not core.registered_nodes[node.name] then
        return true
    end
    return core.registered_nodes[node.name].walkable
end

function pmod.set_scale(player, scale)
    pmod.checkPlayer(player)
    local data = pmod.get_player(player)
    data.box.scale = scale
    local box = data.box.params.shape
    local newBox = {}
    for i, v in ipairs(box) do
        newBox[i] = v * scale
    end
    player:set_properties({
        visual_size = {x = scale, y = scale},
        eye_height = data.box.eye_target * scale,
        collisionbox = box
    })
end