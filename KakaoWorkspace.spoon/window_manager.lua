-- 카카오톡 채팅창 탐지. 메시지 내용은 읽지 않는다.
local M = { bundleID = "com.kakao.KakaoTalkMac" }

local function child(el, role)
  for _, c in ipairs(el:attributeValue("AXChildren") or {}) do
    if c:attributeValue("AXRole") == role then return c end
  end
end

-- 채팅창은 메시지 표와 편집 가능한 입력창을 직속 스크롤 영역에 하나씩 가진다.
function M.isChat(el)
  if el:attributeValue("AXSubrole") ~= "AXStandardWindow" then return false end
  if el:attributeValue("AXIdentifier") == "Main Window" then return false end
  local hasTable, hasInput = false, false
  for _, area in ipairs(el:attributeValue("AXChildren") or {}) do
    if area:attributeValue("AXRole") == "AXScrollArea" then
      if child(area, "AXTable") then hasTable = true end
      local input = child(area, "AXTextArea")
      if input and input:isAttributeSettable("AXValue") then hasInput = true end
    end
  end
  return hasTable and hasInput
end

function M.app() return hs.application.get(M.bundleID) end

function M.roomID(app, win) return ("%d:%d"):format(app:pid(), win:id()) end

-- 현재 Space에서 보이는 채팅창: roomID -> hs.window
function M.visibleRooms(app)
  local rooms = {}
  for _, win in ipairs(app:allWindows()) do
    if win:id() and M.isChat(hs.axuielement.windowElement(win)) then
      rooms[M.roomID(app, win)] = win
    end
  end
  return rooms
end

-- 목록에 없다는 것만으로는 닫혔다고 볼 수 없다(다른 Space일 수 있음).
-- 어느 Space에도 없을 때만 닫힌 것으로 보고, 조회에 실패하면 유지한다.
function M.isClosed(app, roomID)
  local pid, windowID = roomID:match("^(%d+):(%d+)$")
  if not app or tonumber(pid) ~= app:pid() then return true end
  local spaces = hs.spaces.windowSpaces(tonumber(windowID))
  return spaces ~= nil and #spaces == 0
end

return M
