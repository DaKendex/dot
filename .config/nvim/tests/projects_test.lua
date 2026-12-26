-- Run: nvim --headless -u NONE --cmd "set rtp^=.config/nvim" -l .config/nvim/tests/projects_test.lua
local projects = require("user.projects")

local failures = 0
local function check(name, got, want)
  if not vim.deep_equal(got, want) then
    failures = failures + 1
    print(("FAIL %s\n  got:  %s\n  want: %s"):format(name, vim.inspect(got), vim.inspect(want)))
  else
    print("ok   " .. name)
  end
end

local home = vim.env.HOME

check(
  "parse_sesh keeps order, strips trailing slash, dedupes paths, drops ssh entries",
  projects.parse_sesh(vim.json.encode({
    { Src = "config", Name = "Job", Path = home .. "/repo/job/", StartupCommand = "" },
    { Src = "config", Name = "Dietpi", Path = home .. "/.ssh", StartupCommand = "ssh dietpi" },
    { Src = "zoxide", Name = "repo/dot", Path = home .. "/repo/dot", StartupCommand = "" },
    { Src = "zoxide", Name = "repo/job", Path = home .. "/repo/job", StartupCommand = "" },
  })),
  {
    { name = "Job", path = home .. "/repo/job" },
    { name = "repo/dot", path = home .. "/repo/dot" },
  }
)

check("parse_sesh tolerates bad json", projects.parse_sesh("not json"), {})

check(
  "parse_worktrees skips the bare root and prunable entries",
  projects.parse_worktrees(table.concat({
    "worktree /r/homelab",
    "bare",
    "",
    "worktree /r/homelab/main",
    "HEAD abc",
    "branch refs/heads/main",
    "",
    "worktree /r/homelab/feat",
    "HEAD def",
    "branch refs/heads/minor/feat-x",
    "",
    "worktree /r/homelab/old",
    "HEAD 123",
    "detached",
    "",
    "worktree /r/homelab/gone",
    "HEAD 456",
    "branch refs/heads/gone",
    "prunable gitdir file points to non-existent location",
    "",
  }, "\n")),
  {
    { name = "main", path = "/r/homelab/main" },
    { name = "minor/feat-x", path = "/r/homelab/feat" },
    { name = "(detached) old", path = "/r/homelab/old" },
  }
)

-- find_tab matches a tab by its local cwd
local tmp = vim.fn.resolve(vim.fn.tempname())
vim.fn.mkdir(tmp, "p")
check("find_tab returns nil when no tab has the dir", projects.find_tab(tmp), nil)
vim.cmd.tabnew()
vim.cmd.tcd(vim.fn.fnameescape(tmp))
local want = vim.api.nvim_get_current_tabpage()
vim.cmd.tabfirst()
check("find_tab finds the tab whose cwd is the dir", projects.find_tab(tmp .. "/"), want)

if failures > 0 then
  print(failures .. " failure(s)")
  vim.cmd.cquit()
end
print("all passed")
