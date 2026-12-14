-- Show space indentation twice as wide without changing the file:
-- each line gets inline virtual padding equal to its leading spaces,
-- so 4 real spaces look like 8. Tabs already display at tabstop=8.
local ns = vim.api.nvim_create_namespace("wide_indent")
local max_lines = 20000

local function render(buf, first, last)
	vim.api.nvim_buf_clear_namespace(buf, ns, first, last)
	local lines = vim.api.nvim_buf_get_lines(buf, first, last, false)
	for i, line in ipairs(lines) do
		local ws = line:match("^ +")
		if ws then
			vim.api.nvim_buf_set_extmark(buf, ns, first + i - 1, 0, {
				virt_text = { { ws, "" } },
				virt_text_pos = "inline",
				right_gravity = false,
			})
		end
	end
end

local attached = {}

-- force: also pad a scratch buffer (e.g. the "before" side of a review)
local function attach(buf, force)
	if attached[buf] or (vim.bo[buf].buftype ~= "" and not force) or vim.api.nvim_buf_line_count(buf) > max_lines then
		return
	end
	attached[buf] = true
	render(buf, 0, -1)
	vim.api.nvim_buf_attach(buf, false, {
		on_lines = function(_, b, _, first, _, new_last)
			vim.schedule(function()
				if vim.api.nvim_buf_is_valid(b) then
					-- One extra line on each side: marks at column 0 can slide onto a neighbour
					render(b, math.max(first - 1, 0), math.min(new_last + 1, vim.api.nvim_buf_line_count(b)))
				end
			end)
		end,
		on_reload = function(_, b)
			vim.schedule(function()
				render(b, 0, -1)
			end)
		end,
		on_detach = function(_, b)
			attached[b] = nil
		end,
	})
end

vim.api.nvim_create_autocmd({ "BufWinEnter", "BufReadPost" }, {
	callback = function(args)
		attach(args.buf)
	end,
})

return { attach = attach }
