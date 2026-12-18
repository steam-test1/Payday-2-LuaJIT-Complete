CustomSafehouseGuiPageDaily = CustomSafehouseGuiPageDaily or class(CustomSafehouseGuiPage)

local massive_font = tweak_data.menu.pd2_massive_font
local large_font = tweak_data.menu.pd2_large_font
local medium_font = tweak_data.menu.pd2_medium_font
local small_font = tweak_data.menu.pd2_small_font
local massive_font_size = tweak_data.menu.pd2_massive_font_size
local large_font_size = tweak_data.menu.pd2_large_font_size
local medium_font_size = tweak_data.menu.pd2_medium_font_size
local small_font_size = tweak_data.menu.pd2_small_font_size
local icon_status_selected = "guis/textures/scrollarrow"
local icon_status_done = "guis/textures/menu_singletick"
local icon_status_reward = "guis/textures/pd2/icon_reward"
local PANEL_PADDING = 10
local LINE_PADDING = 4
local REWARD_SIZE = 128
local EXPIRE_WARN_THRESHOLD = 2

function CustomSafehouseGuiPageDaily:init(page_id, page_panel, fullscreen_panel, gui)
	CustomSafehouseGuiPageDaily.super.init(self, page_id, page_panel, fullscreen_panel, gui)

	local blur = page_panel:bitmap({
		alpha = 1,
		halign = "grow",
		layer = -1,
		name = "chat_blur",
		render_template = "VertexColorTexturedBlur3D",
		texture = "guis/textures/test_blur_df",
		valign = "grow",
		w = page_panel:w(),
		h = page_panel:h()
	})

	self.make_fine_text = BlackMarketGui.make_fine_text
	self._create_timestamp_string_extended = MenuNodeCrimenetChallengeGui._create_timestamp_string_extended
	self._go_to_safehouse = CustomSafehouseGuiPageMap._go_to_safehouse
	self.go_to_safehouse = CustomSafehouseGuiPageMap.go_to_safehouse
	self._panel_original_h = self:panel():h()
	self._buttons = {}
	self._scrollable_panels = {}
	self._reward_buttons = {}

	local w = self:info_panel():w()

	self:info_panel():grow(-w, 0)
	self:panel():grow(w, 0)
	self:_setup_side_menu()

	if not managers.menu:is_pc_controller() then
		self:_setup_daily_info()
	end
end

function CustomSafehouseGuiPageDaily:set_active(active)
	if active and managers.features:can_announce("safehouse_dailies") then
		managers.features:announce_feature("safehouse_dailies")
	end

	return CustomSafehouseGuiPageDaily.super.set_active(self, active)
end

function CustomSafehouseGuiPageDaily:select_challenge(id, skip_sound)
	self:finish_animation()
	self:_setup_challenge(id)

	self._current_challenge = id

	self:_update_buttons()

	if not skip_sound then
		managers.menu_component:post_event("menu_enter")
	end

	self._gui:update_legend()
end

function CustomSafehouseGuiPageDaily:_setup_side_menu()
	local side_panel_parent = self:daily_panel():panel({
		layer = 10,
		name = "SidePanel"
	})

	side_panel_parent:set_w((self:daily_panel():w() - PANEL_PADDING * 2) * 0.25)
	side_panel_parent:set_h(self:daily_panel():h())

	self._side_panel = ScrollablePanel:new(side_panel_parent, "SidePanel", {
		padding = PANEL_PADDING
	})

	table.insert(self._scrollable_panels, self._side_panel)

	local categories = {}

	table.insert(categories, "safehouse_daily")
	table.insert(categories, "daily")
	table.insert(categories, "weekly")
	table.insert(categories, "monthly")
	table.insert(categories, "event_jobs")

	if managers.tango:can_progress() then
		table.insert(categories, "tango")
	end

	for _, side_job_dlc in ipairs(managers.generic_side_jobs:side_jobs()) do
		if side_job_dlc.manager:can_progress() then
			table.insert(categories, side_job_dlc.manager.category)
		end
	end

	local challenges = {}

	self._challenges = {}
	self._side_panel_buttons = {}
	self._side_panel_categories = {}

	for _, challenge in pairs(managers.challenge:get_all_active_challenges()) do
		local category = challenge.category or "daily"

		challenges[category] = challenges[category] or {}

		local chall = {}

		chall.data = deep_clone(challenge)
		chall.data.category = category
		chall.id = challenge.id

		table.insert(challenges[category], chall)

		self._challenges[chall.id] = chall.data
	end

	for k, v in pairs(challenges) do
		v.category_id = "menu_challenge_div_cat_" .. k
	end

	local current_daily = managers.custom_safehouse:get_daily_challenge()
	local daily_data = deep_clone(current_daily)

	daily_data.name_id = daily_data.id
	daily_data.category = "safehouse_daily"
	challenges.safehouse_daily = {}
	challenges.safehouse_daily.category_id = "menu_cs_div_safehouse_daily"
	challenges.safehouse_daily[1] = {
		id = current_daily.id,
		data = daily_data
	}
	self._challenges[current_daily.id] = challenges.safehouse_daily[1].data
	challenges.event_jobs = {}
	challenges.event_jobs.category_id = "menu_event_jobs"

	for i, event_jobs_data in ipairs(managers.event_jobs:challenges()) do
		if event_jobs_data.is_active_func and not managers.event_jobs[event_jobs_data.is_active_func](managers.event_jobs) then
			print("[CustomSafehouseGuiPageDaily:_setup_side_menu] '" .. tostring(event_jobs_data.id) .. "' has no is active function for challenges index:", i)
		elseif event_jobs_data.temp_challenge then
			print("[CustomSafehouseGuiPageDaily:_setup_side_menu] Skipping '" .. tostring(event_jobs_data.id) .. "' temp challenge for challenges index:", i)
		else
			local data = deep_clone(event_jobs_data)

			data.name_id = event_jobs_data.name_id
			data.category = "event_jobs"

			local event_jobs_challenge = {
				id = event_jobs_data.id,
				data = data
			}

			table.insert(challenges.event_jobs, event_jobs_challenge)

			self._challenges[event_jobs_challenge.id] = event_jobs_challenge.data

			print("[CustomSafehouseGuiPageDaily:_setup_side_menu] Event jobs ID '" .. tostring(event_jobs_data.id) .. "' challenges index:", i)
		end
	end

	if managers.dlc:has_dlc("tango") then
		challenges.tango = {}
		challenges.tango.category_id = "menu_tango"

		for _, challenge_data in ipairs(managers.tango:challenges()) do
			local data = deep_clone(challenge_data)

			data.name_id = challenge_data.name_id
			data.category = "tango"

			local tango_challenge = {
				id = challenge_data.id,
				data = data
			}

			table.insert(challenges.tango, tango_challenge)

			self._challenges[tango_challenge.id] = tango_challenge.data
		end
	end

	for _, side_job_dlc in ipairs(managers.generic_side_jobs:side_jobs()) do
		if side_job_dlc.manager:can_progress() then
			challenges[side_job_dlc.manager.category] = {}
			challenges[side_job_dlc.manager.category].category_id = side_job_dlc.manager.category_id

			for _, challenge_data in ipairs(side_job_dlc.manager:challenges()) do
				local data = deep_clone(challenge_data)

				data.name_id = challenge_data.name_id
				data.category = side_job_dlc.manager.category

				local challenge = {
					id = challenge_data.id,
					data = data
				}

				table.insert(challenges[side_job_dlc.manager.category], challenge)

				self._challenges[challenge.id] = challenge.data
			end
		end
	end

	if managers.mutators:get_enabled_active_mutator_category() == "event" then
		challenges = {}
		self._challenges = {}
		challenges.event_jobs = {}
		challenges.event_jobs.category_id = "menu_event_jobs"

		for _, event_jobs_data in ipairs(managers.event_jobs:challenges()) do
			if event_jobs_data.is_active_func and not managers.event_jobs[event_jobs_data.is_active_func](managers.event_jobs) then
				-- Nothing
			elseif not event_jobs_data.temp_challenge or event_jobs_data.temp_challenge ~= tweak_data.event_jobs.current_event then
				-- Nothing
			else
				local data = deep_clone(event_jobs_data)

				data.name_id = event_jobs_data.name_id
				data.category = "event_jobs"

				local event_jobs_challenge = {
					id = event_jobs_data.id,
					data = data
				}

				table.insert(challenges.event_jobs, event_jobs_challenge)

				self._challenges[event_jobs_challenge.id] = event_jobs_challenge.data
			end
		end
	end

	local current_y = 0
	local first = true

	for _, category in ipairs(categories) do
		if challenges[category] then
			local category_item = {}

			category_item.text = self._side_panel:canvas():text({
				y = current_y,
				text = managers.localization:to_upper_text(challenges[category].category_id),
				font = small_font,
				font_size = small_font_size
			})

			self:make_fine_text(category_item.text)

			current_y = current_y + category_item.text:h()

			table.insert(self._side_panel_categories, category_item)

			for i, challenge in ipairs(challenges[category]) do
				local completed = self:is_safehouse_daily(challenge.id) and managers.custom_safehouse:has_completed_daily(challenge.id) or challenge.data.completed
				local rewarded = self:is_safehouse_daily(challenge.id) and managers.custom_safehouse:has_rewarded_daily(challenge.id) or challenge.data.rewarded
				local icon = rewarded and icon_status_done or completed and icon_status_reward
				local color = rewarded and tweak_data.screen_colors.text:with_alpha(0.5) or completed and tweak_data.screen_colors.challenge_completed_color
				local button_data = {
					align = "left",
					name_id = challenge.data.name_id,
					y = current_y,
					custom = challenge.id,
					icon = icon,
					color = color or tweak_data.screen_colors.button_stage_3,
					selected_color = color or tweak_data.screen_colors.button_stage_2
				}
				local button = CustomSafehouseGuiButtonItemWithIcon:new(self._side_panel:canvas(), button_data, 0, i)

				self:make_fine_text(button._btn_text)

				current_y = current_y + button._btn_text:h()

				table.insert(self._side_panel_buttons, button)

				if first then
					button:set_selected(true, false)
					button:set_icon(icon_status_selected)

					first = false

					self:select_challenge(challenge.id, true)
				end
			end
		end
	end

	self._side_panel:update_canvas_size()
	self:_update_buttons()
	print("[CustomSafehouseGuiPageDaily] challenges", inspect(challenges))
end

function CustomSafehouseGuiPageDaily:_update_buttons()
	for _, button in ipairs(self._side_panel_buttons) do
		local id = button:get_custom_data()
		local is_safehouse_daily = self:is_safehouse_daily(id)
		local expire_time = EXPIRE_WARN_THRESHOLD
		local completed, rewarded
		local challenge = managers.challenge:get_active_challenge(id)

		if is_safehouse_daily then
			rewarded = managers.custom_safehouse:has_rewarded_daily()
			completed = managers.custom_safehouse:has_completed_daily()
		else
			challenge = challenge or managers.event_jobs:get_challenge(id)
			challenge = challenge or managers.tango:get_challenge(id)

			for _, side_job_dlc in ipairs(managers.generic_side_jobs:side_jobs()) do
				if side_job_dlc.manager:can_progress() then
					challenge = challenge or side_job_dlc.manager:get_challenge(id)
				end
			end

			rewarded = challenge and challenge.rewarded
			completed = challenge and challenge.completed
		end

		if is_safehouse_daily then
			challenge = managers.custom_safehouse:get_daily_challenge()

			if challenge.timestamp then
				local expire_timestamp = challenge.timestamp + managers.custom_safehouse:interval_til_new_daily()
				local current_timestamp = managers.custom_safehouse:get_timestamp()

				expire_time = expire_timestamp - current_timestamp
			end
		elseif challenge.timestamp and challenge.interval then
			local timestamp = challenge.timestamp
			local expire_timestamp = challenge.interval + timestamp
			local current_timestamp = managers.challenge:get_timestamp()

			expire_time = expire_timestamp - current_timestamp
		end

		if rewarded then
			button:set_color(tweak_data.screen_colors.text:with_alpha(0.5))
			button:set_icon(button:is_selected() and icon_status_selected or icon_status_done)
		elseif completed then
			button:set_color(tweak_data.screen_colors.challenge_completed_color)
			button:set_icon(button:is_selected() and icon_status_selected or icon_status_reward)
		elseif expire_time < EXPIRE_WARN_THRESHOLD then
			button:set_color(tweak_data.screen_colors.important_1:with_alpha(0.6))
			button:set_icon(button:is_selected() and icon_status_selected)
		else
			local color_a = tweak_data.screen_colors.button_stage_3
			local color_b = tweak_data.screen_colors.button_stage_2

			if challenge.menu_color then
				color_b = challenge.menu_color
			end

			button:set_color(color_a, color_b)
			button:set_icon(button:is_selected() and icon_status_selected or nil)
		end

		if button and button:icon() then
			button:icon():set_rotation(button and button:is_selected() and -90 or 0)
		end
	end
end

function CustomSafehouseGuiPageDaily:_setup_daily_info()
	local buttons = {}
	local show_play_safehouse_btn = (Global.game_settings.single_player or Network:is_server() or not managers.network:session()) and not self._gui._in_game

	if show_play_safehouse_btn then
		table.insert(buttons, {
			btn = "BTN_X",
			name_id = "menu_cs_enter_safehouse",
			pc_btn = "menu_remove_item",
			callback = callback(self, self, "go_to_safehouse")
		})
	end

	if not managers.menu:is_pc_controller() then
		table.insert(buttons, {
			btn = "BTN_A",
			name_id = "menu_cs_select_challenge"
		})
		table.insert(buttons, {
			btn = "BTN_Y",
			name_id = "menu_cs_claim_reward",
			pc_btn = "menu_modify_item",
			callback = callback(self, self, "claim_reward")
		})
	end

	self._info_container = self:info_panel():panel({
		h = self:info_panel():h()
	})

	if #buttons > 0 then
		self._buttons_container = self:info_panel():panel({
			h = small_font_size * #buttons + PANEL_PADDING * 2
		})

		self._buttons_container:set_bottom(self:info_panel():bottom())
		BoxGuiObject:new(self._buttons_container, {
			sides = {
				1,
				1,
				1,
				1
			}
		})
		self._info_container:set_h(self:info_panel():h() - self._buttons_container:h() - PANEL_PADDING)
	end

	self._buttons = {}
	self._controllers_mapping = {}

	if #buttons > 0 then
		local btn_x = PANEL_PADDING

		for btn, btn_data in pairs(buttons) do
			local new_button = CustomSafehouseGuiButtonItem:new(self._buttons_container, btn_data, btn_x, btn)

			self._buttons[btn] = new_button

			if btn_data.pc_btn then
				self._controllers_mapping[btn_data.pc_btn:key()] = new_button
			end
		end
	end

	local scroll = ScrollablePanel:new(self._info_container, "ChallengeInfoPanel")

	BoxGuiObject:new(scroll:panel(), {
		sides = {
			1,
			1,
			1,
			1
		}
	})
	table.insert(self._scrollable_panels, scroll)

	local text_title = scroll:canvas():text({
		align = "left",
		blend_mode = "add",
		halign = "scale",
		layer = 1,
		name = "TitleText",
		valign = "scale",
		vertical = "top",
		font_size = medium_font_size,
		font = medium_font,
		color = tweak_data.screen_colors.title,
		text = utf8.to_upper(managers.localization:text("menu_cs_daily_title")),
		w = scroll:canvas():w(),
		h = medium_font_size
	})
	local text_desc = scroll:canvas():text({
		align = "left",
		blend_mode = "add",
		halign = "left",
		layer = 1,
		name = "DescText",
		valign = "top",
		vertical = "top",
		word_wrap = true,
		wrap = true,
		font_size = small_font_size,
		font = small_font,
		color = tweak_data.screen_colors.title,
		text = managers.localization:text("menu_cs_daily_desc", {
			NL = "\n"
		}),
		w = scroll:canvas():w(),
		h = medium_font_size,
		w = scroll:canvas():w()
	})

	text_desc:set_top(text_title:bottom() + PANEL_PADDING)
	self:make_fine_text(text_desc)
	scroll:update_canvas_size()
end

function CustomSafehouseGuiPageDaily:daily_panel()
	if not self._daily_panel then
		self._daily_panel = self:panel():panel({})
	end

	return self._daily_panel
end

function CustomSafehouseGuiPageDaily:challenge_panel()
	if not self._challenge_panel then
		local challenge_panel_w = self:daily_panel():w() - self._side_panel:panel():w()
		local side_right = self._side_panel:panel():right()

		self._challenge_panel = self:daily_panel():panel({
			x = side_right,
			y = PANEL_PADDING,
			h = self:daily_panel():h() - PANEL_PADDING * 2,
			w = challenge_panel_w
		})
	end

	return self._challenge_panel
end

function CustomSafehouseGuiPageDaily:is_safehouse_daily(id)
	return managers.custom_safehouse:get_daily(id) and true or false
end

function CustomSafehouseGuiPageDaily:_setup_challenge(id)
	self._reward_buttons = {}

	self:challenge_panel():clear()

	local is_safehouse_daily = self:is_safehouse_daily(id)

	if is_safehouse_daily and managers.custom_safehouse:has_completed_daily() and managers.custom_safehouse:has_rewarded_daily() then
		self:_setup_safehouse_daily_complete()

		return
	end

	local daily_challenge = self._challenges[id]

	if not daily_challenge then
		Application:error("[CustomSafehouseGuiPageDaily:_setup_challenge] invalid challenge:", id)

		return
	end

	local expire_time = EXPIRE_WARN_THRESHOLD

	if is_safehouse_daily then
		local challenge = managers.custom_safehouse:get_daily_challenge()

		if challenge.timestamp then
			local expire_timestamp = challenge.timestamp + managers.custom_safehouse:interval_til_new_daily()
			local current_timestamp = managers.custom_safehouse:get_timestamp()

			expire_time = expire_timestamp - current_timestamp
		end
	elseif daily_challenge.timestamp and daily_challenge.interval then
		local timestamp = daily_challenge.timestamp
		local expire_timestamp = daily_challenge.interval + timestamp
		local current_timestamp = managers.challenge:get_timestamp()

		expire_time = expire_timestamp - current_timestamp
	end

	local expiring = expire_time < EXPIRE_WARN_THRESHOLD
	local daily_info = tweak_data.safehouse:get_daily_data(daily_challenge.id)

	daily_info = daily_info or daily_challenge

	local challenge_h = self:challenge_panel():h()
	local rewards_panels = {}
	local rewards_container, rewards_text_container, reward_text

	if daily_challenge.rewards then
		rewards_container = self:challenge_panel():panel({
			w = self:challenge_panel():w(),
			h = REWARD_SIZE
		})
		rewards_text_container = rewards_container:panel({
			w = self:challenge_panel():w(),
			h = REWARD_SIZE
		})

		rewards_container:set_bottom(self:challenge_panel():bottom() - PANEL_PADDING)

		challenge_h = challenge_h - rewards_container:h() - PANEL_PADDING
	end

	local title_text = managers.localization:to_upper_text(daily_challenge.name_id)
	local title = self:challenge_panel():text({
		text = title_text,
		font = medium_font,
		font_size = medium_font_size,
		selection_color = tweak_data.screen_colors.challenge_title
	})

	if daily_challenge.category ~= "menu" then
		local prefix_id = daily_challenge.category == "safehouse_daily" and "menu_cs_div_safehouse_daily" or "menu_challenge_div_cat_" .. daily_challenge.category
		local prefix_text = prefix_id and managers.localization:to_upper_text(prefix_id) .. ": "
		local prefix_len = utf8.len(prefix_text)

		title:set_text(prefix_text .. title:text())
		title:set_selection(0, prefix_len)
	end

	self:make_fine_text(title)

	local scroll_container_h = challenge_h - title:h() - PANEL_PADDING

	if expiring then
		scroll_container_h = scroll_container_h - PANEL_PADDING * 3
	end

	local scroll_container = self:challenge_panel():panel({
		y = title:bottom(),
		h = scroll_container_h + PANEL_PADDING
	})

	BoxGuiObject:new(scroll_container, {
		sides = {
			1,
			1,
			1,
			1
		}
	})

	local scroll = ScrollablePanel:new(scroll_container, "ChallengePanel", {
		layer = 2,
		padding = PANEL_PADDING
	})

	scroll:on_canvas_updated_callback(callback(self, self, "_update_daily_panel_size"))

	self._challenge_scroll = scroll

	table.insert(self._scrollable_panels, scroll)

	local current_y = 0
	local previous
	local desc_macros = {}

	if daily_challenge.contractor then
		for _, safehouse_contractor in ipairs(tweak_data.safehouse.contractors) do
			if safehouse_contractor.character == daily_challenge.contractor and safehouse_contractor.name_id then
				desc_macros.name_id = managers.localization:text(safehouse_contractor.name_id)

				break
			end
		end
	end

	local description_text = scroll:canvas():text({
		align = "left",
		blend_mode = "add",
		layer = 1,
		name = "DescText",
		valign = "scale",
		vertical = "top",
		word_wrap = true,
		wrap = true,
		font_size = small_font_size,
		font = small_font,
		color = tweak_data.screen_colors.item_stage_2,
		text = managers.localization:text(daily_info.desc_id, desc_macros)
	})
	local _, _, _, h = description_text:text_rect()

	description_text:set_h(h)

	previous = description_text

	if daily_info.global_value then
		local global_text = scroll:canvas():text({
			align = "left",
			blend_mode = "add",
			halign = "scale",
			layer = 1,
			name = "GlobalText",
			valign = "scale",
			vertical = "top",
			word_wrap = true,
			wrap = true,
			font_size = small_font_size,
			font = small_font,
			color = tweak_data.lootdrop.global_values[daily_info.global_value] and tweak_data.lootdrop.global_values[daily_info.global_value].color or tweak_data.screen_colors.title,
			text = managers.localization:text("menu_l_global_value_side_job_" .. daily_info.global_value)
		})
		local _, _, _, h = global_text:text_rect()

		global_text:set_h(h)
		global_text:set_top(previous:bottom() + PANEL_PADDING)

		previous = global_text
	end

	if daily_info.objective_id or daily_info.objectives then
		local objective_title = scroll:canvas():text({
			align = "left",
			blend_mode = "add",
			halign = "scale",
			layer = 1,
			name = "ObjectiveHeader",
			valign = "scale",
			vertical = "top",
			font_size = small_font_size,
			font = small_font,
			color = tweak_data.screen_colors.challenge_title,
			text = utf8.to_upper(managers.localization:text("menu_challenge_objective_title")),
			w = scroll:canvas():w() - PANEL_PADDING,
			h = small_font_size
		})
		local _, _, _, h = objective_title:text_rect()

		objective_title:set_h(h)
		objective_title:set_top(previous:bottom() + PANEL_PADDING)

		previous = objective_title

		local macros = {}

		if daily_challenge.trophy and daily_challenge.trophy.objectives and #daily_challenge.trophy.objectives > 0 then
			local max = 0

			for idx, objective in ipairs(daily_challenge.trophy.objectives) do
				max = math.max(max, objective.max_progress)
			end

			macros.max_progress = tostring(max)
		end

		local objective_count = daily_info.objectives and #daily_info.objectives or 1

		for i = 1, objective_count do
			if daily_info.objectives and daily_info.objectives[i] then
				local max = daily_info.objectives[i].max_progress
				local current = daily_info.objectives[i].progress

				if max and current then
					macros.max_progress = tostring(max)
					macros.progress = tostring(current)
				end
			end

			local objective_str = managers.localization:text(daily_info.objective_id or daily_info.objectives[i].desc_id, macros)

			if daily_info.objectives[i].display == false then
				objective_str = ""
			end

			if objective_str ~= "" and objective_str ~= " " then
				local objective_text = scroll:canvas():text({
					align = "left",
					blend_mode = "add",
					halign = "scale",
					layer = 1,
					name = "ObjectiveText",
					valign = "scale",
					vertical = "top",
					word_wrap = true,
					wrap = true,
					font_size = small_font_size,
					font = small_font,
					color = tweak_data.screen_colors.title,
					text = objective_str
				})
				local _, _, _, h = objective_text:text_rect()

				objective_text:set_h(h)
				objective_text:set_top(previous:bottom())

				previous = objective_text
			end
		end
	end

	if daily_info.show_progress then
		local progress_title = scroll:canvas():text({
			align = "left",
			blend_mode = "add",
			halign = "scale",
			layer = 1,
			name = "ProgressHeader",
			valign = "scale",
			vertical = "top",
			font_size = small_font_size,
			font = small_font,
			color = tweak_data.screen_colors.challenge_title,
			text = utf8.to_upper(managers.localization:text("menu_unlock_progress")),
			h = small_font_size
		})
		local _, _, _, h = progress_title:text_rect()

		progress_title:set_h(h)
		progress_title:set_top(previous:bottom() + PANEL_PADDING)

		previous = progress_title
		self._progress_items = {}

		local objectives = daily_challenge.trophy and daily_challenge.trophy.objectives or daily_challenge.objectives

		for idx, objective in ipairs(objectives) do
			if objective.challenge_choices then
				local tl_menu_objective_or = managers.localization:text("menu_objective_or")

				for index, choice_objective in ipairs(objective.challenge_choices) do
					local item = CustomSafehouseGuiProgressItem:new(scroll:canvas(), choice_objective)

					item:set_top(previous:bottom())

					previous = item

					table.insert(self._progress_items, item)

					if index ~= #objective.challenge_choices then
						local or_string = scroll:canvas():text({
							font_size = small_font_size,
							font = small_font,
							text = tl_menu_objective_or,
							y = previous:bottom()
						})

						previous = or_string

						self:make_fine_text(or_string)
						table.insert(self._progress_items, or_string)
					end
				end
			else
				local item = CustomSafehouseGuiProgressItem:new(scroll:canvas(), objective)

				item:set_top(previous:bottom())

				previous = item

				table.insert(self._progress_items, item)
			end
		end
	end

	if daily_challenge.rewards then
		local updated_challenge = self:is_safehouse_daily(id) and managers.custom_safehouse:get_daily_challenge() or managers.challenge:get_active_challenge(id)

		updated_challenge = updated_challenge or managers.event_jobs:get_challenge(id)
		updated_challenge = updated_challenge or managers.tango:get_challenge(id)

		for _, side_job_dlc in ipairs(managers.generic_side_jobs:side_jobs()) do
			if side_job_dlc.manager:can_progress() then
				updated_challenge = updated_challenge or side_job_dlc.manager:get_challenge(id)
			end
		end

		updated_challenge = updated_challenge or daily_challenge

		local rewards_panel = rewards_container:panel({
			w = REWARD_SIZE * #daily_challenge.rewards,
			h = REWARD_SIZE
		})

		rewards_panel:set_x(rewards_container:w() - rewards_panel:w())
		rewards_panel:set_y(rewards_container:h() - rewards_panel:h())
		BoxGuiObject:new(rewards_panel, {
			sides = {
				1,
				1,
				1,
				1
			}
		})
		table.insert(rewards_panels, rewards_panel)

		local reward_title_text = updated_challenge.rewarded and managers.localization:to_upper_text(updated_challenge.rewarded_title_id or "menu_cn_rewarded") or managers.localization:to_upper_text(updated_challenge.reward_title_id or "menu_reward")
		local reward_title = rewards_text_container:text({
			align = "left",
			blend_mode = "add",
			halign = "left",
			layer = 1,
			name = "RewardHeader",
			valign = "top",
			vertical = "top",
			font_size = small_font_size,
			font = small_font,
			color = tweak_data.screen_colors.challenge_title,
			text = reward_title_text,
			w = rewards_container:w(),
			x = PANEL_PADDING,
			y = PANEL_PADDING
		})

		self:make_fine_text(reward_title)

		local first = true

		for idx, reward in ipairs(updated_challenge.rewards) do
			local rewards_panel

			rewards_panel = rewards_panels[1]

			local reward_item = CustomSafehouseGuiRewardItem:new(self, rewards_panel, idx, updated_challenge, reward, id, nil)

			reward_item:panel():set_x((idx - 1) * REWARD_SIZE)
			table.insert(self._reward_buttons, reward_item)

			if not managers.menu:is_pc_controller() then
				reward_item:set_selected(first)

				first = false
			end
		end

		if daily_challenge.reward_s or daily_challenge.reward_id then
			local reward_text_str = daily_challenge.reward_s or daily_challenge.reward_id and managers.localization:text(daily_challenge.reward_id) or ""

			reward_text = rewards_text_container:text({
				align = "left",
				blend_mode = "add",
				halign = "scale",
				layer = 1,
				name = "RewardBody",
				valign = "scale",
				vertical = "top",
				word_wrap = true,
				wrap = true,
				font_size = small_font_size,
				font = small_font,
				text = reward_text_str,
				w = rewards_container:w() - PANEL_PADDING * 4,
				h = rewards_text_container:h() - reward_title:bottom() - PANEL_PADDING,
				x = PANEL_PADDING * 2
			})

			reward_text:set_top(reward_title:bottom())
		elseif daily_challenge.reward_type == "tango" then
			local reward_macros = {}

			for _, reward_data in ipairs(daily_challenge.rewards) do
				if reward_data.tango_mask then
					if tweak_data.blackmarket.masks[reward_data.tango_mask] then
						reward_macros.mask = managers.localization:text(tweak_data.blackmarket.masks[reward_data.tango_mask].name_id)
					end
				elseif reward_data.item_entry then
					local entry = tweak_data:get_raw_value("blackmarket", reward_data.type_items, reward_data.item_entry)

					if entry then
						reward_macros[reward_data.type_items == "masks" and "mask" or reward_data.type_items] = managers.localization:text(entry.name_id)
					end
				end
			end

			local reward_text_str = managers.localization:text("menu_tango_reward", reward_macros)

			reward_text = rewards_text_container:text({
				align = "left",
				blend_mode = "add",
				halign = "scale",
				layer = 1,
				name = "RewardBody",
				valign = "scale",
				vertical = "top",
				word_wrap = true,
				wrap = true,
				font_size = small_font_size,
				font = small_font,
				text = reward_text_str,
				w = rewards_container:w() - PANEL_PADDING * 4,
				h = rewards_text_container:h() - reward_title:bottom() - PANEL_PADDING,
				x = PANEL_PADDING * 2
			})

			reward_text:set_top(reward_title:bottom())
		end

		if expiring then
			local expiry_panel = self:challenge_panel():panel({
				w = self:challenge_panel():w(),
				h = small_font_size
			})

			expiry_panel:set_bottom(rewards_container:top() - PANEL_PADDING)
			expiry_panel:rect({
				color = tweak_data.screen_colors.important_2:with_alpha(0.2)
			})

			self._expire_panel = expiry_panel
			self._expire_timer = expiry_panel:text({
				align = "center",
				blend_mode = "add",
				halign = "center",
				name = "ExpiryTime",
				text = "",
				valign = "top",
				vertical = "top",
				font_size = small_font_size,
				font = small_font,
				color = tweak_data.screen_colors.important_2:with_alpha(0.3)
			})
		end

		rewards_text_container:set_w((rewards_panels and rewards_panels[1] and rewards_panels[1]:left() or 0) - PANEL_PADDING)
		BoxGuiObject:new(rewards_text_container, {
			sides = {
				1,
				1,
				1,
				1
			}
		})
	end

	scroll:update_canvas_size()
end

function CustomSafehouseGuiPageDaily:_update_daily_panel_size(new_width)
	if not self._challenge_scroll or not alive(self._challenge_scroll:panel()) then
		return
	end

	local canvas = self._challenge_scroll:canvas()
	local desc_text = canvas:child("DescText")

	if new_width == desc_text:w() then
		return
	end

	local global_text = canvas:child("GlobalText")
	local objective_title = canvas:child("ObjectiveHeader")
	local objective_text = canvas:child("ObjectiveText")
	local progress_title = canvas:child("ProgressHeader")
	local previous = desc_text or global_text or objective_title or objective_text or progress_title

	if alive(desc_text) then
		desc_text:set_w(new_width)

		local _, _, _, h = desc_text:text_rect()

		desc_text:set_h(h)
		desc_text:set_top(0)

		previous = desc_text
	end

	if alive(global_text) then
		global_text:set_w(new_width)

		local _, _, _, h = global_text:text_rect()

		global_text:set_h(h)
		global_text:set_top(previous:bottom())

		previous = global_text
	end

	if alive(objective_title) then
		objective_title:set_w(new_width)

		local _, _, _, h = objective_title:text_rect()

		objective_title:set_h(h)
		objective_title:set_top(previous:bottom() + PANEL_PADDING)

		previous = objective_title
	end

	if alive(objective_text) then
		objective_text:set_w(new_width)

		local _, _, _, h = objective_text:text_rect()

		objective_text:set_h(h)
		objective_text:set_top(previous:bottom())

		previous = objective_text
	end

	if alive(progress_title) then
		progress_title:set_w(new_width)

		local _, _, _, h = progress_title:text_rect()

		progress_title:set_h(h)
		progress_title:set_top(previous:bottom() + PANEL_PADDING)

		previous = progress_title
	end

	if self._progress_items then
		for idx, item in ipairs(self._progress_items) do
			if item.panel and alive(item:panel()) then
				item:set_w(new_width)
				item:set_top(previous:bottom())

				previous = item
			end
		end
	end
end

function CustomSafehouseGuiPageDaily:complete_panel()
	if not alive(self._complete_panel) then
		self._complete_panel = self:challenge_panel():panel({})
	end

	return self._complete_panel
end

function CustomSafehouseGuiPageDaily:_setup_safehouse_daily_complete()
	self._reward_buttons = {}

	self:challenge_panel():clear()
	self:challenge_panel():set_h(self:daily_panel():h() - PANEL_PADDING * 2)

	local scroll = ScrollablePanel:new(self:complete_panel(), "DailyPanel")

	BoxGuiObject:new(scroll:panel(), {
		sides = {
			1,
			1,
			1,
			1
		}
	})

	self._challenge_scroll = scroll

	table.insert(self._scrollable_panels, scroll)

	local header = scroll:canvas():text({
		align = "center",
		blend_mode = "add",
		halign = "center",
		layer = 1,
		name = "DailyCompleteTitle",
		valign = "top",
		vertical = "top",
		font_size = medium_font_size,
		font = medium_font,
		color = tweak_data.screen_colors.challenge_title,
		text = utf8.to_upper(managers.localization:text("menu_es_daily_complete")),
		w = scroll:canvas():w()
	})

	self:make_fine_text(header)
	header:set_center_x(scroll:panel():center_x())
	header:set_y(scroll:panel():center_y() - medium_font_size * 3)

	local timer_panel = scroll:canvas():panel({
		name = "DailyRenewPanel",
		w = scroll:canvas():w() * 0.9,
		h = medium_font_size
	})

	timer_panel:set_left(scroll:panel():w() * 0.5 - timer_panel:w() * 0.5)
	timer_panel:set_top(header:bottom() + PANEL_PADDING)
	timer_panel:rect({
		color = tweak_data.screen_colors.challenge_title:with_alpha(0.4)
	})

	local timer_text = timer_panel:text({
		align = "center",
		blend_mode = "add",
		halign = "center",
		layer = 1,
		name = "TimerText",
		text = "",
		valign = "top",
		vertical = "top",
		font_size = medium_font_size,
		font = medium_font,
		color = tweak_data.screen_colors.challenge_title:with_alpha(1)
	})

	self._renew_timer = timer_text

	local text = scroll:canvas():text({
		align = "center",
		blend_mode = "add",
		halign = "center",
		layer = 1,
		name = "DailyCompleteInfo",
		valign = "top",
		vertical = "top",
		font_size = small_font_size,
		font = small_font,
		color = tweak_data.screen_colors.text,
		text = managers.localization:text("menu_es_daily_complete_desc"),
		w = scroll:canvas():w() * 0.7
	})
	local _, _, _, text_h = text:text_rect()

	text:set_h(text_h)
	text:set_center_x(scroll:panel():center_x())
	text:set_top(timer_panel:bottom() + PANEL_PADDING)
	scroll:update_canvas_size()
end

function CustomSafehouseGuiPageDaily:_set_selected(item)
	if self._selected_item then
		self._selected_item:set_selected(false)
	end

	self._selected_item = item

	if item then
		self._selected_item:set_selected(true)
	end
end

function CustomSafehouseGuiPageDaily:_create_renew_timestamp_string_extended(timestamp)
	local minutes = 59 - tonumber(Application:date("%M"))
	local seconds = 59 - tonumber(Application:date("%S"))
	local expire_string = ""

	if timestamp >= 24 then
		expire_string = managers.localization:to_upper_text("menu_daily_renew_time_extended_with_days", {
			days = math.floor(timestamp / 24),
			hours = timestamp % 24,
			minutes = minutes,
			seconds = seconds
		})
	elseif timestamp >= 0 then
		expire_string = managers.localization:to_upper_text("menu_daily_renew_time_extended", {
			hours = timestamp,
			minutes = minutes,
			seconds = seconds
		})
	else
		expire_string = managers.localization:to_upper_text("menu_daily_rewnew_soon")
	end

	return expire_string
end

function CustomSafehouseGuiPageDaily:update_renew_timer()
	if alive(self._renew_timer) then
		local challenge = managers.custom_safehouse:get_daily_challenge()
		local expire_timestamp = challenge.timestamp + managers.custom_safehouse:interval_til_new_daily()
		local current_timestamp = managers.custom_safehouse:get_timestamp()
		local expire_time = expire_timestamp - current_timestamp
		local expire_string = self:_create_renew_timestamp_string_extended(expire_time)

		self._renew_timer:set_text(expire_string)
	end
end

function CustomSafehouseGuiPageDaily:move_button(dir)
	local current_button

	for i, button in ipairs(self._side_panel_buttons) do
		if button:is_selected() then
			button:set_selected(false)

			current_button = i
		end
	end

	if not current_button then
		current_button = 1
		dir = 0
	end

	if dir > 0 then
		dir = 1
	elseif dir < 0 then
		dir = -1
	end

	local next_button = current_button + dir

	if next_button > #self._side_panel_buttons then
		next_button = 1
	elseif next_button < 1 then
		next_button = #self._side_panel_buttons
	end

	local to_select = self._side_panel_buttons[next_button]

	to_select:set_selected(true)
	self:_scroll_to_show(to_select._panel)
end

function CustomSafehouseGuiPageDaily:_scroll_to_show(top_or_item, bottom)
	local top

	if top_or_item.top and top_or_item.bottom then
		top = top_or_item:top() - 24
		bottom = top_or_item:bottom()
	end

	bottom = bottom - self._side_panel:scroll_panel():h()

	local cur = -self._side_panel:canvas():y()

	if top < cur then
		self._side_panel:scroll_to(top)
	elseif cur < bottom then
		self._side_panel:scroll_to(bottom)
	end
end

function CustomSafehouseGuiPageDaily:move_reward_button(dir)
	if not self._reward_buttons or #self._reward_buttons == 0 then
		return
	end

	local current_button

	for i, button in ipairs(self._reward_buttons) do
		if button:is_selected() then
			button:set_selected(false)

			current_button = i
		end
	end

	if not current_button then
		current_button = 1
		dir = 0
	end

	if dir > 0 then
		dir = 1
	elseif dir < 0 then
		dir = -1
	end

	local next_button = current_button + dir

	if next_button > #self._reward_buttons then
		next_button = 1
	elseif next_button < 1 then
		next_button = #self._reward_buttons
	end

	self._reward_buttons[next_button]:set_selected(true)
end

function CustomSafehouseGuiPageDaily:_update_controller(t, dt)
	if managers.system_menu and managers.system_menu:is_active() then
		return
	end

	local cx, cy = managers.menu_component:get_right_controller_axis()

	if cy ~= 0 and self._challenge_scroll then
		self._challenge_scroll:perform_scroll(math.abs(cy * 500 * dt), math.sign(cy))
	end
end

function CustomSafehouseGuiPageDaily:confirm_pressed()
	for _, button in ipairs(self._side_panel_buttons) do
		if button:is_selected() then
			self:select_challenge(button:get_custom_data())

			break
		end
	end
end

function CustomSafehouseGuiPageDaily:move_up()
	self:move_button(-1)
end

function CustomSafehouseGuiPageDaily:move_down()
	self:move_button(1)
end

function CustomSafehouseGuiPageDaily:move_left()
	self:move_reward_button(-1)
end

function CustomSafehouseGuiPageDaily:move_right()
	self:move_reward_button(1)
end

function CustomSafehouseGuiPageDaily:claim_reward()
	for i, button in ipairs(self._reward_buttons) do
		if button:is_selected() then
			button:trigger()
		end
	end
end

function CustomSafehouseGuiPageDaily:update(t, dt)
	if not self._active then
		return
	end

	if not managers.menu:is_pc_controller() then
		self:_update_controller(t, dt)
	end

	if self:is_safehouse_daily(self._current_challenge) and managers.custom_safehouse:is_daily_new() then
		managers.custom_safehouse:mark_daily_as_seen()
	end

	if self._challenge_scroll and alive(self._challenge_scroll:panel()) then
		local is_safehouse_daily = self:is_safehouse_daily(self._current_challenge)
		local is_safehouse_daily_completed = is_safehouse_daily and managers.custom_safehouse:has_completed_daily()
		local is_normal_daily_completed = not is_safehouse_daily and self._challenges[self._current_challenge] and self._challenges[self._current_challenge].completed or false

		if is_safehouse_daily_completed or is_normal_daily_completed then
			self:update_renew_timer()

			if alive(self._expire_panel) then
				self._expire_panel:set_visible(false)
			end
		elseif alive(self._expire_timer) then
			local expire_string = ""

			if is_safehouse_daily then
				local challenge = managers.custom_safehouse:get_daily_challenge()
				local timestamp = challenge.timestamp
				local expire_timestamp = managers.custom_safehouse:daily_challenge_interval() + timestamp
				local current_timestamp = managers.custom_safehouse:get_timestamp()
				local expire_time = expire_timestamp - current_timestamp

				expire_string = self:_create_timestamp_string_extended(expire_time)
			else
				local challenge = self._challenges[self._current_challenge]

				if challenge and challenge.timestamp then
					local timestamp = challenge.timestamp
					local expire_timestamp = challenge.interval + timestamp
					local current_timestamp = managers.challenge:get_timestamp()
					local expire_time = expire_timestamp - current_timestamp

					expire_string = self:_create_timestamp_string_extended(expire_time)
				end
			end

			if utf8.len(expire_string) > 0 then
				self._expire_timer:set_text(utf8.to_upper(expire_string))
			end
		end
	end

	self:_update_animation(t, dt)
end

function CustomSafehouseGuiPageDaily:_update_animation(t, dt)
	if self._anim_state and self[self._anim_state] then
		self[self._anim_state](self, t, dt)
	end
end

function CustomSafehouseGuiPageDaily:_update_hide_daily(t, dt)
	if alive(self:daily_panel()) and alive(self:challenge_panel()) then
		self._complete_t = (self._complete_t or 0) + dt

		if self._complete_t > 1 then
			local h = self:challenge_panel():h()

			h = h - h * 4 * dt

			self:challenge_panel():set_h(h)

			if self._anim_box then
				self._anim_box:close()
			end

			if h <= 1 then
				self._complete_t = nil

				self:set_animation_state("_update_show_complete")
			else
				self._anim_box = BoxGuiObject:new(self:challenge_panel(), {
					sides = {
						1,
						1,
						0,
						2
					}
				})
			end
		end
	end
end

function CustomSafehouseGuiPageDaily:_update_show_complete(t, dt)
	local title = self._challenge_scroll:canvas():child("DailyCompleteTitle")
	local info = self._challenge_scroll:canvas():child("DailyCompleteInfo")
	local panel = self._challenge_scroll:canvas():child("DailyRenewPanel")

	if not title or not info or not panel then
		return
	end

	if not self._complete_panel then
		self:_setup_safehouse_daily_complete()
		self._challenge_scroll:canvas():child("DailyCompleteTitle"):set_visible(false)
		self._challenge_scroll:canvas():child("DailyCompleteInfo"):set_visible(false)
		self._challenge_scroll:canvas():child("DailyRenewPanel"):set_visible(false)
		self._renew_timer:set_visible(false)
	end

	self._complete_t = (self._complete_t or 0) + dt

	local base_time = 0.8
	local step_time = 0.5

	if base_time < self._complete_t and not title:visible() then
		title:set_visible(true)
		managers.menu_component:post_event("box_tick")
	end

	if self._complete_t > base_time + step_time and not panel:visible() then
		panel:set_visible(true)
		self._renew_timer:set_visible(true)
		managers.menu_component:post_event("box_tick")
	end

	if self._complete_t > base_time + step_time * 2 and not info:visible() then
		info:set_visible(true)
		managers.menu_component:post_event("box_tick")
		self:finish_animation()
	end
end

function CustomSafehouseGuiPageDaily:set_animation_state(state)
	self._anim_state = state
end

function CustomSafehouseGuiPageDaily:finish_animation()
	self:challenge_panel():set_h(self:daily_panel():h() - PANEL_PADDING * 2)
	self:set_animation_state(nil)
end

function CustomSafehouseGuiPageDaily:mouse_moved(button, x, y)
	if not self._active then
		return
	end

	for i, panel in pairs(self._scrollable_panels) do
		if panel and alive(panel:panel()) then
			local values = {
				panel:mouse_moved(button, x, y)
			}

			if values[1] ~= nil then
				return unpack(values)
			end
		end
	end

	local button_highlighted = false

	for _, button in ipairs(self._buttons) do
		if not button_highlighted and button:inside(x, y) then
			button:set_selected(true)

			button_highlighted = true
		else
			button:set_selected(false)
		end
	end

	if not button_highlighted then
		for _, button in ipairs(self._side_panel_buttons) do
			if not button_highlighted and button:inside(x, y) then
				button:set_selected(true)

				button_highlighted = true
			else
				button:set_selected(false)
			end
		end
	end

	if not button_highlighted then
		for _, button in ipairs(self._reward_buttons) do
			if not button_highlighted and button:inside(x, y) then
				button:set_selected(true)

				button_highlighted = true
			else
				button:set_selected(false)
			end
		end
	end

	if button_highlighted then
		return button_highlighted, "link"
	end
end

function CustomSafehouseGuiPageDaily:mouse_clicked(o, button, x, y)
	if not self._active then
		return
	end

	for idx, button in pairs(self._buttons or {}) do
		if button:inside(x, y) then
			button:trigger()

			return true
		end
	end

	for _, button in pairs(self._side_panel_buttons or {}) do
		if button:inside(x, y) then
			self:select_challenge(button:get_custom_data())

			return true
		end
	end

	for idx, button in pairs(self._reward_buttons or {}) do
		if button:inside(x, y) then
			button:trigger()

			return true
		end
	end
end

function CustomSafehouseGuiPageDaily:mouse_pressed(button, x, y)
	if not self._active then
		return
	end

	for i, panel in pairs(self._scrollable_panels) do
		if panel and alive(panel:panel()) then
			local values = {
				panel:mouse_pressed(button, x, y)
			}

			if values[1] ~= nil then
				return unpack(values)
			end
		end
	end
end

function CustomSafehouseGuiPageDaily:mouse_released(button, x, y)
	if not self._active then
		return
	end

	for i, panel in pairs(self._scrollable_panels) do
		if panel and alive(panel:panel()) then
			local values = {
				panel:mouse_released(button, x, y)
			}

			if values[1] ~= nil then
				self._prevent_click = (self._prevent_click or 0) + 1

				return unpack(values)
			end
		end
	end
end

function CustomSafehouseGuiPageDaily:mouse_wheel_up(x, y)
	if not self._active then
		return
	end

	for i, panel in pairs(self._scrollable_panels) do
		if panel and alive(panel:panel()) then
			local values = {
				panel:scroll(x, y, 1)
			}

			if values[1] ~= nil then
				return unpack(values)
			end
		end
	end
end

function CustomSafehouseGuiPageDaily:mouse_wheel_down(x, y)
	if not self._active then
		return
	end

	for i, panel in pairs(self._scrollable_panels) do
		if panel and alive(panel:panel()) then
			local values = {
				panel:scroll(x, y, -1)
			}

			if values[1] ~= nil then
				return unpack(values)
			end
		end
	end
end

function CustomSafehouseGuiPageDaily:get_legend()
	local legend = {}
	local id = self._current_challenge

	if id then
		local challenge = managers.challenge:get_active_challenge(id) or managers.tango:get_challenge(id) or managers.generic_side_jobs:get_challenge(id) or managers.event_jobs:get_challenge(id)

		if challenge then
			local completed = self:is_safehouse_daily(id) and managers.custom_safehouse:has_completed_daily(id) or challenge.completed
			local rewarded = self:is_safehouse_daily(id) and managers.custom_safehouse:has_rewarded_daily(id) or challenge.rewarded

			if completed and not rewarded then
				table.insert(legend, "claim_reward")
			end
		end
	end

	if self._challenge_scroll:is_scrollable() then
		table.insert(legend, "scroll")
	end

	table.insert(legend, "move")
	table.insert(legend, "back")

	return legend
end

CustomSafehouseGuiRewardItem = CustomSafehouseGuiRewardItem or class(CustomSafehouseGuiItem)
CustomSafehouseGuiRewardItem.ALPHA_IMG_FULL = 1
CustomSafehouseGuiRewardItem.ALPHA_IMG_SELECTED = 0.75
CustomSafehouseGuiRewardItem.ALPHA_NORMAL = 1
CustomSafehouseGuiRewardItem.ALPHA_REWARDED = 0.75
CustomSafehouseGuiRewardItem.ANIM_LIFT = 0.05

function CustomSafehouseGuiRewardItem:init(daily_page, panel, order, challenge, reward_data, id, is_safehouse_daily)
	self._daily_page = daily_page
	self._challenge = challenge or {}
	self._reward = reward_data or {}
	self._order = order or 0
	self._id = id
	self._is_safehouse_daily = is_safehouse_daily or false

	local texture_path, texture_color, texture_rect, reward_string
	local is_texture_path_preset = not not reward_data.texture_path
	local is_resizing, is_rotating
	local is_pattern = false
	local is_material = false
	local is_weapon = false
	local is_weapon_mod = false

	if reward_data[1] == "safehouse_coins" then
		texture_path = "guis/dlcs/chill/textures/pd2/safehouse/continental_coins_drop"
		reward_string = managers.localization:text("menu_es_safehouse_reward_coins", {
			amount = managers.experience:cash_string(reward_data[2], "")
		})
		self._is_safehouse_daily = true
	elseif reward_data.choose_weapon_reward then
		reward_string = managers.localization:text("menu_challenge_choose_weapon_mod")
		texture_path = "guis/textures/pd2/icon_modbox_df"
	elseif #reward_data > 0 then
		texture_path = reward_data.texture_path or "guis/dlcs/sj2/reward_icons/reward_icons_weapon_mod"
		texture_rect = reward_data.texture_rect
		reward_string = reward_data.name_s or managers.localization:text(reward_data.name_id or "menu_challenge_choose_reward")
	elseif reward_data.type_items == "suit_variations" then
		local player_style_id = reward_data.item_entry[1]
		local suit_variation_id = reward_data.item_entry[2]
		local player_style_data = tweak_data:get_raw_value("blackmarket", "player_styles", player_style_id)
		local suit_variation_data = player_style_data and player_style_data.material_variations and player_style_data.material_variations[suit_variation_id]

		if suit_variation_data then
			local guis_catalog = "guis/"
			local bundle_folder = suit_variation_data.texture_bundle_folder or player_style_data.texture_bundle_folder

			if bundle_folder then
				guis_catalog = guis_catalog .. "dlcs/" .. tostring(bundle_folder) .. "/"
			end

			texture_path = guis_catalog .. "textures/pd2/blackmarket/icons/player_styles/" .. player_style_id
			texture_path = texture_path .. "_" .. suit_variation_id
			reward_string = managers.localization:text(suit_variation_data.name_id)
		end
	elseif reward_data.type_items == "offshore" then
		local td = tweak_data:get_raw_value("blackmarket", "cash", reward_data.item_entry)

		if td then
			texture_path = "guis/textures/pd2/blackmarket/cash_drop"
			reward_string = managers.experience:cash_string(managers.money:get_loot_drop_cash_value(td.value_id))
		end
	elseif reward_data.type_items == "perkdeck" then
		local td = tweak_data.skilltree.specializations[reward_data.item_entry][9]
		local guis_catalog = "guis/"

		if td.texture_bundle_folder then
			guis_catalog = guis_catalog .. "dlcs/" .. tostring(td.texture_bundle_folder) .. "/"
		end

		local atlas_name = td.icon_atlas or "icons_atlas"

		texture_path = guis_catalog .. "textures/pd2/specialization/" .. atlas_name

		local texture_rect_x = td.icon_xy and td.icon_xy[1] or 0
		local texture_rect_y = td.icon_xy and td.icon_xy[2] or 0

		texture_rect = {
			texture_rect_x * 64,
			texture_rect_y * 64,
			64,
			64
		}
		reward_string = managers.localization:text(tweak_data.skilltree.specializations[reward_data.item_entry].name_id)
		is_resizing = 0.65
	elseif reward_data.item_entry then
		local id = reward_data.item_entry
		local category = reward_data.type_items

		is_material = category == "materials"

		if category == "upgrades" then
			category = managers.upgrades:get_category(id)
		end

		if category == "melee_weapon" then
			category = "melee_weapons"
		end

		local td = tweak_data:get_raw_value("blackmarket", category, id) or tweak_data:get_raw_value(category, id)

		if td then
			local guis_catalog = "guis/"
			local bundle_folder = td.texture_bundle_folder

			if bundle_folder then
				guis_catalog = guis_catalog .. "dlcs/" .. tostring(bundle_folder) .. "/"
			end

			if category == "textures" then
				texture_path = reward_data.texture_path or td.texture
				reward_string = reward_data.name_s or managers.localization:text(reward_data.name_id or td.name_id)
				is_pattern = true
			elseif category == "cash" then
				texture_path = reward_data.texture_path or "guis/textures/pd2/blackmarket/cash_drop"
				reward_string = managers.experience:cash_string(managers.money:get_loot_drop_cash_value(td.value_id))
			elseif category == "xp" then
				local amount = managers.blackmarket:get_loot_drop_xp_value_scaled(td.value_id)

				texture_path = reward_data.texture_path or "guis/textures/pd2/blackmarket/xp_drop"
				reward_string = amount .. " XP"
			else
				if category == "materials" then
					is_resizing = 0.7
				elseif category == "weapon_skins" or category == "gloves" or category == "weapon_mods" and tweak_data.weapon.factory.parts[id] and tweak_data.weapon.factory.parts[id].type and tweak_data.weapon.factory.parts[id].type == "charm" then
					is_resizing = 1.2
				end

				if category == "weapon_mods" or category == "weapon_bonus" then
					category = "mods"
					is_weapon_mod = true
				elseif category == "weapon" then
					category = "weapons"
					is_weapon = true
				end

				if not is_texture_path_preset and is_material then
					texture_path, texture_color = managers.blackmarket:get_mask_materials_icon(id)
				end

				texture_path = texture_path or reward_data.texture_path or guis_catalog .. "textures/pd2/blackmarket/icons/" .. category .. "/" .. id
				reward_string = reward_data.name_s or managers.localization:text(reward_data.name_id or td.name_id)
			end
		end
	elseif reward_data.tango_weapon_part then
		texture_path = "guis/dlcs/tng/textures/pd2/blackmarket/icons/side_job_rewards/gage_mod_rewards"
		reward_string = managers.localization:text("menu_tango_reward_weapon_part")
	end

	self._panel = panel:panel({
		w = REWARD_SIZE,
		h = REWARD_SIZE
	})
	self._reward_string = reward_string
	self._text = self._panel:text({
		align = "center",
		blend_mode = "add",
		halign = "scale",
		layer = 2,
		name = "text",
		valign = "scale",
		vertical = "bottom",
		word_wrap = true,
		wrap = true,
		font_size = small_font_size,
		font = small_font,
		color = tweak_data.screen_colors.title,
		text = self._reward_string,
		w = self._panel:w() - PANEL_PADDING,
		h = small_font_size * 2
	})

	BlackMarketGui.make_fine_text(self, self._text)
	self._text:set_size(math.ceil(self._text:w()), math.ceil(self._text:h()))
	self._text:set_bottom(self._panel:bottom() - PANEL_PADDING * 0.5)
	self._text:set_x(self._panel:w() * 0.5 - self._text:w() * 0.5)

	self._image = self._panel:bitmap({
		layer = 1,
		texture = texture_path,
		texture_rect = texture_rect,
		color = texture_color
	})

	local ratio_w = self._image:w() / self._image:h()
	local ratio_h = self._image:h() / self._image:w()

	if self._image:w() > self._image:h() then
		ratio_w = 1
		ratio_h = self._image:h() / self._image:w()
	else
		ratio_w = self._image:w() / self._image:h()
		ratio_h = 1
	end

	self._image:set_w(panel:h() * 0.8 * ratio_w)
	self._image:set_h(panel:h() * 0.8 * ratio_h)

	if not is_texture_path_preset then
		if is_pattern then
			self._image:set_render_template(Idstring("VertexColorTexturedPatterns"))
			self._image:set_blend_mode("normal")
		end

		if is_resizing then
			self._image:set_w(panel:h() * is_resizing * ratio_w)
			self._image:set_h(panel:h() * is_resizing * ratio_h)
		end

		if is_rotating then
			self._image:set_rotation(is_rotating)
		end
	end

	self._image:set_center_y(self._panel:h() * 0.5)
	self._image:set_center_x(self._panel:w() * 0.5)
	self:chk_status()
	self:set_active(true)
end

function CustomSafehouseGuiRewardItem:chk_status()
	print("[CustomSafehouseGuiRewardItem:chk_status]", inspect(self._challenge), inspect(self._reward))

	if self._reward.rewarded or self._challenge.multi_choice_rewards and not self._reward.chosen_one then
		self._panel:set_alpha(CustomSafehouseGuiRewardItem.ALPHA_REWARDED)
	else
		self._panel:set_alpha(CustomSafehouseGuiRewardItem.ALPHA_NORMAL)
	end

	self:chk_show_glow(self._challenge.completed)
end

function CustomSafehouseGuiRewardItem:chk_show_glow(completed)
	if not self._reward then
		return
	end

	if completed and not self._reward.rewarded or self._reward.chosen_one then
		local glow_size = math.min(self._panel:w(), self._panel:h()) * 1.5

		self._glow = self._glow or self._panel:bitmap({
			alpha = 0,
			blend_mode = "add",
			rotation = 360,
			texture = "guis/textures/pd2/hot_cold_glow",
			w = glow_size,
			h = glow_size
		})

		self._glow:set_center(self._panel:w() * 0.5, self._panel:h() * 0.5)

		local glow_color

		if not not self._reward.chosen_one then
			glow_color = tweak_data.screen_colors.community_color
		end

		self._glow:set_color(glow_color or tweak_data.screen_colors.challenge_completed_color)

		if not self._glowing then
			local function glow_anim(o)
				while true do
					over(5, function(p)
						o:set_alpha(math.abs(math.sin(p * 360)) * 0.6)
					end)
				end
			end

			self._glow:animate(glow_anim)

			self._glowing = true
		end

		if not managers.menu:is_pc_controller() then
			self._border = BoxGuiObject:new(self._panel, {
				sides = {
					1,
					1,
					1,
					1
				}
			})

			self._border:hide()
		end
	elseif self._glow and self._glowing then
		local function glow_fade_anim(o)
			local starting_alpha = o:alpha()
			local length = 2

			over(length, function(p)
				o:set_alpha(math.lerp(starting_alpha, 0, p / length))
			end)
			o:set_alpha(0)
		end

		self._glow:stop()
		self._glow:animate(glow_fade_anim)

		self._glowing = false
	end
end

function CustomSafehouseGuiRewardItem:panel()
	return self._panel
end

function CustomSafehouseGuiRewardItem:refresh()
	if managers.menu:is_pc_controller() then
		self._text:set_visible(self._selected or self._reward.completed)
		self._image:set_alpha(self._selected and CustomSafehouseGuiRewardItem.ALPHA_IMG_SELECTED or CustomSafehouseGuiRewardItem.ALPHA_IMG_FULL)
	else
		self._text:set_visible(true)
		self._image:set_alpha(CustomSafehouseGuiRewardItem.ALPHA_IMG_FULL)
	end
end

function CustomSafehouseGuiRewardItem:set_selected(selected, ...)
	CustomSafehouseGuiRewardItem.super.set_selected(self, selected, ...)

	if self._border then
		self._border:set_visible(selected)
	end
end

function CustomSafehouseGuiRewardItem:inside(x, y)
	return self._panel:inside(x, y)
end

function CustomSafehouseGuiRewardItem:trigger()
	print("[CustomSafehouseGuiRewardItem] Trigger! Active:", self:is_active())

	if self:is_active() then
		print("[CustomSafehouseGuiRewardItem] Breakdown", inspect({
			__ID = self._id,
			_is_safehouse_daily = self._is_safehouse_daily,
			has_rewarded_daily = managers.custom_safehouse:has_rewarded_daily(),
			has_completed_daily = managers.custom_safehouse:has_completed_daily(),
			is_tango = not not managers.tango:get_challenge(self._id),
			active_challenge_comp = managers.challenge:get_active_challenge(self._id) and managers.challenge:get_active_challenge(self._id).completed or false
		}))

		if self._is_safehouse_daily and managers.custom_safehouse:has_completed_daily() and not managers.custom_safehouse:has_rewarded_daily() then
			print("[CustomSafehouseGuiRewardItem] Trigger Safehouse Daily", self._id)
			managers.menu_component:post_event("menu_skill_investment")
			self:set_active(false)
			managers.custom_safehouse:reward_daily()
			SimpleGUIEffectSpewer.claim_daily_reward(self._image:center_x(), self._image:center_y(), self._panel)
			self._daily_page:set_animation_state("_update_hide_daily")
		elseif managers.challenge:get_active_challenge(self._id) and managers.challenge:get_active_challenge(self._id).completed then
			if managers.challenge:is_choose_weapon_unrewarded(self._id, nil, self._order) then
				print("[CustomSafehouseGuiRewardItem] Trigger Challenge:A", self._id)
				managers.menu:open_node("choose_weapon_reward_safehouse", {
					{
						reward_data = {
							self._id,
							[3] = self._order
						}
					}
				})
			else
				local reward = managers.challenge:on_give_reward(self._id, nil, self._order)

				print("[CustomSafehouseGuiRewardItem] Trigger Challenge:B", self._id, reward and inspect(reward) or "NIL REWARD")

				if reward then
					managers.menu_component:post_event("menu_skill_investment")
					self:set_active(false)

					if reward.choose_weapon_reward then
						debug_pause("Trying to reward random weapon mod the wrong way!")
						managers.menu:open_node("choose_weapon_reward_safehouse")
					else
						managers.menu:show_challenge_reward(reward)
					end

					self._daily_page:select_challenge(self._id)
				end
			end
		elseif managers.event_jobs:get_challenge(self._id) and managers.event_jobs:get_challenge(self._id).completed and not managers.event_jobs:get_challenge(self._id).rewarded and not managers.event_jobs:has_already_claimed_reward(self._id, self._order) then
			print("[CustomSafehouseGuiRewardItem] Trigger Event Challenge", self._id)
			managers.menu_component:post_event("menu_skill_investment")
			self:set_active(false)
			managers.event_jobs:claim_reward(self._id, self._order)
			self._daily_page:select_challenge(self._id)
		elseif managers.tango:get_challenge(self._id) and managers.tango:get_challenge(self._id).completed and not managers.tango:get_challenge(self._id).rewarded and not managers.tango:has_already_claimed_reward(self._id, self._order) then
			print("[CustomSafehouseGuiRewardItem] Trigger Tango Challenge", self._id)
			managers.menu_component:post_event("menu_skill_investment")
			self:set_active(false)
			managers.tango:claim_reward(self._id, self._order)
			self._daily_page:select_challenge(self._id)
		else
			local played_sound = false

			for _, side_job_dlc in ipairs(managers.generic_side_jobs:side_jobs()) do
				local challenge = side_job_dlc.manager:get_challenge(self._id)

				if challenge then
					print("[CustomSafehouseGuiRewardItem] Trigger Side Job Challenge", self._id, inspect(challenge))

					if challenge.completed and not challenge.rewarded and not side_job_dlc.manager:has_already_claimed_reward(self._id, self._order) then
						managers.menu_component:post_event("menu_skill_investment")
						self:set_active(false)
						side_job_dlc.manager:claim_reward(self._id, self._order)
						self._daily_page:select_challenge(self._id)
					end

					break
				elseif not played_sound then
					played_sound = true

					managers.menu_component:post_event("menu_error")
				end
			end
		end
	end

	self._daily_page:_update_buttons()
end
