-- Run with `lua tests/usage_test.lua`. maki is stubbed, so this covers how the
-- plugin reads Anthropic's answers, not the requests themselves.
local root = (arg[0]:match("^(.*)/") or ".") .. "/.."
package.path = root .. "/lua/?.lua;" .. package.path
-- maki.NIL is a userdata: truthy, and not a table. A thread stands in for it.
local NIL = coroutine.create(function() end)
local last_request
local reply
local registered
local failure
local logged

maki = {
  base64 = {
    encode = function()
      return ""
    end,
  },
  fs = {
    read_bytes = function()
      return nil, "no randomness in tests"
    end,
  },
  json = {
    decode = function()
      return reply
    end,
    encode = function(value)
      return value
    end,
  },
  log = {
    error = function(message)
      logged = message
    end,
  },
  net = {
    request = function(url, opts)
      last_request = { url, opts }
      if failure then
        return nil, failure
      end
      return { status = 200, body = "" }
    end,
  },
  provider = {
    register = function(spec)
      registered = spec
    end,
    http_error = function(res)
      return res
    end,
    auth = {
      get = function()
        return nil
      end,
      set = function()
        return true
      end,
      clear = function()
        return true
      end,
    },
  },
}

dofile(root .. "/plugin/claude_oauth.lua")
local ctx = { slug = "claude", headers = { authorization = "Bearer t" } }

-- The window layout, the one maki's own Anthropic provider tests with.
reply = {
  five_hour = { utilization = 14, resets_at = "2026-02-06T22:00:00.123456+00:00" },
  seven_day = { utilization = 2.4, resets_at = "2026-02-09T00:00:00+00:00" },
  seven_day_opus = { utilization = 35.5, resets_at = NIL },
  seven_day_sonnet = NIL,
  extra_usage = { is_enabled = true, utilization = 1.55, used_credits = 3, currency = "USD", decimal_places = 2 },
  limits = NIL,
  spend = NIL,
}
local usage, err = registered.fetch_usage(ctx)
assert(usage, err)
assert(last_request[1] == "https://api.anthropic.com/api/oauth/usage")
assert(last_request[2].headers.authorization == "Bearer t")
local limits = usage.limits
assert(#limits == 4, "expected 4 limits, got " .. #limits)
assert(limits[1].label == "Current session" and limits[1].percentage == 14)
assert(limits[1].reset_at == 1770415200000, limits[1].reset_at)
assert(limits[2].percentage == 2 and limits[2].reset_at == 1770595200000)
assert(limits[3].label == "Current week (Opus)" and limits[3].percentage == 36 and limits[3].reset_at == nil)
local credits = usage.limits[4]
assert(credits.label == "Usage credits" and credits.percentage == 2 and credits.detail == "$0.03 spent", credits.detail)

-- The list layout, with spend meters.
reply = {
  limits = {
    { kind = "session", percent = 7.4, resets_at = "2026-02-06T22:00:00Z" },
    { kind = "weekly_scoped", percent = 51, scope = { model = { display_name = "Opus" } } },
    { kind = "weekly_all", percent = NIL, resets_at = NIL },
  },
  spend = { enabled = true, percent = 12, used = { amount_minor = 1250, exponent = 2, currency = NIL } },
  extra_usage = NIL,
}
usage, err = registered.fetch_usage(ctx)
assert(usage, err)
limits = usage.limits
assert(#limits == 3, "expected 3 limits, got " .. #limits)
assert(limits[1].label == "Current session" and limits[1].percentage == 7)
assert(limits[2].label == "Current week (Opus)" and limits[2].percentage == 51)
assert(limits[3].label == "Usage credits" and limits[3].percentage == 12 and limits[3].detail == "$12.50 spent")

-- A foreign currency on the older credits meter.
reply =
  { extra_usage = { is_enabled = true, utilization = 2, used_credits = 500, currency = "EUR", decimal_places = 2 } }
usage = registered.fetch_usage(ctx)
assert(usage.limits[1].detail == "5.00 EUR spent", usage.limits[1].detail)

-- No meter at all is an empty answer, not an error.
reply = {}
usage = registered.fetch_usage(ctx)
assert(usage and #usage.limits == 0)

-- The model list tolerates null capability objects.
reply = {
  data = {
    { id = "claude-a", max_input_tokens = 200000, max_tokens = 32000, capabilities = NIL },
    {
      id = "claude-b",
      max_input_tokens = 1000000,
      max_tokens = 64000,
      capabilities = { thinking = { supported = true } },
    },
    { id = "claude-c", capabilities = { thinking = { supported = NIL }, image_input = { supported = true } } },
  },
}
local rows, models_err = registered.list_models(ctx)
assert(rows, models_err)
assert(#rows == 3)
assert(rows[1].id == "claude-a" and rows[1].supports_thinking == false and rows[1].supports_vision == false)
assert(rows[2].id == "claude-b-1m" and rows[2].context_window == 1000000 and rows[2].supports_thinking == true)
assert(rows[3].context_window == nil and rows[3].supports_vision == true)

-- An API that cannot be reached fails as its URL and cause, which the log
-- carries under the plugin's name.
failure = "dns error: lookup api.anthropic.com failed"
usage, err = registered.fetch_usage(ctx)
assert(usage == nil and err ~= nil)
assert(err.status == 503, tostring(err.status))
assert(err.body == "https://api.anthropic.com/api/oauth/usage unreachable: " .. failure, err.body)
assert(logged == "claude: " .. err.body, logged)
failure = nil

-- RFC 3339 to epoch milliseconds, against known instants.
local epoch_ms = require("claude_oauth.rfc3339")
assert(epoch_ms("1970-01-01T00:00:00Z") == 0)
assert(epoch_ms("2000-03-01T00:00:00+00:00") == 951868800000, epoch_ms("2000-03-01T00:00:00+00:00"))
assert(epoch_ms("2026-02-09T00:00:00+00:00") == 1770595200000)
assert(epoch_ms("2026-02-09T01:30:00+01:30") == 1770595200000)
assert(epoch_ms("2026-02-09T00:00:00-05:00") == 1770613200000)
assert(epoch_ms(NIL) == nil and epoch_ms("yesterday") == nil)

print("ok usage, models and rfc3339")
