-- Project and worktree pickers that work without tmux: each project gets its own
-- tab with a tab-local cwd (:tcd), so pickers, LSP roots and lazygit follow it.
local M = {}

local function normalize(path)
  path = vim.fs.normalize(path)
  return (path:gsub("(.)/+$", "%1"))
end

--- Parse `sesh list -j` output into { name, path } entries, in sesh's order.
--- Entries that only start an ssh session are dropped: their path is not a project.
function M.parse_sesh(json)
  local ok, items = pcall(vim.json.decode, json)
  if not ok or type(items) ~= "table" then
    return {}
  end
  local seen, out = {}, {}
  for _, item in ipairs(items) do
    local cmd = item.StartupCommand or ""
    if type(item.Path) == "string" and item.Path ~= "" and not cmd:match("^ssh%s") then
      local path = normalize(item.Path)
      if not seen[path] then
        seen[path] = true
        table.insert(out, { name = item.Name or path, path = path })
      end
    end
  end
  return out
end

--- Parse `git worktree list --porcelain` into { name, path } entries.
--- Skips the bare root (bare-repo layouts) and prunable worktrees.
function M.parse_worktrees(porcelain)
  local out, cur = {}, nil
  local function flush()
    if cur and not cur.bare and not cur.prunable then
      local name = cur.branch or ("(detached) " .. vim.fs.basename(cur.path))
      table.insert(out, { name = name, path = cur.path })
    end
    cur = nil
  end
  for line in (porcelain .. "\n"):gmatch("([^\n]*)\n") do
    local path = line:match("^worktree (.+)$")
    if path then
      flush()
      cur = { path = normalize(path) }
    elseif cur then
      local branch = line:match("^branch refs/heads/(.+)$")
      if branch then
        cur.branch = branch
      elseif line == "bare" then
        cur.bare = true
      elseif line:match("^prunable") then
        cur.prunable = true
      end
    end
  end
  flush()
  return out
end

--- Return the tabpage whose tab-local cwd is `dir`, or nil.
function M.find_tab(dir)
  local want = normalize(vim.fn.resolve(dir))
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local cwd = vim.fn.getcwd(-1, vim.api.nvim_tabpage_get_number(tab))
    if normalize(vim.fn.resolve(cwd)) == want then
      return tab
    end
  end
  return nil
end

local function find_files(dir)
  vim.schedule(function()
    require("fzf-lua").files({ cwd = dir })
  end)
end

--- Jump to the tab already open on `dir`, or open a new tab there.
function M.open_in_tab(dir)
  local tab = M.find_tab(dir)
  if tab then
    vim.api.nvim_set_current_tabpage(tab)
    return
  end
  vim.cmd.tabnew()
  vim.cmd.tcd(vim.fn.fnameescape(dir))
  find_files(dir)
end

--- Point the current tab at `dir`.
function M.open_here(dir)
  vim.cmd.tcd(vim.fn.fnameescape(dir))
  find_files(dir)
end

local function sesh_connect(dir)
  if not vim.env.TMUX then
    vim.notify("Not inside tmux", vim.log.levels.WARN)
    return
  end
  vim.system({ "sesh", "connect", dir }, { text = true }, function(res)
    if res.code ~= 0 then
      vim.schedule(function()
        vim.notify("sesh connect failed: " .. (res.stderr or ""), vim.log.levels.ERROR)
      end)
    end
  end)
end

local function pick(entries, prompt)
  if #entries == 0 then
    vim.notify(prompt .. "nothing to pick", vim.log.levels.WARN)
    return
  end
  local lines = {}
  for _, e in ipairs(entries) do
    -- name, display path, hidden full path (field 3 feeds the preview and actions)
    -- sesh names zoxide entries by their path; don't print it twice
    local shown = vim.fn.fnamemodify(e.path, ":~")
    local name = e.name == shown and shown or e.name
    local hint = e.name == shown and "" or ("\27[90m" .. shown .. "\27[0m")
    table.insert(lines, ("%s\t%s\t%s"):format(name, hint, e.path))
  end
  local function path_of(selected)
    local line = selected and selected[1]
    return line and line:match("\t([^\t]+)$") or nil
  end
  local function act(fn)
    return function(selected)
      local dir = path_of(selected)
      if dir then
        fn(dir)
      end
    end
  end
  local header = "enter: tab   ctrl-s: this tab"
    .. (vim.env.TMUX and "   ctrl-t: tmux session" or "")
  require("fzf-lua").fzf_exec(lines, {
    prompt = prompt,
    fzf_opts = {
      ["--ansi"] = true,
      ["--delimiter"] = "\t",
      ["--with-nth"] = "1,2",
      ["--tabstop"] = "4",
      ["--no-sort"] = true,
      ["--header"] = header,
    },
    preview = "eza --all --git --icons --color=always {3}",
    -- names and paths are long; give the list more room than the default 40%
    winopts = { preview = { horizontal = "right:45%" } },
    actions = {
      ["enter"] = act(M.open_in_tab),
      ["ctrl-s"] = act(M.open_here),
      ["ctrl-t"] = act(sesh_connect),
    },
  })
end

--- Projects: sesh config entries and zoxide dirs, ranked like the tmux picker.
function M.projects()
  vim.system({ "sesh", "list", "-c", "-z", "-j" }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        vim.notify("sesh list failed: " .. (res.stderr or ""), vim.log.levels.ERROR)
        return
      end
      pick(M.parse_sesh(res.stdout or ""), "Projects> ")
    end)
  end)
end

--- Worktrees of the repo the current tab is in.
function M.worktrees()
  local cwd = vim.fn.getcwd()
  vim.system({ "git", "-C", cwd, "worktree", "list", "--porcelain" }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        vim.notify("Not in a git repo: " .. cwd, vim.log.levels.WARN)
        return
      end
      pick(M.parse_worktrees(res.stdout or ""), "Worktrees> ")
    end)
  end)
end

return M
