local mvec3_dot = mvector3.dot
local mvec3_set = mvector3.set
local mvec3_sub = mvector3.subtract
local mvec3_dis_sq = mvector3.distance_sq
local mvec3_dir = mvector3.direction
local mvec3_l_sq = mvector3.length_sq
local tmp_vec1 = Vector3()
local tmp_vec2 = Vector3()
local ids_unit = IDS_UNIT

GroupAIStateBase = GroupAIStateBase or class()
GroupAIStateBase._nr_important_cops = 3
GroupAIStateBase.BLAME_SYNC = {
	"empty",
	"met_criminal",
	"mot_criminal",
	"gls_alarm",
	"sys_blackmailer",
	"sys_gensec",
	"sys_police_alerted",
	"sys_csgo_gunfire",
	"alarm_pager_bluff_failed",
	"alarm_pager_not_answered",
	"alarm_pager_hang_up",
	"civ_too_many_killed",
	"civ_alarm",
	"cop_alarm",
	"gan_alarm",
	"gan_crate_open",
	"cam_criminal",
	"cam_gunfire",
	"cam_dead_body",
	"cam_body_bag",
	"cam_hostage",
	"cam_drill",
	"cam_saw",
	"cam_sentry_gun",
	"cam_trip_mine",
	"cam_ecm_jammer",
	"cam_c4",
	"cam_computer",
	"cam_broken_cam",
	"cam_vault",
	"cam_fire",
	"cam_voting",
	"cam_glass",
	"cam_breaking_entering",
	"cam_crate_open",
	"cam_distress",
	"civ_criminal",
	"civ_gunfire",
	"civ_dead_body",
	"civ_body_bag",
	"civ_hostage",
	"civ_drill",
	"civ_saw",
	"civ_sentry_gun",
	"civ_trip_mine",
	"civ_ecm_jammer",
	"civ_c4",
	"civ_broken_cam",
	"civ_vault",
	"civ_fire",
	"civ_voting",
	"civ_glass",
	"civ_breaking_entering",
	"civ_crate_open",
	"civ_computer",
	"civ_distress",
	"cop_criminal",
	"cop_gunfire",
	"cop_dead_body",
	"cop_body_bag",
	"cop_hostage",
	"cop_drill",
	"cop_saw",
	"cop_sentry_gun",
	"cop_trip_mine",
	"cop_ecm_jammer",
	"cop_c4",
	"cop_broken_cam",
	"cop_vault",
	"cop_fire",
	"cop_voting",
	"cop_glass",
	"cop_breaking_entering",
	"cop_crate_open",
	"cop_computer",
	"cop_distress",
	"sys_explosion",
	"civ_explosion",
	"cop_explosion",
	"gan_explosion",
	"cam_explosion",
	"default"
}

function GroupAIStateBase.chk_all_blame_synced()
	local all_fine = true

	for blame, _ in pairs(tweak_data.blame) do
		if blame ~= "empty" and not table.contains(GroupAIStateBase.BLAME_SYNC, blame) then
			Application:error("[GroupAIStateBase.chk_all_blame_synced] Blame not synced!", blame)

			all_fine = false
		end
	end

	for _, blame in ipairs(GroupAIStateBase.BLAME_SYNC) do
		if blame ~= "empty" and not tweak_data.blame[blame] then
			Application:error("[GroupAIStateBase.chk_all_blame_synced] Blame not in tweak_data!", blame)

			all_fine = false
		end
	end

	if all_fine then
		Application:debug("[GroupAIStateBase.chk_all_blame_synced] PASSED CHECK")
	end
end

GroupAIStateBase.EVENT_SYNC = {
	"police_called",
	"enemy_weapons_hot",
	"cloaker_spawned",
	"phalanx_spawned"
}

function GroupAIStateBase:init()
	self:_init_misc_data()
end

function GroupAIStateBase:destroy()
	return
end

function GroupAIStateBase:get_persisting_data()
	return
end

function GroupAIStateBase:set_persisting_data(data)
	return
end

function GroupAIStateBase:update(t, dt)
	self._t = t

	self:_upd_criminal_suspicion_progress()

	if self._draw_drama then
		self:_debug_draw_drama(t)
	end

	self:_upd_debug_draw_attentions()
	self:upd_team_AI_distance()
end

function GroupAIStateBase:upd_team_AI_distance()
	if not self._is_server or not self:team_ai_enabled() then
		return
	end

	for _, ai in pairs(self:all_AI_criminals()) do
		local ai_pos = ai.m_pos
		local closest_unit
		local closest_distance = tweak_data.team_ai.stop_action.teleport_distance * tweak_data.team_ai.stop_action.teleport_distance

		for _, player in pairs(self:all_player_criminals()) do
			local distance = mvector3.distance_sq(ai_pos, player.m_pos)

			if distance < closest_distance then
				closest_unit = player.unit
				closest_distance = distance
			end
		end

		if closest_unit then
			if ai.unit:movement() and ai.unit:movement():should_stay() and closest_distance > tweak_data.team_ai.stop_action.distance * tweak_data.team_ai.stop_action.distance then
				ai.unit:movement():set_should_stay(false)
				print("[GroupAIStateBase:update] team ai is too far away, started moving again")
			end

			if closest_distance > tweak_data.team_ai.stop_action.teleport_distance * tweak_data.team_ai.stop_action.teleport_distance then
				ai.unit:movement():set_position(unit:position())
				print("[GroupAIStateBase:update] team ai is too far away, teleported to player")
			end
		end
	end
end

function GroupAIStateBase:paused_update(t, dt)
	if self._draw_drama then
		self:_debug_draw_drama(self._t)
	end
end

function GroupAIStateBase:get_assault_mode()
	return self._assault_mode
end

function GroupAIStateBase:get_hunt_mode()
	return self._hunt_mode
end

function GroupAIStateBase:get_assault_number()
	return self._assault_number
end

function GroupAIStateBase:is_AI_enabled()
	return self._ai_enabled
end

function GroupAIStateBase:set_AI_enabled(state)
	self._ai_enabled = state
	self._forbid_drop_in = state

	if self._is_server then
		for u_key, u_data in pairs(managers.enemy:all_enemies()) do
			local is_active = u_data.unit:brain():is_active()

			if state and not is_active or not state and is_active then
				u_data.unit:brain():set_active(state)
			end
		end

		for u_key, u_data in pairs(self._criminals) do
			if u_data.ai then
				local is_active = u_data.unit:brain():is_active()

				if state and not is_active or not state and is_active then
					u_data.unit:brain():set_active(state)
				end
			end
		end

		for u_key, u_data in pairs(managers.enemy:all_civilians()) do
			local is_active = u_data.unit:brain():is_active()

			if state and not is_active or not state and is_active then
				u_data.unit:brain():set_active(state)
			end
		end
	end

	managers.enemy:dispose_all_corpses()

	local detach_f = detach_unit_from_network

	if not state then
		self._num_converted_police = table.size(self._converted_police)

		for u_key, unit in pairs(self._security_cameras) do
			unit:base():set_detection_enabled(false)
		end

		for u_key, u_data in pairs(managers.enemy:all_enemies()) do
			detach_f(u_data.unit)
			World:delete_unit(u_data.unit)
		end

		for u_key, u_data in pairs(self._criminals) do
			if u_data.ai then
				detach_f(u_data.unit)
				World:delete_unit(u_data.unit)
			elseif u_data.is_deployable then
				World:delete_unit(u_data.unit)
			end
		end

		for u_key, u_data in pairs(managers.enemy:all_civilians()) do
			if alive(u_data.unit) then
				detach_f(u_data.unit)
				World:delete_unit(u_data.unit)
			end
		end

		for _, char in ipairs(managers.criminals:characters()) do
			if char.ai == false and alive(char.unit) then
				detach_f(char.unit)
				unit:set_extension_update_enabled(Idstring("movement"), false)
			end
		end
	end

	if state then
		if Application:editor() then
			self._editor_sim_rem_units = {}
		end
	elseif self._editor_sim_rem_units then
		for u_key, unit in pairs(self._editor_sim_rem_units) do
			if alive(unit) then
				World:delete_unit(unit)
			end
		end

		self._editor_sim_rem_units = nil
	end

	if not state then
		local all_deployed_equipment = World:find_units_quick("all", 14, 25, 26)

		for _, unit in ipairs(all_deployed_equipment) do
			if alive(unit) then
				World:delete_unit(unit)
			end
		end
	end

	for _, mutator in ipairs(managers.mutators:active_mutators()) do
		local active_mutator = mutator.mutator

		if active_mutator.set_AI_enabled then
			active_mutator:set_AI_enabled(state)
		end
	end
end

function GroupAIStateBase:_init_misc_data()
	self._t = TimerManager:game():time()
	self._is_server = Network:is_server()
	self._groupai_tweak_data = tweak_data.group_ai

	self:_parse_teammate_comments()

	self._player_weapons_hot = nil
	self._enemy_weapons_hot = nil
	self._police_called = nil
	self._spawn_points = {}
	self._spawn_groups = {}
	self._spawning_groups = {}
	self._groups = {}
	self._flee_points = {}
	self._hostage_data = {}
	self._spawn_events = {}
	self._special_objectives = {}
	self._occasional_events = {}
	self._attention_objects = {
		all = {}
	}
	self._nav_seg_to_area_map = {}
	self._security_cameras = {}
	self._turret_units = {}
	self._ecm_jammers = {}
	self._suspicion_hud_data = {}
	self._nr_successful_alarm_pager_bluffs = 0
	self._enemy_loot_drop_points = {}
	self._assault_number = 0
	self._spawn_group_timers = {}

	local drama_tweak = tweak_data.drama

	self._drama_data = {
		amount = 0,
		last_calculate_t = 0,
		zone = "low",
		decay_period = tweak_data.drama.decay_period,
		low_p = drama_tweak.low,
		high_p = drama_tweak.peak,
		actions = drama_tweak.drama_actions,
		max_dis = drama_tweak.max_dis,
		dis_mul = drama_tweak.max_dis_mul
	}
	self._ai_enabled = true
	self._downs_during_assault = 0
	self._hostage_headcount = 0
	self._police_hostage_headcount = 0

	self:sync_assault_mode(false)

	self._fake_assault_mode = false
	self._whisper_mode = false

	self:set_bain_state(true)

	self._allow_dropin = true
	self._police = managers.enemy:all_enemies()
	self._converted_police = {}
	self._char_criminals = {}
	self._criminals = {}
	self._ai_criminals = {}
	self._player_criminals = {}
	self._special_units = {}
	self._special_unit_types = {
		medic = true,
		shield = true,
		spooc = true,
		tank = true,
		taser = true
	}
	self._anticipated_police_force = 0
	self._police_force = table.size(self._police)
	self._fleeing_civilians = {}
	self._hostage_keys = {}
	self._enemy_chatter = {}
	self._teamAI_last_combat_chatter_t = 0

	self:set_difficulty(0)
	self:_set_rescue_state(true)

	self._criminal_AI_respawn_clbks = {}
	self._listener_holder = EventListenerHolder:new()

	self:set_drama_draw_state(Global.drama_draw_state)

	self._alert_listeners = {}

	self:_init_unit_type_filters()
	self:_init_team_tables()

	self._phalanx_data = {
		minions = {}
	}
end

function GroupAIStateBase:_init_team_tables()
	self._teams = tweak_data.levels:get_team_setup()

	if self._teams then
		for id, team in pairs(self._teams) do
			team.id = id
		end
	end

	self:_call_listeners("team_def")
end

function GroupAIStateBase:add_alert_listener(id, clbk, filter_num, types, m_pos)
	local listener_data = {
		clbk = clbk,
		filter = filter_num,
		types = types,
		m_pos = m_pos
	}
	local all_listeners = self._alert_listeners

	for alert_type in pairs(types) do
		local listeners_by_type = all_listeners[alert_type]

		if not listeners_by_type then
			listeners_by_type = {}
			all_listeners[alert_type] = listeners_by_type
		end

		local filter_str = managers.navigation:convert_access_filter_to_string(filter_num)
		local listeners_by_type_and_filter = listeners_by_type[filter_str]

		if not listeners_by_type_and_filter then
			listeners_by_type_and_filter = {}
			listeners_by_type[filter_str] = listeners_by_type_and_filter
		end

		listeners_by_type_and_filter[id] = listener_data
	end
end

function GroupAIStateBase:remove_alert_listener(id)
	for alert_type, listeners_by_type in pairs(self._alert_listeners) do
		for filter, listeners_by_type_and_filter in pairs(listeners_by_type) do
			listeners_by_type_and_filter[id] = nil

			if not next(listeners_by_type_and_filter) then
				listeners_by_type[filter] = nil
			end
		end

		if not next(listeners_by_type) then
			self._alert_listeners[alert_type] = nil
		end
	end
end

function GroupAIStateBase:propagate_alert(alert_data)
	local alert_type = alert_data[1]
	local alert_epicenter = alert_data[2]
	local alert_radius = alert_data[3]
	local alert_filter = alert_data[4]
	local alert_aggressor_unit = alert_data[5]
	local alert_head_pos = alert_data[6]

	if not self._is_server then
		alert_head_pos = alert_head_pos or Vector3()

		managers.network:send_to_host("propagate_alert", alert_type, alert_epicenter, alert_radius, alert_filter, alert_aggressor_unit, alert_head_pos)

		return
	end

	local listeners_by_type = self._alert_listeners[alert_type]

	if not listeners_by_type then
		return
	end

	local proximity_chk_func

	if alert_epicenter then
		local alert_rad_sq = alert_radius * alert_radius

		function proximity_chk_func(listener_pos)
			return mvec3_dis_sq(alert_epicenter, listener_pos) < alert_rad_sq
		end
	else
		function proximity_chk_func()
			return true
		end
	end

	local clbks
	local nav_manager = managers.navigation
	local access_func = nav_manager.check_access

	for filter_str, listeners_by_type_and_filter in pairs(listeners_by_type) do
		local key, test_listener = next(listeners_by_type_and_filter, nil)

		if access_func(nav_manager, test_listener.filter, alert_filter, nil) then
			for id, listener in pairs(listeners_by_type_and_filter) do
				if proximity_chk_func(listener.m_pos) then
					clbks = clbks or {}

					table.insert(clbks, listener.clbk)
				end
			end
		end
	end

	if clbks then
		for _, clbk in ipairs(clbks) do
			clbk(alert_data)
		end
	end
end

function GroupAIStateBase:set_drama_decay_period(period)
	self:_claculate_drama_value()

	self._drama_data.decay_period = period
	self._drama_data.last_calculate_t = self._t
end

function GroupAIStateBase:_claculate_drama_value()
	local drama_data = self._drama_data
	local dt = self._t - drama_data.last_calculate_t
	local adj = -dt / drama_data.decay_period

	drama_data.last_calculate_t = self._t

	self:_add_drama(adj)
end

function GroupAIStateBase:_add_drama(amount)
	local drama_data = self._drama_data
	local new_val = math.clamp(drama_data.amount + amount, 0, 1)

	drama_data.amount = new_val

	if new_val > drama_data.high_p then
		if drama_data.zone ~= "high" then
			drama_data.zone = "high"

			self:_on_drama_zone_change()
		end
	elseif new_val < drama_data.low_p then
		if drama_data.zone ~= "low" then
			drama_data.zone = "low"

			self:_on_drama_zone_change()
		end
	elseif drama_data.zone then
		drama_data.zone = nil

		self:_on_drama_zone_change()
	end
end

function GroupAIStateBase:_on_drama_zone_change()
	return
end

function GroupAIStateBase:calm_ai()
	self._player_weapons_hot = false
	self._enemy_weapons_hot = false
	self._police_called = false

	if self._is_server then
		for crim_key, crim in pairs(self:all_AI_criminals()) do
			local mov_ext = crim.unit:movement()

			if not mov_ext:cool() then
				local anim_ext = crim.unit:anim_data()

				if not anim_ext.stand then
					mov_ext:action_request({
						body_part = 4,
						type = "stand"
					})
				end

				if anim_ext.upper_body_active and not anim_ext.upper_body_empty then
					mov_ext:action_request({
						body_part = 3,
						sync = true,
						type = "idle"
					})
				end

				mov_ext:set_cool(true)
				mov_ext:set_stance_by_code(1)
				crim.unit:brain():set_objective()

				for key, data in pairs(self._police) do
					data.unit:brain():on_criminal_neutralized(crim_key)
				end
			end
		end
	end

	for crim_key, crim in pairs(self:all_char_criminals()) do
		crim.unit:inventory():set_mask_visibility(false)
	end
end

function GroupAIStateBase:on_player_weapons_hot()
	if not self._player_weapons_hot then
		self._player_weapons_hot = true

		self:_call_listeners("player_weapons_hot")
	end
end

function GroupAIStateBase:player_weapons_hot()
	return self._player_weapons_hot
end

function GroupAIStateBase:on_police_called(called_reason)
	if not self._ai_enabled then
		return
	end

	local was_called = self._police_called

	self._police_called = true

	managers.mission:call_global_event("police_called")
	self:_call_listeners("police_called")

	if was_called then
		return
	end

	if not self._police_call_clbk_id then
		self:set_reason_called(called_reason)
		managers.network:session():send_to_peers_synched("group_ai_event", self:get_sync_event_id("police_called"), self:get_sync_blame_id(self._called_reason))

		self._police_call_clbk_id = "on_enemy_weapons_hot"

		managers.enemy:add_delayed_clbk(self._police_call_clbk_id, callback(self, self, "on_enemy_weapons_hot", true), TimerManager:game():time() + 2)
	end
end

function GroupAIStateBase:set_reason_called(called_reason)
	self._called_reason = self._called_reason or called_reason
end

function GroupAIStateBase:on_gangsters_called(called_reason)
	self:on_police_called(called_reason)
end

function GroupAIStateBase:on_enemy_weapons_hot(is_delayed_callback)
	if not is_delayed_callback and self._police_call_clbk_id then
		managers.enemy:remove_delayed_clbk(self._police_call_clbk_id)
	end

	self._police_call_clbk_id = nil

	if self._enemy_weapons_hot or not self._ai_enabled then
		return
	end

	self._police_called = true
	self._enemy_weapons_hot = true

	managers.enemy:add_delayed_clbk("notify_bain_weapons_hot", callback(self, self, "notify_bain_weapons_hot", self._called_reason), Application:time() + 0)

	self._radio_clbk = callback(self, self, "_radio_chatter_clbk")

	managers.enemy:add_delayed_clbk("_radio_chatter_clbk", self._radio_clbk, Application:time() + 30)

	if not self._switch_to_not_cool_clbk_id then
		self._switch_to_not_cool_clbk_id = "GroupAI_delayed_not_cool"

		managers.enemy:add_delayed_clbk(self._switch_to_not_cool_clbk_id, callback(self, self, "_clbk_switch_enemies_to_not_cool"), self._t + 1)
	end

	if not self._hstg_hint_clbk then
		self._first_hostage_hint = true
		self._hstg_hint_clbk = callback(self, self, "_hostage_hint_clbk")

		managers.enemy:add_delayed_clbk("_hostage_hint_clbk", self._hstg_hint_clbk, Application:time() + 45)
	end

	managers.music:post_event(tweak_data.levels:get_music_event("control"))
	managers.network:send_to_peers_synched("group_ai_event", self:get_sync_event_id("enemy_weapons_hot"), self:get_sync_blame_id(self._called_reason))
	managers.mission:call_global_event("police_weapons_hot")
	self:_call_listeners("enemy_weapons_hot")
	managers.enemy:set_corpse_disposal_enabled(true)

	for u_key, attention_data in pairs(self:get_all_AI_attention_objects()) do
		attention_data.handler:on_enemy_weapons_hot()
	end
end

function GroupAIStateBase:on_police_weapons_hot(called_reason)
	self:set_reason_called(called_reason)
	self:on_enemy_weapons_hot(false)
end

function GroupAIStateBase:on_gangster_weapons_hot(called_reason)
	self:on_police_weapons_hot(called_reason)
end

function GroupAIStateBase:is_police_called()
	return self._police_called
end

function GroupAIStateBase:can_police_be_called()
	return tweak_data.levels:get_can_call_the_police()
end

function GroupAIStateBase:enemy_weapons_hot()
	return self._enemy_weapons_hot
end

function GroupAIStateBase:_clbk_switch_enemies_to_not_cool()
	for u_key, unit_data in pairs(self._police) do
		if unit_data.assigned_area then
			local mov_ext = unit_data.unit:movement()

			if mov_ext:cool() then
				mov_ext:set_cool(false)

				local brain_ext = unit_data.unit:brain()

				if brain_ext:is_available_for_assignment() then
					local new_objective = {
						attitude = "engage",
						is_default = true,
						stance = "hos",
						type = "free"
					}

					brain_ext:set_objective(new_objective)
				end

				local current_time = TimerManager:game():time() + math.random()

				managers.enemy:add_delayed_clbk(self._switch_to_not_cool_clbk_id, callback(self, self, "_clbk_switch_enemies_to_not_cool"), current_time)

				return
			end
		end
	end

	self:propagate_alert({
		"vo_cbt",
		[4] = self._unit_type_filter.civilian
	})

	self._switch_to_not_cool_clbk_id = nil
end

function GroupAIStateBase:_hostage_hint_clbk()
	if not self._ai_enabled then
		return
	end

	if not self._first_hostage_hint then
		self._hstg_hint_clbk = nil
	end

	if self._hostage_headcount == 0 then
		if self._first_hostage_hint then
			self._first_hostage_hint = nil

			managers.enemy:add_delayed_clbk("_hostage_hint_clbk", self._hstg_hint_clbk, Application:time() + 120)
		end
	else
		self._hstg_hint_clbk = nil
	end
end

function GroupAIStateBase:_radio_chatter_clbk()
	if self._ai_enabled and not self:get_assault_mode() then
		local closest_dist, closest_cop, radio_msg

		for _, c_record in pairs(self._player_criminals) do
			for _, e_key in ipairs(c_record.important_enemies) do
				local cop = self._police[e_key]
				local use_radio = cop.char_tweak.use_radio

				if use_radio then
					if cop.char_tweak.radio_prefix then
						use_radio = cop.char_tweak.radio_prefix .. use_radio
					end

					local dist = mvec3_dis_sq(cop.m_pos, c_record.m_pos)

					if not closest_dist or dist < closest_dist then
						closest_dist = dist
						closest_cop = cop
						radio_msg = use_radio
					end
				end
			end
		end

		if closest_cop then
			closest_cop.unit:sound():play(radio_msg, nil, true)
		end
	end

	self._radio_clbk = callback(self, self, "_radio_chatter_clbk")

	managers.enemy:add_delayed_clbk("_radio_chatter_clbk", self._radio_clbk, Application:time() + 30 + math.random(0, 20))
end

function GroupAIStateBase:police_hostage_count()
	return self._police_hostage_headcount
end

function GroupAIStateBase:hostage_count()
	return self._hostage_headcount
end

function GroupAIStateBase:has_room_for_police_hostage()
	local nr_hostages_allowed = 4

	for u_key, u_data in pairs(self._player_criminals) do
		if u_data.unit:base().is_local_player then
			if managers.player:has_category_upgrade("player", "intimidate_enemies") then
				nr_hostages_allowed = nr_hostages_allowed + 1
			end
		elseif u_data.unit:base():upgrade_value("player", "intimidate_enemies") then
			nr_hostages_allowed = nr_hostages_allowed + 1
		end
	end

	return nr_hostages_allowed > self._police_hostage_headcount + table.size(self._converted_police)
end

GroupAIStateBase.PATH = "gamedata/comments"
GroupAIStateBase.FILE_EXTENSION = "comment"
GroupAIStateBase.FULL_PATH = GroupAIStateBase.PATH .. "." .. GroupAIStateBase.FILE_EXTENSION

function GroupAIStateBase:_parse_teammate_comments()
	local list = PackageManager:script_data(self.FILE_EXTENSION:id(), self.PATH:id())

	self.teammate_comments = {}
	self.teammate_comment_names = {}

	for _, data in ipairs(list) do
		if data._meta == "comment" then
			self:_parse_teammate_comment(data)
		else
			Application:error("Unknown node \"" .. tostring(data._meta) .. "\" in \"" .. self.FULL_PATH .. "\". Expected \"comment\" node.")
		end
	end
end

function GroupAIStateBase:_parse_teammate_comment(data)
	local event = data.event
	local allow = data.allow_first_person or false

	table.insert(self.teammate_comments, {
		event = event,
		allow_first_person = allow
	})
	table.insert(self.teammate_comment_names, event)
end

function GroupAIStateBase:teammate_comment(trigger_unit, message, pos, pos_based, radius, sync)
	if radius == 0 then
		radius = nil
	end

	local message_id

	for index, sound in ipairs(self.teammate_comment_names) do
		if sound == message then
			message_id = index

			break
		end
	end

	if not message_id then
		Application:error("[GroupAIStateBase:teammate_comment] " .. message .. " cannot be found")

		return
	end

	local allow_first_person = self.teammate_comments[message_id].allow_first_person
	local close_pos = pos_based and pos or managers.player:player_unit() and managers.player:player_unit():position() or Vector3()
	local close_criminal, close_criminal_d

	if trigger_unit and alive(trigger_unit) then
		radius = nil
		close_criminal = trigger_unit
	else
		for u_key, u_data in pairs(self._criminals) do
			if not u_data.is_deployable and (allow_first_person or not u_data.unit:base().is_local_player) and alive(u_data.unit) and not u_data.unit:movement():downed() and not u_data.unit:sound():speaking() then
				local d = mvector3.distance_sq(close_pos, u_data.m_pos)
				local ed = radius and (pos_based and d or mvector3.distance_sq(pos, u_data.m_pos))

				if (not radius or ed < radius * radius) and (not close_criminal_d or d < close_criminal_d) then
					close_criminal = u_data.unit
					close_criminal_d = d
				end
			end
		end
	end

	if close_criminal then
		close_criminal:sound():say(message, false)
	end

	if sync then
		if trigger_unit and alive(trigger_unit) then
			managers.network:send_to_peers_synched("sync_teammate_comment_instigator", trigger_unit, message_id)
		else
			managers.network:send_to_peers_synched("sync_teammate_comment", message_id, pos or Vector3(0, 0, 0), pos_based, radius or 0)
		end
	end
end

function GroupAIStateBase:sync_teammate_comment(message, pos, pos_based, radius)
	self:teammate_comment(nil, self.teammate_comment_names[message], pos, pos_based, radius, false)
end

function GroupAIStateBase:sync_teammate_comment_instigator(unit, message)
	self:teammate_comment(unit, self.teammate_comment_names[message], nil, false, nil, false)
end

function GroupAIStateBase:on_hostage_state(state, key, police, skip_announcement)
	local d = state and 1 or -1

	if state then
		for i, h_key in ipairs(self._hostage_keys) do
			if key == h_key then
				debug_pause("double-registered hostage")

				return
			end
		end

		table.insert(self._hostage_keys, key)
	else
		local found = false

		for i, h_key in ipairs(self._hostage_keys) do
			if key == h_key then
				table.remove(self._hostage_keys, i)

				found = true

				break
			end
		end

		if not found then
			return
		end
	end

	self._hostage_headcount = self._hostage_headcount + d

	self:sync_hostage_headcount()
	managers.modifiers:run_func("OnHostageCountChanged")

	if self._is_server and state then
		managers.player:captured_hostage()
	end

	if state and self._is_server and not skip_announcement and not self._played_first_hostage_taken and self._enemy_weapons_hot and self._task_data and self._task_data.assault then
		self._played_first_hostage_taken = true

		if self._hostage_headcount == 1 and self._task_data.assault.is_first then
			local voiceline = "h01a"

			managers.dialog:queue_narrator_dialog(voiceline, {})
			managers.network:send_to_peers_synched("bain_comment", voiceline)
		end
	end

	if police then
		self._police_hostage_headcount = self._police_hostage_headcount + d
	end

	if state and self._hstg_hint_clbk_id then
		managers.enemy:remove_delayed_clbk(self._hstg_hint_clbk_id)

		self._hstg_hint_clbk_id = nil
	end

	if self._hostage_headcount ~= #self._hostage_keys then
		debug_pause("[GroupAIStateBase:on_hostage_state] Headcount mismatch", self._hostage_headcount, #self._hostage_keys, key, inspect(self._hostage_keys))
	end
end

function GroupAIStateBase:_police_announce_retreat()
	managers.groupai:state():teammate_comment(nil, "g51", nil, false, nil, true)
end

function GroupAIStateBase:set_difficulty(value)
	self._difficulty_value = value

	self:_calculate_difficulty_ratio()
end

function GroupAIStateBase:set_debug_draw_state(b)
	if b and not self._draw_enabled then
		local ws = Overlay:newgui():create_screen_workspace()
		local panel = ws:panel()

		self._AI_draw_data = {
			brush_area = Draw:brush(Color(0.33, 1, 1, 1)),
			brush_guard = Draw:brush(Color(0.5, 0, 0, 1)),
			brush_investigate = Draw:brush(Color(0.5, 0, 1, 0)),
			brush_defend = Draw:brush(Color(0.5, 0, 0.3, 0)),
			brush_free = Draw:brush(Color(0.5, 0.6, 0.3, 0)),
			brush_act = Draw:brush(Color(0.5, 1, 0.8, 0.8)),
			brush_misc = Draw:brush(Color(0.5, 1, 1, 1)),
			brush_suppressed = Draw:brush(Color(0.3, 0.85, 0.9, 0.2)),
			brush_detection = Draw:brush(Color(0.6, 1, 1, 1)),
			brush_logic_idle = Draw:brush(Color.green:with_alpha(0.5)),
			brush_logic_attack = Draw:brush(Color.red:with_alpha(0.5)),
			brush_logic_travel = Draw:brush(Color.yellow:with_alpha(0.5)),
			brush_logic_arrest = Draw:brush(Color.blue:with_alpha(0.5)),
			brush_logic_sniper = Draw:brush(Color.cyan:with_alpha(0.5)),
			brush_logic_phalanx = Draw:brush(Color.white:with_alpha(0.5)),
			brush_logic_flee = Draw:brush(Color("ffffff00"):with_alpha(0.5)),
			brush_logic_intimidated = Draw:brush(Color("ffff7800"):with_alpha(0.5)),
			brush_logic_trade = Draw:brush(Color.purple:with_alpha(0.5)),
			brush_logic_guard = Draw:brush(Color.black:with_alpha(0.5)),
			pen_focus_enemy = Draw:pen(Color(0.5, 1, 0.2, 0)),
			pen_group = Draw:pen(Color(1, 0.1, 0.4, 0.8)),
			brush_focus_player = Draw:brush(Color(0.5, 1, 0, 0)),
			brush_spawn_group_weights = Draw:brush(Color(0.5, 1, 1, 1)),
			workspace = ws,
			panel = panel,
			logic_name_texts = {},
			group_id_color = Color(1, 0.7, 0.1, 0),
			group_id_texts = {}
		}
		self._AI_draw_data.brush_logic_assault = self._AI_draw_data.brush_logic_attack
		self._AI_draw_data.brush_logic_disabled = self._AI_draw_data.brush_logic_intimidated
		self._AI_draw_data.brush_logic_surrender = self._AI_draw_data.brush_logic_intimidated
		self._AI_draw_data.brush_logic_escort = self._AI_draw_data.brush_logic_trade

		self._AI_draw_data.brush_spawn_group_weights:set_font(Idstring("fonts/font_medium"), 16)
	elseif not b and self._draw_enabled then
		Overlay:newgui():destroy_workspace(self._AI_draw_data.workspace)

		self._AI_draw_data = nil
	end

	self._draw_enabled = b
end

function GroupAIStateBase:on_unit_detection_updated(unit)
	if self._draw_enabled then
		local draw_pos = unit:movement():m_head_pos()

		self._AI_draw_data.brush_detection:cone(draw_pos, draw_pos + math.UP * 40, 30)
	end
end

function GroupAIStateBase:_calculate_difficulty_ratio()
	local ramp = self._groupai_tweak_data.difficulty_curve_points
	local diff = self._difficulty_value
	local i = 1

	while diff > (ramp[i] or 1) do
		i = i + 1
	end

	self._difficulty_point_index = i
	self._difficulty_ramp = (diff - (ramp[i - 1] or 0)) / ((ramp[i] or 1) - (ramp[i - 1] or 0))
end

function GroupAIStateBase:_get_difficulty_dependent_value(tweak_values)
	return math.lerp(tweak_values[self._difficulty_point_index], tweak_values[self._difficulty_point_index + 1], self._difficulty_ramp)
end

function GroupAIStateBase:_get_spawn_unit_name(weights, wanted_access_type)
	local unit_categories = self._groupai_tweak_data.unit_categories
	local special_unit_spawn_limits = self._groupai_tweak_data.special_unit_spawn_limits
	local max_nr_simultaneous_boss_types = self._groupai_tweak_data.max_nr_simultaneous_boss_types
	local total_weight = 0
	local candidates = {}
	local candidate_weights = {}

	for cat_name, cat_weights in pairs(weights) do
		local cat_weight = self:_get_difficulty_dependent_value(cat_weights)
		local suitable = cat_weight > 0
		local cat_data = unit_categories[cat_name]

		if suitable and cat_data.max_amount then
			local special_type = cat_data.special_type
			local nr_active = self._special_units[special_type] and table.size(self._special_units[special_type]) or 0

			if nr_active >= special_unit_spawn_limits[special_type] then
				suitable = false
			end
		end

		if suitable and cat_data.special_type and not self._special_units[cat_name] then
			local nr_boss_types_present = table.size(self._special_units)

			if max_nr_simultaneous_boss_types <= nr_boss_types_present then
				suitable = false
			end
		end

		if suitable and wanted_access_type then
			suitable = false

			for _, available_access_type in ipairs(cat_data.access) do
				if wanted_access_type == available_access_type then
					suitable = true

					break
				end
			end
		end

		if suitable then
			total_weight = total_weight + cat_weight

			table.insert(candidates, cat_name)
			table.insert(candidate_weights, total_weight)
		end
	end

	if total_weight == 0 then
		return
	end

	local lucky_nr = math.random() * total_weight
	local i_candidate = 1

	while lucky_nr > candidate_weights[i_candidate] do
		i_candidate = i_candidate + 1
	end

	local lucky_cat_name = candidates[i_candidate]
	local lucky_unit_names = unit_categories[lucky_cat_name].units
	local spawn_unit_name = lucky_unit_names[math.random(#lucky_unit_names)]

	return spawn_unit_name, lucky_cat_name
end

function GroupAIStateBase:criminal_spotted(unit)
	local u_key = unit:key()
	local u_sighting = self._criminals[u_key]
	local prev_seg = u_sighting.seg
	local prev_area = u_sighting.area
	local seg = u_sighting.tracker:nav_segment()

	u_sighting.seg = seg

	u_sighting.tracker:m_position(u_sighting.pos)

	u_sighting.det_t = self._t

	local area

	if prev_area and prev_area.nav_segs[seg] then
		area = prev_area
	else
		area = self:get_area_from_nav_seg_id(seg)
	end

	if prev_area ~= area then
		u_sighting.area = area

		if prev_area then
			prev_area.criminal.units[u_key] = nil
		end

		area.criminal.units[u_key] = u_sighting
	end

	if area.is_safe then
		area.is_safe = nil

		self:_on_area_safety_status(area, {
			reason = "criminal",
			record = u_sighting
		})
	end
end

function GroupAIStateBase:on_criminal_nav_seg_change(unit, nav_seg_id)
	local u_key = unit:key()
	local u_sighting = self._criminals[u_key]

	if not u_sighting then
		return
	end

	local prev_seg = u_sighting.seg
	local prev_area = u_sighting.area

	u_sighting.seg = nav_seg_id

	u_sighting.tracker:m_position(u_sighting.pos)

	u_sighting.det_t = self._t

	local area

	if prev_area and prev_area.nav_segs[nav_seg_id] then
		area = prev_area
	else
		area = self:get_area_from_nav_seg_id(nav_seg_id)
	end

	if prev_area ~= area then
		u_sighting.area = area

		if prev_area then
			prev_area.criminal.units[u_key] = nil
		end

		area.criminal.units[u_key] = u_sighting
	end

	if area.is_safe then
		area.is_safe = nil

		self:_on_area_safety_status(area, {
			reason = "criminal",
			record = u_sighting
		})
	end
end

function GroupAIStateBase:criminal_record(u_key)
	return self._criminals[u_key]
end

function GroupAIStateBase:on_enemy_engaging(unit, other_u_key)
	local u_key = unit:key()
	local e_data = self._police[u_key]

	if not e_data then
		debug_pause_unit(unit, "[GroupAIStateBase:on_enemy_engaging] non-enemy", unit)

		return
	end

	local record = self._criminals[other_u_key]

	if not record then
		return
	end

	record.engaged_force = record.engaged_force + 1
	record.engaged[u_key] = e_data
end

function GroupAIStateBase:on_enemy_disengaging(unit, other_u_key)
	local u_key = unit:key()
	local record = self._criminals[other_u_key]

	if not record then
		return
	end

	record.engaged_force = record.engaged_force - 1
	record.engaged[u_key] = nil
end

function GroupAIStateBase:on_tase_start(cop_key, criminal_key)
	local record = self._criminals[criminal_key]

	if record then
		record.being_tased = cop_key
	end
end

function GroupAIStateBase:on_tase_end(criminal_key)
	local record = self._criminals[criminal_key]

	if record then
		record.being_tased = nil
	end
end

function GroupAIStateBase:on_arrest_start(enemy_key, criminal_key)
	local record = self._criminals[criminal_key]

	if record then
		if record.being_arrested then
			record.being_arrested[enemy_key] = true
		else
			record.being_arrested = {
				[enemy_key] = true
			}
		end
	end
end

function GroupAIStateBase:on_arrest_end(enemy_key, criminal_key)
	local record = self._criminals[criminal_key]

	if record then
		record.being_arrested[enemy_key] = nil

		if not next(record.being_arrested) then
			record.being_arrested = nil
		end
	end
end

function GroupAIStateBase:on_simulation_started()
	self:set_AI_enabled(true)

	self._t = TimerManager:game():time()
	self._spawn_points = {}
	self._spawn_groups = {}
	self._spawning_groups = {}
	self._groups = {}
	self._hostage_data = {}
	self._spawn_events = {}
	self._enemy_loot_drop_points = {}

	local drama_tweak = tweak_data.drama

	self._drama_data = {
		amount = 0,
		last_calculate_t = 0,
		zone = "low",
		decay_period = tweak_data.drama.decay_period,
		low_p = drama_tweak.low,
		high_p = drama_tweak.peak,
		actions = drama_tweak.drama_actions,
		max_dis = drama_tweak.max_dis,
		dis_mul = drama_tweak.max_dis_mul
	}
	self._ai_enabled = true
	self._hostage_headcount = 0
	self._police = managers.enemy:all_enemies()
	self._police_force = table.size(self._police)
	self._converted_police = {}

	self:set_difficulty(0)

	self._criminals = {}
	self._ai_criminals = {}
	self._player_criminals = {}
	self._special_unit_types = {
		medic = true,
		shield = true,
		spooc = true,
		tank = true,
		taser = true
	}
	self._listener_holder = EventListenerHolder:new()

	self:set_drama_draw_state(Global.drama_draw_state)
	self:_init_team_tables()
end

function GroupAIStateBase:on_simulation_ended()
	self:set_AI_enabled(false)
	self:set_debug_draw_state(false)

	self._t = TimerManager:game():time()
	self._player_weapons_hot = nil
	self._enemy_weapons_hot = nil
	self._police_called = nil
	self._spawn_points = {}
	self._spawn_groups = {}
	self._spawning_groups = {}
	self._groups = {}
	self._flee_points = {}
	self._hostage_data = {}
	self._spawn_events = {}
	self._special_objectives = {}
	self._recurring_grp_SO = nil
	self._grp_SO = nil
	self._grp_SO_task_queue = nil
	self._occasional_events = {}
	self._attention_objects = {
		all = {}
	}
	self._nav_seg_to_area_map = {}
	self._security_cameras = {}
	self._turret_units = {}
	self._alert_listeners = {}
	self._ecm_jammers = {}
	self._enemy_loot_drop_points = {}
	self._hostage_headcount = 0
	self._enemy_chatter = {}
	self._nr_successful_alarm_pager_bluffs = 0
	self._forbid_drop_in = nil
	self._whisper_mode = false

	if self._police_call_clbk_id then
		managers.enemy:remove_delayed_clbk(self._police_call_clbk_id)

		self._police_call_clbk_id = nil
	end

	if self._gameover_clbk then
		managers.enemy:remove_delayed_clbk("_gameover_clbk")

		self._gameover_clbk = nil
	end

	local drama_tweak = tweak_data.drama

	self._drama_data = {
		amount = 0,
		last_calculate_t = 0,
		zone = "low",
		decay_period = tweak_data.drama.decay_period,
		low_p = drama_tweak.low,
		high_p = drama_tweak.peak,
		actions = drama_tweak.drama_actions,
		max_dis = drama_tweak.max_dis,
		dis_mul = drama_tweak.max_dis_mul
	}
	self._police = managers.enemy:all_enemies()
	self._converted_police = {}

	for char_name, id in pairs(self._criminal_AI_respawn_clbks) do
		managers.enemy:remove_delayed_clbk(id)
	end

	self._criminal_AI_respawn_clbks = {}

	self:set_drama_draw_state(false)
	self:_init_unit_type_filters()
end

function GroupAIStateBase:on_enemy_registered(unit)
	if self._anticipated_police_force > 0 then
		self._anticipated_police_force = self._anticipated_police_force - 1
	else
		self._police_force = self._police_force + 1
	end

	if self._is_server then
		local tags = unit:base().get_tags and unit:base():get_tags() or {}

		for special_tag, is_set in pairs(self._special_unit_types) do
			if is_set and tags[special_tag] then
				self:register_special_unit(unit:key(), special_tag)
			end
		end
	end

	if Network:is_client() then
		unit:movement():set_team(self._teams[tweak_data.levels:get_default_team_ID(unit:base():char_tweak().access == "gangster" and "gangster" or "combatant")])
	end
end

function GroupAIStateBase:is_enemy_special(unit)
	return alive(unit) and unit:base() and unit:base().has_tag and unit:base():has_tag("special")
end

function GroupAIStateBase:criminal_hurt_drama(unit, attacker, dmg_percent)
	local drama_data = self._drama_data
	local drama_amount = drama_data.actions.criminal_hurt * dmg_percent

	if alive(attacker) then
		local max_dis = drama_data.max_dis
		local dis_lerp = math.min(1, mvector3.distance(attacker:movement():m_pos(), unit:movement():m_pos()) / drama_data.max_dis)

		dis_lerp = math.lerp(1, drama_data.dis_mul, dis_lerp)
		drama_amount = drama_amount * dis_lerp
	end

	self:_add_drama(drama_amount)
end

function GroupAIStateBase:on_enemy_unregistered(unit)
	self._police_force = self._police_force - 1

	local u_key = unit:key()

	self:_clear_character_criminal_suspicion_data(u_key)

	if not self._is_server then
		return
	end

	if self:is_unit_in_phalanx_minion_data(u_key) then
		self:unregister_phalanx_minion(u_key)
		CopLogicPhalanxMinion:chk_should_breakup()
		CopLogicPhalanxMinion:chk_should_reposition()
	end

	local e_data = self._police[u_key]

	if e_data.importance > 0 then
		for c_key, c_data in pairs(self._player_criminals) do
			local imp_keys = c_data.important_enemies

			for i, test_e_key in ipairs(imp_keys) do
				if test_e_key == u_key then
					table.remove(imp_keys, i)
					table.remove(c_data.important_dis, i)

					break
				end
			end
		end
	end

	for crim_key, record in pairs(self._ai_criminals) do
		record.unit:brain():on_cop_neutralized(u_key)
	end

	local tags = unit:base().get_tags and unit:base():get_tags() or {}

	for special_tag, is_set in pairs(self._special_unit_types) do
		if is_set and tags[special_tag] then
			self:unregister_special_unit(u_key, special_tag)
		end
	end

	local dead = unit:character_damage():dead()

	if e_data.group then
		self:_remove_group_member(e_data.group, u_key, dead)

		if e_data.assigned_area and dead then
			local spawn_point = unit:unit_data().mission_element

			self:_chk_spawn_point_camped(spawn_point, e_data.m_pos)
		end
	end
end

function GroupAIStateBase:on_civilian_unregistered(unit)
	local u_key = unit:key()

	self:_clear_character_criminal_suspicion_data(u_key)

	local u_data = managers.enemy:all_civilians()[u_key]

	if u_data and u_data.hostage_following then
		self:on_hostage_follow(u_data.hostage_following, unit, false)
	end
end

function GroupAIStateBase:report_aggression(unit)
	local record = self._criminals[unit:key()]

	if not record then
		return
	end

	record.assault_t = self._t
end

function GroupAIStateBase:register_fleeing_civilian(u_key, unit)
	self._fleeing_civilians[u_key] = unit
end

function GroupAIStateBase:unregister_fleeing_civilian(u_key)
	self._fleeing_civilians[u_key] = nil
end

function GroupAIStateBase:register_special_unit(u_key, category_name)
	local category = self._special_units[category_name]

	if not category then
		category = {}
		self._special_units[category_name] = category
	end

	category[u_key] = true
end

function GroupAIStateBase:unregister_special_unit(u_key, category_name)
	local category = self._special_units[category_name]

	if category then
		category[u_key] = nil

		if not next(category) then
			self._special_units[category_name] = nil
		end
	end
end

function GroupAIStateBase:on_unit_tags_updated(unit, old_tags, new_tags)
	if not self._is_server then
		return
	end

	if old_tags or new_tags then
		local u_key = unit:key()

		for special_tag, is_set in pairs(self._special_unit_types) do
			if is_set and old_tags and old_tags[special_tag] then
				self:unregister_special_unit(u_key, special_tag)
			end

			if is_set and new_tags and new_tags[special_tag] then
				self:register_special_unit(u_key, special_tag)
			end
		end
	end
end

function GroupAIStateBase:register_criminal(unit)
	local u_key = unit:key()
	local base_ext = unit:base()
	local mov_ext = unit:movement()
	local tracker = mov_ext:nav_tracker()
	local seg = tracker:nav_segment()
	local is_AI = base_ext._tweak_table ~= nil
	local is_deployable = base_ext.sentry_gun
	local u_sighting = {
		unit = unit,
		ai = is_AI,
		tracker = tracker,
		m_pos = mov_ext:m_pos(),
		m_det_pos = mov_ext:m_detect_pos(),
		is_deployable = is_deployable
	}

	if self._is_server then
		u_sighting.seg = seg
		u_sighting.area = self:get_area_from_nav_seg_id(seg)
		u_sighting.pos = mvector3.copy(mov_ext:m_pos())
		u_sighting.engaged = {}
		u_sighting.engaged_force = 0
		u_sighting.det_t = TimerManager:game():time()
		u_sighting.assault_t = nil
		u_sighting.arrest_timeout = -100

		if not is_AI and not is_deployable then
			u_sighting.important_dis = {}
			u_sighting.important_enemies = {}
		end

		if u_sighting.area then
			u_sighting.area.criminal.units[u_key] = u_sighting
		end
	end

	self._criminals[u_key] = u_sighting

	if is_AI then
		self._ai_criminals[u_key] = u_sighting

		if self._is_server then
			u_sighting.so_access = managers.navigation:convert_access_flag(base_ext:char_tweak().access)
		end
	elseif not is_deployable then
		self._player_criminals[u_key] = u_sighting
	end

	if not is_deployable then
		self._char_criminals[u_key] = u_sighting
	end

	if not base_ext.is_local_player then
		managers.enemy:on_criminal_registered(unit)
	end

	if is_AI then
		mov_ext:set_team(self._teams[tweak_data.levels:get_default_team_ID("player")])
	end
end

function GroupAIStateBase:unregister_criminal(unit)
	local u_key = unit:key()
	local record = self._criminals[u_key]
	local is_server = self._is_server

	if is_server and record.status ~= "dead" then
		record.status = "dead"

		for key, data in pairs(self._police) do
			data.unit:brain():on_criminal_neutralized(u_key)
		end
	end

	if is_server and record.minions then
		local minions = clone(record.minions)

		for u_key, u_data in pairs(minions) do
			u_data.unit:character_damage():damage_mission({
				damage = u_data.unit:character_damage()._HEALTH_INIT + 1
			})
		end

		record.minions = nil
	end

	if record.ai then
		self._ai_criminals[u_key] = nil

		if is_server then
			local objective = unit:brain():objective()

			if objective and objective.fail_clbk then
				local fail_clbk = objective.fail_clbk

				objective.fail_clbk = nil

				fail_clbk(unit)
			end
		end
	elseif self._player_criminals[u_key] then
		if self._is_server then
			for i, e_key in ipairs(record.important_enemies) do
				self:_adjust_cop_importance(e_key, -1)
			end
		end

		self._player_criminals[u_key] = nil
	end

	if not record.is_deployable then
		self._char_criminals[u_key] = nil
	end

	self._criminals[u_key] = nil

	managers.hud:remove_hud_info_by_unit(unit)

	if not unit:base().is_local_player then
		managers.enemy:on_criminal_unregistered(u_key)
	end

	self:check_gameover_conditions()
end

function GroupAIStateBase:pickup_criminal_deployables()
	if not self._is_server then
		return
	end

	local local_peer_id = managers.network:get_local_peer_id_safe()
	local unit, base_ext, owner_peer, sentry_type, sentry_type_index

	for _, record in pairs(self._criminals) do
		if record.is_deployable then
			unit = record.unit
			base_ext = alive(unit) and unit:base()

			if base_ext and not base_ext:is_removed() then
				owner_peer = base_ext:get_owner_peer()

				if owner_peer then
					sentry_type = base_ext:get_type()

					if owner_peer:id() == local_peer_id then
						SentryGunBase.on_picked_up(sentry_type, unit:weapon():ammo_ratio(), unit:id())
					else
						sentry_type_index = sentry_type == "sentry_gun_silent" and 2 or 1

						local weapon_ext = unit:weapon()

						managers.network:send_to_peer(owner_peer, "picked_up_sentry_gun_response", unit:id(), weapon_ext:ammo_total(), weapon_ext:ammo_max(), sentry_type_index)
					end
				end

				base_ext:remove()
			end
		end
	end
end

function GroupAIStateBase:is_ai_trade_possible()
	if managers.groupai:state():whisper_mode() then
		return false
	end

	if next(self._player_criminals) then
		return false
	end

	local ai_disabled = true

	for u_key, u_data in pairs(self._ai_criminals) do
		if u_data.status ~= "dead" and u_data.status ~= "disabled" then
			ai_disabled = false

			break
		end
	end

	return not ai_disabled and (self._hostage_headcount > 0 or next(self._converted_police) or managers.trade:is_trading())
end

function GroupAIStateBase:set_super_syndrome(peer_id, active)
	self._super_syndrome_peers = self._super_syndrome_peers or {}
	self._super_syndrome_peers[peer_id] = active
end

function GroupAIStateBase:check_gameover_conditions()
	if not self._is_server or managers.platform:presence() ~= "Playing" or setup:has_queued_exec() then
		return false
	end

	if game_state_machine:current_state().game_ended and game_state_machine:current_state():game_ended() then
		return false
	end

	if Global.load_start_menu or Application:editor() then
		return false
	end

	if not self:whisper_mode() and self._super_syndrome_peers and self:hostage_count() > 0 then
		for _, active in pairs(self._super_syndrome_peers) do
			if active then
				return false
			end
		end
	end

	local plrs_alive = false
	local plrs_disabled = true

	for u_key, u_data in pairs(self._player_criminals) do
		plrs_alive = true

		if u_data.status ~= "dead" and u_data.status ~= "disabled" then
			plrs_disabled = false

			break
		end
	end

	local ai_alive = false
	local ai_disabled = true

	for u_key, u_data in pairs(self._ai_criminals) do
		ai_alive = true

		if u_data.status ~= "dead" and u_data.status ~= "disabled" then
			ai_disabled = false

			break
		end
	end

	local gameover = false

	if not plrs_alive and not self:is_ai_trade_possible() then
		gameover = true
	elseif plrs_disabled and not ai_alive then
		gameover = true
	elseif plrs_disabled and ai_disabled then
		gameover = true
	end

	if gameover then
		if not self._gameover_clbk then
			self._gameover_clbk = callback(self, self, "_gameover_clbk_func")

			managers.enemy:add_delayed_clbk("_gameover_clbk", self._gameover_clbk, Application:time() + 10)
		end
	elseif self._gameover_clbk then
		managers.enemy:remove_delayed_clbk("_gameover_clbk")

		self._gameover_clbk = nil
	end

	return gameover
end

function GroupAIStateBase:_gameover_clbk_func()
	self._gameover_clbk = nil

	local govr = self:check_gameover_conditions()

	if govr then
		managers.network:send_to_peers_synched("begin_gameover_fadeout")
		self:begin_gameover_fadeout()
	end
end

function GroupAIStateBase:begin_gameover_fadeout()
	game_state_machine:change_state_by_name("gameoverscreen")
end

function GroupAIStateBase:report_criminal_downed(unit)
	if not self:bain_state() then
		return
	end

	local character_code = managers.criminals:character_static_data_by_unit(unit).ssuffix
	local bain_line = "q01" .. character_code

	if unit ~= managers.player:player_unit() then
		managers.dialog:queue_narrator_dialog(bain_line, {})
	end

	managers.network:send_to_peers_synched("bain_comment", bain_line)
end

function GroupAIStateBase:on_criminal_disabled(unit, custom_status)
	print("GroupAIStateBase:on_criminal_disabled", "custom_status", custom_status)

	local criminal_key = unit:key()
	local record = self._criminals[criminal_key]

	if not record then
		return
	end

	record.disabled_t = self._t
	record.status = custom_status or "disabled"

	if self._is_server then
		if record.status ~= "electrified" then
			self._downs_during_assault = self._downs_during_assault + 1
		end

		for key, data in pairs(self._police) do
			data.unit:brain():on_criminal_neutralized(criminal_key)
		end

		self:_add_drama(self._drama_data.actions.criminal_disabled)
		self:check_gameover_conditions()
	end
end

function GroupAIStateBase:on_criminal_neutralized(unit)
	local criminal_key = unit:key()
	local record = self._criminals[criminal_key]

	if not record then
		return
	end

	local already_counted_as_down = record.status and record.status ~= "electrified"

	record.status = "dead"
	record.arrest_timeout = 0

	if self._is_server then
		if not already_counted_as_down then
			self._downs_during_assault = self._downs_during_assault + 1
		end

		for key, data in pairs(self._police) do
			data.unit:brain():on_criminal_neutralized(criminal_key)
		end

		self:_add_drama(self._drama_data.actions.criminal_dead)
		self:check_gameover_conditions()
	end
end

function GroupAIStateBase:on_criminal_recovered(criminal_unit)
	local record = self._criminals[criminal_unit:key()]

	if record.status then
		record.status = nil

		if self._is_server then
			self:check_gameover_conditions()
		end
	end
end

function GroupAIStateBase:on_civilian_try_freed()
	if not self._warned_about_deploy_this_control then
		self._warned_about_deploy_this_control = true

		if not self._warned_about_deploy then
			self:sync_warn_about_civilian_free(1)
			managers.network:send_to_peers_synched("warn_about_civilian_free", 1)

			self._warned_about_deploy = true
		else
			self:sync_warn_about_civilian_free(2)
			managers.network:send_to_peers_synched("warn_about_civilian_free", 2)
		end
	end
end

function GroupAIStateBase:on_civilian_freed()
	if not self._warned_about_freed_this_control then
		self._warned_about_freed_this_control = true

		if not self._warned_about_freed then
			self:sync_warn_about_civilian_free(3)
			managers.network:send_to_peers_synched("warn_about_civilian_free", 3)

			self._warned_about_freed = true
		else
			self:sync_warn_about_civilian_free(4)
			managers.network:send_to_peers_synched("warn_about_civilian_free", 4)
		end
	end
end

function GroupAIStateBase:sync_warn_about_civilian_free(i)
	if not self:bain_state() then
		return
	end

	if i == 1 then
		managers.dialog:queue_narrator_dialog("r01", {})
	elseif i == 2 then
		managers.dialog:queue_narrator_dialog("r02", {})
	elseif i == 3 then
		managers.dialog:queue_narrator_dialog("r03", {})
	elseif i == 4 then
		managers.dialog:queue_narrator_dialog("r04", {})
	end
end

function GroupAIStateBase:on_enemy_tied(u_key)
	return
end

function GroupAIStateBase:on_enemy_untied(u_key)
	return
end

function GroupAIStateBase:on_civilian_tied(u_key)
	return
end

function GroupAIStateBase:_debug_draw_drama(t)
	local draw_data = self._draw_drama
	local drama_data = self._drama_data

	draw_data.background_brush:quad(draw_data.bg_bottom_l, draw_data.bg_bottom_r, draw_data.bg_top_r, draw_data.bg_top_l)
	draw_data.low_zone_pen:line(draw_data.low_zone_l, draw_data.low_zone_r)
	draw_data.high_zone_pen:line(draw_data.high_zone_l, draw_data.high_zone_r)

	if t - self._drama_data.last_calculate_t > 1 then
		self:_claculate_drama_value()
	end

	local t_span = draw_data.t_span
	local drama_hist = draw_data.drama_hist

	if t > drama_hist[#drama_hist][2] then
		if #drama_hist == 1 then
			table.insert(drama_hist, {
				drama_data.amount,
				t
			})
		else
			local tan1 = (drama_data.amount - drama_hist[#drama_hist][1]) / (t - drama_hist[#drama_hist][2])
			local tan2 = (drama_hist[#drama_hist][1] - drama_hist[#drama_hist - 1][1]) / (drama_hist[#drama_hist][2] - drama_hist[#drama_hist - 1][2])

			if #drama_hist > 1 and math.abs(tan1 - tan2) < 0.5 then
				drama_hist[#drama_hist][2] = t
			else
				table.insert(drama_hist, {
					drama_data.amount,
					t
				})
			end
		end
	end

	while drama_hist[2] and t_span < t - drama_hist[2][2] do
		table.remove(drama_hist, 1)
	end

	local mvec3_set_st = mvector3.set_static
	local mvec3_set = mvector3.set
	local height = draw_data.height
	local width = draw_data.width
	local right_limit = draw_data.offset_x + width
	local bottom_limit = draw_data.offset_y
	local prev_pos = Vector3()
	local new_pos = Vector3()
	local drama_pen = draw_data.drama_pen

	for i, entry in ipairs(drama_hist) do
		local new_x = right_limit - width * (t - entry[2]) / t_span
		local new_y = bottom_limit + entry[1] * height

		mvec3_set_st(new_pos, new_x, new_y, 90)

		if i > 1 then
			drama_pen:line(prev_pos, new_pos)
		end

		mvec3_set(prev_pos, new_pos)
	end

	local pop_hist = draw_data.pop_hist
	local pop_hist_size = #pop_hist
	local last_entry = pop_hist[pop_hist_size]

	if t > last_entry[2] then
		local police_force = self._police_force

		if pop_hist_size > 1 and last_entry[1] == police_force and pop_hist[pop_hist_size - 1][1] == police_force then
			last_entry[2] = t
		else
			table.insert(pop_hist, {
				police_force,
				t
			})
		end
	end

	while pop_hist[2] and t_span < t - pop_hist[2][2] do
		table.remove(pop_hist, 1)
	end

	local max_force = 25
	local pop_pen = draw_data.population_pen

	for i, entry in ipairs(pop_hist) do
		local new_x = right_limit - width * (t - entry[2]) / t_span
		local new_y = bottom_limit + entry[1] * height / max_force

		mvec3_set_st(new_pos, new_x, new_y, 80)

		if i > 1 then
			pop_pen:line(prev_pos, new_pos)
		end

		mvec3_set(prev_pos, new_pos)
	end

	local mvec3_setx = mvector3.set_x
	local top_l = Vector3(0, draw_data.bg_top_l.y, 90)
	local bottom_l = Vector3(0, draw_data.bg_bottom_l.y, 90)
	local top_r = Vector3(0, draw_data.bg_top_l.y, 90)
	local bottom_r = Vector3(0, draw_data.bg_bottom_l.y, 90)

	local function _draw_events(event_brush, event_list)
		while event_list[1] and event_list[1][2] and t - event_list[1][2] > t_span do
			table.remove(event_list, 1)
		end

		for i, entry in ipairs(event_list) do
			local new_x = right_limit - width * (t - entry[1]) / t_span

			mvec3_setx(top_l, new_x)
			mvec3_setx(bottom_l, new_x)

			if entry[2] then
				local new_x = right_limit - width * (t - entry[2]) / t_span

				mvec3_setx(top_r, new_x)
				mvec3_setx(bottom_r, new_x)
			else
				mvec3_setx(top_r, right_limit)
				mvec3_setx(bottom_r, right_limit)
			end

			event_brush:quad(top_l, top_r, bottom_r, bottom_l)
		end
	end

	_draw_events(draw_data.assault_brush, draw_data.assault_hist)
	_draw_events(draw_data.regroup_brush, draw_data.regroup_hist)
end

function GroupAIStateBase:toggle_drama_draw_state()
	Global.drama_draw_state = not Global.drama_draw_state

	self:set_drama_draw_state(Global.drama_draw_state)
end

function GroupAIStateBase:set_drama_draw_state(state)
	if state then
		local depth = 100
		local offset = Vector3(-0.98, -0.98)
		local width = 1
		local height = 0.3
		local low_zone_color = Color(1, 0.2, 0.2, 0.7)
		local high_zone_color = Color(1, 0.7, 0.2, 0.2)
		local background_color = Color(0.2, 0.2, 0.2, 0.2)
		local assault_color = Color(0.1, 0.5, 0, 0)
		local regroup_color = Color(0.1, 0, 0.1, 0.5)
		local zone = self._drama_data.zone
		local drama_line_color = Color(0.3, 1, 1, 1)
		local population_line_color = Color(0.3, 0.6, 0.4, 0.15)
		local bg_bottom_l = offset + Vector3(0, 0, depth)
		local bg_bottom_r = offset + Vector3(width, 0, depth)
		local bg_top_l = offset + Vector3(0, height, depth)
		local bg_top_r = offset + Vector3(width, height, depth)
		local low_zone_l = bg_bottom_l:with_y(bg_bottom_l.y + self._drama_data.low_p * height)
		local low_zone_r = low_zone_l:with_x(bg_bottom_r.x)
		local high_zone_l = bg_bottom_l:with_y(bg_bottom_l.y + self._drama_data.high_p * height)
		local high_zone_r = high_zone_l:with_x(bg_bottom_r.x)

		self._draw_drama = {
			t_span = 180,
			background_brush = Draw:brush(background_color),
			assault_brush = Draw:brush(assault_color),
			regroup_brush = Draw:brush(regroup_color),
			drama_pen = Draw:pen("screen", drama_line_color),
			population_pen = Draw:pen("screen", population_line_color),
			low_zone_pen = Draw:pen("screen", low_zone_color),
			high_zone_pen = Draw:pen("screen", high_zone_color),
			bg_bottom_l = bg_bottom_l,
			bg_bottom_r = bg_bottom_r,
			bg_top_l = bg_top_l,
			bg_top_r = bg_top_r,
			low_zone_l = low_zone_l,
			low_zone_r = low_zone_r,
			high_zone_l = high_zone_l,
			high_zone_r = high_zone_r,
			width = width,
			height = height,
			offset_x = offset.x,
			offset_y = offset.y,
			start_t = self._t,
			drama_hist = {
				{
					self._drama_data.amount,
					self._t
				}
			},
			pop_hist = {
				{
					self._police_force,
					self._t
				}
			},
			assault_hist = {},
			regroup_hist = {}
		}

		self._draw_drama.background_brush:set_screen(true)
		self._draw_drama.assault_brush:set_screen(true)
		self._draw_drama.regroup_brush:set_screen(true)

		if self._task_data then
			for _, task_type in ipairs({
				"assault",
				"blockade"
			}) do
				if self._task_data[task_type] and self._task_data[task_type].active then
					table.insert(self._draw_drama.assault_hist, {
						self._task_data[task_type].start_t
					})

					break
				end
			end

			if self._task_data.regroup and self._task_data.regroup.active then
				table.insert(self._draw_drama.regroup_hist, {
					self._task_data.regroup.start_t
				})
			end
		end
	else
		self._draw_drama = nil
	end
end

function GroupAIStateBase:task_names()
	return {
		"any",
		"assault",
		"blockade",
		"recon",
		"reenforce",
		"rescue"
	}
end

function GroupAIStateBase:add_spawn_event(id, event_data)
	self._spawn_events[id] = event_data
	event_data.chance = event_data.base_chance
end

function GroupAIStateBase:remove_spawn_event(id)
	self._spawn_events[id] = nil
end

function GroupAIStateBase:_try_use_task_spawn_event(t, target_area, task_type, target_pos, force)
	local max_dis = 3000
	local mvec3_dis = mvector3.distance

	target_pos = target_pos or target_area.pos

	for event_id, event_data in pairs(self._spawn_events) do
		if event_data.task_type == task_type or event_data.task_type == "any" then
			local dis = mvec3_dis(target_pos, event_data.pos)

			if dis < max_dis then
				if force or math.random() < event_data.chance then
					self._anticipated_police_force = self._anticipated_police_force + event_data.amount
					self._police_force = self._police_force + event_data.amount

					self:_use_spawn_event(event_data)

					return
				else
					event_data.chance = math.min(1, event_data.chance + event_data.chance_inc)
				end
			end
		end
	end
end

function GroupAIStateBase:_use_spawn_event(event_data)
	event_data.chance = event_data.base_chance

	event_data.element:on_executed()
end

function GroupAIStateBase:on_objective_failed(unit, objective)
	if not unit:brain() then
		debug_pause_unit(unit, "[GroupAIStateBase:on_objective_failed] error in extension order", unit)

		local fail_clbk = objective.fail_clbk

		objective.fail_clbk = nil

		unit:brain():set_objective(nil)

		if fail_clbk then
			fail_clbk(unit)
		end

		return
	end

	local new_objective

	if unit:brain():objective() == objective then
		local u_key = unit:key()
		local u_data = self._police[u_key]

		if u_data and unit:brain():is_active() and not unit:character_damage():dead() then
			new_objective = {
				is_default = true,
				scan = true,
				type = "free",
				attitude = objective.attitude
			}

			if u_data.assigned_area then
				local seg = unit:movement():nav_tracker():nav_segment()

				self:set_enemy_assigned(self:get_area_from_nav_seg_id(seg), u_key)
			end
		end
	end

	local fail_clbk = objective.fail_clbk

	objective.fail_clbk = nil

	if new_objective then
		unit:brain():set_objective(new_objective)
	end

	if fail_clbk then
		fail_clbk(unit)
	end
end

function GroupAIStateBase:add_special_objective(id, objective_data)
	if objective_data.objective.type == "phalanx" then
		self._phalanx_center_pos = objective_data.objective.pos
	end

	if self._special_objectives[id] then
		self:remove_special_objective(id)
	end

	local chance = objective_data.base_chance
	local so = {
		delay_t = 0,
		data = objective_data,
		chance = chance,
		chance_inc = objective_data.chance_inc,
		interval = objective_data.interval,
		remaining_usage = objective_data.usage_amount,
		non_repeatable = not objective_data.repeatable,
		administered = not objective_data.repeatable and {}
	}

	if not objective_data.access then
		objective_data.access = managers.navigation:convert_SO_AI_group_to_access(objective_data.AI_group)
	end

	self._special_objectives[id] = so

	if objective_data.objective and objective_data.objective.nav_seg then
		local nav_seg = objective_data.objective.nav_seg
		local area_data = self:get_area_from_nav_seg_id(nav_seg)
	end
end

function GroupAIStateBase:_execute_so(so_data, so_rooms, so_administered)
	local max_dis = so_data.search_dis_sq
	local pos = so_data.search_pos
	local ai_group = so_data.AI_group
	local so_access = so_data.access
	local closest_u_data, closest_dis
	local so_objective = so_data.objective
	local nav_manager = managers.navigation
	local access_f = nav_manager.check_access

	local function check_allowed(u_key, u_unit_dat)
		return (not so_administered or not so_administered[u_key]) and (so_objective.forced or u_unit_dat.unit:brain():is_available_for_assignment(so_objective)) and (not so_data.verification_clbk or so_data.verification_clbk(u_unit_dat.unit)) and access_f(nav_manager, so_access, u_unit_dat.so_access, 0)
	end

	if ai_group == "enemies" then
		for e_key, enemy_unit_data in pairs(self._police) do
			if check_allowed(e_key, enemy_unit_data) and not enemy_unit_data.unit:brain():surrendered() then
				local dis = max_dis and mvec3_dis_sq(enemy_unit_data.m_pos, pos)

				if (not closest_dis or dis < closest_dis) and (not max_dis or dis < max_dis) then
					closest_u_data = enemy_unit_data
					closest_dis = dis
				end
			end
		end
	elseif ai_group == "friendlies" then
		for u_key, u_unit_data in pairs(self._ai_criminals) do
			if check_allowed(u_key, u_unit_data) then
				local dis = mvec3_dis_sq(u_unit_data.m_pos, pos)

				if (not closest_dis or dis < closest_dis) and (not max_dis or dis < max_dis) then
					closest_u_data = u_unit_data
					closest_dis = dis
				end
			end
		end
	elseif ai_group == "civilians" then
		for u_key, u_unit_data in pairs(managers.enemy:all_civilians()) do
			if check_allowed(u_key, u_unit_data) then
				local dis = mvec3_dis_sq(u_unit_data.m_pos, pos)

				if (not closest_dis or dis < closest_dis) and (not max_dis or dis < max_dis) then
					closest_u_data = u_unit_data
					closest_dis = dis
				end
			end
		end
	else
		for u_key, civ_unit_data in pairs(managers.enemy:all_civilians()) do
			if access_f(nav_manager, so_access, civ_unit_data.so_access, 0) then
				closest_u_data = civ_unit_data

				break
			end
		end
	end

	if closest_u_data then
		local objective_copy = self.clone_objective(so_objective)

		closest_u_data.unit:brain():set_objective(objective_copy)

		if so_data.admin_clbk then
			so_data.admin_clbk(closest_u_data.unit)
		end
	end

	return closest_u_data
end

function GroupAIStateBase:remove_special_objective(id)
	local so = self._special_objectives[id]

	if not so then
		return
	end

	local nav_seg = so.data.objective and so.data.objective.nav_seg

	self._special_objectives[id] = nil

	if not nav_seg then
		return
	end
end

function GroupAIStateBase:add_grp_SO(id, element)
	if self._grp_SO_task_queue then
		table.insert(self._grp_SO_task_queue, {
			"add",
			id,
			element
		})
	else
		self:remove_grp_SO(id)

		self._grp_SO = self._grp_SO or {}
		self._grp_SO[id] = element
	end
end

function GroupAIStateBase:remove_grp_SO(id)
	if self._grp_SO_task_queue then
		table.insert(self._grp_SO_task_queue, {
			"rem",
			id
		})
	elseif self._grp_SO then
		self._grp_SO[id] = nil
	end
end

function GroupAIStateBase:_upd_grp_SO()
	if self._grp_SO then
		self._grp_SO_task_queue = {}

		for grp_so_id, element in pairs(self._grp_SO) do
			self:_process_grp_SO(grp_so_id, element)
		end

		self._grp_SO = nil

		local task_queue = self._grp_SO_task_queue

		self._grp_SO_task_queue = nil

		for _, task_info in ipairs(task_queue) do
			if task_info[1] == "add" then
				self:add_grp_SO(task_info[2], task_info[3])
			else
				self:remove_grp_SO(task_info[2])
			end
		end
	end

	if self._recurring_grp_SO and not next(self._spawning_groups) then
		for recurring_id, data in pairs(self._recurring_grp_SO) do
			if self:_process_recurring_grp_SO(recurring_id, data) then
				break
			end
		end
	end
end

function GroupAIStateBase:_process_grp_SO(grp_so_id, element)
	local mode = element:value("mode")

	if mode ~= "forced_spawn" then
		self._recurring_grp_SO = self._recurring_grp_SO or {}

		if not self._recurring_grp_SO[mode] then
			self._recurring_grp_SO[mode] = {
				delay_t = 0,
				elements = {}
			}
			self._recurring_grp_SO[mode].interval = self._groupai_tweak_data.besiege.recurring_group_SO[mode].interval
		end

		table.insert(self._recurring_grp_SO[mode].elements, element)

		return
	end

	local spawn_grp_type = element:get_SO_spawn_group_type()
	local grp_objective = element:get_grp_objective()
	local grp_desc = self._groupai_tweak_data.enemy_spawn_groups[spawn_grp_type]

	if not grp_desc then
		debug_pause("[GroupAIStateBase:_process_grp_SO] Inexistent group type:", spawn_grp_type, "element_id:", grp_so_id)

		return
	end
end

function GroupAIStateBase:_process_recurring_grp_SO(recurring_id, data)
	if data.groups then
		local junk_groups

		for group_id, group in pairs(data.groups) do
			if group.has_spawned then
				local is_junk

				if not self._groups[group_id] or self._groups[group_id] ~= group then
					is_junk = true
				end

				if not is_junk then
					is_junk = true

					for u_key, unit_data in pairs(group.units) do
						local objective = unit_data.unit:brain():objective()

						if objective and objective.grp_objective == group.objective then
							is_junk = nil

							break
						end
					end

					if is_junk then
						if group.objective.fail_t then
							if self._t - group.objective.fail_t < self._groupai_tweak_data.besiege.recurring_group_SO[recurring_id].retire_delay then
								is_junk = nil
							end
						else
							group.objective.fail_t = self._t
							is_junk = nil
						end
					end
				end

				if is_junk then
					junk_groups = junk_groups or {}

					table.insert(junk_groups, group_id)
				end
			end
		end

		if junk_groups then
			for _, group_id in ipairs(junk_groups) do
				local group = data.groups[group_id]

				if next(group.units) then
					self:_assign_group_to_retire(group)
				end

				data.groups[group_id] = nil
			end

			if not next(data.groups) then
				data.groups = nil
			end

			data.delay_t = math.max(data.delay_t, self._t + math.lerp(data.interval[1], data.interval[2], math.random()))

			return
		end
	end

	if self._t < data.delay_t then
		return
	end

	local total_w = 0

	for i, element in ipairs(data.elements) do
		total_w = total_w + element:value("base_chance")
	end

	local rand_w = total_w * math.random()
	local element

	for i, test_element in ipairs(data.elements) do
		rand_w = rand_w - test_element:value("base_chance")

		if rand_w <= 0 then
			element = test_element

			break
		end
	end

	local grp_objective = element:get_grp_objective()
	local spawn_group, spawn_group_type = self:_find_spawn_group_near_area(grp_objective.area, self._groupai_tweak_data.besiege.cloaker.groups, element:value("position"), nil, nil)

	if not spawn_group then
		return
	end

	local new_group = self:_spawn_in_group(spawn_group, spawn_group_type, grp_objective, nil)

	if new_group then
		data.groups = data.groups or {}
		data.groups[new_group.id] = new_group
	end

	data.delay_t = self._t + 5

	return new_group and true
end

function GroupAIStateBase:save(save_data)
	local my_save_data = {}

	save_data.group_ai = my_save_data
	my_save_data.control_value = self._control_value
	my_save_data._assault_mode = self._assault_mode
	my_save_data._hunt_mode = self._hunt_mode
	my_save_data._fake_assault_mode = self._fake_assault_mode
	my_save_data._whisper_mode = self._whisper_mode
	my_save_data._bain_state = self._bain_state
	my_save_data._point_of_no_return_timer = self._point_of_no_return_timer
	my_save_data._point_of_no_return_id = self._point_of_no_return_id
	my_save_data._point_of_no_return_tweak_id = self._point_of_no_return_tweak_id
	my_save_data._police_called = self._police_called
	my_save_data._enemy_weapons_hot = self._enemy_weapons_hot

	if self._hostage_headcount > 0 then
		my_save_data.hostage_headcount = self._hostage_headcount
	end

	my_save_data.teams = self._teams
	my_save_data.endscreen_variant = self._endscreen_variant
	my_save_data.failure_variant = self._failure_variant
	my_save_data.assault_number = self._assault_number
	my_save_data.nr_successful_alarm_pager_bluffs = self._nr_successful_alarm_pager_bluffs
end

function GroupAIStateBase:load(load_data)
	local my_load_data = load_data.group_ai

	self._control_value = my_load_data.control_value

	self:_calculate_difficulty_ratio()

	self._hunt_mode = my_load_data._hunt_mode
	self._assault_number = my_load_data.assault_number

	self:sync_assault_mode(my_load_data._assault_mode)
	self:set_fake_assault_mode(my_load_data._fake_assault_mode)
	self:set_whisper_mode(my_load_data._whisper_mode)
	self:set_bain_state(my_load_data._bain_state)
	self:set_point_of_no_return_timer(my_load_data._point_of_no_return_timer, my_load_data._point_of_no_return_id, my_load_data._point_of_no_return_tweak_id)

	if my_load_data.hostage_headcount then
		self:sync_hostage_headcount(my_load_data.hostage_headcount)
	end

	self._police_called = my_load_data._police_called
	self._enemy_weapons_hot = my_load_data._enemy_weapons_hot

	if self._enemy_weapons_hot then
		managers.enemy:set_corpse_disposal_enabled(true)
	end

	self._teams = my_load_data.teams
	self._endscreen_variant = my_load_data.endscreen_variant
	self._failure_variant = my_load_data.failure_variant
	self._nr_successful_alarm_pager_bluffs = my_load_data.nr_successful_alarm_pager_bluffs

	self:_call_listeners("team_def")
	self:set_damage_reduction_buff_hud()
end

function GroupAIStateBase:set_point_of_no_return_timer(time, point_of_no_return_id, point_of_no_return_tweak_id)
	if time == nil or setup:has_queued_exec() then
		return
	end

	self._forbid_drop_in = true

	managers.network.matchmake:set_server_joinable(false)

	if not self._peers_inside_point_of_no_return then
		self._peers_inside_point_of_no_return = {}
	end

	self._point_of_no_return_timer = time
	self._point_of_no_return_id = point_of_no_return_id
	self._point_of_no_return_tweak_id = point_of_no_return_tweak_id
	self._point_of_no_return_areas = nil

	managers.hud:show_point_of_no_return_timer(self._point_of_no_return_tweak_id)
	managers.hud:add_updator("point_of_no_return", callback(self, self, "_update_point_of_no_return"))
end

function GroupAIStateBase:remove_point_of_no_return_timer(point_of_no_return_id)
	if setup:has_queued_exec() then
		return
	end

	if self._point_of_no_return_id == point_of_no_return_id then
		managers.hud:hide_point_of_no_return_timer()
		managers.hud:remove_updator("point_of_no_return")

		self._point_of_no_return_timer = nil
		self._point_of_no_return_id = nil
		self._point_of_no_return_tweak_id = nil
		self._point_of_no_return_areas = nil
		self._peers_inside_point_of_no_return = nil
		self._forbid_drop_in = false

		managers.network.matchmake:set_server_joinable(true)
	else
		Application:error("[GroupAIStateBase:remove_point_of_no_return_timer] Missmatch ids!", "current", self._point_of_no_return_id, "id", point_of_no_return_id)
	end
end

function GroupAIStateBase:get_point_of_no_return_timer()
	return self._point_of_no_return_timer, self._point_of_no_return_id
end

function GroupAIStateBase:sync_point_of_no_return_timer(time, id)
	if setup:has_queued_exec() then
		return
	end

	if self._point_of_no_return_id == id then
		local prev_time = self._point_of_no_return_timer or time

		self._point_of_no_return_timer = time

		local sec = math.max(math.floor(self._point_of_no_return_timer), 0)

		if sec < math.floor(prev_time) then
			managers.hud:flash_point_of_no_return_timer(sec <= 10)
		end

		managers.hud:feed_point_of_no_return_timer(self._point_of_no_return_timer, self._is_inside_point_of_no_return)
	end
end

function GroupAIStateBase:set_is_inside_point_of_no_return(peer_id, is_inside)
	self._peers_inside_point_of_no_return[peer_id] = is_inside
end

function GroupAIStateBase:_update_point_of_no_return(t, dt)
	if setup:has_queued_exec() then
		managers.hud:hide_point_of_no_return_timer()
		managers.hud:remove_updator("point_of_no_return")

		return
	end

	local function get_mission_script_element(id)
		for name, script in pairs(managers.mission:scripts()) do
			if script:element(id) then
				return script:element(id)
			end
		end
	end

	local prev_time = self._point_of_no_return_timer

	self._point_of_no_return_timer = self._point_of_no_return_timer - dt

	local sec = math.floor(self._point_of_no_return_timer)

	if sec < math.floor(prev_time) then
		managers.hud:flash_point_of_no_return_timer(sec <= 10)
	end

	if not self._point_of_no_return_areas then
		self._point_of_no_return_areas = {}

		local element = get_mission_script_element(self._point_of_no_return_id)

		for _, id in ipairs(element._values.elements) do
			local area = get_mission_script_element(id)

			if area then
				table.insert(self._point_of_no_return_areas, area)
			end
		end
	end

	local is_inside = false
	local plr_unit = managers.criminals:character_unit_by_name(managers.criminals:local_character_name())

	if plr_unit and alive(plr_unit) then
		for _, area in ipairs(self._point_of_no_return_areas) do
			for _, shape in ipairs(area._shapes) do
				if shape:is_inside(plr_unit:movement():m_pos()) then
					is_inside = true

					break
				end
			end
		end
	end

	if is_inside ~= self._is_inside_point_of_no_return then
		self._is_inside_point_of_no_return = is_inside

		if not self._is_server then
			managers.network:send_to_host("is_inside_point_of_no_return", is_inside)
		else
			self:set_is_inside_point_of_no_return(managers.network:get_local_peer_id_safe(), is_inside)
		end
	end

	if self._point_of_no_return_timer <= 0 then
		managers.hud:remove_updator("point_of_no_return")

		if not is_inside then
			self._failed_point_of_no_return = true
		end

		if self._is_server then
			if managers.platform:presence() == "Playing" then
				local num_is_inside = 0

				for _, peer_inside in pairs(self._peers_inside_point_of_no_return) do
					num_is_inside = num_is_inside + (peer_inside and 1 or 0)
				end

				if num_is_inside > 0 then
					local num_winners = num_is_inside + self:amount_of_winning_ai_criminals()

					managers.network:send_to_peers("mission_ended", true, num_winners)
					game_state_machine:change_state_by_name("victoryscreen", {
						num_winners = num_winners,
						personal_win = is_inside
					})
				else
					managers.network:send_to_peers("mission_ended", false, 0)
					game_state_machine:change_state_by_name("gameoverscreen")
				end
			end

			local element = get_mission_script_element(self._point_of_no_return_id)

			for _, id in ipairs(element._values.elements) do
				local area = get_mission_script_element(id)

				if area then
					area:execute_on_executed(nil)
				end
			end
		end

		managers.hud:feed_point_of_no_return_timer(0, is_inside)
	else
		managers.hud:feed_point_of_no_return_timer(self._point_of_no_return_timer, is_inside)
	end
end

function GroupAIStateBase:spawn_one_teamAI(is_drop_in, char_name, pos, rotation, start)
	if not managers.groupai:state():team_ai_enabled() or not self._ai_enabled or not managers.criminals:character_taken_by_name(char_name) and managers.criminals:nr_AI_criminals() >= managers.criminals.MAX_NR_TEAM_AI then
		return
	end

	local objective = self:_determine_spawn_objective_for_criminal_AI()

	if objective and objective.type == "follow" then
		local player = objective.follow_unit
		local player_pos = pos or player:position()
		local tracker = player:movement():nav_tracker()
		local spawn_pos = player_pos
		local spawn_rot

		if is_drop_in and not self:whisper_mode() then
			local spawn_fwd = player:movement():m_head_rot():y()

			mvector3.set_z(spawn_fwd, 0)
			mvector3.normalize(spawn_fwd)

			spawn_rot = Rotation(spawn_fwd, math.UP)
			spawn_pos = player_pos

			if not tracker:lost() then
				local search_pos = player_pos - spawn_fwd * 200
				local ray_params = {
					allow_entry = false,
					trace = true,
					tracker_from = tracker,
					pos_to = search_pos
				}
				local ray_hit = managers.navigation:raycast(ray_params)

				if ray_hit then
					spawn_pos = ray_params.trace[1]
				else
					spawn_pos = search_pos
				end
			end
		else
			local session = (start or self:whisper_mode()) and managers.network:session()

			if session then
				local spawn_point = session:get_next_spawn_point()

				spawn_pos = spawn_point.pos_rot[1]
				spawn_rot = spawn_point.pos_rot[2]
			else
				spawn_pos = player_pos
				spawn_rot = rotation
			end

			objective.in_place = true
		end

		local visual_seed = CriminalsManager.get_new_visual_seed()
		local team_id = tweak_data.levels:get_default_team_ID("player")
		local character_name = char_name or managers.criminals:get_free_character_name()
		local ai_character_id = managers.criminals:character_static_data_by_name(character_name).ai_character_id
		local unit_name = Idstring(tweak_data.blackmarket.characters[ai_character_id].npc_unit)
		local loadout = managers.criminals:_reserve_loadout_for(character_name)
		local unit = World:spawn_unit(unit_name, spawn_pos, spawn_rot)

		self:set_unit_teamAI(unit, character_name, team_id, visual_seed, loadout)
		managers.network:send_to_peers_synched("set_unit", unit, character_name, managers.blackmarket:henchman_loadout_string_from_loadout(loadout), 0, 0, tweak_data.levels:get_default_team_ID("player"), visual_seed)
		unit:brain():set_spawn_ai({
			init_state = "idle",
			params = {
				scan = true
			},
			objective = objective
		})

		if player:movement():current_state_name() == "driving" then
			local peer = managers.network:get_peer_by_unit_safe(player)

			if peer then
				local peer_id = peer:id()
				local vehicle_data = managers.player:get_vehicle_for_peer(peer_id)
				local vehicle_unit = vehicle_data and vehicle_data.vehicle_unit
				local vehicle_ext = alive(vehicle_unit) and vehicle_unit:vehicle_driving()

				vehicle_ext:place_team_ai_in_vehicle(unit)
			end
		end

		return unit
	end
end

function GroupAIStateBase:remove_one_teamAI(name_to_remove, replace_with_player)
	local u_key, u_data

	if name_to_remove then
		if not managers.criminals:character_taken_by_name(name_to_remove) and managers.criminals:nr_taken_criminals() >= CriminalsManager.MAX_NR_CRIMINALS then
			return self:remove_one_teamAI(nil, replace_with_player)
		end

		for uk, ud in pairs(self._ai_criminals) do
			if managers.criminals:character_name_by_unit(ud.unit) == name_to_remove then
				u_key, u_data = uk, ud

				break
			end
		end
	else
		u_key, u_data = next(self._ai_criminals)
	end

	local name, unit

	if u_key then
		name = managers.criminals:character_name_by_unit(u_data.unit)
		u_data.status = "removed"

		for key, data in pairs(self._police) do
			data.unit:brain():on_criminal_neutralized(u_key)
		end

		unit = u_data.unit
	elseif not name_to_remove then
		local unit

		for id, data in pairs(managers.criminals._characters) do
			if data.taken and data.data.ai and (not name_to_remove or data.name == name_to_remove) then
				unit = data.unit
				name = data.name
			end
		end

		if not unit then
			return
		end
	else
		name = name_to_remove
	end

	local trade_entry = self:sync_remove_one_teamAI(name, replace_with_player)
	local seat_name

	managers.network:send_to_peers_synched("sync_remove_one_teamAI", name, replace_with_player)

	if alive(unit) then
		local teleported = unit:character_damage():_teleport_carried_bag()

		if not teleported and unit:movement():carrying_bag() then
			unit:movement():throw_bag()
		end

		seat_name = unit:movement().vehicle_seat and unit:movement().vehicle_seat.name

		unit:brain():set_active(false)
		unit:base():set_slot(unit, 0)
		unit:base():unregister()
	end

	return trade_entry, unit, seat_name
end

function GroupAIStateBase:set_unit_teamAI(unit, character_name, team_id, visual_seed, loadout)
	local character = managers.criminals:character_by_name(character_name)

	if not character then
		return
	end

	if not character.taken or not character.data.ai then
		managers.criminals:add_character(character_name, unit, nil, true, loadout)
	else
		managers.criminals:set_unit(character_name, unit, loadout)
	end

	unit:movement():set_character_anim_variables()

	local player_style = loadout and loadout.player_style or managers.blackmarket:get_default_player_style()
	local suit_variation = loadout and loadout.suit_variation or "default"
	local glove_id = loadout and loadout.glove_id or managers.blackmarket:get_default_glove_id()
	local visual_state = {
		armor_id = "level_1",
		armor_skin = "none",
		visual_seed = visual_seed,
		player_style = player_style,
		suit_variation = suit_variation,
		glove_id = glove_id,
		mask_id = character.data.mask_id
	}
	local crim_data = character.data

	self:remove_suit_teamAI(character_name)

	crim_data.current_player_style = visual_state.player_style
	crim_data.current_suit_variation = visual_state.suit_variation
	crim_data.player_style_ready = true

	local new_unit = tweak_data.blackmarket:get_player_style_value(visual_state.player_style, character_name, "third_unit")

	if new_unit then
		local new_unit_ids = Idstring(new_unit)

		crim_data.player_style_unit_ids = new_unit_ids

		if managers.dyn_resource:is_resource_ready(ids_unit, new_unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, true) then
			managers.dyn_resource:load(ids_unit, new_unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, false)
		else
			visual_state.player_style = managers.blackmarket:get_default_player_style()
			visual_state.suit_variation = "default"
			crim_data.player_style_ready = false

			managers.dyn_resource:load(ids_unit, new_unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, callback(self, self, "on_suit_loaded_teamAI", character_name))
		end
	end

	self:remove_gloves_teamAI(character_name)

	crim_data.current_glove_id = visual_state.glove_id
	crim_data.gloves_ready = true

	local new_unit = tweak_data.blackmarket:get_glove_value(visual_state.glove_id, character_name, "unit", player_style, suit_variation)

	if new_unit then
		local new_unit_ids = Idstring(new_unit)

		crim_data.glove_unit_ids = new_unit_ids

		if managers.dyn_resource:is_resource_ready(ids_unit, new_unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, true) then
			managers.dyn_resource:load(ids_unit, new_unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, false)
		else
			visual_state.glove_id = managers.blackmarket:get_default_glove_id()
			crim_data.gloves_ready = false

			managers.dyn_resource:load(ids_unit, new_unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, callback(self, self, "on_gloves_loaded_teamAI", character_name))
		end
	end

	managers.criminals:update_character_visual_state(character_name, visual_state)
end

function GroupAIStateBase:sync_remove_one_teamAI(name, replace_with_player)
	self:remove_suit_teamAI(name)
	self:remove_gloves_teamAI(name)
	managers.criminals:remove_character_by_name(name)

	if replace_with_player then
		return managers.trade:replace_ai_with_player(name, name)
	else
		managers.trade:remove_from_trade(name)

		return true
	end
end

function GroupAIStateBase:update_visual_state_teamAI(character_name)
	local crim_data = managers.criminals:character_data_by_name(character_name)

	if crim_data then
		local should_update_visual_state = true
		local visual_state = {}

		should_update_visual_state = should_update_visual_state and crim_data.player_style_ready
		visual_state.player_style = crim_data.current_player_style
		visual_state.suit_variation = crim_data.current_suit_variation
		should_update_visual_state = should_update_visual_state and crim_data.gloves_ready
		visual_state.glove_id = crim_data.current_glove_id

		if should_update_visual_state then
			managers.criminals:update_character_visual_state(character_name, visual_state)
		end
	end
end

function GroupAIStateBase:remove_suit_teamAI(character_name)
	local crim_data = managers.criminals:character_data_by_name(character_name)

	if crim_data then
		local unit_ids = crim_data.player_style_unit_ids

		if unit_ids then
			managers.dyn_resource:unload(ids_unit, unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, false)
		end

		crim_data.player_style_unit_ids = nil
		crim_data.current_player_style = nil
		crim_data.current_suit_variation = nil
		crim_data.player_style_ready = false
	end
end

function GroupAIStateBase:on_suit_loaded_teamAI(character_name)
	local crim_data = managers.criminals:character_data_by_name(character_name)

	if crim_data and crim_data.current_player_style then
		crim_data.player_style_ready = true

		self:update_visual_state_teamAI(character_name)
	end
end

function GroupAIStateBase:remove_gloves_teamAI(character_name)
	local crim_data = managers.criminals:character_data_by_name(character_name)

	if crim_data then
		local unit_ids = crim_data.glove_unit_ids

		if unit_ids then
			managers.dyn_resource:unload(ids_unit, unit_ids, DynamicResourceManager.DYN_RESOURCES_PACKAGE, false)
		end

		crim_data.glove_unit_ids = nil
		crim_data.current_glove_id = nil
		crim_data.gloves_ready = false
	end
end

function GroupAIStateBase:on_gloves_loaded_teamAI(character_name)
	local crim_data = managers.criminals:character_data_by_name(character_name)

	if crim_data and crim_data.current_glove_id then
		crim_data.gloves_ready = true

		self:update_visual_state_teamAI(character_name)
	end
end

function GroupAIStateBase:fill_criminal_team_with_AI(is_drop_in)
	if managers.navigation:is_data_ready() and self._ai_enabled and managers.groupai:state():team_ai_enabled() then
		local index = 1

		while managers.criminals:nr_taken_criminals() < CriminalsManager.MAX_NR_CRIMINALS and managers.criminals:nr_AI_criminals() < managers.criminals.MAX_NR_TEAM_AI do
			local char_name = managers.criminals:get_team_ai_character(index)

			index = index + 1

			if not self:spawn_one_teamAI(is_drop_in or not not char_name, char_name, nil, nil, true) then
				break
			end
		end
	end
end

function GroupAIStateBase:team_ai_enabled()
	if tweak_data.levels[Global.game_settings.level_id] then
		return Global.game_settings.team_ai and not tweak_data.levels[Global.game_settings.level_id].team_ai_off
	else
		return Global.game_settings.team_ai
	end
end

function GroupAIStateBase:on_civilian_objective_complete(unit, objective)
	local new_objective, so_element

	if objective.followup_objective then
		if not objective.followup_objective.trigger_on then
			new_objective = objective.followup_objective
		else
			new_objective = {
				type = "free",
				followup_objective = objective.followup_objective,
				interrupt_dis = objective.interrupt_dis,
				interrupt_health = objective.interrupt_health
			}
		end
	elseif objective.followup_SO then
		local current_SO_element = objective.followup_SO

		so_element = current_SO_element:choose_followup_SO(unit)
		new_objective = so_element and so_element:get_objective(unit)
	else
		new_objective = {
			is_default = true,
			type = "free"
		}
	end

	objective.fail_clbk = nil

	unit:brain():set_objective(new_objective)

	if objective.complete_clbk then
		objective.complete_clbk(unit)
	end

	if so_element then
		so_element:clbk_objective_administered(unit)
	end
end

function GroupAIStateBase:on_civilian_objective_failed(unit, objective)
	if not alive(unit) then
		return
	end

	local brain_ext = unit:brain()

	if objective ~= brain_ext:objective() then
		return
	end

	if brain_ext:is_tied() then
		brain_ext:on_hostage_move_interaction(nil, "stay")

		local fail_clbk = objective.fail_clbk

		objective.fail_clbk = nil

		if fail_clbk then
			fail_clbk(unit)
		end
	else
		brain_ext:set_objective({
			is_default = true,
			type = "free"
		})
	end
end

function GroupAIStateBase:on_criminal_objective_complete(unit, objective)
	local new_objective, so_element

	if objective.followup_objective then
		if not objective.followup_objective.trigger_on then
			new_objective = objective.followup_objective
		else
			new_objective = self:_determine_objective_for_criminal_AI(unit)

			if new_objective then
				new_objective.followup_objective = objective.followup_objective
			end
		end
	elseif objective.followup_SO then
		local current_SO_element = objective.followup_SO

		so_element = current_SO_element:choose_followup_SO(unit)
		new_objective = so_element and so_element:get_objective(unit)
	else
		new_objective = self:_determine_objective_for_criminal_AI(unit)
	end

	objective.fail_clbk = nil

	unit:brain():set_objective(new_objective)

	if objective.complete_clbk then
		objective.complete_clbk(unit)
	end

	if so_element then
		so_element:clbk_objective_administered(unit)
	end
end

function GroupAIStateBase:on_criminal_objective_failed(unit, objective, no_new_objective)
	local fail_clbk = objective.fail_clbk

	objective.fail_clbk = nil

	if fail_clbk then
		fail_clbk(unit)
	end

	if not no_new_objective then
		unit:brain():set_objective(nil)
	end
end

function GroupAIStateBase:on_criminal_jobless(unit)
	local new_objective = self:_determine_objective_for_criminal_AI(unit)

	if new_objective then
		unit:brain():set_objective(new_objective)
	end
end

function GroupAIStateBase:_determine_spawn_objective_for_criminal_AI()
	local new_objective
	local valid_criminals = {}

	for pl_key, pl_record in pairs(self._player_criminals) do
		if pl_record.status ~= "dead" and managers.network:get_peer_by_unit_safe(pl_record.unit) then
			table.insert(valid_criminals, pl_key)
		end
	end

	if #valid_criminals > 0 then
		local follow_unit = self._player_criminals[valid_criminals[math.random(#valid_criminals)]].unit

		new_objective = {
			is_default = true,
			scan = true,
			type = "follow",
			follow_unit = follow_unit
		}
	end

	return new_objective
end

old_GroupAIStateBase_determine_objective_for_criminal_AI = old_GroupAIStateBase_determine_objective_for_criminal_AI or GroupAIStateBase._determine_objective_for_criminal_AI

function GroupAIStateBase:_determine_objective_for_criminal_AI(unit)
	local objective, closest_dis, closest_record
	local ai_pos = (self._ai_criminals[unit:key()] or self._police[unit:key()]).m_pos

	for pl_key, pl_record in pairs(self._player_criminals) do
		if pl_record.status ~= "dead" then
			local my_dis = mvector3.distance(ai_pos, pl_record.m_pos)

			if not closest_dis or my_dis < closest_dis then
				closest_dis = my_dis
				closest_record = pl_record
			end
		end
	end

	if closest_record then
		objective = {
			is_default = true,
			scan = true,
			type = "follow",
			follow_unit = closest_record.unit
		}
	end

	local ai_pos = (self._ai_criminals[unit:key()] or self._police[unit:key()]).m_pos
	local skip_hostage_trade_time_reset

	if not objective and self:is_ai_trade_possible() then
		local guard_time = managers.trade:get_guard_hostage_time()

		if guard_time > 6 then
			local hostage = managers.trade:get_best_hostage(ai_pos)

			skip_hostage_trade_time_reset = hostage

			if hostage and mvector3.distance(ai_pos, hostage.m_pos) > 1500 then
				self._guard_hostage_trade_time_map = self._guard_hostage_trade_time_map or {}

				local time = Application:time()
				local unit_key = unit:key()
				local last_time = self._guard_hostage_trade_time_map[unit_key]

				if not last_time or time > last_time + 7 then
					self._guard_hostage_trade_time_map[unit_key] = time

					return {
						interrupt_dis = 300,
						scan = true,
						stance = "hos",
						type = "free",
						nav_seg = hostage.tracker:nav_segment()
					}
				end
			end
		end
	end

	if not skip_hostage_trade_time_reset then
		self._guard_hostage_trade_time_map = nil
	end

	return objective
end

function GroupAIStateBase:_coach_last_man_clbk()
	if not self:bain_state() or table.size(self:all_char_criminals()) ~= 1 then
		return
	end

	local voiceline = self:hostage_count() <= 0 and "h40" or "h42"

	managers.dialog:queue_narrator_dialog(voiceline, {})
end

function GroupAIStateBase:set_assault_mode(enabled)
	if self._assault_mode == enabled then
		return
	end

	self._assault_mode = enabled

	self:set_ambience_flag()
	SoundDevice:set_state("wave_flag", enabled and "assault" or "control")
	managers.network:send_to_peers_synched("sync_assault_mode", enabled)
	managers.hud:sync_assault_number(self._assault_number)

	if not enabled then
		self._warned_about_deploy_this_control = nil
		self._warned_about_freed_this_control = nil

		if not Global.game_settings.single_player and table.size(self:all_char_criminals()) == 1 then
			self._coach_clbk = callback(self, self, "_coach_last_man_clbk")

			managers.enemy:add_delayed_clbk("_coach_last_man_clbk", self._coach_clbk, Application:time() + 15)
		end
	end
end

function GroupAIStateBase:sync_assault_mode(enabled)
	if self._assault_mode ~= enabled then
		self._assault_mode = enabled

		self:set_ambience_flag()
		SoundDevice:set_state("wave_flag", enabled and "assault" or "control")
	end
end

function GroupAIStateBase:set_fake_assault_mode(enabled)
	if self._fake_assault_mode ~= enabled then
		self._fake_assault_mode = enabled

		if self._assault_mode ~= enabled or not self._assault_mode then
			self:set_ambience_flag()
			SoundDevice:set_state("wave_flag", enabled and "assault" or "control")
			managers.music:post_event(tweak_data.levels:get_music_event(enabled and "fake_assault" or "control"))
		end
	end
end

function GroupAIStateBase:whisper_mode()
	return self._whisper_mode
end

function GroupAIStateBase:whisper_mode_change_t()
	return self._whisper_mode_change_t
end

function GroupAIStateBase:set_ambience_flag()
	if self._whisper_mode then
		SoundDevice:set_state("ambience_flag", "whisper")
	elseif self._assault_mode or self._fake_assault_mode then
		SoundDevice:set_state("ambience_flag", "assault")
	else
		SoundDevice:set_state("ambience_flag", "control")
	end
end

function GroupAIStateBase:set_whisper_mode(enabled)
	enabled = enabled and true or false

	if enabled == self._whisper_mode then
		return
	end

	self._whisper_mode = enabled
	self._whisper_mode_change_t = TimerManager:game():time()

	self:set_ambience_flag()

	if self._is_server and not enabled and not self._switch_to_not_cool_clbk_id then
		local delay = self._whisper_mode_change_t + 1

		self._switch_to_not_cool_clbk_id = "GroupAI_delayed_not_cool"

		managers.enemy:add_delayed_clbk(self._switch_to_not_cool_clbk_id, callback(self, self, "_clbk_switch_enemies_to_not_cool"), delay)
	end

	self:_call_listeners("whisper_mode", enabled)

	if not enabled then
		self:_clear_criminal_suspicion_data()
	end
end

function GroupAIStateBase:set_stealth_hud_disabled(disabled)
	self._stealth_hud_disabled = disabled

	if disabled then
		self:_clear_criminal_suspicion_data()
	end
end

function GroupAIStateBase:stealth_hud_disabled()
	return self._stealth_hud_disabled
end

function GroupAIStateBase:set_blackscreen_variant(variant)
	self._blackscreen_variant = variant
end

function GroupAIStateBase:blackscreen_variant(variant)
	return self._blackscreen_variant
end

function GroupAIStateBase:set_endscreen_variant(variant)
	self._endscreen_variant = variant
end

function GroupAIStateBase:endscreen_variant(variant)
	return self._endscreen_variant
end

function GroupAIStateBase:set_failure_variant(variant)
	self._failure_variant = variant
end

function GroupAIStateBase:failure_variant(variant)
	return self._failure_variant
end

function GroupAIStateBase:bain_state()
	return self._bain_state
end

function GroupAIStateBase:set_bain_state(enabled)
	self._bain_state = enabled
end

function GroupAIStateBase:set_allow_dropin(enabled)
	self._allow_dropin = enabled

	if self._is_server then
		local session = managers.network:session()

		if session then
			session:chk_server_joinable_state()
		end
	end
end

function GroupAIStateBase:sync_hostage_killed_warning(warning)
	if not self:bain_state() then
		return
	end

	if warning == 1 then
		return managers.dialog:queue_narrator_dialog("c01", {})
	elseif warning == 2 then
		return managers.dialog:queue_narrator_dialog("c02", {})
	elseif warning == 3 then
		return managers.dialog:queue_narrator_dialog("c03", {})
	end
end

function GroupAIStateBase:hostage_killed(killer_unit)
	if not alive(killer_unit) then
		return
	end

	if killer_unit:base() and killer_unit:base().thrower_unit then
		killer_unit = killer_unit:base():thrower_unit()

		if not alive(killer_unit) then
			return
		end
	end

	local key = killer_unit:key()
	local criminal = self._criminals[key]

	if not criminal then
		return
	end

	self._hostages_killed = (self._hostages_killed or 0) + 1

	if not self._hunt_mode then
		if self._hostages_killed >= 1 and not self._hostage_killed_warning_lines then
			if self:sync_hostage_killed_warning(1) then
				managers.network:send_to_peers_synched("sync_hostage_killed_warning", 1)

				self._hostage_killed_warning_lines = 1
			end
		elseif self._hostages_killed >= 3 and self._hostage_killed_warning_lines == 1 then
			if self:sync_hostage_killed_warning(2) then
				managers.network:send_to_peers_synched("sync_hostage_killed_warning", 2)

				self._hostage_killed_warning_lines = 2
			end
		elseif self._hostages_killed >= 7 and self._hostage_killed_warning_lines == 2 and self:sync_hostage_killed_warning(3) then
			managers.network:send_to_peers_synched("sync_hostage_killed_warning", 3)

			self._hostage_killed_warning_lines = 3
		end
	end

	if not criminal.is_deployable then
		local tweak

		if killer_unit:base().is_local_player or killer_unit:base().is_husk_player then
			tweak = tweak_data.player.damage
		else
			tweak = tweak_data.character[killer_unit:base()._tweak_table].damage
		end

		local respawn_penalty = criminal.respawn_penalty or tweak.base_respawn_time_penalty

		criminal.respawn_penalty = respawn_penalty + tweak.respawn_time_penalty
		criminal.hostages_killed = (criminal.hostages_killed or 0) + 1
	end
end

function GroupAIStateBase:set_dropin_hostages_killed(criminal_unit, hostages_killed, respawn_penalty)
	if not alive(criminal_unit) then
		return
	end

	local key = criminal_unit:key()
	local criminal = self._criminals[key]

	if not criminal then
		return
	end

	if not criminal.is_deployable then
		criminal.hostages_killed = hostages_killed or criminal.hostages_killed
		criminal.respawn_penalty = respawn_penalty or criminal.respawn_penalty
	end
end

function GroupAIStateBase:on_AI_criminal_death(criminal_name, unit)
	managers.hint:show_hint("teammate_dead", nil, false, {
		TEAMMATE = unit:base():nick_name()
	})

	if not self._is_server then
		return
	end

	local respawn_penalty = self._criminals[unit:key()].respawn_penalty or tweak_data.character[unit:base()._tweak_table].damage.base_respawn_time_penalty

	managers.trade:on_AI_criminal_death(criminal_name, respawn_penalty, self._criminals[unit:key()].hostages_killed or 0)
	managers.hud:set_ai_stopped(managers.criminals:character_data_by_unit(unit).panel_id, false)
end

function GroupAIStateBase:on_player_criminal_death(peer_id)
	managers.player:transfer_special_equipment(peer_id)

	local unit = managers.network:get_peer_unit_safe(peer_id)

	if not unit then
		return
	end

	local my_peer_id = managers.network:get_local_peer_id_safe()

	if my_peer_id ~= peer_id then
		managers.hint:show_hint("teammate_dead", nil, false, {
			TEAMMATE = unit:base():nick_name()
		})
	end

	if not self._is_server then
		return
	end

	local criminal_name = managers.criminals:character_name_by_peer_id(peer_id)
	local respawn_penalty = self._criminals[unit:key()].respawn_penalty or tweak_data.player.damage.base_respawn_time_penalty

	managers.trade:on_player_criminal_death(criminal_name, respawn_penalty, self._criminals[unit:key()].hostages_killed or 0)
	managers.criminals:on_last_valid_player_spawn_point_updated(unit)
	managers.mission:call_global_event("player_criminal_death")
end

function GroupAIStateBase:all_AI_criminals()
	return self._ai_criminals
end

function GroupAIStateBase:all_player_criminals()
	return self._player_criminals
end

function GroupAIStateBase:all_criminals()
	return self._criminals
end

function GroupAIStateBase:all_char_criminals()
	return self._char_criminals
end

function GroupAIStateBase:amount_of_ai_criminals()
	return table.size(self._ai_criminals)
end

function GroupAIStateBase:num_alive_criminals()
	return table.size(self._criminals)
end

function GroupAIStateBase:num_alive_players()
	return table.size(self._player_criminals)
end

function GroupAIStateBase:amount_of_winning_ai_criminals()
	local amount = 0

	for _, u_data in pairs(self._ai_criminals) do
		if alive(u_data.unit) and not u_data.unit:character_damage():bleed_out() and not u_data.unit:character_damage():fatal() and not u_data.unit:character_damage():arrested() and not u_data.unit:character_damage():dead() then
			amount = amount + 1
		end
	end

	return amount
end

function GroupAIStateBase:fleeing_civilians()
	return self._fleeing_civilians
end

function GroupAIStateBase:all_hostages()
	return self._hostage_keys
end

function GroupAIStateBase:is_a_hostage_within(mvec_pos, radius)
	local units = World:find_units_quick("sphere", mvec_pos, radius, 22)

	return units and #units > 0
end

function GroupAIStateBase:on_criminal_team_AI_enabled_state_changed()
	if Network:is_client() then
		return
	end

	if managers.groupai:state():team_ai_enabled() then
		self:fill_criminal_team_with_AI()
	else
		for i = 1, tweak_data.max_players - 1 do
			self:remove_one_teamAI()
		end
	end
end

function GroupAIStateBase:_draw_enemy_importancies()
	for e_key, e_data in pairs(self._police) do
		local imp = e_data.importance

		while imp > 0 do
			Application:draw_sphere(e_data.m_pos, 50 * imp, 1, 1, 1)

			imp = imp - 1
		end

		if e_data.unit:brain()._important then
			Application:draw_cylinder(e_data.m_pos, e_data.m_pos + math.UP * 300, 35, 0, 1, 0)
		end
	end

	for c_key, c_data in pairs(self._player_criminals) do
		for imp, e_key in ipairs(c_data.important_enemies) do
			local tint = math.clamp(1 - imp / self._nr_important_cops, 0, 1)

			Application:draw_cylinder(self._police[e_key].m_pos, c_data.m_pos, 10, tint, 0, 0, 1 - tint)
		end
	end
end

function GroupAIStateBase:set_importance_weight(u_key, wgt_report)
	if #wgt_report == 0 then
		return
	end

	local t_rem = table.remove
	local t_ins = table.insert
	local max_nr_imp = self._nr_important_cops
	local imp_adj = 0
	local criminals = self._player_criminals
	local cops = self._police

	for i_dis_rep = #wgt_report - 1, 1, -2 do
		local c_key = wgt_report[i_dis_rep]
		local c_dis = wgt_report[i_dis_rep + 1]
		local c_record = criminals[c_key]
		local imp_enemies = c_record.important_enemies
		local imp_dis = c_record.important_dis
		local was_imp

		for i_imp = #imp_enemies, 1, -1 do
			if imp_enemies[i_imp] == u_key then
				table.remove(imp_enemies, i_imp)
				table.remove(imp_dis, i_imp)

				was_imp = true

				break
			end
		end

		local i_imp = #imp_dis

		while i_imp > 0 do
			if c_dis >= imp_dis[i_imp] then
				break
			end

			i_imp = i_imp - 1
		end

		if i_imp < max_nr_imp then
			i_imp = i_imp + 1

			while max_nr_imp <= #imp_enemies do
				local dump_e_key = imp_enemies[#imp_enemies]

				self:_adjust_cop_importance(dump_e_key, -1)
				t_rem(imp_enemies)
				t_rem(imp_dis)
			end

			t_ins(imp_enemies, i_imp, u_key)
			t_ins(imp_dis, i_imp, c_dis)

			if not was_imp then
				imp_adj = imp_adj + 1
			end
		elseif was_imp then
			imp_adj = imp_adj - 1
		end
	end

	if imp_adj ~= 0 then
		self:_adjust_cop_importance(u_key, imp_adj)
	end
end

function GroupAIStateBase:_adjust_cop_importance(e_key, imp_adj)
	local e_data = self._police[e_key]
	local old_imp = e_data.importance

	e_data.importance = old_imp + imp_adj

	if old_imp == 0 or e_data.importance == 0 then
		e_data.unit:brain():set_important(old_imp == 0)
	end
end

function GroupAIStateBase:queue_smoke_grenade(id, detonate_pos, shooter_pos, duration, ignore_control, flashbang, instant)
	self._smoke_grenades = self._smoke_grenades or {}
	self._smoke_grenades[id] = {
		id = id,
		detonate_pos = detonate_pos,
		shooter_pos = shooter_pos,
		duration = duration,
		ignore_control = ignore_control,
		flashbang = flashbang,
		instant = instant
	}
end

function GroupAIStateBase:detonate_queued_smoke_grenades()
	if self._smoke_grenades then
		for id, data in pairs(self._smoke_grenades) do
			if not data.grenade then
				self:detonate_world_smoke_grenade(id, true)
			end
		end
	end
end

function GroupAIStateBase:detonate_world_smoke_grenade(id, sync)
	if not self._smoke_grenades or not self._smoke_grenades[id] then
		Application:error("Could not detonate smoke grenade as it was not queued!", id)

		return
	end

	local data = self._smoke_grenades[id]

	if data.flashbang then
		self._smoke_grenades[id] = nil

		if not next(self._smoke_grenades) then
			self._smoke_grenades = nil
			self._smoke_grenades_idx = nil
		end

		if self._is_server then
			local pos = data.detonate_pos + Vector3(0, 0, 1)
			local rotation = Rotation(math.random() * 360, 0, 0)
			local flash_grenade = World:spawn_unit(Idstring("units/payday2/weapons/wpn_frag_flashbang/wpn_frag_flashbang"), pos, rotation)

			managers.network:send_to_peers_synched("sync_flash_grenade_data", flash_grenade, data.shooter_pos or Vector3(), data.instant and true or false)

			local base_ext = flash_grenade:base()
			local activate_fn = data.instant and "activate_immediately" or "activate"

			base_ext[activate_fn](base_ext, data.shooter_pos, data.duration)
		end
	else
		data.duration = data.duration == 0 and 15 or data.duration

		local rotation = Rotation(math.random() * 360, 0, 0)
		local smoke_grenade = World:spawn_unit(Idstring("units/weapons/smoke_grenade_quick/smoke_grenade_quick"), data.detonate_pos, rotation)
		local base_ext = smoke_grenade:base()
		local activate_fn = data.instant and "activate_immediately" or "activate"

		base_ext[activate_fn](base_ext, data.shooter_pos, data.duration)
		self:teammate_comment(nil, "g40x_any", data.detonate_pos, true, 2000, false)

		data.grenade = smoke_grenade

		self:_update_smoke_end_t(TimerManager:game():time() + data.duration)
	end

	if sync and not data.flashbang and self._is_server then
		managers.network:send_to_peers_synched("sync_smoke_grenade", data.detonate_pos, data.shooter_pos or Vector3(), data.duration, data.flashbang and true or false, data.instant and true or false)
	end
end

function GroupAIStateBase:detonate_smoke_grenade(detonate_pos, shooter_pos, duration, flashbang, instant)
	if not flashbang then
		managers.network:send_to_peers_synched("sync_smoke_grenade", detonate_pos, shooter_pos or Vector3(), duration, flashbang and true or false, instant and true or false)
	end

	self:sync_smoke_grenade(detonate_pos, shooter_pos, duration, flashbang, instant)
end

function GroupAIStateBase:sync_smoke_grenade(detonate_pos, shooter_pos, duration, flashbang, instant)
	self._smoke_grenades = self._smoke_grenades or {}

	local id = #self._smoke_grenades + 1

	self:queue_smoke_grenade(id, detonate_pos, shooter_pos, duration, true, flashbang, instant)
	self:detonate_world_smoke_grenade(id, false)
end

function GroupAIStateBase:spawn_instant_local_smoke_grenade(detonate_pos, duration)
	self:sync_smoke_grenade(detonate_pos, nil, duration, false, false)
end

function GroupAIStateBase:sync_smoke_grenade_kill()
	if self._smoke_grenades then
		local base_ext

		for id, data in pairs(self._smoke_grenades) do
			base_ext = alive(data.grenade) and data.grenade:base()

			if base_ext and base_ext.preemptive_kill then
				base_ext:preemptive_kill()
			end
		end
	end

	self._smoke_end_t = nil
	self._smoke_grenades = nil
	self._smoke_grenades_idx = nil
end

function GroupAIStateBase:_update_smoke_end_t(end_t)
	self._smoke_end_t = self._smoke_end_t and math.max(self._smoke_end_t, end_t) or end_t
end

function GroupAIStateBase:is_smoke_grenade_active()
	return self._smoke_end_t and TimerManager:game():time() < self._smoke_end_t
end

function GroupAIStateBase:detonate_cs_grenade(detonate_pos, shooter_pos, duration, instant)
	managers.network:send_to_peers_synched("sync_cs_grenade", detonate_pos, shooter_pos or Vector3(), duration, instant and true or false)
	self:sync_cs_grenade(detonate_pos, shooter_pos, duration, instant)
end

function GroupAIStateBase:sync_cs_grenade(detonate_pos, shooter_pos, duration, instant)
	if alive(self._cs_grenade) then
		self._cs_grenade:set_slot(0)
	end

	local cs_duration = duration == 0 and 15 or duration
	local rotation = Rotation(math.random() * 360, 0, 0)

	self._cs_grenade = World:spawn_unit(Idstring("units/weapons/cs_grenade_quick/cs_grenade_quick"), detonate_pos, rotation)

	local base_ext = self._cs_grenade:base()
	local activate_fn = instant and "activate_immediately" or "activate"

	base_ext[activate_fn](base_ext, shooter_pos, cs_duration)

	self._cs_end_t = TimerManager:game():time() + cs_duration
end

function GroupAIStateBase:sync_cs_grenade_kill()
	if alive(self._cs_grenade) then
		self._cs_grenade:base():preemptive_kill()
	end

	self._cs_end_t = nil
	self._cs_grenade = nil
end

function GroupAIStateBase:is_cs_grenade_active()
	return self._cs_end_t and TimerManager:game():time() < self._cs_end_t
end

function GroupAIStateBase:_call_listeners(event, params)
	self._listener_holder:call(event, params)
end

function GroupAIStateBase:add_listener(key, events, clbk)
	self._listener_holder:add(key, events, clbk)
end

function GroupAIStateBase:remove_listener(key)
	self._listener_holder:remove(key)
end

function GroupAIStateBase:sync_hostage_headcount(nr_hostages)
	if nr_hostages and nr_hostages > self._hostage_headcount then
		managers.player:captured_hostage()
	end

	if nr_hostages then
		self._hostage_headcount = nr_hostages
	elseif self._is_server then
		managers.network:send_to_peers_synched("sync_hostage_headcount", math.min(self._hostage_headcount, 63))
	end

	if managers.player:has_team_category_upgrade("damage", "hostage_absorption") then
		local hostage_count = math.min(self._hostage_headcount, tweak_data.upgrades.values.team.damage.hostage_absorption_limit)
		local absorption = managers.player:team_upgrade_value("damage", "hostage_absorption", 0) * hostage_count

		managers.player:set_damage_absorption("hostage_absorption", absorption)
	end

	managers.hud:set_control_info({
		nr_hostages = self._hostage_headcount
	})
	self:check_gameover_conditions()
end

function GroupAIStateBase:_set_rescue_state(state)
	do return end

	self._rescue_allowed = state

	local all_civilians = managers.enemy:all_civilians()

	for u_key, civ_data in pairs(all_civilians) do
		civ_data.unit:brain():on_rescue_allowed_state(state)
	end

	for u_key, e_data in pairs(self._police) do
		e_data.unit:brain():on_rescue_allowed_state(state)
	end
end

function GroupAIStateBase:rescue_state()
	return true
end

function GroupAIStateBase:chk_area_leads_to_enemy(start_nav_seg_id, test_nav_seg_id, enemy_is_criminal)
	local enemy_areas = {}

	for c_key, c_data in pairs(enemy_is_criminal and self._criminals or self._police) do
		enemy_areas[c_data.tracker:nav_segment()] = true
	end

	local all_nav_segs = managers.navigation:get_all_nav_segments()
	local found_nav_segs = {
		[start_nav_seg_id] = true,
		[test_nav_seg_id] = true
	}
	local to_search_nav_segs = {
		test_nav_seg_id
	}

	repeat
		local chk_nav_seg_id = table.remove(to_search_nav_segs)
		local chk_nav_seg = all_nav_segs[chk_nav_seg_id]

		if enemy_areas[chk_nav_seg_id] then
			return true
		end

		local neighbours = chk_nav_seg.neighbours

		for neighbour_seg_id, door_list in pairs(neighbours) do
			if not all_nav_segs[neighbour_seg_id].disabled and not found_nav_segs[neighbour_seg_id] then
				found_nav_segs[neighbour_seg_id] = true

				table.insert(to_search_nav_segs, neighbour_seg_id)
			end
		end
	until #to_search_nav_segs == 0
end

function GroupAIStateBase:occasional_event_info(event_type)
	return self._occasional_events[event_type]
end

function GroupAIStateBase:on_occasional_event(event_type)
	local event_data = self._occasional_events[event_type]

	if not event_data then
		event_data = {}
		self._occasional_events[event_type] = event_data
	end

	event_data.count = (event_data.count or 0) + 1
	event_data.last_occurence_t = TimerManager:game():time()
end

function GroupAIStateBase:on_player_spawn_state_set(state_name)
	if state_name ~= "clean" and state_name ~= "mask_off" and state_name ~= "civilian" then
		self:on_player_weapons_hot()
	end
end

function GroupAIStateBase:chk_say_enemy_chatter(unit, unit_pos, chatter_type)
	if unit:sound():speaking(self._t) then
		return
	end

	local chatter_tweak = self._groupai_tweak_data.enemy_chatter[chatter_type]
	local chatter_type_hist = self._enemy_chatter[chatter_type]

	if not chatter_type_hist then
		chatter_type_hist = {
			cooldown_t = 0,
			events = {}
		}
		self._enemy_chatter[chatter_type] = chatter_type_hist
	end

	local t = self._t

	if t < chatter_type_hist.cooldown_t then
		return
	end

	local nr_events_in_area = 0

	for i_event, event_data in pairs(chatter_type_hist.events) do
		if t > event_data.expire_t then
			chatter_type_hist[i_event] = nil
		elseif mvector3.distance(unit_pos, event_data.epicenter) < chatter_tweak.radius then
			if nr_events_in_area == chatter_tweak.max_nr - 1 then
				return
			else
				nr_events_in_area = nr_events_in_area + 1
			end
		end
	end

	local group_requirement = chatter_tweak.group_min

	if group_requirement and group_requirement > 1 then
		local u_data = self._police[unit:key()]
		local nr_in_group = 1

		if u_data.group then
			nr_in_group = u_data.group.size
		end

		if nr_in_group < group_requirement then
			return
		end
	end

	chatter_type_hist.cooldown_t = t + math.lerp(chatter_tweak.interval[1], chatter_tweak.interval[2], math.random())

	local new_event = {
		epicenter = mvector3.copy(unit_pos),
		expire_t = t + math.lerp(chatter_tweak.duration[1], chatter_tweak.duration[2], math.random())
	}

	table.insert(chatter_type_hist.events, new_event)
	unit:sound():say(chatter_tweak.queue, true)

	return true
end

function GroupAIStateBase:chk_say_teamAI_combat_chatter(unit)
	if not self:is_detection_persistent() then
		return
	end

	local drama_amount = self._drama_data.amount
	local frequency_lerp = drama_amount
	local delay_tweak = tweak_data.sound.criminal_sound.combat_callout_delay
	local delay = math.lerp(delay_tweak[1], delay_tweak[2], frequency_lerp)
	local delay_t = self._teamAI_last_combat_chatter_t + delay

	if delay_t > self._t then
		return
	end

	local frequency_lerp_clamp = math.clamp(frequency_lerp^2, 0, 1)
	local chance_tweak = tweak_data.sound.criminal_sound.combat_callout_chance
	local chance = math.lerp(chance_tweak[1], chance_tweak[2], frequency_lerp_clamp)

	if chance < math.random() then
		return
	end

	self._teamAI_last_combat_chatter_t = self._t

	unit:sound():say("g90", true, true)
end

function GroupAIStateBase:_mark_hostage_areas_as_unsafe()
	local all_areas = self._area_data

	for u_key, u_data in pairs(managers.enemy:all_civilians()) do
		if u_data.char_tweak.flee_type == "escape" then
			local area = self:get_area_from_nav_seg_id(u_data.tracker:nav_segment())

			area.is_safe = nil
		end
	end
end

function GroupAIStateBase:on_nav_link_unregistered(element_id)
	local all_ai = {
		self._police,
		self._ai_criminals,
		managers.enemy:all_civilians()
	}

	for _, ai_group in pairs(all_ai) do
		for u_key, u_data in pairs(ai_group) do
			u_data.unit:movement():on_nav_link_unregistered(element_id)
			u_data.unit:brain():on_nav_link_unregistered(element_id)
		end
	end
end

function GroupAIStateBase:chk_allow_drop_in()
	if self._forbid_drop_in or not self._allow_dropin then
		return false
	end

	return true
end

function GroupAIStateBase:_get_anticipation_duration(anticipation_duration_table, is_first)
	local anticipation_duration = anticipation_duration_table[1][1]

	if not is_first then
		local rand = math.random()
		local accumulated_chance = 0

		for i, setting in pairs(anticipation_duration_table) do
			accumulated_chance = accumulated_chance + setting[2]

			if rand <= accumulated_chance then
				anticipation_duration = setting[1]

				break
			end
		end
	end

	return anticipation_duration
end

function GroupAIStateBase:add_preferred_spawn_points(id, spawn_points)
	self:_map_spawn_points_to_respective_areas(id, spawn_points)

	self._spawn_points[id] = spawn_points
end

function GroupAIStateBase:add_preferred_spawn_groups(id, spawn_groups)
	self:_map_spawn_groups_to_respective_areas(id, spawn_groups)

	self._spawn_groups[id] = spawn_groups
end

function GroupAIStateBase:_map_spawn_points_to_respective_areas(id, spawn_points)
	local nav_manager = managers.navigation

	for _, new_spawn_point in ipairs(spawn_points) do
		local pos = new_spawn_point:value("position")
		local interval = new_spawn_point:value("interval")
		local amount = new_spawn_point:get_random_table_value(new_spawn_point:value("amount"))
		local nav_seg = nav_manager:get_nav_seg_from_pos(pos, true)
		local area = self:get_area_from_nav_seg_id(nav_seg)
		local accessibility = new_spawn_point:accessibility()
		local new_spawn_point_data = {
			delay_t = -1,
			id = id,
			pos = pos,
			nav_seg = nav_seg,
			area = area,
			spawn_point = new_spawn_point,
			amount = amount > 0 and amount,
			interval = interval,
			accessibility = accessibility ~= "any" and accessibility
		}
		local area_spawn_points = area.spawn_points

		if area_spawn_points then
			table.insert(area_spawn_points, new_spawn_point_data)
		else
			area_spawn_points = {
				new_spawn_point_data
			}
			area.spawn_points = area_spawn_points
		end
	end
end

function GroupAIStateBase:_map_spawn_groups_to_respective_areas(id, spawn_groups)
	for _, spawn_grp_element in ipairs(spawn_groups) do
		local spawn_points = spawn_grp_element:spawn_points()
		local spawn_group_names = spawn_grp_element:spawn_groups()

		if spawn_points and next(spawn_points) and spawn_group_names and next(spawn_group_names) then
			local new_spawn_group_data, area = self:create_spawn_group(id, spawn_grp_element, spawn_points)
			local area_spawn_groups = area.spawn_groups

			if area_spawn_groups then
				table.insert(area_spawn_groups, new_spawn_group_data)
			else
				area_spawn_groups = {
					new_spawn_group_data
				}
				area.spawn_groups = area_spawn_groups
			end
		end
	end
end

function GroupAIStateBase:create_spawn_group(id, spawn_group, spawn_points)
	local pos = spawn_points[1]:value("position")
	local nav_seg = managers.navigation:get_nav_seg_from_pos(spawn_points[1]:value("position"), true)
	local area = self:get_area_from_nav_seg_id(nav_seg)
	local interval = spawn_group:value("interval")
	local amount = spawn_group:get_random_table_value(spawn_group:value("amount"))

	if amount <= 0 then
		amount = nil
	end

	local new_spawn_group_data = {
		delay_t = -1,
		id = id,
		pos = Vector3(),
		nav_seg = nav_seg,
		area = area,
		mission_element = spawn_group,
		amount = amount,
		interval = interval,
		spawn_pts = {},
		team_id = spawn_group:value("team")
	}
	local nr_elements = 0

	for _, spawn_pt_element in ipairs(spawn_points) do
		local interval = spawn_pt_element:value("interval")
		local amount = spawn_pt_element:get_random_table_value(spawn_pt_element:value("amount"))

		if amount <= 0 then
			amount = nil
		end

		local accessibility = spawn_pt_element:accessibility()
		local sp_data = {
			delay_t = -1,
			pos = spawn_pt_element:value("position"),
			interval = interval,
			amount = amount,
			accessibility = accessibility,
			mission_element = spawn_pt_element
		}

		table.insert(new_spawn_group_data.spawn_pts, sp_data)
		mvector3.add(new_spawn_group_data.pos, spawn_pt_element:value("position"))

		nr_elements = nr_elements + 1
	end

	mvector3.divide(new_spawn_group_data.pos, nr_elements)

	return new_spawn_group_data, area
end

function GroupAIStateBase:_remove_preferred_spawn_point_from_area(area, sp_data)
	if not area.spawn_points then
		return
	end

	for i, sp_data_ in ipairs(area.spawn_points) do
		if sp_data_ == sp_data then
			area.spawn_points[i] = area.spawn_points[#area.spawn_points]

			table.remove(area.spawn_points)

			if not next(area.spawn_points) then
				area.spawn_points = nil
			end

			break
		end
	end
end

function GroupAIStateBase:_remove_preferred_spawn_group_from_area(area, sp_data)
	if not area.spawn_groups then
		return
	end

	for i, sp_data_ in ipairs(area.spawn_groups) do
		if sp_data_ == sp_data then
			area.spawn_groups[i] = area.spawn_groups[#area.spawn_groups]

			table.remove(area.spawn_groups)

			if not next(area.spawn_groups) then
				area.spawn_groups = nil
			end

			break
		end
	end
end

function GroupAIStateBase:remove_preferred_spawn_points(id)
	if self._spawn_points[id] then
		for nav_seg, area_data in pairs(self._area_data) do
			local area_spawn_points = area_data.spawn_points

			if area_spawn_points then
				local i_sp = #area_spawn_points

				while i_sp > 0 do
					local sp_data = area_spawn_points[i_sp]

					if sp_data.id == id then
						area_spawn_points[i_sp] = area_spawn_points[#area_spawn_points]

						table.remove(area_spawn_points)
					end

					i_sp = i_sp - 1
				end

				if not next(area_spawn_points) then
					area_data.spawn_points = nil
				end
			end
		end

		self._spawn_points[id] = nil
	elseif self._spawn_groups[id] then
		for nav_seg, area_data in pairs(self._area_data) do
			local area_spawn_points = area_data.spawn_groups

			if area_spawn_points then
				local i_sp = #area_spawn_points

				while i_sp > 0 do
					local sp_data = area_spawn_points[i_sp]

					if sp_data.id == id then
						area_spawn_points[i_sp] = area_spawn_points[#area_spawn_points]

						table.remove(area_spawn_points)
					end

					i_sp = i_sp - 1
				end

				if not next(area_spawn_points) then
					area_data.spawn_groups = nil
				end
			end
		end

		self._spawn_groups[id] = nil
	end
end

function GroupAIStateBase:register_AI_attention_object(unit, handler, nav_tracker, team, SO_access)
	self._attention_objects.all[unit:key()] = {
		unit = unit,
		handler = handler,
		nav_tracker = nav_tracker,
		team = team,
		SO_access = SO_access
	}

	self:on_AI_attention_changed(unit:key())
end

function GroupAIStateBase:on_AI_attention_changed(unit_key)
	local att_info = self._attention_objects.all[unit_key]

	for cat_filter, list in pairs(self._attention_objects) do
		if cat_filter ~= "all" then
			local cat_filter_num = managers.navigation:convert_access_filter_to_number({
				cat_filter
			})

			if not att_info or att_info.handler:get_attention(cat_filter_num, nil, nil, nil) then
				list[unit_key] = att_info
			else
				list[unit_key] = nil
			end
		end
	end
end

function GroupAIStateBase:unregister_AI_attention_object(unit_key)
	for cat_filter, list in pairs(self._attention_objects) do
		list[unit_key] = nil
	end
end

function GroupAIStateBase:get_all_AI_attention_objects()
	return self._attention_objects.all
end

function GroupAIStateBase:get_AI_attention_objects_by_filter(filter)
	if not self._attention_objects[filter] then
		local filter_num = managers.navigation:convert_access_filter_to_number({
			filter
		})
		local new_attention_set = {}

		for u_key, attention_info in pairs(self._attention_objects.all) do
			if attention_info.handler:get_attention(filter_num, nil, nil, nil) then
				new_attention_set[u_key] = attention_info
			end
		end

		self._attention_objects[filter] = new_attention_set
	end

	return self._attention_objects[filter]
end

function GroupAIStateBase:_get_new_group_id(group_type)
	local all_groups = self._groups
	local i = 1
	local id

	repeat
		id = group_type .. tostring(i)
		i = i + 1
	until not all_groups[id]

	return id
end

function GroupAIStateBase:_create_group(group_desc)
	local id = self:_get_new_group_id(group_desc.type)
	local all_groups = self._groups
	local group = {
		casualties = 0,
		has_spawned = false,
		size = 0,
		id = id,
		type = group_desc.type,
		units = {},
		initial_size = group_desc.size
	}

	all_groups[id] = group

	return group
end

function GroupAIStateBase:_remove_group_member(group, u_key, is_casualty)
	if group.size <= 1 and group.has_spawned then
		local respawn_data = group.respawn_data

		if respawn_data then
			respawn_data.needs_spawn = true
			respawn_data.timer = TimerManager:game():time() + respawn_data.tweak_data.spawn_cooldown

			if respawn_data.respawning_units then
				respawn_data.respawning_units = nil
			end
		end

		self._groups[group.id] = nil

		return true
	end

	group.size = group.size - 1

	if is_casualty then
		group.casualties = group.casualties + 1

		local respawn_data = group.respawn_data

		if respawn_data and respawn_data.units_to_respawn then
			local u_data = group.units[u_key]
			local unit_name = u_data.unit:name()
			local respawning_data, category

			for idx, data in ipairs(respawn_data.units_to_respawn) do
				category = data.units_lookup[unit_name:key()]

				if category then
					respawning_data = respawn_data.units_to_respawn[idx]

					break
				end
			end

			if respawning_data then
				respawn_data.respawning_units = respawn_data.respawning_units or {}
				respawn_data.respawning_units[group.type] = {
					timer = TimerManager:game():time() + respawning_data.cooldown,
					name = unit_name,
					team_id = group.team and group.team.id or "law1",
					category = category
				}
			end
		end
	end

	if group.leader_key == u_key then
		u_data.leader_key = nil
	end

	group.units[u_key] = nil
end

function GroupAIStateBase:unit_leave_group(unit, is_casualty)
	if alive(unit) then
		local brain = unit:brain()
		local group = brain._logic_data.group

		self:_remove_group_member(group, unit:key(), is_casualty)
		brain:set_group(nil)
	end
end

function GroupAIStateBase:_add_group_member(group, u_key)
	group.size = group.size + 1

	local u_data = self._police[u_key]

	u_data.group = group
	group.units[u_key] = u_data

	if not group.leader_key and u_data.char_tweak.leader then
		u_data.leader_key = u_key
	end

	u_data.unit:movement():set_team(group.team)
	u_data.unit:brain():set_group(group)
end

function GroupAIStateBase:add_area(area_id, nav_segs, area_pos)
	if not area_id or not nav_segs then
		return
	end

	area_id = tostring(area_id)

	local all_areas = self._area_data

	if all_areas[area_id] then
		return
	end

	local all_nav_segs = managers.navigation:get_all_nav_segments()
	local new_area = self:_empty_area_data()

	new_area.id = area_id
	new_area.pos = area_pos
	new_area.pos_nav_seg = managers.navigation:get_nav_seg_from_pos(area_pos, true)

	for _, seg_id in ipairs(nav_segs) do
		seg_id = tostring(seg_id)
		new_area.nav_segs[seg_id] = true
		self._nav_seg_to_area_map[seg_id] = new_area

		local old_area = all_areas[seg_id]

		if old_area then
			local neighbours = old_area.neighbours

			all_areas[seg_id] = nil

			for _, neighbour_area in pairs(neighbours) do
				neighbour_area.neighbours[seg_id] = nil
			end
		end

		local nav_seg = all_nav_segs[seg_id]

		if not nav_seg then
			debug_pause("[GroupAIStateBase:add_area] area", area_id, "includes removed nav_segment", seg_id)
		elseif not nav_seg.disabled then
			for neighbour_seg_id, door_list in pairs(nav_seg.neighbours) do
				local neighbour_nav_seg = all_nav_segs[neighbour_seg_id]

				if neighbour_nav_seg and not neighbour_nav_seg.disabled then
					for other_area_id, other_area in pairs(all_areas) do
						if other_area.nav_segs[neighbour_seg_id] then
							new_area.neighbours[other_area_id] = other_area

							if neighbour_nav_seg.neighbours[seg_id] then
								other_area.neighbours[new_area.id] = new_area
							end
						end
					end
				end
			end
		end
	end

	all_areas[area_id] = new_area
end

function GroupAIStateBase:_empty_area_data()
	return {
		police = {
			units = {}
		},
		criminal = {
			units = {}
		},
		factors = {},
		neighbours = {},
		nav_segs = {}
	}
end

function GroupAIStateBase:_create_area_data()
	local all_areas = {}

	self._area_data = all_areas

	local all_nav_segs = managers.navigation:get_all_nav_segments()
	local nav_seg_to_area_map = {}

	self._nav_seg_to_area_map = nav_seg_to_area_map

	for seg_id, nav_seg in pairs(all_nav_segs) do
		local new_area = self:_empty_area_data()

		new_area.nav_segs[seg_id] = true
		new_area.id = seg_id
		new_area.pos = nav_seg.pos
		new_area.pos_nav_seg = seg_id

		if not nav_seg.disabled then
			local seg_neighbours = nav_seg.neighbours
			local area_neighbours = new_area.neighbours

			for other_nav_seg_id, door_list in pairs(seg_neighbours) do
				local other_nav_seg = all_nav_segs[other_nav_seg_id]

				if not other_nav_seg.disabled then
					for other_area_id, other_area in pairs(all_areas) do
						if other_area.nav_segs[other_nav_seg_id] then
							new_area.neighbours[other_area_id] = other_area

							if other_nav_seg.neighbours[seg_id] then
								other_area.neighbours[new_area.id] = new_area
							end
						end
					end
				end
			end
		end

		all_areas[seg_id] = new_area
		nav_seg_to_area_map[seg_id] = new_area
	end
end

function GroupAIStateBase:get_area_from_nav_seg_id(nav_seg_id)
	if not self._nav_seg_to_area_map[nav_seg_id] then
		debug_pause("[GroupAIStateBase:get_area_from_nav_seg_id]", nav_seg_id, inspect(self._nav_seg_to_area_map))
	end

	return self._nav_seg_to_area_map[nav_seg_id]
end

function GroupAIStateBase:get_areas_from_nav_seg_id(nav_seg_id)
	local areas = {}

	for area_id, area in pairs(self._area_data) do
		if area.nav_segs[nav_seg_id] then
			table.insert(areas, area)
		end
	end

	return areas
end

function GroupAIStateBase.get_nav_seg_id_from_area(area)
	local all_nav_segs = managers.navigation:get_all_nav_segments()

	for nav_seg_id, _ in pairs(area.nav_segs) do
		if not all_nav_segs[nav_seg_id].disabled then
			return nav_seg_id
		end
	end

	debug_pause("[GroupAIStateBase:get_nav_seg_id_from_area] area\n", inspect(area))

	return table.random_key(area.nav_segs)
end

function GroupAIStateBase:is_area_safe(area)
	for u_key, u_data in pairs(self._criminals) do
		if area.nav_segs[u_data.tracker:nav_segment()] then
			return
		end
	end

	return true
end

function GroupAIStateBase:is_area_safe_assault(area)
	for u_key, u_data in pairs(self._criminals) do
		if not u_data.is_deployable and area.nav_segs[u_data.tracker:nav_segment()] then
			return
		end
	end

	return true
end

function GroupAIStateBase:is_nav_seg_safe(nav_seg)
	local area = self:get_area_from_nav_seg_id(nav_seg)

	return self:is_area_safe(area)
end

function GroupAIStateBase:_on_area_safety_status(area, event)
	if self:whisper_mode() then
		return
	end

	local safe = area.is_safe
	local unit_data = self._police

	for u_key, _ in pairs(area.police.units) do
		local unit = unit_data[u_key].unit

		unit:brain():on_area_safety(area, safe, event)
	end

	for other_area_id, other_area in pairs(area.neighbours) do
		for u_key, _ in pairs(other_area.police.units) do
			local unit = unit_data[u_key].unit

			unit:brain():on_area_safety(self.get_nav_seg_id_from_area(area), safe, event)
		end
	end
end

function GroupAIStateBase:on_nav_segment_state_change(changed_seg_id, state)
	local all_nav_segs = managers.navigation:get_all_nav_segments()
	local changed_seg = all_nav_segs[changed_seg_id]
	local changed_seg_neighbours = changed_seg.neighbours

	for area_id, area in pairs(self._area_data) do
		if area.nav_segs[changed_seg_id] then
			if state then
				for neighbour_seg_id, door_list in pairs(changed_seg_neighbours) do
					local neighbour_nav_seg = all_nav_segs[neighbour_seg_id]

					if not neighbour_nav_seg.disabled then
						for other_area_id, other_area in pairs(self._area_data) do
							if other_area_id ~= area_id and other_area.nav_segs[neighbour_seg_id] then
								area.neighbours[other_area_id] = other_area

								if neighbour_nav_seg.neighbours[changed_seg_id] then
									other_area.neighbours[area_id] = area
								end
							end
						end
					end
				end
			else
				for other_area_id, other_area in pairs(area.neighbours) do
					other_area.neighbours[area_id] = nil
				end

				area.neighbours = {}

				for seg_id, _ in pairs(area.nav_segs) do
					if not all_nav_segs[seg_id].disabled then
						local nav_seg_neighbours = all_nav_segs[seg_id].neighbours

						for other_nav_seg_id, door_list in pairs(nav_seg_neighbours) do
							local other_nav_seg = all_nav_segs[other_nav_seg_id]

							if not other_nav_seg.disabled then
								for other_area_id, other_area in pairs(self._area_data) do
									if other_area_id ~= area_id and other_area.nav_segs[other_nav_seg_id] then
										area.neighbours[other_area_id] = other_area

										if other_nav_seg.neighbours[seg_id] then
											other_area.neighbours[area_id] = area
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

function GroupAIStateBase:on_nav_seg_neighbour_state(start_seg_id, end_seg_id, state)
	local all_nav_segs = managers.navigation:get_all_nav_segments()

	for area_id, area in pairs(self._area_data) do
		if area.nav_segs[start_seg_id] then
			for other_area_id, other_area in pairs(area.neighbours) do
				other_area.neighbours[area_id] = nil
			end

			area.neighbours = {}

			for seg_id, _ in pairs(area.nav_segs) do
				if not all_nav_segs[seg_id].disabled then
					local nav_seg_neighbours = all_nav_segs[seg_id].neighbours

					for other_nav_seg_id, door_list in pairs(nav_seg_neighbours) do
						local other_nav_seg = all_nav_segs[other_nav_seg_id]

						if not other_nav_seg.disabled then
							for other_area_id, other_area in pairs(self._area_data) do
								if other_area_id ~= area_id and other_area.nav_segs[other_nav_seg_id] then
									area.neighbours[other_area_id] = other_area

									if other_nav_seg.neighbours[seg_id] then
										other_area.neighbours[area_id] = area
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

function GroupAIStateBase:set_enemy_assigned(area, unit_key)
	local u_data = self._police[unit_key]

	if u_data.assigned_area then
		u_data.assigned_area.police.units[unit_key] = nil
	end

	if area then
		area.police.units[unit_key] = u_data
		u_data.assigned_area = area
	else
		u_data.assigned_area = nil
	end
end

function GroupAIStateBase.clone_objective(objective)
	local cmpl_clbk = objective.complete_clbk
	local fail_clbk = objective.fail_clbk
	local act_start_clbk = objective.action_start_clbk
	local ver_clbk = objective.verification_clbk
	local area = objective.area
	local followup_SO = objective.followup_SO
	local grp_objective = objective.grp_objective
	local followup_objective = objective.followup_objective
	local element = objective.element

	objective.complete_clbk = nil
	objective.fail_clbk = nil
	objective.action_start_clbk = nil
	objective.verification_clbk = nil
	objective.area = nil
	objective.followup_SO = nil
	objective.grp_objective = nil
	objective.followup_objective = nil
	objective.element = nil

	local new_objective = deep_clone(objective)

	objective.complete_clbk = cmpl_clbk
	objective.fail_clbk = fail_clbk
	objective.action_start_clbk = act_start_clbk
	objective.verification_clbk = ver_clbk
	objective.area = area
	objective.followup_SO = followup_SO
	objective.grp_objective = grp_objective
	objective.followup_objective = followup_objective
	objective.element = element
	new_objective.complete_clbk = cmpl_clbk
	new_objective.fail_clbk = fail_clbk
	new_objective.action_start_clbk = act_start_clbk
	new_objective.verification_clbk = ver_clbk
	new_objective.area = area
	new_objective.followup_SO = followup_SO
	new_objective.grp_objective = grp_objective
	new_objective.followup_objective = followup_objective
	new_objective.element = element

	return new_objective
end

function GroupAIStateBase:convert_hostage_to_criminal(unit, peer_unit)
	local player_unit = peer_unit or managers.player:player_unit()

	if not alive(player_unit) or not self._criminals[player_unit:key()] then
		return
	end

	if not alive(unit) then
		return
	end

	local u_key = unit:key()
	local u_data = self._police[u_key]

	if not u_data then
		return
	end

	local minions = self._criminals[player_unit:key()].minions or {}

	self._criminals[player_unit:key()].minions = minions

	local max_minions = 0

	if peer_unit then
		max_minions = peer_unit:base():upgrade_value("player", "convert_enemies_max_minions") or 0
	else
		max_minions = managers.player:upgrade_value("player", "convert_enemies_max_minions", 0)
	end

	Application:debug("GroupAIStateBase:convert_hostage_to_criminal", "Player", player_unit, "Minions: ", table.size(minions) .. "/" .. max_minions)

	if alive(self._converted_police[u_key]) or max_minions <= table.size(minions) then
		local peer = managers.network:get_peer_by_unit_safe(player_unit)

		if peer then
			if peer:id() == managers.network:get_local_peer_id_safe() then
				managers.hint:show_hint("convert_enemy_failed")
			else
				managers.network:send_to_peer(peer, "sync_show_hint", "convert_enemy_failed")
			end
		end

		return
	end

	local group = u_data.group

	u_data.group = nil

	if group then
		self:_remove_group_member(group, u_key, nil)
	end

	self:set_enemy_assigned(nil, u_key)

	u_data.is_converted = true

	unit:brain():convert_to_criminal(peer_unit)

	local clbk_key = "Converted" .. tostring(player_unit:key())

	u_data.minion_death_clbk_key = clbk_key
	u_data.minion_destroyed_clbk_key = clbk_key

	unit:character_damage():add_listener(clbk_key, {
		"death"
	}, callback(self, self, "clbk_minion_dies", player_unit:key()))
	unit:base():add_destroy_listener(clbk_key, callback(self, self, "clbk_minion_destroyed", player_unit:key()))

	if not unit:contour() then
		debug_pause_unit(unit, "[GroupAIStateBase:convert_hostage_to_criminal]: Unit doesn't have Contour Extension")
	end

	unit:contour():add("friendly", nil, nil, not peer_unit and tweak_data.contour.character.friendly_minion_color)

	u_data.so_access = unit:brain():SO_access()

	self:_set_converted_police(u_key, unit, player_unit)

	minions[u_key] = u_data

	unit:movement():set_team(self._teams.converted_enemy)

	local convert_enemies_health_multiplier_level = 0
	local passive_convert_enemies_health_multiplier_level = 0

	if alive(peer_unit) then
		convert_enemies_health_multiplier_level = peer_unit:base():upgrade_level("player", "convert_enemies_health_multiplier") or 0
		passive_convert_enemies_health_multiplier_level = peer_unit:base():upgrade_level("player", "passive_convert_enemies_health_multiplier") or 0
	else
		convert_enemies_health_multiplier_level = managers.player:upgrade_level("player", "convert_enemies_health_multiplier")
		passive_convert_enemies_health_multiplier_level = managers.player:upgrade_level("player", "passive_convert_enemies_health_multiplier")
	end

	local owner_peer = managers.network:get_peer_by_unit_safe(player_unit)
	local owner_peer_id = owner_peer and owner_peer:id() or 1

	managers.network:send_to_peers_synched("mark_minion", unit, owner_peer_id, convert_enemies_health_multiplier_level, passive_convert_enemies_health_multiplier_level)

	if not peer_unit then
		managers.player:count_up_player_minions()
	end

	managers.modifiers:run_func("OnMinionAdded")
end

function GroupAIStateBase:clbk_minion_destroyed(player_key, minion_unit)
	local minion_key = minion_unit:key()
	local owner_data = self._player_criminals[player_key]

	if not owner_data then
		return
	end

	local minion_data = owner_data.minions[minion_key]

	minion_data.minion_destroyed_clbk_key = nil

	self:remove_minion(minion_key, player_key)
end

function GroupAIStateBase:clbk_minion_dies(player_key, minion_unit, damage_info)
	if not self._criminals[player_key] then
		Application:error("GroupAIStateBase:clbk_minion_dies", "Minion dies, but master do not exist", player_key, minion_unit:key(), inspect(damage_info))

		return
	end

	if not self._criminals[player_key].minions then
		Application:error("GroupAIStateBase:clbk_minion_dies", "Master of minion do not have any minions", player_key, minion_unit:key(), inspect(damage_info))

		return
	end

	if not self._criminals[player_key].minions[minion_unit:key()] then
		Application:error("GroupAIStateBase:clbk_minion_dies", "Master does not have this minion", player_key, minion_unit:key(), inspect(damage_info))

		return
	end

	local minion_key = minion_unit:key()
	local owner_data = self._player_criminals[player_key]
	local minion_data = owner_data.minions[minion_key]

	minion_data.minion_death_clbk_key = nil

	self:remove_minion(minion_key, player_key)
end

function GroupAIStateBase:remove_minion(minion_key, player_key)
	local minion_unit = self._converted_police[minion_key]

	if not minion_unit then
		return
	end

	if self._is_server then
		managers.network:send_to_peers("remove_minion", minion_unit)
	end

	if not player_key then
		for u_key, u_data in pairs(self._player_criminals) do
			if u_data.minions and u_data.minions[minion_key] then
				player_key = u_key

				break
			end
		end

		if not player_key then
			debug_pause_unit(minion_unit, "[GroupAIStateBase:remove_minion] could not find minion owner", minion_unit)
		end
	end

	local owner_data = self._player_criminals[player_key]
	local minion_data = owner_data.minions[minion_key]

	if minion_data.minion_death_clbk_key then
		minion_unit:character_damage():remove_listener(minion_data.minion_death_clbk_key)

		minion_data.minion_death_clbk_key = nil
	end

	if minion_data.minion_destroyed_clbk_key then
		minion_unit:base():remove_destroy_listener(minion_data.minion_destroyed_clbk_key)

		minion_data.minion_destroyed_clbk_key = nil
	end

	self:_set_converted_police(minion_key, nil)

	self._criminals[player_key].minions[minion_key] = nil

	if not next(self._criminals[player_key].minions) then
		self._criminals[player_key].minions = nil
	end

	local peer = managers.network:get_peer_by_unit_key_safe(player_key)

	if peer then
		if peer:id() == managers.network:get_local_peer_id_safe() then
			managers.player:count_down_player_minions()
		else
			managers.network:send_to_peer(peer, "count_down_player_minions")
		end
	end

	managers.modifiers:run_func("OnMinionRemoved")
end

function GroupAIStateBase:check_converted_achievements()
	local converted_enemies = {}

	for key, unit in pairs(self._converted_police or {}) do
		if alive(unit) and unit:character_damage() and unit:character_damage().dead and not unit:character_damage():dead() then
			table.insert(converted_enemies, unit)
		end
	end

	local filtered_list
	local level_id = managers.job:has_active_job() and managers.job:current_level_id() or ""
	local level_pass, count_pass, difficulty_pass, all_pass

	for id, achievement_data in pairs(tweak_data.achievement.convert_enemies) do
		filtered_list = converted_enemies

		if achievement_data.unit_filter_list then
			local function filter_function(unit)
				return table.contains(achievement_data.unit_filter_list, unit:name())
			end

			filtered_list = table.filter_list(converted_enemies, filter_function)
		end

		level_pass = not achievement_data.level_id or level_id == achievement_data.level_id
		count_pass = not achievement_data.count or #filtered_list >= achievement_data.count
		difficulty_pass = not achievement_data.difficulty or table.contains(achievement_data.difficulty, Global.game_settings.difficulty)
		all_pass = level_pass and count_pass and difficulty_pass

		if all_pass then
			managers.achievment:award(achievement_data.award)
		end
	end
end

function GroupAIStateBase:_set_converted_police(u_key, unit, owner_unit)
	self._converted_police[u_key] = unit

	self:check_converted_achievements()

	if not unit then
		self:check_gameover_conditions()
	end

	if unit then
		managers.player:send_message("cop_converted", nil, unit, owner_unit)
	end
end

function GroupAIStateBase:sync_converted_enemy(converted_enemy, owner_peer_id)
	local u_data = self._police[converted_enemy:key()]

	if not u_data then
		return
	end

	local owner_unit = managers.criminals:character_unit_by_peer_id(owner_peer_id)

	self:_set_converted_police(converted_enemy:key(), converted_enemy, owner_unit)

	u_data.is_converted = true
end

function GroupAIStateBase:chk_enemy_calling_in_area(area, except_key)
	local area_nav_segs = area.nav_segs

	for u_key, u_data in pairs(self._police) do
		if except_key ~= u_key and area_nav_segs[u_data.tracker:nav_segment()] and u_data.unit:brain()._current_logic_name == "arrest" then
			return true
		end
	end
end

function GroupAIStateBase:_chk_spawn_point_camped(spawn_point, unit_pos)
	if not spawn_point then
		return
	end

	local spawn_pos = spawn_point:value("position")
	local distance = mvector3.distance(spawn_pos, unit_pos)
	local z_distance = math.abs(spawn_pos.z - unit_pos.z)

	if distance > self._groupai_tweak_data.ai_spawn_camp_distance or z_distance > self._groupai_tweak_data.ai_spawn_camp_z_distance then
		return
	end

	local delay = self:_get_balancing_multiplier(self._groupai_tweak_data.ai_spawn_camp_added_delay)

	for area_id, area_data in pairs(self._area_data) do
		local area_spawn_points = area_data.spawn_points

		if area_spawn_points then
			for _, sp_data in ipairs(area_spawn_points) do
				if sp_data.spawn_point == spawn_point then
					sp_data.delay_t = math.max(sp_data.delay_t, self._t + delay)

					local id = spawn_point:id()

					if self._spawn_group_timers[id] then
						self._spawn_group_timers[id] = self._spawn_group_timers[id] + delay

						print("CAMPER")

						return
					end
				end
			end
		end

		local area_spawn_groups = area_data.spawn_groups

		if area_spawn_groups then
			for _, sp_data in ipairs(area_spawn_groups) do
				if sp_data.spawn_pts then
					for _, spawn_pt in ipairs(sp_data.spawn_pts) do
						if spawn_pt.mission_element == spawn_point then
							sp_data.delay_t = math.max(sp_data.delay_t, self._t + delay)

							local id = sp_data.mission_element:id()

							if self._spawn_group_timers[id] then
								self._spawn_group_timers[id] = self._spawn_group_timers[id] + delay

								print("CAMPER")

								return
							end
						end
					end
				end
			end
		end
	end
end

function GroupAIStateBase:register_security_camera(unit, state)
	self._security_cameras[unit:key()] = state and unit or nil
end

function GroupAIStateBase:register_ecm_jammer(unit, jam_settings)
	if not self._is_server then
		return
	end

	local was_jammer_active = next(self._ecm_jammers) and true or false

	self._ecm_jammers[unit:key()] = jam_settings and {
		unit = unit,
		settings = jam_settings
	} or nil

	local is_jammer_active = next(self._ecm_jammers) and true or false

	if was_jammer_active then
		if not is_jammer_active then
			managers.mission:call_global_event("ecm_jammer_off", unit)
		end
	elseif is_jammer_active then
		managers.mission:call_global_event("ecm_jammer_on", unit)
	end
end

function GroupAIStateBase:is_ecm_jammer_active(medium)
	for u_key, data in pairs(self._ecm_jammers) do
		if data.settings[medium] then
			return true
		end
	end
end

function GroupAIStateBase:_init_unit_type_filters()
	local nav_manager = managers.navigation
	local convert_f = nav_manager.convert_access_filter_to_number
	local civ_filter = {
		"civ_male",
		"civ_female"
	}

	civ_filter = convert_f(nav_manager, civ_filter)

	local law_enforcer_filter = {
		"security",
		"cop",
		"fbi",
		"swat",
		"murky",
		"sniper",
		"spooc",
		"shield",
		"tank",
		"taser"
	}

	law_enforcer_filter = convert_f(nav_manager, law_enforcer_filter)

	local gangster_filter = {
		"gangster"
	}

	gangster_filter = convert_f(nav_manager, gangster_filter)

	local all_enemy_filter = {
		"gangster",
		"security",
		"cop",
		"fbi",
		"swat",
		"murky",
		"sniper",
		"spooc",
		"shield",
		"tank",
		"taser"
	}

	all_enemy_filter = convert_f(nav_manager, all_enemy_filter)

	local criminal_filter = {
		"teamAI1",
		"teamAI2",
		"teamAI3",
		"teamAI4"
	}

	criminal_filter = convert_f(nav_manager, criminal_filter)

	local criminals_and_enemies_filter = {
		"gangster",
		"security",
		"cop",
		"fbi",
		"swat",
		"murky",
		"sniper",
		"spooc",
		"shield",
		"tank",
		"taser",
		"teamAI1",
		"teamAI2",
		"teamAI3",
		"teamAI4"
	}

	criminals_and_enemies_filter = convert_f(nav_manager, criminals_and_enemies_filter)

	local criminals_enemies_civilians_filter = {
		"civ_male",
		"civ_female",
		"gangster",
		"security",
		"cop",
		"fbi",
		"swat",
		"murky",
		"sniper",
		"spooc",
		"shield",
		"tank",
		"taser",
		"teamAI1",
		"teamAI2",
		"teamAI3",
		"teamAI4"
	}

	criminals_enemies_civilians_filter = convert_f(nav_manager, criminals_enemies_civilians_filter)

	local civilians_enemies_filter = {
		"civ_male",
		"civ_female",
		"gangster",
		"security",
		"cop",
		"fbi",
		"swat",
		"murky",
		"sniper",
		"spooc",
		"shield",
		"tank",
		"taser"
	}

	civilians_enemies_filter = convert_f(nav_manager, civilians_enemies_filter)

	local combatant_filter = {
		"gangster",
		"security",
		"cop",
		"fbi",
		"swat",
		"murky",
		"sniper",
		"spooc",
		"shield",
		"tank",
		"taser",
		"teamAI1",
		"teamAI2",
		"teamAI3",
		"teamAI4"
	}

	combatant_filter = convert_f(nav_manager, combatant_filter)

	local non_combatant_filter = {
		"civ_male",
		"civ_female"
	}

	non_combatant_filter = convert_f(nav_manager, non_combatant_filter)

	local murderer_filter = {
		"gangster"
	}

	murderer_filter = convert_f(nav_manager, murderer_filter)

	local all_filter = convert_f(nav_manager, managers.navigation.ACCESS_FLAGS)

	self._unit_type_filter = {
		none = 0,
		all = all_filter,
		civilian = civ_filter,
		law_enforcer = law_enforcer_filter,
		gangster = gangster_filter,
		all_enemy = all_enemy_filter,
		criminal = criminal_filter,
		criminals_and_enemies = criminals_and_enemies_filter,
		civilians_enemies = civilians_enemies_filter,
		criminals_enemies_civilians = criminals_enemies_civilians_filter,
		combatant = combatant_filter,
		non_combatant = non_combatant_filter,
		murderer = murderer_filter
	}
end

function GroupAIStateBase:get_unit_type_filter(filter_name)
	return self._unit_type_filter[filter_name]
end

function GroupAIStateBase:sync_event(event_id, blame_id)
	local event_name = self.EVENT_SYNC[event_id]
	local blame_name = self.BLAME_SYNC[blame_id]

	if event_name == "police_called" then
		self._police_called = true

		self:_call_listeners("police_called")
	elseif event_name == "enemy_weapons_hot" then
		self._police_called = true
		self._enemy_weapons_hot = true

		managers.music:post_event(tweak_data.levels:get_music_event("control"))
		self:_call_listeners("enemy_weapons_hot")
		managers.enemy:add_delayed_clbk("notify_bain_weapons_hot", callback(self, self, "notify_bain_weapons_hot", blame_name), Application:time() + 0)
		managers.enemy:set_corpse_disposal_enabled(true)
	elseif event_name == "cloaker_spawned" then
		-- Nothing
	elseif event_name == "phalanx_spawned" then
		managers.game_play_central:announcer_say("cpa_a02_01")
	end
end

function GroupAIStateBase:notify_bain_weapons_hot(called_reason)
	if called_reason == "empty" then
		return
	end

	local blame = tweak_data.blame[called_reason or "default"]

	if blame then
		managers.hint:show_hint(blame, 5)
	else
		Application:error("GroupAIStateBase:notify_bain_weapons_hot: No blame in tweak_data.blame for reason", called_reason)
	end
end

GroupAIStateBase.blame_triggers = {
	bank_manager = "civ",
	biker = "gan",
	biker_boss = "gan",
	biker_escape = "gan",
	biker_female = "gan",
	bolivian = "gan",
	bolivian_indoors = "gan",
	bolivian_indoors_mex = "gan",
	city_swat = "cop",
	civilian = "civ",
	civilian_female = "civ",
	civilian_mariachi = "civ",
	civilian_no_penalty = "civ",
	cop = "cop",
	cop_female = "cop",
	dealer = "gan",
	escort = "civ",
	fbi = "cop",
	fbi_female = "cop",
	gangster = "gan",
	heavy_swat = "cop",
	lead_curator = "civ",
	medic = "cop",
	mobster = "gan",
	mobster_boss = "gan",
	murky = "cop",
	patrol = "cop",
	security = "cop",
	security_camera = "cam",
	security_mex = "cop",
	security_mex_no_pager = "cop",
	shield = "cop",
	sniper = "cop",
	spooc = "cop",
	swat = "cop",
	tank = "cop",
	taser = "cop",
	triad = "gan"
}
GroupAIStateBase.unique_triggers = {
	blackmailer = "sys_blackmailer",
	civilian_alarm = "civ_alarm",
	cop_alarm = "cop_alarm",
	csgo_gunfire = "sys_csgo_gunfire",
	gangster_alarm = "gan_alarm",
	gensec = "sys_gensec",
	glass_alarm = "gls_alarm",
	metal_detector = "met_criminal",
	motion_sensor = "mot_criminal",
	police_alerted = "sys_police_alerted"
}

function GroupAIStateBase:fetch_highest_giveaway(...)
	local giveaways = {
		...
	}
	local highest_giveaway_id = #self.BLAME_SYNC
	local highest_giveaway = self.BLAME_SYNC[highest_giveaway_id]

	for _, giveaway in pairs(giveaways) do
		if giveaway then
			local index = self:get_sync_blame_id(giveaway)

			if index < highest_giveaway_id then
				highest_giveaway_id = index
				highest_giveaway = giveaway
			end
		end
	end

	return highest_giveaway
end

function GroupAIStateBase.analyse_giveaway(trigger_string, giveaway_unit, additional_info)
	if managers.groupai:state():enemy_weapons_hot() then
		return nil
	end

	if trigger_string == "empty" then
		return trigger_string
	end

	if not giveaway_unit or type(giveaway_unit) ~= "userdata" or not alive(giveaway_unit) then
		if additional_info and additional_info[1] == "explosion" then
			return "sys_explosion"
		end

		return nil
	end

	if GroupAIStateBase.unique_triggers[trigger_string] then
		return GroupAIStateBase.unique_triggers[trigger_string]
	end

	local giveaway_prefix = GroupAIStateBase.investigate_trigger(trigger_string)
	local giveaway_string = GroupAIStateBase.investigate_unit(giveaway_unit, additional_info)

	if giveaway_string then
		if giveaway_string == "default" or giveaway_string == "empty" then
			return tostring(giveaway_string)
		elseif giveaway_prefix then
			return tostring(giveaway_prefix) .. "_" .. tostring(giveaway_string)
		end
	end

	Application:error("GroupAIStateBase.analyse_giveaway: Investigation Failed!", "trigger_string", trigger_string, "giveaway_prefix", giveaway_prefix, "giveaway_unit", giveaway_unit, "giveaway_string", giveaway_string)
	Application:stack_dump()

	return false
end

function GroupAIStateBase.investigate_trigger(trigger_string)
	local trigger_prefix = GroupAIStateBase.blame_triggers[trigger_string]

	return trigger_prefix
end

function GroupAIStateBase.investigate_unit(giveaway_unit, additional_info)
	local investigate_coolness = false
	local investigate_criminals = true
	local investigate_base = true
	local investigate_attention = true
	local investigate_damage = true
	local investigate_data = true
	local investigate_brain = true
	local investigate_further = true

	if investigate_further and additional_info then
		local alert_type = additional_info[1]

		if alert_type == "vo_cbt" or alert_type == "vo_distress" then
			investigate_coolness = true
		elseif alert_type == "bullet" then
			return "gunfire"
		elseif alert_type ~= "aggression" and alert_type == "explosion" then
			-- Nothing
		end
	end

	if investigate_coolness then
		local unit_movement = giveaway_unit:movement()

		if unit_movement and unit_movement.coolness_giveaway then
			local coolness_giveaway = unit_movement:coolness_giveaway()

			if coolness_giveaway then
				if coolness_giveaway == "default" or coolness_giveaway == "empty" then
					return coolness_giveaway
				end

				return string.sub(coolness_giveaway, 5)
			end
		end
	end

	if investigate_damage then
		local unit_damage = giveaway_unit:character_damage()

		if unit_damage and unit_damage:dead() then
			return "dead_body"
		end
	end

	if investigate_brain then
		local unit_brain = giveaway_unit:brain()

		if unit_brain and unit_brain.is_hostage and unit_brain:is_hostage() then
			return "hostage"
		end
	end

	if investigate_criminals then
		local criminal_color_id = managers.criminals:character_color_id_by_unit(giveaway_unit)

		if criminal_color_id then
			return "criminal"
		end
	end

	if investigate_base then
		local unit_base = giveaway_unit:base()

		if unit_base then
			if unit_base.is_drill then
				return "drill"
			elseif unit_base.is_saw then
				return "saw"
			elseif unit_base.sentry_gun then
				return "sentry_gun"
			elseif unit_base.is_tripmine then
				return "trip_mine"
			elseif unit_base.is_ecmjammer then
				return "ecm_jammer"
			elseif unit_base.c4 then
				return "c4"
			end
		end
	end

	if investigate_attention then
		local unit_attention = giveaway_unit:attention()

		if unit_attention and unit_attention._attention_data then
			for preset, data in pairs(unit_attention._attention_data) do
				if data.giveaway then
					return data.giveaway
				end
			end
		end
	end

	if investigate_data then
		local unit_data = giveaway_unit:unit_data()

		if unit_data and unit_data.blame_giveaway then
			return unit_data.blame_giveaway
		end
	end

	return "distress"
end

function GroupAIStateBase:get_sync_event_id(event_name)
	for i, test_event_name in ipairs(self.EVENT_SYNC) do
		if event_name == test_event_name then
			return i
		end
	end
end

function GroupAIStateBase:get_sync_blame_id(blame_name)
	for i, test_blame_name in ipairs(self.BLAME_SYNC) do
		if blame_name == test_blame_name then
			return i
		end
	end

	return #self.BLAME_SYNC
end

function GroupAIStateBase:_count_police_force(task_name)
	local amount = 0

	if task_name == "recon" or task_name == "assault" then
		for group_id, group in pairs(self._groups) do
			if group.objective.type == "assault_area" or group.objective.type == "recon_area" then
				amount = amount + (group.has_spawned and group.size or group.initial_size)
			end
		end
	elseif task_name == "reenforce" then
		for group_id, group in pairs(self._groups) do
			if group.objective.type == "reenforce_area" then
				amount = amount + (group.has_spawned and group.size or group.initial_size)
			end
		end
	end

	return amount
end

function GroupAIStateBase:_merge_coarse_path_by_area(coarse_path)
	local i_nav_seg = #coarse_path
	local last_area

	while i_nav_seg > 0 do
		local nav_seg = coarse_path[i_nav_seg][1]
		local area = self:get_area_from_nav_seg_id(nav_seg)

		if last_area and last_area == area and #coarse_path > 2 then
			table.remove(coarse_path, i_nav_seg)
		end

		i_nav_seg = i_nav_seg - 1
	end
end

function GroupAIStateBase:on_nav_seg_neighbours_state(changed_seg_id, neighbours, state)
	local all_nav_segs = managers.navigation:get_all_nav_segments()
	local changed_seg = all_nav_segs[changed_seg_id]
	local changed_seg_neighbours = changed_seg.neighbours

	for area_id, area in pairs(self._area_data) do
		if area.nav_segs[changed_seg_id] then
			if state then
				for neighbour_seg_id, door_list in pairs(changed_seg_neighbours) do
					local neighbour_nav_seg = all_nav_segs[neighbour_seg_id]

					if not neighbour_nav_seg.disabled then
						for other_area_id, other_area in pairs(self._area_data) do
							if other_area_id ~= area_id and other_area.nav_segs[neighbour_seg_id] then
								area.neighbours[other_area_id] = other_area

								if neighbour_nav_seg.neighbours[changed_seg_id] then
									other_area.neighbours[area_id] = area
								end
							end
						end
					end
				end
			else
				for other_area_id, other_area in pairs(area.neighbours) do
					other_area.neighbours[area_id] = nil
				end

				area.neighbours = {}

				for seg_id, _ in pairs(area.nav_segs) do
					if not all_nav_segs[seg_id].disabled then
						local nav_seg_neighbours = all_nav_segs[seg_id].neighbours

						for other_nav_seg_id, door_list in pairs(nav_seg_neighbours) do
							local other_nav_seg = all_nav_segs[other_nav_seg_id]

							if not other_nav_seg.disabled then
								for other_area_id, other_area in pairs(self._area_data) do
									if other_area_id ~= area_id and other_area.nav_segs[other_nav_seg_id] then
										area.neighbours[other_area_id] = other_area

										if other_nav_seg.neighbours[seg_id] then
											other_area.neighbours[area_id] = area
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

function GroupAIStateBase:register_loot(loot_unit, pickup_area)
	local loot_u_key = loot_unit:key()

	for area_id, area in pairs(self._area_data) do
		if area.loot and area.loot[loot_u_key] then
			debug_pause_unit(loot_unit, "[GroupAIStateBase:register_loot] loot registered twice")
		end
	end

	if not pickup_area.loot then
		pickup_area.loot = {}
	end

	pickup_area.loot[loot_u_key] = loot_unit
end

function GroupAIStateBase:register_loot_no_unit(loot_key, pickup_area)
	for area_id, area in pairs(self._area_data) do
		if area.loot and area.loot[loot_key] then
			debug_pause("[GroupAIStateBase:register_loot_no_unit] loot registered twice", loot_key)
		end
	end

	if not pickup_area.loot then
		pickup_area.loot = {}
	end

	pickup_area.loot[loot_key] = true
end

function GroupAIStateBase:unregister_loot(loot_key)
	for area_id, area in pairs(self._area_data) do
		if area.loot and area.loot[loot_key] then
			area.loot[loot_key] = nil

			if not next(area.loot) then
				area.loot = nil
			end

			break
		end
	end
end

function GroupAIStateBase:register_rescueable_hostage(unit, rescue_area)
	local u_key = unit:key()
	local rescue_area = rescue_area or self:get_area_from_nav_seg_id(unit:movement():nav_tracker():nav_segment())

	for area_id, area in pairs(self._area_data) do
		if area.hostages and area.hostages[u_key] then
			debug_pause_unit(unit, "[GroupAIStateBase:register_rescueable_hostage] hostage registered twice")
		end
	end

	if not rescue_area.hostages then
		rescue_area.hostages = {}
	end

	rescue_area.hostages[u_key] = unit
end

function GroupAIStateBase:unregister_rescueable_hostage(u_key)
	for area_id, area in pairs(self._area_data) do
		if area.hostages and area.hostages[u_key] then
			area.hostages[u_key] = nil

			if not next(area.hostages) then
				area.hostages = nil
			end

			break
		end
	end
end

function GroupAIStateBase._create_hud_suspicion_icon(obs_key, u_observer, icon_name, color, icon_id)
	local icon_pos = mvector3.copy(math.UP)

	mvector3.multiply(icon_pos, 28)

	local observer_pos = u_observer:movement() and u_observer:movement():m_head_pos()

	if not observer_pos then
		u_observer:m_position(tmp_vec1)

		observer_pos = tmp_vec1
	end

	mvector3.add(icon_pos, observer_pos)

	local icon = managers.hud:add_waypoint(icon_id, {
		blend_mode = "add",
		distance = false,
		no_sync = true,
		present_timer = 0,
		radius = 100,
		state = "sneak_present",
		icon = icon_name,
		position = icon_pos,
		color = color
	})

	return icon_pos
end

function GroupAIStateBase:on_criminal_suspicion_progress(u_suspect, u_observer, status)
	if not self._ai_enabled or not self._whisper_mode or self._stealth_hud_disabled then
		return
	end

	local ignore_suspicion = u_observer:brain() and u_observer:brain()._ignore_suspicion
	local observer_is_dead = u_observer:character_damage() and u_observer:character_damage():dead()

	if ignore_suspicion or observer_is_dead then
		return
	end

	local obs_key = u_observer:key()

	if managers.groupai:state():all_AI_criminals()[obs_key] then
		return
	end

	local susp_data = self._suspicion_hud_data
	local susp_key = u_suspect and u_suspect:key()

	local function _sync_status(sync_status_code)
		if self._is_server then
			managers.network:send_to_peers_synched("suspicion_hud", u_observer, sync_status_code)
		end
	end

	local obs_susp_data = susp_data[obs_key]

	if status == "called" then
		if obs_susp_data then
			if status == obs_susp_data.status then
				return
			else
				obs_susp_data.suspects = nil
			end
		else
			local icon_id = "susp1" .. tostring(obs_key)
			local icon_pos = self._create_hud_suspicion_icon(obs_key, u_observer, "wp_calling_in", tweak_data.hud.suspicion_color, icon_id)

			obs_susp_data = {
				u_observer = u_observer,
				icon_id = icon_id,
				icon_pos = icon_pos
			}
			susp_data[obs_key] = obs_susp_data
		end

		managers.hud:change_waypoint_icon(obs_susp_data.icon_id, "wp_calling_in")
		managers.hud:change_waypoint_arrow_color(obs_susp_data.icon_id, tweak_data.hud.detected_color)

		if obs_susp_data.icon_id2 then
			managers.hud:remove_waypoint(obs_susp_data.icon_id2)

			obs_susp_data.icon_id2 = nil
			obs_susp_data.icon_pos2 = nil
		end

		obs_susp_data.status = "called"
		obs_susp_data.alerted = true
		obs_susp_data.expire_t = self._t + 8
		obs_susp_data.persistent = true

		_sync_status(4)
	elseif status == "calling" then
		if obs_susp_data then
			if status == obs_susp_data.status then
				return
			else
				obs_susp_data.suspects = nil
			end
		else
			local icon_id = "susp1" .. tostring(obs_key)
			local icon_pos = self._create_hud_suspicion_icon(obs_key, u_observer, "wp_calling_in", tweak_data.hud.detected_color, icon_id)

			obs_susp_data = {
				u_observer = u_observer,
				icon_id = icon_id,
				icon_pos = icon_pos
			}
			susp_data[obs_key] = obs_susp_data
		end

		if not obs_susp_data.icon_id2 then
			local hazard_icon_id = "susp2" .. tostring(obs_key)
			local hazard_icon_pos = self._create_hud_suspicion_icon(obs_key, u_observer, "wp_calling_in_hazard", tweak_data.hud.detected_color, hazard_icon_id)

			obs_susp_data.icon_id2 = hazard_icon_id
			obs_susp_data.icon_pos2 = hazard_icon_pos
		end

		managers.hud:change_waypoint_icon(obs_susp_data.icon_id, "wp_calling_in")
		managers.hud:change_waypoint_arrow_color(obs_susp_data.icon_id, tweak_data.hud.detected_color)
		managers.hud:change_waypoint_icon(obs_susp_data.icon_id2, "wp_calling_in_hazard")
		managers.hud:change_waypoint_arrow_color(obs_susp_data.icon_id2, tweak_data.hud.detected_color)

		obs_susp_data.status = "calling"
		obs_susp_data.alerted = true

		_sync_status(3)
	elseif status == true or status == "call_interrupted" then
		if obs_susp_data then
			if obs_susp_data.status == status then
				return
			else
				obs_susp_data.suspects = nil
			end
		else
			local icon_id = "susp1" .. tostring(obs_key)
			local icon_pos = self._create_hud_suspicion_icon(obs_key, u_observer, "wp_detected", tweak_data.hud.detected_color, icon_id)

			obs_susp_data = {
				u_observer = u_observer,
				icon_id = icon_id,
				icon_pos = icon_pos
			}
			susp_data[obs_key] = obs_susp_data
		end

		managers.hud:change_waypoint_icon(obs_susp_data.icon_id, "wp_detected")
		managers.hud:change_waypoint_arrow_color(obs_susp_data.icon_id, tweak_data.hud.detected_color)

		if obs_susp_data.icon_id2 then
			managers.hud:remove_waypoint(obs_susp_data.icon_id2)

			obs_susp_data.icon_id2 = nil
			obs_susp_data.icon_pos2 = nil
		end

		obs_susp_data.status = status
		obs_susp_data.alerted = true

		_sync_status(2)
	elseif not status then
		if obs_susp_data then
			if obs_susp_data.suspects and susp_key then
				obs_susp_data.suspects[susp_key] = nil

				if not next(obs_susp_data.suspects) then
					obs_susp_data.suspects = nil
				end
			end

			if not susp_key or not obs_susp_data.alerted and (not obs_susp_data.suspects or not next(obs_susp_data.suspects)) then
				managers.hud:remove_waypoint(obs_susp_data.icon_id)

				if obs_susp_data.icon_id2 then
					managers.hud:remove_waypoint(obs_susp_data.icon_id2)
				end

				susp_data[obs_key] = nil

				_sync_status(0)
			end
		end
	else
		if obs_susp_data then
			if obs_susp_data.alerted then
				return
			end

			_sync_status(1)
		elseif not obs_susp_data then
			local icon_id = "susp1" .. tostring(obs_key)
			local icon_pos = self._create_hud_suspicion_icon(obs_key, u_observer, "wp_suspicious", tweak_data.hud.suspicion_color, icon_id)

			obs_susp_data = {
				u_observer = u_observer,
				icon_id = icon_id,
				icon_pos = icon_pos
			}
			susp_data[obs_key] = obs_susp_data

			managers.hud:change_waypoint_icon(obs_susp_data.icon_id, "wp_suspicious")
			managers.hud:change_waypoint_arrow_color(obs_susp_data.icon_id, tweak_data.hud.suspicion_color)

			if obs_susp_data.icon_id2 then
				managers.hud:remove_waypoint(obs_susp_data.icon_id2)

				obs_susp_data.icon_id2 = nil
				obs_susp_data.icon_pos2 = nil
			end

			_sync_status(1)
		end

		if susp_key then
			obs_susp_data.suspects = obs_susp_data.suspects or {}

			if obs_susp_data.suspects[susp_key] then
				obs_susp_data.suspects[susp_key].status = status
			else
				obs_susp_data.suspects[susp_key] = {
					status = status,
					u_suspect = u_suspect
				}
			end
		end
	end
end

function GroupAIStateBase:_upd_criminal_suspicion_progress()
	local susp_data = self._suspicion_hud_data

	if not next(susp_data) or not self._ai_enabled then
		return
	end

	for obs_key, obs_susp_data in pairs(susp_data) do
		if alive(obs_susp_data.u_observer) then
			mvector3.set(obs_susp_data.icon_pos, math.UP)
			mvector3.multiply(obs_susp_data.icon_pos, 28)

			local observer_pos = obs_susp_data.u_observer:movement() and obs_susp_data.u_observer:movement():m_head_pos()

			if not observer_pos then
				obs_susp_data.u_observer:m_position(tmp_vec1)

				observer_pos = tmp_vec1
			end

			mvector3.add(obs_susp_data.icon_pos, observer_pos)

			if obs_susp_data.icon_pos2 then
				mvector3.set(obs_susp_data.icon_pos2, obs_susp_data.icon_pos)
			end
		end

		if obs_susp_data.status == "calling" and obs_susp_data.icon_pos2 then
			local alpha = math.sin(self._t * 180 * 4.5)

			managers.hud:change_waypoint_arrow_color(obs_susp_data.icon_id2, tweak_data.hud.detected_color:with_alpha(alpha))
			managers.hud:change_waypoint_icon_alpha(obs_susp_data.icon_id2, alpha)
		elseif obs_susp_data.expire_t and self._t > obs_susp_data.expire_t then
			self:_clear_character_criminal_suspicion_data(obs_key)
		end
	end
end

function GroupAIStateBase:_clear_criminal_suspicion_data()
	for obs_key, obs_susp_data in pairs(self._suspicion_hud_data) do
		if not obs_susp_data.persistent then
			managers.hud:remove_waypoint(obs_susp_data.icon_id)

			if obs_susp_data.icon_id2 then
				managers.hud:remove_waypoint(obs_susp_data.icon_id2)
			end

			self._suspicion_hud_data[obs_key] = nil
		end
	end
end

function GroupAIStateBase:_clear_character_criminal_suspicion_data(obs_key)
	local obs_susp_data = self._suspicion_hud_data[obs_key]

	if not obs_susp_data then
		return
	end

	managers.hud:remove_waypoint(obs_susp_data.icon_id)

	if obs_susp_data.icon_id2 then
		managers.hud:remove_waypoint(obs_susp_data.icon_id2)
	end

	self._suspicion_hud_data[obs_key] = nil
end

function GroupAIStateBase:get_nr_successful_alarm_pager_bluffs()
	return self._nr_successful_alarm_pager_bluffs
end

function GroupAIStateBase:on_successful_alarm_pager_bluff()
	self._nr_successful_alarm_pager_bluffs = self._nr_successful_alarm_pager_bluffs + 1
end

function GroupAIStateBase:sync_alarm_pager_bluff()
	self._nr_successful_alarm_pager_bluffs = self._nr_successful_alarm_pager_bluffs + 1
end

function GroupAIStateBase:trim_coarse_path_to_areas(coarse_path)
	local all_areas = self._area_data
	local i = 1

	while #coarse_path >= 3 and i < #coarse_path do
		local node = coarse_path[i]
		local nav_seg = node[1]
		local area = self:get_area_from_nav_seg_id(nav_seg)
		local next_node = coarse_path[i + 1]
		local next_nav_seg = next_node[1]

		if area.nav_segs[next_nav_seg] then
			table.remove(coarse_path, i + 1)
		elseif i == #coarse_path - 1 then
			break
		else
			i = i + 1
		end
	end
end

function GroupAIStateBase:on_editor_sim_unit_spawned(unit)
	self._editor_sim_rem_units = self._editor_sim_rem_units or {}
	self._editor_sim_rem_units[unit:key()] = unit
end

function GroupAIStateBase:_get_balancing_multiplier(balance_multipliers)
	local nr_players = 0

	for u_key, u_data in pairs(self:all_player_criminals()) do
		if not u_data.status then
			nr_players = nr_players + 1
		end
	end

	local nr_ai = 0

	for u_key, u_data in pairs(self:all_AI_criminals()) do
		if not u_data.status then
			nr_ai = nr_ai + 1
		end
	end

	if nr_ai > 0 then
		nr_players = nr_players + math.max(1, math.floor(nr_ai / 2))
	end

	nr_players = math.clamp(nr_players, 1, #balance_multipliers)

	return balance_multipliers[nr_players]
end

function GroupAIStateBase:draw_attention_objects_by_preset_name(wanted_preset_name)
	if wanted_preset_name then
		self._attention_debug_draw_data = {
			brush = Draw:brush(Color(0.5, 1, 0, 1), 0),
			wanted_preset_name = wanted_preset_name
		}
	else
		self._attention_debug_draw_data = nil
	end
end

function GroupAIStateBase:_upd_debug_draw_attentions()
	if not self._attention_debug_draw_data then
		return
	end

	for u_key, att_info in pairs(self._attention_objects.all) do
		local preset_data = att_info.handler._attention_data
		local wanted_data = preset_data and preset_data[self._attention_debug_draw_data.wanted_preset_name]

		if wanted_data then
			self._attention_debug_draw_data.brush:sphere(att_info.handler:get_attention_m_pos(), 30)
		end
	end
end

function GroupAIStateBase:is_enemy_converted_to_criminal(unit)
	return self._converted_police[unit:key()] and true or false
end

function GroupAIStateBase:get_amount_enemies_converted_to_criminals()
	local num = self._converted_police and table.size(self._converted_police)

	if num == 0 and self._num_converted_police ~= nil then
		num = self._num_converted_police
	end

	return num
end

function GroupAIStateBase:all_converted_enemies()
	return self._converted_police
end

function GroupAIStateBase._get_group_acces_mask(group)
	local quadfield = managers.navigation._quad_field
	local union_mask = quadfield:convert_access_filter_to_number("0")

	for u_key, u_data in pairs(group.units) do
		local access_num = u_data.so_access

		union_mask = quadfield:access_filter_union(access_num, union_mask)
	end

	return union_mask
end

function GroupAIStateBase:on_hostage_follow(owner, follower, state)
	if state then
		owner = alive(owner) and owner or nil

		if owner then
			local owner_data = self:criminal_record(owner:key())

			if owner_data then
				owner_data.following_hostages = owner_data.following_hostages or {}
				owner_data.following_hostages[follower:key()] = follower
			end

			local follower_data = managers.enemy:all_civilians()[follower:key()]

			if follower_data then
				follower_data.hostage_following = owner
			end
		end

		if self._is_server then
			local peer = owner and managers.network:get_peer_by_unit_safe(owner)

			if peer then
				local peer_id = peer:id()

				if peer_id ~= managers.network:get_local_peer_id_safe() then
					peer:send_queued_sync("sync_unit_event_id_16", follower, "base", 1)
					managers.network:send_to_peers_synched_except(peer_id, "sync_unit_event_id_16", follower, "base", 2)
				else
					managers.network:send_to_peers_synched("sync_unit_event_id_16", follower, "base", 2)
				end
			else
				managers.network:send_to_peers_synched("sync_unit_event_id_16", follower, "base", 2)
			end
		end
	else
		local follower_data = managers.enemy:all_civilians()[follower:key()]

		owner = owner or follower_data and follower_data.hostage_following
		owner = alive(owner) and owner or nil

		local owner_data = owner and self:criminal_record(owner:key())

		if owner_data and owner_data.following_hostages then
			owner_data.following_hostages[follower:key()] = nil

			if not next(owner_data.following_hostages) then
				owner_data.following_hostages = nil
			end
		end

		if follower_data then
			follower_data.hostage_following = nil
		end

		if self._is_server and follower:id() ~= 1 then
			local peer = owner and managers.network:get_peer_by_unit_safe(owner)

			if peer then
				local peer_id = peer:id()

				if peer_id ~= managers.network:get_local_peer_id_safe() then
					peer:send_queued_sync("sync_unit_event_id_16", follower, "base", 3)
					managers.network:send_to_peers_synched_except(peer_id, "sync_unit_event_id_16", follower, "base", 4)
				else
					managers.network:send_to_peers_synched("sync_unit_event_id_16", follower, "base", 4)
				end
			else
				managers.network:send_to_peers_synched("sync_unit_event_id_16", follower, "base", 4)
			end
		end
	end

	local mov_ext = follower:movement()

	if mov_ext and mov_ext.set_hostage_speed_modifier then
		mov_ext:set_hostage_speed_modifier(state)
	end
end

function GroupAIStateBase:get_following_hostages(owner)
	local owner_data = self:criminal_record(owner:key())

	if not owner_data then
		return
	end

	return owner_data.following_hostages
end

function GroupAIStateBase:check_criminals_dead()
	local all_criminals = self:all_char_criminals()
	local total_count = #all_criminals
	local count = 0

	for u_key, u_data in pairs(all_criminals) do
		if u_data == "dead" then
			count = count + 1
		end
	end

	return count == total_count
end

function GroupAIStateBase:register_turret(unit)
	self._turret_units[unit:key()] = unit
end

function GroupAIStateBase:unregister_turret(unit)
	self._turret_units[unit:key()] = nil
end

function GroupAIStateBase:turrets()
	return self._turret_units
end

function GroupAIStateBase:is_unit_turret(unit)
	return self._turret_units[unit:key()] and true or false
end

function GroupAIStateBase:phalanx_minions()
	return self._phalanx_data.minions
end

function GroupAIStateBase:phalanx_vip()
	return self._phalanx_data.vip
end

function GroupAIStateBase:get_phalanx_minion_count()
	return table.size(self._phalanx_data.minions or {})
end

function GroupAIStateBase:register_phalanx_minion(unit)
	self._phalanx_data.minions[unit:key()] = unit
end

function GroupAIStateBase:register_phalanx_vip(unit)
	self._phalanx_data.vip = unit

	print("[PHALANX] register vip", unit)
end

function GroupAIStateBase:unregister_phalanx_minion(unit_key)
	self._phalanx_data.minions[unit_key] = nil
end

function GroupAIStateBase:unregister_phalanx_vip()
	self._phalanx_data.vip = nil

	if self.set_assault_endless then
		self:set_assault_endless(false)
	end
end

function GroupAIStateBase:is_unit_in_phalanx_minion_data(unit_key)
	return self._phalanx_data and self._phalanx_data.minions and self._phalanx_data.minions[unit_key] and true
end

function GroupAIStateBase:is_unit_team_AI(unit)
	return self._ai_criminals[unit:key()] and true or false
end

function GroupAIStateBase:set_force_attention(data)
	if data then
		self._force_attention_data = deep_clone(data)
		self._force_attention_data.included_units = {}
		self._force_attention_data.excluded_units = {}
	else
		self._force_attention_data = nil
	end
end

function GroupAIStateBase:add_affected_force_attention_unit(unit)
	if not self._force_attention_data or not alive(unit) then
		return
	end

	self._force_attention_data.included_units[unit:key()] = true
end

function GroupAIStateBase:add_excluded_force_attention_unit(unit)
	if not self._force_attention_data or not alive(unit) then
		return
	end

	self._force_attention_data.excluded_units[unit:key()] = true
end

function GroupAIStateBase:force_attention_data(unit)
	if not self._force_attention_data or not alive(unit) then
		return nil
	end

	if not alive(self._force_attention_data.unit) then
		self._force_attention_data = nil

		return nil
	end

	if self._force_attention_data.include_all_force_spawns and not unit:brain()._logic_data.group and not self._force_attention_data.excluded_units[unit:key()] or self._force_attention_data.included_units[unit:key()] then
		return self._force_attention_data
	end
end

function GroupAIStateBase:get_AI_attention_object_by_unit(unit)
	local new_data = {}

	for key, data in pairs(self._attention_objects.all) do
		if data.unit == unit then
			new_data[key] = deep_clone(data)

			return new_data
		end
	end
end
