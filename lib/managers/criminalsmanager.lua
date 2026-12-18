CriminalsManager = CriminalsManager or class()
CriminalsManager.MAX_NR_TEAM_AI = 3
CriminalsManager.MAX_NR_CRIMINALS = 4
CriminalsManager.EVENTS = {
	"on_criminal_added",
	"on_criminal_removed"
}

local mvec1 = Vector3()
local mvec2 = Vector3()
local mrot1 = Rotation()
local mrot2 = Rotation()

function CriminalsManager:init()
	self._listener_holder = EventListenerHolder:new()

	self:_create_characters()

	self._loadout_map = {}
	self._loadout_slots = {}

	for i = 1, CriminalsManager.MAX_NR_TEAM_AI do
		self._loadout_slots[i] = {}
	end
end

function CriminalsManager:_create_characters()
	self._characters = {}

	for _, character in ipairs(tweak_data.criminals.characters) do
		local static_data = deep_clone(character.static_data)
		local character_data = {
			peer_id = 0,
			taken = false,
			name = character.name,
			static_data = static_data,
			data = {},
			visual_state = {}
		}

		table.insert(self._characters, character_data)
	end
end

function CriminalsManager:event_listener()
	self._listener_holder = self._listener_holder or EventListenerHolder:new()

	return self._listener_holder
end

function CriminalsManager:add_listener(key, events, clbk)
	self:event_listener():add(key, events, clbk)
end

function CriminalsManager:remove_listener(key)
	self:event_listener():remove(key)
end

function CriminalsManager.convert_old_to_new_character_workname(workname)
	local t = {
		american = "hoxton",
		german = "wolf",
		russian = "dallas",
		spanish = "chains"
	}

	return t[workname] or workname
end

function CriminalsManager.convert_new_to_old_character_workname(workname)
	local t = {
		chains = "spanish",
		dallas = "russian",
		hoxton = "american",
		wolf = "german"
	}

	return t[workname] or workname
end

function CriminalsManager.character_names()
	return tweak_data.criminals.character_names
end

function CriminalsManager.get_num_characters()
	return #tweak_data.criminals.character_names
end

function CriminalsManager.character_workname_by_peer_id(peer_id)
	return CriminalsManager.character_names()[peer_id]
end

function CriminalsManager:on_simulation_ended()
	for id, data in pairs(self._characters) do
		self:_remove(id)
	end

	self._listener_holder = EventListenerHolder:new()
end

function CriminalsManager:local_character_name()
	return self._local_character
end

function CriminalsManager:characters()
	return self._characters
end

function CriminalsManager:get_any_unit()
	for id, data in pairs(self._characters) do
		if data.taken and alive(data.unit) and data.unit:id() ~= -1 then
			return data.unit
		end
	end
end

function CriminalsManager:get_valid_player_spawn_pos_rot(peer_id)
	local local_peer = managers.network:get_local_peer_safe()
	local server_unit = local_peer and local_peer:unit()
	local res = alive(server_unit) and self:_get_unit_pos_rot(server_unit)

	if res then
		return res
	end

	local groupai_state = managers.groupai:state()

	for u_key, u_data in pairs(groupai_state:all_player_criminals()) do
		res = alive(u_data.unit) and self:_get_unit_pos_rot(u_data.unit)

		if res then
			return res
		end
	end

	if self._last_valid_player_spawn_pos_rot then
		return self._last_valid_player_spawn_pos_rot
	end

	for u_key, u_data in pairs(groupai_state:all_AI_criminals()) do
		res = alive(u_data.unit) and self:_get_unit_pos_rot(u_data.unit)

		if res then
			return self:_get_unit_pos_rot(u_data.unit)
		end
	end

	return nil
end

function CriminalsManager:_get_unit_pos_rot(unit)
	local mov_ext = unit:movement()

	if mov_ext and mov_ext.zipline_unit then
		local zipline_unit = mov_ext:zipline_unit()

		if alive(zipline_unit) then
			mov_ext = nil
			unit = zipline_unit
		end
	end

	if mov_ext and mov_ext.current_state_name then
		local state = mov_ext:current_state_name()

		if state == "jerry1" or state == "jerry2" then
			return nil
		end
	end

	local camera_ext = unit:camera()
	local pos = mov_ext and mvector3.copy(mov_ext:m_pos()) or unit:position()
	local rot = camera_ext and camera_ext:rotation() or unit:rotation()

	rot = Rotation(rot:yaw(), 0, 0)

	return {
		pos,
		rot
	}
end

function CriminalsManager:on_last_valid_player_spawn_point_updated(unit)
	local res = self:_get_unit_pos_rot(unit)

	self._last_valid_player_spawn_pos_rot = res or self._last_valid_player_spawn_pos_rot
end

function CriminalsManager:_remove(id)
	local char_data = self._characters[id]

	if char_data.name == self._local_character then
		self._local_character = nil
	end

	if char_data.unit then
		managers.hud:remove_mugshot_by_character_name(char_data.name)

		if not char_data.data.ai and alive(char_data.unit) then
			self:on_last_valid_player_spawn_point_updated(char_data.unit)
		end

		if managers.game_play_central then
			managers.game_play_central:remove_decal_unit_redirect(char_data.unit)
		end
	else
		managers.hud:remove_teammate_panel_by_name_id(char_data.name)
	end

	if not char_data.data.ai then
		managers.trade:on_player_criminal_removed(char_data.name)
	end

	if char_data.safe_loaded_assets then
		local ids_unit = IDS_UNIT

		for type, asset_ids in pairs(char_data.safe_loaded_assets) do
			managers.dyn_resource:unload(ids_unit, asset_ids, managers.dyn_resource.DYN_RESOURCES_PACKAGE, false)
		end
	end

	char_data.taken = false
	char_data.unit = nil
	char_data.peer_id = 0
	char_data.data = {}
	char_data.safe_loaded_assets = nil

	self:event_listener():call("on_criminal_removed", char_data)

	if Network:is_server() then
		call_on_next_update(callback(self, self, "_reassign_loadouts"), "CriminalsManager:_reassign_loadouts")
	end
end

function CriminalsManager:add_character(name, unit, peer_id, ai, ai_loadout)
	print("[CriminalsManager:add_character]", name, unit, peer_id, ai)

	local character = self:character_by_name(name)

	if character then
		if character.taken then
			Application:error("[CriminalsManager:set_character] Error: Trying to take a unit slot that has already been taken!")
			Application:stack_dump()
			Application:error("[CriminalsManager:set_character] -----")
			self:remove_character_by_name(name)
		end

		character.taken = true
		character.unit = unit
		character.peer_id = peer_id
		character.data.ai = ai or false

		if ai_loadout then
			unit:base():set_loadout(ai_loadout)
		end

		character.data.mask_id = managers.blackmarket:get_real_mask_id(ai_loadout and ai_loadout.mask or character.static_data.ai_mask_id, nil, name)

		if Network:is_server() and ai_loadout then
			local crafted = managers.blackmarket:get_crafted_category_slot("masks", ai_loadout and ai_loadout.mask_slot)

			character.data.mask_blueprint = crafted and crafted.blueprint
		end

		character.data.mask_blueprint = character.data.mask_blueprint or ai_loadout and ai_loadout.mask_blueprint
		character.data.mask_obj = managers.blackmarket:mask_unit_name_by_mask_id(character.data.mask_id, nil, name)

		if not ai and unit then
			local mask_id = managers.network:session():peer(peer_id):mask_id()

			character.data.mask_obj = managers.blackmarket:mask_unit_name_by_mask_id(mask_id, peer_id)
			character.data.mask_id = managers.blackmarket:get_real_mask_id(mask_id, peer_id)
			character.data.mask_blueprint = managers.network:session():peer(peer_id):mask_blueprint()
		end

		managers.hud:remove_mugshot_by_character_name(name)

		if unit then
			character.data.mugshot_id = managers.hud:add_mugshot_by_unit(unit)

			if unit:base().is_local_player then
				self._local_character = name

				managers.hud:reset_player_hpbar()
			end

			unit:sound():set_voice(character.static_data.voice)
		else
			character.data.mugshot_id = managers.hud:add_mugshot_without_unit(name, ai, peer_id, ai and managers.localization:text("menu_" .. name) or managers.network:session():peer(peer_id):name())
		end
	end

	self:event_listener():call("on_criminal_added", name, unit, peer_id, ai)
	managers.sync:send_all_synced_units_to(peer_id)
end

function CriminalsManager:safe_load_asset(character, asset_name, type)
	local ids_unit = IDS_UNIT
	local asset_ids = Idstring(asset_name)

	managers.dyn_resource:load(ids_unit, asset_ids, managers.dyn_resource.DYN_RESOURCES_PACKAGE, nil)

	character.safe_loaded_assets = character.safe_loaded_assets or {}

	local old_asset_ids = character.safe_loaded_assets[type]

	if old_asset_ids then
		managers.dyn_resource:unload(ids_unit, old_asset_ids, managers.dyn_resource.DYN_RESOURCES_PACKAGE, false)
	end

	character.safe_loaded_assets[type] = asset_ids
end

function CriminalsManager:update_character_visual_state(character_name, visual_state)
	local character = self:character_by_name(character_name)

	if not character or not character.taken or not alive(character.unit) then
		return
	end

	visual_state = visual_state or {}

	local unit = character.unit
	local is_local_peer = visual_state.is_local_peer or character.visual_state.is_local_peer or false
	local visual_seed = visual_state.visual_seed or character.visual_state.visual_seed or CriminalsManager.get_new_visual_seed()
	local mask_id = visual_state.mask_id or character.visual_state.mask_id
	local armor_id = visual_state.armor_id or character.visual_state.armor_id or "level_1"
	local armor_skin = visual_state.armor_skin or character.visual_state.armor_skin or "none"
	local deployable_id = false

	if not is_local_peer then
		if visual_state.deployable_id ~= nil then
			deployable_id = visual_state.deployable_id
		elseif character.visual_state.deployable_id then
			deployable_id = character.visual_state.deployable_id
		end
	end

	local player_style = self:active_player_style() or managers.blackmarket:get_default_player_style()
	local suit_variation
	local user_player_style = visual_state.player_style or character.visual_state.player_style or managers.blackmarket:get_default_player_style()

	if not self:is_active_player_style_locked() and user_player_style ~= managers.blackmarket:get_default_player_style() then
		player_style = user_player_style
		suit_variation = visual_state.suit_variation or character.visual_state.suit_variation or "default"
	end

	local glove_id = visual_state.glove_id or character.visual_state.glove_id or managers.blackmarket:get_default_glove_id()
	local character_visual_state = {
		is_local_peer = is_local_peer,
		visual_seed = visual_seed,
		player_style = player_style,
		suit_variation = suit_variation,
		glove_id = glove_id,
		mask_id = mask_id,
		armor_id = armor_id,
		armor_skin = armor_skin,
		deployable_id = deployable_id
	}

	local function get_value_string(value)
		return is_local_peer and tostring(value) or "third_" .. tostring(value)
	end

	if player_style then
		local unit_name = tweak_data.blackmarket:get_player_style_value(player_style, character_name, get_value_string("unit"))

		if unit_name then
			self:safe_load_asset(character, unit_name, "player_style")
		end
	end

	if glove_id then
		local unit_name = tweak_data.blackmarket:get_glove_value(glove_id, character_name, "unit", player_style, suit_variation)

		if unit_name then
			self:safe_load_asset(character, unit_name, "glove_id")
		end
	end

	if deployable_id and not is_local_peer then
		local deployable_tweak_data = tweak_data.equipments[deployable_id]
		local style_name = deployable_tweak_data.visual_style

		if style_name then
			local unit_name = tweak_data.blackmarket:get_player_style_value(style_name, character_name, get_value_string("unit"))

			if unit_name then
				self:safe_load_asset(character, unit_name, "deployable_id")
			end
		end
	end

	CriminalsManager.set_character_visual_state(unit, character_name, character_visual_state)

	character.visual_state = {
		is_local_peer = is_local_peer,
		visual_seed = visual_seed,
		player_style = user_player_style,
		suit_variation = suit_variation,
		glove_id = glove_id,
		mask_id = mask_id,
		armor_id = armor_id,
		armor_skin = armor_skin,
		deployable_id = deployable_id
	}
end

CriminalsManager.visual_mesh_damage_taken_events_list = {
	"hurt",
	"none"
}

function CriminalsManager.chk_camera_unit(unit)
	local camera = unit:camera()

	if camera then
		local camera_unit = camera:camera_unit()

		if alive(camera_unit) and camera_unit:damage() then
			unit = camera_unit
		end
	end

	return unit
end

function CriminalsManager.set_character_visual_state(unit, character_name, visual_state)
	print("[CriminalsManager.set_character_visual_state]", unit, character_name, inspect(visual_state))

	if not alive(unit) then
		return
	end

	local is_local_peer = visual_state.is_local_peer
	local visual_seed = visual_state.visual_seed
	local player_style = visual_state.player_style
	local suit_variation = visual_state.suit_variation
	local glove_id = visual_state.glove_id
	local mask_id = visual_state.mask_id
	local armor_id = visual_state.armor_id
	local armor_skin = visual_state.armor_skin
	local deployable_id = visual_state.deployable_id

	if _G.IS_VR and unit:camera() then
		return
	end

	local character_unit = unit

	unit = CriminalsManager.chk_camera_unit(unit)

	local unit_damage = unit:damage()

	if not unit_damage then
		return
	end

	local blackmarket_manager = managers.blackmarket
	local blackmarket_tweak_data = tweak_data.blackmarket
	local inv_ext = unit:inventory()

	if inv_ext and inv_ext.mask_visibility and not inv_ext:mask_visibility() then
		mask_id = nil
	end

	local function run_sequence_safe(sequence, sequence_unit)
		if not sequence then
			return
		end

		local sequence_unit_damage = (sequence_unit or unit):damage()

		if sequence_unit_damage and sequence_unit_damage:has_sequence(sequence) then
			sequence_unit_damage:run_sequence_simple(sequence)
		else
			Application:error("[set_character_visual_state] Missing sequence:", sequence, "Character:", character_name, "Unit: ", unit:name())
		end
	end

	local function get_value_string(value)
		return is_local_peer and tostring(value) or "third_" .. tostring(value)
	end

	local spawn_manager = unit:spawn_manager()
	local time_seed = math.random(os.time())

	math.randomseed(visual_seed)
	math.random()
	math.random()
	math.random()

	local material = blackmarket_manager:character_material_by_character_name(character_name)
	local material_config = material and (is_local_peer and material.fps or material.npc)

	if not is_local_peer and material_config and armor_skin ~= "none" then
		material_config = material_config .. "_cc"
	end

	if material_config then
		unit_damage:set_variable("var_material_config", material_config)
	end

	local body_replacement = blackmarket_tweak_data:get_player_style_value(player_style, character_name, get_value_string("body_replacement")) or {}

	unit_damage:set_variable("var_head_replace", body_replacement.head and 1 or 0)
	unit_damage:set_variable("var_body_replace", body_replacement.body and 1 or 0)

	local gloves_unit_name = blackmarket_tweak_data:get_glove_value(glove_id, character_name, "unit", player_style, suit_variation)
	local replace_character_hands = not not gloves_unit_name or gloves_unit_name == false and body_replacement.hands

	unit_damage:set_variable("var_hands_replace", replace_character_hands and 1 or 0)
	unit_damage:set_variable("var_arms_replace", body_replacement.arms and 1 or 0)
	unit_damage:set_variable("var_vest_replace", body_replacement.vest and 1 or 0)
	unit_damage:set_variable("var_armor_replace", body_replacement.armor and 1 or 0)

	local material_sequence = blackmarket_manager:character_sequence_by_character_name(character_name)

	run_sequence_safe(material_sequence)

	if not is_local_peer then
		local armor_tweak = blackmarket_tweak_data.armors[armor_id]
		local armor_sequence = armor_tweak and armor_tweak.sequence

		run_sequence_safe(armor_sequence)
	end

	local mask_data = blackmarket_tweak_data.masks[mask_id]

	if not is_local_peer and mask_data then
		if mask_data.skip_mask_on_sequence then
			local mask_off_sequence = blackmarket_manager:character_mask_off_sequence_by_character_name(character_name)

			run_sequence_safe(mask_off_sequence)
		else
			local mask_on_sequence = blackmarket_manager:character_mask_on_sequence_by_character_name(character_name)

			run_sequence_safe(mask_on_sequence)
		end

		if mask_data.use_face_mask_on_sequence then
			local face_mask_on_sequence = blackmarket_manager:character_face_mask_on_sequence_by_character_name(character_name)

			run_sequence_safe(face_mask_on_sequence)
		else
			local face_mask_off_sequence = blackmarket_manager:character_face_mask_off_sequence_by_character_name(character_name)

			run_sequence_safe(face_mask_off_sequence)
		end
	end

	local sequence_value_str = get_value_string("sequence")

	if spawn_manager then
		spawn_manager:remove_unit("char_mesh")

		local character_char_dmg_ext = character_unit:character_damage()

		if character_char_dmg_ext then
			character_char_dmg_ext:remove_listener("visual_mesh")
		end

		local unit_name = blackmarket_tweak_data:get_player_style_value(player_style, character_name, get_value_string("unit"))
		local char_mesh_unit

		if unit_name then
			spawn_manager:spawn_and_link_unit("_char_joint_names", "char_mesh", unit_name, true)

			char_mesh_unit = spawn_manager:get_unit("char_mesh")
		end

		if alive(char_mesh_unit) then
			char_mesh_unit:unit_data().original_material_config = char_mesh_unit:material_config()

			local unit_sequence = blackmarket_tweak_data:get_suit_variation_value(player_style, suit_variation, character_name, sequence_value_str)

			if unit_sequence then
				run_sequence_safe(unit_sequence, char_mesh_unit)
			else
				unit_sequence = blackmarket_tweak_data:get_player_style_value(player_style, character_name, sequence_value_str)

				run_sequence_safe(unit_sequence, char_mesh_unit)
			end

			local variation_material_config = blackmarket_tweak_data:get_suit_variation_value(player_style, suit_variation, character_name, get_value_string("material"))
			local wanted_config_ids = variation_material_config and Idstring(variation_material_config) or char_mesh_unit:unit_data().original_material_config

			if wanted_config_ids and char_mesh_unit:material_config() ~= wanted_config_ids then
				managers.dyn_resource:change_material_config(wanted_config_ids, char_mesh_unit, true)
			end

			local char_mesh_damage_ext = char_mesh_unit:damage()

			if char_mesh_damage_ext then
				if character_char_dmg_ext and char_mesh_damage_ext:has_sequence("on_damage_taken") then
					character_char_dmg_ext:add_listener("visual_mesh", CriminalsManager.visual_mesh_damage_taken_events_list, CriminalsManager.character_mesh_damage_clbk)
				end

				local base_ext = character_unit:base()

				if base_ext and base_ext.add_destroy_listener and char_mesh_damage_ext:has_sequence("on_destroyed") then
					base_ext:add_destroy_listener("visual_mesh", CriminalsManager.character_mesh_destroy_clbk)
				end
			end

			if managers.game_play_central then
				managers.game_play_central:remove_decal_unit_redirect(unit)

				if blackmarket_tweak_data:get_player_style_value(player_style, character_name, get_value_string("redirect_decals")) then
					managers.game_play_central:add_decal_unit_redirect(unit, char_mesh_unit)
				end
			end

			char_mesh_unit:set_enabled(unit:enabled())
		end

		spawn_manager:remove_unit("char_gloves")

		local char_gloves_unit

		if gloves_unit_name then
			spawn_manager:spawn_and_link_unit("_char_joint_names", "char_gloves", gloves_unit_name, true)

			char_gloves_unit = spawn_manager:get_unit("char_gloves")
		end

		if alive(char_gloves_unit) then
			if not is_local_peer then
				char_gloves_unit:unit_data().original_material_config = char_gloves_unit:material_config()

				local third_material_config = blackmarket_tweak_data:get_glove_value(glove_id, character_name, "third_material", player_style, suit_variation)
				local wanted_config_ids = third_material_config and Idstring(third_material_config) or char_gloves_unit:unit_data().original_material_config

				if wanted_config_ids and char_gloves_unit:material_config() ~= wanted_config_ids then
					managers.dyn_resource:change_material_config(wanted_config_ids, char_gloves_unit, true)
				end
			end

			local unit_sequence = blackmarket_tweak_data:get_glove_value(glove_id, character_name, "sequence", player_style, suit_variation)

			run_sequence_safe(unit_sequence, char_gloves_unit)
			char_gloves_unit:set_enabled(unit:enabled())
		end

		spawn_manager:remove_unit("char_glove_adapter")

		local adapter_tweak = blackmarket_tweak_data.glove_adapter

		if adapter_tweak.unit and not table.contains(adapter_tweak.player_style_exclude_list, player_style) then
			spawn_manager:spawn_and_link_unit("_char_joint_names", "char_glove_adapter", adapter_tweak.unit, true)

			local glove_adapter_unit = spawn_manager:get_unit("char_glove_adapter")

			if alive(glove_adapter_unit) then
				local new_character_name = CriminalsManager.convert_old_to_new_character_workname(character_name)

				run_sequence_safe(adapter_tweak.character_sequence[new_character_name], glove_adapter_unit)

				if not is_local_peer then
					glove_adapter_unit:unit_data().original_material_config = glove_adapter_unit:material_config()

					local third_material_config = adapter_tweak.third_material
					local wanted_config_ids = third_material_config and Idstring(third_material_config) or glove_adapter_unit:unit_data().original_material_config

					if wanted_config_ids and glove_adapter_unit:material_config() ~= wanted_config_ids then
						managers.dyn_resource:change_material_config(wanted_config_ids, glove_adapter_unit, true)
					end
				end
			end
		end
	end

	if not is_local_peer then
		local base_ext = unit:base()
		local old_deployable_id = base_ext.current_deployable_object

		if old_deployable_id then
			local deployable_tweak_data = tweak_data.equipments[old_deployable_id]
			local object_name = deployable_tweak_data.visual_object

			if object_name then
				unit:get_object(Idstring(object_name)):set_visibility(false)
			end
		end

		if spawn_manager then
			spawn_manager:remove_unit("deployable_mesh")
		end

		if deployable_id then
			local deployable_tweak_data = tweak_data.equipments[deployable_id]
			local object_name = deployable_tweak_data.visual_object

			if object_name then
				unit:get_object(Idstring(object_name)):set_visibility(true)
			end

			local style_name = deployable_tweak_data.visual_style

			if style_name and spawn_manager then
				local unit_name = blackmarket_tweak_data:get_player_style_value(style_name, character_name, get_value_string("unit"))
				local char_mesh_unit

				if unit_name then
					spawn_manager:spawn_and_link_unit("_char_joint_names", "deployable_mesh", unit_name, true)

					char_mesh_unit = spawn_manager:get_unit("deployable_mesh")
				end

				if alive(char_mesh_unit) then
					local unit_sequence = blackmarket_tweak_data:get_player_style_value(player_style, character_name, sequence_value_str)

					run_sequence_safe(unit_sequence, char_mesh_unit)
					char_mesh_unit:set_enabled(unit:enabled())
				end
			end
		end

		base_ext.current_deployable_object = deployable_id
	end

	local additional_ext = unit:armor_skin()

	if additional_ext and additional_ext.set_armor_id then
		additional_ext:set_armor_id(armor_id)
		additional_ext:set_cosmetics_data(armor_skin, true)
	end

	additional_ext = unit:interaction()

	if additional_ext then
		additional_ext:refresh_material()
	end

	additional_ext = unit:contour()

	if additional_ext then
		additional_ext:update_materials()
	end

	math.randomseed(time_seed)
	math.random()
	math.random()
	math.random()
end

function CriminalsManager.character_mesh_damage_clbk(character_unit, damage_info)
	if not damage_info or not alive(character_unit) then
		return
	end

	local unit = CriminalsManager.chk_camera_unit(character_unit)
	local spawn_manager_ext = unit:spawn_manager()
	local char_mesh = spawn_manager_ext and spawn_manager_ext:get_unit("char_mesh")

	if not alive(char_mesh) then
		return
	end

	local pos = mvec1
	local rot = mrot1

	mvector3.set(pos, damage_info.pos or character_unit:movement():m_head_pos())

	local dir = mvec2

	mvector3.set(dir, damage_info.attack_dir or math.X)
	mvector3.normalize(dir)
	mrotation.set_look_at(rot, dir, math.UP)

	rot = mrotation.copy(rot)

	local vel = mvec2

	mvector3.set_zero(vel)

	local normal = math.UP

	pos = mvector3.copy(damage_info.col_ray and damage_info.col_ray.position or pos)

	char_mesh:damage():run_sequence("on_damage_taken", damage_info.result.variant, damage_info.attacker_unit, nil, normal, pos, rot, 0, vel, nil)
end

function CriminalsManager.character_mesh_destroy_clbk(character_unit)
	if not alive(character_unit) then
		return
	end

	local unit = CriminalsManager.chk_camera_unit(character_unit)
	local spawn_manager_ext = unit:spawn_manager()
	local char_mesh = spawn_manager_ext and spawn_manager_ext:get_unit("char_mesh")
	local char_mesh_damage_ext = alive(char_mesh) and char_mesh:damage()

	if char_mesh_damage_ext then
		char_mesh_damage_ext:run_sequence("on_destroyed")
	end
end

function CriminalsManager.get_new_visual_seed()
	return math.random(0, 32767)
end

function CriminalsManager:update_visual_states()
	for _, character in ipairs(self:characters()) do
		if character.taken and alive(character.unit) then
			self:update_character_visual_state(character.name)
		end
	end
end

function CriminalsManager:set_active_player_style(player_style, sync)
	self._player_style = tweak_data.blackmarket.player_styles[player_style] and player_style or nil

	if self._player_style == "none" then
		self._player_style = nil
	end

	self:update_visual_states()

	if sync and Network:is_server() then
		-- Nothing
	end
end

function CriminalsManager:active_player_style()
	if self._player_style then
		return self._player_style
	end

	local current_level = managers.job and managers.job:current_level_id()

	if current_level then
		return tweak_data.levels[current_level] and tweak_data.levels[current_level].player_style or "none"
	end

	return "none"
end

function CriminalsManager:set_active_player_style_locked(locked, sync)
	self._player_style_locked = locked

	self:update_visual_states()

	if sync and Network:is_server() then
		-- Nothing
	end
end

function CriminalsManager:is_active_player_style_locked()
	if self._player_style_locked then
		return true
	end

	local current_level = managers.job and managers.job:current_level_id()

	if current_level then
		return tweak_data.levels[current_level] and tweak_data.levels[current_level].player_style_locked or false
	end

	return false
end

function CriminalsManager:set_unit(name, unit, ai_loadout)
	print("[CriminalsManager]:set_unit", name, unit)

	local character = self:character_by_name(name)

	if character then
		if not character.taken then
			Application:error("[CriminalsManager:set_character] Error: Trying to set a unit on a slot that has not been taken!")
			Application:stack_dump()

			return
		end

		character.unit = unit

		managers.hud:remove_mugshot_by_character_name(character.name)

		character.data.mugshot_id = managers.hud:add_mugshot_by_unit(unit)
		character.data.mask_id = managers.blackmarket:get_real_mask_id(ai_loadout and ai_loadout.mask or character.static_data.ai_mask_id, nil, name)

		if Network:is_server() and ai_loadout then
			local crafted = managers.blackmarket:get_crafted_category_slot("masks", ai_loadout and ai_loadout.mask_slot)

			character.data.mask_blueprint = crafted and crafted.blueprint
		end

		character.data.mask_blueprint = character.data.mask_blueprint or ai_loadout and ai_loadout.mask_blueprint
		character.data.mask_obj = managers.blackmarket:mask_unit_name_by_mask_id(character.data.mask_id, nil, name)

		if not character.data.ai then
			local peer = managers.network:session():peer(character.peer_id)
			local mask_id = peer:mask_id()

			character.data.mask_obj = managers.blackmarket:mask_unit_name_by_mask_id(mask_id, character.peer_id)
			character.data.mask_id = managers.blackmarket:get_real_mask_id(mask_id, character.peer_id)
			character.data.mask_blueprint = peer:mask_blueprint()
		end

		if unit:base().is_local_player then
			self._local_character = name

			managers.hud:reset_player_hpbar()
		end

		unit:sound():set_voice(character.static_data.voice)
	end

	if ai_loadout then
		local vis = unit:inventory()._mask_visibility

		unit:base():set_loadout(ai_loadout)
		unit:inventory():preload_mask()
		unit:inventory():set_mask_visibility(not vis)
		unit:inventory():set_mask_visibility(vis)

		if Network:is_server() then
			unit:movement():add_weapons()
		end
	end
end

function CriminalsManager:set_data(name)
	print("[CriminalsManager]:set_data", name)

	for id, data in pairs(self._characters) do
		if data.name == name then
			if not data.taken then
				return
			end

			if not data.data.ai then
				local mask_id = managers.network:session():peer(data.peer_id):mask_id()

				data.data.mask_obj = managers.blackmarket:mask_unit_name_by_mask_id(mask_id, data.peer_id)
				data.data.mask_id = managers.blackmarket:get_real_mask_id(mask_id, data.peer_id)
				data.data.mask_blueprint = managers.network:session():peer(data.peer_id):mask_blueprint()
			end

			break
		end
	end
end

function CriminalsManager:is_taken(name)
	for _, data in pairs(self._characters) do
		if name == data.name then
			return data.taken
		end
	end

	return false
end

function CriminalsManager:character_name_by_peer_id(peer_id)
	for _, data in pairs(self._characters) do
		if data.taken and peer_id == data.peer_id then
			return data.name
		end
	end
end

function CriminalsManager:character_color_id_by_peer_id(peer_id)
	local workname = self.character_workname_by_peer_id(peer_id)

	return self:character_color_id_by_name(workname)
end

function CriminalsManager:character_color_id_by_unit(unit)
	local search_key = unit:key()

	for id, data in pairs(self._characters) do
		if data.unit and data.taken and search_key == data.unit:key() then
			if data.data.ai then
				return #tweak_data.chat_colors
			end

			return data.peer_id
		end
	end
end

function CriminalsManager:character_color_id_by_name(name)
	for id, data in pairs(self._characters) do
		if name == data.name then
			return data.static_data.color_id
		end
	end
end

function CriminalsManager:character_by_name(name)
	local character_name = CriminalsManager.convert_new_to_old_character_workname(name)

	for _, character in pairs(self._characters) do
		if character_name == character.name then
			return character
		end
	end

	return false
end

function CriminalsManager:character_by_peer_id(peer_id)
	for _, character in pairs(self._characters) do
		if peer_id == character.peer_id then
			return character
		end
	end

	return false
end

function CriminalsManager:character_by_unit(unit)
	if type_name(unit) ~= "Unit" then
		return false
	end

	local search_key = unit:key()

	for _, character in pairs(self._characters) do
		if alive(character.unit) and character.unit:key() == search_key then
			return character
		end
	end

	return false
end

function CriminalsManager:has_character_by_name(name)
	local character_name = CriminalsManager.convert_new_to_old_character_workname(name)

	for _, character in pairs(self._characters) do
		if character_name == character.name then
			return true
		end
	end

	return false
end

function CriminalsManager:has_character_by_peer_id(peer_id)
	for _, character in pairs(self._characters) do
		if peer_id == character.peer_id then
			return true
		end
	end

	return false
end

function CriminalsManager:has_character_by_unit(unit)
	local search_key = unit and unit:key()

	for _, character in pairs(self._characters) do
		if alive(character.unit) and character.unit:key() == search_key then
			return true
		end
	end

	return false
end

function CriminalsManager:character_data_by_name(name)
	local character = self:character_by_name(name)

	if character and character.taken then
		return character.data
	end
end

function CriminalsManager:character_data_by_peer_id(peer_id)
	local character = self:character_by_peer_id(peer_id)

	if character and character.taken then
		return character.data
	end
end

function CriminalsManager:character_data_by_unit(unit)
	local character = self:character_by_unit(unit)

	if character and character.taken then
		return character.data
	end
end

function CriminalsManager:character_static_data_by_name(name)
	local character = self:character_by_name(name)

	if character then
		return character.static_data
	end
end

function CriminalsManager:character_unit_by_name(name)
	local character = self:character_by_name(name)

	if character and character.taken then
		return character.unit
	end
end

function CriminalsManager:character_unit_by_peer_id(peer_id)
	local character = self:character_by_peer_id(peer_id)

	if character and character.taken then
		return character.unit
	end
end

function CriminalsManager:character_taken_by_name(name)
	local character = self:character_by_name(name)

	if character then
		return character.taken
	end
end

function CriminalsManager:character_peer_id_by_name(name)
	local character = self:character_by_name(name)

	if character and character.taken then
		return character.peer_id
	end
end

function CriminalsManager:character_peer_id_by_unit(unit)
	local character = self:character_by_unit(unit)

	if character and character.taken then
		return character.peer_id
	end
end

function CriminalsManager:get_free_character_name()
	local preferred = managers.blackmarket:preferred_henchmen()

	for _, name in ipairs(preferred) do
		local data = table.find_value(self._characters, function(val)
			return val.name == name
		end)

		if data and not data.taken then
			print("chosen", name)

			return name
		end
	end

	local available = {}

	for id, data in pairs(self._characters) do
		local taken = data.taken
		local level_blocked = self:is_character_as_AI_level_blocked(data.name)
		local character_name = CriminalsManager.convert_old_to_new_character_workname(data.name)
		local character_table = tweak_data.blackmarket.characters[character_name] or tweak_data.blackmarket.characters.locked[character_name]
		local dlc_unlocked = not character_table or not character_table.dlc or managers.dlc:is_dlc_unlocked(character_table.dlc)

		if not taken and not level_blocked and dlc_unlocked then
			table.insert(available, data.name)
		end
	end

	if #available > 0 then
		return available[math.random(#available)]
	end
end

function CriminalsManager:get_num_player_criminals()
	local num = 0

	for id, data in pairs(self._characters) do
		if data.taken and not data.data.ai then
			num = num + 1
		end
	end

	return num
end

function CriminalsManager:on_peer_left(peer_id)
	for id, data in pairs(self._characters) do
		local char_dmg = alive(data.unit) and data.unit:character_damage()

		if char_dmg and char_dmg.get_paused_counter_name_by_peer then
			local counter_name = char_dmg:get_paused_counter_name_by_peer(peer_id)

			if counter_name then
				if counter_name == "downed" then
					char_dmg:unpause_downed_timer(peer_id)
				elseif counter_name == "arrested" then
					char_dmg:unpause_arrested_timer(peer_id)
				elseif counter_name == "bleed_out" then
					char_dmg:unpause_bleed_out(peer_id)
				else
					Application:stack_dump_error("Unknown counter name \"" .. tostring(counter_name) .. "\" by peer id " .. tostring(peer_id))
				end

				local interact_ext = data.unit:interaction()

				if interact_ext then
					interact_ext:set_waypoint_paused(false)
				end

				managers.network:session():send_to_peers_synched("interaction_set_waypoint_paused", data.unit, false)
			end
		end
	end
end

function CriminalsManager:remove_character_by_unit(unit)
	if type_name(unit) ~= "Unit" then
		return
	end

	local rem_u_key = unit:key()

	for id, data in pairs(self._characters) do
		if data.unit and data.taken and rem_u_key == data.unit:key() then
			self:_remove(id)

			return
		end
	end
end

function CriminalsManager:remove_character_by_peer_id(peer_id)
	for id, data in pairs(self._characters) do
		if data.taken and peer_id == data.peer_id then
			self:_remove(id)

			return
		end
	end
end

function CriminalsManager:remove_character_by_name(name)
	for id, data in pairs(self._characters) do
		if data.taken and name == data.name then
			self:_remove(id)

			return
		end
	end
end

function CriminalsManager:character_name_by_unit(unit)
	if type_name(unit) ~= "Unit" then
		return nil
	end

	local search_key = unit:key()

	for id, data in pairs(self._characters) do
		if data.unit and data.taken and search_key == data.unit:key() then
			return data.name
		end
	end
end

function CriminalsManager:character_name_by_panel_id(panel_id)
	for id, data in pairs(self._characters) do
		if data.taken and data.data.panel_id == panel_id then
			return data.name
		end
	end
end

function CriminalsManager:character_static_data_by_unit(unit)
	if type_name(unit) ~= "Unit" then
		return nil
	end

	local search_key = unit:key()

	for id, data in pairs(self._characters) do
		if data.unit and data.taken and search_key == data.unit:key() then
			return data.static_data
		end
	end
end

function CriminalsManager:nr_AI_criminals()
	local nr_AI_criminals = 0

	for i, char_data in pairs(self._characters) do
		if char_data.data.ai then
			nr_AI_criminals = nr_AI_criminals + 1
		end
	end

	return nr_AI_criminals
end

function CriminalsManager:nr_taken_criminals()
	local nr_taken_criminals = 0

	for i, char_data in pairs(self._characters) do
		if char_data.taken then
			nr_taken_criminals = nr_taken_criminals + 1
		end
	end

	return nr_taken_criminals
end

function CriminalsManager:is_character_as_AI_level_blocked(name)
	if not Global.game_settings.level_id then
		return false
	end

	local block_AIs = tweak_data.levels[Global.game_settings.level_id].block_AIs

	return block_AIs and block_AIs[name] or false
end

function CriminalsManager:get_team_ai_character(index)
	Global.team_ai = Global.team_ai or {}
	index = index or 1

	local char_name

	if managers.job and managers.job:on_first_stage() and not managers.job:interupt_stage() or not Global.team_ai[index] then
		char_name = self:get_free_character_name()
		Global.team_ai[index] = char_name
	else
		char_name = Global.team_ai[index]

		while self:character_taken_by_name(char_name) do
			if Global.team_ai[index + 1] then
				Global.team_ai[index] = Global.team_ai[index + 1]
				Global.team_ai[index + 1] = nil
			else
				Global.team_ai[index] = self:get_free_character_name()
			end

			char_name = Global.team_ai[index]
		end
	end

	return char_name
end

function CriminalsManager:save_current_character_names()
	Global.team_ai = Global.team_ai or {}

	for _, char_data in pairs(self._characters) do
		if char_data.data and (char_data.data.ai or char_data.taken and alive(char_data.unit) and not char_data.unit:base().is_local_player) then
			Global.team_ai[char_data.data.panel_id] = char_data.name
		end
	end
end

function CriminalsManager:_reserve_loadout_for(char)
	print("[CriminalsManager]._reserve_loadout_for", char)

	local char_index = char

	if type(char) == "string" then
		for id, data in pairs(self._characters) do
			if data.name == char then
				char_index = id

				break
			end
		end
	end

	local my_char = self._characters[char_index]
	local slot = self._loadout_map[my_char.name]

	slot = slot and self._loadout_slots[slot]

	if slot and slot.char_index == char_index then
		self._loadout_slots[self._loadout_map[my_char.name]].char_index = nil
	end

	for i = 1, managers.criminals.MAX_NR_TEAM_AI do
		local data = self._loadout_slots[i]
		local char_data = data and self._characters[data.char_index]

		if not char_data or not char_data.data.ai or not char_data.taken or data.char_index == char_index then
			local slot = self._loadout_slots[i]

			slot.char_index = char_index
			self._loadout_map[self._characters[char_index].name] = i

			return managers.blackmarket:henchman_loadout(i, true)
		end
	end

	debug_pause("Failed to reserve loadout!")

	return managers.blackmarket:henchman_loadout(1, true)
end

function CriminalsManager:_reassign_loadouts()
	local current_taken = {}
	local remove_from_index = 1

	for i = 1, managers.criminals.MAX_NR_TEAM_AI do
		local data = self._loadout_slots[i]
		local char_data = data and self._characters[data.char_index]
		local taken_by_ai = char_data and char_data.data.ai and char_data.taken

		current_taken[i] = taken_by_ai and char_data or false

		if current_taken[i] then
			remove_from_index = remove_from_index + 1
		end
	end

	local to_reassign = {}

	for i = remove_from_index, managers.criminals.MAX_NR_TEAM_AI do
		local data = current_taken[i]

		if data and alive(data.unit) then
			table.insert(to_reassign, data)

			local index = self._loadout_map[data.name]

			if index then
				self._loadout_slots[index] = {}
			end

			self._loadout_map[data.name] = nil
		end
	end

	local loadout, visual_seed
	local team_id = tweak_data.levels:get_default_team_ID("player")

	for k, v in pairs(to_reassign) do
		loadout = self:_reserve_loadout_for(v.name)
		visual_seed = v.visual_state.visual_seed or CriminalsManager.get_new_visual_seed()

		managers.groupai:state():set_unit_teamAI(v.unit, v.name, team_id, visual_seed, loadout)
		managers.network:session():send_to_peers_synched("set_unit", v.unit, v.name, managers.blackmarket:henchman_loadout_string_from_loadout(loadout), 0, 0, tweak_data.levels:get_default_team_ID("player"), visual_seed)
	end
end

function CriminalsManager:get_loadout_string_for(char_name)
	return managers.blackmarket:henchman_loadout_string(self:get_loadout_for(char_name))
end

function CriminalsManager:get_loadout_for(char_name)
	local index = self._loadout_map[char_name] or 1

	return managers.blackmarket:henchman_loadout(index, true)
end
