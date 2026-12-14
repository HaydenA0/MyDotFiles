local keymap = vim.keymap.set

keymap("v", "<C-c>", '"+y', { noremap = true, silent = true, desc = "Copy to system clipboard" })
keymap("i", "<C-r>", '<C-r>"', { noremap = true, silent = true, desc = "Paste from register" })
keymap({ "v", "o" }, "00", "$", { noremap = true, desc = "Go to end of line" })
keymap("n", "<Esc>", "<cmd>nohlsearch<CR>", { noremap = true, silent = true, desc = "Turn off the highlight" })
keymap("n", "<leader>e", "<cmd>Oil<CR>", { desc = "Open Oil file explorer" })
keymap("n", "<leader>z", "z=1<CR><CR>", { desc = "Auto correct 4 me" })
keymap("n", "<M-p>", "<cmd>vs<CR>", { desc = "Open Terminal" })
keymap("n", "<M-i>", "<cmd>split><CR>", { desc = "Open Terminal" })
keymap("t", "<Esc>", [[<C-\><C-n>]], { noremap = true, silent = true, desc = "Exit terminal mode" })
keymap("n", "<A-Up>", ":resize +5<CR>", { noremap = true, desc = "Increase window height" })
keymap("n", "<A-Down>", ":resize -5<CR>", { noremap = true, desc = "Decrease window height" })
keymap("n", "<A-Left>", ":vertical resize -5<CR>", { noremap = true, desc = "Decrease window width" })
keymap("n", "<A-Right>", ":vertical resize +5<CR>", { noremap = true, desc = "Increase window width" })
keymap("n", "<A-Tab>", "<C-w>w", { noremap = true, desc = "Switch to next window" })

keymap("n", "<C-q><leader>", "<cmd>copen<CR>", { desc = "Open the quick fix list" })
keymap("n", "<C-q>j", "<cmd>cnext<CR>", { desc = "Open the quick fix list" })
keymap("n", "<C-q>k", "<cmd>cprevious<CR>", { desc = "Open the quick fix list" })
keymap("n", "<leader>k", "<cmd>cd %:p:h <CR>", { desc = "Update the working directory" })
keymap("n", "<leader>=", "<C-w>=", { noremap = true, silent = true })

keymap("i", "<C-p>", "<Esc>pi", { noremap = true, silent = true })

keymap({ "n", "v" }, "<M-p>", "%", { desc = "Enter command mode" })
keymap({ "n", "v" }, ";", ":", { desc = "Enter command mode" })
keymap({ "n", "v" }, ":", ";", { desc = "Repeat last f/t motion" })
keymap({ "n", "v" }, "<leader><leader>r", ":restart<CR>", { desc = "Repeat last f/t motion" })

vim.keymap.set("n", "<leader>i", function()
	local cwd = vim.fn.getcwd()
	local scope_file = cwd .. "/SCOPE.txt"
	vim.cmd("vsplit " .. scope_file)
	vim.cmd("setlocal wrap linebreak")
end, { desc = "Open Project Scope" })

vim.keymap.set("n", "<leader>th", function()
	vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = 0 }), { bufnr = 0 })
end, { desc = "[T]oggle Inlay [H]ints" })

-- keymap("n", "<CR>", "van", { remap = true, desc = "Incremental Selection: Init" })
-- keymap("x", "<CR>", "an", { remap = true, desc = "Incremental Selection: Expand" })
-- keymap("x", "<BS>", "in", { remap = true, desc = "Incremental Selection: Shrink" })

-- cc in insert mode starts a comment in the buffer's language (uses 'commentstring').
-- Only at the start of a line or after a space, so words like "accept" still type normally.
-- Done when the second c is typed rather than as a "cc" mapping, so typing a single c
-- doesn't make nvim hold the cursor on it for 'timeoutlen' waiting for another one.
vim.api.nvim_create_autocmd("InsertCharPre", {
	desc = "Insert comment",
	callback = function()
		if vim.v.char ~= "c" then
			return
		end
		local before = vim.api.nvim_get_current_line():sub(1, vim.fn.col(".") - 1)
		local cs = vim.bo.commentstring
		if not (before:match("^%s*c$") or before:match("%sc$")) or not cs:find("%%s") then
			return
		end
		local left, right = cs:match("^(.-)%s*%%s%s*(.-)$")
		left = left .. " "
		local keys = "<BS>" .. left
		if right ~= "" then
			right = " " .. right
			keys = keys .. right .. string.rep("<Left>", #right)
		end
		-- Swallow this c, then (ahead of anything typed after it) erase the first one and
		-- type the comment markers
		vim.v.char = ""
		vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "ni", false)
	end,
})

-- o / O copy the indentation of the line they open from instead of guessing a new one.
-- On a blank line, the nearest non-blank line above is used.
local function open_line(below)
	local row = vim.fn.line(".")
	local ref = vim.fn.getline(row):match("%S") and row or vim.fn.prevnonblank(row)
	local indent = ref > 0 and vim.fn.getline(ref):match("^%s*") or ""
	local at = below and row or row - 1
	vim.api.nvim_buf_set_lines(0, at, at, false, { indent })
	vim.api.nvim_win_set_cursor(0, { at + 1, #indent })
	vim.cmd("startinsert!")
end
vim.keymap.set("n", "o", function() open_line(true) end, { desc = "Open line below, same indent" })
vim.keymap.set("n", "O", function() open_line(false) end, { desc = "Open line above, same indent" })
