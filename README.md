# knowboard.nvim

Knowboard Neovim integration

# Prerequisites

Download and add `knowboard-lsp` to your `PATH` from [Knowboard releases](https://github.com/knowboard/knowboard/releases).

# Installation

## vim.pack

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
