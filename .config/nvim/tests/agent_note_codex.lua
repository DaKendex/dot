local codex = require("user.agent_note.codex")
local root = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))
local id = "019ad963-fea7-7500-8000-000000000001"
local thread = { id = id, cwd = root, turns = {} }
local receive, disconnect
local calls, responses = {}, {}
local adapter = codex.new(function(_, on_message, on_exit)
  receive, disconnect = on_message, on_exit
  return {
    request = function(method, params, done)
      calls[#calls + 1] = { method, params }
      done(nil, { thread = thread, turn = { id = "turn-1" } })
    end,
    notify = function() end,
    respond = function(request_id, result)
      responses[#responses + 1] = { request_id, result }
    end,
    close = function() end,
  }
end)
local function result(err, data)
  assert(not err, err)
  return data
end
local binding
adapter.create(root, function(err, data)
  binding = result(err, data)
end)
assert(binding.session_id == id and binding.worktree == root)
adapter.send(binding, "hello", result)
assert(calls[#calls][1] == "turn/start")
local observed
local stop = adapter.watch(binding, function(event)
  observed = event
end, result)
receive({
  method = "item/agentMessage/delta",
  params = { threadId = id, itemId = "item", delta = "Hello" },
})
assert(observed.kind == "delta" and observed.text == "Hello")
stop()
for n = 1, 2 do
  receive({
    id = n,
    method = "item/commandExecution/requestApproval",
    params = { threadId = id, command = "pwd" },
  })
end
local pending
adapter.snapshot(binding, function(err, snapshot)
  pending = result(err, snapshot).requests
end)
assert(#pending == 2, "Buffer detach lost a pending request")
adapter.reply(binding, pending[2], "once", result)
adapter.reply(binding, pending[1], "reject", result)
assert(
  vim.deep_equal(responses, { { 2, { decision = "accept" } }, { 1, { decision = "decline" } } })
)
disconnect()
adapter.reply(binding, pending[1], "once", function(err)
  assert(err, "A stale approval must not be accepted")
end)
assert(#responses == 2)
thread.cwd = "/wrong"
adapter.snapshot(binding, function(err)
  assert(err and err:find("worktree", 1, true))
end)
print("Codex adapter checks passed")
