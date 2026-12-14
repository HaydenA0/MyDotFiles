-- Find the Claude Code terminal buffer opened by claudecode.nvim
local function claude_buf()
	for _, b in ipairs(vim.api.nvim_list_bufs()) do
		if
			vim.api.nvim_buf_is_loaded(b)
			and vim.bo[b].buftype == "terminal"
			and vim.api.nvim_buf_get_name(b):match("claude")
		then
			return b
		end
	end
end

-- Close every window showing the Claude terminal (the job keeps running)
local function hide_claude()
	local buf = claude_buf()
	if not buf then
		return
	end
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_get_buf(win) == buf then
			pcall(vim.api.nvim_win_hide, win)
		end
	end
end

-- Small status box in the bottom-right corner
local status = { win = nil, buf = nil, timer = nil, explain = nil, sel_end = nil }
local review = {} -- proposed-diff buffer -> review state

-- Temporary trace of the task/review flow, to find why the end-of-task review doesn't open
local log_path = vim.fn.stdpath("state") .. "/claude-review.log"
local function dbg(msg)
	pcall(vim.fn.writefile, { os.date("%H:%M:%S ") .. msg }, log_path, "a")
end
local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

local function status_close()
	if status.timer then
		status.timer:stop()
		status.timer:close()
		status.timer = nil
	end
	if status.win and vim.api.nvim_win_is_valid(status.win) then
		vim.api.nvim_win_close(status.win, true)
	end
	status.win = nil
end

local function status_show(text, hl)
	if not (status.buf and vim.api.nvim_buf_is_valid(status.buf)) then
		status.buf = vim.api.nvim_create_buf(false, true)
	end
	vim.api.nvim_buf_set_lines(status.buf, 0, -1, false, { " " .. text .. " " })
	local width = vim.fn.strdisplaywidth(text) + 2
	local cfg = {
		relative = "editor",
		anchor = "SE",
		row = vim.o.lines - 2,
		col = vim.o.columns - 1,
		width = width,
		height = 1,
		style = "minimal",
		border = "rounded",
		focusable = false,
		zindex = 50,
	}
	if status.win and vim.api.nvim_win_is_valid(status.win) then
		vim.api.nvim_win_set_config(status.win, cfg)
	else
		status.win = vim.api.nvim_open_win(status.buf, false, cfg)
	end
	vim.wo[status.win].winhighlight = "Normal:" .. hl .. ",FloatBorder:" .. hl
end

local function status_thinking()
	status_close()
	local i = 0
	status.timer = vim.uv.new_timer()
	status.timer:start(
		0,
		100,
		vim.schedule_wrap(function()
			i = i % #spinner + 1
			status_show(spinner[i] .. " Claude thinking…", "DiagnosticInfo")
		end)
	)
end

-- Text of Claude's last reply, read from the session transcript (JSONL)
local function last_reply(path)
	local ok, lines = pcall(vim.fn.readfile, path)
	if not ok then
		return nil
	end
	local parts = {}
	for i = #lines, 1, -1 do
		local ok2, e = pcall(vim.json.decode, lines[i], { luanil = { object = true, array = true } })
		local content = ok2 and type(e) == "table" and e.message and e.message.content
		if e and e.type == "assistant" and type(content) == "table" then
			for j = #content, 1, -1 do
				if content[j].type == "text" then
					table.insert(parts, 1, content[j].text)
				end
			end
		elseif e and e.type == "user" then
			-- Tool results belong to the same turn; a string or text block is the prompt itself
			local is_prompt = type(content) == "string"
			for _, b in ipairs(type(content) == "table" and content or {}) do
				is_prompt = is_prompt or b.type == "text"
			end
			if is_prompt then
				break
			end
		end
	end
	return #parts > 0 and table.concat(parts, "\n\n") or nil
end

-- Floating window with the answer, just below the explained lines
local function show_answer(text, anchor)
	local buf = vim.api.nvim_create_buf(false, true)
	local lines = vim.split(text, "\n")
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].filetype = "markdown"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].modifiable = false

	local width = math.min(90, vim.o.columns - 6)
	local height = 0
	for _, l in ipairs(lines) do
		height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(l) / width))
	end
	height = math.min(height, math.floor(vim.o.lines * 0.5))

	local cfg = { width = width, height = height, style = "minimal", border = "rounded", title = " Claude ", title_pos = "center" }
	if anchor and vim.api.nvim_win_is_valid(anchor.win) then
		cfg = vim.tbl_extend("force", cfg, { relative = "win", win = anchor.win, bufpos = { anchor.line - 1, 0 }, row = 1, col = 0 })
	else
		cfg = vim.tbl_extend("force", cfg, { relative = "editor", row = 2, col = math.floor((vim.o.columns - width) / 2) })
	end
	local win = vim.api.nvim_open_win(buf, true, cfg)
	vim.wo[win].wrap = true
	vim.wo[win].linebreak = true
	vim.wo[win].conceallevel = 2

	local close = function()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
	end
	vim.keymap.set("n", "q", close, { buffer = buf, nowait = true })
	vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true })
	vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = close })
end

-- Drop review entries whose diff is gone (closed, accepted or rejected)
local function prune_review()
	for buf in pairs(review) do
		if not vim.api.nvim_buf_is_valid(buf) or vim.fn.bufwinid(buf) == -1 then
			review[buf] = nil
		end
	end
end

-- Called by Claude Code hooks: nvim --server $NVIM --remote-expr "v:lua.ClaudeStatus('done', '<transcript>')"
-- Hide the Claude float again if it was popped up for a question
local function unpop()
	if not status.popped then
		return
	end
	local back = status.popped
	status.popped = nil
	hide_claude()
	vim.cmd("stopinsert")
	if vim.api.nvim_win_is_valid(back) then
		vim.api.nvim_set_current_win(back)
	end
end

local function claude_visible()
	local buf = claude_buf()
	return buf and #vim.fn.win_findbuf(buf) > 0
end

local batch_review -- defined with the review code below

function _G.ClaudeStatus(state, transcript)
	dbg(("status %s (task active: %s)"):format(state, tostring(status.batch ~= nil)))
	vim.schedule(function()
		local forced = state == "input-now"
		if forced then
			state = "input"
		elseif state ~= "input" then
			unpop()
		end
		if state == "thinking" then
			status.pending = false
			status_thinking()
		elseif state == "done" then
			status_close()
			status_show("✓ Claude done", "DiagnosticOk")
			vim.defer_fn(status_close, 3000)
			if status.batch then
				local snap = status.batch
				status.batch = nil
				-- Give Claude's last write and the diff tab cleanup a moment
				vim.defer_fn(function()
					batch_review(snap)
				end, 500)
			end
			if status.explain then
				local anchor = status.explain
				status.explain = nil
				-- Give Claude a moment to flush the transcript
				vim.defer_fn(function()
					local text = transcript and transcript ~= "" and last_reply(transcript)
					if text then
						status_close()
						show_answer(text, anchor)
					else
						vim.cmd("ClaudeCodeFocus")
					end
				end, 300)
			end
		elseif state == "input" then
			if status.batch and not forced then
				-- Edit approvals during a task are answered automatically; wait to see if this was one
				vim.defer_fn(function()
					local b = status.batch
					if not (b and b.quiet_until and vim.uv.now() < b.quiet_until) then
						_G.ClaudeStatus("input-now")
					end
				end, 400)
				return
			end
			prune_review()
			if next(review) then
				return -- the review box is already showing
			end
			status_close()
			if claude_visible() then
				return
			end
			-- Pop Claude up to answer; it hides itself once Claude carries on
			status.popped = vim.api.nvim_get_current_win()
			vim.cmd("ClaudeCodeFocus")
		end
	end)
	return ""
end

-- Hunk-by-hunk review of Claude's proposed diff (keymaps live on the proposed buffer)

local review_ns = vim.api.nvim_create_namespace("claude_review")
local text_diff = (vim.text and vim.text.diff) or vim.diff

local function buf_lines(buf)
	return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

-- Hunks overlapping proposed-side lines l1..l2
local function hunks_in_range(st, l1, l2)
	local found = {}
	for i, h in ipairs(st.hunks) do
		local sb, cb = h[3], h[4]
		local first = cb > 0 and sb or math.max(sb, 1)
		local last = cb > 0 and sb + cb - 1 or first
		if first <= l2 and last >= l1 then
			table.insert(found, i)
		end
	end
	return found
end

-- The file as it would be with only the accepted hunks applied
local function review_output(st)
	local out, ai = {}, 1
	for i, h in ipairs(st.hunks) do
		local sa, ca, sb, cb = h[1], h[2], h[3], h[4]
		for k = ai, (ca == 0 and sa or sa - 1) do
			table.insert(out, st.o[k])
		end
		if st.accepted[i] then
			vim.list_extend(out, st.p, sb, sb + cb - 1)
		else
			vim.list_extend(out, st.o, sa, sa + ca - 1)
		end
		ai = ca == 0 and sa + 1 or sa + ca
	end
	vim.list_extend(out, st.o, ai, #st.o)
	return out
end

local function review_finish(st)
	if st.finish then
		return st.finish(st)
	end
	local win = vim.fn.bufwinid(st.pbuf)
	if win == -1 then
		return
	end
	vim.api.nvim_set_current_win(win)
	local n = vim.tbl_count(st.accepted)
	if n == 0 then
		vim.cmd("ClaudeCodeDiffDeny")
		return
	end
	if n < #st.hunks then
		-- Accepted hunks take Claude's lines, the rest keep the original
		vim.api.nvim_buf_set_lines(st.pbuf, 0, -1, false, review_output(st))
	end
	vim.cmd("ClaudeCodeDiffAccept")
end

local function review_refresh(st)
	vim.api.nvim_buf_clear_namespace(st.pbuf, review_ns, 0, -1)
	for i in pairs(st.accepted) do
		local sb, cb = st.hunks[i][3], st.hunks[i][4]
		local first = cb > 0 and sb or math.max(sb, 1)
		local last = cb > 0 and sb + cb - 1 or first
		for l = first, math.min(last, vim.api.nvim_buf_line_count(st.pbuf)) do
			vim.api.nvim_buf_set_extmark(
				st.pbuf,
				review_ns,
				l - 1,
				0,
				{ sign_text = "✓", sign_hl_group = "DiagnosticOk" }
			)
		end
	end
	local n = vim.tbl_count(st.accepted)
	if n == #st.hunks then
		review_finish(st)
	else
		status_show(("Review %d/%d  <CR> accept · q finish"):format(n, #st.hunks), "DiagnosticWarn")
	end
end

local function review_toggle(st, l1, l2)
	local found = hunks_in_range(st, l1, l2)
	local all_on = #found > 0
	for _, i in ipairs(found) do
		all_on = all_on and st.accepted[i]
	end
	for _, i in ipairs(found) do
		st.accepted[i] = (not all_on) or nil
	end
	review_refresh(st)
end

local function review_maps(st)
	local map = function(mode, lhs, fn, desc)
		vim.keymap.set(mode, lhs, fn, { buffer = st.pbuf, nowait = true, desc = desc })
	end
	map("n", "<CR>", function()
		local l = vim.fn.line(".")
		review_toggle(st, l, l)
	end, "Claude: accept hunk")
	map("x", "<CR>", function()
		local l1, l2 = vim.fn.line("v"), vim.fn.line(".")
		vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
		review_toggle(st, math.min(l1, l2), math.max(l1, l2))
	end, "Claude: accept hunks in selection")
	map("n", "q", function()
		review_finish(st)
	end, "Claude: finish review")
end

-- Review all of a task's changes at once: the file buffer (Claude's version) on the
-- right, a snapshot from before the task on the left. Unaccepted hunks are put back.
batch_review = function(snap)
	local buf = snap.buf
	dbg(("review start: %s, buffer valid %s"):format(snap.path, tostring(vim.api.nvim_buf_is_valid(buf))))
	if not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	vim.api.nvim_buf_call(buf, function()
		vim.cmd("checktime")
	end)
	local p = buf_lines(buf)
	dbg(("review: %d lines before, %d now, buffer modified %s, same %s"):format(
		#snap.lines,
		#p,
		tostring(vim.bo[buf].modified),
		tostring(vim.deep_equal(p, snap.lines))
	))
	if vim.deep_equal(p, snap.lines) then
		status_show("✓ Claude done, no changes", "DiagnosticOk")
		vim.defer_fn(status_close, 3000)
		return
	end

	local win = vim.fn.bufwinid(buf)
	if win == -1 then
		vim.cmd("tab sbuffer " .. buf)
		win = vim.api.nvim_get_current_win()
	end
	vim.api.nvim_set_current_win(win)
	local view = vim.fn.winsaveview()

	local obuf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(obuf, 0, -1, false, snap.lines)
	vim.bo[obuf].filetype = vim.bo[buf].filetype
	vim.bo[obuf].modifiable = false
	vim.bo[obuf].bufhidden = "wipe"
	pcall(vim.api.nvim_buf_set_name, obuf, "before Claude: " .. vim.fn.fnamemodify(snap.path, ":t"))
	pcall(function()
		require("core.wide_indent").attach(obuf, true)
	end)
	vim.cmd("leftabove vsplit")
	local owin = vim.api.nvim_get_current_win()
	vim.api.nvim_win_set_buf(owin, obuf)
	vim.cmd("diffthis")
	vim.api.nvim_set_current_win(win)
	vim.cmd("diffthis")

	local st = {
		pbuf = buf,
		o = snap.lines,
		p = p,
		hunks = text_diff(
			table.concat(snap.lines, "\n") .. "\n",
			table.concat(p, "\n") .. "\n",
			{ result_type = "indices" }
		),
		accepted = {},
	}
	st.finish = function()
		review[buf] = nil
		status_close()
		vim.api.nvim_buf_clear_namespace(buf, review_ns, 0, -1)
		for _, m in ipairs({ { "n", "<CR>" }, { "x", "<CR>" }, { "n", "q" } }) do
			pcall(vim.keymap.del, m[1], m[2], { buffer = buf })
		end
		if vim.tbl_count(st.accepted) < #st.hunks then
			vim.api.nvim_buf_set_lines(buf, 0, -1, false, review_output(st))
		end
		vim.api.nvim_buf_call(buf, function()
			vim.cmd("silent! update")
		end)
		if vim.api.nvim_win_is_valid(owin) then
			vim.api.nvim_win_close(owin, true)
		end
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_call(win, function()
				vim.cmd("diffoff")
				vim.fn.winrestview(view)
			end)
		end
		local kept = vim.tbl_count(st.accepted)
		status_show(("✓ Kept %d/%d changes"):format(kept, #st.hunks), "DiagnosticOk")
		vim.defer_fn(status_close, 3000)
	end
	review[buf] = st
	review_maps(st)
	review_refresh(st)
end

vim.api.nvim_create_autocmd("User", {
	pattern = "ClaudeCodeDiffOpened",
	callback = function(ev)
		local pwin, owin = ev.data.diff_window, ev.data.target_window
		if not (pwin and vim.api.nvim_win_is_valid(pwin)) then
			return
		end
		local pbuf = vim.api.nvim_win_get_buf(pwin)
		dbg(("diff opened (task active: %s)"):format(tostring(status.batch ~= nil)))
		if status.batch then
			-- Task mode: let every edit through now, everything is reviewed once Claude is done
			status.batch.quiet_until = vim.uv.now() + 1500
			vim.schedule(function()
				local tab = vim.b[pbuf].claudecode_diff_tab_name
				if tab then
					require("claudecode.diff")._resolve_diff_as_saved(tab, pbuf)
				end
			end)
			return
		end
		local o = (owin and vim.api.nvim_win_is_valid(owin)) and buf_lines(vim.api.nvim_win_get_buf(owin)) or {}
		local p = buf_lines(pbuf)
		local st = {
			pbuf = pbuf,
			o = o,
			p = p,
			hunks = text_diff(
				table.concat(o, "\n") .. "\n",
				table.concat(p, "\n") .. "\n",
				{ result_type = "indices" }
			),
			accepted = {},
		}
		review[pbuf] = st
		review_maps(st)
		vim.api.nvim_set_current_win(pwin)
		review_refresh(st)
	end,
})

vim.api.nvim_create_autocmd("User", {
	pattern = "ClaudeCodeDiffClosed",
	callback = function()
		-- The event fires before the diff windows are gone
		vim.defer_fn(prune_review, 200)
	end,
})

-- Commit message from `mitt diff`, shown in an editable box:
-- <CR> commits it with `mitt c`, y copies it, q closes. Claude never commits by itself.
local max_diff = 60000

local function commit_box(root, msg)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, msg)
	vim.bo[buf].filetype = "gitcommit"
	vim.bo[buf].bufhidden = "wipe"
	local width = math.min(80, vim.o.columns - 6)
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = width,
		height = math.min(#msg + 1, 15),
		row = math.floor(vim.o.lines * 0.3),
		col = math.floor((vim.o.columns - width) / 2),
		style = "minimal",
		border = "single",
		title = " <CR> mitt c · y copy · q close ",
		title_pos = "center",
	})
	local text = function()
		return vim.trim(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
	end
	local close = function()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
	end
	local map = function(lhs, fn)
		vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
	end
	map("q", close)
	map("y", function()
		vim.fn.setreg("+", text())
		close()
		vim.notify("Commit message copied")
	end)
	map("<CR>", function()
		local m = text()
		close()
		vim.system({ "mitt", "c", m }, { cwd = root, text = true }, vim.schedule_wrap(function(res)
			local out = vim.trim((res.stdout or "") .. (res.stderr or ""))
			vim.notify(out ~= "" and out or "Committed", res.code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR)
		end))
	end)
end

local function write_commit_message()
	local dir = vim.fn.expand("%:p:h")
	if vim.fn.isdirectory(dir) == 0 then
		dir = vim.fn.getcwd()
	end
	local root = vim.trim(vim.fn.system({ "git", "-C", dir, "rev-parse", "--show-toplevel" }))
	if vim.v.shell_error ~= 0 then
		vim.notify("Not in a git repo", vim.log.levels.WARN)
		return
	end
	local diff = vim.system({ "mitt", "diff" }, { cwd = root, text = true }):wait().stdout or ""
	if vim.trim(diff) == "" or vim.trim(diff) == "no changes" then
		vim.notify("No changes", vim.log.levels.WARN)
		return
	end
	if #diff > max_diff then
		-- Big diffs: the per-file summary plus the start of the diff is enough for a message
		local stat = vim.system({ "mitt", "diff", "--stat" }, { cwd = root, text = true }):wait().stdout or ""
		diff = stat .. "\n" .. diff:sub(1, max_diff) .. "\n[diff truncated]"
	end
	local prompt = "Write a git commit message for the changes on stdin (output of `mitt diff`). "
		.. "First line: imperative summary, max 72 chars. "
		.. "Add a blank line and a few short bullet points only if the change needs explaining. "
		.. "Output only the message: no code fences, no quotes, no preamble."
	status_thinking()
	vim.system(
		{ "claude", "-p", "--model", "haiku", prompt },
		-- Empty NVIM so the status hooks stay quiet for this one-off call
		{ stdin = diff, text = true, env = { NVIM = "" } },
		vim.schedule_wrap(function(res)
			status_close()
			if res.code ~= 0 or vim.trim(res.stdout) == "" then
				vim.notify("Claude failed: " .. (res.stderr or ""), vim.log.levels.ERROR)
				return
			end
			local msg = vim.trim(res.stdout:gsub("^```%w*\n", ""):gsub("\n```$", ""))
			commit_box(root, vim.split(msg, "\n"))
		end)
	)
end

-- Type a prompt into the Claude terminal and submit it, keeping the panel hidden
local function ask(prompt, opts)
	opts = opts or {}
	local orig_win = vim.api.nvim_get_current_win()
	status.explain = opts.explain and { win = orig_win, line = status.sel_end or vim.fn.line(".") } or nil
	status.batch = nil
	if opts.batch then
		-- Save first so Claude edits what you see, and remember it for the end-of-task review
		local buf = vim.api.nvim_get_current_buf()
		vim.cmd("silent! update")
		status.batch = { buf = buf, path = vim.api.nvim_buf_get_name(buf), lines = buf_lines(buf) }
		dbg(("task started on %s (%d lines)"):format(status.batch.path, #status.batch.lines))
	end

	local function warn(text)
		status_close()
		status_show("● " .. text .. "  <leader>cf", "DiagnosticWarn")
	end

	local function send(buf)
		local job = vim.b[buf].terminal_job_id
		vim.fn.chansend(job, prompt)
		vim.defer_fn(function()
			vim.fn.chansend(job, "\r")
		end, 100)
		-- "thinking" only shows once Claude's UserPromptSubmit hook confirms it got the prompt
		status_close()
		status_show("Sending to Claude…", "DiagnosticInfo")
		status.pending = true
		vim.defer_fn(function()
			if status.pending then
				status.pending = false
				warn("Claude didn't get the prompt")
			end
		end, 8000)
	end

	local buf = claude_buf()
	if buf then
		send(buf)
		return
	end

	vim.cmd("ClaudeCode")
	-- Hide the terminal as soon as it exists, then wait for Claude to connect back to nvim
	-- (it won't while a startup dialog such as the folder-trust prompt is open)
	-- If it hasn't connected after 3s it's most likely asking something, so show it until it does
	local tries = 0
	local function wait()
		tries = tries + 1
		local b = claude_buf()
		if b and vim.fn.bufwinid(b) ~= -1 and not status.popped then
			hide_claude()
			if vim.api.nvim_win_is_valid(orig_win) then
				vim.api.nvim_set_current_win(orig_win)
			end
			status_show("Starting Claude…", "DiagnosticInfo")
		end
		local connected = b and require("claudecode").is_claude_connected()
		if connected then
			unpop()
			vim.defer_fn(function()
				send(b)
			end, 800)
			return
		end
		if b and tries == 15 and not status.popped then
			status_close()
			status.popped = orig_win
			vim.cmd("ClaudeCodeFocus")
		end
		if tries < 900 then
			vim.defer_fn(wait, 200)
		else
			unpop()
			warn("Claude is waiting for you")
		end
	end
	wait()
end

-- "@path#L10-20" reference for the current visual selection
local function selection_ref()
	local s, e = vim.fn.line("v"), vim.fn.line(".")
	if s > e then
		s, e = e, s
	end
	status.sel_end = e
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
	return ("@%s#L%d-%d"):format(vim.fn.expand("%:."), s, e)
end

return {
	"coder/claudecode.nvim",
	dependencies = {
		-- snacks input gives vim.ui.input a proper box (used by <leader>ca)
		{ "folke/snacks.nvim", opts = { input = {} } },
	},
	opts = {
		-- Always ask before editing so every change opens as a diff in nvim
		terminal_cmd = "claude --permission-mode default",
		diff_opts = { layout = "vertical" },
		terminal = {
			snacks_win_opts = {
				position = "float",
				width = 0.8,
				height = 0.8,
				border = "single",
				keys = {
					claude_hide = {
						"<M-q>",
						function(self)
							self:hide()
						end,
						mode = { "t", "n" },
						desc = "Hide Claude",
					},
				},
			},
		},
	},
	keys = {
		{ "<leader>c", nil, desc = "Claude" },
		{ "<leader>ct", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude" },
		{ "<leader>cf", "<cmd>ClaudeCodeFocus<cr>", desc = "Focus Claude" },
		{ "<leader>ch", hide_claude, desc = "Hide Claude" },
		{ "<leader>cs", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send selection to Claude" },
		{ "<leader>cy", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept diff" },
		{ "<leader>cn", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Reject diff" },
		{ "<leader>cm", write_commit_message, desc = "Claude: commit message from mitt diff" },

		{
			"<leader>ce",
			function()
				-- The answer pops up in a float under the selection when done
				ask(selection_ref() .. " explain this code", { explain = true })
			end,
			mode = { "n", "v" },
			desc = "Claude: explain selection",
		},
		{
			"<leader>ca",
			function()
				local ref = selection_ref()
				vim.ui.input({ prompt = "Claude task (Enter = implement function): " }, function(task)
					if task == nil then
						return -- cancelled with <Esc>
					end
					if vim.trim(task) == "" then
						task = "implement this function based on its name, signature and the surrounding code"
					end
					ask(
						ref
							.. " "
							.. task
							.. ". Edit the file directly. Do not add comments to the code. "
							.. "Do not compile or run any commands; to check for errors use the IDE diagnostics (getDiagnostics) instead.",
						{ batch = true }
					)
				end)
			end,
			mode = { "n", "v" },
			desc = "Claude: do task on selection",
		},
		{
			"<leader>cd",
			function()
				ask(
					"@"
						.. vim.fn.expand("%:.")
						.. " add documentation comments to this file: docstrings for functions/classes and comments for non-obvious logic. Do not change any behavior. Do not run any commands.",
					{ batch = true }
				)
			end,
			desc = "Claude: document file",
		},
	},
}
