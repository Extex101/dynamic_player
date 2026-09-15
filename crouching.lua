

function lerp(a, b, t)
    return a + (b - a) * t
end

local default_padding = 0.001


local colors = {
    red = "^[multiply:#ff0000",
    orange = "^[multiply:#ff8000",
    yellow = "^[multiply:#ffff00",
    lime = "^[multiply:#80ff00",
    green = "^[multiply:#00ff00",
    cyan = "^[multiply:#00ffff",
    blue = "^[multiply:#0000ff",
    magenta = "^[multiply:#ff00ff",
    purple = "^[multiply:#8000ff",
    black = "^[multiply:#000000",
    white = "^[multiply:#ffffff",
    silver = "^[multiply:#c0c0c0",
    grey = "^[multiply:#808080",
}
local function part(pos, col, s)
    core.add_particle({
        pos = pos,
        velocity = {x = 0, y = 0, z = 0},
        acceleration = {x = 0, y = 0, z = 0},
        expirationtime = 1,
        size = s or 1,
        glow = 15,
        texture = "minimap_mask_round.png"..(colors[col] or ""),
    })
end

local rays = {}
local function rayTrace(name, pos1, pos2, color)
    
    if not rays[name] then
        rays[name] = {
            object = core.add_entity(pos1, "giant_stuff:debug_line"):get_luaentity()
        }
    end
    local ray = rays[name]
    ray.object:update(pos1, pos2, color)
    ray.timer = 1
end

function pmod.get_clearance(player)
    local pos = player:get_pos()
    local data = pmod.get_player(player)
    for name, ray in pairs(rays) do
        ray.timer = ray.timer - 0.2
        if ray.timer < 0 then
            ray.object.object:set_properties({visual_size = {x = 0, y = 0, z = 0}})
        end
    end

    local pad = default_padding
    local box = data.box.params.shape
    local lowestPoint = box[5] -- Haha phantom of the opera reference
    local trueClearance = box[5]
    local stepheight = player:get_properties().stepheight
    local sneaking = player:get_player_control().sneak
    if data.box.clearance < 1.6 or sneaking then
        pad = -default_padding
    end

    local padding = {
        {x = 0, y = 0, z = -pad},
        {x = 0, y = 0, z = pad},
        {x = -pad, y = 0, z = 0},
        {x = pad, y = 0, z = 0},
    }

    local sides = {
        {x = (box[1] + box[4])/2, y = box[2], z = box[6]}, -- +Z North
        {x = (box[1] + box[4])/2, y = box[2], z = box[3]}, -- -Z South
        {x = box[4], y = box[2], z = (box[3] + box[6])/2}, -- +X East
        {x = box[1], y = box[2], z = (box[3] + box[6])/2}  -- -X West
    }

    if not pmod.get_def(vector.add(pos, {x=0, y=-0.2, z=0})) then
        -- goto skipRaycast
    end
    for index, dir in ipairs(sides) do
        local padded = padding[index]
        local side = vector.add(vector.add(pos, dir), padded)
        local rayEnd = vector.add(side, {x=0, y=box[5], z=0})
        local rayStart = vector.add(side, {x=0, y = default_padding, z=0})

        local ceiling = pos.y + lowestPoint
        local aheadPos = vector.add(pos, {x=0, y=default_padding, z=0})
        local stepAheadRay = core.raycast(aheadPos, rayStart, false, true)
        local hit
        for pt in stepAheadRay do
            if pt.intersection_point and pmod.get_def(pt.under) then
                hit = true
                -- rayTrace("stepAhead_".._, aheadPos, pt.intersection_point, "red")
                break
            end
        end

        local stepHeight = 0
        if hit then
            rayStart = vector.subtract(rayStart, padded)
            local step = vector.add(rayStart, {x=0, y=stepheight, z=0})
            local stepHeightRay = core.raycast(step, rayStart, false, true)
            local yStart = rayStart.y
            for pt in stepHeightRay do
                if pt.intersection_point and pmod.get_def(pt.under) then
                    local dist = pt.intersection_point.y - yStart
                    if dist < stepheight and dist > 0 then
                        rayStart = vector.add(pt.intersection_point, {x=0, y = default_padding, z=0})
                        -- rayEnd = vector.add(pt.intersection_point, {x=0, y=box[5] + (rayStart.y - pt.intersection_point.y), z=0})
                        stepHeight = dist
                        rayTrace("stepHeight_"..index, rayStart, pt.intersection_point, "orange")
                    end
                end
            end
        end

        local clearanceRay = core.raycast(rayStart, rayEnd, false, true)
        local rayShot = false
        for pointed_thing in clearanceRay do
            rayShot = true
            if pointed_thing.intersection_point then
                if not pmod.get_def(pointed_thing.under) then
                    goto nextBlock
                end
                local clearance = pointed_thing.intersection_point.y - rayStart.y
                rayTrace("clearance_"..index, rayStart, pointed_thing.intersection_point, hit and "yellow" or "white")

                -- println("O: "..ceiling..", N: "..math.min(ceiling, pointed_thing.intersection_point.y))
                
                if clearance < 0.2 then
                    break
                end
                ceiling = math.min(ceiling, pointed_thing.intersection_point.y)
                trueClearance = math.min(clearance, trueClearance)
                lowestPoint = math.min(lowestPoint, clearance)
                break
            end
            ::nextBlock::
        end

        if hit and not rayShot and ceiling <= pos.y + box[5] then
            local step_to_height_clearance = trueClearance - stepHeight
            if trueClearance < box[5] then
                local np = vector.add(rayStart, {x=0, y=step_to_height_clearance, z=0})
                rayTrace("trueClearance_"..index, np, rayStart, "green")
                lowestPoint = math.min(lowestPoint, step_to_height_clearance)
            end
        end
    end
    -- println(trueClearance..", "..data.box.clearance..", "..lowestPoint)
    if lowestPoint <= 0.8 then
        lowestPoint = 0.5
    elseif lowestPoint < 1.41 then
        lowestPoint = 0.8
    elseif lowestPoint < 1.7 then
        lowestPoint = 1.41
    else
        lowestPoint = box[5]
    end

    data.box.clearance = lowestPoint

    if data.box.clearance == box[5] and data.box.old_physics then
        -- If player isn't confined, reset speed multipliers
        player:set_physics_override(data.box.old_physics)
        data.box.old_physics = nil
    elseif data.box.clearance < box[5] and not data.box.old_physics then
        data.box.old_physics = player:get_physics_override()
        local speed_crouch = pmod.get_mode_speed(player, "crouch")
        player:set_physics_override({
            -- sneak_glitch = false,
            sneak = data.box.clearance < 1.2 and false or data.box.old_physics.sneak,
            speed_walk = pmod.speed_to_mode(player, speed_crouch, "walk"),
            speed_fast = pmod.speed_to_mode(player, speed_crouch, "fast"),
        })
    end
end
local timer = 0
core.register_globalstep(function(dtime)
    timer = timer + dtime
    if timer > 0.2 then
        timer = 0
    end
    for name, player in ipairs(core.get_connected_players()) do
        local data = pmod.get_player(player)
        local box  = data.box.params.shape
        if timer == 0 then
            pmod.get_clearance(player)
        end

        local target = data.box.clearance
        if player:get_player_control().sneak then
            target = math.min(data.box.clearance, 1.41)
        end

        if target == 1.41 and not data.animations.poses.crouch then
            player:play_animation("pose_crouch", {loop = true, blend = 0.05, priority = 1})
            data.animations.poses.crouch = true
            -- println "Started sneaking"
        elseif target ~= 1.41 and data.animations.poses.crouch then
            player:stop_animation("pose_crouch")
            data.animations.poses.crouch = false
            -- println "Stopped sneaking"
        end

        if data.box.height ~= target and player:get_velocity().y == 0 then
            data.box.height = lerp(data.box.height, target, 11.7 * dtime)
            if math.abs(data.box.height - target) < 0.01 then
                data.box.height = target
            end
        end


        if data.box.eye_height ~= data.box.eye_target then
            data.box.eye_height = lerp(data.box.eye_height, data.box.eye_target, 11.7 * dtime)
            if math.abs(data.box.eye_height - data.box.eye_target) < 0.01 then
                data.box.eye_height = data.box.eye_target
            end
        end

        if data.box.height ~= data.box.clearance or data.box.eye_height ~= data.box.eye_target then
            player:set_properties({
                eye_height = data.box.eye_height,
                collisionbox = {box[1], box[2], box[3], box[4], data.box.height, box[6]}
            })
        end
    end
end)

core.register_node("player_api:slope", {
    description = "Slope",
    drawtype = "nodebox",
    tiles = {"default_stone.png"},
    paramtype = "light",
    paramtype2 = "leveled",
    sunlight_propagates = true,
    node_box = {
		type = "leveled",
		fixed = {-0.5, 0.0, -0.5, 0.5, -0.499, 0.5},
	},
    groups = {oddly_breakable_by_hand = 2},
    on_place = function(itemstack, placer, pointed_thing)
        local pos = pointed_thing.above
        local neighbor = core.get_node(vector.add(pos, {x = 1, y = 0, z = 0}))
        local param2 = 1
        if neighbor.name == "player_api:slope" then
            param2 = neighbor.param2 + 1
        end
        core.set_node(pos, {name = "player_api:slope", param2 = param2})
    end
})



