-- Child Neovim for agent_note_race.lua: tries to open one note and logs what happened.
local note, log, hold = arg[1], arg[2], tonumber(arg[3])
local worktree = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))
local function record(line)
  local f = assert(io.open(log, "a"))
  f:write(line, "\n")
  f:close()
end
vim.o.hidden = true
vim.notify = function(msg)
  record("notice " .. msg)
end
vim.ui.select = function(_, _, cb)
  cb(nil)
end
vim.ui.input = function(_, cb)
  cb(worktree)
end
local fake = {
  create = function(_, done)
    record("create")
    vim.wait(hold)
    done(nil, { session_id = "ses_fixture", worktree = worktree })
  end,
  snapshot = function(_, done)
    done(nil, { status = "idle", reply_text = "", requests = {} })
  end,
  watch = function()
    record("watch")
    return function() end
  end,
  send = function() end,
  reply = function() end,
}
vim.cmd.edit(vim.fn.fnameescape(note))
vim.bo.filetype = "markdown"
vim.api.nvim_win_set_cursor(0, { 1, 0 })
require("user.agent_note").open(vim.api.nvim_get_current_buf(), fake)
vim.wait(hold + 1500)
