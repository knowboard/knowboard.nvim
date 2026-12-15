local M = {}

--- @param opts? { experimental?: { sparqlUpdates?: boolean, turtleEdits?: boolean, iconInlayHints?: boolean } }
function M.setup(opts)
  -- Merged over the defaults in lsp/knowboard.lua.
  vim.lsp.config("knowboard", { init_options = { experimental = (opts or {}).experimental } })

  vim.filetype.add({
    extension = { jsonld = "jsonld", yamlld = "yamlld", rdf = "rdfxml" },
  })
  vim.treesitter.language.register("json", "jsonld")
  vim.treesitter.language.register("yaml", "yamlld")
  vim.treesitter.language.register("xml", "rdfxml")

  vim.lsp.enable("knowboard")
end

return M
