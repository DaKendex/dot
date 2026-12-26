-- Two real Neovims race to open the same note; only one may own the thread.
local root = assert(vim.env.AGENT_NOTE_TEST_ROOT)
local function race(note, hold)
  local log = root .. "/race-" .. vim.fn.fnamemodify(note, ":t") .. "-" .. hold .. ".log"
  local argv = {
    "nvim",
    "--headless",
    "-u",
    "NONE",
    "-i",
    "NONE",
    "-n",
    "--cmd",
    "set rtp^=.config/nvim",
    "-l",
    ".config/nvim/tests/fixtures/race_child.lua",
    note,
    log,
    tostring(hold),
  }
  local a, b = vim.system(argv), vim.system(argv)
  a:wait(20000)
  b:wait(20000)
  local lines = vim.fn.filereadable(log) == 1 and vim.fn.readfile(log) or {}
  local counts = {}
  for _, line in ipairs(lines) do
    local word = line:match("^%S+")
    counts[word] = (counts[word] or 0) + 1
  end
  return counts, lines
end

local fresh = root .. "/fresh.md"
vim.fn.writefile({ "## Task", "@agent: hi" }, fresh)
local counts, lines = race(fresh, 1500)
assert(counts.create == 1, "A new note was created twice: " .. vim.inspect(lines))
assert(counts.watch == 1 and (counts.notice or 0) >= 1, vim.inspect(lines))
local marked = vim.fn.readfile(fresh)
assert(#vim.tbl_filter(function(l)
  return l:match("^<!%-%- agent%-note:")
end, marked) == 1, vim.inspect(marked))

counts, lines = race(fresh, 0)
assert(not counts.create, "An existing note must not be created again: " .. vim.inspect(lines))
assert(counts.watch == 1, "Two Neovims observed one thread: " .. vim.inspect(lines))
assert((counts.notice or 0) >= 1, vim.inspect(lines))
print("Agent note race checks passed")
