local M = {}

function M.start(argv, cwd, receive, disconnected)
  local pending, sequence, tail = {}, 0, ""
  local closed, job = false, nil
  job = vim.system(
    argv,
    {
      cwd = cwd,
      stdin = true,
      text = true,
      stdout = function(_, chunk)
        if not chunk then
          return
        end
        local lines = vim.split(tail .. chunk, "\n", { plain = true })
        tail = table.remove(lines)
        for _, line in ipairs(lines) do
          vim.schedule(function()
            if closed or line == "" then
              return
            end
            local ok, msg = pcall(vim.json.decode, line)
            if not ok or type(msg) ~= "table" then
              return
            end
            local done = not msg.method and pending[msg.id]
            if done then
              pending[msg.id] = nil
              if msg.error then
                done(type(msg.error) == "table" and msg.error.message or "Backend request failed")
              else
                done(nil, msg.result)
              end
            else
              receive(msg)
            end
          end)
        end
      end,
      stderr = false,
    },
    vim.schedule_wrap(function()
      closed = true
      disconnected()
      for _, done in pairs(pending) do
        done("Agent backend process disconnected")
      end
      pending = {}
    end)
  )

  local function write(message)
    return not closed
      and not job:is_closing()
      and pcall(job.write, job, vim.json.encode(message) .. "\n")
  end

  return {
    request = function(method, params, done)
      sequence = sequence + 1
      local id = sequence
      pending[id] = done
      if not write({ id = id, method = method, params = params }) then
        pending[id] = nil
        return done("Agent backend connection is closed")
      end
      vim.defer_fn(function()
        if pending[id] then
          pending[id] = nil
          done("Agent backend request timed out: " .. method)
        end
      end, 15000)
    end,
    notify = function(method, params)
      return write({ method = method, params = params })
    end,
    respond = function(id, result, err)
      return write({ id = id, result = result, error = err })
    end,
    close = function()
      if not closed and not job:is_closing() then
        job:kill(15)
      end
    end,
  }
end

return M
