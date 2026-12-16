local sha256 = require("claude_oauth.sha256")

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

local function base64url(data)
  local out = {}
  for offset = 1, #data, 3 do
    local chunk = data:sub(offset, offset + 2)
    local a, b, c = chunk:byte(1, 3)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    for index = 1, #chunk + 1 do
      local value = math.floor(n / 64 ^ (4 - index)) % 64
      out[#out + 1] = ALPHABET:sub(value + 1, value + 1)
    end
  end
  return table.concat(out)
end

-- The S256 challenge for a PKCE verifier: unpadded base64url of its SHA-256.
return function(verifier)
  local digest = sha256(verifier):gsub("%x%x", function(pair)
    return string.char(tonumber(pair, 16))
  end)
  return base64url(digest)
end
