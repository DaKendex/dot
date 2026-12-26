-- Owner Neovim for agent_note_jump.lua, served on --listen. AGENT_NOTE_MODE=own|hang.
local thread = require("user.agent_note.thread")
local key = vim.env.AGENT_NOTE_KEY
if vim.env.AGENT_NOTE_MODE == "hang" then
  thread.probe = function()
    vim.wait(5000)
    return { socket = "x", pane = "x" }
  end
  return
end
local fake = {
  snapshot = function(_, done)
    done(nil, { status = "idle", reply_text = "", requests = {} })
  end,
  watch = function()
    return function() end
  end,
}
assert(thread.ensure(key, { backend = "codex", session_id = "x", worktree = "/w" }, fake, {}))
