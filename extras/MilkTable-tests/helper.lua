-- Shared by the MilkTable tests.
-- Load(dir, name, env): loads the addon's TOC files into a fresh copy of the
-- game (its own globals), so several players can run side by side.
H = {}
local out = function(s) io.stdout:write(s .. "\n") end
H.fails = 0
function check(c, w) if c then out("ok:   " .. w) else H.fails = H.fails + 1; out("FAIL: " .. w) end end
function H.Finish()
  check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
  out(H.fails == 0 and "ALL GOOD" or (H.fails .. " FAILED"))
  os.exit(H.fails == 0 and 0 or 1)
end
function H.Files(dir)
  local files = {}
  for line in io.lines(dir .. "/MilkTable.toc") do
    line = line:gsub("\r", "")
    if not line:match("^##") and line:match("%S") then files[#files + 1] = line:gsub("\\", "/") end
  end
  return files
end
function H.Load(dir, env)
  env = env or _G
  local ns = {}
  for _, f in ipairs(H.Files(dir)) do
    local chunk, e = loadfile(dir .. "/" .. f)
    if not chunk then ERRORS[#ERRORS + 1] = e else
      setfenv(chunk, env)
      local ok, err = pcall(chunk, "MilkTable", ns)
      if not ok then ERRORS[#ERRORS + 1] = f .. ": " .. tostring(err) end
    end
  end
  return env.MilkTable
end
-- Plays moves; returns false and the move if one is refused.
function H.Play(G, s, moves)
  for _, m in ipairs(moves) do
    local seat = G.Turn(s)
    if not G.Legal(s, seat, m) then return false, m end
    G.Apply(s, seat, m)
  end
  return true
end
-- Computer against computer until the end (or a cap). Returns moves made.
function H.AutoPlay(G, s, cap)
  local n = 0
  while not G.Result(s) and n < (cap or 2000) do
    local seat = G.Turn(s)
    local m = G.AI(s, seat)
    if not G.Legal(s, seat, m) then return n, "computer chose a refused move: " .. tostring(m) end
    G.Apply(s, seat, m); n = n + 1
  end
  return n
end
