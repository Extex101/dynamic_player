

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



local dp = 0.001
-- local padding = {
--     {x = 0, y = 0, z = -dp},
--     {x = 0, y = 0, z = dp},
--     {x = -dp, y = 0, z = 0},
--     {x = dp, y = 0, z = 0},
-- }

-- padding = {
--     {0, 0, -dp, 0, 0, 0},
--     {0, 0, 0, 0, 0, dp},
--     {-dp, 0, 0, 0, 0, 0},
--     {0, 0, 0, dp, 0, 0},
-- }

-- local directions = {
--     {3, -1, "x"},
--     {6, 1, "x"},
--     {1, -1, "z"},
--     {4, 1, "z"}
-- }

--- Runs raycasts of player's surroundings and checks if player needs to be confined to fit
function pmod.get_clearance(player)
    local pos = player:get_pos()
    local data = pmod.get_player(player)


    local box = data.box.params.shape
    local height = (box[5] - box[2]) * data.box.scale
    local lowestPoint = height
    local foot_height = pos.y + box[2]
    local step_y = foot_height

    local padding = -dp*2
    -- Expand search distance when crouching or confined
    if data.box.clearance < 1.6 * data.box.scale or player:get_player_control().sneak then
        -- Expand padding to increase search distance
        padding = dp
    end

    -- Step 1 check if player needs to shrink further to go up a step that is ahead
    local max_stepheight = player:get_properties().stepheight
    local directional_box = {box[1]+pos.x, box[2]+pos.y+dp, box[3]+pos.z, box[4]+pos.x, box[2]+pos.y+dp+dp, box[6]+pos.z}
    directional_box = pmod.pad_box(directional_box, padding)
    local hit, boxes = pmod.entityOverlapsWithBoxes(directional_box, 0, "yellow")
    if hit and boxes then
        for _, nodebox in ipairs(boxes) do
            -- if top of nodebox is less within the within the player's stepheight
            -- And top of player is above target foot_y
            -- This is because, if the player is already confined to below the target step, we can assume the player has something above them preventing them from going up said step
            if nodebox[5] <= foot_height + max_stepheight
                -- and foot_height + data.box.clearance > nodebox[5]
            then
                -- set step to the top of highest nodebox
                step_y = math.max(step_y, nodebox[5] + dp)
            end
        end
    end

    -- Step #2: Check the clearance above step ????? TOTALLY BROKEN
    local min = {x = box[1], y = box[2], z = box[3]}
    local max = {x = box[4], y = box[5], z = box[6]}

    local player_box = {min.x, min.y+dp+dp, min.z, max.x, max.y, max.z}
    player_box = pmod.box_add(player_box, pos)
    player_box = pmod.pad_box(player_box, padding)
    player_box = pmod.box_add(player_box, {x = 0, y = step_y + dp - pos.y, z = 0})
    local hit2, boxes2 = pmod.entityOverlapsWithBoxes(player_box, 0, "blue")
    if hit2 and boxes2 then
        local bad_columns = {}
        local lowestPoints = {}
        for _, nodebox in ipairs(boxes2) do
            if nodebox[2] > step_y then -- As long as the bottom is higher than the foot y in step_y
                table.insert(lowestPoints, {bottom = nodebox[2] - step_y, box=nodebox})
            else -- Lower or equal
                table.insert(bad_columns, nodebox)
            end
        end
        -- Don't do skipping, if player is over block
        for _, bottom in ipairs(lowestPoints) do
            local skipped = false
            for _, column in ipairs(bad_columns) do
                local pbox = {box[1], box[2], box[3], box[4], data.box.clearance - dp, box[6]}
                pbox = pmod.box_add(pbox, pos)
                if boxesOverlap(bottom.box, column) and boxesOverlap(bottom.box, pbox) and boxesOverlap(column, pbox) then

                    skipped = true
                    break
                else
                end
            end
            if not skipped then
                lowestPoint = math.min(lowestPoint, bottom.bottom)
            end
        end
    end

    -- Step #4: Check lowestPoint against clearance modes
    for i, mode in ipairs(pmod.clearance_modes) do
        -- Skip final mode because we check against the next mode later
        if i == #pmod.clearance_modes then
            break
        end
        local nextMode = pmod.clearance_modes[i+1] or {height = height}
        -- Check if lowestPoint is lower than the next mode's height and set to current mode's height
        if i == 1 and lowestPoint <= nextMode.height * data.box.scale or lowestPoint < nextMode.height * data.box.scale then
            lowestPoint = mode.height * data.box.scale
            data.box.eye_target = mode.eye_height * data.box.scale
            goto stop -- Break out of loop, skipping the reset to standing
        end
    end
    -- If all clearance checks were skipped, reset to standing
    lowestPoint = height
    data.box.eye_target = pmod.clearance_modes[4].eye_height * data.box.scale
    ::stop::

    -- Finalize to clearance
    data.box.clearance = lowestPoint

    -- Handle physics overrides
    if data.box.clearance == height and data.box.old_physics then
        -- If player isn't confined, reset speed multipliers
        player:set_physics_override(data.box.old_physics)
        data.box.old_physics = nil
    elseif data.box.clearance < height and not data.box.old_physics then

        -- Save speed multipliers
        data.box.old_physics = player:get_physics_override()

        -- Get the multiplier to make the player's walk speed equivalent to crouching speed
        local speed_crouch = pmod.get_mode_speed(player, "crouch")
        player:set_physics_override({
            sneak = data.box.clearance < 1.2 and false or data.box.old_physics.sneak,
            speed_walk = pmod.speed_to_mode(player, speed_crouch, "walk"),
            speed_fast = pmod.speed_to_mode(player, speed_crouch, "fast"),
        })
    end
end

-- Checks clearance and updates the players collisionbox and eye_height
function pmod.handle_clearance(player, dtime)
    local data = pmod.get_player(player)
    local box  = data.box.params.shape

    data.update_timer = data.update_timer + dtime

    local past_clearance = data.box.clearance
    if data.update_timer > 0.14 then
        pmod.get_clearance(player)
        data.update_timer = 0
    end

    -- If the player goes from prone to standing or vice versa
    if math.max(past_clearance, data.box.clearance) >= pmod.clearance_modes[3].height * data.box.scale and
        math.min(past_clearance, data.box.clearance) < pmod.clearance_modes[3].height * data.box.scale then
        -- play rustle sfx
        core.sound_play("player_rustle", {
            pos = player:get_pos(),
            to_player = player:get_player_name()
        })
    end

    local target = data.box.clearance
    local eye_target = data.box.eye_target

    -- Put player in crouching mode when sneaking
    -- Handled outside of the update_timer so the player can crouch spam (somewhat limited due to the interpolation)
    if player:get_player_control().sneak then
        target = math.min(target, pmod.clearance_modes[3].height * data.box.scale)
        eye_target = math.min(eye_target, pmod.clearance_modes[3].eye_height * data.box.scale)
    end

    -- Set current animation based on clearance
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

    -- Crouching is an additive pose applied on top of existing walk and idle animations, so must be handled separately
    -- Runs only when pose has to be changed
    if target == 1.41 * data.box.scale and not data.animations.poses.crouch and not data.animations.stationary then
        player:play_animation("pose_crouch", {loop = true, blend = 0.05, priority = 1})
        data.animations.poses.crouch = true
    elseif target ~= 1.41 * data.box.scale and data.animations.poses.crouch then
        player:stop_animation("pose_crouch")
        data.animations.poses.crouch = false
    end

    -- If collisionbox height or eye_height doesn't match target
    if data.box.height ~= data.box.clearance or data.box.eye_height ~= eye_target then
        if data.box.height ~= target and player:get_velocity().y == 0 then
            -- Interpolate height to target
            data.box.height = lerp(data.box.height, target, 11.7 * dtime)
            -- If height is close enough to target set to target
            if math.abs(data.box.height - target) < 0.01 then
                data.box.height = target
            end
        end

        if data.box.eye_height ~= eye_target then
            data.box.eye_height = lerp(data.box.eye_height, eye_target, 11.7 * dtime)
            if math.abs(data.box.eye_height - eye_target) < 0.01 then
                -- Interpolate eye_height to target
                data.box.eye_height = eye_target
            end
        end

        -- Update eye_height and collisionbox
        player:set_properties({
            eye_height = data.box.eye_height,
            collisionbox = {box[1], box[2], box[3], box[4], data.box.height, box[6]}
        })
    end
end

-- Clearance testing node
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


-- Helper tool
core.register_tool("player_api:attach_tool", {
    description = "Attach/Detach tool",
    inventory_image = "default_stick.png^[transformR90^default_stick.png^error_icon_red",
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

-- Current sit animations: wide, tight, rigid, edge1, ride, knees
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

