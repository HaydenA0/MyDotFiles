-- Inline AI suggestions from Copilot

-- Alt+Tab: accept the Copilot suggestion if one is showing, otherwise jump past
-- the next closing ) ] } " ' ` on the line, or to the end of the next line
vim.keymap.set("i", "<A-Tab>", function()
	local ok, copilot = pcall(require, "copilot.suggestion")
	if ok and copilot.is_visible() then
		return copilot.accept()
	end
	local col = vim.fn.col(".") - 1
	local i = vim.api.nvim_get_current_line():sub(col + 1):find("[%)%]}\"'`]")
	local row = vim.fn.line(".")
	if i then
		vim.api.nvim_win_set_cursor(0, { row, col + i })
	elseif row < vim.fn.line("$") then
		vim.api.nvim_win_set_cursor(0, { row + 1, #vim.fn.getline(row + 1) })
	end
end, { desc = "Accept AI suggestion or tab out" })

return {
	"zbirenbaum/copilot.lua",
	cmd = "Copilot",
	event = "InsertEnter",
	opts = {
		-- Installed by hand: copilot.lua's own 10-minute download limit is too short here
		server = {
			type = "binary",
			custom_server_filepath = vim.fn.stdpath("data") .. "/copilot-server/copilot-language-server",
		},
		panel = { enabled = false },
		suggestion = {
			enabled = true,
			auto_trigger = true,
			keymap = { accept = false, next = "<M-]>", prev = "<M-[>", dismiss = "<C-]>" },
		},
	},
}
