

function lerp(a, b, t)
    return a + (b - a) * t
end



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

local default_padding = 0.001
local padding = {
    {x = 0, y = 0, z = -default_padding},
    {x = 0, y = 0, z = default_padding},
    {x = -default_padding, y = 0, z = 0},
    {x = default_padding, y = 0, z = 0},
}
function pmod.get_clearance(player)
    local pos = player:get_pos()
    local data = pmod.get_player(player)
    for name, ray in pairs(rays) do
        ray.timer = ray.timer - 0.2
        if ray.timer < 0 then
            ray.object.object:set_properties({visual_size = {x = 0, y = 0, z = 0}})
        end
    end


    local box = data.box.params.shape
    local height = (box[5] - box[2]) * data.box.scale
    local lowestPoint = height -- Haha phantom of the opera reference
    local sides = {
        {x = (box[1] + box[4])/2, y = box[2], z = box[6]}, -- +Z North
        {x = (box[1] + box[4])/2, y = box[2], z = box[3]}, -- -Z South
        {x = box[4], y = box[2], z = (box[3] + box[6])/2}, -- +X East
        {x = box[1], y = box[2], z = (box[3] + box[6])/2}  -- -X West
    }

    for index, dir in ipairs(sides) do
        local padded = padding[index]
        -- Expand search distance when crouching or confined
        if data.box.clearance < 1.6 * data.box.scale or player:get_player_control().sneak then
            padded = vector.multiply(padded, -1)
        end
        local side = vector.add(vector.add(pos, dir), padded)
        local rayEnd = vector.add(side, {x=0, y=height, z=0})
        local rayStart = vector.add(side, {x=0, y = default_padding, z=0})

        local ceiling = pos.y + height
        local aheadPos = vector.add(pos, {x=0, y=default_padding + box[2], z=0})
        local stepAheadRay = core.raycast(aheadPos, rayStart, false, true)
        local hit
        for pt in stepAheadRay do
            if pt.intersection_point and pmod.get_def(pt.under) then
                hit = true
                -- rayTrace("stepAhead_"..index, aheadPos, pt.intersection_point, "red")
                break
            end
        end

        if hit then
            local stepheight = player:get_properties().stepheight
            local step = vector.add(rayStart, {x=0, y=stepheight, z=0})
            local stepHeightRay = core.raycast(step, rayStart, false, true)
            local yStart = rayStart.y
            for pt in stepHeightRay do
                if pt.intersection_point and pmod.get_def(pt.under) then
                    local dist = pt.intersection_point.y - yStart
                    if dist < stepheight and dist > 0 then
                        -- rayTrace("stepHeight_"..index, rayStart, pt.intersection_point, "orange")
                        rayStart = vector.add(pt.intersection_point, {x=0, y = default_padding, z=0})
                        stepHeight = dist
                    end
                end
            end
            rayEnd = vector.add(rayEnd, vector.multiply(padded, -2))
        end

        local clearanceRay = core.raycast(rayStart, rayEnd, false, true)
        for pointed_thing in clearanceRay do
            if pointed_thing then
                if not pmod.get_def(pointed_thing.under) then
                    -- printVal("Skipping")
                    goto nextBlock
                end
                local clearance = pointed_thing.intersection_point.y - rayStart.y
                -- rayTrace("clearance_"..index, rayStart, pointed_thing.intersection_point, hit and "yellow" or "white")

                if clearance < 0.2 * data.box.scale then
                    break
                end
                ceiling = math.min(ceiling, pointed_thing.intersection_point.y)
                lowestPoint = math.min(lowestPoint, clearance)
                break
            end
            ::nextBlock::
        end
    end

    

    -- if lowestPoint <= 0.8 then
    --     lowestPoint = 0.5
    -- elseif lowestPoint < 1.41 then
    --     lowestPoint = 0.8
    -- elseif lowestPoint < 1.7 then
    --     lowestPoint = 1.41
    -- else
    --     lowestPoint = height
    -- end
    -- printVal("PRE: "..lowestPoint..", Eye: "..data.box.eye_target)
    for i, mode in ipairs(pmod.clearance_modes) do
        if i == #pmod.clearance_modes then
            break
        end
        local nextMode = pmod.clearance_modes[i+1] or {height = height}
        if i == 1 and lowestPoint <= nextMode.height * data.box.scale or lowestPoint < nextMode.height * data.box.scale then
            lowestPoint = mode.height * data.box.scale
            data.box.eye_target = mode.eye_height * data.box.scale
            goto stop
        end
    end
    lowestPoint = height
    data.box.eye_target = pmod.clearance_modes[4].eye_height * data.box.scale
    ::stop::
    -- printVal("POST: "..lowestPoint..", Eye: "..data.box.eye_target)
    data.box.clearance = lowestPoint

    if data.box.clearance == height and data.box.old_physics then
        -- If player isn't confined, reset speed multipliers
        player:set_physics_override(data.box.old_physics)
        data.box.old_physics = nil
    elseif data.box.clearance < height and not data.box.old_physics then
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

function pmod.handle_clearance(player, dtime)
    local data = pmod.get_player(player)
    local box  = data.box.params.shape

    data.update_timer = data.update_timer + dtime

    local past_clearance = data.box.clearance
    if data.update_timer > 0.14 then
        pmod.get_clearance(player)
        data.update_timer = 0
    end
    if math.max(past_clearance, data.box.clearance) >= pmod.clearance_modes[3].height * data.box.scale and
        math.min(past_clearance, data.box.clearance) < pmod.clearance_modes[3].height * data.box.scale then
        core.sound_play("player_rustle", {
            pos = player:get_pos(),
            to_player = player:get_player_name()
        })
    end

    

    local target = data.box.clearance
    local eye_target = data.box.eye_target
    if player:get_player_control().sneak then
        target = math.min(target, pmod.clearance_modes[3].height * data.box.scale)
        eye_target = math.min(eye_target, pmod.clearance_modes[3].eye_height * data.box.scale)
    end

    for i, mode in ipairs(pmod.clearance_modes) do
        if i == #pmod.clearance_modes then
            break
        end
        local nextMode = pmod.clearance_modes[i+1] or {height = data.box.height}
        if target < nextMode.height * data.box.scale and mode.animation then
            data.animations.current = mode.animation
            break
        end
    end

    if target == 1.41 * data.box.scale and not data.animations.poses.crouch and not data.animations.stationary then
        player:play_animation("pose_crouch", {loop = true, blend = 0.05, priority = 1})
        data.animations.poses.crouch = true
    elseif target ~= 1.41 * data.box.scale and data.animations.poses.crouch then
        player:stop_animation("pose_crouch")
        data.animations.poses.crouch = false
    end

    if data.box.height ~= data.box.clearance or data.box.eye_height ~= eye_target then

        if data.box.height ~= target and player:get_velocity().y == 0 then
            data.box.height = lerp(data.box.height, target, 11.7 * dtime)
            if math.abs(data.box.height - target) < 0.01 then
                data.box.height = target
            end
        end

        if data.box.eye_height ~= eye_target then
            data.box.eye_height = lerp(data.box.eye_height, eye_target, 11.7 * dtime)
            if math.abs(data.box.eye_height - eye_target) < 0.01 then
                data.box.eye_height = eye_target
            end
        end

        player:set_properties({
            eye_height = data.box.eye_height,
            collisionbox = {box[1], box[2], box[3], box[4], data.box.height, box[6]}
        })
    end
end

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



core.register_tool("player_api:attach_tool", {
    description = "Attach/Detach tool",
    inventory_image = "saddle.png^default_stick.png^[transformR90^default_stick.png",
    on_punch = function(itemstack, user, pointed_thing)
        if pointed_thing.type == "node" then return end
        local meta = itemstack:get_meta()
        local child = meta:get_string("child")
        if child == "" then
            local ID = pointed_thing.ref:get_guid()
            local obj = core.objects_by_guid[ID]
            if not obj then return end
            core.chat_send_player(user:get_player_name(), "Set "..ID.." as child")
            meta:set_string("child", ID)
        else
            local obj = core.objects_by_guid[child]
            if not obj then return end
            obj:set_attach(pointed_thing.ref, "", {x = 0, y = 10, z = 0}, {x = 0, y = 0, z = 0})
            meta:set_string("child", "")
        end
    end,
    on_use = function(itemstack, user, pointed_thing)
        local meta = itemstack:get_meta()
        local child = meta:get_string("child")
        if child == "" then
            local ID = user:get_player_name()
            local obj = core.objects_by_guid[ID]
            if not obj then return end
            meta:set_string("child", ID)
        else
            local obj = core.objects_by_guid[child]
            if not obj then return end
            obj:set_attach(user, "", {x = 0, y = 10, z = 0}, {x = 0, y = 0, z = 0})
            meta:set_string("child", "")
        end
    end,
})

core.register_chatcommand("sit", {
    func = function(name, param)
        local type = param ~= "" and "_"..param or "_wide"
        pmod.play_pose(name, "sit"..type)
    end
})

core.register_chatcommand("lay", {
    func = function(name)
        pmod.play_pose(name, "lay_gaze")
    end
})

