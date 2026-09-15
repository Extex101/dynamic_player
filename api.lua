function pmod.checkPlayer(player)
    local name = player:get_player_name()
    if pmod.players[name] then
        return
    end
    pmod.players[name] = {
        box = {
            params = pmod.default_box,
            height = pmod.default_box.height,
            clearance = pmod.default_box.height,
            eye_target = pmod.default_box.eye_height + 0.1,
            eye_height = pmod.default_box.eye_height
        },
        animations = {
            yaw = {
                old = player:get_look_horizontal(),
                body = 0
            },
            previous_speed = 0,
            current = "idle",
            previous = "idle",
            poses = {
                crouch = false,
                jump = false
            },
            hand = {
                dominant_hand = "left",
                wasPunching = false,
                time_since_last_punch = 0
            },
            
        }
    }
end



function pmod.get_animation(name, speed)
    local anim = pmod.animations[name]
    if anim.static then
        return {speed = anim.static, loop = anim.loop or true, blend = anim.blend or 1}
    end
    return {speed = speed/anim.speed, loop = anim.loop or true, blend = anim.blend or 1}
end

function pmod.get_player(player)
    local name = player:get_player_name()
    if not pmod.players[name] then
        pmod.checkPlayer(player)
    end
    return pmod.players[name]
end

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

---@param node string|table
---@return boolean
function pmod.get_def(node)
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