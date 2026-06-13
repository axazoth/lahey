-- Lahey example Lua script (loaded via lua_load in lahey-extras.conf).
-- Conky convention: ${lua name args} calls conky_name(args).

-- A friendly banner: ${lua banner <text>}
function conky_banner(text)
    return "~ " .. (text or "lahey") .. " ~"
end

-- Day-of-week progress 0..100 (Mon morning ≈ 0, Sun night ≈ 100): ${lua_bar week}
function conky_week()
    local t = os.date("*t")
    local wday = (t.wday + 5) % 7          -- Mon=0 .. Sun=6
    local day_frac = (t.hour * 3600 + t.min * 60 + t.sec) / 86400
    return (wday + day_frac) / 7 * 100
end

-- Demonstrate args: ${lua repeat <n> <text>}
function conky_repeat(args)
    local n, text = args:match("^(%d+)%s+(.*)$")
    if not n then return args end
    return string.rep(text, tonumber(n))
end
