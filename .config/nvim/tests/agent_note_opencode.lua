local function equal(expected, actual)
  assert(vim.deep_equal(expected, actual), vim.inspect({ expected = expected, actual = actual }))
end

local ok, module = pcall(require, "user.agent_note.opencode")
assert(ok, "OpenCode adapter is unavailable: " .. tostring(module))

local root = "/fixture/worktree"
local session = { id = "ses_task", location = { directory = root } }
local requests = {}
local stream
local adapter = module.new({
  request = function(method, path, body, done)
    requests[#requests + 1] = { method, path, body }
    local responses = {
      ["/api/session"] = session,
      ["/api/session/ses_task"] = session,
      ["/api/session/active"] = { ses_task = { type = "running" } },
      ["/api/session/ses_task/message"] = {
        { type = "assistant", content = { { type = "text", text = "Previous reply" } } },
      },
      ["/api/session/ses_task/form"] = {},
      ["/api/session/ses_task/inbox"] = {},
      ["/api/session/ses_task/permission"] = {
        { id = "per_one", sessionID = "ses_task", action = "bash", resources = { "pwd" } },
        { id = "per_other", sessionID = "ses_other", action = "bash", resources = {} },
      },
    }
    done(path:match("/prompt$") and "connection lost" or nil, responses[path])
  end,
  events = function(on_event)
    stream = on_event
    return function()
      stream = nil
    end
  end,
})

local function success(err, value)
  assert(not err, err)
  return value
end

local binding
adapter.create(root, function(err, value)
  binding = success(err, value)
end)
equal({ worktree = root, session_id = "ses_task" }, binding)
equal(root, requests[1][3].location.directory)

local snapshot
adapter.snapshot(binding, function(err, value)
  snapshot = success(err, value)
end)
equal("waiting", snapshot.status)
equal("Previous reply", snapshot.reply_text)
equal(1, #snapshot.requests)
for _, answer in ipairs({ "once", "reject" }) do
  adapter.reply(binding, snapshot.requests[1], answer, success)
  equal(
    { "POST", "/api/session/ses_task/permission/per_one/reply", { decision = answer } },
    requests[#requests]
  )
end

local changes = {}
local unsubscribe = adapter.watch(binding, function(event)
  changes[#changes + 1] = event
end, success)
stream({ type = "permission.asked", data = { sessionID = "ses_other" } })
stream({
  type = "session.text.delta",
  data = { sessionID = "ses_task", assistantMessageID = "msg_one", delta = "Hi" },
})
equal({ { kind = "delta", message_id = "msg_one", text = "Hi" } }, changes)
unsubscribe()
equal(nil, stream)

local before = #requests
adapter.send(binding, "Do the task", function(err)
  equal("connection lost", err)
end)
equal(before + 1, #requests)
equal({ text = "Do the task" }, requests[#requests][3])

adapter.snapshot({ session_id = "ses_task", worktree = "/wrong" }, function(err, value)
  assert(err and err:match("worktree"))
  equal(nil, value)
end)
print("OpenCode adapter checks passed")
