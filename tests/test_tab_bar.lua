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

-- 드롭 위치: 미분류 a | 개인(펼침) b c | 업무(접힘)
local function center(i) return items[i].x + items[i].w / 2 end
local function drop(id, x)
  local t = TabBar.dropTarget(items, id, x)
  return t and ("%s:%s"):format(t.folder or "-", t.index or "end")
end
local function same(actual, expected) assert(actual == expected, ("expected %s, got %s"):format(expected, actual)) end
same(drop("a", center(5)), "f2:end")            -- 접힌 폴더 이름표
same(drop("a", center(2)), "f1:1")              -- 펼친 폴더 이름표
same(drop("a", center(3) - 3), "f1:1")          -- b 앞
same(drop("a", center(3) + 3), "f1:2")          -- b 뒤
same(drop("b", center(4) + 3), "f1:2")          -- 같은 폴더에서 c 뒤 (자신은 빼고 센다)
same(drop("c", center(3) - 3), "f1:1")
same(drop("b", center(1) + 3), "-:2")           -- 미분류로
same(drop("b", items[6].x + 60), "-:end")       -- 탭 바 빈 곳은 미분류
assert(drop("a", items[6].x + 60) == nil, "이미 미분류면 그대로")
assert(drop("b", center(3)) == nil, "제자리")
print("tab_bar ok")
