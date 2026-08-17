-- Profile snacks explorer collapse freeze
-- Usage: nvim -S /Users/ibar/dotfiles/nvim/profile_explorer.lua .
-- Then reproduce the freeze (press h / Left in the explorer).
-- The profile auto-dumps after 8 seconds and quits Neovim.

vim.cmd([[
  profile start /tmp/nvim-explorer-profile.log
  profile func *
  profile file *
]])

-- Keep Neovim frozen for ~25 seconds so the profile captures it.
-- If the UI is completely locked, this timer may not fire; use macOS
-- `sample nvim 5 -f /tmp/nvim-sample.txt` in another terminal instead.
vim.defer_fn(function()
  vim.cmd('profile dump')
  vim.print('Profile dumped to /tmp/nvim-explorer-profile.log')
  vim.cmd('qa!')
end, 25000)
