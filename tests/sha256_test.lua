-- Run with `lua tests/sha256_test.lua`. Stock Lua 5.4
-- gets a bit32 shim; maki's Luau has the real one.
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
local sha256 = dofile((arg[0]:match("^(.*)/") or ".") .. "/../lua/claude_oauth/sha256.lua")

-- Digests from Python's hashlib, covering every padding boundary.
local vectors = {
  { 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" },
  { 3, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" },
  { 55, "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318" },
  { 56, "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a" },
  { 63, "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34" },
  { 64, "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb" },
  { 65, "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0" },
  { 128, "6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e" },
}
for _, case in ipairs(vectors) do
  local len, want = case[1], case[2]
  local data = len == 3 and "abc" or string.rep("a", len)
  assert(sha256(data) == want, "sha256 mismatch at length " .. len)
end
print("ok " .. #vectors .. " sha256 vectors")
