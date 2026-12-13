local snapshot = ya.sync(function()
	local tab, paths = cx.active, {}
	for _, file in pairs(tab.selected) do
		local url = file.url
		if not url.spec.is_regular then return nil end
		paths[#paths + 1] = tostring(url)
	end
	if #paths == 0 and tab.current.hovered then
		local url = tab.current.hovered.url
		if not url.spec.is_regular then return nil end
		paths[1] = tostring(url)
	end
	table.sort(paths)
	return paths
end)

local function fail(message)
	ya.notify { title = "Poros", content = message, level = "error", timeout = 5 }
end

return {
	entry = function(_, job)
		local action = job.args[1]
		local cmd = Command("poros")
		if action == "add" then
			local paths = snapshot()
			if not paths then return fail("Only local files and folders are supported") end
			if #paths == 0 then return fail("No selection or hovered file") end
			cmd:arg("add"):arg("--"):arg(paths)
		elseif action == "clear" then
			if not ya.confirm {
				pos = { "center", w = 56, h = 8 },
				title = ui.Line("Clear Poros?"),
				body = ui.Text("Remove all entries from the shelf?"),
			} then return end
			cmd:arg("clear")
		elseif action == "show" or action == "hide" then
			cmd:arg(action)
		else
			return fail("Expected add, show, hide or clear")
		end

		local output, err = cmd:output()
		if not output then return fail("Cannot run poros on PATH: " .. tostring(err)) end
		if not output.status.success then
			return fail(output.stderr ~= "" and output.stderr or "poros " .. action .. " failed")
		end
	end,
}
