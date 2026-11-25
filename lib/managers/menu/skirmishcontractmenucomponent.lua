require("lib/managers/menu/ExtendedUiElemets")
require("lib/managers/menu/SkirmishBriefingProgress")

SkirmishContractMenuComponent = SkirmishContractMenuComponent or class()

function SkirmishContractMenuComponent:init(ws, fullscreen_ws, node)
	self._ws = ws
	self._fullscreen_ws = fullscreen_ws
	self._panel = ws:panel():panel({
		layer = 51
	})
	self._fullscreen_panel = fullscreen_ws:panel():panel({
		layer = 50
	})

	local is_win_32 = IS_PC
	local is_nextgen = IS_PS4 or IS_XB1
	local bg_overlay = BlurSheet:new(self._fullscreen_panel, {
		layer = 1,
		name = "bg_overlay",
		color = Color(0.75, 0, 0, 0)
	})
	local title_text = FineText:new(self._panel, {
		layer = 1,
		name = "title_text",
		text = managers.localization:to_upper_text("menu_skirmish_selected"),
		font = tweak_data.menu.pd2_large_font,
		font_size = tweak_data.menu.pd2_large_font_size
	})
	local width = 900
	local height = 580
	local contract_panel = self._panel:panel({
		layer = 5,
		name = "contract_panel",
		w = width,
		h = height
	})

	BoxGuiObject:new(contract_panel, {
		sides = {
			1,
			1,
			1,
			1
		}
	})
	contract_panel:set_center(self._panel:width() * 0.5, self._panel:height() * 0.5)
	title_text:set_leftbottom(contract_panel:lefttop())

	local text_width = width - (is_win_32 and 389 or 356)

	text_width = text_width - 3

	local briefing_text = contract_panel:text({
		wrap = true,
		wrap_word = true,
		x = 10,
		y = 10,
		text = managers.localization:text("heist_skm_random_briefing"),
		font = tweak_data.menu.pd2_small_font,
		font_size = tweak_data.menu.pd2_small_font_size,
		w = text_width
	})

	do
		local job_data = node:parameters().menu_component_data
		local job_id = job_data.job_id
		local job_chain = tweak_data.narrative:job_chain(job_id)
		local job_narr_data = tweak_data.narrative:job_data(job_id)
		local job_stars = math.ceil((job_narr_data and job_narr_data.jc or 40) / 10)
		local difficulty_stars = (job_data.difficulty_id or 3) - 2
		local job_heat_value = managers.job:get_job_heat(job_id) or 0
		local ignore_heat = job_heat_value > 0 and job_data.customize_contract
		local contract_visuals = job_data.contract_visuals or {}
		local xp_min = contract_visuals.min_mission_xp and contract_visuals.min_mission_xp or 0
		local xp_max = contract_visuals.max_mission_xp and contract_visuals.max_mission_xp or 0
		local total_xp_min = managers.experience:get_contract_xp_by_stars(job_id, job_stars, difficulty_stars, job_data.professional, #job_chain, {
			mission_xp = xp_min,
			ignore_heat = ignore_heat
		})
		local total_xp_max = managers.experience:get_contract_xp_by_stars(job_id, job_stars, difficulty_stars, job_data.professional, #job_chain, {
			mission_xp = xp_max,
			ignore_heat = ignore_heat
		})
		local xp_text_min = managers.money:add_decimal_marks_to_string(tostring(math.round(total_xp_min)))
		local xp_text_max = managers.money:add_decimal_marks_to_string(tostring(math.round(total_xp_max)))
		local job_xp_text = total_xp_min < total_xp_max and managers.localization:text("menu_number_range", {
			min = xp_text_min,
			max = xp_text_max
		}) or xp_text_min
		local max_ransom = tweak_data.skirmish.ransom_amounts[select(2, managers.skirmish:wave_range())]
		local total_payout_text = managers.experience:cash_string(max_ransom)
		local wave_panel = ExtendedPanel:new(contract_panel, {
			x = 10,
			w = text_width
		})
		local placer = UiPlacer:new(0, 10, 5, 2)
		local min_wave, max_wave = managers.skirmish:wave_range()

		placer:add_row(FineText:new(wave_panel, {
			text = managers.localization:to_upper_text("cn_menu_skirmish_contract_waves_header"),
			font = tweak_data.menu.pd2_small_font,
			font_size = tweak_data.menu.pd2_small_font_size,
			color = tweak_data.screen_colors.skirmish_color,
			w = text_width
		}))
		placer:add_right(FineText:new(wave_panel, {
			text = string.format("%d - %d", managers.skirmish:wave_range()),
			font = tweak_data.menu.pd2_small_font,
			font_size = tweak_data.menu.pd2_small_font_size,
			color = tweak_data.screen_colors.skirmish_color
		}))

		local skirmish_progress = SkirmishBriefingProgress:new(wave_panel, {
			align_top = true,
			w = text_width * 0.8,
			static_wave = job_data.skirmish_wave
		})

		placer:add_row(skirmish_progress)

		local experience_text = FineText:new(wave_panel, {
			text = managers.localization:to_upper_text("menu_experience"),
			font = tweak_data.menu.pd2_small_font,
			font_size = tweak_data.menu.pd2_small_font_size,
			w = text_width,
			color = tweak_data.screen_colors.text
		})
		local ransom_text = FineText:new(wave_panel, {
			text = managers.localization:to_upper_text("cn_menu_skirmish_contract_ransom_header"),
			font = tweak_data.menu.pd2_small_font,
			font_size = tweak_data.menu.pd2_small_font_size,
			w = text_width,
			color = tweak_data.screen_colors.text
		})
		local text_width_diff = math.abs(experience_text:width() - ransom_text:width())
		local is_ransom_widest = ransom_text:width() > experience_text:width()

		placer:new_row(0, 10)
		placer:add_row(experience_text)
		placer:add_right(FineText:new(wave_panel, {
			text = job_xp_text,
			font = tweak_data.menu.pd2_small_font,
			font_size = tweak_data.menu.pd2_small_font_size,
			color = tweak_data.screen_colors.text
		}), (is_ransom_widest and text_width_diff or 0) + 5)
		placer:add_row(ransom_text)
		placer:add_right(FineText:new(wave_panel, {
			text = total_payout_text,
			font = tweak_data.menu.pd2_small_font,
			font_size = tweak_data.menu.pd2_small_font_size,
			color = tweak_data.screen_colors.text
		}), (is_ransom_widest and 0 or text_width_diff) + 5)
		wave_panel:set_h(placer:current_bottom())
		wave_panel:set_bottom(math.floor(contract_panel:h() - 10))
	end

	local video_aspect_ratio = 1.7777777777777777
	local video_width = width - briefing_text:right() - 20
	local video_height = video_width / video_aspect_ratio
	local video_panel = contract_panel:panel({
		name = "video_panel",
		w = video_width,
		h = video_height
	})

	video_panel:set_righttop(width - 10, 10)

	local crimenet_videos = tweak_data.skirmish.random_skirmish.crimenet_videos
	local briefing_video = video_panel:video({
		blend_mode = "add",
		loop = true,
		name = "briefing_video",
		video = "movies/" .. crimenet_videos[math.random(#crimenet_videos)],
		width = video_panel:width(),
		height = video_panel:height(),
		color = tweak_data.screen_colors.button_stage_2
	})

	BoxGuiObject:new(video_panel, {
		sides = {
			1,
			1,
			1,
			1
		}
	})
	managers.menu_component:disable_crimenet()
	managers.menu:active_menu().input:deactivate_controller_mouse()
end

function SkirmishContractMenuComponent:close()
	self._ws:panel():remove(self._panel)
	self._fullscreen_ws:panel():remove(self._fullscreen_panel)
	managers.menu:active_menu().input:activate_controller_mouse()
end
