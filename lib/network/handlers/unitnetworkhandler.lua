local tmp_vec1 = Vector3()
local tmp_rot1 = Rotation()

UnitNetworkHandler = UnitNetworkHandler or class(BaseNetworkHandler)

function UnitNetworkHandler:set_unit(unit, character_name, outfit_string, outfit_version, peer_id, team_id, visual_seed)
	if not alive(unit) then
		return
	end

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if peer_id == 0 then
		local loadout = managers.blackmarket:unpack_henchman_loadout_string(outfit_string)

		managers.blackmarket:verfify_recived_crew_loadout(loadout, true)
		managers.groupai:state():set_unit_teamAI(unit, character_name, team_id, visual_seed, loadout)

		return
	end

	local peer = managers.network:session():peer(peer_id)

	if not peer then
		return
	end

	if peer ~= managers.network:session():local_peer() then
		peer:set_outfit_string(outfit_string, outfit_version)
	end

	peer:set_unit(unit, character_name, team_id, visual_seed)
	self:_chk_flush_unit_too_early_packets(unit)
end

function UnitNetworkHandler:switch_weapon(unit, unequip_multiplier, equip_multiplier, sender)
	if not self._verify_character_and_sender(unit, sender) then
		return
	end

	local movement_ext = unit:movement()

	if movement_ext and movement_ext.sync_switch_weapon then
		movement_ext:sync_switch_weapon(unequip_multiplier, equip_multiplier)
	end
end

function UnitNetworkHandler:set_equipped_weapon(unit, item_index, blueprint_string, cosmetics_string, sender)
	if not self._verify_character(unit) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	local inventory_ext = unit:inventory()

	if not inventory_ext or not inventory_ext.synch_equipped_weapon then
		Application:error("[UnitNetworkHandler:set_equipped_weapon] unit unable to sync equipped weapon:", inspect(unit))

		return
	end

	inventory_ext:synch_equipped_weapon(item_index, blueprint_string, cosmetics_string, peer)
end

function UnitNetworkHandler:set_weapon_gadget_state(unit, gadget_state, sender)
	if not self._verify_character_and_sender(unit, sender) then
		return
	end

	local inventory_ext = unit:inventory()

	if inventory_ext and inventory_ext.synch_weapon_gadget_state then
		inventory_ext:synch_weapon_gadget_state(gadget_state)
	end
end

function UnitNetworkHandler:set_weapon_gadget_color(unit, red, green, blue, sender)
	if not self._verify_character_and_sender(unit, sender) then
		return
	end

	local inventory_ext = unit:inventory()

	if inventory_ext and inventory_ext.sync_weapon_gadget_color then
		inventory_ext:sync_weapon_gadget_color(Color(red / 255, green / 255, blue / 255))
	end
end

function UnitNetworkHandler:set_look_dir(unit, yaw_in, pitch_in, sender)
	if not self._verify_character_and_sender(unit, sender) then
		return
	end

	local movement_ext = unit:movement()

	if not movement_ext or not movement_ext.sync_look_dir then
		return
	end

	local dir = tmp_vec1
	local yaw = 360 * yaw_in / 255
	local pitch = math.lerp(-85, 85, pitch_in / 127)
	local rot = Rotation(yaw, pitch, 0)

	mrotation.y(rot, dir)
	movement_ext:sync_look_dir(dir, yaw, pitch)
end

function UnitNetworkHandler:set_arm_pose(unit, frame_index, rs, ra, rf, rh, ls, la, lf, lh, sender)
	if not self._verify_character_and_sender(unit, sender) then
		return
	end

	local movement_ext = unit:movement()

	if not movement_ext or not movement_ext.sync_arm_frame_pose then
		return
	end

	local pose = {
		shoulder = {
			rs,
			ls
		},
		arm = {
			ra,
			la
		},
		fore_arm = {
			rf,
			lf
		},
		hand = {
			rh,
			lh
		}
	}

	movement_ext:sync_arm_frame_pose(frame_index, pose)
end

function UnitNetworkHandler:set_primary_hand(unit, hand, sender)
	if not self._verify_character_and_sender(unit, sender) then
		return
	end

	local movement_ext = unit:movement()

	if movement_ext and movement_ext.set_primary_hand then
		movement_ext:set_primary_hand(hand)
	end
end

function UnitNetworkHandler:set_arm_setting(unit, setting_id, setting_param, sender)
	local peer = self._verify_sender(sender)

	if not peer or not self._verify_character(unit) then
		return
	end

	local hand_ext = unit:hand()

	if hand_ext and hand_ext.set_arm_setting then
		hand_ext:set_arm_setting(peer:id(), setting_id, setting_param)
	end

	local movement_ext = unit:movement()

	if movement_ext.set_arm_setting then
		movement_ext:set_arm_setting(setting_id, setting_param)
	end
end

function UnitNetworkHandler:action_turn(unit, rot_yaw)
	if not self._verify_character(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if not mov_ext or not mov_ext.action_request then
		return
	end

	local action_desc = {
		block_type = "walk",
		body_part = 2,
		type = "turn",
		rotation = Rotation(360 * rot_yaw / 255, 0, 0)
	}

	mov_ext:action_request(action_desc)
end

function UnitNetworkHandler:action_walk_start(unit, first_nav_point, nav_link_yaw, nav_link_act_index, from_idle, haste_code, end_yaw, no_walk, no_strafe, pose_code, end_pose_code)
	if not self._verify_character(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if not mov_ext or not mov_ext.action_request then
		return
	end

	local end_rot

	if end_yaw ~= 0 then
		end_rot = Rotation(360 * (end_yaw - 1) / 254, 0, 0)
	end

	local nav_path = {}

	if nav_link_act_index ~= 0 then
		local nav_link_rot = 360 * nav_link_yaw / 255
		local nav_link = mov_ext._actions.walk.synthesize_nav_link(first_nav_point, nav_link_rot, mov_ext._actions.act:_get_act_name_from_index(nav_link_act_index), from_idle)

		function nav_link.element.value(element, name)
			return element[name]
		end

		function nav_link.element.nav_link_wants_align_pos(element)
			return element.from_idle
		end

		table.insert(nav_path, nav_link)
	else
		table.insert(nav_path, first_nav_point)
	end

	local pose

	if pose_code == 1 then
		pose = "stand"
	elseif pose_code == 2 then
		pose = "crouch"
	end

	local end_pose

	if end_pose_code == 1 then
		end_pose = "stand"
	elseif end_pose_code == 2 then
		end_pose = "crouch"
	end

	local action_desc = {
		body_part = 2,
		path_simplified = true,
		persistent = true,
		type = "walk",
		variant = haste_code == 1 and "walk" or "run",
		end_rot = end_rot,
		nav_path = nav_path,
		no_walk = no_walk,
		no_strafe = no_strafe,
		pose = pose,
		end_pose = end_pose,
		blocks = {
			act = -1,
			idle = -1,
			turn = -1,
			walk = -1
		}
	}

	mov_ext:action_request(action_desc)
end

function UnitNetworkHandler:action_walk_nav_point(unit, nav_point, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_walk_nav_point then
		mov_ext:sync_action_walk_nav_point(nav_point)
	end
end

function UnitNetworkHandler:player_action_walk_nav_point(unit, nav_point, speed, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_walk_nav_point then
		unit:movement():sync_action_walk_nav_point(nav_point, speed)
	end
end

function UnitNetworkHandler:action_change_run(unit, is_running, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_change_run then
		mov_ext:sync_action_change_run(is_running)
	end
end

function UnitNetworkHandler:action_change_speed(unit, speed, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_change_speed then
		mov_ext:sync_action_change_speed(speed)
	end
end

function UnitNetworkHandler:action_walk_stop(unit)
	if not self._verify_character(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_walk_stop then
		mov_ext:sync_action_walk_stop()
	end
end

function UnitNetworkHandler:action_walk_nav_link(unit, pos, yaw, anim_index, from_idle)
	if not self._verify_character(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if not mov_ext or not mov_ext.sync_action_walk_nav_link then
		return
	end

	local rot = 360 * yaw / 255

	mov_ext:sync_action_walk_nav_link(pos, rot, anim_index, from_idle)
end

function UnitNetworkHandler:action_change_pose(unit, pose_code, pos)
	if not self._verify_character(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_change_pose then
		mov_ext:sync_action_change_pose(pose_code, pos)
	end
end

function UnitNetworkHandler:action_spooc_start(unit, target_u_pos, flying_strike, action_id)
	if not self._verify_character(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if not mov_ext or not mov_ext.action_request then
		return
	end

	local action_desc = {
		block_type = "walk",
		body_part = 1,
		path_index = 1,
		type = "spooc",
		nav_path = {
			unit:position()
		},
		target_u_pos = target_u_pos,
		flying_strike = flying_strike,
		action_id = action_id,
		blocks = {
			act = -1,
			idle = -1,
			turn = -1,
			walk = -1
		}
	}

	if flying_strike then
		action_desc.blocks.light_hurt = -1
		action_desc.blocks.hurt = -1
		action_desc.blocks.heavy_hurt = -1
		action_desc.blocks.expl_hurt = -1
	end

	mov_ext:action_request(action_desc)
end

function UnitNetworkHandler:action_spooc_stop(unit, pos, nav_index, action_id, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_spooc_stop then
		mov_ext:sync_action_spooc_stop(pos, nav_index, action_id)
	end
end

function UnitNetworkHandler:action_spooc_nav_point(unit, pos, action_id, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_spooc_nav_point then
		mov_ext:sync_action_spooc_nav_point(pos, action_id)
	end
end

function UnitNetworkHandler:action_spooc_strike(unit, pos, action_id, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_spooc_strike then
		mov_ext:sync_action_spooc_strike(pos, action_id)
	end
end

function UnitNetworkHandler:action_warp_start(unit, has_pos, pos, has_rot, yaw, sender)
	if not self._verify_character(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local mov_ext = unit:movement()

	if not mov_ext or not mov_ext.sync_action_spooc_strike then
		return
	end

	local action_desc = {
		body_part = 1,
		type = "warp",
		position = has_pos and pos,
		rotation = has_rot and Rotation(360 * (yaw - 1) / 254, 0, 0)
	}

	mov_ext:action_request(action_desc)
end

function UnitNetworkHandler:friendly_fire_hit(subject_unit)
	if not self._verify_character(subject_unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local damage_ext = subject_unit:character_damage()

	if damage_ext and damage_ext.friendly_fire_hit then
		damage_ext:friendly_fire_hit()
	end
end

function UnitNetworkHandler:damage_bullet(subject_unit, attacker_unit, damage, i_body, height_offset, variant, death, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local damage_ext = subject_unit:character_damage()

	if not damage_ext or not damage_ext.sync_damage_bullet then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	damage_ext:sync_damage_bullet(attacker_unit, damage, i_body, height_offset, variant, death)
end

function UnitNetworkHandler:damage_explosion_fire(subject_unit, attacker_unit, damage, i_attack_variant, death, direction, weapon_unit, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	if i_attack_variant == 3 then
		subject_unit:character_damage():sync_damage_fire(attacker_unit, damage, i_attack_variant, death, direction)
	else
		subject_unit:character_damage():sync_damage_explosion(attacker_unit, damage, i_attack_variant, death, direction, weapon_unit)
	end
end

function UnitNetworkHandler:damage_explosion_stun(subject_unit, attacker_unit, damage, i_attack_variant, death, direction, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	if i_attack_variant then
		subject_unit:character_damage():sync_damage_stun(attacker_unit, damage, i_attack_variant, death, direction)
	end
end

function UnitNetworkHandler:damage_fire(subject_unit, attacker_unit, damage, death, direction, i_result, is_molotov, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	subject_unit:character_damage():sync_damage_fire(attacker_unit, damage, death, direction, i_result, is_molotov)
end

function UnitNetworkHandler:damage_dot(subject_unit, attacker_unit, damage, death, i_dot_variant, i_result, weapon_id, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	if weapon_id == "" then
		weapon_id = nil
	end

	subject_unit:character_damage():sync_damage_dot(attacker_unit, damage, death, i_dot_variant, i_result, weapon_id)
end

function UnitNetworkHandler:damage_tase(subject_unit, attacker_unit, damage, variant, death, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	subject_unit:character_damage():sync_damage_tase(attacker_unit, damage, variant, death)
end

function UnitNetworkHandler:damage_melee(subject_unit, attacker_unit, damage, damage_effect, i_body, height_offset, variant, death, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	subject_unit:character_damage():sync_damage_melee(attacker_unit, damage, damage_effect, i_body, height_offset, variant, death)
end

function UnitNetworkHandler:damage_simple(subject_unit, attacker_unit, damage, i_attack_variant, i_result, death, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	subject_unit:character_damage():sync_damage_simple(attacker_unit, damage, i_attack_variant, i_result, death)
end

function UnitNetworkHandler:from_server_damage_bullet(subject_unit, attacker_unit, hit_offset_height, result_index, sender)
	if not self._verify_character_and_sender(subject_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	subject_unit:character_damage():sync_damage_bullet(attacker_unit, hit_offset_height, result_index)
end

function UnitNetworkHandler:from_server_damage_explosion_fire(subject_unit, attacker_unit, result_index, i_attack_variant, sender)
	if not self._verify_character(subject_unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	if i_attack_variant == 3 then
		subject_unit:character_damage():sync_damage_fire(attacker_unit, result_index, i_attack_variant)
	else
		subject_unit:character_damage():sync_damage_explosion(attacker_unit, result_index, i_attack_variant)
	end
end

function UnitNetworkHandler:from_server_damage_melee(subject_unit, attacker_unit, hit_offset_height, result_index, sender)
	if not self._verify_character(subject_unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(attacker_unit) or attacker_unit:key() == subject_unit:key() then
		attacker_unit = nil
	end

	subject_unit:character_damage():sync_damage_melee(attacker_unit, attacker_unit, hit_offset_height, result_index)
end

function UnitNetworkHandler:from_server_damage_incapacitated(subject_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(subject_unit) then
		return
	end

	local char_dmg_ext = subject_unit:character_damage()

	if char_dmg_ext.sync_damage_incapacitated then
		char_dmg_ext:sync_damage_incapacitated()
	end
end

function UnitNetworkHandler:from_server_damage_bleeding(subject_unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(subject_unit) then
		return
	end

	local char_dmg_ext = subject_unit:character_damage()

	if char_dmg_ext.sync_damage_bleeding then
		char_dmg_ext:sync_damage_bleeding()
	end
end

function UnitNetworkHandler:from_server_damage_tase(subject_unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(subject_unit) then
		return
	end

	local char_dmg_ext = subject_unit:character_damage()

	if char_dmg_ext.sync_damage_tase then
		char_dmg_ext:sync_damage_tase()
	end
end

function UnitNetworkHandler:from_server_unit_recovered(subject_unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(subject_unit) then
		return
	end

	local char_dmg_ext = subject_unit:character_damage()

	if char_dmg_ext.sync_unit_recovered then
		char_dmg_ext:sync_unit_recovered()
	end
end

function UnitNetworkHandler:shot_blank(shooting_unit, impact, sub_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(shooting_unit, sender) then
		return
	end

	local mov_ext = shooting_unit:movement()

	if mov_ext and mov_ext.sync_shot_blank then
		mov_ext:sync_shot_blank(impact, sub_id)
	end
end

function UnitNetworkHandler:sync_start_auto_fire_sound(shooting_unit, sub_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(shooting_unit, sender) then
		return
	end

	local mov_ext = shooting_unit:movement()

	if mov_ext and mov_ext.sync_start_auto_fire_sound then
		mov_ext:sync_start_auto_fire_sound(sub_id)
	end
end

function UnitNetworkHandler:sync_stop_auto_fire_sound(shooting_unit, sub_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(shooting_unit, sender) then
		return
	end

	local mov_ext = shooting_unit:movement()

	if mov_ext and mov_ext.sync_stop_auto_fire_sound then
		mov_ext:sync_stop_auto_fire_sound(sub_id)
	end
end

function UnitNetworkHandler:shot_blank_reliable(shooting_unit, impact, sub_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(shooting_unit, sender) then
		return
	end

	local mov_ext = shooting_unit:movement()

	if mov_ext and mov_ext.sync_shot_blank then
		mov_ext:sync_shot_blank(impact, sub_id)
	end
end

function UnitNetworkHandler:reload_weapon(unit, empty_reload, reload_speed_multiplier, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_reload_weapon then
		mov_ext:sync_reload_weapon(empty_reload, reload_speed_multiplier)
	end
end

function UnitNetworkHandler:reload_weapon_cop(unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	local inv_ext = unit:inventory()
	local weapon = inv_ext and inv_ext:equipped_unit()
	local weapon_base = alive(weapon) and weapon:base()
	local ammo_base = weapon_base and weapon_base.ammo_base and weapon_base:ammo_base()

	if ammo_base and ammo_base.set_ammo_remaining_in_clip then
		ammo_base:set_ammo_remaining_in_clip(0)
	end
end

function UnitNetworkHandler:reload_weapon_interupt(unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_reload_weapon_interupt then
		mov_ext:sync_reload_weapon_interupt()
	end
end

function UnitNetworkHandler:run_mission_element(id, unit, orientation_element_index, id_from)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		if self._verify_gamestate(self._gamestate_filter.any_end_game) then
			managers.mission:client_run_mission_element_end_screen(id, unit, orientation_element_index, id_from)

			return
		end

		print("UnitNetworkHandler:run_mission_element discarded id:", id)

		return
	end

	managers.mission:client_run_mission_element(id, unit, orientation_element_index, id_from)
end

function UnitNetworkHandler:run_mission_element_no_instigator(id, orientation_element_index, id_from)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		if self._verify_gamestate(self._gamestate_filter.any_end_game) then
			managers.mission:client_run_mission_element_end_screen(id, nil, orientation_element_index, id_from)
		end

		return
	end

	managers.mission:client_run_mission_element(id, nil, orientation_element_index, id_from)
end

function UnitNetworkHandler:to_server_mission_element_trigger(id, unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.mission:server_run_mission_element_trigger(id, unit)
end

function UnitNetworkHandler:to_server_area_event(event_id, id, unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.mission:to_server_area_event(event_id, id, unit)
end

function UnitNetworkHandler:to_server_access_camera_trigger(id, trigger, instigator)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.mission:to_server_access_camera_trigger(id, trigger, instigator)
end

function UnitNetworkHandler:sync_body_damage_bullet(body, attacker, normal_yaw, normal_pitch, position, direction_yaw, direction_pitch, damage, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(body) then
		return
	end

	if not body:extension() then
		print("[UnitNetworkHandler:sync_body_damage_bullet] body has no extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage then
		print("[UnitNetworkHandler:sync_body_damage_bullet] body has no damage extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage.damage_bullet then
		print("[UnitNetworkHandler:sync_body_damage_bullet] body has no damage damage_bullet function", body:name(), body:unit():name())

		return
	end

	local normal = Vector3()

	mrotation.set_yaw_pitch_roll(tmp_rot1, math.lerp(-180, 180, normal_yaw / 127), math.lerp(-90, 90, normal_pitch / 63), 0)
	mrotation.y(tmp_rot1, normal)

	local direction = Vector3()

	mrotation.set_yaw_pitch_roll(tmp_rot1, math.lerp(-180, 180, direction_yaw / 127), math.lerp(-90, 90, direction_pitch / 63), 0)
	mrotation.y(tmp_rot1, direction)
	body:extension().damage:damage_bullet(attacker, normal, position, direction, 1)
	body:extension().damage:damage_damage(attacker, normal, position, direction, damage / 163.84)

	local weapon_categories = attacker and alive(attacker) and attacker:inventory() and attacker:inventory():equipped_unit() and attacker:inventory():equipped_unit():base():categories()

	if weapon_categories then
		for _, category in ipairs(weapon_categories) do
			body:extension().damage:damage_bullet_type(category, attacker, normal, position, direction, 1)
		end
	end
end

function UnitNetworkHandler:sync_body_damage_lock(body, damage, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(body) then
		return
	end

	if not body:extension() then
		print("[UnitNetworkHandler:sync_body_damage_lock] body has no extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage then
		print("[UnitNetworkHandler:sync_body_damage_lock] body has no damage extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage.damage_lock then
		print("[UnitNetworkHandler:sync_body_damage_lock] body has no damage damage_lock function", body:name(), body:unit():name())

		return
	end

	body:extension().damage:damage_lock(nil, nil, nil, nil, damage)
end

function UnitNetworkHandler:sync_body_damage_explosion(body, attacker, normal, position, direction, damage, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(body) then
		return
	end

	if not body:extension() then
		print("[UnitNetworkHandler:sync_body_damage_explosion] body has no extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage then
		print("[UnitNetworkHandler:sync_body_damage_explosion] body has no damage extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage.damage_explosion then
		print("[UnitNetworkHandler:sync_body_damage_explosion] body has no damage damage_explosion function", body:name(), body:unit():name())

		return
	end

	body:extension().damage:damage_explosion(attacker, normal, position, direction, damage / 163.84)
	body:extension().damage:damage_damage(attacker, normal, position, direction, damage / 163.84)
end

function UnitNetworkHandler:sync_body_damage_explosion_no_attacker(body, normal, position, direction, damage, sender)
	self:sync_body_damage_explosion(body, nil, normal, position, direction, damage, sender)
end

function UnitNetworkHandler:sync_body_damage_fire(body, attacker, normal, position, direction, damage, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(body) then
		return
	end

	if not body:extension() then
		print("[UnitNetworkHandler:sync_body_damage_fire] body has no extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage then
		print("[UnitNetworkHandler:sync_body_damage_fire] body has no damage extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage.damage_fire then
		print("[UnitNetworkHandler:sync_body_damage_fire] body has no damage damage_fire function", body:name(), body:unit():name())

		return
	end

	body:extension().damage:damage_fire(attacker, normal, position, direction, damage / 163.84)
	body:extension().damage:damage_damage(attacker, normal, position, direction, damage / 163.84)
end

function UnitNetworkHandler:sync_body_damage_fire_no_attacker(body, normal, position, direction, damage, sender)
	self:sync_body_damage_fire(body, nil, normal, position, direction, damage, sender)
end

function UnitNetworkHandler:sync_body_damage_melee(body, attacker, normal, position, direction, damage, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(body) then
		return
	end

	if not body:extension() then
		print("[UnitNetworkHandler:sync_body_damage_melee] body has no extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage then
		print("[UnitNetworkHandler:sync_body_damage_melee] body has no damage extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage.damage_melee then
		print("[UnitNetworkHandler:sync_body_damage_melee] body has no damage damage_melee function", body:name(), body:unit():name())

		return
	end

	body:extension().damage:damage_melee(attacker, normal, position, direction, damage)
end

function UnitNetworkHandler:sync_interacted(unit, unit_id, tweak_setting, status, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	if alive(unit) and unit:interaction() then
		if unit:interaction()._special_equipment and unit:interaction().apply_item_pickup then
			managers.network:session():send_to_peer(peer, "special_eq_response", unit)

			if unit:interaction():can_remove_item() then
				unit:set_slot(0)
			end
		end

		local char_unit = managers.criminals:character_unit_by_peer_id(peer:id())

		unit:interaction():sync_interacted(peer, char_unit, status)
	end
end

function UnitNetworkHandler:sync_carry_interacted(unit, unit_id, tweak_id, carry_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	if Network:is_server() and unit_id ~= -2 then
		if alive(unit) and unit:interaction().tweak_data == tweak_id and unit:interaction():active() then
			sender:carry_interaction_reply(true, carry_id)
		else
			sender:carry_interaction_reply(false, carry_id)

			return
		end
	end

	if alive(unit) then
		unit:interaction():sync_interacted(peer)
	end
end

function UnitNetworkHandler:carry_interaction_reply(status, carry_id)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local player_unit = managers.player:player_unit()

	if alive(player_unit) then
		player_unit:movement():set_carry_restriction(false)
	end

	if not status and carry_id then
		managers.player:clear_carry()
	end
end

function UnitNetworkHandler:sync_multiple_equipment_bag_interacted(unit, amount_wanted, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	if unit and alive(unit) and unit:interaction() then
		local char_unit = managers.criminals:character_unit_by_peer_id(peer:id())

		unit:interaction():sync_interacted(peer, char_unit, amount_wanted)
	end
end

function UnitNetworkHandler:sync_interacted_by_id(unit_id, tweak_setting, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) and not self._verify_sender(sender) then
		return
	end

	local u_data = managers.enemy:get_corpse_unit_data_from_id(unit_id)

	if u_data then
		sender:carry_interaction_reply(true, nil)
	else
		sender:carry_interaction_reply(false, nil)

		return
	end

	self:sync_interacted(u_data.unit, unit_id, tweak_setting, 1, sender)
end

function UnitNetworkHandler:interaction_set_active(unit, u_id, active, tweak_data, flash, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		local u_data = managers.enemy:get_corpse_unit_data_from_id(u_id)

		if not u_data then
			return
		end

		unit = u_data.unit
	end

	unit:interaction():set_tweak_data(tweak_data)
	unit:interaction():set_active(active)

	if flash then
		unit:interaction():set_outline_flash_state(true, nil)
	end
end

function UnitNetworkHandler:sync_teammate_progress(type_index, enabled, tweak_data_id, timer, success, sender)
	local sender_peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not sender_peer then
		return
	end

	local peer_id = sender_peer:id()

	managers.hud:teammate_progress(peer_id, type_index, enabled, tweak_data_id, timer, success)
end

function UnitNetworkHandler:action_aim_state(unit, state, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender_rpc) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_aim_state then
		mov_ext:sync_action_aim_state(state)
	end
end

function UnitNetworkHandler:action_melee_attack(unit, body_part, sender_rpc)
	local peer = self._verify_sender(sender_rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer or not self._verify_character(unit) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_melee_attack then
		mov_ext:sync_action_melee_attack(body_part)
	end
end

function UnitNetworkHandler:action_hurt_start(unit, hurt_type, body_part, death_type, type, variant, direction_vec, hit_pos)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	if unit:movement():can_request_actions() then
		local hurt_action = {
			allow_network = false,
			block_type = CopActionHurt.idx_to_hurt_type(hurt_type),
			blocks = {
				act = -1,
				action = -1,
				aim = -1,
				tase = -1,
				walk = -1
			},
			body_part = body_part,
			death_type = CopActionHurt.idx_to_death_type(death_type),
			hurt_type = CopActionHurt.idx_to_hurt_type(hurt_type),
			type = CopActionHurt.idx_to_type(type),
			variant = CopActionHurt.idx_to_variant(variant),
			direction_vec = direction_vec,
			hit_pos = hit_pos
		}

		unit:movement():action_request(hurt_action)
	end
end

function UnitNetworkHandler:action_hurt_end(unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	unit:movement():sync_action_hurt_end()
end

function UnitNetworkHandler:set_attention(unit, target_unit, reaction, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	if not alive(target_unit) then
		unit:movement():synch_attention()

		return
	end

	local handler

	if target_unit:attention() then
		handler = target_unit:attention()
	elseif target_unit:brain() and target_unit:brain().attention_handler then
		handler = target_unit:brain():attention_handler()
	elseif target_unit:movement() and target_unit:movement().attention_handler then
		handler = target_unit:movement():attention_handler()
	elseif target_unit:base() and target_unit:base().attention_handler then
		handler = target_unit:base():attention_handler()
	end

	if not handler and (not target_unit:movement() or not target_unit:movement().m_head_pos) then
		debug_pause_unit(target_unit, "[UnitNetworkHandler:set_attention] no attention handler or m_head_pos", target_unit)

		return
	end

	unit:movement():synch_attention({
		unit = target_unit,
		u_key = target_unit:key(),
		handler = handler,
		reaction = reaction
	})
end

function UnitNetworkHandler:cop_set_attention_pos(unit, pos)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	unit:movement():synch_attention({
		pos = pos,
		reaction = AIAttentionObject.REACT_IDLE
	})
end

function UnitNetworkHandler:set_allow_fire(unit, state)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	unit:movement():synch_allow_fire(state)
end

function UnitNetworkHandler:set_cool_state(unit, state, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	if unit:movement() and unit:movement().set_cool then
		unit:movement():set_cool(state)
	end
end

function UnitNetworkHandler:set_stance(unit, stance_code, instant, execute_queued, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	unit:movement():sync_stance(stance_code, instant, execute_queued)
end

function UnitNetworkHandler:set_pose(unit, pose_code, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	unit:movement():sync_pose(pose_code)
end

function UnitNetworkHandler:long_dis_interaction(target_unit, amount, aggressor_unit, secondary)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(target_unit) or not self._verify_character(aggressor_unit) then
		return
	end

	local target_is_criminal = target_unit:in_slot(managers.slot:get_mask("criminals")) or target_unit:in_slot(managers.slot:get_mask("harmless_criminals"))
	local target_is_civilian = not target_is_criminal and target_unit:in_slot(21)
	local aggressor_is_criminal = aggressor_unit:in_slot(managers.slot:get_mask("criminals")) or aggressor_unit:in_slot(managers.slot:get_mask("harmless_criminals"))

	if target_is_criminal then
		if aggressor_is_criminal then
			if target_unit:brain() then
				if target_unit:brain().on_long_dis_interacted then
					target_unit:movement():set_cool(false)
					target_unit:brain():on_long_dis_interacted(amount, aggressor_unit, secondary)
				end
			elseif amount == 1 then
				target_unit:movement():on_morale_boost(aggressor_unit)
			end
		else
			target_unit:brain():on_intimidated(amount / 10, aggressor_unit)
		end
	elseif amount == 0 and target_is_civilian and aggressor_is_criminal then
		if self._verify_in_server_session() then
			aggressor_unit:movement():sync_call_civilian(target_unit)
		end
	elseif target_unit:brain() then
		target_unit:brain():on_intimidated(amount / 10, aggressor_unit)
	end
end

function UnitNetworkHandler:alarm_pager_interaction(u_id, tweak_table, status, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local unit_data = managers.enemy:get_corpse_unit_data_from_id(u_id)

	if unit_data and unit_data.unit:interaction():active() and unit_data.unit:interaction().tweak_data == tweak_table then
		local peer = self._verify_sender(sender)

		if peer then
			local status_str

			status_str = status == 1 and "started" or status == 2 and "interrupted" or "complete"

			unit_data.unit:interaction():sync_interacted(peer, nil, status_str)
		end
	end
end

function UnitNetworkHandler:remove_corpse_by_id(u_id, carry_bodybag, peer_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if carry_bodybag and Network:is_client() then
		managers.player:register_carry(managers.network:session():peer(peer_id), "person")
	end

	managers.enemy:remove_corpse_by_id(u_id)
end

function UnitNetworkHandler:unit_tied(unit, aggressor, can_flee)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	unit:brain():on_tied(aggressor, false, can_flee)
end

function UnitNetworkHandler:unit_traded(unit, position, rotation)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	unit:brain():on_trade(position, rotation, true)
end

function UnitNetworkHandler:hostage_trade(unit, enable, trade_success, skip_hint)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	CopLogicTrade.hostage_trade(unit, enable, trade_success, skip_hint)
end

function UnitNetworkHandler:set_unit_invulnerable(unit, invulnerable, immortal)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	unit:character_damage():set_invulnerable(invulnerable)
	unit:character_damage():set_immortal(immortal)
end

function UnitNetworkHandler:set_trade_countdown(enable)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.trade:set_trade_countdown(enable)
end

function UnitNetworkHandler:set_trade_death(criminal_name, respawn_penalty, hostages_killed)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.trade:sync_set_trade_death(criminal_name, respawn_penalty, hostages_killed)
end

function UnitNetworkHandler:set_trade_spawn(criminal_name)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.trade:sync_set_trade_spawn(criminal_name)
end

function UnitNetworkHandler:set_trade_replace(replace_ai, criminal_name1, criminal_name2, respawn_penalty)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.trade:sync_set_trade_replace(replace_ai, criminal_name1, criminal_name2, respawn_penalty)
end

function UnitNetworkHandler:action_idle_start(unit, body_part, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.action_request then
		mov_ext:action_request({
			type = "idle",
			body_part = body_part
		})
	end
end

function UnitNetworkHandler:action_act_start(unit, act_index, body_part, blocks_hurt, clamp_to_graph, needs_full_blend)
	self:action_act_start_align(unit, act_index, body_part, blocks_hurt, clamp_to_graph, needs_full_blend, nil, nil)
end

function UnitNetworkHandler:action_act_start_align(unit, act_index, body_part, blocks_hurt, clamp_to_graph, needs_full_blend, start_yaw, start_pos)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	local start_rot

	if start_yaw and start_yaw ~= 0 then
		start_rot = Rotation(360 * (start_yaw - 1) / 254, 0, 0)
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_act_start then
		mov_ext:sync_action_act_start(act_index, body_part, blocks_hurt, clamp_to_graph, needs_full_blend, start_rot, start_pos)
	end
end

function UnitNetworkHandler:action_act_end(unit, body_part)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_act_end then
		mov_ext:sync_action_act_end(body_part)
	end
end

function UnitNetworkHandler:action_dodge_start(unit, body_part, variation, side, rotation, speed, shoot_acc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_dodge_start then
		mov_ext:sync_action_dodge_start(body_part, variation, side, rotation, speed, shoot_acc)
	end
end

function UnitNetworkHandler:action_dodge_end(unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.sync_action_dodge_end then
		mov_ext:sync_action_dodge_end()
	end
end

function UnitNetworkHandler:action_tase_event(taser_unit, event_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(taser_unit) then
		return
	end

	local sender_peer = self._verify_sender(sender)

	if not sender_peer then
		return
	end

	if event_id == 1 then
		if not managers.network:session():is_client() or managers.network:session():server_peer() ~= sender_peer then
			return
		end

		local tase_action = {
			body_part = 3,
			type = "tase"
		}

		taser_unit:movement():action_request(tase_action)
	elseif event_id == 2 then
		if not managers.network:session():is_client() or managers.network:session():server_peer() ~= sender_peer then
			return
		end

		taser_unit:movement():sync_action_tase_end()
	else
		taser_unit:movement():sync_taser_fire()
	end
end

function UnitNetworkHandler:alert(alerted_unit, aggressor)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(alerted_unit) or not self._verify_character(aggressor) then
		return
	end

	local record = managers.groupai:state():criminal_record(aggressor:key())

	if not record then
		return
	end

	local aggressor_pos

	if aggressor:movement() and aggressor:movement().m_head_pos then
		aggressor_pos = aggressor:movement():m_head_pos()
	else
		aggressor_pos = aggressor:position()
	end

	alerted_unit:brain():on_alert({
		"aggression",
		aggressor_pos,
		false,
		[5] = aggressor
	})
end

function UnitNetworkHandler:revive_player(revive_health_level, revive_damage_reduction, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.need_revive) or not peer then
		return
	end

	local player = managers.player:player_unit()

	if revive_health_level > 0 and alive(player) then
		player:character_damage():set_revive_boost(revive_health_level)
	end

	if revive_damage_reduction > 0 then
		revive_damage_reduction = math.clamp(revive_damage_reduction, 1, 2)

		local tweak = tweak_data.upgrades.first_aid_kit.revived_damage_reduction[revive_damage_reduction]

		managers.player:activate_temporary_property("revived_damage_reduction", tweak[2], tweak[1])
	end

	if alive(player) then
		player:character_damage():revive()
	end
end

function UnitNetworkHandler:start_revive_player(timer, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.downed) or not peer then
		return
	end

	local player = managers.player:player_unit()

	if alive(player) then
		player:character_damage():pause_downed_timer(timer, peer:id())
	end
end

function UnitNetworkHandler:pause_downed_timer(unit, sender)
	if alive(unit) and unit.interaction then
		unit:interaction():set_waypoint_paused(true)
	end
end

function UnitNetworkHandler:unpause_downed_timer(unit, sender)
	if alive(unit) and unit.interaction then
		unit:interaction():set_waypoint_paused(false)
	end
end

function UnitNetworkHandler:interupt_revive_player(sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.downed) or not peer then
		return
	end

	local player = managers.player:player_unit()

	if alive(player) then
		player:character_damage():unpause_downed_timer(peer:id())
	end
end

function UnitNetworkHandler:start_free_player(sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.arrested) or not peer then
		return
	end

	local player = managers.player:player_unit()

	if alive(player) then
		player:character_damage():pause_arrested_timer(peer:id())
	end
end

function UnitNetworkHandler:interupt_free_player(sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.arrested) or not peer then
		return
	end

	local player = managers.player:player_unit()

	if alive(player) then
		player:character_damage():unpause_arrested_timer(peer:id())
	end
end

function UnitNetworkHandler:pause_arrested_timer(unit, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer or not self._verify_character(unit) then
		return
	end

	unit:character_damage():pause_arrested_timer(peer:id())
end

function UnitNetworkHandler:unpause_arrested_timer(unit, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer or not self._verify_character(unit) then
		return
	end

	unit:character_damage():unpause_arrested_timer(peer:id())
end

function UnitNetworkHandler:revive_unit(unit, reviving_unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) or not alive(reviving_unit) then
		return
	end

	unit:interaction():interact(reviving_unit)
end

function UnitNetworkHandler:pause_bleed_out(unit, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer or not self._verify_character(unit) then
		return
	end

	unit:character_damage():pause_bleed_out(peer:id())
end

function UnitNetworkHandler:unpause_bleed_out(unit, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer or not self._verify_character(unit) then
		return
	end

	unit:character_damage():unpause_bleed_out(peer:id())
end

function UnitNetworkHandler:interaction_set_waypoint_paused(unit, paused, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		return
	end

	if not unit:interaction() then
		return
	end

	unit:interaction():set_waypoint_paused(paused)
end

function UnitNetworkHandler:place_trip_mine(pos, normal, sensor_upgrade, rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	if not managers.player:verify_equipment(peer:id(), "trip_mine") then
		return
	end

	local rot = Rotation(normal, math.UP)
	local peer = self._verify_sender(rpc)
	local unit = TripMineBase.spawn(pos, rot, sensor_upgrade, peer:id())

	unit:base():set_server_information(peer:id())
	rpc:activate_trip_mine(unit)
end

function UnitNetworkHandler:activate_trip_mine(unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if alive(unit) then
		unit:base():set_active(true, managers.player:player_unit())
	end
end

function UnitNetworkHandler:sync_trip_mine_setup(unit, sensor_upgrade, peer_id)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.player:verify_equipment(peer_id, "trip_mine")
	unit:base():sync_setup(sensor_upgrade)
end

function UnitNetworkHandler:sync_trip_mine_explode(unit, user_unit, ray_from, ray_to, damage_size, damage, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(user_unit) then
		user_unit = nil
	end

	if alive(unit) then
		unit:base():sync_trip_mine_explode(user_unit, ray_from, ray_to, damage_size, damage)
	end
end

function UnitNetworkHandler:sync_trip_mine_explode_spawn_fire(unit, user_unit, ray_from, ray_to, damage_size, damage, added_time, range_multiplier, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(user_unit) then
		user_unit = nil
	end

	if alive(unit) then
		unit:base():sync_trip_mine_explode_and_spawn_fire(user_unit, ray_from, ray_to, damage_size, damage, added_time, range_multiplier)
	end
end

function UnitNetworkHandler:sync_trip_mine_explode_no_user(unit, ray_from, ray_to, damage_size, damage, sender)
	self:sync_trip_mine_explode(unit, nil, ray_from, ray_to, damage_size, damage, sender)
end

function UnitNetworkHandler:sync_trip_mine_set_armed(unit, bool, length, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:base():sync_trip_mine_set_armed(bool, length)
end

function UnitNetworkHandler:request_place_ecm_jammer(sync_attach_unit, sync_attach_unit_id, body_index, world_pos, world_rot, rel_pos, rel_rot, battery_life_upgrade_lvl, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	local peer_id = peer:id()

	if not managers.player:verify_equipment(peer_id, "ecm_jammer") then
		return
	end

	local owner_unit = peer:unit()

	if not alive(owner_unit) or owner_unit:id() == -1 then
		sender_rpc:from_server_ecm_jammer_place_result_failed()

		return
	end

	local attach_unit, attach_body

	if alive(sync_attach_unit) then
		attach_unit = sync_attach_unit
		attach_body = attach_unit:body(body_index)
	elseif sync_attach_unit_id ~= "" then
		local attach_unit_id = sync_attach_unit_id

		if string.find(attach_unit_id, "ISNUMBER") then
			attach_unit_id = string.gsub(attach_unit_id, "ISNUMBER", "")
			attach_unit_id = tonumber(attach_unit_id)
		end

		attach_unit = managers.worlddefinition:get_unit(attach_unit_id)

		if alive(attach_unit) then
			attach_body = attach_unit:body(body_index)
		end
	end

	if not alive(attach_body) then
		sender_rpc:from_server_ecm_jammer_place_result_failed()

		return
	end

	local ecm_unit = ECMJammerBase.spawn(world_pos, world_rot, battery_life_upgrade_lvl, owner_unit, peer_id)

	if not alive(ecm_unit) then
		sender_rpc:from_server_ecm_jammer_place_result_failed()

		return
	end

	ecm_unit:base():set_server_information(peer_id)
	ecm_unit:base():set_active(true)
	ecm_unit:base():link_attachment(attach_body, rel_pos, rel_rot)
	sender_rpc:from_server_ecm_jammer_place_result(ecm_unit, sync_attach_unit, sync_attach_unit_id, body_index, rel_pos, rel_rot)
	managers.network:session():send_to_peers_synched_except(peer_id, "sync_deployable_attachment", ecm_unit, sync_attach_unit, sync_attach_unit_id, body_index, rel_pos, rel_rot)
end

function UnitNetworkHandler:from_server_ecm_jammer_place_result(ecm_unit, sync_attach_unit, sync_attach_unit_id, body_index, rel_pos, rel_rot, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	local ecm_unit = alive(ecm_unit) and ecm_unit or nil
	local player_unit = managers.player:player_unit()

	if player_unit then
		player_unit:equipment():from_server_ecm_jammer_placement_result(ecm_unit and true or false)
	end

	if not ecm_unit then
		return
	end

	local attach_unit, attach_body

	if alive(sync_attach_unit) then
		attach_unit = sync_attach_unit
		attach_body = attach_unit:body(body_index)
	elseif sync_attach_unit_id ~= "" then
		local attach_unit_id = sync_attach_unit_id

		if string.find(attach_unit_id, "ISNUMBER") then
			attach_unit_id = string.gsub(attach_unit_id, "ISNUMBER", "")
			attach_unit_id = tonumber(attach_unit_id)
		end

		attach_unit = managers.worlddefinition:get_unit(attach_unit_id)

		if alive(attach_unit) then
			attach_body = attach_unit:body(body_index)
		end
	end

	if not alive(attach_body) then
		return
	end

	ecm_unit:base():set_owner(player_unit)
	ecm_unit:base():link_attachment(attach_body, rel_pos, rel_rot)
end

function UnitNetworkHandler:sync_deployable_attachment(deployable_unit, sync_attach_unit, sync_attach_unit_id, body_index, rel_pos, rel_rot, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	if not alive(deployable_unit) then
		return
	end

	local attach_unit, attach_body

	if alive(sync_attach_unit) then
		attach_unit = sync_attach_unit
		attach_body = attach_unit:body(body_index)
	elseif sync_attach_unit_id ~= "" then
		local attach_unit_id = sync_attach_unit_id

		if string.find(attach_unit_id, "ISNUMBER") then
			attach_unit_id = string.gsub(attach_unit_id, "ISNUMBER", "")
			attach_unit_id = tonumber(attach_unit_id)
		end

		attach_unit = managers.worlddefinition:get_unit(attach_unit_id)

		if alive(attach_unit) then
			attach_body = attach_unit:body(body_index)
		end
	end

	if not alive(attach_body) then
		return
	end

	deployable_unit:base():link_attachment(attach_body, rel_pos, rel_rot)
end

function UnitNetworkHandler:from_server_ecm_jammer_place_result_failed(sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	local player_unit = managers.player:player_unit()

	if player_unit then
		player_unit:equipment():from_server_ecm_jammer_placement_result(false)
	end
end

function UnitNetworkHandler:sync_unit_event_id_16(unit, ext_name, event_id, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	local ext_fn_name = "sync_net_event"
	local extension = self._get_unit_extension_safe(unit, ext_name, peer)

	if not extension then
		return
	end

	local fn = extension[ext_fn_name]

	if fn then
		fn(extension, event_id, peer)
	else
		Application:error("[UnitNetworkHandler] sync_unit_event_id_16() - no \"" .. ext_fn_name .. "\" function in extension \"" .. ext_name .. "\" for unit:", unit)
	end
end

function UnitNetworkHandler:m79grenade_explode_on_client(position, normal, user, damage, range, curve_pow, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(user, sender) then
		return
	end

	ProjectileBase._explode_on_client(position, normal, user, damage, range, curve_pow)
end

function UnitNetworkHandler:element_explode_on_client(position, normal, damage, range, curve_pow, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.explosion:client_damage_and_push(position, normal, nil, damage, range, curve_pow)
end

function UnitNetworkHandler:picked_up_sentry_gun(unit, rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	if alive(unit) then
		local sentry_type = unit:base():get_type()
		local sentry_type_index = sentry_type == "sentry_gun" and 1 or sentry_type == "sentry_gun_silent" and 2

		managers.network:session():send_to_peer(peer, "picked_up_sentry_gun_response", unit:id(), unit:weapon():ammo_total(), unit:weapon():ammo_max(), sentry_type_index)
		unit:base():remove()
	end
end

function UnitNetworkHandler:picked_up_sentry_gun_response(sentry_uid, ammo, max_ammo, sentry_type_index, rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	local sentry_type_list = {
		"sentry_gun",
		"sentry_gun_silent"
	}
	local sentry_type = sentry_type_list[sentry_type_index]
	local ammo_ratio = ammo / max_ammo

	SentryGunBase.on_picked_up(sentry_type, ammo_ratio, sentry_uid)
end

function UnitNetworkHandler:place_sentry_gun(pos, rot, equipment_selection_index, user_unit, unit_idstring_index, ammo_level, fire_mode_index, rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		Application:error("[UnitNetworkHandler:place_sentry_gun] Verification failed", pos, rot, equipment_selection_index, user_unit, unit_idstring_index, ammo_level)

		return
	end

	local can_switch_fire_mode = PlayerSkill.has_skill("sentry_gun", "ap_bullets", user_unit)

	fire_mode_index = can_switch_fire_mode and fire_mode_index or 1

	local unit, spread_level, rot_level = SentryGunBase.spawn(user_unit, pos, rot, peer:id(), true, unit_idstring_index)

	if unit then
		unit:base():set_server_information(peer:id())

		local has_shield = unit:base():has_shield()

		managers.network:session():send_to_peers_synched("from_server_sentry_gun_place_result", peer:id(), equipment_selection_index or 0, unit, rot_level, spread_level, has_shield, ammo_level, fire_mode_index)
		unit:event_listener():call("on_setup", false)
		unit:base():post_setup(fire_mode_index)
	end
end

function UnitNetworkHandler:from_server_sentry_gun_place_result(owner_peer_id, equipment_selection_index, sentry_gun_unit, rot_level, spread_level, shield, ammo_level, fire_mode_index, rpc)
	local local_peer = managers.network:session():local_peer()

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(rpc) or not alive(sentry_gun_unit) or not managers.network:session():peer(owner_peer_id) then
		if alive(local_peer:unit()) then
			local_peer:unit():equipment():from_server_sentry_gun_place_result(sentry_gun_unit:id())
		end

		return
	end

	sentry_gun_unit:base():set_owner_id(owner_peer_id)

	if owner_peer_id == local_peer:id() and alive(local_peer:unit()) then
		managers.player:from_server_equipment_place_result(equipment_selection_index, local_peer:unit(), sentry_gun_unit)
	end

	if shield then
		sentry_gun_unit:base():enable_shield()
	end

	local rot_speed_mul = SentryGunBase.ROTATION_SPEED_MUL[rot_level]

	sentry_gun_unit:movement():setup(rot_speed_mul)
	sentry_gun_unit:brain():setup(1 / rot_speed_mul)

	local spread_mul = SentryGunBase.SPREAD_MUL[spread_level]
	local setup_data = {
		spread_mul = spread_mul,
		ignore_units = {
			sentry_gun_unit
		}
	}

	sentry_gun_unit:weapon():setup(setup_data)

	local ammo_mul = SentryGunBase.AMMO_MUL[ammo_level]

	sentry_gun_unit:weapon():setup_virtual_ammo(ammo_mul)
	sentry_gun_unit:event_listener():call("on_setup", sentry_gun_unit:base():is_owner())
	sentry_gun_unit:base():post_setup(fire_mode_index)
end

function UnitNetworkHandler:sync_sentrygun_dynamic(unit)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:base():sync_set_dynamic()
end

function UnitNetworkHandler:sentrygun_ammo(unit, ammo_ratio, owner_id)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:weapon():sync_ammo(ammo_ratio)
end

function UnitNetworkHandler:sentrygun_sync_armor_piercing(unit, use_armor_piercing)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:weapon():set_fire_mode_net(use_armor_piercing)
end

function UnitNetworkHandler:sync_fire_mode_interaction(unit, fire_mode_unit, owner_id)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:weapon():interaction_setup(fire_mode_unit, owner_id)
end

function UnitNetworkHandler:sentrygun_health(unit, health_ratio)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:character_damage():sync_health(health_ratio)
end

function UnitNetworkHandler:turret_idle_state(unit, state)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:brain():set_idle(state)
end

function UnitNetworkHandler:turret_update_shield_smoke_level(unit, ratio, up)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:character_damage():update_shield_smoke_level(ratio, up)
end

function UnitNetworkHandler:turret_repair(unit)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:movement():repair()
end

function UnitNetworkHandler:turret_complete_repairing(unit)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:movement():complete_repairing()
end

function UnitNetworkHandler:turret_repair_shield(unit)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:character_damage():repair_shield()
end

function UnitNetworkHandler:sync_unit_module(parent_unit, module_unit, align_obj_name, module_id, parent_extension_name, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(parent_unit) or not alive(module_unit) then
		return
	end

	local extension = self._get_unit_extension_safe(parent_unit, parent_extension_name, peer)

	if not extension then
		return
	end

	if extension.spawn_module then
		extension:spawn_module(module_unit, align_obj_name, module_id)
	else
		Application:error("[UnitNetworkHandler] sync_unit_module() - no \"spawn_module\" function in extension \"" .. parent_extension_name .. "\" for unit:", parent_unit)
	end
end

function UnitNetworkHandler:run_unit_module_function(parent_unit, module_id, parent_extension_name, module_extension_name, func_name, params, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(parent_unit) then
		return
	end

	local extension = self._get_unit_extension_safe(parent_unit, parent_extension_name, peer)

	if not extension then
		return
	end

	if extension.run_module_function_unsafe then
		local params_split = string.split(params, " ")

		extension:run_module_function_unsafe(module_id, module_extension_name, func_name, params_split[1], params_split[2])
	else
		Application:error("[UnitNetworkHandler] run_unit_module_function() - no \"run_module_function_unsafe\" function in extension \"" .. parent_extension_name .. "\" for unit:", parent_unit)
	end
end

function UnitNetworkHandler:sync_equipment_setup(unit, upgrade_lvl, peer_id)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:base():sync_setup(upgrade_lvl, peer_id)
end

function UnitNetworkHandler:sync_ammo_bag_setup(unit, upgrade_lvl, peer_id, bullet_storm_level)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:base():sync_setup(upgrade_lvl, peer_id, bullet_storm_level)
end

function UnitNetworkHandler:sync_a10th_balloon_setup(unit, buff_id)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:base():set_buff_id(buff_id)
end

function UnitNetworkHandler:sync_ammo_bag_ammo_taken(unit, amount, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:base():sync_ammo_taken(amount)
end

function UnitNetworkHandler:sync_grenade_crate_grenade_taken(unit, amount, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:base():sync_grenade_taken(amount)
end

function UnitNetworkHandler:place_deployable_bag(class_name, pos, rot, upgrade_lvl, rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	local class_name_to_deployable_id = tweak_data.equipments.class_name_to_deployable_id

	if not managers.player:verify_equipment(peer:id(), class_name_to_deployable_id[class_name]) then
		return
	end

	local class = CoreSerialize.string_to_classtable(class_name)

	if class and class.spawn then
		local unit = class.spawn(pos, rot, upgrade_lvl, peer:id())

		unit:base():set_server_information(peer:id())
	end
end

function UnitNetworkHandler:place_ammo_bag(pos, rot, upgrade_lvl, bullet_storm_level, rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	if not managers.player:verify_equipment(peer:id(), "ammo_bag") then
		return
	end

	local unit = AmmoBagBase.spawn(pos, rot, upgrade_lvl, peer:id(), bullet_storm_level)

	if unit then
		unit:base():set_server_information(peer:id())
	end
end

function UnitNetworkHandler:used_deployable(rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	peer:set_used_deployable(true)
end

function UnitNetworkHandler:sync_doctor_bag_taken(unit, amount, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:base():sync_taken(amount)
end

function UnitNetworkHandler:sync_money_wrap_money_taken(unit, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:base():sync_money_taken()
end

function UnitNetworkHandler:sync_pickup(unit, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local pickup_extension = unit:base()

	if not pickup_extension or not pickup_extension.sync_pickup then
		pickup_extension = unit:pickup()
	end

	if pickup_extension and pickup_extension.sync_pickup then
		pickup_extension:sync_pickup(self._verify_sender(sender))
	end
end

function UnitNetworkHandler:unit_sound_play(unit, event_id, source, sender)
	if not alive(unit) or not self._verify_sender(sender) then
		return
	end

	if source == "" then
		source = nil
	end

	unit:sound():play(event_id, source, false)
end

function UnitNetworkHandler:corpse_sound_play(unit_id, event_id, source)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local u_data = managers.enemy:get_corpse_unit_data_from_id(unit_id)

	if not u_data then
		return
	end

	if not u_data.unit then
		debug_pause("[UnitNetworkHandler:corpse_sound_play] u_data without unit", inspect(u_data))

		return
	end

	if not u_data.unit:sound() then
		return
	end

	u_data.unit:sound():play(event_id, source, false)
end

function UnitNetworkHandler:say(unit, event_id, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if unit:in_slot(managers.slot:get_mask("all_criminals")) and not managers.groupai:state():is_enemy_converted_to_criminal(unit) then
		unit:sound():say(event_id, nil, false)
	else
		unit:sound():say(event_id, nil, true)
	end
end

function UnitNetworkHandler:sync_remove_one_teamAI(name, replace_with_player)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():sync_remove_one_teamAI(name, replace_with_player)
end

function UnitNetworkHandler:sync_flash_grenade_data(unit, shooter_pos, instant)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local base_ext = alive(unit) and unit:base()

	if not base_ext then
		return
	end

	if mvector3.is_zero(shooter_pos) then
		shooter_pos = nil
	end

	if instant then
		if base_ext.activate_immediately then
			base_ext:activate_immediately(shooter_pos)
		end
	elseif base_ext.activate then
		base_ext:activate(shooter_pos)
	end
end

function UnitNetworkHandler:sync_smoke_grenade(detonate_pos, shooter_pos, duration, flashbang, instant)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if mvector3.is_zero(shooter_pos) then
		shooter_pos = nil
	end

	managers.groupai:state():sync_smoke_grenade(detonate_pos, shooter_pos, duration, flashbang, instant)
end

function UnitNetworkHandler:sync_smoke_grenade_kill()
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():sync_smoke_grenade_kill()
end

function UnitNetworkHandler:sync_cs_grenade(detonate_pos, shooter_pos, duration, instant)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if mvector3.is_zero(shooter_pos) then
		shooter_pos = nil
	end

	managers.groupai:state():sync_cs_grenade(detonate_pos, shooter_pos, duration, instant)
end

function UnitNetworkHandler:sync_cs_grenade_kill()
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():sync_cs_grenade_kill()
end

function UnitNetworkHandler:sync_hostage_headcount(value)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():sync_hostage_headcount(value)
end

function UnitNetworkHandler:play_distance_interact_redirect(unit, redirect, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:movement():play_redirect(redirect)
end

function UnitNetworkHandler:play_distance_interact_redirect_delay(unit, redirect, delay, sender)
	local sender_peer = self._verify_sender(sender)

	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not sender_peer then
		return
	end

	delay = delay - sender_peer:qos().ping / 1000

	if unit:movement().play_redirect_delayed then
		unit:movement():play_redirect_delayed(redirect, nil, delay)
	else
		unit:movement():play_redirect(redirect)
	end
end

function UnitNetworkHandler:start_timer_gui(unit, timer, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		return
	end

	local timer_ext = unit:timer_gui()

	if timer_ext then
		if timer_ext.sync_start then
			timer_ext:sync_start(timer)
		end
	else
		Application:error("[UnitNetworkHandler:start_timer_gui] Unit has no timer_gui extension.", inspect(unit))
	end
end

function UnitNetworkHandler:give_equipment(equipment, amount, transfer, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.player:add_special({
		name = equipment,
		amount = amount,
		transfer = transfer
	})
end

function UnitNetworkHandler:on_sole_criminal_respawned(peer_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.player:on_sole_criminal_respawned(peer_id)
end

function UnitNetworkHandler:dangerzone_set_level(level)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.player:player_unit():character_damage():set_danger_level(level)
end

function UnitNetworkHandler:sync_player_movement_state(unit, state, down_time, unit_id_str, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	self:_chk_unit_too_early(unit, unit_id_str, "sync_player_movement_state", 1, unit, state, down_time, unit_id_str, sender)

	if not alive(unit) then
		return
	end

	if not peer:is_host() and (not alive(peer:unit()) or peer:unit():key() ~= unit:key()) then
		Application:error("[UnitNetworkHandler:sync_player_movement_state] Client is trying to change someone else movement state", peer:id(), unit:key())

		return
	end

	Application:trace("[UnitNetworkHandler:sync_player_movement_state]: ", unit:movement():current_state_name(), "->", state)

	local local_peer = managers.network:session():local_peer()

	if local_peer:unit() and unit:key() == local_peer:unit():key() then
		local valid_transitions = {
			standard = {
				arrested = true,
				bleed_out = true,
				carry = true,
				incapacitated = true,
				tased = true
			},
			carry = {
				arrested = true,
				bleed_out = true,
				incapacitated = true,
				standard = true,
				tased = true
			},
			mask_off = {
				arrested = true,
				carry = true,
				standard = true
			},
			bleed_out = {
				carry = true,
				fatal = true,
				standard = true
			},
			fatal = {
				carry = true,
				standard = true
			},
			arrested = {
				carry = true,
				standard = true
			},
			tased = {
				carry = true,
				incapacitated = true,
				standard = true
			},
			incapacitated = {
				carry = true,
				standard = true
			},
			clean = {
				arrested = true,
				carry = true,
				civilian = true,
				mask_off = true,
				standard = true
			},
			civilian = {
				arrested = true,
				carry = true,
				clean = true,
				mask_off = true,
				standard = true
			}
		}

		if unit:movement():current_state_name() == state then
			return
		end

		if unit:movement():current_state_name() and valid_transitions[unit:movement():current_state_name()][state] then
			managers.player:set_player_state(state)
		else
			debug_pause_unit(unit, "[UnitNetworkHandler:sync_player_movement_state] received invalid transition", unit, unit:movement():current_state_name(), "->", state)
		end
	else
		unit:movement():sync_movement_state(state, down_time)
	end
end

function UnitNetworkHandler:sync_show_hint(id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.hint:sync_show_hint(id)
end

function UnitNetworkHandler:sync_show_action_message(unit, id, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.action_messaging:sync_show_message(id, unit)
end

function UnitNetworkHandler:sync_waiting_for_player_start(variant, soundtrack, music_ext)
	if not self._verify_gamestate(self._gamestate_filter.waiting_for_players) then
		return
	end

	game_state_machine:current_state():sync_start(variant, soundtrack, music_ext)
end

function UnitNetworkHandler:sync_waiting_for_player_skip()
	if not self._verify_gamestate(self._gamestate_filter.waiting_for_players) then
		return
	end

	game_state_machine:current_state():sync_skip()
end

function UnitNetworkHandler:criminal_hurt(criminal_unit, attacker_unit, damage_ratio, height_offset, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(criminal_unit, sender) then
		return
	end

	if not alive(attacker_unit) or criminal_unit:key() == attacker_unit:key() then
		attacker_unit = nil
	end

	managers.hud:set_mugshot_damage_taken(criminal_unit:unit_data().mugshot_id)
	managers.groupai:state():criminal_hurt_drama(criminal_unit, attacker_unit, damage_ratio * 0.01)

	if attacker_unit then
		local char_data = managers.criminals:character_by_unit(criminal_unit)
		local player_style = char_data and char_data.visual_state and char_data.visual_state.player_style
		local third_redirect_decals = player_style and tweak_data.blackmarket:get_player_style_value(player_style, char_data.name, "third_redirect_decals")

		if third_redirect_decals then
			local hit_pos = mvector3.copy(criminal_unit:movement():m_pos())

			mvector3.set_z(hit_pos, hit_pos.z + height_offset)

			local col_ray = World:raycast("ray", attacker_unit:movement():m_head_pos(), hit_pos, "target_unit", criminal_unit)

			if col_ray then
				managers.game_play_central:play_impact_sound_and_effects({
					col_ray = col_ray
				})
			end
		end
	end
end

function UnitNetworkHandler:copr_teammate_heal(healer_unit, upgrade_level, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(healer_unit, sender) then
		return
	end

	local player_unit = managers.player:player_unit()
	local character_damage = alive(player_unit) and player_unit:character_damage()

	if not character_damage or not character_damage.on_copr_heal_received then
		return
	end

	character_damage:on_copr_heal_received(healer_unit, upgrade_level)
end

function UnitNetworkHandler:arrested(unit)
	if not alive(unit) then
		return
	end

	unit:movement():sync_arrested()
end

function UnitNetworkHandler:suspect_uncovered(enemy_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local suspect_member = managers.network:session():local_peer()
	local suspect_unit = suspect_member and suspect_member:unit()

	if not suspect_unit then
		return
	end

	suspect_unit:movement():on_uncovered(enemy_unit)
end

function UnitNetworkHandler:add_synced_team_upgrade(category, upgrade, level, sender)
	local sender_peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not sender_peer then
		return
	end

	local peer_id = sender_peer:id()

	managers.player:add_synced_team_upgrade(peer_id, category, upgrade, level)
end

function UnitNetworkHandler:sync_deployable_equipment(deployable, amount, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:set_synced_deployable_equipment(peer, deployable, amount)
end

function UnitNetworkHandler:sync_cable_ties(amount, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:set_synced_cable_ties(peer:id(), amount)
end

function UnitNetworkHandler:sync_grenades(grenade, amount, register_peer_id, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:set_synced_grenades(peer:id(), grenade, amount, register_peer_id)
end

function UnitNetworkHandler:sync_grenades_cooldown(end_time, duration, sender)
	local peer = self._verify_sender(sender)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local teammate_panel = managers.hud:get_teammate_panel_by_peer(peer)

	if teammate_panel then
		teammate_panel:set_grenade_cooldown({
			end_time = end_time,
			duration = duration
		})
	end
end

function UnitNetworkHandler:sync_ammo_amount(selection_index, max_clip, current_clip, current_left, max, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:set_synced_ammo_info(peer:id(), selection_index, max_clip, current_clip, current_left, max)
end

function UnitNetworkHandler:activate_temporary_team_upgrade(category, upgrade, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:activate_synced_temporary_team_upgrade(peer:id(), category, upgrade)
end

function UnitNetworkHandler:sync_bipod(bipod_pos, body_pos, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:set_synced_bipod(peer, bipod_pos, body_pos)
end

function UnitNetworkHandler:sync_carry(carry_id, multiplier, dye_initiated, has_dye_pack, dye_value_multiplier, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:set_synced_carry(peer, carry_id, multiplier, dye_initiated, has_dye_pack, dye_value_multiplier)
end

function UnitNetworkHandler:sync_remove_carry(sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:remove_synced_carry(peer)
end

function UnitNetworkHandler:server_drop_carry(carry_id, carry_multiplier, dye_initiated, has_dye_pack, dye_value_multiplier, position, rotation, dir, throw_distance_multiplier_upgrade_level, zipline_unit, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.player:server_drop_carry(carry_id, carry_multiplier, dye_initiated, has_dye_pack, dye_value_multiplier, position, rotation, dir, throw_distance_multiplier_upgrade_level, zipline_unit, peer)
end

function UnitNetworkHandler:sync_carry_data(unit, carry_id, carry_multiplier, dye_initiated, has_dye_pack, dye_value_multiplier, position, dir, throw_distance_multiplier_upgrade_level, zipline_unit, peer_id, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.player:verify_carry(managers.network:session():peer(peer_id), carry_id)
	managers.player:sync_carry_data(unit, carry_id, carry_multiplier, dye_initiated, has_dye_pack, dye_value_multiplier, position, dir, throw_distance_multiplier_upgrade_level, zipline_unit, peer_id)
end

function UnitNetworkHandler:sync_cocaine_stacks(amount, in_use, upgrade_level, power_level, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	local peer_id = peer:id()
	local current_cocaine_stacks = managers.player:get_synced_cocaine_stacks(peer_id)

	if current_cocaine_stacks then
		amount = math.min((current_cocaine_stacks and current_cocaine_stacks.amount or 0) + (tweak_data.upgrades.max_cocaine_stacks_per_tick or 20), amount)
	end

	managers.player:set_synced_cocaine_stacks(peer_id, amount, in_use, upgrade_level, power_level)
end

function UnitNetworkHandler:request_throw_projectile(projectile_type_index, position, dir, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	local peer_id = peer:id()
	local projectile_type = tweak_data.blackmarket:get_projectile_name_from_index(projectile_type_index)

	if not projectile_type then
		return
	end

	local no_cheat_count = tweak_data.blackmarket.projectiles[projectile_type].no_cheat_count

	if not no_cheat_count and not managers.player:verify_grenade(peer_id) then
		return
	end

	ProjectileBase.throw_projectile(projectile_type, position, dir, peer_id)
end

function UnitNetworkHandler:sync_throw_projectile(unit, pos, dir, projectile_type_index, peer_id, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		print("_verify failed!!!")

		return
	end

	local projectile_type = tweak_data.blackmarket:get_projectile_name_from_index(projectile_type_index)
	local tweak_entry = tweak_data.blackmarket.projectiles[projectile_type]

	if tweak_entry.client_authoritative then
		if not unit then
			local unit_name = Idstring(tweak_entry.local_unit)

			unit = World:spawn_unit(unit_name, pos, Rotation(dir, math.UP))
		end

		unit:base():set_owner_peer_id(peer_id)
	end

	if not alive(unit) then
		print("unit is not alive!!!")

		return
	end

	local server_peer = managers.network:session():server_peer()

	if tweak_entry.throwable and not peer == server_peer then
		print("projectile is throwable, should not be thrown by client!!!")

		return
	end

	local no_cheat_count = tweak_entry.no_cheat_count

	if not no_cheat_count then
		managers.player:verify_grenade(peer_id)
	end

	local member = managers.network:session():peer(peer_id)
	local thrower_unit = member and member:unit()

	if alive(thrower_unit) then
		unit:base():set_thrower_unit(thrower_unit, true, false)

		if not tweak_entry.throwable and thrower_unit:movement() and thrower_unit:movement():current_state() then
			unit:base():set_weapon_unit(thrower_unit:movement():current_state()._equipped_unit)
		end
	end

	unit:base():sync_throw_projectile(dir, projectile_type)
end

function UnitNetworkHandler:sync_throw_projectile_npc(unit, pos, dir, projectile_type_index, thrower_unit, sender)
	local peer = self._verify_sender(sender)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	local projectile_type = tweak_data.blackmarket:get_projectile_name_from_index(projectile_type_index)
	local tweak_entry = tweak_data.blackmarket.projectiles[projectile_type]

	if alive(thrower_unit) then
		unit:base():set_thrower_unit(thrower_unit, true, true)
	end

	unit:base():sync_throw_projectile(dir, projectile_type)
end

function UnitNetworkHandler:sync_attach_projectile(unit, instant_dynamic_pickup, parent_unit, parent_body, parent_object, local_pos, dir, projectile_type_index, peer_id, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	local projectile_type = tweak_data.blackmarket:get_projectile_name_from_index(projectile_type_index)

	if not projectile_type then
		return
	end

	local world_position = parent_object and local_pos:rotate_with(parent_object:rotation()) + parent_object:position() or local_pos
	local projectile_base_ext

	if Network:is_server() then
		peer_id = peer:id()

		local tweak_entry = tweak_data.blackmarket.projectiles[projectile_type]

		if type(tweak_entry.unit) ~= "string" then
			Application:error("[UnitNetworkHandler] sync_attach_projectile() - \"" .. projectile_type .. "\" isn't an actual projectile.")

			return
		end

		local unit_name = Idstring(tweak_entry.unit)
		local synced_unit = World:spawn_unit(unit_name, world_position, Rotation(dir, math.UP))

		managers.network:send_to_peers_synched("sync_attach_projectile", synced_unit, instant_dynamic_pickup, alive(parent_unit) and parent_unit:id() ~= -1 and parent_unit or nil, alive(parent_unit) and parent_unit:id() ~= -1 and parent_body or nil, alive(parent_unit) and parent_unit:id() ~= -1 and parent_object or nil, local_pos, dir, projectile_type_index, peer_id)

		projectile_base_ext = synced_unit:base()
	else
		local server_peer = managers.network:get_server_peer_safe()

		if peer ~= server_peer then
			peer_id = peer:id()
		end

		if alive(unit) then
			projectile_base_ext = unit:base()

			if projectile_base_ext and projectile_base_ext.sync_attach_to_unit then
				unit:set_position(world_position)
			end
		end
	end

	if projectile_base_ext and projectile_base_ext.sync_attach_to_unit then
		projectile_base_ext:set_thrower_unit_by_peer_id(peer_id)
		projectile_base_ext:set_projectile_entry(projectile_type)
		projectile_base_ext:sync_attach_to_unit(instant_dynamic_pickup, parent_unit, parent_body, parent_object, local_pos, dir)
	else
		return
	end

	if peer_id ~= 1 then
		local dummy_unit = ArrowBase.find_nearest_arrow(peer_id, world_position)

		if dummy_unit then
			dummy_unit:set_slot(0)
		end
	end
end

function UnitNetworkHandler:sync_aoe_preparing(unit, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not self._verify_character(unit) then
		return
	end

	local char_dmg_ext = unit:character_damage()

	if not char_dmg_ext.sync_start_aoe_preparing then
		return
	end

	local sync_t = TimerManager:game():time() - peer:qos().ping / 1000

	char_dmg_ext:sync_start_aoe_preparing(sync_t)
end

function UnitNetworkHandler:sync_detonate_incendiary_grenade(unit, ext_name, event_id, normal, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	local extension = self._get_unit_extension_safe(unit, ext_name, peer)

	if not extension then
		return
	end

	if extension.sync_detonate_incendiary_grenade then
		extension:sync_detonate_incendiary_grenade(event_id, normal, peer)
	else
		Application:error("[UnitNetworkHandler] sync_detonate_incendiary_grenade() - no \"sync_detonate_incendiary_grenade\" function in extension \"" .. ext_name .. "\" for unit:", unit)
	end
end

function UnitNetworkHandler:sync_detonate_molotov_grenade(unit, ext_name, event_id, normal, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	local extension = self._get_unit_extension_safe(unit, ext_name, peer)

	if not extension then
		return
	end

	if extension.sync_detonate_molotov_grenade then
		extension:sync_detonate_molotov_grenade(event_id, normal, peer)
	else
		Application:error("[UnitNetworkHandler] sync_detonate_molotov_grenade() - no \"sync_detonate_molotov_grenade\" function in extension \"" .. ext_name .. "\" for unit:", unit)
	end
end

function UnitNetworkHandler:sync_add_doted_enemy(target_unit, attacker_unit, weapon_unit, is_melee, hurt_anim, tweak_sync_idx, selection_idx, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	if not self._verify_character(target_unit) then
		return
	end

	if not target_unit:character_damage().damage_dot then
		Application:error("[UnitNetworkHandler] sync_add_doted_enemy() - target unit's \"character_damage\" extension lacks \"damage_dot\" function.", target_unit)

		return
	end

	local dot_tweak_name = tweak_data.dot:get_name_from_sync_index(tweak_sync_idx)

	if not dot_tweak_name then
		Application:error("[UnitNetworkHandler] sync_add_doted_enemy() - no tweak name found from sync index: ", tweak_sync_idx)

		return
	end

	local dot_data = tweak_data.dot:get_dot_data(dot_tweak_name)

	if not dot_data then
		Application:error("[UnitNetworkHandler] sync_add_doted_enemy() - no dot data found with tweak name \"" .. tostring(dot_tweak_name) .. "\".")

		return
	end

	attacker_unit = alive(attacker_unit) and attacker_unit or nil
	weapon_unit = alive(weapon_unit) and weapon_unit or nil

	local inv_ext

	if not weapon_unit and attacker_unit and selection_idx ~= 0 then
		inv_ext = attacker_unit:inventory()

		if inv_ext and inv_ext.unit_by_selection then
			weapon_unit = inv_ext:unit_by_selection(selection_idx)
			weapon_unit = alive(weapon_unit) and weapon_unit or nil
		end
	end

	local weapon_id

	if weapon_unit then
		local base_ext = weapon_unit:base()

		weapon_id = base_ext and base_ext.get_name_id and base_ext:get_name_id()
	end

	if is_melee then
		if attacker_unit then
			weapon_id = inv_ext and inv_ext.get_melee_weapon_id and inv_ext:get_melee_weapon_id()

			if not weapon_id then
				local base_ext = attacker_unit:base()

				weapon_id = base_ext and base_ext.melee_weapon and base_ext:melee_weapon()
			end
		end

		weapon_id = weapon_id or peer:unit() == attacker_unit and peer:melee_id()
	end

	local modified_length

	if dot_data.use_weapon_falloff and attacker_unit then
		local weap_base = weapon_unit and weapon_unit:base()

		if weap_base and weap_base.get_damage_falloff then
			local fake_ray = {
				unit = target_unit
			}

			modified_length = weap_base:get_damage_falloff(dot_data.dot_length, fake_ray, attacker_unit)
		end
	end

	local data = {
		unit = target_unit,
		dot_data = dot_data,
		modified_length = modified_length,
		hurt_animation = hurt_anim,
		weapon_id = weapon_id,
		weapon_unit = weapon_unit,
		attacker_unit = attacker_unit
	}

	if managers.fire:should_sync_dot_through_here(dot_tweak_name) then
		managers.fire:sync_add_dot(data)
	else
		managers.dot:sync_add_dot(data)
	end
end

function UnitNetworkHandler:server_secure_loot(carry_id, multiplier_level, peer_id, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.loot:server_secure_loot(carry_id, multiplier_level, nil, peer_id)
end

function UnitNetworkHandler:sync_secure_loot(carry_id, multiplier_level, silent, peer_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) and not self._verify_gamestate(self._gamestate_filter.any_end_game) or not self._verify_sender(sender) then
		return
	end

	managers.loot:sync_secure_loot(carry_id, multiplier_level, silent, peer_id)
end

function UnitNetworkHandler:sync_small_loot_taken(unit, multiplier_level, sender)
	if not alive(unit) and self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	unit:base():taken(multiplier_level, peer:id())
end

function UnitNetworkHandler:server_unlock_asset(asset_id, is_show_chat_message, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.assets:server_unlock_asset(asset_id, is_show_chat_message, peer)
end

function UnitNetworkHandler:sync_unlock_asset(asset_id, is_show_chat_message, unlocker_peer_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	local peer = managers.network:session():peer(unlocker_peer_id)

	managers.assets:sync_unlock_asset(asset_id, is_show_chat_message, peer)
end

function UnitNetworkHandler:server_recheck_assets(string_table, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.assets:server_recheck_assets(string_table)
end

function UnitNetworkHandler:sync_relock_assets(string_table, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.assets:sync_relock_assets(string_table)
end

function UnitNetworkHandler:sync_heist_time(time, id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.game_play_central:sync_heist_time(time, id)
end

function UnitNetworkHandler:run_mission_door_sequence(unit, sequence_name, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:base():run_sequence_simple(sequence_name)
end

function UnitNetworkHandler:set_mission_door_device_powered(unit, powered, interaction_enabled, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	MissionDoor.set_mission_door_device_powered(unit, powered, interaction_enabled)
end

function UnitNetworkHandler:run_mission_door_device_sequence(unit, sequence_name, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	MissionDoor.run_mission_door_device_sequence(unit, sequence_name)
end

function UnitNetworkHandler:server_place_mission_door_device(unit, player, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	local result = unit:interaction():server_place_mission_door_device(player, sender)
end

function UnitNetworkHandler:result_place_mission_door_device(unit, result, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	unit:interaction():result_place_mission_door_device(result)
end

function UnitNetworkHandler:set_armor(unit, percent, max_mul, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	local peer = self._verify_sender(sender)
	local peer_id = peer:id()
	local character_data = managers.criminals:character_data_by_peer_id(peer_id)

	if character_data and character_data.panel_id then
		managers.hud:set_teammate_armor(character_data.panel_id, {
			current = percent * max_mul,
			total = 100 * max_mul,
			max = 100 * max_mul
		})
	else
		managers.hud:set_mugshot_armor(unit:unit_data().mugshot_id, percent / 100)
	end
end

function UnitNetworkHandler:set_health(unit, percent, max_mul, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	local peer = self._verify_sender(sender)
	local peer_id = peer:id()
	local character_data = managers.criminals:character_data_by_peer_id(peer_id)

	if character_data and character_data.panel_id then
		managers.hud:set_teammate_health(character_data.panel_id, {
			current = percent * max_mul,
			total = 100 * max_mul,
			max = 100 * max_mul
		})
	else
		managers.hud:set_mugshot_health(unit:unit_data().mugshot_id, percent / 100)
	end

	if percent ~= 100 then
		managers.mission:call_global_event("player_damaged")
	end
end

function UnitNetworkHandler:set_revives(unit, revive_amount, is_max, sender)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	local char_dmg_ext = unit:character_damage()

	if char_dmg_ext and char_dmg_ext.sync_set_revives then
		char_dmg_ext:sync_set_revives(revive_amount, is_max)
	end

	local peer_id = peer:id()
	local character_data = managers.criminals:character_data_by_peer_id(peer_id)

	if character_data and character_data.panel_id then
		managers.hud:set_teammate_revives(character_data.panel_id, revive_amount)
	end
end

function UnitNetworkHandler:sync_equipment_possession(peer_id, equipment, amount, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.player:set_synced_equipment_possession(peer_id, equipment, amount)
end

function UnitNetworkHandler:sync_remove_equipment_possession(peer_id, equipment, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	local equipment_peer = managers.network:session():peer(peer_id)

	if not equipment_peer then
		print("[UnitNetworkHandler:sync_remove_equipment_possession] unknown peer", peer_id)

		return
	end

	managers.player:remove_equipment_possession(peer_id, equipment)
end

function UnitNetworkHandler:sync_start_anticipation()
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.hud:sync_start_anticipation()
end

function UnitNetworkHandler:sync_start_anticipation_music()
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.hud:sync_start_anticipation_music()
end

function UnitNetworkHandler:sync_start_assault(assault_number)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.hud:sync_start_assault(assault_number)
	managers.skirmish:sync_start_assault(assault_number)
end

function UnitNetworkHandler:sync_end_assault(result)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.hud:sync_end_assault(result)
end

function UnitNetworkHandler:sync_assault_dialog(index)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.hud:sync_assault_dialog(index)
end

function UnitNetworkHandler:sync_contour_add(unit, u_id, type_index, multiplier, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local contour_unit

	if alive(unit) and unit:id() ~= -1 then
		contour_unit = unit
	else
		local unit_data = managers.enemy:get_corpse_unit_data_from_id(u_id)

		if unit_data then
			contour_unit = unit_data.unit
		end
	end

	if not contour_unit then
		Application:error("[UnitNetworkHandler:sync_contour_add] Unit is missing")

		return
	end

	if contour_unit:contour() then
		contour_unit:contour():add(ContourExt.indexed_types[type_index], false, multiplier)
	else
		Application:error("[UnitNetworkHandler:sync_contour_add] No 'contour' extension found on unit.", self._unit)
	end
end

function UnitNetworkHandler:sync_contour_remove(unit, u_id, type_index, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local contour_unit

	if alive(unit) and unit:id() ~= -1 then
		contour_unit = unit
	else
		local unit_data = managers.enemy:get_corpse_unit_data_from_id(u_id)

		if unit_data then
			contour_unit = unit_data.unit
		end
	end

	if not contour_unit then
		Application:error("[UnitNetworkHandler:sync_contour_remove] Unit is missing")

		return
	end

	if contour_unit:contour() then
		contour_unit:contour():remove(ContourExt.indexed_types[type_index], nil)
	else
		Application:error("[UnitNetworkHandler:sync_contour_remove] No 'contour' extension found on unit.", self._unit)
	end
end

function UnitNetworkHandler:mark_minion(unit, minion_owner_peer_id, convert_enemies_health_multiplier_level, passive_convert_enemies_health_multiplier_level, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	local health_multiplier = 1

	if convert_enemies_health_multiplier_level > 0 then
		health_multiplier = health_multiplier * tweak_data.upgrades.values.player.convert_enemies_health_multiplier[convert_enemies_health_multiplier_level]
	end

	if passive_convert_enemies_health_multiplier_level > 0 then
		health_multiplier = health_multiplier * tweak_data.upgrades.values.player.passive_convert_enemies_health_multiplier[passive_convert_enemies_health_multiplier_level]
	end

	local is_local_owner = minion_owner_peer_id == managers.network:session():local_peer():id()

	unit:character_damage():convert_to_criminal(health_multiplier)
	unit:contour():add("friendly", false, nil, is_local_owner and tweak_data.contour.character.friendly_minion_color)
	managers.groupai:state():sync_converted_enemy(unit, minion_owner_peer_id)

	if is_local_owner then
		managers.player:count_up_player_minions()
	end

	local brain_ext = unit:brain()

	if brain_ext and brain_ext.sync_converted then
		brain_ext:sync_converted()
	end
end

function UnitNetworkHandler:remove_minion(unit, sender)
	if not self._verify_sender(sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if unit then
		local u_key = unit:key()

		managers.groupai:state():_set_converted_police(u_key, nil)
	end
end

function UnitNetworkHandler:spot_enemy(unit)
	return
end

function UnitNetworkHandler:count_down_player_minions()
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.player:count_down_player_minions()
end

function UnitNetworkHandler:sync_teammate_helped_hint(hint, helped_unit, helping_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(helped_unit, sender) or not self._verify_character(helping_unit, sender) then
		return
	end

	managers.trade:sync_teammate_helped_hint(helped_unit, helping_unit, hint)
end

function UnitNetworkHandler:sync_assault_mode(enabled)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():sync_assault_mode(enabled)
end

function UnitNetworkHandler:sync_hostage_killed_warning(warning)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():sync_hostage_killed_warning(warning)
end

function UnitNetworkHandler:set_interaction_voice(unit, voice, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	unit:brain():set_interaction_voice(voice ~= "" and voice or nil)
end

function UnitNetworkHandler:sync_teammate_comment(message, pos, pos_based, radius, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.groupai:state():sync_teammate_comment(message, pos, pos_based, radius)
end

function UnitNetworkHandler:sync_teammate_comment_instigator(unit, message)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.groupai:state():sync_teammate_comment_instigator(unit, message)
end

function UnitNetworkHandler:begin_gameover_fadeout()
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():begin_gameover_fadeout()
end

function UnitNetworkHandler:send_statistics(total_kills, total_specials_kills, total_head_shots, accuracy, downs, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_end_game) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	managers.network:session():on_statistics_recieved(peer:id(), total_kills, total_specials_kills, total_head_shots, accuracy, downs)
end

function UnitNetworkHandler:sync_statistics_result(...)
	if game_state_machine:current_state().on_statistics_result then
		game_state_machine:current_state():on_statistics_result(...)
	end
end

function UnitNetworkHandler:statistics_tied(name, sender)
	if not self._verify_sender(sender) then
		return
	end

	managers.statistics:tied({
		name = name
	})
end

function UnitNetworkHandler:bain_comment(bain_line, sender)
	if not self._verify_sender(sender) then
		return
	end

	if managers.dialog and managers.groupai and managers.groupai:state():bain_state() then
		managers.dialog:queue_narrator_dialog(bain_line, {})
	end
end

function UnitNetworkHandler:is_inside_point_of_no_return(is_inside, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	managers.groupai:state():set_is_inside_point_of_no_return(peer:id(), is_inside)
end

function UnitNetworkHandler:mission_ended(win, num_is_inside, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if managers.platform:presence() == "Playing" then
		if win then
			game_state_machine:change_state_by_name("victoryscreen", {
				num_winners = num_is_inside,
				personal_win = not managers.groupai:state()._failed_point_of_no_return and alive(managers.player:player_unit())
			})
		else
			game_state_machine:change_state_by_name("gameoverscreen")
		end
	end
end

function UnitNetworkHandler:sync_level_up(level, sender)
	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	peer:set_level(level)
end

function UnitNetworkHandler:sync_disable_shout(unit, state, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	ElementDisableShout.sync_function(unit, state)
end

function UnitNetworkHandler:sync_run_sequence_char(unit, seq, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	if unit and alive(unit) and unit:damage() then
		unit:damage():run_sequence_simple(seq)
	end
end

function UnitNetworkHandler:sync_player_kill_statistic(tweak_table_name, is_headshot, weapon_unit, variant, stats_name, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) or not alive(weapon_unit) then
		return
	end

	local data = {
		name = tweak_table_name,
		stats_name = stats_name,
		head_shot = is_headshot,
		weapon_unit = weapon_unit,
		variant = variant
	}

	managers.statistics:killed_by_anyone(data)

	local attacker_state = managers.player:current_state()

	data.attacker_state = attacker_state

	managers.statistics:killed(data)
end

function UnitNetworkHandler:set_attention_enabled(unit, setting_index, state, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender) then
		return
	end

	if unit:in_slot(managers.slot:get_mask("players")) and unit:base().is_husk_player then
		local setting_name = tweak_data.attention:get_attention_name(setting_index)

		unit:movement():sync_attention_setting(setting_name, state, false)
	else
		debug_pause_unit(unit, "[UnitNetworkHandler:set_attention_enabled] invalid unit", unit)
	end
end

function UnitNetworkHandler:link_attention_no_rot(parent_unit, attention_object, parent_object, local_pos, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not alive(parent_unit) or not alive(attention_object) then
		return
	end

	attention_object:attention():link(parent_unit, parent_object, local_pos)
end

function UnitNetworkHandler:unlink_attention(attention_object, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not alive(attention_object) then
		return
	end

	attention_object:attention():link(nil)
end

function UnitNetworkHandler:suspicion(suspect_peer_id, susp_value, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local suspect_member = managers.network:session():peer(suspect_peer_id)

	if not suspect_member then
		return
	end

	local suspect_unit = suspect_member:unit()

	if not suspect_unit then
		return
	end

	susp_value = (susp_value ~= 0 or false) and (susp_value == 255 and true or susp_value / 254)

	suspect_unit:movement():on_suspicion(nil, susp_value)
end

function UnitNetworkHandler:suspicion_hud(observer_unit, status)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not alive(observer_unit) then
		return
	end

	if status == 0 then
		status = false
	elseif status == 1 then
		status = 1
	elseif status == 2 then
		status = true
	elseif status == 3 then
		status = "calling"
	elseif status == 4 then
		status = "called"
	elseif status == 5 then
		status = "call_interrupted"
	end

	managers.groupai:state():on_criminal_suspicion_progress(nil, observer_unit, status)
end

function UnitNetworkHandler:group_ai_event(event_id, blame_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():sync_event(event_id, blame_id)
end

function UnitNetworkHandler:start_timespeed_effect(effect_id, timer_name, affect_timer_names_str, speed, fade_in, sustain, fade_out, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	local affect_timer_names

	if affect_timer_names_str ~= "" then
		affect_timer_names = string.split(affect_timer_names_str, ";")
	end

	local effect_desc = {
		timer = timer_name,
		affect_timer = affect_timer_names,
		speed = speed,
		fade_in = fade_in,
		sustain = sustain,
		fade_out = fade_out
	}

	managers.time_speed:play_effect(effect_id, effect_desc)
end

function UnitNetworkHandler:stop_timespeed_effect(effect_id, fade_out_duration, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.time_speed:stop_effect(effect_id, fade_out_duration)
end

function UnitNetworkHandler:sync_upgrade(upgrade_category, upgrade_name, upgrade_level, sender)
	local peer = self._verify_sender(sender)

	if not peer then
		print("[UnitNetworkHandler:sync_upgrade] missing peer", upgrade_category, upgrade_name, upgrade_level, sender:ip_at_index(0))

		return
	end

	local unit = peer:unit()

	if not unit then
		print("[UnitNetworkHandler:sync_upgrade] missing unit", upgrade_category, upgrade_name, upgrade_level, sender:ip_at_index(0))

		return
	end

	unit:base():set_upgrade_value(upgrade_category, upgrade_name, upgrade_level)
end

function UnitNetworkHandler:sync_temporary_upgrade_owned(upgrade_category, upgrade_name, upgrade_level, index, sender)
	local peer = self._verify_sender(sender)

	if not peer then
		print("[UnitNetworkHandler:sync_temporary_upgrade_owned] missing peer", upgrade_category, upgrade_name, upgrade_level, index, sender:ip_at_index(0))

		return
	end

	local unit = peer:unit()

	if not unit then
		print("[UnitNetworkHandler:sync_temporary_upgrade_owned] missing unit", upgrade_category, upgrade_name, upgrade_level, index, sender:ip_at_index(0))

		return
	end

	unit:base():set_temporary_upgrade_owned(upgrade_category, upgrade_name, upgrade_level, index)
end

function UnitNetworkHandler:sync_temporary_upgrade_activated(upgrade_index, sender)
	local peer = self._verify_sender(sender)

	if not peer then
		print("[UnitNetworkHandler:sync_temporary_upgrade_activated] missing peer", upgrade_index, time, sender:ip_at_index(0))

		return
	end

	local unit = peer:unit()

	if not unit then
		print("[UnitNetworkHandler:sync_temporary_upgrade_activated] missing unit", upgrade_index, time, sender:ip_at_index(0))

		return
	end

	unit:base():activate_temporary_upgrade(upgrade_index)
end

function UnitNetworkHandler:suppression(unit, ratio, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	local sup_tweak = unit:base():char_tweak().suppression

	if not sup_tweak then
		debug_pause_unit(unit, "[UnitNetworkHandler:suppression] husk missing suppression settings", unit)

		return
	end

	local amount_max = (sup_tweak.brown_point or sup_tweak.react_point)[2]
	local amount, panic_chance

	if ratio == 16 then
		amount = "max"
		panic_chance = -1
	else
		amount = ratio == 15 and "max" or amount_max > 0 and amount_max * ratio / 15 or "max"
	end

	unit:character_damage():build_suppression(amount, panic_chance)
end

function UnitNetworkHandler:suppressed_state(unit, state, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character(unit) then
		return
	end

	unit:movement():on_suppressed(state)
end

function UnitNetworkHandler:camera_yaw_pitch(cam_unit, yaw_255, pitch_255)
	if not alive(cam_unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local yaw = 360 * yaw_255 / 255 - 180
	local pitch = 180 * pitch_255 / 255 - 90

	cam_unit:base():apply_rotations(yaw, pitch)
end

function UnitNetworkHandler:loot_link(loot_unit, parent_unit, sender)
	if not alive(loot_unit) or not alive(parent_unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if loot_unit == parent_unit then
		loot_unit:carry_data():unlink()
	else
		loot_unit:carry_data():link_to(parent_unit)
	end
end

function UnitNetworkHandler:remove_unit(unit, sender)
	if not alive(unit) then
		return
	end

	if unit:id() ~= -1 then
		detach_unit_from_network(unit)
	end

	unit:set_slot(0)
end

function UnitNetworkHandler:sync_gui_net_event(unit, event_id, value, sender)
	if not alive(unit) or not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:digital_gui():sync_gui_net_event(event_id, value)
end

function UnitNetworkHandler:sync_proximity_activation(unit, proximity_name, range_data_string, sender)
	if not alive(unit) or not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	unit:damage():sync_proximity_activation(proximity_name, range_data_string)
end

function UnitNetworkHandler:sync_inflict_body_damage(body, unit, normal, position, direction, damage, velocity, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(body) then
		return
	end

	if not body:extension() then
		print("[UnitNetworkHandler:sync_inflict_body_damage] body has no extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage then
		print("[UnitNetworkHandler:sync_inflict_body_damage] body has no damage extension", body:name(), body:unit():name())

		return
	end

	if not body:extension().damage.damage_fire then
		print("[UnitNetworkHandler:sync_inflict_body_damage] body has no damage damage_bullet function", body:name(), body:unit():name())

		return
	end

	body:extension().damage:damage_fire(unit, normal, position, direction, damage, velocity)
end

function UnitNetworkHandler:sync_team_relation(team_index_1, team_index_2, relation_code)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local team_id_1 = tweak_data.levels:get_team_names_indexed()[team_index_1]
	local team_id_2 = tweak_data.levels:get_team_names_indexed()[team_index_2]
	local relation = relation_code == 1 and "neutral" or relation_code == 2 and "friend" or "foe"

	if not team_id_1 or not team_id_2 or relation_code < 1 or relation_code > 3 then
		debug_pause("[UnitNetworkHandler:sync_team_relation] invalid params", team_index_1, team_index_2, relation_code, Global.level_data.level_id)

		return
	end

	managers.groupai:state():set_team_relation(team_id_1, team_id_2, relation, nil)
end

function UnitNetworkHandler:sync_char_team(unit, team_index, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not self._verify_character(unit) then
		return
	end

	local mov_ext = unit:movement()

	if mov_ext and mov_ext.set_team then
		local team_id = tweak_data.levels:get_team_names_indexed()[team_index]
		local team_data = managers.groupai:state():team_data(team_id)

		mov_ext:set_team(team_data)
	end
end

function UnitNetworkHandler:sync_drill_upgrades(unit, autorepair_level_1, autorepair_level_2, drill_speed_level, silent, reduced_alert, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local base_ext = alive(unit) and unit:base()

	if base_ext and base_ext.set_skill_upgrades then
		base_ext:set_skill_upgrades(Drill.create_upgrades(autorepair_level_1, autorepair_level_2, drill_speed_level, silent, reduced_alert))
	end
end

function UnitNetworkHandler:sync_vehicle_driving(action, vehicle_unit, player, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local driving_ext = alive(vehicle_unit) and vehicle_unit:vehicle_driving()

	if not driving_ext then
		return
	end

	if action == "start" then
		if driving_ext.sync_start then
			driving_ext:sync_start(player)
		end
	elseif action == "stop" and driving_ext.sync_stop then
		driving_ext:sync_stop()
	end
end

function UnitNetworkHandler:sync_vehicle_set_input(unit, accelerate, steer, brake, handbrake, gear_up, gear_down, forced_gear)
	if not alive(unit) then
		return
	end

	unit:vehicle_driving():sync_set_input(accelerate, steer, brake, handbrake, gear_up, gear_down, forced_gear)
end

function UnitNetworkHandler:sync_vehicle_state(unit, position, rotation, velocity)
	if not alive(unit) then
		return
	end

	unit:vehicle_driving():sync_state(position, rotation, velocity)
end

function UnitNetworkHandler:sync_enter_vehicle_host(vehicle_unit, seat_name, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer or not alive(peer:unit()) or peer:unit():id() == -1 then
		return
	end

	if not alive(vehicle_unit) or not vehicle_unit:vehicle_driving() then
		return
	end

	managers.player:server_enter_vehicle(vehicle_unit, peer:id(), peer:unit(), seat_name)
end

function UnitNetworkHandler:sync_vehicle_player(action, vehicle, peer_id, player, seat_name)
	Application:debug("[DRIVING_NET] sync_vehicle_player " .. action)

	if action == "enter" then
		managers.player:sync_enter_vehicle(vehicle, peer_id, player, seat_name)
	elseif action == "exit" then
		managers.player:sync_exit_vehicle(peer_id, player)
	end
end

function UnitNetworkHandler:sync_vehicle_data(vehicle, state_name, occupant_driver, occupant_left, occupant_back_left, occupant_back_right, is_trunk_open, manual_exit_disabled)
	Application:debug("[DRIVING_NET] sync_vehicles_data")

	if not alive(vehicle) then
		return
	end

	managers.vehicle:sync_vehicle_data(vehicle, state_name, occupant_driver, occupant_left, occupant_back_left, occupant_back_right, is_trunk_open, manual_exit_disabled)
end

function UnitNetworkHandler:sync_npc_vehicle_data(vehicle, state_name, target_unit)
	Application:debug("[DRIVING_NET] sync_npc_vehicle_data", vehicle, state_name)

	if not alive(vehicle) then
		return
	end

	managers.vehicle:sync_npc_vehicle_data(vehicle, state_name, target_unit)
end

function UnitNetworkHandler:sync_vehicle_loot(vehicle, carry_id1, multiplier1, carry_id2, multiplier2, carry_id3, multiplier3)
	Application:debug("[DRIVING_NET] sync_vehicle_loot")

	if not alive(vehicle) then
		return
	end

	managers.vehicle:sync_vehicle_loot(vehicle, carry_id1, multiplier1, carry_id2, multiplier2, carry_id3, multiplier3)
end

function UnitNetworkHandler:sync_ai_vehicle_action(action, vehicle, data, unit)
	Application:debug("[DRIVING_NET] sync_ai_vehicle_action: ", action, data)

	if not alive(vehicle) then
		return
	end

	if action == "health" then
		vehicle:character_damage():sync_vehicle_health(data)
	elseif action == "revive" then
		vehicle:character_damage():sync_vehicle_revive(data)
	elseif action == "state" then
		vehicle:vehicle_driving():sync_vehicle_state(data)
	else
		if not alive(unit) then
			return
		end

		vehicle:vehicle_driving():sync_ai_vehicle_action(action, data, unit)
	end
end

function UnitNetworkHandler:server_store_loot_in_vehicle(vehicle_unit, loot_unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	loot_unit = alive(loot_unit) and loot_unit or nil
	vehicle_unit = alive(vehicle_unit) and vehicle_unit or nil

	local driving_ext = vehicle_unit and vehicle_unit:vehicle_driving() or nil

	if vehicle_unit and not driving_ext then
		Application:error("[UnitNetworkHandler] server_store_loot_in_vehicle() - no \"vehicle_driving\" extension on vehicle unit:", vehicle_unit)

		vehicle_unit = nil
	end

	if loot_unit and not loot_unit:carry_data() then
		Application:error("[UnitNetworkHandler] server_store_loot_in_vehicle() - no \"carry_data\" extension on loot unit:", loot_unit)

		loot_unit = nil
	end

	if not vehicle_unit or not loot_unit then
		return
	end

	if driving_ext.server_store_loot_in_vehicle then
		driving_ext:server_store_loot_in_vehicle(loot_unit)
	else
		local str = "[UnitNetworkHandler] server_store_loot_in_vehicle() - no \"server_store_loot_in_vehicle\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:sync_refuse_loot_in_vehicle(vehicle_unit, loot_unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	loot_unit = alive(loot_unit) and loot_unit or nil
	vehicle_unit = alive(vehicle_unit) and vehicle_unit or nil

	local driving_ext = vehicle_unit and vehicle_unit:vehicle_driving() or nil

	if vehicle_unit and not driving_ext then
		Application:error("[UnitNetworkHandler] sync_refuse_loot_in_vehicle() - no \"vehicle_driving\" extension on vehicle unit:", vehicle_unit)

		vehicle_unit = nil
	end

	if loot_unit and not loot_unit:carry_data() then
		Application:error("[UnitNetworkHandler] sync_refuse_loot_in_vehicle() - no \"carry_data\" extension on loot unit:", loot_unit)

		loot_unit = nil
	end

	if not vehicle_unit or not loot_unit then
		return
	end

	if driving_ext.sync_refuse_loot_in_vehicle then
		driving_ext:sync_refuse_loot_in_vehicle(loot_unit)
	else
		local str = "[UnitNetworkHandler] sync_refuse_loot_in_vehicle() - no \"sync_refuse_loot_in_vehicle\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:sync_vehicle_change_stance(stance, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	local shooting_unit = peer:unit()

	if not alive(shooting_unit) then
		return
	end

	local mov_ext = shooting_unit:movement()

	if mov_ext and mov_ext.sync_vehicle_change_stance then
		mov_ext:sync_vehicle_change_stance(stance)
	end
end

function UnitNetworkHandler:sync_store_loot_in_vehicle(vehicle_unit, loot_unit, carry_id, multiplier, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	loot_unit = alive(loot_unit) and loot_unit or nil
	vehicle_unit = alive(vehicle_unit) and vehicle_unit or nil

	local driving_ext = vehicle_unit and vehicle_unit:vehicle_driving() or nil

	if vehicle_unit and not driving_ext then
		Application:error("[UnitNetworkHandler] sync_store_loot_in_vehicle() - no \"vehicle_driving\" extension on vehicle unit:", vehicle_unit)

		vehicle_unit = nil
	end

	if loot_unit and not loot_unit:carry_data() then
		Application:error("[UnitNetworkHandler] sync_store_loot_in_vehicle() - no \"carry_data\" extension on loot unit:", loot_unit)

		loot_unit = nil
	end

	if not vehicle_unit or not loot_unit then
		return
	end

	if driving_ext.sync_store_loot_in_vehicle then
		driving_ext:sync_store_loot_in_vehicle(loot_unit, carry_id, multiplier)
	else
		local str = "[UnitNetworkHandler] sync_store_loot_in_vehicle() - no \"sync_store_loot_in_vehicle\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:server_give_vehicle_loot_to_player(vehicle_unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer or not alive(vehicle_unit) then
		return
	end

	local driving_ext = vehicle_unit:vehicle_driving()

	if not driving_ext then
		Application:error("[UnitNetworkHandler] server_give_vehicle_loot_to_player() - no \"vehicle_driving\" extension on unit:", vehicle_unit)

		return
	end

	if driving_ext.server_give_vehicle_loot_to_player then
		driving_ext:server_give_vehicle_loot_to_player(peer:id())
	else
		local str = "[UnitNetworkHandler] server_give_vehicle_loot_to_player() - no \"server_give_vehicle_loot_to_player\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:sync_give_vehicle_loot_to_player(vehicle_unit, carry_id, multiplier, peer_id, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer or not alive(vehicle_unit) then
		return
	end

	local driving_ext = vehicle_unit:vehicle_driving()

	if not driving_ext then
		Application:error("[UnitNetworkHandler] sync_give_vehicle_loot_to_player() - no \"vehicle_driving\" extension on unit:", vehicle_unit)

		return
	end

	if driving_ext.sync_give_vehicle_loot_to_player then
		driving_ext:sync_give_vehicle_loot_to_player(carry_id, multiplier, peer_id)
	else
		local str = "[UnitNetworkHandler] sync_give_vehicle_loot_to_player() - no \"sync_give_vehicle_loot_to_player\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:sync_vehicle_interact_trunk(vehicle_unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local driving_ext = alive(vehicle_unit) and vehicle_unit:vehicle_driving()

	if driving_ext and driving_ext._interact_trunk then
		driving_ext:_interact_trunk()
	end
end

function UnitNetworkHandler:sync_vehicle_loot_enabled(vehicle_unit, enabled, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local driving_ext = alive(vehicle_unit) and vehicle_unit:vehicle_driving()

	if not driving_ext then
		return
	end

	local fn_name = (enabled and "enable" or "disable") .. "_loot_interaction"
	local fn = driving_ext[fn_name]

	if fn then
		fn(driving_ext)
	else
		local str = "[UnitNetworkHandler] sync_vehicle_loot_enabled() - no \"" .. fn_name .. "\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:sync_vehicle_accepting_loot(vehicle_unit, enabled, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local driving_ext = alive(vehicle_unit) and vehicle_unit:vehicle_driving()

	if not driving_ext then
		return
	end

	local fn_name = (enabled and "enable" or "disable") .. "_accepting_loot"
	local fn = driving_ext[fn_name]

	if fn then
		fn(driving_ext)
	else
		local str = "[UnitNetworkHandler] sync_vehicle_accepting_loot() - no \"" .. fn_name .. "\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:sync_vehicle_securing_loot(vehicle_unit, enabled, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local driving_ext = alive(vehicle_unit) and vehicle_unit:vehicle_driving()

	if not driving_ext then
		return
	end

	local fn_name = (enabled and "enable" or "disable") .. "_securing_loot"
	local fn = driving_ext[fn_name]

	if fn then
		fn(driving_ext)
	else
		local str = "[UnitNetworkHandler] sync_vehicle_securing_loot() - no \"" .. fn_name .. "\" function in \"vehicle_driving\" extension on unit:"

		Application:error(str, vehicle_unit)
	end
end

function UnitNetworkHandler:sync_damage_reduction_buff(damage_reduction)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not damage_reduction then
		debug_pause("[UnitNetworkHandler:sync_damage_reduction_buff] invalid params", damage_reduction)

		return
	end

	managers.groupai:state():set_phalanx_damage_reduction_buff(damage_reduction)
end

function UnitNetworkHandler:sync_assault_endless(enabled)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	managers.groupai:state():set_assault_endless(enabled)
end

function UnitNetworkHandler:action_jump(unit, pos, jump_vec, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	unit:movement():sync_action_jump(pos, jump_vec)
end

function UnitNetworkHandler:action_jump_middle(unit, pos, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	unit:movement():sync_action_jump_middle(pos)
end

function UnitNetworkHandler:action_land(unit, pos, sender)
	if not self._verify_character_and_sender(unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	unit:movement():sync_action_land(pos)
end

function UnitNetworkHandler:sync_player_swansong(unit, active, sender)
	local peer = self._verify_sender(sender)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	if alive(unit) and unit:character_damage() then
		unit:character_damage().swansong = active

		managers.network:session():send_to_peers_except(peer:id(), "sync_swansong_hud", unit, peer:id())
		self:sync_swansong_hud(unit, peer:id())
	end
end

function UnitNetworkHandler:special_eq_response(unit, sender)
	if alive(unit) and unit:interaction() and unit:interaction().apply_item_pickup then
		unit:interaction():apply_item_pickup()
	end
end

function UnitNetworkHandler:sync_swansong_hud(unit, peer_id)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local panel_id

	for i, panel in ipairs(managers.hud._teammate_panels) do
		if panel._peer_id == peer_id then
			panel_id = i

			break
		end
	end

	if panel_id then
		managers.hud:set_teammate_condition(panel_id, "mugshot_swansong", managers.localization:text("debug_mugshot_downed"))
	else
		Application:error(string.format("Panel not found for peer: %d", peer_id))
	end
end

function UnitNetworkHandler:sync_swansong_timer(unit, current, total, revives, peer_id)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local panel_id

	for i, panel in ipairs(managers.hud._teammate_panels) do
		if panel._peer_id == peer_id then
			panel_id = i

			break
		end
	end

	if panel_id then
		managers.hud:set_teammate_custom_radial(panel_id, {
			current = current,
			total = total,
			revives = revives
		})
	else
		Application:error(string.format("Panel not found for peer: %d", peer_id))
	end
end

function UnitNetworkHandler:sync_fall_position(unit, pos, rot)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if alive(unit) then
		unit:movement():sync_fall_position(pos, rot)
	end
end

function UnitNetworkHandler:sync_spawn_extra_ammo(unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	if alive(unit) then
		local char_dmg_ext = unit:character_damage()

		if not char_dmg_ext or not char_dmg_ext.drop_pickup then
			return
		end
	elseif not unit then
		return
	else
		unit = nil
	end

	managers.player:spawn_extra_ammo(unit, peer)
end

function UnitNetworkHandler:sync_stored_pos(unit, sync, pos, rot)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if alive(unit) then
		unit:base():sync_stored_pos(sync, pos, rot)
	end
end

function UnitNetworkHandler:sync_team_ai_stopped(unit, stopped)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if alive(unit) then
		unit:movement():set_should_stay(stopped)
	end
end

function UnitNetworkHandler:sync_damage_achievements(unit, weapon_unit, attacker_unit, distance, damage, head_shot, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if alive(unit) and unit:character_damage() then
		unit:character_damage():client_check_damage_achievements(weapon_unit, attacker_unit, distance, damage, head_shot)
	end
end

function UnitNetworkHandler:sync_medic_heal(medic_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	MedicActionHeal.check_achievements()

	if not self._verify_character(medic_unit) then
		return
	end

	local char_dmg_ext = medic_unit:character_damage()

	if char_dmg_ext and char_dmg_ext.sync_heal_action then
		char_dmg_ext:sync_heal_action()
	end
end

function UnitNetworkHandler:sync_action_healed(healed_unit, do_action, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not self._verify_character(healed_unit) then
		return
	end

	local char_dmg_ext = healed_unit:character_damage()

	if do_action and char_dmg_ext.do_medic_heal_and_action then
		char_dmg_ext:do_medic_heal_and_action()
	elseif char_dmg_ext.do_medic_heal then
		char_dmg_ext:do_medic_heal()
	end
end

function UnitNetworkHandler:sync_explosion_to_client(unit, position, normal, damage, range, curve_pow, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.explosion:give_local_player_dmg(position, range, damage)
	managers.explosion:explode_on_client(position, normal, unit, damage, range, curve_pow)
end

function UnitNetworkHandler:sync_friendly_fire_damage(peer_id, unit, damage, variant, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if managers.network:session():local_peer():id() == peer_id then
		local player_unit = managers.player:player_unit()

		if alive(player_unit) and alive(unit) then
			local attack_info = {
				ignore_suppression = true,
				range = 1000,
				attacker_unit = unit,
				damage = damage,
				variant = variant,
				col_ray = {
					position = unit:position()
				},
				push_vel = Vector3()
			}

			if variant == "bullet" or variant == "projectile" then
				player_unit:character_damage():damage_bullet(attack_info)
			elseif variant == "melee" then
				player_unit:character_damage():damage_melee(attack_info)
			elseif variant == "fire" then
				player_unit:character_damage():damage_fire(attack_info)
			end
		end
	end

	managers.job:set_memory("trophy_flawless", true, false)
end

function UnitNetworkHandler:sync_flashbang_event(unit, event_id, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	local base_ext = alive(unit) and unit:base()

	if base_ext and base_ext.on_network_event then
		base_ext:on_network_event(event_id)
	end
end

function UnitNetworkHandler:sync_ability_hud(end_time, time_total, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	local panel_id

	for i, panel in ipairs(managers.hud._teammate_panels) do
		if panel._peer_id == peer:id() then
			panel_id = i

			break
		end
	end

	if panel_id then
		local current_time = managers.game_play_central:get_heist_timer()

		managers.hud:activate_teammate_ability_radial(panel_id, end_time - current_time, time_total)
	else
		Application:error("HUD panel not found from peer id!")
	end
end

function UnitNetworkHandler:sync_underbarrel_switch(selection_index, underbarrel_id, is_on, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	local unit = managers.criminals:character_unit_by_peer_id(peer:id())

	if not unit then
		return
	end

	if unit:inventory() then
		unit:inventory():set_weapon_underbarrel(selection_index, underbarrel_id, is_on)
	end
end

function UnitNetworkHandler:sync_ai_throw_bag(unit, carry_unit, target_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if alive(unit) and alive(carry_unit) and unit:movement() then
		unit:movement():sync_throw_bag(carry_unit, target_unit)
	end
end

function UnitNetworkHandler:request_carried_bag_unit(ai_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	if alive(ai_unit) then
		local carry_unit = ai_unit:movement()._carry_unit

		if carry_unit then
			managers.network:session():send_to_peer(peer, "sync_carried_bag_unit", ai_unit, carry_unit)
		end
	end
end

function UnitNetworkHandler:sync_carried_bag_unit(ai_unit, carry_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if alive(ai_unit) and alive(carry_unit) and ai_unit:movement() and carry_unit:carry_data() then
		ai_unit:movement():set_carrying_bag(carry_unit)
		carry_unit:carry_data():link_to(ai_unit)
	end
end

function UnitNetworkHandler:sync_unit_surrendered(unit, surrendered)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) or not unit:brain() or not unit:brain().sync_surrender then
		return
	end

	unit:brain():sync_surrender(surrendered)
end

function UnitNetworkHandler:sync_unit_converted(unit)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) or not unit:brain() or not unit:brain().sync_converted then
		return
	end

	unit:brain():sync_converted()
end

function UnitNetworkHandler:sync_unit_spawn(parent_unit, spawn_unit, align_obj_name, unit_id, parent_extension_name, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(parent_unit) or not alive(spawn_unit) then
		return
	end

	local extension = self._get_unit_extension_safe(parent_unit, parent_extension_name, peer)

	if not extension then
		return
	end

	if extension.spawn_unit then
		extension:spawn_unit(unit_id, align_obj_name, spawn_unit)
	else
		Application:error("[UnitNetworkHandler] sync_unit_spawn() - no \"spawn_unit\" function in extension \"" .. parent_extension_name .. "\" for unit:", parent_unit)
	end
end

function UnitNetworkHandler:sync_link_spawned_unit(parent_unit, unit_id, joint_table, parent_extension_name, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(parent_unit) then
		return
	end

	local extension = self._get_unit_extension_safe(parent_unit, parent_extension_name, peer)

	if not extension then
		return
	end

	if extension.link_spawned_unit then
		extension:link_spawned_unit(unit_id, joint_table)
	else
		Application:error("[UnitNetworkHandler] sync_link_spawned_unit() - no \"link_spawned_unit\" function in extension \"" .. parent_extension_name .. "\" for unit:", parent_unit)
	end
end

function UnitNetworkHandler:run_spawn_unit_sequence(parent_unit, parent_extension_name, unit_id, sequence_name, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(parent_unit) then
		return
	end

	local extension = self._get_unit_extension_safe(parent_unit, parent_extension_name, peer)

	if not extension then
		return
	end

	if extension.spawn_run_sequence then
		extension:spawn_run_sequence(unit_id, sequence_name)
	else
		Application:error("[UnitNetworkHandler] run_spawn_unit_sequence() - no \"spawn_run_sequence\" function in extension \"" .. parent_extension_name .. "\" for unit:", parent_unit)
	end
end

function UnitNetworkHandler:run_local_push_child_unit(parent_unit, parent_extension_name, unit_id, mass, pow, vec3_a, vec3_b, rpc)
	local peer = self._verify_sender(rpc)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(parent_unit) then
		return
	end

	local extension = self._get_unit_extension_safe(parent_unit, parent_extension_name, peer)

	if not extension then
		return
	end

	if extension.local_push_child_unit then
		extension:local_push_child_unit(unit_id, mass, pow, vec3_a, vec3_b)
	else
		Application:error("[UnitNetworkHandler] run_local_push_child_unit() - no \"local_push_child_unit\" function in extension \"" .. parent_extension_name .. "\" for unit:", parent_unit)
	end
end

function UnitNetworkHandler:sync_special_character_material(character_unit, material_name)
	if not alive(character_unit) then
		return
	end

	local mtr_ids = Idstring(material_name)

	if DB:has(IDS_MATERIAL_CONFIG, mtr_ids) then
		character_unit:set_material_config(mtr_ids, true)

		if character_unit:armor_skin() then
			character_unit:armor_skin():_apply_cosmetics()
		end
	end
end

function UnitNetworkHandler:sync_enemy_buff(enemy_unit, buff_category, buff_total, sender)
	if not alive(enemy_unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	enemy_unit:base():_sync_buff_total(buff_category, buff_total)
end

function UnitNetworkHandler:sync_tear_gas_grenade_properties(grenade, diameter, damage, duration, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local base_ext = alive(grenade) and grenade:base()

	if base_ext and base_ext.set_properties then
		base_ext:set_properties({
			radius = diameter * 0.01 * 0.5 * 100,
			damage = damage * 0.01,
			duration = duration * 0.1
		})
	end
end

function UnitNetworkHandler:sync_tear_gas_grenade_detonate(grenade, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local base_ext = alive(grenade) and grenade:base()

	if base_ext and base_ext.detonate then
		base_ext:detonate()
	end
end

function UnitNetworkHandler:sync_spawn_smoke_screen(unit, dodge_bonus)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(unit) then
		return
	end

	managers.player:_sync_activate_smoke_screen(unit, dodge_bonus)
end

function UnitNetworkHandler:sync_melee_start(unit, hand, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		return
	end

	if unit:movement() then
		unit:movement():sync_melee_start(hand)
	end
end

function UnitNetworkHandler:sync_melee_stop(unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		return
	end

	if unit:movement() then
		unit:movement():sync_melee_stop()
	end
end

function UnitNetworkHandler:sync_melee_discharge(unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		return
	end

	if unit:movement() then
		unit:movement():sync_melee_discharge()
	end
end

function UnitNetworkHandler:sync_interaction_anim(unit, is_start, tweak_data, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		return
	end

	if unit:movement() then
		if is_start then
			unit:movement():sync_interaction_anim_start(tweak_data)
		else
			unit:movement():sync_interaction_anim_end()
		end
	end
end

function UnitNetworkHandler:sync_shotgun_push(unit, hit_pos, dir, distance, attacker, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) or not hit_pos or not dir or not distance then
		Application:warn("[UnitNetworkHandler:sync_shotgun_push] Lacks requires params", unit, hit_pos, dir, distance)

		return
	end

	if not alive(attacker) then
		attacker = nil
	end

	managers.game_play_central:_do_shotgun_push(unit, hit_pos, dir, distance, attacker, sender)
end

function UnitNetworkHandler:sync_carry_set_position_and_throw(unit, destination, direction, force, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(unit) then
		return
	end

	unit:carry_data():set_position_and_throw(destination, direction, force)
end

function UnitNetworkHandler:action_teleport(unit, position, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if alive(unit) and unit:movement() and unit:movement().sync_action_teleport then
		unit:movement():sync_action_teleport(position)
	end
end

function UnitNetworkHandler:sync_tag_team(tagged, owner, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if not alive(tagged) or not alive(owner) then
		return
	end

	managers.player:sync_tag_team(tagged, owner)
end

function UnitNetworkHandler:end_tag_team(tagged, owner, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	managers.player:end_tag_team(tagged, owner)
end

function UnitNetworkHandler:sync_delayed_damage_hud(delayed_damage, sender)
	local peer = self._verify_sender(sender)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local teammate_panel = managers.hud:get_teammate_panel_by_peer(peer)

	if teammate_panel then
		teammate_panel:set_delayed_damage(delayed_damage)
	end
end

function UnitNetworkHandler:sync_damage_absorption_hud(absorption_amount, sender)
	local peer = self._verify_sender(sender)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local teammate_panel = managers.hud:get_teammate_panel_by_peer(peer)

	if teammate_panel then
		teammate_panel:set_absorb_active(absorption_amount)
	end
end

function UnitNetworkHandler:sync_request_player_turret_action(action, turret_unit, sender)
	print("sync_request_player_turret_action", action, turret_unit, sender)

	local peer = self._verify_sender(sender)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer_id = peer:id()
	local player_unit = managers.criminals:character_unit_by_peer_id(peer_id)

	if not alive(turret_unit) or not self._verify_character(player_unit) then
		return
	end

	managers.player:server_player_turret_action(action, turret_unit, peer_id, player_unit)
end

function UnitNetworkHandler:sync_player_turret_action(action, turret_unit, peer_id, sender)
	print("sync_player_turret_action", action, turret_unit, peer_id, sender)

	local sender_peer = self._verify_sender(sender)

	if not sender_peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	if not alive(turret_unit) then
		return
	end

	local player_unit = managers.criminals:character_unit_by_peer_id(peer_id)

	if action == PlayerTurretBase.INTERACT_ENTER then
		if sender_peer:is_host() then
			managers.player:sync_enter_player_turret(turret_unit, peer_id, player_unit)
		end
	elseif action == PlayerTurretBase.INTERACT_EXIT then
		local local_peer_id = managers.network:session():local_peer():id()

		if (sender_peer:is_host() or sender_peer:id() == peer_id) and local_peer_id ~= peer_id then
			managers.player:sync_exit_player_turret(peer_id, player_unit)
		end
	end
end

function UnitNetworkHandler:sync_husk_player_turret(turret_unit, sender)
	local peer = self._verify_sender(sender)

	if not peer or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer_id = peer:id()
	local player_unit = managers.criminals:character_unit_by_peer_id(peer_id)

	if not alive(turret_unit) or not self._verify_character(player_unit) then
		return
	end

	managers.player:set_synced_player_turret(peer, turret_unit)
end

function UnitNetworkHandler:shot_player_turret(turret_unit, impact, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender) then
		return
	end

	if alive(turret_unit) and turret_unit:base() and turret_unit:base().fire_blank then
		turret_unit:base():fire_blank(impact)
	end
end

function UnitNetworkHandler:sync_change_char_tweak(unit, new_tweak_name, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(unit, sender_rpc) then
		return
	end

	local base_ext = unit:base()

	if base_ext and base_ext.change_char_tweak then
		base_ext:change_char_tweak(new_tweak_name)
	end
end

function UnitNetworkHandler:sync_shield_unit_link(parent_unit, shield_unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not alive(shield_unit) or not self._verify_character_and_sender(parent_unit, sender_rpc) then
		return
	end

	local inv_ext = parent_unit:inventory()

	if inv_ext and inv_ext.from_server_link_shield then
		inv_ext:from_server_link_shield(shield_unit)
	end
end

function UnitNetworkHandler:request_shield_unit_link(parent_unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_character_and_sender(parent_unit, sender_rpc) then
		return
	end

	local inv_ext = parent_unit:inventory()
	local shield_unit = inv_ext and inv_ext:shield_unit()

	if shield_unit and shield_unit:id() ~= -1 then
		sender_rpc:sync_shield_unit_link(shield_unit, parent_unit)
	end
end

function UnitNetworkHandler:sync_shield_flash_start(shield_unit, event_idx, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local base_ext = alive(shield_unit) and shield_unit:base()

	if base_ext and base_ext.sync_flash_start then
		base_ext:sync_flash_start(event_idx)
	end
end

function UnitNetworkHandler:sync_shield_flash_counter_stun(shield_unit, attacker_unit, hit_pos, hit_normal, event_idx, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local base_ext = alive(shield_unit) and shield_unit:base()

	if base_ext and base_ext.sync_flash_counter_stun then
		attacker_unit = alive(attacker_unit) and attacker_unit or nil

		base_ext:sync_flash_counter_stun(attacker_unit, hit_pos, hit_normal, event_idx)
	end
end

function UnitNetworkHandler:sync_feed_piggybank(bag_unit, reached_next_level, last_carried_player, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	local mutator

	if managers.mutators:is_mutator_active(MutatorPiggyBank) then
		mutator = managers.mutators:get_mutator(MutatorPiggyBank)
	elseif managers.mutators:is_mutator_active(MutatorPiggyRevenge) then
		mutator = managers.mutators:get_mutator(MutatorPiggyRevenge)
	end

	if mutator then
		mutator:sync_feed_piggybank(bag_unit, reached_next_level, last_carried_player)
	end
end

function UnitNetworkHandler:sync_piggybank_dialog(sync_index, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	local mutator

	if managers.mutators:is_mutator_active(MutatorPiggyBank) then
		mutator = managers.mutators:get_mutator(MutatorPiggyBank)
	elseif managers.mutators:is_mutator_active(MutatorPiggyRevenge) then
		mutator = managers.mutators:get_mutator(MutatorPiggyRevenge)
	end

	if mutator then
		mutator:sync_piggybank_dialog(sync_index)
	end
end

function UnitNetworkHandler:sync_explode_piggybank(sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	local mutator

	if managers.mutators:is_mutator_active(MutatorPiggyBank) then
		mutator = managers.mutators:get_mutator(MutatorPiggyBank)
	elseif managers.mutators:is_mutator_active(MutatorPiggyRevenge) then
		mutator = managers.mutators:get_mutator(MutatorPiggyRevenge)
	end

	if mutator then
		mutator:sync_explode_piggybank()
	end
end

function UnitNetworkHandler:carry_interact_start(bag_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	if alive(bag_unit) and bag_unit:carry_data() then
		bag_unit:carry_data():set_expire_paused(true)
	end
end

function UnitNetworkHandler:carry_interact_interupt(bag_unit, sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return
	end

	if alive(bag_unit) and bag_unit:carry_data() then
		bag_unit:carry_data():set_expire_paused(false)
	end
end

function UnitNetworkHandler:_quick_verification(sender)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return false
	end

	local peer = self._verify_sender(sender)

	if not peer then
		return false
	end

	return true
end

function UnitNetworkHandler:sync_tree_interacted(blue_buff, green_buff, yellow_buff, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator = managers.mutators:get_mutator(MutatorCG22)

	if mutator then
		mutator:sync_tree_interacted(blue_buff, green_buff, yellow_buff)
	end
end

function UnitNetworkHandler:sync_spawn_present(tree_unit, sequence, carry_id, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator = managers.mutators:get_mutator(MutatorCG22)

	if mutator then
		mutator:sync_spawn_present(tree_unit, sequence, carry_id)
	end
end

function UnitNetworkHandler:sync_present_sledded(sled_unit, bag_carry_int, last_carried_player, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator = managers.mutators:get_mutator(MutatorCG22)

	if mutator then
		mutator:sync_present_sledded(sled_unit, bag_carry_int, last_carried_player)
	end
end

function UnitNetworkHandler:sync_present_shredded(shredder_unit, bag_carry_int, next_buff_index, last_carried_player, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator = managers.mutators:get_mutator(MutatorCG22)

	if mutator then
		mutator:sync_present_shredded(shredder_unit, bag_carry_int, next_buff_index, last_carried_player)
	end
end

function UnitNetworkHandler:sync_gain_buff(buff_string, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator

	if managers.mutators:is_mutator_active(MutatorCG22) then
		mutator = managers.mutators:get_mutator(MutatorCG22)
	elseif managers.mutators:is_mutator_active(MutatorPiggyRevenge) then
		mutator = managers.mutators:get_mutator(MutatorPiggyRevenge)
	end

	if mutator then
		mutator:activate_buff(buff_string, false)
	end
end

function UnitNetworkHandler:sync_santa_anim(unit, anim_id, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator = managers.mutators:get_mutator(MutatorCG22)

	if mutator then
		mutator:sync_santa_anim(unit, anim_id)
	end
end

function UnitNetworkHandler:sync_on_snowman_spawned(sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator

	if managers.mutators:is_mutator_active(MutatorCG22) then
		mutator = managers.mutators:get_mutator(MutatorCG22)
	elseif managers.mutators:is_mutator_active(MutatorPiggyRevenge) then
		mutator = managers.mutators:get_mutator(MutatorPiggyRevenge)
	end

	if mutator then
		mutator:sync_on_snowman_spawned()
	end
end

function UnitNetworkHandler:sync_cg22_dialog(dialog_id, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator = managers.mutators:get_mutator(MutatorCG22)

	if mutator then
		mutator:announcer_say(dialog_id)
	end
end

function UnitNetworkHandler:sync_cg22_spawned_units(tree_unit, sled_unit, shredder_unit, santa_unit, sender)
	if not self:_quick_verification(sender) then
		return
	end

	local mutator = managers.mutators:get_mutator(MutatorCG22)

	if mutator then
		mutator:client_sync_spawned_units(tree_unit, sled_unit, shredder_unit, santa_unit)
	end
end

function UnitNetworkHandler:sync_projectile_special_collision(attacker_unit, weapon_unit, selection_idx, hit_unit, hit_body, impact_pos, impact_dir, impact_normal, sender)
	if not self._verify_character_and_sender(attacker_unit, sender) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	attacker_unit = alive(attacker_unit) and attacker_unit or nil
	weapon_unit = alive(weapon_unit) and weapon_unit or nil

	local inv_ext

	if not weapon_unit and attacker_unit and selection_idx ~= 0 then
		inv_ext = attacker_unit:inventory()

		if inv_ext and inv_ext.unit_by_selection then
			weapon_unit = inv_ext:unit_by_selection(selection_idx)
			weapon_unit = alive(weapon_unit) and weapon_unit or nil
		end
	end

	if not weapon_unit or not weapon_unit:base() then
		return
	end

	local ammo_data = weapon_unit:base():ammo_data()

	if not ammo_data or not ammo_data.launcher_grenade then
		return
	end

	local projectile_tweak = tweak_data.projectiles[ammo_data.launcher_grenade]

	if not projectile_tweak or not projectile_tweak.bullet_class then
		return
	end

	local bullet_class = CoreSerialize.string_to_classtable(projectile_tweak.bullet_class)

	if not bullet_class or not bullet_class.sync_on_collision then
		return
	end

	local col_ray = {
		unit = hit_unit,
		body = hit_body or hit_unit:body(0),
		position = impact_pos,
		ray = impact_dir,
		normal = impact_normal
	}

	bullet_class.sync_on_collision(col_ray, weapon_unit, attacker_unit)
end

function UnitNetworkHandler:request_place_spy_camera(positon, normal, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local peer = self._verify_sender(sender_rpc)

	if not peer then
		return
	end

	local peer_id = peer:id()

	if not managers.player:verify_equipment(peer_id, "spy_camera") then
		return
	end

	local owner_unit = peer:unit()

	if not alive(owner_unit) or owner_unit:id() == -1 then
		sender_rpc:from_server_spy_camera_place_result_failed()

		return
	end

	local rotation = Rotation(normal, math.UP)
	local camera_unit = SpyCameraBase.spawn(positon, rotation, owner_unit, peer_id)

	if not alive(camera_unit) then
		sender_rpc:from_server_spy_camera_place_result_failed()

		return
	end

	local base_ext = camera_unit:base()

	base_ext:set_server_information(peer_id)
	base_ext:link_attachment()
	sender_rpc:from_server_spy_camera_place_result(camera_unit)
end

function UnitNetworkHandler:from_server_spy_camera_place_result(camera_unit, sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	camera_unit = alive(camera_unit) and camera_unit or nil

	local player_unit = managers.player:player_unit()

	if player_unit then
		player_unit:equipment():from_server_spy_camera_placement_result(camera_unit and true or false)
	end

	if not alive(camera_unit) then
		return
	end

	local base_ext = camera_unit:base()

	if base_ext and base_ext.set_owner then
		camera_unit:base():set_owner(player_unit)
	end
end

function UnitNetworkHandler:from_server_spy_camera_place_result_failed(sender_rpc)
	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not self._verify_sender(sender_rpc) then
		return
	end

	local player_unit = managers.player:player_unit()

	if player_unit then
		player_unit:equipment():from_server_spy_camera_placement_result(false)
	end
end

function UnitNetworkHandler:sync_spy_camera_interaction(unit, access_unit, owner_id)
	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) then
		return
	end

	local base_ext = unit:base()

	if base_ext and base_ext.interaction_setup then
		unit:base():interaction_setup(access_unit, owner_id)
	end
end

function UnitNetworkHandler:picked_up_spy_camera(unit, rpc)
	local peer = self._verify_sender(rpc)

	if not alive(unit) or not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	local base_ext = unit:base()

	if base_ext and base_ext.remove then
		managers.network:session():send_to_peer(peer, "picked_up_spy_camera_response", unit:id())
		unit:base():remove()
	end
end

function UnitNetworkHandler:picked_up_spy_camera_response(camera_uid, rpc)
	local peer = self._verify_sender(rpc)

	if not self._verify_gamestate(self._gamestate_filter.any_ingame) or not peer then
		return
	end

	SpyCameraBase.on_picked_up(camera_uid)
end
