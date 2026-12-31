--- KakaoWorkspace: 카카오톡 채팅창을 폴더와 탭으로 전환한다.
local obj = { name = "KakaoWorkspace", version = "0.1", license = "MIT" }

local here = debug.getinfo(1, "S").source:match("^@(.*/)")
local FolderKeeper = dofile(here .. "folder_keeper.lua")
local WM = dofile(here .. "window_manager.lua")
local TabBar = dofile(here .. "tab_bar.lua")

local STATE_DIR = os.getenv("HOME") .. "/Library/Application Support/KakaoWorkspace"
local STATE_FILE = STATE_DIR .. "/state.json"

local function nameKey(title) return hs.hash.SHA256(title) end

function obj:save()
  for _, id in ipairs(self.keeper:orderedRooms()) do
    if self.titles[id] then self.keeper:remember(id, nameKey(self.titles[id])) end
  end
  hs.fs.mkdir(STATE_DIR)
  hs.json.write(self.keeper.state, STATE_FILE, true, true)
end

-- 열린 창과 탭 목록을 맞춘다.
function obj:sync()
  local app, changed = WM.app(), false
  local visible = app and WM.visibleRooms(app) or {}
  for id, win in pairs(visible) do self.windows[id] = win end
  for _, id in ipairs(self.keeper:orderedRooms()) do
    if not visible[id] and WM.isClosed(app, id) then
      -- 다시 열 수 있도록 메모리에만 기억한다.
      if self.titles[id] then
        table.insert(self.closed, self.titles[id])
        self.keeper:remember(id, nameKey(self.titles[id]))
      end
      local successor = id == self.keeper.active and self.keeper:successor(id)
      self.keeper:closeRoom(id)
      -- 그 방도 함께 닫혔다면 이어지는 반복에서 다시 다음 방으로 넘어간다.
      if successor then self.keeper:activate(successor); self.focusNext = true end
      self.windows[id], self.titles[id], self.unread[id] = nil, nil, nil
      changed = true
    end
  end
  local new = {}
  for id, win in pairs(visible) do
    local title = win:title()
    -- 막 열린 창은 이름이 아직 없을 수 있다. 이름이 생기면 폴더를 찾아 넣는다.
    if title ~= "" then
      self.titles[id] = title
      if not self.keeper:hasRoom(id) then new[#new + 1] = id end
    end
  end
  table.sort(new)
  for _, id in ipairs(new) do
    self.keeper:openRoom(id)
    self.isNew[id], changed = hs.timer.secondsSinceEpoch(), true
    self.keeper:recall(id, nameKey(self.titles[id]))
  end
  if changed then self:save() end
  return app, visible
end

-- 탭 바는 카카오톡 창과 같은 층에 둔다. 카카오톡이 앞에 왔는데 탭 바가
-- 다른 창 뒤에 묻혀 있을 때만 앞으로 올린다. 그래야 다른 앱 창을 가리지 않는다.
function obj:barIsBehind(windowID)
  self.barID = self.barID or self.bar:windowID()
  if not self.barID then return false end -- 막 띄운 직후. 다음 갱신에서 확인한다.
  -- macOS는 비활성 앱의 창을 앞 창 바로 뒤에 놓는다. 겹치지 않으므로 그 상태도 정상이다.
  local ids = hs.window._orderedwinids()
  for i, id in ipairs(ids) do
    if id == self.barID then return false end
    if id == windowID then return ids[i + 1] ~= self.barID end
  end
  return true
end

function obj:moveBar(frame)
  self.bar:setFrame({ x = frame.x - TabBar.width, y = frame.y, w = TabBar.width, h = frame.h })
end

function obj:drawBar(height)
  local id = self.keeper.active
  self.bar:draw(TabBar.layout(self.keeper:groups(), id, self.keeper:folderOf(id), self.titles, self.unread, height))
end

-- 왼쪽 가장자리는 탭 바만 넓히고, 오른쪽 가장자리는 채팅창과의 경계를 옮긴다.
function obj:onResize(edge, width)
  if not width then
    self.resizeFrom = nil
    self.keeper.state.width = TabBar.width
    self:save()
    return self:refresh()
  end
  local win = self.visible[self.keeper.active]
  if not win then return end
  local f = win:frame()
  -- 채팅창의 최소 폭에 걸려도 어긋나지 않도록 처음 위치를 기준으로 계산한다.
  self.resizeFrom = self.resizeFrom or { left = f.x - TabBar.width, right = f.x + f.w }
  TabBar.width = width
  if edge == "right" then
    f.x = self.resizeFrom.left + width
    f.w = self.resizeFrom.right - f.x
    win:setFrame(f, 0)
    f = win:frame()
  end
  self:moveBar(f)
  self:drawBar(f.h)
end

function obj:setHotkeys(enabled)
  if self.hotkeysOn == enabled then return end
  self.hotkeysOn = enabled
  for _, key in ipairs(self.hotkeys) do
    if enabled then key:enable() else key:disable() end
  end
  if enabled then self.folderKeys:start() else self.folderKeys:stop() end
end

function obj:hide()
  self.bar:hide()
  self:setHotkeys(false)
end

local function sameFrame(a, b)
  return a and b and math.abs(a.x - b.x) < 1 and math.abs(a.y - b.y) < 1
    and math.abs(a.w - b.w) < 1 and math.abs(a.h - b.h) < 1
end

-- 최소 크기 때문에 똑같이 맞지 않는 창을 계속 건드리지 않도록 마지막으로 맞춘 결과를 기억한다.
function obj:place(id, win, frame)
  local current, last = win:frame(), self.aligned[id]
  if sameFrame(current, frame) or last and sameFrame(last.target, frame) and sameFrame(last.result, current) then return end
  win:setFrame(frame, 0)
  self.aligned[id] = { target = frame, result = win:frame() }
end

-- 카카오톡은 새 창을 띄운 직후 기억하던 크기로 다시 바꾸기도 한다.
-- 그동안에는 새 창을 기준으로 삼지 않고 기존 채팅창 자리에 맞춘다.
local SETTLE_SECONDS = 1.5

function obj:isSettling(id)
  local openedAt = self.isNew[id]
  if openedAt and hs.timer.secondsSinceEpoch() - openedAt >= SETTLE_SECONDS then self.isNew[id] = nil end
  return self.isNew[id] ~= nil and self.groupFrame ~= nil
end

function obj:refresh()
  self.bar:checkRelease()
  local app, visible = self:sync()
  self.visible = visible
  local front = app and app:isFrontmost()
  -- 보던 방을 닫으면 카카오톡은 메인 창을 앞으로 가져온다. 대신 다음 방을 이어서 보여준다.
  local successor = self.focusNext and front and visible[self.keeper.active]
  self.focusNext = nil
  if successor then successor:focus() end
  local focused = front and app:focusedWindow()
  local focusedID = focused and focused:id() and WM.roomID(app, focused)
  if not successor and focusedID and visible[focusedID] and self.keeper.active ~= focusedID then
    self.keeper:activate(focusedID)
    self:save()
  end

  local id = self.keeper.active
  local win = id and visible[id]
  if not win then
    -- 데스크탑 전환 중에는 잠시 안 보일 수 있으므로 계속 안 보일 때만 숨긴다.
    local now = hs.timer.secondsSinceEpoch()
    self.missingSince = self.missingSince or now
    self:setHotkeys(false)
    if now - self.missingSince >= 0.4 then self:hide() end
    return
  end
  self.missingSince = nil
  if app:isHidden() or win:isMinimized() or win:isFullScreen() then return self:hide() end
  self:setHotkeys(front and focusedID == id)
  if focusedID == id then self:unfloat(id, win) end

  local pressed = hs.eventtap.checkMouseButtons().left
  local settling = self:isSettling(id)
  if settling and not pressed then self:place(id, win, self.groupFrame) end
  local f, screen = win:frame(), win:screen():frame()
  if front and f.x < screen.x + TabBar.width and not hs.eventtap.checkMouseButtons().left then
    f.x = screen.x + TabBar.width
    f.w = math.min(f.w, screen.x + screen.w - f.x)
    win:setFrame(f, 0)
    f = win:frame()
  end
  self:moveBar(f)
  -- 최소 크기에 걸려 다 맞추지 못한 창 때문에 기존 채팅창 크기를 바꾸지 않는다.
  local placed = self.aligned[id]
  local limited = placed and sameFrame(placed.target, self.groupFrame) and sameFrame(placed.result, f)
  if not settling and not limited then self.groupFrame = f end
  if not pressed then self:alignOthers(self.groupFrame) end
  if focusedID == id then self.unread[id] = nil end -- 보고 있는 방은 읽은 것으로 본다.
  self:drawBar(f.h)
  self:pollUnread(app)
  if front and (not self.bar:isShowing() or self:barIsBehind(win:id())) then
    self.bar:raise()
  end
end

local SCAN_ROWS, RESCAN_SECONDS = 40, 10

-- 전체 안 읽은 수가 바뀌었거나 오래됐을 때만 채팅 목록을 위에서부터 읽는다.
-- 한 줄에 10ms쯤 걸리므로 나눠 읽는다. 새 메시지가 온 방은 위로 올라오므로 앞부분이면 충분하다.
-- 목록에서 찾지 못한 방은 이전 상태를 유지한다.
function obj:pollUnread(app)
  local now = hs.timer.secondsSinceEpoch()
  if self.scanTimer and self.scanTimer:running() or now < (self.nextPoll or 0) then return end
  self.nextPoll = now + 1
  local list, total = WM.chatList(app)
  if not list or total == self.lastTotal and now - (self.lastScan or 0) < RESCAN_SECONDS then return end
  self.lastTotal, self.lastScan = total, now
  local rows, index, waiting = list:attributeValue("AXRows") or {}, 0, {}
  for _, id in ipairs(self.keeper:orderedRooms()) do
    local title = self.titles[id]
    if title then
      waiting[title] = waiting[title] or {}
      table.insert(waiting[title], id)
    end
  end
  self.scanTimer = hs.timer.doWhile(function() return next(waiting) and index < math.min(#rows, SCAN_ROWS) end, function()
    if hs.eventtap.checkMouseButtons().left then return end
    index = index + 1
    local name, unread = WM.readRow(rows[index])
    for _, id in ipairs(name and waiting[name] or {}) do self.unread[id] = unread or nil end
    if name then waiting[name] = nil end
  end, 0.05)
end

-- "항상 위에 유지"가 켜진 채팅창은 다른 탭을 가리므로 끈다.
-- 실패하면 메뉴를 반복해서 열지 않도록, 꺼진 것을 확인할 때까지 창마다 한 번만 시도한다.
function obj:unfloat(id, win)
  if not WM.isFloating(win) then self.unfloated[id] = nil; return end
  if self.unfloated[id] or hs.eventtap.checkMouseButtons().left then return end
  self.unfloated[id] = true
  WM.pickMenuItem(win, WM.FLOAT_TOGGLE, function(ok)
    if not ok then
      hs.alert.show("이 채팅창의 '항상 위에 유지'를 끄지 못했습니다. 채팅창 메뉴(≡)에서 꺼주세요.", 4)
    end
  end)
end

-- 나머지 채팅창을 활성 채팅창 자리에 겹쳐 둔다. 끄는 중에는 위치만 옮기고
-- 크기는 버튼을 뗀 뒤 맞춘다.
function obj:alignOthers(frame, dragging)
  for id, win in pairs(self.visible) do
    if id ~= self.keeper.active and not win:isMinimized() and not win:isFullScreen() then
      if dragging then
        local current = win:frame()
        if math.abs(current.x - frame.x) >= 1 or math.abs(current.y - frame.y) >= 1 then
          win:setTopLeft({ x = frame.x, y = frame.y })
        end
      else self:place(id, win, frame)
      end
    end
  end
end

-- 드래그 중에는 주기적 갱신을 기다리지 않고 위치만 바로 맞춘다.
function obj:follow()
  local app = WM.app()
  local focused = app and app:isFrontmost() and app:focusedWindow()
  local id = focused and focused:id() and WM.roomID(app, focused)
  -- 방금 다른 채팅창을 잡았다면 그 창을 기준으로 바꾼다.
  if id and id ~= self.keeper.active and self.keeper:hasRoom(id) then self:refresh() end
  local win = self.visible[self.keeper.active]
  if not win or win:isFullScreen() or not self.bar:isShowing() then return end
  if self:isSettling(self.keeper.active) and not hs.eventtap.checkMouseButtons().left then return self:refresh() end
  local frame = win:frame()
  self:moveBar(frame)
  self:alignOthers(frame, true)
end

-- 창이 열리거나 바뀐 직후에 갱신한다. 알림 시점에는 채팅창 내용이 아직 없을 수 있어 몇 번 더 확인한다.
function obj:refreshSoon()
  if self.soonTimer then self.soonTimer:stop() end
  local tries = 0
  self.soonTimer = hs.timer.doUntil(function() return tries >= 4 end, function()
    tries = tries + 1
    self:refresh()
  end, 0.08)
  self.soonTimer:fire()
end

-- 창 열림, 전환, 이동, 크기 변경 알림은 앱 단위로 구독하며, 앱이 재실행되면 다시 건다.
function obj:observe(app)
  if self.observer and self.observedPID == app:pid() then return end
  if self.observer then self.observer:stop() end
  self.observedPID = app:pid()
  self.observer = hs.axuielement.observer.new(app:pid())
  self.observer:callback(function(_, _, notification)
    if notification == "AXWindowCreated" or notification == "AXFocusedWindowChanged" then self:refreshSoon()
    else self:follow() end
  end)
  local el = hs.axuielement.applicationElement(app)
  self.observer:addWatcher(el, "AXWindowCreated")
  self.observer:addWatcher(el, "AXFocusedWindowChanged")
  self.observer:addWatcher(el, "AXWindowMoved")
  self.observer:addWatcher(el, "AXWindowResized")
  self.observer:start()
end

-- 현재 방과 같은 자리에 겹쳐 놓고 전환한다.
function obj:switchTo(id)
  local win, current = self.windows[id], self.windows[self.keeper.active]
  if not win then return end
  if current and current ~= win then win:setFrame(current:frame(), 0) end
  win:focus()
  self:refresh()
end

function obj:newChat()
  local app = WM.app()
  if not app or not WM.showChatList(app) then
    hs.alert.show("카카오톡 채팅 목록을 열지 못했습니다.", 2)
  end
end

-- 마지막으로 닫은 채팅방을 채팅 목록에서 찾아 다시 연다. 폴더는 sync가 기억해 둔 곳에 넣는다.
function obj:reopenClosed()
  self:sync()
  local open, last = {}, nil
  for _, title in pairs(self.titles) do open[title] = true end
  repeat last = table.remove(self.closed) until not last or not open[last]
  local app = WM.app()
  if not last or not app then return hs.alert.show("다시 열 채팅방이 없습니다.", 1.5) end
  local function failed(message)
    table.insert(self.closed, last)
    hs.alert.show(message, 2)
  end
  local started = WM.openChat(app, last, function(ok)
    if not ok then failed("채팅 목록에서 방을 찾지 못했습니다.") end
  end)
  if not started then failed("카카오톡 채팅 목록을 열지 못했습니다.") end
end

-- Dock 아이콘을 눌렀는데 메인 창이 없으면 채팅 목록을 연다.
-- 카카오톡이 스스로 열 시간을 준 뒤에 확인한다.
function obj:checkDockClick(app)
  if not WM.isDockIconAt(app, hs.mouse.absolutePosition()) then return end
  -- 다른 데스크탑에서 넘어오는 동안에는 창이 하나도 안 보이므로, 보일 때까지 기다렸다 판단한다.
  local tries = 0
  if self.dockTimer then self.dockTimer:stop() end
  self.dockTimer = hs.timer.new(0.4, function()
    tries = tries + 1
    if #app:allWindows() == 0 and tries < 5 then return end
    self.dockTimer:stop()
    if not WM.hasMainWindow(app) then WM.showChatList(app) end
  end, true):start()
end

function obj:promptFolder(folder)
  local button, name = hs.dialog.textPrompt(folder and "폴더 이름 변경" or "새 폴더",
    "폴더 이름을 입력하세요.", folder and folder.name or "", "확인", "취소")
  name = name:match("^%s*(.-)%s*$")
  local app = WM.app()
  if app then app:activate() end
  if button ~= "확인" or name == "" then return end
  if folder then folder.name = name
  else
    folder = self.keeper:createFolder(name, TabBar.colorOrder[#self.keeper.state.folders.list % #TabBar.colorOrder + 1])
  end
  self:save()
  return folder
end

function obj:roomMenu(id)
  local function move(folderID)
    self.keeper:moveRoom(id, folderID)
    self:save()
    self:refresh()
  end
  local current = self.keeper:folderOf(id)
  local menu = { { title = "폴더로 이동", disabled = true },
    { title = "미분류", checked = current == nil, fn = function() move(nil) end } }
  for _, folder in ipairs(self.keeper.state.folders.list) do
    menu[#menu + 1] = { title = folder.name, checked = current == folder.id,
      fn = function() move(folder.id) end }
  end
  menu[#menu + 1] = { title = "-" }
  menu[#menu + 1] = { title = "새 폴더로 이동…", fn = function()
    local folder = self:promptFolder()
    if folder then move(folder.id) end
  end }
  return menu
end

local function swatch(color)
  local canvas = hs.canvas.new({ x = 0, y = 0, w = 14, h = 14 })
  canvas[1] = { type = "circle", action = "fill", radius = 6, center = { x = 7, y = 7 },
    fillColor = { hex = TabBar.colors[color] } }
  local image = canvas:imageFromCanvas()
  canvas:delete()
  return image
end

function obj:colorMenu(folder)
  local menu = {}
  for _, color in ipairs(TabBar.colorOrder) do
    menu[#menu + 1] = { title = TabBar.colorNames[color], image = swatch(color), checked = folder.color == color,
      fn = function() folder.color = color; self:save(); self:refresh() end }
  end
  return menu
end

function obj:toggleTheme()
  TabBar.mode = TabBar.mode == "dark" and "light" or "dark"
  self.keeper.state.theme = TabBar.mode
  self:save()
  self:refresh()
end

function obj:folderMenu(id)
  local folder, index = self.keeper:folder(id)
  local active = self.keeper.active
  local function move(to)
    return function() self.keeper:moveFolder(id, to); self:save(); self:refresh() end
  end
  return {
    { title = "현재 채팅방을 여기로 이동", disabled = not active or self.keeper:folderOf(active) == id,
      fn = function() self.keeper:moveRoom(active, id); self:save(); self:refresh() end },
    { title = "-" },
    { title = "색상", menu = self:colorMenu(folder) },
    { title = "이름 변경…", fn = function() self:promptFolder(folder); self:refresh() end },
    { title = "위로 이동", disabled = index == 1, fn = move(index - 1) },
    { title = "아래로 이동", disabled = index == #self.keeper.state.folders.list, fn = move(index + 1) },
    { title = "-" },
    { title = "폴더 삭제 (채팅방은 미분류로)", fn = function()
      self.keeper:deleteFolder(id); self:save(); self:refresh()
    end },
  }
end

function obj:openFolder(n)
  local target = self.keeper:folderTarget(n)
  if target then self:switchTo(target)
  elseif self.keeper.state.folders.list[n] then hs.alert.show("빈 폴더입니다", 1) end
end

function obj:onClick(item, right)
  if item.kind == "theme" then self:toggleTheme()
  elseif item.kind == "newFolder" then self:promptFolder(); self:refresh()
  elseif item.kind ~= "add" and right then
    local menu = item.kind == "room" and self:roomMenu(item.id) or self:folderMenu(item.id)
    self.popup:setMenu(menu)
    self.popup:popupMenu(hs.mouse.absolutePosition())
  elseif item.kind == "room" then self:switchTo(item.id)
  elseif item.kind == "add" and right then self:promptFolder(); self:refresh()
  elseif item.kind == "add" then self:newChat()
  else self:openFolder(select(2, self.keeper:folder(item.id))) end
end

function obj:onDrop(id, target)
  -- 끄는 동안 채팅창이 닫혔을 수 있다.
  if not self.keeper:hasRoom(id) then return end
  self.keeper:moveRoom(id, target.folder, target.index)
  self:save()
  self:refresh()
end

function obj:start()
  if self.timer then return self end
  self.windows, self.titles, self.unfloated, self.isNew = {}, {}, {}, {}
  self.visible, self.aligned, self.unread, self.closed = {}, {}, {}, {}
  self.groupFrame, self.focusNext = nil, nil
  local saved = hs.fs.attributes(STATE_FILE) and hs.json.read(STATE_FILE)
  self.keeper = FolderKeeper.new(saved)
  TabBar.mode = self.keeper.state.theme == "light" and "light" or "dark"
  TabBar.width = self.keeper.state.width or TabBar.width
  self.bar = TabBar.new(function(item, right) self:onClick(item, right) end,
    function(id, target) self:onDrop(id, target) end,
    function(edge, width) self:onResize(edge, width) end)
  self.popup = hs.menubar.new(false)

  self.hotkeys = {
    hs.hotkey.new({ "ctrl" }, "tab", function() self:switchTo(self.keeper:neighbor(1)) end),
    hs.hotkey.new({ "ctrl", "shift" }, "tab", function() self:switchTo(self.keeper:neighbor(-1)) end),
  }
  table.insert(self.hotkeys, hs.hotkey.new({ "cmd" }, "t", function() self:newChat() end))
  table.insert(self.hotkeys, hs.hotkey.new({ "cmd" }, "n", function() self:promptFolder(); self:refresh() end))
  for n = 1, 9 do
    table.insert(self.hotkeys, hs.hotkey.new({ "cmd" }, tostring(n), function()
      self:switchTo(self.keeper:siblingRoom(n))
    end))
  end

  -- 마지막 채팅창을 닫은 뒤에도 쓸 수 있도록 카카오톡이 앞에 있으면 항상 켠다.
  self.reopenKey = hs.hotkey.new({ "cmd", "shift" }, "t", function() self:reopenClosed() end)

  -- Ctrl+숫자는 다른 앱이 전역 단축키로 이미 등록한 경우가 있어 hs.hotkey로는 실패한다.
  -- 채팅창이 앞에 있는 동안만 그 키를 먼저 받고, 나머지 키는 그대로 통과시킨다.
  local digits = {}
  for n = 1, 9 do digits[hs.keycodes.map[tostring(n)]] = n end
  self.folderKeys = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(event)
    local n = digits[event:getKeyCode()]
    if not n or not event:getFlags():containExactly({ "ctrl" }) then return false end
    self.keyTimer = hs.timer.doAfter(0, function() self:switchTo(self.keeper:numberedFolderTarget(n)) end)
    return true
  end)

  local types = hs.eventtap.event.types
  self.dragTap = hs.eventtap.new({ types.leftMouseDragged, types.leftMouseUp }, function(event)
    if event:getType() == types.leftMouseUp then
      -- 카카오톡이 이미 앞에 있으면 Dock을 눌러도 활성화 알림이 오지 않는다.
      self.clickTimer = hs.timer.doAfter(0, function()
        local app = WM.app()
        if app then self:checkDockClick(app) end
      end)
      return false
    end
    local now = hs.timer.secondsSinceEpoch()
    if now - (self.lastFollow or 0) > 1 / 60 then self.lastFollow = now; self:follow() end
    return false
  end)
  -- 창이 닫히는 순간 등에 한 번 실패해도 멈추지 않게 한다.
  self.timer = hs.timer.new(0.5, function() self:refresh() end, true):start()
  local function activated(app)
    self:observe(app)
    self.dragTap:start()
    self.reopenKey:enable()
    self:refresh()
  end
  self.watcher = hs.application.watcher.new(function(_, event, app)
    if not app or app:bundleID() ~= WM.bundleID then return end
    if event == hs.application.watcher.activated then
      activated(app)
      self:checkDockClick(app)
    elseif event == hs.application.watcher.deactivated or event == hs.application.watcher.terminated then
      self.dragTap:stop()
      self.reopenKey:disable()
      self:setHotkeys(false)
    end
  end)
  self.watcher:start()
  local app = WM.app()
  if app and app:isFrontmost() then activated(app) end
  return self
end

function obj:stop()
  if not self.timer then return self end
  self.timer:stop()
  self.watcher:stop()
  self.dragTap:stop()
  self.folderKeys:stop()
  if self.scanTimer then self.scanTimer:stop() end
  if self.soonTimer then self.soonTimer:stop() end
  if self.dockTimer then self.dockTimer:stop() end
  if self.observer then self.observer:stop(); self.observer = nil end
  for _, key in ipairs(self.hotkeys) do key:delete() end
  self.reopenKey:delete()
  self.bar:delete()
  self.popup:delete()
  self.timer, self.hotkeysOn, self.barID = nil, nil, nil
  self.lastTotal, self.lastScan, self.nextPoll = nil, nil, nil
  return self
end

return obj
