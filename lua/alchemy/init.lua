-- vim-alchemy: lean, keyboard-first Neovim integration for alchemy (v0.3+)
local M = {}

local Config = require("alchemy.config")
local Commands = require("alchemy.commands")

local ENCODINGS = { "hex", "int", "bin", "base58", "base64", "utf8", "utf16", "ascii", "bytes", "i64", "f64" }
local HASHES = { "keccak256", "sha256", "sha512", "sha3-256", "blake2s", "blake2b", "blake3", "md5", "sha1", "ripemd160" }

function M.setup(opts)
	Config.setup(opts)
	M.create_commands()
	if Config.options.default_keymaps ~= false then
		M.create_keymaps()
	end
end

function M.create_commands()
	local cmd = vim.api.nvim_create_user_command

	cmd("AlchInspect", function() Commands.inspect() end, { range = true, desc = "Alchemy: Inspect card (convert/hash/classify)" })
	cmd("AlchExplore", function() Commands.inspect() end, { range = true, desc = "Alchemy: Inspect card (alias)" })
	cmd("AlchClassify", function() Commands.classify() end, { range = true, desc = "Alchemy: Classify formats" })

	cmd("AlchConvert", function(o) Commands.convert(o.fargs) end, {
		nargs = "*",
		range = true,
		desc = "Alchemy: Convert to encoding (opens Inspect if omitted)",
		complete = function() return ENCODINGS end,
	})

	cmd("AlchHash", function(o) Commands.hash(o.fargs) end, {
		nargs = "*",
		range = true,
		desc = "Alchemy: Hash with algorithm (opens Hash tab if omitted)",
		complete = function() return HASHES end,
	})

	cmd("AlchPipe", function(o) Commands.pipe(o.fargs) end, {
		nargs = "*",
		range = true,
		desc = "Alchemy: Run multi-stage Poly pipeline (e.g. keccak256 | truncate 4)",
	})

	-- Quick direct conversions (replace in-place)
	for _, pair in ipairs({
		{ "AlchToHex", "hex" },
		{ "AlchToInt", "int" },
		{ "AlchToBin", "bin" },
		{ "AlchToBase64", "base64" },
		{ "AlchToBase58", "base58" },
		{ "AlchToUtf8", "utf8" },
		{ "AlchToAscii", "ascii" },
		{ "AlchToBytes", "bytes" },
	}) do
		cmd(pair[1], function() Commands.to(pair[2]) end, { range = true, desc = "Alchemy: Convert to " .. pair[2] })
	end

	-- Structural & byte transforms
	cmd("AlchFlatten", function() Commands.flatten() end, { range = true, desc = "Alchemy: Flatten array" })
	cmd("AlchChunk", function(o) Commands.chunk(o.fargs) end, { nargs = "?", range = true, desc = "Alchemy: Chunk array" })
	cmd("AlchRotate", function(o) Commands.rotate(o.fargs) end, { nargs = "?", range = true, desc = "Alchemy: Rotate array" })
	cmd("AlchReverse", function(o) Commands.reverse(o.fargs) end, { nargs = "?", range = true, desc = "Alchemy: Reverse at depth" })
	cmd("AlchPadLeft", function(o) Commands.pad("left", o.fargs) end, { nargs = "?", range = true, desc = "Alchemy: Left-pad" })
	cmd("AlchPadRight", function(o) Commands.pad("right", o.fargs) end, { nargs = "?", range = true, desc = "Alchemy: Right-pad" })
	cmd("AlchTruncate", function(o) Commands.truncate(o.fargs) end, { nargs = "*", range = true, desc = "Alchemy: Truncate bytes" })
	cmd("AlchSwapEndian", function() Commands.swap_endian() end, { range = true, desc = "Alchemy: Swap byte order (BE <-> LE)" })

	-- Generators
	cmd("AlchGenerate", function(o) Commands.generate(o.fargs) end, {
		nargs = "*",
		desc = "Alchemy: Insert zero bytes in encoding",
		complete = function() return ENCODINGS end,
	})
	cmd("AlchRandom", function(o) Commands.random(o.fargs) end, {
		nargs = "*",
		desc = "Alchemy: Insert random bytes in encoding",
		complete = function() return ENCODINGS end,
	})
end

function M.create_keymaps()
	local function map(lhs, rhs, desc)
		vim.keymap.set({ "n", "v" }, lhs, rhs, { noremap = true, silent = true, desc = "Alchemy: " .. desc })
	end

	map("<leader>alc", "<cmd>AlchInspect<cr>", "Inspect card")
	map("<leader>alC", "<cmd>AlchClassify<cr>", "Classify")
	map("<leader>alh", "<cmd>AlchToHex<cr>", "To hex")
	map("<leader>ali", "<cmd>AlchToInt<cr>", "To int")
	map("<leader>al6", "<cmd>AlchToBase64<cr>", "To base64")
	map("<leader>al5", "<cmd>AlchToBase58<cr>", "To base58")
	map("<leader>alb", "<cmd>AlchToBin<cr>", "To bin")
	map("<leader>alu", "<cmd>AlchToUtf8<cr>", "To utf8")
	map("<leader>alH", "<cmd>AlchHash<cr>", "Hash (picker)")
	map("<leader>al2", "<cmd>AlchHash sha256<cr>", "SHA-256")
	map("<leader>alk", "<cmd>AlchHash keccak256<cr>", "Keccak-256")
	map("<leader>alf", "<cmd>AlchFlatten<cr>", "Flatten")
	map("<leader>alr", "<cmd>AlchReverse<cr>", "Reverse")
	map("<leader>als", "<cmd>AlchSwapEndian<cr>", "Swap endian")
	map("<leader>alR", "<cmd>AlchRandom<cr>", "Random 32B hex")
end

return M
