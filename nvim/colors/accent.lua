-- Minimal colorscheme: white text, amber bold keywords, green literals, dark blue comments
vim.cmd("highlight clear")
if vim.fn.exists("syntax_on") == 1 then
	vim.cmd("syntax reset")
end
vim.o.background = "dark"
vim.g.colors_name = "accent"

local c = {
	white = "#E6E6E6",
	accent = "#E8A33D",
	da = "#91B362",
	comment = "#4A6A9E",
	dim = "#4A5759",
	line = "#1A1F20",
	select = "#1C3D5C",
	search = "#5F4C00",
}

local hl = function(name, opts)
	vim.api.nvim_set_hl(0, name, opts)
end

local text = { fg = c.white }
local keyword = { fg = c.accent, bold = true }
local literal = { fg = c.da }
local comment = { fg = c.comment }

-- Every treesitter capture starts as plain text; the few exceptions are set below
for name in pairs(vim.api.nvim_get_hl(0, {})) do
	if name:sub(1, 1) == "@" and not name:match("^@lsp") and not name:match("^@diff") then
		hl(name, text)
	end
end

-- Editor UI
hl("Normal", { fg = c.white, bg = "NONE" })
hl("NormalNC", { fg = c.white, bg = "NONE" })
hl("NormalFloat", { fg = c.white, bg = "NONE" })
hl("FloatBorder", { fg = c.dim, bg = "NONE" })
hl("SignColumn", { bg = "NONE" })
hl("EndOfBuffer", { fg = c.dim })
hl("LineNr", { fg = "#2E3638" })
hl("CursorLine", { bg = c.line })
hl("CursorLineNr", { fg = c.accent, bold = true })
hl("Visual", { bg = c.select })
hl("Search", { bg = c.search })
hl("IncSearch", { fg = "#000000", bg = c.accent })
hl("CurSearch", { fg = "#000000", bg = c.accent })
hl("MatchParen", { fg = c.accent, bold = true, underline = true })
hl("Pmenu", { fg = c.white, bg = c.line })
hl("PmenuSel", { fg = c.white, bg = c.select })
hl("StatusLine", { fg = c.white, bg = "NONE" })
hl("StatusLineNC", { fg = c.dim, bg = "NONE" })
hl("WinSeparator", { fg = c.dim })
hl("VertSplit", { fg = c.dim })
hl("NonText", { fg = c.dim })
hl("Whitespace", { fg = "NONE" })
hl("Title", { fg = c.white, bold = true })
hl("Directory", { fg = c.accent })

-- Vim syntax groups (used when treesitter isn't active)
for _, g in ipairs({
	"Identifier", "Function", "Operator", "Delimiter", "Special", "SpecialChar",
	"Tag", "Debug", "Macro", "PreCondit", "Underlined", "Constant",
}) do
	hl(g, text)
end
for _, g in ipairs({
	"Statement", "Conditional", "Repeat", "Label", "Keyword", "Exception",
	"Include", "Define", "PreProc", "Type", "StorageClass", "Structure", "Typedef",
}) do
	hl(g, keyword)
end
for _, g in ipairs({ "String", "Character", "Number", "Float", "Boolean" }) do
	hl(g, literal)
end
hl("Comment", comment)
hl("SpecialComment", comment)
hl("Todo", { fg = c.comment, bold = true })

-- Treesitter
for _, g in ipairs({
	"@keyword", "@keyword.conditional", "@keyword.repeat", "@keyword.return",
	"@keyword.function", "@keyword.operator", "@keyword.import", "@keyword.exception",
	"@keyword.modifier", "@keyword.type", "@keyword.coroutine", "@keyword.directive",
	"@keyword.storage", "@conditional", "@repeat", "@include", "@exception",
	"@type.builtin", "@constant.builtin", "@variable.builtin", "@boolean",
}) do
	hl(g, keyword)
end
for _, g in ipairs({
	"@string", "@string.regexp", "@string.escape", "@string.special", "@character",
	"@number", "@number.float", "@float",
}) do
	hl(g, literal)
end
for _, g in ipairs({ "@comment", "@comment.documentation", "@string.documentation" }) do
	hl(g, comment)
end

-- LSP semantic tokens would recolor variables/functions; keep them plain
for _, g in ipairs({
	"@lsp.type.variable", "@lsp.type.parameter", "@lsp.type.property", "@lsp.type.function",
	"@lsp.type.method", "@lsp.type.namespace", "@lsp.type.class", "@lsp.type.struct",
	"@lsp.type.enum", "@lsp.type.enumMember", "@lsp.type.interface", "@lsp.type.type",
	"@lsp.type.typeParameter", "@lsp.type.macro", "@lsp.type.decorator",
}) do
	hl(g, text)
end
hl("@lsp.type.keyword", keyword)
hl("@lsp.type.string", literal)
hl("@lsp.type.number", literal)
hl("@lsp.type.comment", comment)

-- Diagnostics: plain colored text, no backgrounds
local diag = { Error = "#D98880", Warn = "#D9CF7A", Info = c.accent, Hint = c.comment, Ok = c.da }
for name, fg in pairs(diag) do
	hl("Diagnostic" .. name, { fg = fg })
	hl("DiagnosticVirtualText" .. name, { fg = fg, bg = "NONE" })
	hl("DiagnosticFloating" .. name, { fg = fg, bg = "NONE" })
end

-- Completion menu (blink.cmp): one flat rectangle, no colored kinds
hl("BlinkCmpMenu", { fg = c.white, bg = "NONE" })
hl("BlinkCmpMenuBorder", { fg = c.dim, bg = "NONE" })
hl("BlinkCmpMenuSelection", { bg = c.select })
hl("BlinkCmpLabel", { fg = c.white })
hl("BlinkCmpLabelMatch", { fg = c.white, bold = true })
hl("BlinkCmpLabelDeprecated", { fg = c.dim, strikethrough = true })
hl("BlinkCmpLabelDetail", { fg = c.dim })
hl("BlinkCmpLabelDescription", { fg = c.dim })
hl("BlinkCmpSignatureHelp", { fg = c.white, bg = "NONE" })
hl("BlinkCmpSignatureHelpBorder", { fg = c.dim, bg = "NONE" })
hl("BlinkCmpSignatureHelpActiveParameter", { fg = c.accent, bold = true })
hl("Pmenu", { fg = c.white, bg = "NONE" })
