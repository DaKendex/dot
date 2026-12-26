local storage = require("user.agent_note.binding")
local backends = require("user.agent_note.backends")
local owner = require("user.agent_note.owner")
local thread = require("user.agent_note.thread")
local M = {}
local api = vim.api
local namespace = api.nvim_create_namespace("agent_note")
local attached = {}
local opening = {}

local function warn(message)
  vim.notify(message, vim.log.levels.WARN, { title = "Agent note" })
end

local function sections(buf)
  local note = { headings = {}, keys = {} }
  local heading, collecting, fence
  for row, line in ipairs(api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local delimiter = line:match("^%s*(```+)") or line:match("^%s*(~~~+)")
    if fence then
      if
        delimiter
        and delimiter:sub(1, 1) == fence:sub(1, 1)
        and #delimiter >= #fence
        and line:match("^%s*[`~]+%s*$")
      then
        fence = nil
      end
    elseif delimiter then
      fence, collecting = delimiter, nil
    elseif line:match("^##?%s") then
      if heading then
        heading.last = row - 1
      end
      heading = line:match("^##%s+%S") and { row = row, prompts = {} } or nil
      collecting = nil
      if heading then
        note.headings[#note.headings + 1] = heading
      end
    elseif line:match("^<!%-%- agent%-note:") then
      local key = line:match("^<!%-%- agent%-note: (%x+) %-%->$")
      note.keys[#note.keys + 1] = { key = key, heading = heading }
      collecting = nil
    elseif heading then
      local prompt = line:match("^@agent: (.*)$")
      if prompt then
        collecting = { prompt }
        heading.prompts[#heading.prompts + 1] = collecting
      elseif collecting and line:match("%S") and not line:match("^#+%s") then
        collecting[#collecting + 1] = line
      else
        collecting = nil
      end
    end
  end
  if heading then
    heading.last = api.nvim_buf_line_count(buf)
  end
  return note
end

local function heading_at(note, line)
  for _, heading in ipairs(note.headings) do
    if line >= heading.row and line <= heading.last then
      return heading
    end
  end
end

local function status(state, text)
  if not api.nvim_buf_is_loaded(state.buf) then
    return
  end
  local note = sections(state.buf)
  local marker = #note.keys == 1 and note.keys[1]
  api.nvim_buf_clear_namespace(state.buf, namespace, 0, -1)
  if marker and marker.key == state.key and marker.heading then
    api.nvim_buf_set_extmark(state.buf, namespace, marker.heading.row - 1, 0, {
      virt_text = { { "  " .. state.backend_label .. ": " .. text, "Comment" } },
    })
  end
end

local function reply_view(state, text, show)
  if show and (not state.reply_buf or not api.nvim_buf_is_valid(state.reply_buf)) then
    state.reply_buf = api.nvim_create_buf(false, true)
    vim.bo[state.reply_buf].filetype = "markdown"
  end
  if not state.reply_buf or not api.nvim_buf_is_valid(state.reply_buf) then
    return
  end
  vim.bo[state.reply_buf].modifiable = true
  api.nvim_buf_set_lines(state.reply_buf, 0, -1, false, vim.split(text, "\n", { plain = true }))
  vim.bo[state.reply_buf].modifiable = false
  if show and vim.fn.bufwinid(state.reply_buf) < 0 then
    local win = api.nvim_get_current_win()
    vim.cmd("botright split")
    api.nvim_win_set_buf(0, state.reply_buf)
    api.nvim_set_current_win(win)
  end
end

local function question(form, done)
  local answers = vim.empty_dict()
  local function ask(index)
    local field = form.fields[index]
    if not field then
      return done(answers)
    end
    if field.hidden or field.type == "external" or field.when and #field.when > 0 then
      return warn("This form needs the OpenCode UI")
    end
    local prompt = field.title .. (field.description and (": " .. field.description) or "")
    local function accept(value)
      if value ~= nil then
        answers[field.key] = value
        ask(index + 1)
      end
    end
    if field.type == "string" and field.options and #field.options > 0 then
      local options = vim.deepcopy(field.options)
      if field.custom then
        options[#options + 1] = { label = "Type an answer", custom = true }
      end
      vim.ui.select(options, {
        prompt = prompt,
        format_item = function(choice)
          return choice.label .. (choice.description and (" - " .. choice.description) or "")
        end,
      }, function(choice)
        if choice and choice.custom then
          vim.ui.input({ prompt = "Answer: " }, accept)
        elseif choice then
          accept(choice.value)
        end
      end)
    elseif field.type == "multiselect" then
      local options = field.options or {}
      local labels = {}
      for i, option in ipairs(options) do
        labels[i] = i .. ") " .. option.label
      end
      local choices = prompt .. " [" .. table.concat(labels, "; ") .. "]"
      vim.ui.input({ prompt = choices .. " Enter comma-separated numbers: " }, function(value)
        if value == nil then
          return
        end
        local selected, seen = {}, {}
        for _, choice in ipairs(vim.split(value, ",", { plain = true })) do
          local number = tonumber(vim.trim(choice))
          if not number or not options[number] or seen[number] then
            return warn("Select valid, distinct option numbers")
          end
          seen[number] = true
          selected[#selected + 1] = options[number].value
        end
        if #selected < (field.minItems or 1) or #selected > (field.maxItems or #options) then
          return warn("The number of selected options is outside the allowed range")
        end
        accept(selected)
      end)
    elseif field.type == "boolean" then
      vim.ui.select({ "Yes", "No" }, { prompt = prompt }, function(choice)
        if choice then
          accept(choice == "Yes")
        end
      end)
    elseif field.type == "string" or field.type == "number" or field.type == "integer" then
      vim.ui.input({ prompt = prompt .. ": " }, function(value)
        if value ~= nil and field.type ~= "string" then
          local number = tonumber(value)
          if not number or field.type == "integer" and number % 1 ~= 0 then
            return warn("Enter a valid " .. field.type .. " in the pending request")
          end
          value = number
        end
        accept(value)
      end)
    else
      warn("This form needs the OpenCode UI")
    end
  end
  ask(1)
end

local function heading_text(buf, heading)
  local line = api.nvim_buf_get_lines(buf, heading.row - 1, heading.row, false)[1] or ""
  return vim.trim((line:gsub("^##%s+", "")))
end

local function attach(buf, t)
  if attached[buf] then
    return
  end
  local key, binding, adapter = t.key, t.binding, t.adapter
  local state = { buf = buf, key = key, backend_label = backends.get(binding.backend).label }
  attached[buf] = state
  local function alive()
    return attached[buf] == state and api.nvim_buf_is_loaded(buf)
  end
  local function show()
    local note = sections(buf)
    local marker = #note.keys == 1 and note.keys[1]
    if marker and marker.key == key and marker.heading then
      t.writer.update({ heading = heading_text(buf, marker.heading) })
    end
    status(state, t.snapshot and t.snapshot.status or "connecting")
    reply_view(state, t.text, false)
  end
  local stop = t.listen(function(event)
    if not alive() then
      return
    end
    if event.kind == "error" then
      status(state, "disconnected")
      return warn(event.message)
    end
    if event.kind == "delta" then
      return reply_view(state, t.text, false)
    end
    show()
  end)
  local function send()
    if state.sending then
      return
    end
    local path, note_error = storage.note_path(buf)
    if not path then
      return warn(note_error)
    end
    local note = sections(buf)
    local marker = #note.keys == 1 and note.keys[1]
    local heading = heading_at(note, api.nvim_win_get_cursor(0)[1])
    if not heading or not marker or marker.heading ~= heading or marker.key ~= key then
      return warn("Move to the bound agent heading")
    end
    local prompt = #heading.prompts == 1 and vim.trim(table.concat(heading.prompts[1], "\n"))
    if not prompt or prompt == "" then
      return warn("Add exactly one nonempty @agent: prompt under the heading")
    end
    local root, err = storage.worktree(binding.worktree)
    if not root or root ~= binding.worktree then
      return warn(err or "The bound Git worktree changed")
    end
    state.sending = true
    adapter.snapshot(binding, function(snapshot_error, snapshot)
      if not alive() then
        return
      end
      if storage.note_path(buf) ~= path then
        state.sending = false
        return warn("The scratch note changed location before sending")
      end
      if snapshot_error or snapshot.status == "running" or snapshot.status == "waiting" then
        state.sending = false
        return warn(snapshot_error or "The bound task already has a turn in progress")
      end
      status(state, "sending")
      t.text, t.message_id = "", nil
      reply_view(state, "", true)
      adapter.send(binding, prompt, function(send_error)
        state.sending = false
        if send_error and alive() then
          warn(send_error .. "; check the session before sending again")
        end
        t.refresh()
      end)
    end)
  end
  local function requests()
    t.refresh(function(snapshot)
      if #snapshot.requests == 0 then
        return warn("No pending requests for this task")
      end
      vim.ui.select(snapshot.requests, {
        prompt = state.backend_label .. " requests",
        format_item = function(req)
          local detail = req.detail
          return req.kind == "question" and detail.title
            or (detail.action .. ": " .. table.concat(detail.resources, ", "))
        end,
      }, function(req)
        if not req or not alive() then
          return
        end
        local function answer(value)
          if value == nil or not alive() then
            return
          end
          t.refresh(function(current)
            for _, pending in ipairs(current.requests) do
              if pending.id == req.id and pending.kind == req.kind then
                return adapter.reply(binding, pending, value, function(err)
                  if err and alive() then
                    warn(err)
                  end
                  t.refresh()
                end)
              end
            end
            warn("This request is no longer pending")
          end)
        end
        if req.kind == "question" then
          question(req.detail, answer)
        else
          local detail = req.detail
          local prompt = detail.action .. ": " .. table.concat(detail.resources, ", ")
          if detail.message then
            prompt = prompt .. " - " .. detail.message
          end
          vim.ui.select({ "Allow once", "Reject" }, { prompt = prompt }, function(choice)
            if choice then
              answer(choice == "Allow once" and "once" or "reject")
            end
          end)
        end
      end)
    end)
  end
  vim.keymap.set("n", "<leader>aa", send, { buffer = buf, desc = "Send agent note prompt" })
  vim.keymap.set("n", "<leader>aq", requests, { buffer = buf, desc = "Open agent note request" })
  vim.keymap.set("n", "<leader>ar", function()
    reply_view(state, t.text, true)
  end, { buffer = buf, desc = "Show agent note reply" })
  api.nvim_create_autocmd("BufUnload", {
    buffer = buf,
    once = true,
    callback = function()
      -- Detach the UI only; the thread keeps observing until Neovim exits.
      attached[buf] = nil
      stop()
      if state.reply_buf and api.nvim_buf_is_valid(state.reply_buf) then
        api.nvim_buf_delete(state.reply_buf, { force = true })
      end
    end,
  })
  show()
  t.refresh()
end

local function refused(label, key, current)
  if type(current) == "string" then
    return current
  end
  local message = label .. " thread is open in another Neovim"
  vim.ui.select({ "Jump there", "Cancel" }, { prompt = message }, function(choice)
    if choice ~= "Jump there" then
      return
    end
    local ok, jump = pcall(require, "user.agent_note.jump")
    if ok then
      jump.run(key)
    else
      warn(message)
    end
  end)
  return message
end

-- Attach an already-bound note. Never creates a session.
local function open_existing(buf, path, note, adapter, expected)
  local marker = note.keys[1]
  if #note.keys ~= 1 or not marker.heading or not marker.key then
    return nil, "Expected one valid agent task marker under an H2"
  end
  if expected and marker.key ~= expected then
    return nil, "The note's task marker does not match the thread"
  end
  local binding, read_error = storage.read(marker.key)
  if not binding then
    return nil, read_error
  end
  local root, root_error = storage.worktree(binding.worktree)
  if root ~= binding.worktree then
    return nil, root_error or "The bound Git worktree changed"
  end
  local place, place_error = storage.relocate(marker.key, path)
  if not place then
    return nil, place_error
  end
  if place == "copy" then
    return nil, "This note is a copy of another agent note; remove its task marker"
  end
  binding.note = path
  local existing = thread.get(marker.key)
  if existing then
    existing.binding.note = path
  end
  local selected, adapter_error = adapter, nil
  if not selected then
    selected, adapter_error = backends.open(backends.get(binding.backend))
  end
  if not selected then
    return nil, adapter_error
  end
  local label = backends.get(binding.backend).label
  local t, current = thread.ensure(marker.key, binding, selected, {
    backend = binding.backend,
    worktree = binding.worktree,
    note = path,
    heading = heading_text(buf, marker.heading),
  })
  if not t then
    return nil, refused(label, marker.key, current)
  end
  attach(buf, t)
  return true
end

function M.resume(buf, key)
  if not storage.valid_key(key) then
    return nil, "Invalid task marker"
  end
  local path, err = storage.note_path(buf)
  if not path then
    return nil, err
  end
  if attached[buf] then
    return attached[buf].key == key or nil, "The note's task marker does not match the thread"
  end
  local note = sections(buf)
  if #note.keys == 0 then
    return nil, "The note has no task marker to resume"
  end
  return open_existing(buf, path, note, nil, key)
end

local function marked_on_disk(path)
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok then
    return true
  end
  for _, line in ipairs(lines) do
    if line:match("^<!%-%- agent%-note:") then
      return true
    end
  end
  return false
end

function M.open(buf, adapter)
  if attached[buf] or opening[buf] then
    return
  end
  local path, err = storage.note_path(buf)
  if not path then
    return warn(err)
  end
  local note = sections(buf)
  if #note.keys > 0 then
    local ok, open_error = open_existing(buf, path, note, adapter)
    if not ok then
      warn(open_error)
    end
    return
  end
  local heading = heading_at(note, api.nvim_win_get_cursor(0)[1])
  if not heading or vim.bo[buf].modified then
    return warn("Save the scratch note and put the cursor under the task's H2")
  end
  local tick = api.nvim_buf_get_changedtick(buf)
  -- New notes have no key yet, so lock the note path itself while creating.
  local creating = "note-" .. vim.fn.sha256(path)
  local function unchanged()
    return api.nvim_buf_is_loaded(buf)
      and api.nvim_buf_get_changedtick(buf) == tick
      and storage.note_path(buf) == path
      and not marked_on_disk(path)
  end
  local function finish(message)
    opening[buf] = nil
    owner.release(creating)
    if message then
      warn(message)
    end
  end
  local function create(backend)
    if not backend then
      return finish()
    end
    local selected, adapter_error
    if adapter then
      selected = adapter
    else
      selected, adapter_error = backends.open(backend)
    end
    if not selected then
      return finish(adapter_error)
    end
    vim.ui.input({ prompt = "Git worktree root: ", completion = "dir" }, function(choice)
      if not choice or choice == "" or not unchanged() then
        return finish()
      end
      local root, worktree_error = storage.worktree(choice)
      if not root then
        return finish(worktree_error)
      end
      local claimed, current = owner.claim(creating)
      if not claimed then
        opening[buf] = nil
        return warn(
          type(current) == "string" and current or "This note is being bound in another Neovim"
        )
      end
      if not unchanged() then
        return finish("The note changed on disk; reload it before binding")
      end
      local key, key_error = storage.new_key()
      if not key then
        return finish("Cannot create agent task key: " .. tostring(key_error))
      end
      selected.create(root, function(create_error, binding)
        if create_error then
          return finish(create_error)
        end
        if not unchanged() then
          return finish("The note changed before its binding could be saved")
        end
        if not binding or binding.worktree ~= root or not backend.valid_id(binding.session_id) then
          return finish(backend.label .. " returned an invalid task binding")
        end
        binding.backend = backend.id
        binding.note = path
        local saved_binding, save_error = storage.write(key, binding)
        if not saved_binding then
          return finish("Cannot save agent binding: " .. tostring(save_error))
        end
        api.nvim_buf_set_lines(
          buf,
          heading.row,
          heading.row,
          false,
          { "<!-- agent-note: " .. key .. " -->" }
        )
        local saved, write_error = pcall(api.nvim_buf_call, buf, function()
          vim.cmd.update()
        end)
        if not saved or vim.bo[buf].modified then
          return finish(
            "Save the note before continuing: " .. tostring(write_error or "write did not complete")
          )
        end
        local t, held = thread.ensure(key, binding, selected, {
          backend = binding.backend,
          worktree = root,
          note = path,
          heading = heading_text(buf, heading),
        })
        finish()
        if not t then
          return warn(refused(backend.label, key, held))
        end
        attach(buf, t)
      end)
    end)
  end

  opening[buf] = true
  if adapter then
    return create(backends.get("opencode"))
  end
  local choices = backends.available()
  if #choices == 0 then
    opening[buf] = nil
    return warn("No agent backend is available on PATH")
  end
  if #choices == 1 then
    return create(choices[1])
  end
  vim.ui.select(choices, {
    prompt = "Agent backend",
    format_item = function(entry)
      return entry.label
    end,
  }, create)
end

return M
