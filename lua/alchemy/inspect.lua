-- Instant, keyboard-first floating Inspect card for vim-alchemy.
-- Zero buffer mutation while browsing; single-call fanout for conversions & hashes.
local M = {}

local Config = require("alchemy.config")
local Core = require("alchemy.core")

local ns = vim.api.nvim_create_namespace("alchemy_inspect")

local function truncate_display(s, max_w)
	local single = s:gsub("\n", "↵")
	if #single <= max_w then
		return single
	end
	return single:sub(1, max_w - 1) .. "…"
end

--- Open the floating Inspect card for `selection`.
--- `initial_tab`: "convert" (default) | "hash" | "classify"
function M.open(selection, initial_tab)
	if not selection or not selection.text or selection.text == "" then
		vim.notify("alchemy: nothing under cursor or selected", vim.log.levels.WARN)
		return
	end

	local ok_cl, classifications = pcall(Core.classify, selection.text)
	if not ok_cl then
		vim.notify("alchemy: " .. tostring(classifications), vim.log.levels.ERROR)
		return
	end

	local detected = (classifications[1] and classifications[1].encoding) or "utf8"
	local detected_loss = (classifications[1] and classifications[1].loss) or 0

	local origin_win = vim.api.nvim_get_current_win()
	local origin_cur = vim.api.nvim_win_get_cursor(origin_win)
	local ok_sp, sp = pcall(vim.fn.screenpos, origin_win, origin_cur[1], origin_cur[2] + 1)
	local anchor_row = (ok_sp and sp and sp.row > 0) and sp.row or 2
	local anchor_col = (ok_sp and sp and sp.col > 0) and (sp.col - 1) or 2

	local state = {
		tab = initial_tab or "convert",
		classifications = classifications,
		conversions = nil,
		hashes = nil,
		rows = {},
		buf = nil,
		win = nil,
		anchor_row = anchor_row,
		anchor_col = anchor_col,
	}

	local function load_conversions()
		if state.conversions then
			return
		end
		local ok, map = pcall(Core.convert_many, selection.text, Config.options.inspect_targets)
		state.conversions = ok and map or {}
	end

	local function load_hashes()
		if state.hashes then
			return
		end
		local ok, map = pcall(Core.hash_many, selection.text, Config.options.hash_targets)
		state.hashes = ok and map or {}
	end

	local function build_rows()
		local rows = {}
		if state.tab == "convert" then
			load_conversions()
			for _, key in ipairs(Config.options.inspect_targets) do
				local val = state.conversions[key]
				if val and val ~= "" then
					table.insert(rows, { label = key, value = val })
				end
			end
		elseif state.tab == "hash" then
			load_hashes()
			local emitted = {}
			for _, key in ipairs(Config.options.hash_targets) do
				local val = state.hashes[key]
				if val and val ~= "" then
					table.insert(rows, { label = key, value = val })
					emitted[key] = true
				end
			end
			-- Append any custom keys not already listed in canonical order
			local extra = {}
			for k in pairs(state.hashes) do
				if not emitted[k] then
					table.insert(extra, k)
				end
			end
			table.sort(extra)
			for _, k in ipairs(extra) do
				table.insert(rows, { label = k, value = state.hashes[k] })
			end
		else
			for _, item in ipairs(state.classifications) do
				table.insert(rows, {
					label = item.encoding,
					value = string.format("loss %d", item.loss),
					raw_encoding = item.encoding,
				})
			end
		end
		state.rows = rows
		return rows
	end

	local function close()
		if state.win and vim.api.nvim_win_is_valid(state.win) then
			vim.api.nvim_win_close(state.win, true)
		end
		state.win = nil
	end

	local function render()
		local rows = build_rows()
		local max_w = math.min(vim.o.columns - 8, 86)
		local label_w = 10
		for _, r in ipairs(rows) do
			if #r.label + 2 > label_w then
				label_w = #r.label + 2
			end
		end

		local lines = {}
		local width = 48
		for _, r in ipairs(rows) do
			local pad = string.rep(" ", math.max(1, label_w - #r.label))
			local val_str = truncate_display(r.value, max_w - label_w - 4)
			local line = "  " .. r.label .. pad .. val_str
			table.insert(lines, line)
			if #line + 2 > width then
				width = math.min(#line + 2, max_w)
			end
		end

		if #lines == 0 then
			lines = { "  (no results)" }
		end

		local title = string.format(" alchemy · %s (loss %d) · [%s] ", detected, detected_loss, state.tab)
		local footer = " <CR> replace · y yank · h hash · c classify · p pipe · q close "
		width = math.max(width, #title + 2, #footer + 2)
		width = math.min(width, vim.o.columns - 4)

		if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
			state.buf = vim.api.nvim_create_buf(false, true)
			vim.bo[state.buf].bufhidden = "wipe"
			vim.bo[state.buf].filetype = "alchemy_inspect"
		end

		vim.bo[state.buf].modifiable = true
		vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
		vim.bo[state.buf].modifiable = false

		vim.api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
		for i, r in ipairs(rows) do
			vim.api.nvim_buf_add_highlight(state.buf, ns, "Identifier", i - 1, 2, 2 + #r.label)
			vim.api.nvim_buf_add_highlight(state.buf, ns, "String", i - 1, 2 + label_w, -1)
		end

		local height = math.min(#lines, math.max(3, vim.o.lines - 6))
		-- Clamp fixed editor-relative position so the card never jumps or clips off-screen
		local row = state.anchor_row
		if row + height + 2 >= vim.o.lines then
			row = math.max(1, state.anchor_row - height - 3)
		end
		local col = math.min(state.anchor_col, math.max(0, vim.o.columns - width - 2))

		local win_opts = {
			relative = "editor",
			row = row,
			col = col,
			width = width,
			height = height,
			style = "minimal",
			border = Config.options.border,
			title = title,
			title_pos = "left",
			footer = footer,
			footer_pos = "center",
		}

		if state.win and vim.api.nvim_win_is_valid(state.win) then
			vim.api.nvim_win_set_config(state.win, win_opts)
			vim.api.nvim_win_set_cursor(state.win, { 1, 0 })
		else
			state.win = vim.api.nvim_open_win(state.buf, true, win_opts)
			vim.wo[state.win].cursorline = true
			vim.wo[state.win].wrap = false
			vim.wo[state.win].scrolloff = 0
			vim.wo[state.win].sidescrolloff = 0

			local function map(lhs, fn)
				vim.keymap.set("n", lhs, fn, { buffer = state.buf, nowait = true, silent = true })
			end

			local function current_row()
				local idx = vim.api.nvim_win_get_cursor(state.win)[1]
				return state.rows[idx]
			end

			local function move(delta)
				if #state.rows == 0 then
					return
				end
				local cur = vim.api.nvim_win_get_cursor(state.win)[1]
				local next_row = ((cur - 1 + delta) % #state.rows) + 1
				vim.api.nvim_win_set_cursor(state.win, { next_row, 0 })
			end

			map("j", function() move(1) end)
			map("<Down>", function() move(1) end)
			map("k", function() move(-1) end)
			map("<Up>", function() move(-1) end)
			map("q", close)
			map("<Esc>", close)

			map("<CR>", function()
				local row = current_row()
				close()
				if not row then
					return
				end
				if row.raw_encoding then
					-- In classify tab: convert using that interpretation
					vim.ui.input({ prompt = "Convert from " .. row.raw_encoding .. " to: " }, function(target)
						if target and target ~= "" then
							local ok, out = pcall(Core.convert, selection.text, target, row.raw_encoding)
							if ok then
								Core.replace(selection, out)
							else
								vim.notify("alchemy: " .. tostring(out), vim.log.levels.ERROR)
							end
						end
					end)
				else
					Core.replace(selection, row.value)
				end
			end)

			map("y", function()
				local row = current_row()
				close()
				if row then
					local val = row.raw_encoding or row.value
					vim.fn.setreg('"', val)
					pcall(vim.fn.setreg, "+", val)
					vim.notify("alchemy: yanked " .. row.label)
				end
			end)

			map("h", function()
				state.tab = (state.tab == "hash") and "convert" or "hash"
				render()
			end)

			map("c", function()
				state.tab = (state.tab == "classify") and "convert" or "classify"
				render()
			end)

			map("p", function()
				close()
				require("alchemy.commands").pipe({}, selection)
			end)
		end
	end

	render()
end

return M
