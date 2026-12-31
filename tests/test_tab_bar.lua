-- 실행: lua tests/test_tab_bar.lua (레포 루트에서)
package.path = "./KakaoWorkspace.spoon/?.lua;" .. package.path
local TabBar = require("tab_bar")
local groups = {
  { folder = { id = "f1", name = "개인", color = "blue" }, rooms = { "b", "c" } },
  { folder = { id = "f2", name = "업무", color = "orange" }, rooms = { "d" } },
  { rooms = { "a" } },
}
local function labels(items)
  local t = {}
  for _, i in ipairs(items) do t[#t + 1] = i.label end
  return table.concat(t, "|")
end
local titles = { a = "A", b = "같은 이름", c = "같은 이름", d = "D 🏢" }

local items, grounds = TabBar.layout(groups, "b", "f1", titles, { d = true }, 700)
assert(labels(items) == "채팅|새 폴더|+|개인|같은 이름|같은 이름|업무|D 🏢|미분류|A|dark|grip", labels(items))
assert(items[1].y == items[2].y and items[2].y == items[3].y and items[2].x + items[2].w <= items[3].x, "머리줄: 제목, 새 폴더, 새 채팅")
assert(items[5].active and not items[6].active, "동명 방은 ID로 구분")
assert(items[8].unread and not items[10].unread and not items[7].unread, "펼친 폴더는 방에만 불을 켬")
for i = 4, #items - 1 do assert(items[i].y >= items[i - 1].y + items[i - 1].h, "겹치지 않음") end
assert(#grounds == 2)
assert(grounds[1].y >= items[4].y + items[4].h and grounds[1].y <= items[5].y and grounds[1].y + grounds[1].h >= items[6].y + items[6].h, "색 띠가 폴더의 방을 모두 덮음")
assert(grounds[1].y + grounds[1].h <= grounds[2].y, "색 띠가 다음 폴더를 침범하지 않음")
assert(labels(TabBar.layout({ { rooms = { "a" } } }, "a", nil, titles, {}, 700)) == "채팅|새 폴더|+|A|dark|grip", "폴더가 없으면 구분선도 없음")

-- 높이가 모자라면 활성 폴더만 펼치고, 접힌 폴더에 불을 켠다.
local small = TabBar.layout(groups, "b", "f1", titles, { d = true }, 190)
assert(labels(small) == "채팅|새 폴더|+|개인|같은 이름|같은 이름|업무|미분류|A|dark|grip", labels(small))
assert(small[7].unread and small[7].count == 1, "접힌 폴더: 방 수와 안 읽음")
for _, height in ipairs({ 170, 190, 700 }) do
  local last = TabBar.layout(groups, "b", "f1", titles, {}, height)
  assert(last[#last - 2].y + last[#last - 2].h <= last[#last].y, "모드 전환과 겹침: " .. height)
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
same(drop(small, "a", center(small, 7)), "f2:end")     -- 접힌 폴더 이름표
same(drop(items, "a", center(items, 4)), "f1:1")       -- 펼친 폴더 이름표
same(drop(items, "a", center(items, 5) - 3), "f1:1")   -- b 앞
same(drop(items, "a", center(items, 5) + 3), "f1:2")   -- b 뒤
same(drop(items, "a", center(items, 8) + 3), "f2:2")   -- 활성이 아닌 폴더 안
same(drop(items, "b", center(items, 6) + 3), "f1:2")   -- 같은 폴더에서 c 뒤 (자신은 빼고 센다)
same(drop(items, "c", center(items, 5) - 3), "f1:1")
same(drop(items, "b", center(items, 9)), "-:1")        -- 구분선은 미분류 맨 앞
same(drop(items, "b", center(items, 10) + 3), "-:2")   -- 미분류로
same(drop(items, "b", items[10].y + 60), "-:end")      -- 아래 빈 곳은 미분류
assert(drop(items, "a", items[10].y + 60) == nil, "이미 미분류면 그대로")
assert(drop(items, "b", center(items, 5)) == nil, "제자리")
print("tab_bar ok")
