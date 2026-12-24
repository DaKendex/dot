local M = {}

local function cli_request(method, path, body, done)
  local args = { "opencode", "api", method, path }
  if body then
    vim.list_extend(args, { "--data", vim.json.encode(body) })
  end
  local ok = pcall(
    vim.system,
    args,
    { text = true, timeout = 15000 },
    vim.schedule_wrap(function(result)
      if result.code ~= 0 then
        return done("OpenCode request failed: " .. method .. " " .. path)
      end
      if vim.trim(result.stdout or "") == "" then
        return done(nil)
      end
      local decoded, envelope = pcall(vim.json.decode, result.stdout)
      if not decoded or type(envelope) ~= "table" or envelope.data == nil then
        return done("Unexpected OpenCode response: " .. path)
      end
      done(nil, envelope.data)
    end)
  )
  if not ok then
    done("Could not start the OpenCode CLI")
  end
end

local function cli_events(on_event, on_error)
  local tail, stopped = "", false
  local ok, job = pcall(
    vim.system,
    { "opencode", "api", "get", "/api/event" },
    {
      text = true,
      stdout = function(_, chunk)
        if not chunk or stopped then
          return
        end
        tail = tail .. chunk
        local start = 1
        while true do
          local newline = tail:find("\n", start, true)
          if not newline then
            break
          end
          local line = tail:sub(start, newline - 1)
          local payload = line:match("^data: (.+)$")
          if payload then
            local decoded, value = pcall(vim.json.decode, payload)
            if decoded and type(value) == "table" then
              vim.schedule(function()
                if not stopped then
                  on_event(value)
                end
              end)
            end
          end
          start = newline + 1
        end
        tail = tail:sub(start)
      end,
    },
    vim.schedule_wrap(function()
      if not stopped then
        on_error("OpenCode event stream disconnected")
      end
    end)
  )
  if not ok then
    vim.schedule(function()
      if not stopped then
        on_error("Could not open the OpenCode event stream")
      end
    end)
  end
  return function()
    stopped = true
    if ok and not job:is_closing() then
      job:kill(15)
    end
  end
end

local function session_path(binding)
  return "/api/session/" .. binding.session_id
end

local function last_reply(messages)
  for _, message in ipairs(messages) do
    if message.type == "assistant" then
      local parts = {}
      for _, part in ipairs(message.content or {}) do
        if part.type == "text" then
          parts[#parts + 1] = part.text
        end
      end
      if #parts > 0 then
        return table.concat(parts, "\n\n"), message.id
      end
    end
  end
  return "", nil
end

local function pending_requests(binding, forms, permissions)
  local pending = {}
  for _, form in ipairs(forms) do
    if form.sessionID == binding.session_id then
      pending[#pending + 1] = { id = form.id, kind = "question", detail = form }
    end
  end
  for _, permission in ipairs(permissions) do
    if permission.sessionID == binding.session_id then
      pending[#pending + 1] = { id = permission.id, kind = "permission", detail = permission }
    end
  end
  return pending
end

local function valid_location(session, worktree)
  return type(session) == "table"
    and type(session.location) == "table"
    and session.location.directory == worktree
end

function M.new(transport)
  transport = transport or { request = cli_request, events = cli_events }
  local request = transport.request
  local adapter = {}

  function adapter.create(worktree, done)
    request(
      "POST",
      "/api/session",
      { title = "Neovim task", location = { directory = worktree } },
      function(err, session)
        if err then
          return done(err)
        end
        if
          not valid_location(session, worktree)
          or type(session.id) ~= "string"
          or not session.id:match("^ses[%w_-]+$")
        then
          return done("OpenCode did not create a session in the selected worktree")
        end
        done(nil, { session_id = session.id, worktree = worktree })
      end
    )
  end

  function adapter.snapshot(binding, done)
    local path = session_path(binding)
    local values, remaining, failed = {}, 6, false
    local routes = {
      session = path,
      active = "/api/session/active",
      messages = path .. "/message",
      forms = path .. "/form",
      permissions = path .. "/permission",
      inbox = path .. "/inbox",
    }
    for name, route in pairs(routes) do
      request("GET", route, nil, function(err, value)
        if failed then
          return
        end
        if err or type(value) ~= "table" then
          failed = true
          return done(err or ("OpenCode did not return " .. name))
        end
        values[name], remaining = value, remaining - 1
        if remaining ~= 0 then
          return
        end
        if not valid_location(values.session, binding.worktree) then
          return done("OpenCode session does not match the bound worktree")
        end
        local reply_text, message_id = last_reply(values.messages)
        local requests = pending_requests(binding, values.forms, values.permissions)
        local status = values.session.outcome or "idle"
        if #requests > 0 then
          status = "waiting"
        elseif values.active[binding.session_id] or #values.inbox > 0 then
          status = "running"
        end
        done(
          nil,
          { status = status, reply_text = reply_text, message_id = message_id, requests = requests }
        )
      end)
    end
  end

  function adapter.send(binding, text, done)
    request("POST", session_path(binding) .. "/prompt", { text = text }, done)
  end

  function adapter.watch(binding, on_change, on_error)
    return transport.events(function(event)
      if event.type == "server.connected" then
        return on_change({ kind = "reconcile" })
      end
      local data = event.data or {}
      local id = data.sessionID or (data.form and data.form.sessionID)
      if id ~= binding.session_id then
        return
      end
      if event.type == "session.text.delta" then
        on_change({ kind = "delta", message_id = data.assistantMessageID, text = data.delta })
      elseif
        event.type:match("^form%.")
        or event.type:match("^permission%.")
        or event.type:match("^session%.execution%.")
        or event.type == "session.inbox.enqueued"
      then
        on_change({ kind = "reconcile" })
      end
    end, on_error)
  end

  function adapter.reply(binding, pending, answer, done)
    if pending.detail.sessionID ~= binding.session_id or not pending.id:match("^[%w_-]+$") then
      return done("Request does not belong to the bound OpenCode session")
    end
    local path = session_path(binding)
    if pending.kind == "question" and type(answer) == "table" then
      request("POST", path .. "/form/" .. pending.id .. "/reply", { answer = answer }, done)
    elseif pending.kind == "permission" and (answer == "once" or answer == "reject") then
      request("POST", path .. "/permission/" .. pending.id .. "/reply", { decision = answer }, done)
    else
      done("Unsupported OpenCode request or answer")
    end
  end

  return adapter
end

return M
