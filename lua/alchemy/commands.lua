-- Direct, zero-friction commands for vim-alchemy.
-- Explicit operations replace in-place immediately (use `u` to undo);
-- omitting arguments opens the interactive Inspect card or prompts cleanly.
local M = {}

local Core = require("alchemy.core")
local Inspect = require("alchemy.inspect")

local function with_selection(fn, selection)
	selection = selection or Core.get_selection()
	if not selection.text or selection.text == "" then
		vim.notify("alchemy: no text selected or under cursor", vim.log.levels.WARN)
		return
	end
	fn(selection)
end

local function run_replace(selection, fn)
	local ok, out = pcall(fn)
	if ok and out then
		Core.replace(selection, out)
	else
		vim.notify("alchemy: " .. tostring(out), vim.log.levels.ERROR)
	end
end

function M.inspect()
	Inspect.open(Core.get_selection(), "convert")
end

function M.classify()
	Inspect.open(Core.get_selection(), "classify")
end

function M.convert(args)
	with_selection(function(sel)
		local to = args and args[1]
		if not to then
			Inspect.open(sel, "convert")
			return
		end
		local from = args[2]
		run_replace(sel, function()
			return Core.convert(sel.text, to, from)
		end)
	end)
end

function M.hash(args)
	with_selection(function(sel)
		local alg = args and args[1]
		if not alg then
			Inspect.open(sel, "hash")
			return
		end
		local from = args[2]
		run_replace(sel, function()
			return Core.hash(sel.text, alg, from)
		end)
	end)
end

function M.pipe(args, selection)
	with_selection(function(sel)
		local pipeline = args and #args > 0 and table.concat(args, " ") or nil
		if not pipeline then
			vim.ui.input({ prompt = "alchemy pipe> " }, function(input)
				if input and vim.trim(input) ~= "" then
					run_replace(sel, function()
						return Core.pipe(sel.text, input)
					end)
				end
			end)
			return
		end
		run_replace(sel, function()
			return Core.pipe(sel.text, pipeline)
		end)
	end, selection)
end

function M.to(encoding)
	with_selection(function(sel)
		run_replace(sel, function()
			return Core.convert(sel.text, encoding)
		end)
	end)
end

function M.flatten()
	with_selection(function(sel)
		run_replace(sel, function()
			return Core.run({ "array", "flatten" }, sel.text, false)
		end)
	end)
end

function M.chunk(args)
	with_selection(function(sel)
		local size = args and tonumber(args[1])
		if not size then
			vim.ui.input({ prompt = "Chunk size: " }, function(input)
				local n = tonumber(input)
				if n then
					run_replace(sel, function()
						return Core.run({ "array", "chunk", "--size", tostring(n) }, sel.text, false)
					end)
				end
			end)
			return
		end
		run_replace(sel, function()
			return Core.run({ "array", "chunk", "--size", tostring(size) }, sel.text, false)
		end)
	end)
end

function M.rotate(args)
	with_selection(function(sel)
		local amount = args and tonumber(args[1])
		if not amount then
			vim.ui.input({ prompt = "Rotate amount: " }, function(input)
				local n = tonumber(input)
				if n then
					run_replace(sel, function()
						return Core.run({ "array", "rotate", "--amount", tostring(n) }, sel.text, false)
					end)
				end
			end)
			return
		end
		run_replace(sel, function()
			return Core.run({ "array", "rotate", "--amount", tostring(amount) }, sel.text, false)
		end)
	end)
end

function M.reverse(args)
	with_selection(function(sel)
		local depth = (args and tonumber(args[1])) or 1
		run_replace(sel, function()
			return Core.run({ "array", "reverse", "--depth", tostring(depth) }, sel.text, false)
		end)
	end)
end

function M.pad(side, args)
	with_selection(function(sel)
		local len = args and tonumber(args[1])
		if not len then
			vim.ui.input({ prompt = "Pad " .. side .. " to bytes: ", default = "32" }, function(input)
				local n = tonumber(input)
				if n then
					run_replace(sel, function()
						return Core.run({ "pad", side, "--len", tostring(n) }, sel.text, false)
					end)
				end
			end)
			return
		end
		run_replace(sel, function()
			return Core.run({ "pad", side, "--len", tostring(len) }, sel.text, false)
		end)
	end)
end

function M.truncate(args)
	with_selection(function(sel)
		local len = args and tonumber(args[1])
		local from_left = args and args[2] == "left"
		if not len then
			vim.ui.input({ prompt = "Truncate to bytes: " }, function(input)
				local n = tonumber(input)
				if n then
					run_replace(sel, function()
						return Core.run({ "truncate", "--len", tostring(n) }, sel.text, false)
					end)
				end
			end)
			return
		end
		local cli_args = { "truncate", "--len", tostring(len) }
		if from_left then
			table.insert(cli_args, "--left")
		end
		run_replace(sel, function()
			return Core.run(cli_args, sel.text, false)
		end)
	end)
end

function M.swap_endian()
	with_selection(function(sel)
		run_replace(sel, function()
			return Core.pipe(sel.text, "swap-endian")
		end)
	end)
end

local function gen(subcmd, args)
	local enc = args and args[1] or "hex"
	local bytes = (args and tonumber(args[2])) or 32
	local ok, out = pcall(Core.run, { subcmd, "--encoding", enc, "--bytes", tostring(bytes) }, nil, false)
	if ok and out then
		vim.api.nvim_put({ out }, "c", false, true)
	else
		vim.notify("alchemy: " .. tostring(out), vim.log.levels.ERROR)
	end
end

function M.generate(args)
	gen("generate", args)
end

function M.random(args)
	gen("random", args)
end

return M
