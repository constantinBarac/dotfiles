-- Profile snacks explorer collapse freeze
-- Usage: nvim -S /Users/ibar/dotfiles/nvim/profile_explorer.lua .
-- Then reproduce the freeze (press h / Left in the explorer).
-- The profile auto-dumps after 8 seconds and quits Neovim.

vim.cmd([[
  profile start /tmp/nvim-explorer-profile.log
  profile func *
  profile file *
]])

vim.defer_fn(function()
  vim.cmd('profile dump')
  vim.print('Profile dumped to /tmp/nvim-explorer-profile.log')
  vim.cmd('qa!')
end, 8000)
