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

local items, grounds = TabBar.layout(groups, "b", "f1", titles, { d = true }, 700)
assert(labels(items) == "A|개인|같은 이름|같은 이름|업무|D 🏢|+|☀ 라이트 모드", labels(items))
assert(items[3].active and not items[4].active, "동명 방은 ID로 구분")
assert(items[6].unread and not items[1].unread and not items[5].unread, "펼친 폴더는 방에만 불을 켬")
for i = 2, #items do assert(items[i].y >= items[i - 1].y + items[i - 1].h, "겹치지 않음") end
assert(#grounds == 2)
assert(grounds[1].y < items[2].y and grounds[1].y + grounds[1].h > items[4].y + items[4].h, "바탕이 폴더의 탭을 모두 감쌈")
assert(grounds[1].y + grounds[1].h <= grounds[2].y, "바탕이 다음 폴더를 침범하지 않음")

-- 높이가 모자라면 활성 폴더만 펼치고, 접힌 폴더에 불을 켠다.
local small = TabBar.layout(groups, "b", "f1", titles, { d = true }, 190)
assert(labels(small) == "A|개인|같은 이름|같은 이름|업무 1|+|☀ 라이트 모드", labels(small))
assert(small[5].unread, "접힌 폴더 안의 안 읽음")
for _, height in ipairs({ 160, 190, 700 }) do
  local last = TabBar.layout(groups, "b", "f1", titles, {}, height)
  assert(last[#last - 1].y + last[#last - 1].h <= last[#last].y, "모드 전환과 겹침: " .. height)
  last = last[#last]
  assert(last.y + last.h <= height, "높이 초과: " .. height)
end

-- 드롭 위치
local function drop(list, id, y)
  local t = TabBar.dropTarget(list, id, y)
  return t and ("%s:%s"):format(t.folder or "-", t.index or "end")
end
local function center(list, i) return list[i].y + list[i].h / 2 end
local function same(actual, expected) assert(actual == expected, ("expected %s, got %s"):format(expected, actual)) end
same(drop(small, "a", center(small, 5)), "f2:end")     -- 접힌 폴더 이름표
same(drop(items, "a", center(items, 2)), "f1:1")       -- 펼친 폴더 이름표
same(drop(items, "a", center(items, 3) - 3), "f1:1")   -- b 앞
same(drop(items, "a", center(items, 3) + 3), "f1:2")   -- b 뒤
same(drop(items, "a", center(items, 6) + 3), "f2:2")   -- 활성이 아닌 폴더 안
same(drop(items, "b", center(items, 4) + 3), "f1:2")   -- 같은 폴더에서 c 뒤 (자신은 빼고 센다)
same(drop(items, "c", center(items, 3) - 3), "f1:1")
same(drop(items, "b", center(items, 1) + 3), "-:2")    -- 미분류로
same(drop(items, "b", items[7].y + 60), "-:end")       -- 아래 빈 곳은 미분류
assert(drop(items, "a", items[7].y + 60) == nil, "이미 미분류면 그대로")
assert(drop(items, "b", center(items, 3)) == nil, "제자리")
print("tab_bar ok")
