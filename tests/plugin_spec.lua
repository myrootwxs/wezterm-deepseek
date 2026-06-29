local calls = 0
local response = 'ok'
local handler = nil

local wezterm = {
   nerdfonts = {},
   json_parse = function(body)
      if body == 'ok' then
         return {
            is_available = true,
            balance_infos = {
               { currency = 'USD', total_balance = '1.00' },
               { currency = 'CNY', total_balance = '12.34', granted_balance = '2.34', topped_up_balance = '10.00' },
            },
         }
      end
      if body == 'api-error' then
         return { error = { message = 'invalid API key' } }
      end
      error('bad JSON')
   end,
   run_child_process = function(_args)
      calls = calls + 1
      return true, response, ''
   end,
   on = function(name, callback)
      assert(name == 'update-right-status')
      handler = callback
   end,
   format = function(items)
      local text = ''
      for _, item in ipairs(items) do
         text = text .. (item.Text or '')
      end
      return text
   end,
}

package.loaded.wezterm = wezterm
local plugin = dofile('plugin/init.lua')

local balance = assert(plugin.get_balance({ api_key = 'test', currency = 'CNY' }))
assert(balance.total == '12.34')
assert(balance.currency == 'CNY')
assert(calls == 1)

assert(plugin.get_balance({ api_key = 'test', currency = 'CNY' }))
assert(calls == 1, 'successful responses must be cached')

local text = plugin.get_status_text({ api_key = 'test', currency = 'CNY' })
assert(text == '¥12.34')

plugin.invalidate()
response = 'api-error'
local value, err = plugin.get_balance({ api_key = 'test' })
assert(value == nil and err == 'invalid API key')
assert(calls == 2)
plugin.get_balance({ api_key = 'test' })
assert(calls == 2, 'errors must be cached')

plugin.invalidate()
response = 'ok'
plugin.apply_to_config({}, { api_key = 'test', currency = 'CNY' })
assert(type(handler) == 'function')
local window = {
   window_id = function() return 1 end,
   set_right_status = function(self, status) self.status = status end,
}
handler(window, {})
assert(window.status == 'AI ¥12.34 ')

print('wezterm-deepseek tests passed')
