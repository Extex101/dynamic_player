
pmod = {
    _VERSION = "0.0.1",
    players = {},
    path = core.get_modpath(core.get_current_modname()),

    crouch_eye_height = 1.2,
    animations = {
        walk = {
            speed = 4,
            -- Defaults to blend = 1, loop = true, eye_height = 1.3
        },
        sprint = {
            speed = 4,
            blend = 0.2,
        },
        idle = {
            static = 0.5,
            blend = 0.2,
        },
        crawl = {
            speed = 1.5,
            blend = 1,
            eye_height = 0.6
        },
        shimmy = {
            speed = 1.5,
            blend = 1,
            eye_height = 0.25
        }
    },
    default_box = {
        shape = {-0.3, 0.0, -0.3, 0.3, 1.7, 0.3},
        height = 1.7,
        eye_height = 1.4
    }
}

-- TODO:
--      FIX STEP CHECK BEING TRIGGERED AGAINST SOLID WALLS WHILE CONFINED
--      Make clearance checks based on percentages of player height (Allow for changing player's size out of the box)
--      Add left handed punch
--      Emotes: Sit, Lay, 
--      Clean up Poses/Animations distinction
--      local textures = pmod.get_textures()
--          textures:set_layer("default:skin", "player.png", 1) -- name, texture, depth
--          local tex, depth = textures:get_layer("default:skin")
--          local tex, name = textures:get_layer(15)
--          textures:remove_layer("default:skin")
--          textures:remove_layer(15)
--          for name, texture in pairs(textures) do
--          for depth, texture in ipairs(textures) do
--[[
    {
        clearanceChecks = {
            ["1.8"] = {
                pose = "crouch",
            },
            ["1"] = {
                animation = "crawl"
            },
            ["0.5"] = {
                animation = "shimmy"
            }
        }
    }
]]

dofile(pmod.path .. "/api.lua")
dofile(pmod.path .. "/crouching.lua")
local k  = true
function println(...)
    if not k then return end
    local args = {...}
    local str = ""
    for _, arg in ipairs(args) do
        str = str .. tostring(arg) .. "     "
    end
    core.chat_send_all(str)
end

-- function player_api.globalstep()

-- end

-- function player_api.set_animation()

-- end

core.register_on_joinplayer(function(player, last_login)
    player:set_physics_override({
        sneak_glitch = false,
        speed_fast = 0.35,
        speed = 1.1,
        gravity = 0.98,
        jump = 1
    })
    player:stop_animation(1)
    player:play_animation("idle", {speed = 1, loop = true})
    player:play_animation("jump", {speed = 10, start_frame = 12, loop = false})
    player:set_local_animation(nil, nil, nil, nil, 1)
    pmod.checkPlayer(player)
    player:set_properties({
        visual = "mesh",
        mesh = "model.glb",
        textures = {"character.png"},
        visual_size = {x = 1, y = 1},
        collisionbox = pmod.get_player(player).box.params.shape
    })
end)

function lerp(a, b, t)
    return a + (b - a) * t
end

local function angleDiff(a, b)
    return (b - a + math.pi) % (math.pi * 2) - math.pi
end

local limitBody = math.rad(75)

local timer = 1

core.register_globalstep(function(dtime)
    -- timer = timer + dtime
    if timer > 0.5 then
        timer = 0
    end
    for name, player in pairs(core.get_connected_players()) do
        
        -- Doesn't work. RIP
        -- if player:get_camera().mode == "any" then
        --     local pos = player:get_pos()
        --     local closestPlayer = math.huge
        --     for _, other in pairs(core.get_connected_players()) do
        --         local oPos = other:get_pos()
        --         local quickDist = (math.abs(pos.x - oPos.x) + math.abs(pos.y - oPos.y)) / 2
        --         closestPlayer = math.min(quickDist, closestPlayer)
        --     end
        --     if closestPlayer == math.huge or closestPlayer > 80 then
        --         println("Skipped: "..player:get_player_name())
        --         goto next_player
        --     end
        -- end
        pmod.checkPlayer(player)
        local data = pmod.get_player(player)
        local anim = data.animations
        local pitch = player:get_look_vertical()
        local yaw = player:get_look_horizontal()

        local velocity = player:get_velocity()
        local speed = math.sqrt(velocity.x^2 + velocity.z^2)
        local controls = player:get_player_control()
        local walking = speed > 0.1 or controls.up or controls.down or controls.left or controls.right

        local yawDiff = angleDiff(yaw, anim.yaw.old) * 0.9
        local lerpSpeed = 0.001
        if (controls.up or controls.down) and not controls.left and not controls.right then
            lerpSpeed = 0.01
        end

        if walking then

            -- Get the yaw of the movement direction relative to the player's look yaw and set the body yaw
            local velDir = controls.left and limitBody or controls.right and -limitBody or 0

            if velDir ~= 0 and (controls.up or controls.down) then
                local sign = velDir > 0 and 1 or -1
                velDir = (math.pi / 4)*sign * (controls.down and -1 or 1)
            end

            anim.yaw.body = lerp(anim.yaw.body, velDir, lerpSpeed / dtime)

            if not controls.aux1 and anim.current ~= "walk" then
                anim.current = "walk"
            elseif controls.aux1 and anim.current ~= "sprint" then
                anim.current = "sprint"
            end
        elseif not walking and anim.current ~= "idle" then
            anim.current = "idle"
        end


        anim.yaw.body = anim.yaw.body + yawDiff
        anim.yaw.body = math.min(math.max(anim.yaw.body, -limitBody), limitBody)
        if timer == 0 then
            local Yaw = anim.yaw.body
            player:set_bone_override("root", {
                rotation = {
                    vec = {x=0, y=-anim.yaw.body, z=0},
                    blend = 0.5
                }
            })
            player:set_bone_override("look", {
                rotation = {
                    vec = {x=pitch, y=Yaw, z=0},
                    blend = 0.5
                }
            })
        end

        anim.disable_yaw = false

        if data.box.clearance <= 1 and data.box.clearance > 0.5 then
            anim.current = "crawl"
            anim.disable_yaw = true
        end

        if data.box.clearance <= 0.5 then
            anim.current = "shimmy"
            anim.disable_yaw = true
        end

        if anim.current ~= anim.previous then
            player:stop_animation(anim.previous)
            player:play_animation(anim.current, pmod.get_animation(anim.current, controls.down and -speed or speed))
        end

        data.box.eye_target = pmod.animations[anim.current].eye_height or pmod.default_box.eye_height
        if data.box.clearance == 1.41 then
            
            data.box.eye_target = pmod.crouch_eye_height
        end
        
        if math.floor(speed * 10) ~= math.floor(anim.previous_speed * 10) or ((anim.previous_speed / math.abs(anim.previous_speed)) ~= (speed / math.abs(speed))) then
            player:update_animation(anim.current, pmod.get_animation(anim.current, controls.down and -speed or speed))
            -- println("Updated speed")
            anim.previous_speed = speed
        end

        if controls.jump then
            if not anim.poses.jump then
                player:play_animation("jump", {loop = false, blend = 0.1, max_frame = 12})
                -- println "Started jumping"
            end
            anim.poses.jump = true
        else
            anim.poses.jump = false
        end

        local hand = anim.hand
        local swinging = controls.LMB or controls.RMB
        if swinging then
            anim.yaw.body = lerp(anim.yaw.body, 0, 0.008 / dtime)
        end


        if not hand.wasPunching and swinging or swinging and hand.time_since_last_punch > 0.38 / 1.5 then
            hand.time_since_last_punch = 0
            player:set_bone_override("offset_arm_"..hand.dominant_hand, {
                rotation = {
                    vec = {x=pitch - math.pi/4, y=0, z=0},
                    interpolation = 0.1
                }
            })
            player:play_animation("punch_"..hand.dominant_hand, {loop = false, blend = 0.1, priority = 3, speed = 1.5})
            -- println "Started punching"
        elseif hand.wasPunching and not swinging then
            player:set_bone_override("offset_arm_"..hand.dominant_hand, {
                rotation = {
                    interpolation = 0.5
                }
            })
            player:stop_animation("punch_"..hand.dominant_hand)
            -- println "Stopped punching"
        end
        
        anim.previous = anim.current
        anim.yaw.old = yaw
        hand.wasPunching = swinging
        hand.time_since_last_punch = hand.time_since_last_punch + dtime
        ::next_player::
    end
end)

