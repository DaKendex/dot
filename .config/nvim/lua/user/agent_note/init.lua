local storage = require("user.agent_note.binding")
local backends = require("user.agent_note.backends")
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

local function attach(buf, key, binding, adapter)
  if attached[buf] then
    return
  end
  local state =
    { buf = buf, key = key, text = "", backend_label = backends.get(binding.backend).label }
  attached[buf] = state
  local function alive()
    return attached[buf] == state and api.nvim_buf_is_loaded(buf)
  end
  local function refresh(done)
    adapter.snapshot(binding, function(err, snapshot)
      if not alive() then
        return
      end
      if err then
        state.snapshot = nil
        status(state, "disconnected")
        return warn(err)
      end
      state.snapshot = snapshot
      if
        state.message_id ~= snapshot.message_id
        or #snapshot.reply_text >= #state.text
        or snapshot.status ~= "running"
      then
        state.text, state.message_id = snapshot.reply_text, snapshot.message_id
      end
      status(state, snapshot.status)
      reply_view(state, state.text, false)
      if done then
        done(snapshot)
      end
    end)
  end
  local function connect()
    if state.unsubscribe then
      state.unsubscribe()
    end
    state.unsubscribe = adapter.watch(binding, function(event)
      if not alive() then
        return
      end
      if event.kind == "reconcile" then
        refresh()
      elseif event.kind == "delta" then
        if state.message_id ~= event.message_id then
          state.message_id, state.text = event.message_id, ""
        end
        state.text = state.text .. event.text
        reply_view(state, state.text, false)
      end
    end, function(err)
      if alive() then
        warn(err)
        vim.defer_fn(function()
          if alive() then
            connect()
            refresh()
          end
        end, 2000)
      end
    end)
  end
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
      state.text, state.message_id = "", nil
      reply_view(state, "", true)
      adapter.send(binding, prompt, function(send_error)
        if not alive() then
          return
        end
        state.sending = false
        if send_error then
          warn(send_error .. "; check the session before sending again")
        end
        refresh()
      end)
    end)
  end
  local function requests()
    refresh(function(snapshot)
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
          refresh(function(current)
            for _, pending in ipairs(current.requests) do
              if pending.id == req.id and pending.kind == req.kind then
                return adapter.reply(binding, pending, value, function(err)
                  if alive() then
                    if err then
                      warn(err)
                    end
                    refresh()
                  end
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
    reply_view(state, state.text, true)
  end, { buffer = buf, desc = "Show agent note reply" })
  api.nvim_create_autocmd("BufUnload", {
    buffer = buf,
    once = true,
    callback = function()
      attached[buf] = nil
      if state.unsubscribe then
        state.unsubscribe()
      end
      if state.reply_buf and api.nvim_buf_is_valid(state.reply_buf) then
        api.nvim_buf_delete(state.reply_buf, { force = true })
      end
    end,
  })
  status(state, "connecting")
  connect()
  refresh()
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
    local marker = note.keys[1]
    if #note.keys ~= 1 or not marker.heading or not marker.key then
      return warn("Expected one valid agent task marker under an H2")
    end
    local binding, read_error = storage.read(marker.key)
    if not binding then
      return warn(read_error)
    end
    local root, root_error = storage.worktree(binding.worktree)
    if root ~= binding.worktree then
      return warn(root_error or "The bound Git worktree changed")
    end
    local selected, adapter_error
    if adapter then
      selected = adapter
    else
      selected, adapter_error = backends.open(backends.get(binding.backend))
    end
    if not selected then
      return warn(adapter_error)
    end
    return attach(buf, marker.key, binding, selected)
  end
  local heading = heading_at(note, api.nvim_win_get_cursor(0)[1])
  if not heading or vim.bo[buf].modified then
    return warn("Save the scratch note and put the cursor under the task's H2")
  end
  local tick = api.nvim_buf_get_changedtick(buf)
  local function unchanged()
    return api.nvim_buf_is_loaded(buf)
      and api.nvim_buf_get_changedtick(buf) == tick
      and storage.note_path(buf) == path
  end
  local function create(backend)
    if not backend then
      opening[buf] = nil
      return
    end
    local selected, adapter_error
    if adapter then
      selected = adapter
    else
      selected, adapter_error = backends.open(backend)
    end
    if not selected then
      opening[buf] = nil
      return warn(adapter_error)
    end
    vim.ui.input({ prompt = "Git worktree root: ", completion = "dir" }, function(choice)
      if not choice or choice == "" or not unchanged() then
        opening[buf] = nil
        return
      end
      local root, worktree_error = storage.worktree(choice)
      if not root then
        opening[buf] = nil
        return warn(worktree_error)
      end
      local key, key_error = storage.new_key()
      if not key then
        opening[buf] = nil
        return warn("Cannot create agent task key: " .. tostring(key_error))
      end
      selected.create(root, function(create_error, binding)
        opening[buf] = nil
        if create_error then
          return warn(create_error)
        end
        if not unchanged() then
          return warn("The note changed before its binding could be saved")
        end
        if not binding or binding.worktree ~= root or not backend.valid_id(binding.session_id) then
          return warn(backend.label .. " returned an invalid task binding")
        end
        binding.backend = backend.id
        binding.note = path
        local saved_binding, save_error = storage.write(key, binding)
        if not saved_binding then
          return warn("Cannot save agent binding: " .. tostring(save_error))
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
          return warn(
            "Save the note before continuing: " .. tostring(write_error or "write did not complete")
          )
        end
        attach(buf, key, binding, selected)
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
