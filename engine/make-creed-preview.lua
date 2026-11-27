-- Podglad drzewka Creed jako SVG - ta sama siatka i te same rozmiary wezlow,
-- co w kliencie (modules/game_creed), wiec widac uklad bez wchodzenia do gry.
-- Odpalac z katalogu serwera: lua make-creed-preview.lua
-- Wynik: /tmp/creed-marauder.svg

CREED = {trees = {}}
-- Domyslnie podglada to, co na serwerze; z argumentem - dowolny plik z drzewkiem,
-- zeby dalo sie obejrzec uklad przed wgraniem go do gry.
dofile(arg and arg[1] or 'data/lib/core/creed_marauder.lua')
local pool = arg and arg[3] or 'passive'
local tree = {}
for _, node in ipairs(CREED.trees[1]) do
  if node.kind == 'root' or (node.pool or 'passive') == pool then
    tree[#tree + 1] = node
  end
end

local GX, GY = 68, 62
local SIZE = {small = 32, notable = 48, gate = 58, root = 58}
-- Kolory jak w kliencie: chlodne = pula "passive", ciepłe = "talent".
local COLOR = {
  passive = {small = '#8792a3', notable = '#a2b4cc', root = '#c3d2e8', gate = '#e8c65a'},
  talent = {small = '#a3906f', notable = '#c4a878', root = '#c3d2e8', gate = '#e8c65a'},
}
local LINK = {passive = '#363b42', talent = '#403a31'}
local function colorOf(n) return COLOR[n.pool or "passive"][n.kind] end
local LABEL = {notable = true, gate = true}
local MARGIN = 120

local byId, minX, maxX, minY, maxY = {}, 0, 0, 0, 0
for _, n in ipairs(tree) do
  byId[n.id] = n
  minX, maxX = math.min(minX, n.x), math.max(maxX, n.x)
  minY, maxY = math.min(minY, n.y), math.max(maxY, n.y)
end

local W = (maxX - minX) * GX + 2 * MARGIN
local H = (maxY - minY) * GY + 2 * MARGIN
local function px(n) return (n.x - minX) * GX + MARGIN end
local function py(n) return (n.y - minY) * GY + MARGIN end

local out = {}
out[#out+1] = string.format(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %g %g" width="%g" height="%g">', W, H, W, H)
out[#out+1] = string.format('<rect width="%g" height="%g" fill="#10151e"/>', W, H)

for _, n in ipairs(tree) do
  for _, r in ipairs(n.requires or {}) do
    local f = byId[r]
    if f then
      if pool == 'passive' then
        out[#out+1] = string.format(
          '<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" stroke-width="2"/>',
          px(f), py(f), px(n), py(n), LINK[n.pool or 'passive'])
      else
        local first = byId[(n.requires or {})[1]]
        local second = byId[(n.requires or {})[2]]
        local horizontalFirst = first and second and first.x == second.x
        out[#out+1] = string.format(
          '<polyline points="%g,%g %g,%g %g,%g" fill="none" stroke="%s" stroke-width="2"/>',
          px(f), py(f), horizontalFirst and px(n) or px(f),
          horizontalFirst and py(f) or py(n), px(n), py(n), LINK[n.pool or 'passive'])
      end
    end
  end
end

for _, n in ipairs(tree) do
  local s = SIZE[n.kind]
  -- Ksztalt jak w kliencie: pula "passive" (korona) to kola, "talent" kwadraty.
  if n.pool ~= "talent" then
    out[#out+1] = string.format(
      '<circle cx="%g" cy="%g" r="%g" fill="#262626" stroke="%s" stroke-width="2"/>',
      px(n), py(n), s/2, colorOf(n))
  else
    out[#out+1] = string.format(
      '<rect x="%g" y="%g" width="%g" height="%g" rx="3" fill="#262626" stroke="%s" stroke-width="2"/>',
      px(n) - s/2, py(n) - s/2, s, s, colorOf(n))
  end
  if LABEL[n.kind] or n.kind == 'root' then
    out[#out+1] = string.format(
      '<text x="%g" y="%g" fill="#b0b0b0" font-family="Verdana,sans-serif" font-size="11" text-anchor="middle">%s</text>',
      px(n), py(n) + s/2 + 13, (n.name:gsub("'", "&#39;")))
  end
end

out[#out+1] = '</svg>'
local f = io.open(arg and arg[2] or '/tmp/creed-marauder.svg', 'w')
f:write(table.concat(out, '\n'))
f:close()
print(string.format('svg %gx%g, wezlow %g', W, H, #tree))
