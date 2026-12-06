-- Loads the addon's files in TOC order against a stub WoW API: catches load-time
-- errors (nil calls, order mistakes). Run: luajit tools/loadtest.lua (from repo root)
local stub
local mt = {}
mt.__index = function() return stub end
mt.__call = function() return stub end
mt.__concat = function() return "stub" end
stub = setmetatable({}, mt)
setmetatable(_G, { __index = function(_, k) return stub end })
string.match = string.match
local ns = {}
local toc = io.open("DaylightPad.toc"):read("*a")
local ok_all = true
for file in toc:gmatch("([%w_]+%.lua)") do
    local chunk, err = loadfile(file)
    if not chunk then print("PARSE " .. err) ok_all = false
    else
        local ok, e = pcall(chunk, "DaylightPad", ns)
        if not ok then print("LOAD " .. file .. ": " .. tostring(e)) ok_all = false end
    end
end
print(ok_all and "load ok" or "load FAILED")
