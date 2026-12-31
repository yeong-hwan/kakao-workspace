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

function M.isFloating(win)
  for _, w in ipairs(hs.window.list(false) or {}) do
    if w.kCGWindowNumber == win:id() then return w.kCGWindowLayer > 0 end
  end
  return false
end

-- 고정이 켜져 있어도 항목 이름이 "Float on top" 그대로인 토글이다(26.11.0).
-- 이름만으로는 상태를 알 수 없으므로 isFloating일 때만 누른다.
M.FLOAT_TOGGLE = {
  "항상 위에 유지", "Float on top", "最前面に表示",
  "항상 위에 두기 해제", "Remove from top", "最前面表示を解除",
}

local MENU_BUTTON = "_NS:83" -- KakaoTalk 26.11.0. 바로 옆에 통화 버튼이 있다.

-- AX로 누를 수 없는 버튼을 클릭한다. 그 자리에 실제로 그 버튼이 있을 때만 누른다.
local function clickButton(win, identifier)
  local button
  for _, c in ipairs(hs.axuielement.windowElement(win):attributeValue("AXChildren") or {}) do
    if c:attributeValue("AXIdentifier") == identifier then button = c end
  end
  local f = button and button:attributeValue("AXFrame")
  if not f then return end
  local point = { x = f.x + f.w / 2, y = f.y + f.h / 2 }
  local hit = hs.axuielement.systemElementAtPosition(point)
  if not hit or hit:attributeValue("AXIdentifier") ~= identifier then return end
  local mouse = hs.mouse.absolutePosition()
  hs.eventtap.leftClick(point, 0)
  return button, function() hs.mouse.absolutePosition(mouse) end
end

-- 메인 창 채팅 목록의 표와 전체 안 읽은 수. 읽을 수 없으면 nil.
-- 다른 Space로 가면 창 목록에서 빠지므로 찾은 메인 창을 기억해 둔다.
function M.chatList(app)
  local function isMain(el) return el:attributeValue("AXIdentifier") == "Main Window" end
  if not (M.main and isMain(M.main)) then
    M.main = nil
    for _, el in ipairs(hs.axuielement.applicationElement(app):attributeValue("AXWindows") or {}) do
      if isMain(el) then M.main = el end
    end
  end
  local list, total
  for _, c in ipairs(M.main and M.main:attributeValue("AXChildren") or {}) do
    if c:attributeValue("AXIdentifier") == "_NS:171" then total = c:attributeValue("AXValue")
    elseif not list and c:attributeValue("AXRole") == "AXScrollArea" then list = child(c, "AXTable") end
  end
  return list, total
end

-- 목록 한 줄의 방 이름과 안 읽음 여부(26.11.0). 메시지 미리보기는 읽지 않는다.
-- 시각 표시가 없으면 채팅방이 아니라 친구 목록 등으로 보고 nil을 돌려준다.
function M.readRow(row)
  local cell = (row:attributeValue("AXChildren") or {})[1]
  local name, hasTime, unread = nil, false, false
  for _, c in ipairs(cell and cell:attributeValue("AXChildren") or {}) do
    local id = c:attributeValue("AXIdentifier")
    if id == "_NS:40" then name = c:attributeValue("AXValue")
    elseif id == "_NS:69" then hasTime = true
    elseif id == "_NS:138" then unread = true end
  end
  if hasTime then return name, unread end
end

-- 메인 창의 채팅 목록을 앞으로 가져온다.
function M.showChatList(app)
  for _, win in ipairs(app:allWindows()) do
    if hs.axuielement.windowElement(win):attributeValue("AXIdentifier") == "Main Window" then
      if win:isMinimized() then win:unminimize() end
      win:focus()
      M.listTimer = hs.timer.doAfter(0.3, function()
        local _, restoreMouse = clickButton(win, "chatrooms")
        if restoreMouse then M.listTimer = hs.timer.doAfter(0.05, restoreMouse) end
      end)
      return true
    end
  end
  return false
end

-- 채팅창 메뉴를 열어 titles 중 하나와 이름이 정확히 같은 항목을 누른다.
-- 메뉴는 열려 있을 때만 AX로 읽을 수 있어서 버튼을 실제로 클릭해야 한다.
function M.pickMenuItem(win, titles, done)
  local button, restoreMouse = clickButton(win, MENU_BUTTON)
  if not button then return done(false) end
  local tries = 0
  M.menuTimer = hs.timer.doEvery(0.05, function()
    tries = tries + 1
    local menu = child(button, "AXMenu")
    if not menu and tries < 20 then return end
    M.menuTimer:stop()
    restoreMouse()
    if not menu then return done(false) end
    for _, item in ipairs(menu:attributeValue("AXChildren") or {}) do
      if hs.fnutils.contains(titles, item:attributeValue("AXTitle")) then
        item:performAction("AXPress")
        return done(true)
      end
    end
    menu:performAction("AXCancel")
    done(false)
  end)
end

return M
