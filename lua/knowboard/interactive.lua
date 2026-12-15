-- Client side of the LSP "interactive resolve" proposal (command layer).
-- Adapted from https://github.com/h9jiang/neovim/commit/238b1119a53a34e320a945133e22428fd6fe2515
-- Original file used under the Neovim Apache 2.0 license
-- https://github.com/neovim/neovim/blob/master/LICENSE.txt
-- Added: support for the "snacks.nvim" picker

local M = {}

M.capabilities = {
  experimental = {
    interactiveResolve = {
      inputTypes = { 'bool', 'enum', 'file', 'lazyEnum', 'number', 'string' },
    },
  },
}

local MAX_RETRIES = 5
local METHOD_NOT_FOUND = -32601

local function supported(client)
  local provider = vim.tbl_get(client.server_capabilities or {}, 'experimental', 'interactiveResolveProvider')
  return type(provider) == 'table' and vim.list_contains(provider.kinds or {}, 'command')
end

local function entry_label(e)
  if e.description and e.description ~= '' and e.description ~= e.value then
    return ('%s (%s)'):format(e.description, e.value)
  end
  return e.value
end

-- Called when a select/search is dismissed: abort if required, else use the default.
local function dismissed(field, text, on_done)
  if field.required then
    on_done(nil, ('Required field "%s" was left unselected'):format(text))
  else
    on_done(field.default)
  end
end

-- Free-text prompt. vim.NIL represents JSON null; Lua nil is reserved for cancellation.
local function input(field, prev, text, opts, on_done, convert)
  opts.default = tostring(prev ~= nil and prev or field.default or '')
  vim.ui.input(opts, function(value)
    if value == nil then
      on_done(nil) -- cancelled
    elseif value == '' then
      if field.required then
        on_done(nil, ('Required field "%s" was left blank'):format(text))
      else
        on_done(vim.NIL)
      end
    else
      convert(value, on_done)
    end
  end)
end

local function identity(v, done)
  done(v)
end

-- Live-filtering lazyEnum picker: re-queries the server on every keystroke.
-- Only used when snacks.nvim (LazyVim's default picker) is available.
local function snacks_lazy_enum(client, field, ftype, text, on_done)
  local answered = false
  local bufnr = vim.api.nvim_get_current_buf()
  Snacks.picker.pick({
    title = text,
    live = true,
    format = 'text',
    preview = 'none',
    layout = { preset = 'select' },
    finder = function(_, ctx)
      return function(cb)
        local entries
        local params = { source = ftype.source, config = ftype.config, query = ctx.filter.search }
        -- The finder runs in a fast-event context; LSP requests need the main loop.
        vim.schedule(function()
          client:request('interactive/listEnum', params, function(err, result)
            entries = not err and result or {}
            ctx.async:resume()
          end, bufnr)
        end)
        while not entries do
          ctx.async:suspend()
        end
        -- Emit from inside the finder coroutine; a stale response never reaches `cb`.
        for _, e in ipairs(entries) do
          cb({ text = entry_label(e), entry = e })
        end
      end
    end,
    confirm = function(picker, item)
      answered = true
      picker:close()
      if item then
        on_done(item.entry.value)
      else
        dismissed(field, text, on_done)
      end
    end,
    on_close = function()
      if not answered then
        dismissed(field, text, on_done)
      end
    end,
  })
end

-- Each prompt: (client, field, prev_answer, field_type, text, on_done)
local prompts = {
  string = function(_, field, prev, _, text, on_done)
    input(field, prev, text, { prompt = text .. ': ' }, on_done, identity)
  end,

  number = function(_, field, prev, _, text, on_done)
    input(field, prev, text, { prompt = text .. ': ' }, on_done, function(v, done)
      local n = tonumber(v)
      if n == nil then
        done(nil, ('Invalid number "%s" for field "%s"'):format(v, text))
      else
        done(n)
      end
    end)
  end,

  file = function(_, field, prev, _, text, on_done)
    if type(prev) == 'string' and vim.startswith(prev, 'file://') then
      prev = vim.uri_to_fname(prev)
    end
    local opts = { prompt = text .. ' (File path or URI): ', completion = 'file' }
    input(field, prev, text, opts, on_done, function(v, done)
      done(vim.startswith(v, 'file://') and v or vim.uri_from_fname(vim.fn.fnamemodify(v, ':p')))
    end)
  end,

  bool = function(_, field, _, _, text, on_done)
    vim.ui.select({ true, false }, {
      prompt = text,
      format_item = function(b)
        return b and 'Yes' or 'No'
      end,
    }, function(choice, idx)
      if idx then
        on_done(choice)
      else
        dismissed(field, text, on_done)
      end
    end)
  end,

  enum = function(_, field, _, ftype, text, on_done)
    vim.ui.select(ftype.entries or {}, { prompt = text, format_item = entry_label }, function(choice)
      if choice then
        on_done(choice.value)
      else
        dismissed(field, text, on_done)
      end
    end)
  end,

  lazyEnum = function(client, field, prev, ftype, text, on_done)
    if _G.Snacks and Snacks.picker then
      return snacks_lazy_enum(client, field, ftype, text, on_done)
    end
    -- Fallback: query-then-select with the built-in vim.ui prompts.
    local function search(initial)
      vim.cmd.redraw()
      local opts = { prompt = text .. ' (search query): ', default = initial or prev or field.default or '' }
      vim.ui.input(opts, function(query)
        if query == nil then
          return dismissed(field, text, on_done)
        end
        local params = { source = ftype.source, config = ftype.config, query = query }
        client:request('interactive/listEnum', params, function(err, result)
          if err or not (result and #result > 0) then
            local msg = err and ('Failed to list enum entries: ' .. tostring(err.message or err))
              or ('No results found for "%s"'):format(query)
            vim.notify(msg, vim.log.levels.WARN)
            return search(query)
          end
          local items = vim.list_extend({}, result)
          items[#items + 1] = { again = true }
          vim.ui.select(items, {
            prompt = text,
            kind = 'lsp_interactive_lazy_enum',
            format_item = function(e)
              return e.again and '<Search again...>' or entry_label(e)
            end,
          }, function(choice)
            if not choice then
              dismissed(field, text, on_done)
            elseif choice.again then
              search(query)
            else
              on_done(choice.value)
            end
          end)
        end)
      end)
    end
    search()
  end,
}

local function prompt_field(client, field, prev, callback)
  local ftype = field.type
  local kind = type(ftype) == 'table' and ftype.kind or 'unknown'
  local prompt = prompts[kind]
  local function on_done(answer, err)
    vim.cmd.redraw()
    if err then
      vim.notify('Interactive refactoring aborted: ' .. tostring(err), vim.log.levels.WARN)
    end
    callback(answer)
  end
  if not prompt then
    return on_done(nil, ('Unsupported form field kind "%s"'):format(tostring(kind)))
  end
  prompt(client, field, prev, ftype, field.description or '', on_done)
end

-- Prompts for every field sequentially; reuses earlier answers that have no server error.
local function collect_answers(client, fields, prev_answers, callback)
  local prev = {}
  for _, a in ipairs(prev_answers or {}) do
    prev[a.id] = a.value
  end
  local collected = {}
  local function step(i)
    local field = fields[i]
    if not field then
      return callback(collected)
    end
    local function accept(v)
      if v == nil then
        return callback(nil)
      end
      collected[#collected + 1] = { id = field.id, value = v }
      step(i + 1)
    end
    if prev[field.id] ~= nil and field.error == nil then
      return accept(prev[field.id])
    end
    prompt_field(client, field, prev[field.id], accept)
  end
  step(1)
end

-- Loops `command/resolve` until the server stops asking questions.
-- callback(command, arguments, formAnswers) is not called on error or cancel.
local function resolve(client, command, args, callback)
  local tries = 0
  local function attempt(cmd, cmd_args, answers)
    tries = tries + 1
    if tries > MAX_RETRIES then
      return vim.notify(('Max retries (%d) exceeded resolving command'):format(MAX_RETRIES), vim.log.levels.WARN)
    end
    client:request('command/resolve', { command = cmd, arguments = cmd_args, formAnswers = answers }, function(err, result)
      if err then
        if err.code == METHOD_NOT_FOUND then
          return callback(command, args)
        end
        return vim.notify('Failed to resolve command: ' .. tostring(err.message or err), vim.log.levels.WARN)
      end
      if not result then
        return vim.notify('command/resolve returned nil result', vim.log.levels.WARN)
      end
      if not result.formFields or #result.formFields == 0 then
        return callback(result.command, result.arguments, result.formAnswers)
      end
      for i, f in ipairs(result.formFields) do
        if f.error then
          vim.notify(('Question %d (%s): %s'):format(i, f.id, f.error), vim.log.levels.WARN)
        end
      end
      collect_answers(client, result.formFields, result.formAnswers, function(collected)
        if collected then
          attempt(result.command, result.arguments, collected)
        end
      end)
    end)
  end
  attempt(command, args)
end

--- `vim.lsp.commands[name]` handler: resolve the command interactively, then execute it.
--- @param cmd lsp.Command
--- @param ctx table
function M.handler(cmd, ctx)
  local client = assert(vim.lsp.get_client_by_id(ctx.client_id))
  local function execute(command, args, answers)
    -- Sent by hand: Client:exec_cmd would drop `formAnswers`.
    client:request('workspace/executeCommand', {
      command = command,
      arguments = args,
      formAnswers = answers,
    }, nil, ctx.bufnr)
  end
  if supported(client) then
    resolve(client, cmd.command, cmd.arguments, execute)
  else
    execute(cmd.command, cmd.arguments)
  end
end

return M
