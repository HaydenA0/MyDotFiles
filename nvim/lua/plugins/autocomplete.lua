return {
	"saghen/blink.cmp",
	dependencies = { "rafamadriz/friendly-snippets", "L3MON4D3/LuaSnip" },
	version = "1.*",
	event = "InsertEnter",
	opts = {
		snippets = { preset = "luasnip" },
		keymap = {
			preset = "super-tab",
			["<C-j>"] = { "select_next", "fallback" },
			["<C-k>"] = { "select_prev", "fallback" },
		},

		completion = {
			documentation = { auto_show = false },
			menu = {
				border = "single",
				scrollbar = false,
				draw = {
					columns = { { "label" } },
					components = {
						label = { width = { fill = true, max = 60 } },
					},
				},
			},
		},

		-- Rest of your config...
		appearance = { nerd_font_variant = "mono" },
		sources = { default = { "snippets", "lsp", "path", "buffer" } },
		fuzzy = { implementation = "prefer_rust_with_warning" },
		signature = { enabled = true, window = { border = "single", show_documentation = false } },
	},
}
