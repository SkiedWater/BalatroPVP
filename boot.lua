-- BalatroPvP bootstrap (appended to main.lua by lovely). Never let a mod error stop vanilla Balatro.
do
  local ok, err = pcall(function() require('balatro_pvp').init() end)
  if not ok then print('[BalatroPvP] failed to load: ' .. tostring(err)) end
end
