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
            fly_tilt = {x=0, z=0},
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
        state_checks = {
            old_velocity = {x=0,y=0,z=0},
            is_flying = false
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

function boxesOverlap(box1, box2)
    return  box1[1] < box2[4] and box1[4] > box2[1] -- x
        and box1[2] < box2[5] and box1[5] > box2[2] -- y
        and box1[3] < box2[6] and box1[6] > box2[3] -- z
end

function getArea(input, pad)
    local area = {}
    local min = {}
    local max = {}
    if type(input) == "table" and input.object then input = input.object end
    if type(input) == "userdata" then
        local pos = input:get_pos()
        local entity_box = input:get_properties().collisionbox
        min = {x = pos.x + entity_box[1] - pad, y = pos.y + entity_box[2] - pad, z = pos.z + entity_box[3] - pad}
        max = {x = pos.x + entity_box[4] + pad, y = pos.y + entity_box[5] + pad, z = pos.z + entity_box[6] + pad}
        area = {
            min.x, min.y, min.z,
            max.x, max.y, max.z
        }
    elseif type(input) == "table" then
        if input.min and input.max then
            min = vector.add(input.min, {x = -pad, y = -pad, z = -pad})
            max = vector.add(input.max, {x = pad, y = pad, z = pad})
            area = {
                min.x, min.y, min.z,
                max.x, max.y, max.z
            }
        elseif #input == 6 then
            min = {x = input[1] - pad, y = input[2] - pad, z = input[3] - pad}
            max = {x = input[4] + pad, y = input[5] + pad, z = input[6] + pad}
            area = {
                min.x, min.y, min.z,
                max.x, max.y, max.z
            }
        end
    else
        return false
    end
    return area, vector.zero() + min, vector.zero() + max
end



local colors = {
    red =       "#ff0000",
    orange =    "#ff8000",
    yellow =    "#ffff00",
    lime =      "#80ff00",
    green =     "#00ff00",
    cyan =      "#00ffff",
    blue =      "#0000ff",
    magenta =   "#ff00ff",
    purple =    "#8000ff",
    black =     "#000000",
    white =     "#ffffff",
    silver =    "#c0c0c0",
    grey =      "#808080",
}
local base_text = "[combine:16x16^[fill:16x1:0,0:#ffffff^[fill:1x16:0,0:#ffffff^[fill:16x1:0,15:#ffffff^[fill:1x16:15,0:#ffffff"
core.register_entity("player_api:overlap", {
    initial_properties = {
        physical = false,
        collisionbox = {0, 0, 0, 0, 0, 0},
        visual = "cube",
        textures = {c, c, c, c, c, c},
        pointable = false,
        static_save = false,
        use_texture_alpha = true,
        glow = 14,
    },
    on_activate = function(self, color)
        self.timer = 0.3
        if color then
            local c = string.gsub(base_text, "#ffffff", color).."^[opacity:50"
            self.object:set_properties({textures = {c, c, c, c, c, c}})
        end
    end,
    on_step = function(self, dtime)
        self.timer = self.timer - dtime
        if self.timer <= 0 then
            self.object:remove()
        end
    end
})


function pmod.entityOverlapsWithBoxes(input, pad, debug, b1, b2)
    pad = pad or 0

    local area, min, max = getArea(input, pad)
    if not area then return false end
    if debug then
        if b1 == nil then
            b1 = true
        end
        if b2 == nil then
            b2 = true
        end
    end

    if b1 then
        local center = (min + max) / 2
        local ent = core.add_entity(center, "player_api:overlap", colors[debug] or debug)
        ent:set_properties({
            visual_size = vector.add(max - min, 0.01),
        })
    end
    min = vector.round(min)
    max = vector.round(max)
    local hit = false
    local boxes = {}
    for x = min.x, max.x do
        for y = min.y, max.y do
            for z = min.z, max.z do
                if pmod.is_walkable({x = x, y = y, z = z}) then
                    for n, box in ipairs(core.get_node_boxes("collision_box", {x = x, y = y, z = z})) do
                        local world_box = pmod.box_add(box, {x = x, y = y, z = z})
                        if boxesOverlap(world_box, area) then
                            if b2 then
                                local box_min = vector.new(box[1]+x, box[2]+y, box[3]+z)
                                local box_max = vector.new(box[4]+x, box[5]+y, box[6]+z)
                                local center = (box_min + box_max) / 2
                                local ent = core.add_entity(center, "player_api:overlap", colors[debug] or debug)
                                ent:set_properties({
                                    visual_size = vector.add(box_max - box_min, 0.01),
                                })
                            end
                            hit = true
                            table.insert(boxes, world_box)
                        end
                    end
                end
            end
        end
    end
    return hit, boxes
end

function pmod.box_add(box, vector)
    if vector.x and vector.y and vector.z then
        return {
            box[1] + vector.x,
            box[2] + vector.y,
            box[3] + vector.z,
            box[4] + vector.x,
            box[5] + vector.y,
            box[6] + vector.z
        }
    elseif #vector == 6 then
        return {
            box[1] + vector[1],
            box[2] + vector[2],
            box[3] + vector[3],
            box[4] + vector[4],
            box[5] + vector[5],
            box[6] + vector[6]
        }
    end
end

function pmod.pad_box(box, pad)
    return {
        box[1] - pad,
        box[2] - pad,
        box[3] - pad,
        box[4] + pad,
        box[5] + pad,
        box[6] + pad
    }
end