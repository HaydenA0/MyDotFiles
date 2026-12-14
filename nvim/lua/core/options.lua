vim.o.swapfile = false
vim.opt.number = true
vim.o.timeout = true
vim.o.timeoutlen = 300
vim.o.ttimeoutlen = 10
vim.opt.relativenumber = true
vim.opt.numberwidth = 3
vim.opt.cursorline = true
vim.opt.cursorlineopt = "number" -- highlight only the current line number

vim.opt.fillchars:append({ eob = " " })
vim.opt.tabstop = 8
vim.opt.softtabstop = 4
vim.opt.shiftwidth = 4
vim.opt.expandtab = true
vim.opt.list = false

-- Filetype plugins (go, etc.) switch to tabs; force spaces back after they run.
-- Makefiles are skipped because make requires real tabs.
vim.api.nvim_create_autocmd("FileType", {
	callback = function(args)
		if args.match == "make" then
			return
		end
		vim.schedule(function()
			if not vim.api.nvim_buf_is_valid(args.buf) then
				return
			end
			vim.bo[args.buf].expandtab = true
			vim.bo[args.buf].tabstop = 8
			vim.bo[args.buf].softtabstop = 4
			vim.bo[args.buf].shiftwidth = 4
			for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
				vim.wo[win].list = false
			end
		end)
	end,
})

vim.diagnostic.config({
	virtual_text = {
		prefix = "■",
		spacing = 2,
		-- One line only: drop clangd's extra note lines
		format = function(d)
			return (d.message:gsub("\n.*", ""))
		end,
	},
	virtual_lines = false,
	severity_sort = true,
	signs = false,
	underline = false,
	float = { border = "single" },
})

vim.lsp.inlay_hint.enable(true, { bufnr = 0 })

vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.smartindent = true
vim.opt.cmdheight = 0

vim.opt.undofile = true
vim.o.autoread = true

vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained" }, {
	command = "checktime",
})

vim.api.nvim_create_autocmd("FileType", {
	-- If you have a specific pattern here, you can remove it or keep it as "*"
	callback = function(args)
		-- 1. Resolve the filetype to its associated Tree-sitter language name
		local lang = vim.treesitter.language.get_lang(args.match)

		-- 2. Verify if the parser actually exists and is loadable
		if lang and vim.treesitter.language.add(lang) then
			vim.treesitter.start(args.buf, lang)
		end
	end,
})
