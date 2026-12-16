std = "lua54"
read_globals = { "maki", "buffer" }
globals = { "bit32" }

-- Tests stub the maki global.
files["tests"] = { globals = { "bit32", "maki", "registered", "state" } }
