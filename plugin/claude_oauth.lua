-- Claude subscription (Pro or Max) for maki, over the Claude Code OAuth flow.
-- The subscription token is accepted only when the system prompt opens with
-- the Claude Code identity line as its own block, which is the system prefix.

local epoch_ms = require("claude_oauth.rfc3339")
local pkce_challenge = require("claude_oauth.pkce")

local SLUG = "claude"
local DISPLAY_NAME = "Claude subscription"
local IDENTITY = "You are Claude Code, Anthropic's official CLI for Claude."
local CLIENT_ID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
local AUTHORIZE_URL = "https://claude.ai/oauth/authorize"
local API_URL = "https://api.anthropic.com"
-- The provider origin, the one host net_hosts admits. maki.net sends a browser
-- user agent to the base_url a plugin declares, and the token endpoint takes it.
local TOKEN_URL = API_URL .. "/v1/oauth/token"
local MODELS_URL = API_URL .. "/v1/models?limit=1000"
local USAGE_URL = API_URL .. "/api/oauth/usage"
local API_VERSION = "2023-06-01"
local REDIRECT_URI = "https://platform.claude.com/oauth/code/callback"
local SCOPES =
  "org:create_api_key user:profile user:inference user:sessions:claude_code user:mcp_servers user:file_upload"
local LONG_CONTEXT = 1000000
local LONG_CONTEXT_SUFFIX = "-1m"
local REFRESH_MARGIN_S = 300
local NOT_LOGGED_IN = "not logged in to Claude: run `maki auth login claude`"
-- maki replaces the message of a 401 with its own generic login hint.
local NEEDS_LOGIN = 403
local UNREACHABLE = 503

-- A deliberate failure reaches the user as its message alone, where a raised
-- error would read as a broken hook with a stack trace.
local function fail(status, message)
  return nil, maki.provider.http_error({ status = status, body = message })
end

local function request(url, opts)
  local res, err = maki.net.request(url, opts)
  if not res then
    -- Named as this plugin's, whatever maki asked for: a token, the model
    -- list, usage or a chat request.
    local message = url .. " unreachable: " .. tostring(err)
    maki.log.error(SLUG .. ": " .. message)
    return fail(UNREACHABLE, message)
  end
  if res.status < 200 or res.status >= 300 then
    return nil, maki.provider.http_error(res)
  end
  return maki.json.decode(res.body)
end

local function api_headers(ctx)
  local headers = { ["anthropic-version"] = API_VERSION }
  for name, value in pairs(ctx.headers) do
    headers[name] = value
  end
  return headers
end

local function urlencode(value)
  return (value:gsub("[^%w%-_%.~]", function(c)
    return ("%%%02X"):format(c:byte())
  end))
end

-- JSON null arrives as maki.NIL, which is truthy, so a missing list is told
-- apart by its type.
local function list(value)
  return type(value) == "table" and value or {}
end

local function round(value)
  return math.floor(value + 0.5)
end

-- A JSON string or number that may be absent or null.
local function value_of(value)
  return (type(value) == "string" or type(value) == "number") and value or nil
end

-- Returns a random verifier and its S256 challenge.
local function pkce()
  local bytes, err = maki.fs.read_bytes("/dev/urandom", { len = 32 })
  if not bytes then
    return nil, "cannot read /dev/urandom: " .. tostring(err)
  end
  local verifier = buffer.tostring(bytes):gsub(".", function(c)
    return ("%02x"):format(c:byte())
  end)
  return verifier, pkce_challenge(verifier)
end

-- Posts to the token endpoint and stores what it grants.
local function grant(slug, body, previous)
  local data, err = request(TOKEN_URL, {
    method = "POST",
    headers = { ["content-type"] = "application/json", accept = "application/json" },
    body = maki.json.encode(body),
  })
  if not data then
    return nil, err
  end
  local refresh = type(data) == "table" and (data.refresh_token or (previous and previous.refresh))
  if not refresh or type(data.access_token) ~= "string" or type(data.expires_in) ~= "number" then
    return fail(UNREACHABLE, "token response is missing access_token, refresh_token or expires_in")
  end
  local creds = { access = data.access_token, refresh = refresh, expires = os.time() + math.floor(data.expires_in) }
  local ok, set_err = maki.provider.auth.set(slug, creds)
  if not ok then
    error("cannot store the Claude tokens: " .. tostring(set_err))
  end
  return creds
end

-- Accepts the `code#state` the callback page shows, or the redirect URL.
local function parse_code(input)
  local code = input:match("code=([^&#%s]+)") or input:match("^%s*([^#%s]+)")
  local state = input:match("state=([^&#%s]+)") or input:match("#(%S+)")
  return code, state
end

local function auth(ctx, purpose)
  local creds = maki.provider.auth.get(ctx.slug)
  if not creds then
    return fail(NEEDS_LOGIN, NOT_LOGGED_IN)
  end
  if purpose == "refresh" or (purpose == "resolve" and creds.expires <= os.time() + REFRESH_MARGIN_S) then
    local err
    creds, err =
      grant(ctx.slug, { grant_type = "refresh_token", client_id = CLIENT_ID, refresh_token = creds.refresh }, creds)
    if not creds then
      return nil, err
    end
  end
  return { headers = { authorization = "Bearer " .. creds.access } }
end

-- The models the subscription serves. Like Claude Code, a model with a 1M
-- window is offered only with it, under the `-1m` id that makes maki ask for
-- the long context.
local function list_models(ctx)
  local data, err = request(MODELS_URL, { headers = api_headers(ctx) })
  if not data then
    return nil, err
  end
  local rows = {}
  for _, model in ipairs(list(data.data)) do
    local window = model.max_input_tokens or 0
    local long = window >= LONG_CONTEXT
    local capabilities = list(model.capabilities)
    table.insert(rows, {
      id = long and (model.id .. LONG_CONTEXT_SUFFIX) or model.id,
      context_window = long and LONG_CONTEXT or (window > 0 and window or nil),
      max_output_tokens = model.max_tokens,
      supports_thinking = list(capabilities.thinking).supported == true,
      supports_vision = list(capabilities.image_input).supported == true,
    })
  end
  return rows
end

local function usage_window(label, window)
  if type(window) ~= "table" or type(window.utilization) ~= "number" then
    return nil
  end
  return { label = label, percentage = round(window.utilization), reset_at = epoch_ms(window.resets_at) }
end

local function usage_limit(limit)
  local model = list(list(limit.scope).model).display_name
  local labels =
    { session = "Current session", weekly_all = "Current week (all models)", weekly_scoped = "Current week" }
  local label = labels[limit.kind] or limit.kind
  return {
    label = limit.kind == "weekly_scoped" and model and (label .. " (" .. model .. ")") or label,
    percentage = round(limit.percent),
    reset_at = epoch_ms(limit.resets_at),
  }
end

local function spent(minor, exponent, currency)
  local code = value_of(currency)
  local amount = ("%.2f"):format(minor / 10 ^ (exponent or 2))
  if code == nil or code == "USD" then
    return "$" .. amount .. " spent"
  end
  return amount .. " " .. code .. " spent"
end

-- The subscription's rolling windows, as maki's own Anthropic provider reads them.
local function fetch_usage(ctx)
  local data, err = request(USAGE_URL, { headers = api_headers(ctx) })
  if not data then
    return nil, err
  end
  local limits = {}
  for _, limit in ipairs(list(data.limits)) do
    if type(limit.percent) == "number" then
      table.insert(limits, usage_limit(limit))
    end
  end
  if #limits == 0 then
    local windows = {
      { "Current session", data.five_hour },
      { "Current week (all models)", data.seven_day },
      { "Current week (Sonnet)", data.seven_day_sonnet },
      { "Current week (Opus)", data.seven_day_opus },
    }
    for _, window in ipairs(windows) do
      local limit = usage_window(window[1], window[2])
      if limit then
        table.insert(limits, limit)
      end
    end
  end
  local spend, extra = data.spend, data.extra_usage
  local credits = { label = "Usage credits" }
  if type(spend) == "table" and spend.enabled then
    credits.percentage = round(value_of(spend.percent) or 0)
    if type(spend.used) == "table" then
      credits.detail = spent(spend.used.amount_minor, spend.used.exponent, spend.used.currency)
    end
  elseif type(extra) == "table" and extra.is_enabled and type(extra.utilization) == "number" then
    credits.percentage = round(extra.utilization)
    if type(extra.used_credits) == "number" then
      credits.detail = spent(extra.used_credits, extra.decimal_places, extra.currency)
    end
  else
    credits = nil
  end
  if credits then
    table.insert(limits, credits)
  end
  return { limits = limits }
end

local function login(ctx)
  local verifier, challenge = pkce()
  if not verifier then
    ctx.print(challenge)
    return
  end
  -- The authorize page accepts the verifier as state, which is what pi sends.
  local query = {
    "code=true",
    "client_id=" .. CLIENT_ID,
    "response_type=code",
    "redirect_uri=" .. urlencode(REDIRECT_URI),
    "scope=" .. urlencode(SCOPES),
    "code_challenge=" .. challenge,
    "code_challenge_method=S256",
    "state=" .. verifier,
  }
  local url = AUTHORIZE_URL .. "?" .. table.concat(query, "&")
  ctx.print("Log in to Claude in your browser:\n\n  " .. url .. "\n")
  ctx.open_url(url)
  local code, state = parse_code(ctx.prompt({ label = "Paste the code shown after you approve: " }) or "")
  if not code then
    ctx.print("No code entered, nothing was stored.")
    return
  end
  if state and state ~= verifier then
    ctx.print("OAuth state mismatch, start the login again.")
    return
  end
  local creds, err = grant(ctx.slug, {
    grant_type = "authorization_code",
    client_id = CLIENT_ID,
    code = code,
    state = verifier,
    redirect_uri = REDIRECT_URI,
    code_verifier = verifier,
  })
  if not creds then
    return nil, err
  end
  ctx.print("Logged in. Pick a model with /model.")
end

local function logout(ctx)
  maki.provider.auth.clear(ctx.slug)
  ctx.print("Claude tokens removed")
end

maki.provider.register({
  slug = SLUG,
  display_name = DISPLAY_NAME,
  codec = "anthropic",
  base_url = API_URL,
  system_prefix = IDENTITY,
  auth = auth,
  list_models = list_models,
  fetch_usage = fetch_usage,
  login = login,
  logout = logout,
})
