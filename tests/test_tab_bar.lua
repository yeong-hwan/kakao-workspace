-- 실행: lua tests/test_tab_bar.lua (레포 루트에서)
package.path = "./KakaoWorkspace.spoon/?.lua;" .. package.path
local TabBar = require("tab_bar")
local groups = {
  { rooms = { "a" } },
  { folder = { id = "f1", name = "개인", color = "blue" }, rooms = { "b", "c" } },
  { folder = { id = "f2", name = "업무", color = "orange" }, rooms = { "d" } },
}
local function labels(items)
  local t = {}
  for _, i in ipairs(items) do t[#t + 1] = i.label end
  return table.concat(t, "|")
end
local titles = { a = "A", b = "같은 이름", c = "같은 이름", d = "D 🏢" }

local function measure(_, text) return utf8.len(text) * 12 end
local items, ground = TabBar.layout(groups, "b", "f1", titles, 700, measure)
assert(labels(items) == "A|개인|같은 이름|같은 이름|업무 1|+", labels(items))
assert(items[3].active and not items[4].active, "동명 방은 ID로 구분")
assert(labels(TabBar.layout(groups, "a", nil, titles, 700, measure)) == "A|개인 2|업무 1|+")
for _, width in ipairs({ 300, 700, 1500 }) do
  local last = TabBar.layout(groups, "b", "f1", titles, width, measure)
  last = last[#last]
  assert(last.x + last.w <= width, "폭 초과: " .. width)
end
assert(ground.x < items[2].x and ground.x + ground.w > items[4].x + items[4].w, "바탕이 폴더의 탭을 모두 감쌈")
assert(ground.x + ground.w <= items[5].x, "바탕이 다음 폴더를 침범하지 않음")
print("tab_bar ok")
