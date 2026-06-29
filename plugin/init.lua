local wezterm = require('wezterm')

---DeepSeek account balance plugin for WezTerm.
---@class DeepSeekPlugin
---@field apply_to_config fun(config: table, opts?: table)
---@field format fun(opts?: table): table
---@field get_balance fun(opts?: table): table|nil, string|nil
---@field get_status_text fun(opts?: table): string, table|nil, string|nil
---@field invalidate fun()
local M = {}

local API_URL = 'https://api.deepseek.com/user/balance'

local state = {
   value = nil,
   error = nil,
   fetched_at = 0,
   fetching = false,
   status_registered = false,
   last_status_by_window = {},
}

---@param opts table|nil
---@param key string
---@param default any
---@return any
local function option(opts, key, default)
   if opts and opts[key] ~= nil then
      return opts[key]
   end
   return default
end

---@param opts table
---@return string|nil
local function get_api_key(opts)
   local api_key = option(opts, 'api_key', nil)
   if api_key and api_key ~= '' then
      return api_key
   end
   return os.getenv(option(opts, 'env', 'DEEPSEEK_API_KEY'))
end

---@param body string
---@param opts table
---@return table|nil balance
---@return string|nil error
local function parse(body, opts)
   local ok, data = pcall(wezterm.json_parse, body)
   if not ok or type(data) ~= 'table' then
      return nil, 'invalid JSON response'
   end

   if type(data.error) == 'table' then
      return nil, data.error.message or data.error.type or 'DeepSeek API error'
   end

   local infos = data.balance_infos
   if type(infos) ~= 'table' or #infos == 0 then
      return nil, 'response has no balance_infos'
   end

   local preferred_currency = option(opts, 'currency', nil)
   local selected = nil
   for _, info in ipairs(infos) do
      if type(info) == 'table' then
         selected = selected or info
         if preferred_currency and info.currency == preferred_currency then
            selected = info
            break
         end
      end
   end

   if not selected then
      return nil, 'response has no valid balance info'
   end

   return {
      is_available = data.is_available == true,
      total = tostring(selected.total_balance or '?'),
      currency = tostring(selected.currency or ''),
      granted = tostring(selected.granted_balance or ''),
      topped_up = tostring(selected.topped_up_balance or ''),
   }
end

---@param opts table
---@return table|nil balance
---@return string|nil error
local function fetch(opts)
   local env = option(opts, 'env', 'DEEPSEEK_API_KEY')
   local api_key = get_api_key(opts)
   if not api_key or api_key == '' then
      return nil, env .. ' not set'
   end

   local args = {
      option(opts, 'curl_path', 'curl'),
      '-fsS',
      '--max-time', tostring(option(opts, 'timeout', 8)),
      '-H', 'Authorization: Bearer ' .. api_key,
      '-H', 'Accept: application/json',
      option(opts, 'api_url', API_URL),
   }

   local success, stdout, stderr = wezterm.run_child_process(args)
   if not success then
      return nil, (stderr and stderr ~= '') and stderr or 'curl failed'
   end
   return parse(stdout, opts)
end

---Return the DeepSeek balance, cached for `cache_ttl` seconds.
---@param opts table|nil
---@return table|nil balance
---@return string|nil error
function M.get_balance(opts)
   opts = opts or {}
   local now = os.time()
   local cache_ttl = math.max(0, tonumber(option(opts, 'cache_ttl', 60)) or 60)

   if state.fetched_at > 0 and (now - state.fetched_at) < cache_ttl then
      return state.value, state.error
   end
   if state.fetching then
      return state.value, state.error
   end

   state.fetching = true
   local ok, value, err = pcall(fetch, opts)
   state.fetching = false
   state.fetched_at = now

   if not ok then
      err = tostring(value)
      value = nil
   end

   state.value = value
   state.error = err
   return value, err
end

---@param value string
---@param max_len number
---@return string
local function truncate(value, max_len)
   if max_len <= 0 or #value <= max_len then
      return value
   end
   if max_len <= 3 then
      return value:sub(1, max_len)
   end
   return value:sub(1, max_len - 3) .. '...'
end

---Return the text used by status-bar integrations.
---@param opts table|nil
---@return string text
---@return table|nil balance
---@return string|nil error
function M.get_status_text(opts)
   opts = opts or {}
   local balance, err = M.get_balance(opts)
   local text = option(opts, 'empty_text', 'N/A')

   if balance then
      if balance.currency == 'CNY' then
         text = '¥' .. balance.total
      elseif balance.currency == '' then
         text = balance.total
      else
         text = balance.currency .. ' ' .. balance.total
      end

      if not balance.is_available and option(opts, 'show_disabled', true) then
         text = text .. ' (disabled)'
      end
   elseif err and option(opts, 'show_error', true) then
      text = truncate(err, tonumber(option(opts, 'error_max_len', 24)) or 24)
   end

   return text, balance, err
end

---Return `wezterm.format` items for a custom status bar.
---@param opts table|nil
---@return table
function M.format(opts)
   opts = opts or {}
   local nf = wezterm.nerdfonts or {}
   local icon = option(opts, 'icon', nf.md_robot or nf.md_robot_outline or 'AI')
   local text = M.get_status_text(opts)

   return {
      { Foreground = { Color = option(opts, 'fg', '#89dceb') } },
      { Background = { Color = option(opts, 'bg', 'rgba(0, 0, 0, 0.4)') } },
      { Attribute = { Intensity = option(opts, 'intensity', 'Bold') } },
      { Text = icon .. ' ' .. text .. ' ' },
   }
end

---@param window any
---@return any
local function window_key(window)
   local ok, id = pcall(function()
      return window:window_id()
   end)
   return (ok and id) or window
end

---Register a standalone right-status handler.
---When composing multiple status providers, set `status = false` and call `format()` yourself.
---@param _config table
---@param opts table|nil
function M.apply_to_config(_config, opts)
   opts = opts or {}
   if opts.status == false or state.status_registered then
      return
   end

   state.status_registered = true
   wezterm.on('update-right-status', function(window, _pane)
      local status = wezterm.format(M.format(opts))
      local key = window_key(window)
      if state.last_status_by_window[key] ~= status then
         state.last_status_by_window[key] = status
         window:set_right_status(status)
      end
   end)
end

---Clear the cached value and error.
function M.invalidate()
   state.value = nil
   state.error = nil
   state.fetched_at = 0
end

return M
