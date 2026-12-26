local claude = require("user.agent_note.claude")
local root = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))
local id = "019ad963-fea7-7500-8000-000000000002"
local requests = {}
local receive, exited
local adapter = claude.new(function(_, on_message, on_exit)
  receive, exited = on_message, on_exit
  return {
    request = function(method, params, done)
      requests[#requests + 1] = { method, params }
      if method == "create" or method == "resume" then
        return done(nil, { session_id = id, worktree = root })
      end
      done(nil, { status = "waiting", reply_text = "", requests = {} })
    end,
    close = function() end,
  }
end)
local binding
adapter.create(root, function(err, data)
  assert(not err, err)
  binding = data
end)
assert(binding.session_id == id)
local text
local detach = adapter.watch(binding, function(event)
  text = event.text or text
end)
receive({ method = "delta", params = { message_id = "message", text = "Hi" } })
assert(text == "Hi")
detach()
adapter.snapshot(binding, function(err, value)
  assert(not err and value.status == "waiting")
end)
assert(requests[#requests][1] == "snapshot", "Closing the note must keep the helper alive")
exited()
adapter.reply(binding, { id = "old" }, "once", function(err)
  assert(err, "A dead helper must reject replies")
end)
assert(requests[#requests][1] == "snapshot")
adapter.snapshot(binding, function(err, value)
  assert(not err and value.status == "waiting")
end)
assert(requests[#requests - 1][1] == "resume")
print("Claude adapter checks passed")
