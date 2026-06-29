# wezterm-deepseek

[English](./README.md) | [简体中文](./README_zh.md)

A small [WezTerm plugin](https://wezterm.org/config/plugins.html) that shows your DeepSeek account balance in the right status bar.

## Requirements

- WezTerm 20230320 or newer
- `curl` available on `PATH`
- A DeepSeek API key in `DEEPSEEK_API_KEY`

## Installation

```lua
local wezterm = require('wezterm')
local deepseek = wezterm.plugin.require('https://github.com/myrootwxs/wezterm-deepseek')

local config = wezterm.config_builder()

deepseek.apply_to_config(config, {
   cache_ttl = 60,
})

return config
```

Set the API key before starting WezTerm:

```powershell
# Windows PowerShell
[Environment]::SetEnvironmentVariable('DEEPSEEK_API_KEY', 'sk-xxx', 'User')
```

```sh
# macOS / Linux
export DEEPSEEK_API_KEY=sk-xxx
```

Restart WezTerm after changing the environment variable.

## Custom status bars

`apply_to_config()` owns the right status bar. If your configuration already handles `update-right-status`, compose the plugin output yourself:

```lua
deepseek.apply_to_config(config, { status = false })

wezterm.on('update-right-status', function(window, _pane)
   window:set_right_status(wezterm.format(deepseek.format({
      fg = '#89dceb',
      bg = 'rgba(0, 0, 0, 0.4)',
   })))
end)
```

The module also exposes `get_balance(opts)`, `get_status_text(opts)`, and `invalidate()`.

## Options

| Option | Default | Purpose |
| --- | --- | --- |
| `env` | `DEEPSEEK_API_KEY` | Environment variable containing the API key |
| `api_key` | — | API key value; using `env` is safer |
| `cache_ttl` | `60` | Cache successful and failed requests for this many seconds |
| `timeout` | `8` | `curl` timeout in seconds |
| `currency` | first returned currency | Preferred currency from `balance_infos` |
| `status` | `true` | Register the standalone right-status handler |
| `icon` | Nerd Font robot | Status icon |
| `fg` | `#89dceb` | Foreground color |
| `bg` | `rgba(0, 0, 0, 0.4)` | Background color |
| `show_disabled` | `true` | Append `(disabled)` when the account is unavailable |
| `show_error` | `true` | Display request errors in the status bar |
| `error_max_len` | `24` | Maximum displayed error length |

## Updating

WezTerm does not update plugins automatically. Run this in the debug overlay when needed:

```lua
wezterm.plugin.update_all()
```

## License

MIT
