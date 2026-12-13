-- Generates CompassHUD's rounded-corner textures (white, shape in the alpha channel, 32-bit TGA,
-- top-left origin, like Media/GlowCorner.tga). Usage: luajit make_rounded.lua <output folder>
-- Quarter pieces have the arc's centre at the image's bottom-right corner.
--   Ring<i>.tga  32x32  quarter ring, inner radius i/16 of the outer (Ring0 = filled quarter disc)
--   Halo<i>.tga  64x64  quarter halo: nothing inside i/16, full there, fading linearly to 0 at the edge
--   Inner<i>.tga 64x64  quarter of a glow inside a curve: full at the edge, fading linearly to 0 at i/16
--   InnerSquare.tga 64x64  the same for a square corner (the stronger of its two edges)
--   Disc.tga     64x64  a full disc (mask for the rounded background's corners)
--   Ramp.tga     64x64  full at the top, fading linearly to 0 at the bottom (the glow's and shadow's
--                       strips: the falloff from the texture, so their gradient can follow the edge fade)
local out = assert(arg[1], "output folder")
local STEPS = 16
local SS = 4 -- supersampling per axis

local function clamp(v) return v < 0 and 0 or (v > 1 and 1 or v) end

local function writeTGA(path, n, alphaAt)
    local bytes = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, n % 256, math.floor(n / 256), n % 256, math.floor(n / 256), 32, 40) }
    for y = 0, n - 1 do
        local row = {}
        for x = 0, n - 1 do
            local sum = 0
            for sy = 0, SS - 1 do
                for sx = 0, SS - 1 do
                    sum = sum + alphaAt((x + (sx + 0.5) / SS) / n, (y + (sy + 0.5) / SS) / n)
                end
            end
            local a = math.floor(clamp(sum / (SS * SS)) * 255 + 0.5)
            row[#row + 1] = string.char(255, 255, 255, a)
        end
        bytes[#bytes + 1] = table.concat(row)
    end
    local f = assert(io.open(path, "wb"))
    f:write(table.concat(bytes))
    f:close()
end

-- distance from the bottom-right corner, 1 = the image's size
local function dist(u, v) return math.sqrt((1 - u) ^ 2 + (1 - v) ^ 2) end

for i = 0, STEPS - 1 do
    local k = i / STEPS
    writeTGA(out .. "/Ring" .. i .. ".tga", 32, function(u, v)
        local d = dist(u, v)
        return (d <= 1 and d >= k) and 1 or 0
    end)
    writeTGA(out .. "/Inner" .. i .. ".tga", 64, function(u, v)
        local d = dist(u, v)
        if d < k or d > 1 then return 0 end
        return (d - k) / (1 - k)
    end)
    if i > 0 then
        writeTGA(out .. "/Halo" .. i .. ".tga", 64, function(u, v)
            local d = dist(u, v)
            if d < k or d > 1 then return 0 end
            return (1 - d) / (1 - k)
        end)
    end
end
-- a glow inside a square corner: full at both edges (top, left), fading inward like each edge's
-- strip, the stronger of the two where they meet (not both added up)
writeTGA(out .. "/InnerSquare.tga", 64, function(u, v)
    return 1 - math.min(u, v)
end)
writeTGA(out .. "/Disc.tga", 64, function(u, v)
    local d = math.sqrt((u - 0.5) ^ 2 + (v - 0.5) ^ 2)
    return d <= 0.5 and 1 or 0
end)
writeTGA(out .. "/Ramp.tga", 64, function(_, v)
    return 1 - v
end)
print("done")
