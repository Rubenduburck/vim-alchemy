local M = {}

function M.check()
	local health = vim.health or require("health")
	local Config = require("alchemy.config")
	local Core = require("alchemy.core")

	health.start("vim-alchemy")

	if vim.fn.has("nvim-0.8") == 1 then
		health.ok("Neovim >= 0.8")
	else
		health.error("Neovim < 0.8")
	end

	local bin = Config.bin()
	local ok, ver = pcall(Core.run, { "--version" }, nil, false)
	if ok and ver:match("alchemy") then
		health.ok("alchemy binary: " .. bin .. " (" .. ver .. ")")
	else
		health.error("alchemy binary not working: " .. bin, {
			"Build alchemy with `cargo build --release` and copy to bin/alchemy, or put `alchemy` on PATH",
		})
	end
end

return M
