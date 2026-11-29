-- Core CLI bridge (always passes input via stdin) & buffer selection helpers.
local M = {}

local Config = require("alchemy.config")

local VISUAL_MODES = { ["v"] = true, ["V"] = true, ["\22"] = true }

local function exit_visual_mode()
	local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
	vim.api.nvim_feedkeys(esc, "nx", false)
end

--- Extract the current visual selection (if in visual mode) or WORD under cursor.
function M.get_selection()
	local mode = vim.fn.mode()
	if VISUAL_MODES[mode] then
		exit_visual_mode()
		return M.get_visual_selection(mode)
	end

	-- If invoked from command-line range (`:'<,'>Alch...`), check visual marks
	local start_pos = vim.fn.getpos("'<")
	local end_pos = vim.fn.getpos("'>")
	local last_mode = vim.fn.visualmode()
	if VISUAL_MODES[last_mode] and start_pos[2] > 0 and end_pos[2] > 0 then
		local cur = vim.api.nvim_win_get_cursor(0)
		local row = cur[1]
		if row >= math.min(start_pos[2], end_pos[2]) and row <= math.max(start_pos[2], end_pos[2]) then
			-- Only treat as visual selection if user actually used a range (start != end or V-mode)
			if last_mode == "V" or start_pos[2] ~= end_pos[2] or start_pos[3] ~= end_pos[3] then
				return M.get_visual_selection(last_mode)
			end
		end
	end

	return M.get_word_under_cursor()
end

function M.get_visual_selection(vmode)
	local s = vim.fn.getpos("'<")
	local e = vim.fn.getpos("'>")
	local s_line, s_col = s[2], s[3]
	local e_line, e_col = e[2], e[3]

	if s_line == 0 or e_line == 0 then
		return { text = "" }
	end
	if s_line > e_line or (s_line == e_line and s_col > e_col) then
		s_line, e_line = e_line, s_line
		s_col, e_col = e_col, s_col
	end

	local lines = vim.api.nvim_buf_get_lines(0, s_line - 1, e_line, false)
	if #lines == 0 then
		return { text = "" }
	end

	if vmode == "V" then
		s_col = 1
		e_col = #lines[#lines]
	else
		e_col = math.min(e_col, #lines[#lines])
		if vim.o.selection ~= "inclusive" and e_col > s_col then
			e_col = e_col - 1
		end
		if #lines == 1 then
			lines[1] = lines[1]:sub(s_col, e_col)
		else
			lines[1] = lines[1]:sub(s_col)
			lines[#lines] = lines[#lines]:sub(1, e_col)
		end
	end

	return {
		bufnr = vim.api.nvim_get_current_buf(),
		text = table.concat(lines, "\n"),
		start_line = s_line - 1,
		start_col = s_col - 1,
		end_line = e_line - 1,
		end_col = e_col,
	}
end

function M.get_word_under_cursor()
	local cursor = vim.api.nvim_win_get_cursor(0)
	local row = cursor[1] - 1
	local col = cursor[2]
	local line = vim.api.nvim_get_current_line()

	if #line == 0 then
		return { text = "" }
	end

	local s = col + 1
	local e = col + 1
	while s > 1 and line:sub(s - 1, s - 1):match("%S") do
		s = s - 1
	end
	while e < #line and line:sub(e + 1, e + 1):match("%S") do
		e = e + 1
	end

	-- Strip matching surrounding quotes (`"..."` or `'...'`) so cursor on `"0x1234"` converts cleanly
	local word = line:sub(s, e)
	if #word >= 2 then
		local first, last = word:sub(1, 1), word:sub(-1)
		if (first == '"' and last == '"') or (first == "'" and last == "'") then
			s = s + 1
			e = e - 1
			word = line:sub(s, e)
		end
	end

	return {
		bufnr = vim.api.nvim_get_current_buf(),
		text = word,
		start_line = row,
		start_col = s - 1,
		end_line = row,
		end_col = e,
	}
end

function M.replace(selection, new_text)
	local bufnr = selection.bufnr or vim.api.nvim_get_current_buf()
	local lines = vim.split(new_text, "\n", { plain = true })
	if selection.start_line == nil then
		vim.api.nvim_put(lines, "c", true, true)
		return
	end
	vim.api.nvim_buf_set_text(
		bufnr,
		selection.start_line,
		selection.start_col,
		selection.end_line,
		selection.end_col,
		lines
	)
end

--- Execute `alchemy` passing optional `stdin_text` over stdin (safe for `-42`, multiline, quotes).
function M.run(args, stdin_text, expect_json)
	local cmd = { Config.bin() }
	vim.list_extend(cmd, args)

	local stdout, stderr, code
	if vim.system then
		local res = vim.system(cmd, { stdin = stdin_text, text = true }):wait()
		stdout = res.stdout or ""
		stderr = res.stderr or ""
		code = res.code
	else
		stdout = vim.fn.system(cmd, stdin_text or "")
		stderr = stdout
		code = vim.v.shell_error
	end

	-- Trim single trailing newline emitted by CLI
	stdout = stdout:gsub("\r?\n$", "")

	if code ~= 0 then
		local msg = vim.trim(stderr ~= "" and stderr or stdout)
		error(msg ~= "" and msg or ("alchemy exited with code " .. tostring(code)), 0)
	end

	if expect_json then
		local ok, decoded = pcall(vim.json.decode, stdout)
		if not ok then
			error("failed to parse alchemy JSON: " .. stdout, 0)
		end
		return decoded
	end

	return stdout
end

function M.classify(text)
	return M.run({ "--json", "classify" }, text, true)
end

function M.convert(text, to, from)
	local args = { "convert", "--to", to }
	if from then
		table.insert(args, "--from")
		table.insert(args, from)
	end
	return M.run(args, text, false)
end

function M.convert_many(text, targets, from)
	local args = { "--json", "convert", "--to", table.concat(targets, ",") }
	if from then
		table.insert(args, "--from")
		table.insert(args, from)
	end
	return M.run(args, text, true)
end

function M.hash(text, algorithm, from)
	local args = { "hash", algorithm }
	if from then
		table.insert(args, "--from")
		table.insert(args, from)
	end
	return M.run(args, text, false)
end

function M.hash_many(text, algorithms, from)
	local args = { "--json", "hash", table.concat(algorithms, ",") }
	if from then
		table.insert(args, "--from")
		table.insert(args, from)
	end
	return M.run(args, text, true)
end

function M.pipe(text, pipeline, from, to)
	local args = { "pipe", pipeline }
	if from then
		table.insert(args, "--from")
		table.insert(args, from)
	end
	if to then
		table.insert(args, "--to")
		table.insert(args, to)
	end
	return M.run(args, text, false)
end

return M
