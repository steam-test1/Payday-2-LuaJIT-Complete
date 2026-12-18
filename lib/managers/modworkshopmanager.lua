ModWorkshopManager = ModWorkshopManager or class()
ModWorkshopManager._downloads_queue = {}
ModWorkshopManager.DOWNLOAD_NONE = 1
ModWorkshopManager.DOWNLOAD_QUEUED = 2
ModWorkshopManager.DOWNLOAD_DOWNLOADING = 3
ModWorkshopManager.DOWNLOAD_INSTALLING = 4
ModWorkshopManager.MOD_STATE_NOT_INSTALLED = 0
ModWorkshopManager.MOD_STATE_UP_TO_DATE = 1
ModWorkshopManager.MOD_STATE_UPDATE_AVAILABLE = 2

function ModWorkshopManager:init()
	ModWorkshop:init("3zXzXRNR91osKci8RoRQYkinyi7969kv")
	self:reload_installed_mods_map()

	self._categories = {}
	self._tags = {}

	ModWorkshop:get_tags(function(res, tags)
		if res ~= "success" then
			return
		end

		self._tags = tags
	end)
	ModWorkshop:get_categories(function(res, categories)
		if res ~= "success" then
			return
		end

		self._categories = categories
	end)
	self:check_installed_mods_states()
end

function ModWorkshopManager:destroy()
	ModWorkshop:shutdown()
end

function ModWorkshopManager:get_menu_component()
	if managers.menu_component then
		for _, comp in pairs(managers.menu_component._alive_components) do
			if comp.id == "modworkshop_menu" then
				return comp.component
			end
		end
	end
end

function ModWorkshopManager:run_on_menu_component(event, ...)
	local menu_component = self:get_menu_component()

	if menu_component then
		for _, tab in pairs(menu_component._tabs) do
			local page = tab.page

			if page[event] then
				page[event](page, ...)
			end
		end
	end
end

function ModWorkshopManager:installed_mods()
	return self._installed_mods_map
end

function ModWorkshopManager:tags()
	return self._tags
end

function ModWorkshopManager:categories()
	return self._categories
end

function ModWorkshopManager:reload_installed_mods_map()
	self._installed_mods_map = {}

	local installed_mods = ModWorkshop:installed_mods()

	if not installed_mods then
		return
	end

	for _, mod in pairs(installed_mods) do
		self._installed_mods_map[mod.id] = mod
	end
end

function ModWorkshopManager:is_mod_installed(mod_id)
	return self._installed_mods_map[mod_id] ~= nil
end

function ModWorkshopManager:get_mod_install(mod_id)
	return self._installed_mods_map[mod_id]
end

function ModWorkshopManager:remove_mod(mod_id)
	if ModWorkshop:remove_mod(mod_id) then
		self:reload_installed_mods_map()
		self:run_on_menu_component("on_mod_removed", mod_id)

		if not self._downloading then
			DB:reload_override_mods()
		end

		return true
	end

	return false
end

function ModWorkshopManager:get_mod_state(mod_id, callback)
	return ModWorkshop:get_mod_state(mod_id, callback)
end

function ModWorkshopManager:queue_download_mod(mod_id, callback)
	if self:get_download_state(mod_id) == ModWorkshopManager.DOWNLOAD_NONE then
		table.insert(self._downloads_queue, {
			can_cancel = true,
			mod_id = mod_id,
			callback = callback
		})
		self:_check_start_download()
	end
end

function ModWorkshopManager:_check_start_download()
	if self._downloading or #self._downloads_queue == 0 then
		return
	end

	self._downloading = table.remove(self._downloads_queue, 1)

	local res = ModWorkshop:download_mod(self._downloading.mod_id, callback(self, self, "_on_mod_install_progress", self._downloading), callback(self, self, "_on_mod_install_done", self._downloading))

	if not res then
		self:_on_mod_install_fail(self._downloading.mod_id, res)
	end
end

function ModWorkshopManager:_on_mod_install_progress(download, now, total)
	self._downloading.can_cancel = total - now > 0.01

	self:run_on_menu_component("on_mod_download_progress", download.mod_id, now, total, self._downloading.can_cancel)
end

function ModWorkshopManager:_on_mod_install_done(download, res, mod_install)
	local mod_id = download.mod_id

	if res ~= "success" then
		self:_on_mod_install_fail(download, res)

		return
	end

	self:reload_installed_mods_map()
	self:run_on_menu_component("on_mod_installed", mod_id, res, mod_install)

	self._downloading = nil

	self:_check_start_download()

	if not self._downloading and #self._downloads_queue == 0 then
		DB:reload_override_mods()
	end

	if download.callback then
		download.callback("success", mod_install)
	end
end

function ModWorkshopManager:get_download_state(mod_id)
	if self._downloading and self._downloading.mod_id == mod_id then
		return self._downloading.can_cancel and ModWorkshopManager.DOWNLOAD_DOWNLOADING or ModWorkshopManager.DOWNLOAD_INSTALLING
	end

	for _, queued_mod_id in pairs(self._downloads_queue) do
		if queued_mod_id == mod_id then
			return ModWorkshopManager.DOWNLOAD_QUEUED
		end
	end

	return ModWorkshopManager.DOWNLOAD_NONE
end

function ModWorkshopManager:abort_download()
	if self._downloading then
		local mod_id = self._downloading.mod_id

		ModWorkshop:abort_download()

		self._downloading = nil

		self:_check_start_download()
		self:run_on_menu_component("on_mod_abort_download", mod_id)
	end
end

function ModWorkshopManager:_on_mod_install_fail(download, res)
	self._downloading = nil

	self:_check_start_download()
	self:run_on_menu_component("on_mod_download_fail", download.mod_id, res)

	if download.callback then
		download.callback("failure")
	end
end

function ModWorkshopManager:check_installed_mods_states()
	for _, mod_install in pairs(self:installed_mods()) do
		self:check_mod_updates(mod_install.id)
	end
end

function ModWorkshopManager:check_mod_updates(mod_id, clbk)
	self:get_mod_state(mod_id, function(res, state)
		if res == "success" then
			local mod_install = self:get_mod_install(mod_id)

			if mod_install then
				mod_install.state = state

				self:run_on_menu_component("on_mod_state_received", mod_install.id, state)
			end
		end

		if clbk then
			clbk(res, state)
		end
	end)
end

function ModWorkshopManager:got_any_mod_update()
	for _, mod_install in pairs(self:installed_mods()) do
		if mod_install.state == ModWorkshopManager.MOD_STATE_UPDATE_AVAILABLE then
			return true
		end
	end

	return false
end
