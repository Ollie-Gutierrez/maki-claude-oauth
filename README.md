# maki-claude-oauth

[![CI](https://github.com/Ollie-Gutierrez/maki-claude-oauth/actions/workflows/ci.yml/badge.svg)](https://github.com/Ollie-Gutierrez/maki-claude-oauth/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![maki >= 0.7.0](https://img.shields.io/badge/maki-%3E%3D%200.7.0-6366F1)](https://github.com/tontinton/maki)
[![Pure Lua](https://img.shields.io/badge/Lua-pure-2C2D72)](https://www.lua.org/)

Use a Claude Pro or Max subscription directly in [maki](https://github.com/tontinton/maki) over the Claude Code OAuth flow—pure Lua, with no Claude Code CLI, Python, Node.js, or `openssl` required.

## Requirements

- maki `0.7.0` or newer
- A Claude Pro or Max subscription
- Linux or macOS (`/dev/urandom` is read for the PKCE verifier during login)

## Install

Add the plugin to `~/.config/maki/init.lua`:

```lua
maki.pack.add({
  { src = "https://github.com/Ollie-Gutierrez/maki-claude-oauth", version = "master" },
})
```

Or install manually by cloning or symlinking into `<maki-data>/site/pack/<group>/start/maki-claude-oauth/` (typically `~/.local/share/maki/site/pack/<group>/start/maki-claude-oauth/`).

## Usage

1. Authenticate from your terminal:

   ```sh
   maki auth login claude
   ```

   Your browser opens the Claude authorization page. Approve access, copy the `code#state` value shown on the callback page, and paste it into the terminal prompt.

2. Select a model inside maki with `/model` under the `claude/` prefix (for example `claude/claude-sonnet-4-6` or `claude/claude-opus-4-6-1m`). Models with a 1M context window are exposed with the `-1m` suffix so maki enables the long-context header.

3. Check your subscription's rolling session and weekly limits anytime with `/usage`.

4. To remove stored credentials:

   ```sh
   maki auth logout claude
   ```

## How it works

- **OAuth & token refresh**: Generates a 256-bit random verifier from `/dev/urandom`, computes its SHA-256 S256 PKCE challenge in pure Lua (`lua/claude_oauth/`), and exchanges the authorization code at `api.anthropic.com/v1/oauth/token`. Maki stores tokens with mode `0600`, and the plugin refreshes expired tokens automatically.
- **Request framing**: Registers the `claude` provider using maki's native `anthropic` codec with `system_prefix = "You are Claude Code, Anthropic's official CLI for Claude."`, which Anthropic requires as the opening system block for subscription OAuth tokens.
- **Usage telemetry**: Queries `/api/oauth/usage` and maps session, weekly, model-scoped, and credit meters into maki's `/usage` format.

### Note on the billing header

[pi-anthropic-auth](https://github.com/gotgenes/pi-anthropic-auth) also prepends a per-request `x-anthropic-billing-header` system block derived from the first user message. Maki's provider API does not expose a body-rewriting hook for the `anthropic` codec, so a pure-Lua plugin omits that header (following [bzzimmy/maki-claude](https://github.com/bzzimmy/maki-claude)).

## Permissions

Declared in `plugin.toml`:

- `net` (`net_hosts = ["api.anthropic.com"]`): OAuth token exchange/refresh, `/v1/models`, `/api/oauth/usage`, and `/v1/messages`.
- `fs_read`: reads 32 bytes from `/dev/urandom` during `maki auth login claude`.

## Development

Enter the Nix dev shell (provides Lua 5.4, `stylua`, `luacheck`, `actionlint`, and `nixfmt`):

```sh
nix develop
lua tests/sha256_test.lua
lua tests/pkce_test.lua
lua tests/usage_test.lua
stylua --check plugin/ lua/ tests/
luacheck plugin/ lua/ tests/
```

## Credits

Most of this provider is [bzzimmy/maki-claude](https://github.com/bzzimmy/maki-claude): of the 271 non-blank lines in `plugin/claude_oauth.lua`, 137 are that project's code verbatim, covering the OAuth and token refresh flow, the model list, and the login/logout hooks. This package adds the pure-Lua PKCE (the `lua/claude_oauth/sha256.lua` and `pkce.lua` modules, replacing the original's `openssl` call), the `/api/oauth/usage` support behind `/usage`, and packaging, tests, and CI.

## Disclaimer

Not affiliated with or endorsed by Anthropic. Use only with an account you are authorized to use.

## License

[MIT](LICENSE), with copyright shared between Ollie-Gutierrez and Ben Zimmermann in recognition of the above.

