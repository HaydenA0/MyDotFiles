return {
	"nvim-lualine/lualine.nvim",
	dependencies = { "nvim-tree/nvim-web-devicons" },
	config = function()
		-- Transparent everywhere, plain white text
		local plain = { fg = "#E6E6E6", bg = "NONE" }
		local section = { a = { fg = "#E6E6E6", bg = "NONE", gui = "bold" }, b = plain, c = plain, x = plain, y = plain, z = plain }
		local theme = {
			normal = section,
			insert = section,
			visual = section,
			replace = section,
			command = section,
			terminal = section,
			inactive = section,
		}
		local white = { fg = "#E6E6E6" }

		require("lualine").setup({
			options = {
				icons_enabled = true,
				theme = theme,
				component_separators = { left = "", right = "" },
				section_separators = { left = "", right = "" },
				disabled_filetypes = {
					statusline = {},
					winbar = {},
				},
				ignore_focus = {},
				always_divide_middle = true,
				always_show_tabline = true,
				globalstatus = false,
				refresh = {
					statusline = 1000,
					tabline = 1000,
					winbar = 1000,
					refresh_time = 16, -- ~60fps
					events = {
						"WinEnter",
						"BufEnter",
						"BufWritePost",
						"SessionLoadPost",
						"FileChangedShellPost",
						"VimResized",
						"Filetype",
						"CursorMoved",
						"CursorMovedI",
						"ModeChanged",
					},
				},
			},
			sections = {
				lualine_a = { "mode" },
				lualine_b = {
					"branch",
					{ "diff", diff_color = { added = white, modified = white, removed = white } },
					{
						"diagnostics",
						diagnostics_color = { error = white, warn = white, info = white, hint = white },
					},
				},
				lualine_c = { "filename" },
				lualine_x = { { "filetype", colored = false } },
				lualine_y = {},
				lualine_z = {
					function()
						return os.date("%H:%M:%S")
					end,
				},
			},
			inactive_sections = {
				lualine_a = {},
				lualine_b = {},
				lualine_c = {},
				lualine_x = {},
				lualine_y = {},
				lualine_z = {},
			},
			tabline = {},
			winbar = {},
			inactive_winbar = {},
			extensions = {},
		})
	end,
}
