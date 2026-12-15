# knowboard.nvim

Knowboard Neovim integration

# Prerequisites

Download and add `knowboard-lsp` to your `PATH` from [Knowboard releases](https://github.com/knowboard/knowboard/releases).

# Installation

## vim.pack

With Neovim 0.12+ you can use the built-in `vim.pack` to add Knowboard to your config:

```lua
vim.pack.add({ "https://github.com/knowboard/knowboard.nvim" })
require("knowboard").setup({
  -- "Experimental" features are disabled by default, but can be enabled:
  -- experimental = {
  --   sparqlUpdates = true,
  --   turtleEdits = true,
  --   iconInlayHints = true,
  -- },
})
```

## LazyVim

With [LazyVim](https://www.lazyvim.org), under your Neovim config add a [plugin file](https://www.lazyvim.org/configuration/plugins) (e.g. `lua/plugins/knowboard.lua`):

```lua
return {
  {
    "knowboard/knowboard.nvim",
    opts = {
      -- "Experimental" features are disabled by default, but can be enabled:
      -- experimental = {
      --   sparqlUpdates = true,
      --   turtleEdits = true,
      --   iconInlayHints = true,
      -- },
    },
  },
}
```
