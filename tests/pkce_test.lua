-- Run with `lua tests/pkce_test.lua`. Challenges from Python's hashlib and
-- base64.urlsafe_b64encode.
bit32 = bit32
  or {
    band = function(a, b)
      return a & b & 0xFFFFFFFF
    end,
    bxor = function(a, b, c)
      return (a ~ b ~ (c or 0)) & 0xFFFFFFFF
    end,
    bnot = function(a)
      return ~a & 0xFFFFFFFF
    end,
    rshift = function(a, n)
      return (a >> n) & 0xFFFFFFFF
    end,
    rrotate = function(a, n)
      return ((a >> n) | (a << (32 - n))) & 0xFFFFFFFF
    end,
  }
package.path = "lua/?.lua;" .. package.path
local challenge = require("claude_oauth.pkce")

local vectors = {
  { "a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90", "eRdecOsiNodrDAA75YKUaQwONrRMCUeugPWZ6p0DmDM" },
  { "test", "n4bQgYhMfWWaL-qgxVrQFaO_TxsrC4Is0V1sFbDwCgg" },
  { "fbff0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f", "ny6_b_43lrs6bgjWe4cLGBMf1EDBRzFHKvj3TOKSqP8" },
  { "x", "LXEWQrcmsEQBYnyp-6wy9chTD7GQPMTbAiWHF5IaSIE" },
  { "00000000000000000000000000000000000000000000000000000000000000ff", "nzC2o2eFQsyPEgLuP3aj6avX3VdYyVQISGI0iZW9KXo" },
}
for _, case in ipairs(vectors) do
  assert(challenge(case[1]) == case[2], "challenge mismatch for " .. case[1])
end
print("ok " .. #vectors .. " pkce vectors")
