-- One object per owned thread, independent of buffers. It keeps the adapter
-- subscription and the status file alive until this Neovim exits.
local owner = require("user.agent_note.owner")
local status = require("user.agent_note.status")
local M = {}
local threads = {}

local function emit(t, event)
  for listener in pairs(t.listeners) do
    listener(event)
  end
end

local function new(key, binding, adapter, base)
  local t = {
    key = key,
    binding = binding,
    adapter = adapter,
    text = "",
    listeners = {},
    writer = status.writer(key, base),
  }
  local requested, applied = 0, 0

  function t.refresh(done)
    requested = requested + 1
    local seq = requested
    adapter.snapshot(binding, function(err, snapshot)
      if t.closed then
        return
      end
      if seq < applied then
        -- A newer snapshot already landed; answer with it instead.
        if done and t.snapshot then
          done(t.snapshot)
        end
        return
      end
      applied = seq
      if err then
        t.snapshot = nil
        return emit(t, { kind = "error", message = err })
      end
      t.snapshot = snapshot
      if
        t.message_id ~= snapshot.message_id
        or #snapshot.reply_text >= #t.text
        or snapshot.status ~= "running"
      then
        t.text, t.message_id = snapshot.reply_text, snapshot.message_id
      end
      t.writer.update({
        turn = status.turn(snapshot),
        requests = #(snapshot.requests or {}),
        preview = t.text,
      })
      emit(t, { kind = "snapshot" })
      if done then
        done(snapshot)
      end
    end)
  end

  local function connect()
    if t.unsubscribe then
      t.unsubscribe()
    end
    t.unsubscribe = adapter.watch(binding, function(event)
      if t.closed then
        return
      end
      if event.kind == "reconcile" then
        t.refresh()
      elseif event.kind == "delta" then
        if t.message_id ~= event.message_id then
          t.message_id, t.text = event.message_id, ""
        end
        t.text = t.text .. event.text
        emit(t, { kind = "delta" })
      end
    end, function(err)
      if t.closed then
        return
      end
      emit(t, { kind = "error", message = err })
      vim.defer_fn(function()
        if not t.closed then
          connect()
          t.refresh()
        end
      end, 2000)
    end)
  end

  function t.listen(fn)
    t.listeners[fn] = true
    return function()
      t.listeners[fn] = nil
    end
  end

  function t.close()
    if t.closed then
      return
    end
    t.closed = true
    if t.unsubscribe then
      t.unsubscribe()
    end
    t.writer.close()
    owner.release(key)
    threads[key] = nil
  end

  connect()
  return t
end

function M.ensure(key, binding, adapter, base)
  if threads[key] then
    return threads[key]
  end
  local ok, current = owner.claim(key)
  if not ok then
    return nil, current
  end
  threads[key] = new(key, binding, adapter, base or {})
  return threads[key]
end

function M.get(key)
  return threads[key]
end

function M.owns(key)
  return threads[key] ~= nil
end

function M.show(key)
  local t = threads[key]
  local note = t and t.binding.note
  if not note then
    return false
  end
  vim.cmd({ cmd = "drop", args = { note }, magic = { file = false } })
  require("user.agent_note").open(vim.api.nvim_get_current_buf())
  return true
end

-- Called over RPC by agent-note-probe.lua from another Neovim.
function M.probe(key, action)
  if not threads[key] then
    return nil
  end
  if action == "show" then
    vim.schedule(function()
      M.show(key)
    end)
  end
  local socket = vim.env.TMUX and vim.split(vim.env.TMUX, ",", { plain = true })[1] or nil
  return { socket = socket, pane = vim.env.TMUX_PANE }
end

function M.close_all()
  for _, t in pairs(vim.tbl_values(threads)) do
    t.close()
  end
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("agent_note_threads", { clear = true }),
  callback = M.close_all,
})

return M
