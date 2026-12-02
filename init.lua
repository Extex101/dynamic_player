pmod = {
    _VERSION = "alpha-0.1.0",
    players = {},
    path = core.get_modpath(core.get_current_modname()),

    -- List of confined states
    clearance_modes = {
        {
            animation = "shimmy",
            height = 0.5,
            eye_height = 0.25
        },
        {
            animation = "crawl",
            height = 0.8,
            eye_height = 0.6
        },
        {
            pose = "crouch",
            height = 1.41,
            eye_height = 1.2
        },
        {
            -- Standing
            height = 1.7,
            eye_height = 1.4
        }
    },
    animations = {-- Defaults to blend = 1, loop = true
        walk = { speed = 4,},
        sprint = { speed = 4, blend = 0.2 },
        idle = { static = 0.5, blend = 0.2 },
        crawl = { speed = 1.5 },
        shimmy = { speed = 1.5 },
        lay_gaze = {static = 0 },
        fly = {static = 1, loop = true, blend = 2}
    },
    default_box = {
        shape = {-0.3, 0.0, -0.3, 0.3, 1.7, 0.3},
        eye_height = 1.4
    }
}

-- DONE
--      [X] Make height checks use box[5] - box[2]
--      [X] FIX STEP CHECK BEING TRIGGERED AGAINST SOLID WALLS WHILE CONFINED
--      [X] Add left handed punch
--      [X] Allow for changing of player's size
-- CANCELLED
--      Make clearance checks based on percentages of player height (Allow for changing player's size out of the box)
--          Not percentages, just multipliers of default values

-- TODO:
--      Swimming
--      Climbing
--      Unfortunately there's no way to tell if a player is flying or using noclip right now, but flying animations would be cool
--      Emotes: Sit, Lay, 
--      Clean up Poses/Animations distinction
--      add player_api and mcl_player compatibility
--      implement and release onion_api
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


player_api = {
    player_attached = {},
    set_animation = pmod.play_pose,
    register_model = function() end,
    get_animation = function() return {} end,
    set_model = function() end,
    set_textures = function(player, textures)
        player:set_properties({
            textures = {textures[2]}
        })
    end
}

function printVal(...)
    local args = {...}
    local str = ""
    for _, arg in ipairs(args) do
        if type(arg) == "table" then
            str = str .. dump(arg)
        else
            str = str .. tostring(arg) .. "     "
        end
    end
    core.chat_send_all(str)
end

core.register_on_joinplayer(function(player, last_login)
    player:set_physics_override({
        -- sneak_glitch = false,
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
        mesh = "player_layered_wide.gltf", -- model.gltf
        textures = {"character_new.png"},
        visual_size = {x = 1, y = 1},
        eye_height = pmod.get_player(player).box.eye_height,
        collisionbox = pmod.get_player(player).box.params.shape
    })
    -- pmod.set_scale(player, 1.4)
end)

function lerp(a, b, t)
    return a + (b - a) * t
end

local function angleDiff(a, b)
    return (b - a + math.pi) % (math.pi * 2) - math.pi
end

local limitBody = math.rad(75)

core.register_globalstep(function(dtime)
    for name, player in pairs(core.get_connected_players()) do

        -- Doesn't work because get/set_camera is purely a server-side limitation function not actuall getting the client's current camera mode
        -- if player:get_camera().mode == "any" then
        --     local pos = player:get_pos()
        --     local closestPlayer = math.huge
        --     for _, other in pairs(core.get_connected_players()) do
        --         local oPos = other:get_pos()
        --         local quickDist = (math.abs(pos.x - oPos.x) + math.abs(pos.y - oPos.y)) / 2
        --         closestPlayer = math.min(quickDist, closestPlayer)
        --     end
        --     if closestPlayer == math.huge or closestPlayer > 80 then
        --         printVal("Skipped: "..player:get_player_name())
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
        local privs = core.get_player_privs(player:get_player_name())
        local walking = speed > 0.1 or controls.up or controls.down or controls.left or controls.right
        local attached = player_api.player_attached[player:get_player_name()]

        local lerpSpeed = 0.001
        -- Interpolate faster when moving straight
        if (controls.up or controls.down) and not controls.left and not controls.right then
            lerpSpeed = 0.01
        end

        if walking and not attached then
            anim.stationary = false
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
        elseif not walking and anim.current ~= "idle" and not anim.stationary and not attached then
            anim.current = "idle"
        end


        if not anim.yaw.lock then
            local yawDiff = angleDiff(yaw, anim.yaw.old) * 0.9
            if not attached then
                -- Handle player look
                anim.yaw.body = anim.yaw.body + yawDiff
                anim.yaw.body = math.min(math.max(anim.yaw.body, -limitBody), limitBody)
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
            else
                -- Player look when attached
                local parent = player:get_attach():get_rotation().y
                printVal(parent)
                anim.yaw.body = (-yaw + parent + math.pi) % (math.pi * 2) - math.pi
                anim.yaw.body = math.min(math.max(anim.yaw.body, -limitBody), limitBody)
                local Yaw = anim.yaw.body
                player:set_bone_override("root", {
                    rotation = {
                        vec = {x=0, y=0, z=0},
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
        end
        -- Fly mode check
        if privs.fly and not attached then
            -- If not moving along y axis
            local moving = true;
            if velocity.y == 0 and data.state_checks.old_velocity.y == 0 then
                moving = false
            end
            local standing = false
            local pbox = data.box.params.shape
            pbox = pmod.box_add(pbox, player:get_pos())
            pbox[2] = pbox[2] - 0.001
            if pmod.entityOverlapsWithBoxes(pbox) then
                standing = true
            end

            if privs.noclip then -- Small raycast to check block normal, determining if the player is inside of a block
                local pos = vector.add(player:get_pos(), {x=0, y=data.box.params.shape[2], z=0})
                local ray = core.raycast(vector.add(pos, {x=0, y=0.01, z=0}), pos, false, true):next()
                if ray and ray.intersection_normal == vector.zero() then
                    standing = false
                end
            end


            -- printVal("Standing", standing)
            -- Set to flying when not moving and not standing
            if not data.state_checks.is_flying and not standing and not moving then
                data.state_checks.is_flying = true
            end

            -- Reset to not flying only when back on the ground
            if data.state_checks.is_flying and standing then
                data.state_checks.is_flying = false
            end
        elseif not privs.fly and not privs.noclip then
            data.state_checks.is_flying = false
        end

        if data.state_checks.is_flying then
            anim.current = "fly"
            local r = vector.rotate(velocity, {x=0, y=-yaw, z=0})
            local l = 20
            anim.fly_tilt = {x = lerp(anim.fly_tilt.x, r.z / l, 0.1), z = lerp(anim.fly_tilt.z, r.x / l, 0.1)}

            player:set_bone_override("look", {
                rotation = {
                    vec = {x=pitch - anim.fly_tilt.x, y=anim.yaw.body/10, z=anim.fly_tilt.z},
                    blend = 0.5
                }
            })
            player:set_bone_override("root", {
                rotation = {
                    vec = {x=anim.fly_tilt.x, y=-anim.yaw.body/10, z=-anim.fly_tilt.z},
                    blend = 0.5
                }
            })
            player:set_bone_override("leg_right", {
                rotation = {
                    vec = {x=anim.fly_tilt.x, y=0, z=-anim.fly_tilt.z},
                    blend = 3
                },
                position = {
                    vec = {x=0, y=anim.fly_tilt.z * 2, z=0},
                    blend = 2
                }
            })
            player:set_bone_override("leg_left", {
                rotation = {
                    vec = {x=anim.fly_tilt.x, y=0, z=-anim.fly_tilt.z/2},
                    blend = 3
                },
                position = {
                    vec = {x=0, y=-anim.fly_tilt.z, z=0},
                    blend = 2
                }
            })
            player:set_bone_override("arm_right", {
                rotation = {
                    vec = {x=-anim.fly_tilt.x - anim.fly_tilt.z, y=0, z=anim.fly_tilt.z * anim.fly_tilt.x},
                    blend = 3
                }
            })
            player:set_bone_override("arm_left", {
                rotation = {
                    vec = {x=-anim.fly_tilt.x + anim.fly_tilt.z, y=0, z=anim.fly_tilt.z * anim.fly_tilt.x},
                    blend = 3
                }
            })
        elseif not data.state_checks.is_flying and anim.previous == "fly" then
            local reset = {
                rotation = {
                    vec = {x=0, y=0, z=0},
                    blend = 0.5
                }
            }
            player:set_bone_override("leg_right", reset)
            player:set_bone_override("leg_left", reset)
            player:set_bone_override("arm_right", reset)
            player:set_bone_override("arm_left", reset)
            anim.fly_tilt = {x = 0, z = 0}
        end

        -- printVal(data.state_checks.is_flying)

        if not attached and not data.state_checks.is_flying then
            pmod.handle_clearance(player, dtime)
        end

        if anim.current ~= anim.previous then
            player:stop_animation(anim.previous)
            player:play_animation(anim.current, pmod.get_animation(anim.current, controls.down and -speed or speed))
        end

        if math.floor(speed * 10000) ~= math.floor(anim.previous_speed * 10000) then
            player:update_animation(anim.current, pmod.get_animation(anim.current, controls.down and -speed or speed))
            anim.previous_speed = speed
        end

        if controls.jump and not data.state_checks.is_flying then
            -- Play jumping animation (offset layer)
            if not anim.poses.jump then
                player:play_animation("jump", {loop = false, blend = 0.1, max_frame = 12})
            end
            anim.poses.jump = true
        else
            anim.poses.jump = false
        end

        local hand = anim.hand
        local swinging = controls.LMB or controls.RMB
        -- Orient body to look direction when swinging arm
        if swinging then
            anim.yaw.body = lerp(anim.yaw.body, 0, 0.008 / dtime)
        end


        if not hand.wasPunching and swinging or swinging and hand.time_since_last_punch > 0.38 / 1.5 then
            hand.time_since_last_punch = 0
            -- Point swinging arm to player's look pitch
            player:set_bone_override("offset_arm_"..hand.dominant_hand, {
                rotation = {
                    vec = {x=pitch - math.pi/4, y=0, z=0},
                    interpolation = 0.1
                }
            })
            player:play_animation("punch_"..hand.dominant_hand, {loop = false, blend = 0.1, priority = 3, speed = 1.5})
        elseif hand.wasPunching and not swinging then
            -- Reset swinging arm
            player:set_bone_override("offset_arm_"..hand.dominant_hand, {
                rotation = {
                    interpolation = 0.5
                }
            })
            player:stop_animation("punch_"..hand.dominant_hand)
        end

        anim.previous = anim.current
        anim.yaw.old = yaw
        hand.wasPunching = swinging
        hand.time_since_last_punch = hand.time_since_last_punch + dtime
        data.state_checks.old_velocity = velocity
    end
end)

