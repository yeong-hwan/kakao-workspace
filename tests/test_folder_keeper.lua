-- 실행: lua tests/test_folder_keeper.lua (레포 루트에서)
package.path = "./KakaoWorkspace.spoon/?.lua;" .. package.path
local FolderKeeper = require("folder_keeper")

local failed, count = 0, 0
local function test(name, fn)
  count = count + 1
  local ok, err = pcall(fn)
  if not ok then failed = failed + 1 end
  print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or "\n     " .. tostring(err)))
end
local function eq(actual, expected)
  if actual ~= expected then
    error(("expected %s, got %s"):format(tostring(expected), tostring(actual)), 2)
  end
end
local function order(k) return table.concat(k:orderedRooms(), " ") end

-- 미분류 a, 개인 b c, 업무 d
local function fixture()
  local n = 0
  local k = FolderKeeper.new(nil, function() n = n + 1; return "f" .. n end)
  k:createFolder("개인", "blue")
  k:createFolder("업무 🏢", "orange")
  for _, r in ipairs({ "d", "c", "a", "b" }) do k:openRoom(r) end
  k:moveRoom("b", "f1")
  k:moveRoom("c", "f1")
  k:moveRoom("d", "f2")
  return k
end

test("폴더 순서대로, 미분류가 마지막", function() eq(order(fixture()), "b c d a") end)

test("폴더 이동 시 소속 방도 함께 이동", function()
  local k = fixture()
  k:moveFolder("f2", 1)
  eq(order(k), "d b c a")
end)

test("폴더 안에서 순서 변경", function()
  local k = fixture()
  k:moveRoom("c", "f1", 1)
  eq(order(k), "c b d a")
end)

test("다른 폴더의 지정 위치와 미분류로 이동", function()
  local k = fixture()
  k:moveRoom("d", "f1", 2)
  eq(order(k), "b d c a")
  k:moveRoom("b", nil, 1)
  eq(order(k), "d c b a")
  eq(k:folderOf("b"), nil)
end)

test("폴더 삭제 시 방은 미분류로", function()
  local k = fixture()
  k:deleteFolder("f1")
  eq(order(k), "d b c a")
  eq(k:folderOf("b"), nil)
  eq(#k:groups(), 2)
end)

test("빈 폴더도 groups에 남음", function()
  local k = fixture()
  k:createFolder("기타", "gray")
  local g = k:groups()
  eq(#g, 4)
  eq(g[3].folder.name, "기타")
  eq(#g[3].rooms, 0)
  eq(g[4].folder, nil)
end)

test("새 방은 직전에 본 방의 폴더로", function()
  local k = fixture()
  k:activate("d")
  k:openRoom("e")
  eq(k:folderOf("e"), "f2")
  k:activate("a")
  k:openRoom("g")
  eq(k:folderOf("g"), nil)
end)

test("이미 열린 방을 다시 열어도 변화 없음", function()
  local k = fixture()
  k:openRoom("b")
  eq(order(k), "b c d a")
end)

test("닫힌 방은 매핑, 권한, 마지막 활성에서 모두 제거", function()
  local k = fixture()
  k:activate("c")
  k.state.agentAccess.c = { mode = "manual", remoteSend = true }
  k:closeRoom("c")
  eq(order(k), "b d a")
  eq(k:folderOf("c"), nil)
  eq(k.state.agentAccess.c, nil)
  eq(k.active, nil)
  eq(k:folderTarget(1), "b")
end)

test("폴더 단축키는 마지막 활성 방, 없으면 첫 방, 빈 폴더는 nil", function()
  local k = fixture()
  eq(k:folderTarget(1), "b")
  k:activate("c")
  k:activate("a")
  eq(k:folderTarget(1), "c")
  k:createFolder("기타", "gray")
  eq(k:folderTarget(3), nil)
  eq(k:folderTarget(4), nil) -- 미분류는 폴더가 아니다
  eq(k:folderTarget(9), nil)
end)

test("방을 옮기면 이전 폴더의 마지막 활성도 정리", function()
  local k = fixture()
  k:activate("c")
  k:moveRoom("c", "f2")
  eq(k:folderTarget(1), "b")
end)

test("다음/이전은 정규 순서로 순환", function()
  local k = fixture()
  k:activate("a")
  eq(k:neighbor(1), "b")
  eq(k:neighbor(-1), "d")
  k:activate("d")
  eq(k:neighbor(1), "a")
end)

test("방이 없거나 활성 방이 없을 때 이동", function()
  eq(FolderKeeper.new():neighbor(1), nil)
  eq(fixture():neighbor(1), "b")
end)

test("없는 폴더나 방으로는 이동할 수 없음", function()
  local k = fixture()
  eq(pcall(k.moveRoom, k, "a", "nope"), false)
  eq(pcall(k.moveRoom, k, "nope", "f1"), false)
  eq(order(k), "b c d a")
end)

test("빈 목록들이 같은 테이블로 로드되어도 서로 섞이지 않음", function()
  -- hs.json.read는 빈 배열을 모두 같은 테이블로 돌려준다.
  local empty = {}
  local k = FolderKeeper.new({
    version = 1, agentAccess = empty,
    folders = { list = empty, of = empty, order = empty, lastActive = empty },
  }, function() return "f1" end)
  k:createFolder("개인", "blue")
  k:openRoom("a")
  k:moveRoom("a", "f1")
  k:activate("a")
  eq(#k:groups(), 2)
  eq(order(k), "a")
  eq(k:folderTarget(1), "a")
end)

test("숫자 이동은 현재 폴더 안에서만", function()
  local k = fixture()
  k:activate("c")
  eq(k:siblingRoom(1), "b")
  eq(k:siblingRoom(2), "c")
  eq(k:siblingRoom(3), nil)
  k:activate("a")
  eq(k:siblingRoom(1), "a")
  eq(k:siblingRoom(2), nil)
end)

test("폴더 번호는 빈 폴더를 건너뜀", function()
  local k = fixture()
  k:createFolder("빈 폴더", "gray")
  k:moveFolder("f3", 1)
  k:activate("c")
  eq(k:numberedFolderTarget(1), "c")
  eq(k:numberedFolderTarget(2), "d")
  eq(k:numberedFolderTarget(3), nil)
end)

test("닫았다 다시 연 방은 기억한 폴더로, 권한은 복원하지 않음", function()
  local k = fixture()
  k.state.agentAccess.d = "read"
  k:remember("d", "D")
  k:remember("a", "A")
  k:closeRoom("d")
  k:closeRoom("a")
  k = FolderKeeper.new(k.state) -- 저장 후 다시 시작
  k:activate("b")
  k:openRoom("d2"); k:recall("d2", "D")
  k:openRoom("a2"); k:recall("a2", "A")
  k:openRoom("x"); k:recall("x", "처음 보는 방")
  eq(k:folderOf("d2"), "f2")
  eq(k:folderOf("a2"), nil) -- 미분류였던 것도 기억
  eq(k:folderOf("x"), "f1")
  eq(k.state.agentAccess.d2, nil)
  k:remember("d2", "D")
  k:deleteFolder("f2")
  k:recall("d2", "D") -- 사라진 폴더면 미분류
  eq(k:folderOf("d2"), nil)
end)

test("닫은 방 다음에 볼 방은 같은 폴더부터", function()
  local k = fixture() -- 개인 b c, 업무 d, 미분류 a
  eq(k:successor("b"), "c")
  eq(k:successor("c"), "b")
  eq(k:successor("d"), "a")
  eq(k:successor("a"), "d")
  k:closeRoom("b"); k:closeRoom("c"); k:closeRoom("d")
  eq(k:successor("a"), nil)
end)

print(("%d tests, %d failed"):format(count, failed))
os.exit(failed == 0 and 0 or 1)
