local function byte_less(a, b)
	local n = math.min(#a, #b)
	for i = 1, n do
		local ba, bb = string.byte(a, i), string.byte(b, i)
		if ba ~= bb then return ba < bb end
	end
	return #a < #b
end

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
	table.sort(paths, byte_less)
	return paths
end)

local function fail(message)
	ya.notify { title = "Poros", content = message, level = "error", timeout = 5 }
end

local destination = ya.sync(function()
	local cwd = cx.active.current.cwd
	if cwd.spec.is_regular then return tostring(cwd) end
end)

local function run(cmd, action)
	local output, err = cmd:output()
	if not output then return fail("Cannot run poros on PATH: " .. tostring(err)) end
	if not output.status.success then
		return fail(output.stderr ~= "" and output.stderr or "poros " .. action .. " failed")
	end
	return output.stdout
end

local function picker_key(index)
	if index <= 26 then
		return string.char(96 + index)
	end
	return string.char(38 + index)
end

local function choose(items)
	if #items == 1 then return { items[1].id } end
	local marked = {}
	while true do
		local ids, all, cands = {}, {}, {}
		for i, item in ipairs(items) do
			local key = picker_key(i)
			cands[i] = { on = key, desc = (marked[i] and "[x] " or "[ ] ") .. ya.json_encode(item.name) }
			all[i] = item.id
			if marked[i] then ids[#ids + 1] = item.id end
		end
		cands[#items + 1] = { on = "*", desc = "Put all displayed entries" }
		if #ids > 0 then
			cands[#items + 2] = { on = "<Enter>", desc = "Put selected entries" }
		end
		local choice = ya.which { cands = cands }
		if not choice then return end
		if choice == #items + 1 then return all end
		if choice == #items + 2 then return ids end
		marked[choice] = not marked[choice]
	end
end

return {
	entry = function(_, job)
		local action = job.args[1]
		local cmd = Command("poros")
		if action == "add" then
			local paths = snapshot()
			if not paths then return fail("Only local files are supported") end
			if #paths == 0 then return fail("No selection or hovered file") end
			cmd:arg("add"):arg("--"):arg(paths)
		elseif action == "put" then
			local cwd = destination()
			if not cwd then return fail("Put requires a local directory") end
			local listing = run(Command("poros"):arg({ "list", "--json" }), "list")
			if not listing then return end
			local items = ya.json_decode(listing)
			if type(items) ~= "table" or #items > 40 then return fail("Invalid Poros shelf listing") end
			for _, item in ipairs(items) do
				if type(item) ~= "table" or type(item.id) ~= "string" or type(item.name) ~= "string" then
					return fail("Invalid Poros shelf listing")
				end
			end
			if #items == 0 then return fail("Poros shelf is empty") end
			local ids = choose(items)
			if not ids then return end
			cmd:arg("put"):arg(ids):arg("--to"):arg(cwd)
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
			return fail("Expected add, put, show, hide or clear")
		end

		run(cmd, action)
	end,
}
