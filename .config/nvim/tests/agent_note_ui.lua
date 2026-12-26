local ok, ui = pcall(require, "user.agent_note")
assert(ok, "Agent note UI is unavailable: " .. tostring(ui))

local function write(path, lines)
  assert(vim.fn.writefile(lines, path) == 0)
end

local function edit(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  vim.bo.filetype = "markdown"
  return vim.api.nvim_get_current_buf()
end

local sends, creations, unsubscribes, replies, watches = {}, 0, 0, 0, 0
local finish_send
local mode = "idle"
local worktree = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))
local fake = {
  create = function(path, done)
    assert(path == worktree)
    creations = creations + 1
    done(nil, { session_id = "ses_fixture", worktree = path })
  end,
  snapshot = function(binding, done)
    assert(binding.session_id == "ses_fixture")
    done(nil, {
      status = mode,
      reply_text = "Reply",
      requests = mode == "waiting"
          and { { id = "permit", kind = "permission", detail = { action = "pwd", resources = {} } } }
        or {},
    })
  end,
  watch = function()
    watches = watches + 1
    return function()
      unsubscribes = unsubscribes + 1
    end
  end,
  send = function(_, text, done)
    sends[#sends + 1] = text
    finish_send = done
  end,
  reply = function()
    replies = replies + 1
  end,
}

local root = assert(vim.env.AGENT_NOTE_TEST_ROOT)
local storage = require("user.agent_note.binding")
local legacy = assert(storage.new_key())
assert(storage.write(legacy, { session_id = "ses_fixture", worktree = worktree }))
assert(storage.read(legacy).backend == "opencode", "Legacy binding must resolve to OpenCode")
local legacy_file = vim.fn.stdpath("state") .. "/agent-note/" .. legacy .. ".json"
assert(
  vim.json.decode(vim.fn.readfile(legacy_file)[1]).backend == nil,
  "Legacy binding was rewritten"
)
write(
  legacy_file,
  { vim.json.encode({ backend = "unknown", session_id = "ses_fixture", worktree = worktree }) }
)
assert(not storage.read(legacy), "Unknown backend must not fall back to OpenCode")
local note = root .. "/scratch.md"
write(note, {
  "## Task",
  "private prose",
  "@agent: hello",
  "continued",
  "",
  "## Another",
  "@agent: do not send",
})
local bufnr = edit(note)
vim.api.nvim_win_set_cursor(0, { 3, 0 })
vim.ui.input = function(_, callback)
  callback(worktree)
end
vim.api.nvim_set_option_value("hidden", true, {})
ui.open(bufnr, fake)

local function mapping(lhs)
  for _, map in ipairs(vim.api.nvim_buf_get_keymap(bufnr, "n")) do
    if map.desc == lhs then
      return map.callback
    end
  end
  error("Missing mapping: " .. lhs)
end

assert(creations == 1)
assert(#vim.api.nvim_buf_get_extmarks(bufnr, -1, 0, -1, {}) > 0)
local send = mapping("Send agent note prompt")
vim.api.nvim_win_set_cursor(0, { 8, 0 })
send()
assert(#sends == 0)
vim.api.nvim_win_set_cursor(0, { 4, 0 })
send()
send()
assert(vim.deep_equal(sends, { "hello\ncontinued" }), vim.inspect(sends))
mode = "waiting"
finish_send(nil)
vim.ui.select = function(_, _, callback)
  callback(nil)
end
mapping("Open agent note request")()
assert(replies == 0)
vim.api.nvim_buf_delete(bufnr, {})
assert(unsubscribes == 0, "Unloading the note must keep the thread observed")

bufnr = edit(note)
ui.open(bufnr, fake)
assert(creations == 1 and #sends == 1)
assert(watches == 1, "Reopening the note must reuse the thread, got " .. watches)
vim.cmd.split()
ui.open(bufnr, fake)
assert(watches == 1)
vim.cmd.close()
assert(mapping("Open agent note request"))
vim.api.nvim_buf_delete(bufnr, {})

local vault = root .. "/vault"
vim.fn.mkdir(vault, "p")
vim.g.agent_note_vault_roots = { vault }
write(vault .. "/private.md", { "## Private" })
assert(vim.uv.fs_symlink(vault .. "/private.md", root .. "/alias.md"))
ui.open(edit(root .. "/alias.md"), fake)
assert(creations == 1)

bufnr = edit(note)
mode = "idle"
ui.open(bufnr, fake)
write(vault .. "/renamed.md", { "## Private" })
vim.api.nvim_buf_set_name(bufnr, vault .. "/renamed.md")
vim.api.nvim_win_set_cursor(0, { 4, 0 })
mapping("Send agent note prompt")()
assert(#sends == 1, "A buffer renamed into the vault sent a prompt")
require("user.agent_note.thread").close_all()
assert(unsubscribes == 1, "Leaving Neovim must stop observing the thread")
print("Agent note editor checks passed")
