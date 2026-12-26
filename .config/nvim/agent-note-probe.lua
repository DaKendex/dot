-- Asks a Neovim, over its RPC socket, whether it owns an agent thread.
-- Usage: nvim --headless --clean -l agent-note-probe.lua <server> <key> <check|show>
local server, key, action = arg[1], arg[2], arg[3]
if not (server and key and key:match("^%x+$") and #key == 32) then
  os.exit(2)
end
local ok, chan = pcall(vim.fn.sockconnect, "pipe", server, { rpc = true })
if not ok or chan == 0 then
  os.exit(2)
end
local called, answer = pcall(
  vim.rpcrequest,
  chan,
  "nvim_exec_lua",
  "return require('user.agent_note.thread').probe(...)",
  { key, action == "show" and "show" or "check" }
)
if not called or type(answer) ~= "table" then
  os.exit(1)
end
io.stdout:write(vim.json.encode(answer))
os.exit(0)
