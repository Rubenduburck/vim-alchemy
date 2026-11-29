-- Configuration for vim-alchemy
local M = {}

local function get_plugin_dir()
	local source = debug.getinfo(1, "S").source:sub(2)
	return vim.fn.fnamemodify(source, ":p:h:h:h")
end

local function default_bin()
	local local_bin = get_plugin_dir() .. "/bin/alchemy"
	if vim.fn.executable(local_bin) == 1 then
		return local_bin
	end
	return "alchemy"
end

M.defaults = {
	cli = {
		bin = nil, -- auto-detected (plugin/bin/alchemy or PATH)
	},
	default_keymaps = true,
	border = "rounded",
	inspect_targets = { "hex", "int", "bin", "base58", "base64", "utf8", "bytes" },
	hash_targets = { "keccak-256", "sha2-256", "sha2-512", "sha3-256", "blake3", "blake2s-256", "blake2b-512", "md5", "sha1", "ripemd160" },
}

M.options = vim.deepcopy(M.defaults)

function M.bin()
	return M.options.cli.bin or default_bin()
end

function M.setup(opts)
	opts = opts or {}
	M.options = vim.tbl_deep_extend("force", M.defaults, opts)
end

return M
