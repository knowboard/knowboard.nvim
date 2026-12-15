return {
  cmd = { "knowboard-lsp" },
  filetypes = { "turtle", "jsonld", "yamlld", "markdown", "ntriples", "rdfxml", "toml", "sparql" },
  root_markers = { ".knowboard.toml" },
  init_options = {
    -- experimental = {
    --   sparqlUpdates = false,
    --   turtleEdits = false,
    --   iconInlayHints = false,
    -- },
  },
  capabilities = require("knowboard.interactive").capabilities,
}
