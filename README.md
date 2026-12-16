# maki-claude-oauth

Use a Claude Pro or Max subscription in [maki](https://github.com/tontinton/maki) over the Claude Code OAuth flow. The package adds a `claude` provider that logs in the same way Claude Code does. A subscription token is accepted when the system prompt opens with the Claude Code identity line as its own block, which maki sends as the provider's system prefix.

Pure Lua: no Claude Code CLI, no Python, Node or openssl.

## Requirements

- maki 0.7.0 or newer
- A Claude Pro or Max subscription
- Linux or macOS (`/dev/urandom` for the login's PKCE pair)

## Install

```
maki.pack.add({ "https://github.com/Ollie-Gutierrez/maki-claude-oauth" })
```

or clone and symlink it into `<maki-data>/site/pack/<group>/start/maki-claude-oauth/`. Then:

```
maki auth login claude
```

Login opens the browser. Approve the request, copy the code the page shows, and paste it into the terminal. maki stores the tokens with mode 0600 and the plugin refreshes them on its own. Pick a model with `/model` under the `claude/` prefix. Like Claude Code, a model with a 1M context window is offered only with it, for example `claude/claude-opus-5-5-1m`.

- `maki auth logout claude` removes the stored tokens.
- `/usage` shows the subscription's session and weekly windows, read the same way maki's own Anthropic provider reads them.

## Not included: the billing header

[pi-anthropic-auth](https://github.com/gotgenes/pi-anthropic-auth) also sends an `x-anthropic-billing-header` system block that is hashed from each request's first user message. Maki's provider API offers no way to change the body of an `anthropic` codec request, so a pure Lua plugin cannot add it. Reports differ on whether it is required: this plugin's Lua is [bzzimmy/maki-claude](https://github.com/bzzimmy/maki-claude), whose author verified plan usage without it. If a request fails with `You're out of extra usage.` or usage is not drawing on your plan, that header is the reason, and adding it needs a loopback proxy outside Lua.

## Permissions

`net` for the API, the model list and the token endpoint at `api.anthropic.com`, and `fs_read` for `/dev/urandom` at login.

## Development

The tests need a Lua 5.4 interpreter and stub maki:

```
lua tests/sha256_test.lua
lua tests/pkce_test.lua
lua tests/usage_test.lua
```

Not affiliated with or endorsed by Anthropic. Use it only with an account you are authorized to use.

## License

MIT. The Lua provider started from [bzzimmy/maki-claude](https://github.com/bzzimmy/maki-claude).
