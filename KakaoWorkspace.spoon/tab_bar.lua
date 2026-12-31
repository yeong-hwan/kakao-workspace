-- 채팅창 왼쪽의 사이드 탭. layout은 순수 함수이고 나머지는 hs.canvas로 그린다.
local TabBar = { width = 170, minWidth = 130, maxWidth = 420 }
TabBar.__index = TabBar

-- Herdr 사이드바와 같은 모양: 머리줄(제목, 새 폴더, 새 채팅), 폴더 색 글씨와 가는 선으로 된 폴더 제목,
-- 폴더 안 방 왼쪽의 폴더 색 띠.
local HEADER, ROOM_HEIGHT, FOLDER_HEIGHT, MARGIN, SECTION_GAP, INDENT, PADDING, LIGHT = 26, 24, 22, 8, 10, 12, 8, 7
local TOGGLE, GRIP, EDGE, DIVIDER = 52, 44, 14, 9
TabBar.themes = {
  dark = { background = "#1A181B", active = "#343138", text = "#FFFFFF", muted = "#99969D", dim = "#6E6A72", line = "#343138",
    raised = "#4A474D", knob = "#5A565F", unread = "#FF5F57" },
  light = { background = "#F1F0F2", active = "#FFFFFF", text = "#000000", muted = "#6A666F", dim = "#9A96A0", line = "#DAD7DE",
    raised = "#D8D5DC", knob = "#FFFFFF", unread = "#E5342B" },
}
TabBar.mode = "dark"
TabBar.colors = {
  red = "#FF7272", orange = "#E8915A", yellow = "#EDB23E", lime = "#B5C95A", cyan = "#78BCE4",
  blue = "#3AB0E0", purple = "#A093E2", pink = "#E07BA8", slate = "#7D8FB3",
}
TabBar.colorOrder = { "red", "orange", "yellow", "lime", "cyan", "blue", "purple", "pink", "slate" }
TabBar.colorNames = { red = "빨강", orange = "주황", yellow = "노랑", lime = "연두", cyan = "하늘",
  blue = "파랑", purple = "보라", pink = "분홍", slate = "회청" }

-- 모든 폴더를 펼치고, 높이가 모자라면 활성 폴더만 남기고 접는다. 그래도 넘치면 탭 높이를 줄인다.
-- 두 번째 반환값은 펼친 폴더마다 첫 방부터 마지막 방까지 그리는 색 띠다.
function TabBar.layout(groups, active, activeFolder, titles, unread, height)
  local themeY = height - MARGIN - FOLDER_HEIGHT
  local function build(collapse, roomHeight)
    local right = TabBar.width - MARGIN
    local items = {
      { kind = "title", id = "title", label = "채팅", y = MARGIN, h = HEADER },
      { kind = "newFolder", id = "newFolder", label = "새 폴더", y = MARGIN, h = HEADER, x = right - HEADER * 2, w = HEADER },
      { kind = "add", id = "add", label = "+", y = MARGIN, h = HEADER, x = right - HEADER, w = HEADER },
    }
    local grounds, y = {}, MARGIN + HEADER + 2
    local function add(item, gap, h)
      item.y, item.h = y + gap, h
      items[#items + 1] = item
      y = item.y + h
    end
    for _, group in ipairs(groups) do
      local folder, ground = group.folder, nil
      local expanded = not folder or not collapse or folder.id == activeFolder
      if folder then
        local item = { kind = "folder", id = folder.id, color = folder.color, expanded = expanded,
          label = folder.name, count = not expanded and #group.rooms or nil }
        add(item, SECTION_GAP, FOLDER_HEIGHT)
        if expanded and #group.rooms > 0 then
          ground = { y = y, color = folder.color }
          grounds[#grounds + 1] = ground
        elseif not expanded then
          for _, roomID in ipairs(group.rooms) do item.unread = item.unread or unread[roomID] end
        end
      elseif #groups > 1 then -- 폴더와 미분류 방을 나누는 선
        add({ kind = "divider", id = "divider", label = "-" }, SECTION_GAP, DIVIDER)
      end
      if expanded then
        for _, roomID in ipairs(group.rooms) do
          add({ kind = "room", id = roomID, label = titles[roomID] or "…", active = roomID == active,
            unread = unread[roomID], folder = folder and folder.id }, 0, roomHeight)
        end
      end
      if ground then ground.h = y - ground.y end
    end
    -- 화면 모드 전환은 맨 아래에 고정한다.
    items[#items + 1] = { kind = "theme", id = "theme", label = TabBar.mode, y = themeY, h = FOLDER_HEIGHT,
      x = MARGIN, w = TOGGLE }
    -- 채팅창 크기 조절과 겹치지 않도록 폭 손잡이는 가장자리가 아니라 안쪽에 둔다.
    items[#items + 1] = { kind = "grip", id = "grip", label = "grip", y = themeY, h = FOLDER_HEIGHT,
      x = right - GRIP, w = GRIP }
    return items, grounds, y + MARGIN - themeY
  end

  local items, grounds, over = build(false, ROOM_HEIGHT)
  if over > 0 then items, grounds, over = build(true, ROOM_HEIGHT) end
  if over > 0 then
    local rooms = 0
    for _, item in ipairs(items) do if item.kind == "room" then rooms = rooms + 1 end end
    if rooms > 0 then items, grounds = build(true, math.max(0, ROOM_HEIGHT - over / rooms)) end
  end
  return items, grounds
end

-- roomID를 y에 놓았을 때의 폴더와 순서. index는 자신을 뺀 위치이고 nil이면 맨 뒤다.
-- 바꿀 것이 없으면 nil을 돌려준다. chip은 강조할 폴더, lineY는 삽입 표시선 위치다.
function TabBar.dropTarget(items, roomID, y)
  local dragged, hit
  for _, item in ipairs(items) do
    if item.id == roomID then dragged = item end
    if not hit and (item.kind == "folder" or item.kind == "room" or item.kind == "divider") and y < item.y + item.h + 1 then hit = item end
  end
  if not dragged or hit == dragged then return nil end
  if not hit then
    if not dragged.folder then return nil end
    local lineY = MARGIN + HEADER + 1
    for _, item in ipairs(items) do
      if item.kind == "divider" or item.kind == "room" and not item.folder then lineY = item.y + item.h + 1 end
    end
    return { lineY = lineY }
  end
  if hit.kind == "folder" then
    if not hit.expanded then return { folder = hit.id, chip = hit.id } end
    return { folder = hit.id, index = 1, lineY = hit.y + hit.h + 1 }
  end
  if hit.kind == "divider" then return { index = 1, lineY = hit.y + hit.h + 1 } end
  local index = 1
  for _, item in ipairs(items) do
    if item.kind == "room" and item.folder == hit.folder and item ~= dragged and item.y + item.h / 2 < y then
      index = index + 1
    end
  end
  local after = y > hit.y + hit.h / 2
  return { folder = hit.folder, index = index, lineY = after and hit.y + hit.h + 1 or hit.y - 1 }
end

local FONTS = { folder = { name = ".AppleSystemUIFontDemi", size = 10.5 },
  room = { name = ".AppleSystemUIFont", size = 12.5 }, active = { name = ".AppleSystemUIFontDemi", size = 12.5 }, title = { name = ".AppleSystemUIFont", size = 11.5 },
  theme = { name = ".AppleSystemUIFont", size = 12 } }

local function styled(kind, text, color, alpha)
  return hs.styledtext.new(text, { font = FONTS[kind], color = { hex = color, alpha = alpha or 1 },
    paragraphStyle = { alignment = "left", lineBreak = "truncateTail" } })
end

local DRAG_THRESHOLD = 4

-- onResize(edge, width)는 가장자리를 끄는 동안, onResize(edge)는 놓았을 때 부른다.
function TabBar.new(onClick, onDrop, onResize)
  local self = setmetatable({ onClick = onClick, onDrop = onDrop, onResize = onResize, items = {} }, TabBar)
  self.canvas = hs.canvas.new({ x = 0, y = 0, w = TabBar.width, h = 100 })
  self.canvas:level(hs.canvas.windowLevels.normal)
  self.canvas:behavior("moveToActiveSpace")
  self.canvas:clickActivating(false)
  self.canvas:canvasMouseEvents(true, false, true, true)
  self.canvas:mouseCallback(function(_, message, _, x, y)
    if message ~= "mouseDown" then return self:hoverAt(message ~= "mouseExit" and x, y) end
    if x <= EDGE and not self.rightClick then return self:pressEdge("left", self.canvas:frame().x + x) end
    for _, item in ipairs(self.items) do
      if item.kind ~= "title" and item.kind ~= "divider" and y >= item.y and y <= item.y + item.h
        and (not item.x or (x >= item.x and x <= item.x + item.w)) then
        if item.kind == "grip" then self:pressEdge("right", self.canvas:frame().x + x)
        elseif self.rightClick then self:later(function() self.onClick(item, true) end)
        else self:press(item, y) end
        return
      end
    end
  end)
  -- 포인터가 탭 바 밖으로 나가도 따라가도록, 누르고 있는 동안만 마우스를 추적한다.
  local types = hs.eventtap.event.types
  self.tap = hs.eventtap.new({ types.leftMouseDragged, types.leftMouseUp }, function(event)
    if event:getType() == types.leftMouseUp then self:release()
    elseif self.drag and self.drag.edge then self:resizeTo(event:location().x)
    else self:dragTo(event:location().y - self.canvas:frame().y) end
    return false
  end)
  -- 캔버스 콜백은 어느 버튼인지 알려주지 않고, 빠른 우클릭은 콜백 시점에 이미 떼어져 있다.
  -- 그래서 누르는 순간의 이벤트로 기억해 둔다.
  self.clickTap = hs.eventtap.new({ types.leftMouseDown, types.rightMouseDown }, function(event)
    self.rightClick = event:getType() == types.rightMouseDown or event:getFlags().ctrl == true
    return false
  end):start()
  return self
end

-- 마우스 콜백 안에서 캔버스를 다시 그리지 않도록 다음 루프로 넘긴다.
-- 타이머를 붙잡아 두지 않으면 실행 전에 GC되어 클릭이 사라질 수 있다.
function TabBar:later(fn) self.pending = hs.timer.doAfter(0, fn) end

function TabBar:press(item, y)
  self.drag = { item = item, startY = y, y = y, moved = false }
  self.tap:start()
  self:checkRelease()
end

-- 뒤에서 도는 앱은 시스템 커서를 바꿀 수 없어서, 손잡이 위에서는 포인터 옆에 화살표를 그린다.
function TabBar:hoverAt(x, y)
  if self.drag then return end
  local hover
  if x and x <= EDGE then hover = { edge = "left", x = x, y = y } end
  for _, item in ipairs(x and self.items or {}) do
    if item.kind == "grip" and x >= item.x and x <= item.x + item.w and y >= item.y and y <= item.y + item.h then
      hover = { edge = "right", x = x, y = y }
    end
  end
  if not hover and not self.hover then return end
  self.hover = hover
  self:later(function() self:render() end)
end

function TabBar:pressEdge(edge, x)
  self.hover = { edge = edge, x = EDGE / 2, y = self.hover and self.hover.y or self.canvas:frame().h / 2 }
  self.drag = { edge = edge, startX = x, startWidth = TabBar.width }
  self.tap:start()
  self:checkRelease()
end

-- 끄는 이벤트가 밀리지 않도록 마지막 위치만 다음 루프에서 처리한다.
function TabBar:resizeTo(x)
  local drag = self.drag
  local delta = drag.edge == "right" and x - drag.startX or drag.startX - x
  drag.width = math.floor(math.max(TabBar.minWidth, math.min(TabBar.maxWidth, drag.startWidth + delta)))
  if drag.waiting then return end
  drag.waiting = true
  self:later(function()
    drag.waiting = false
    if self.drag == drag then self.onResize(drag.edge, drag.width) end
  end)
end

function TabBar:dragTo(y)
  local drag = self.drag
  if not drag or drag.item.kind ~= "room" then return end
  if not drag.moved and math.abs(y - drag.startY) < DRAG_THRESHOLD then return end
  drag.moved, drag.y = true, y
  self:render()
end

function TabBar:release()
  local drag = self.drag
  if not drag then return end
  self.drag = nil
  self.tap:stop()
  if drag.edge then
    return self:later(function()
      if drag.width then self.onResize(drag.edge, drag.width) end
      self.hover = nil
      self.onResize(drag.edge)
      self:render()
    end)
  end
  if not drag.moved then return self:later(function() self.onClick(drag.item, false) end) end
  local target = TabBar.dropTarget(self.items, drag.item.id, drag.y)
  self:later(function()
    self:render()
    if target then self.onDrop(drag.item.id, target) end
  end)
end

-- 추적을 시작하기 전에 버튼을 뗐다면 놓은 이벤트가 오지 않는다.
function TabBar:checkRelease()
  if self.drag and not hs.eventtap.checkMouseButtons().left then self:release() end
end

function TabBar:draw(items, grounds)
  self.items, self.grounds = items, grounds
  self:render()
end

function TabBar:render()
  local items = self.items
  local drag = self.drag and self.drag.moved and self.drag
  local target = drag and TabBar.dropTarget(items, drag.item.id, drag.y)
  local theme, left, width = TabBar.themes[TabBar.mode], MARGIN, TabBar.width - MARGIN * 2
  local function box(x, y, w, h, radius, color, alpha)
    return { type = "rectangle", action = "fill", frame = { x = x, y = y, w = w, h = h },
      roundedRectRadii = { xRadius = radius, yRadius = radius }, fillColor = { hex = color, alpha = alpha or 1 } }
  end
  local function line(points, color)
    return { type = "segments", action = "stroke", coordinates = points, strokeWidth = 1.4,
      strokeColor = { hex = color }, strokeCapStyle = "round", strokeJoinStyle = "round" }
  end
  local elements = { { type = "rectangle", action = "fill", fillColor = { hex = theme.background },
    roundedRectRadii = { xRadius = 9, yRadius = 9 } } }
  local function text(t, x, y, w, h)
    local th = hs.drawing.getTextDrawingSize(t).h
    elements[#elements + 1] = { type = "text", text = t, action = "fill", frame = { x = x, y = y + (h - th) / 2, w = w, h = th } }
  end
  local function arrows(cx, cy, color)
    elements[#elements + 1] = line({ { x = cx - 7, y = cy }, { x = cx + 7, y = cy } }, color)
    for _, side in ipairs({ -1, 1 }) do
      elements[#elements + 1] = line({ { x = cx + side * 4, y = cy - 3 }, { x = cx + side * 7, y = cy },
        { x = cx + side * 4, y = cy + 3 } }, color)
    end
  end
  local function dot(cx, cy, alpha)
    elements[#elements + 1] = { type = "circle", action = "fill", radius = LIGHT / 2, center = { x = cx, y = cy },
      fillColor = { hex = theme.unread, alpha = alpha or 1 } }
  end
  -- 폴더 안 방들 왼쪽의 색 띠
  for _, ground in ipairs(self.grounds) do
    elements[#elements + 1] = box(left + 4, ground.y, 2, ground.h, 1, TabBar.colors[ground.color] or TabBar.colors.slate)
  end
  local function drawItem(item, y, ghost)
    local alpha = ghost and 1 or drag and item.id == drag.item.id and 0.3 or 1
    if item.kind == "title" then
      text(styled("title", item.label, theme.dim), left + 4, y, width / 2, item.h)
    elseif item.kind == "newFolder" or item.kind == "add" then
      local cx, cy = item.x + item.w / 2, y + item.h / 2
      if item.kind == "add" then
        elements[#elements + 1] = line({ { x = cx - 6, y = cy }, { x = cx + 6, y = cy } }, theme.dim)
        elements[#elements + 1] = line({ { x = cx, y = cy - 6 }, { x = cx, y = cy + 6 } }, theme.dim)
      else -- 겹친 층 모양(Herdr의 새 섹션 버튼)
        local function layer(dy, closed)
          local pts = closed and { { x = cx - 6, y = cy - 2 + dy }, { x = cx, y = cy - 5 + dy }, { x = cx + 6, y = cy - 2 + dy },
            { x = cx, y = cy + 1 + dy }, { x = cx - 6, y = cy - 2 + dy } }
            or { { x = cx - 6, y = cy + 1 + dy }, { x = cx, y = cy + 4 + dy }, { x = cx + 6, y = cy + 1 + dy } }
          elements[#elements + 1] = line(pts, theme.dim)
        end
        layer(0, true); layer(0, false); layer(3, false)
      end
    elseif item.kind == "folder" then
      local color = TabBar.colors[item.color] or TabBar.colors.slate
      if target and target.chip == item.id then elements[#elements + 1] = box(left, y, width, item.h, 6, theme.raised) end
      local name = styled("folder", item.label, color)
      local nw = math.min(hs.drawing.getTextDrawingSize(name).w + 1, width - 40)
      text(name, left + 4, y, nw, item.h)
      local x = left + 4 + nw + 6
      if item.count then
        local count = styled("folder", tostring(item.count), theme.dim)
        local cw = hs.drawing.getTextDrawingSize(count).w + 1
        text(count, x, y, cw, item.h)
        x = x + cw + 6
      end
      local stop = left + width - (item.unread and LIGHT + 10 or 2)
      if stop > x then elements[#elements + 1] = box(x, y + item.h / 2, stop - x, 1, 0, theme.line) end
      if item.unread then dot(left + width - PADDING / 2 - LIGHT / 2, y + item.h / 2) end
    elseif item.kind == "room" then
      if ghost then elements[#elements + 1] = box(left, y, width, item.h, 6, theme.raised, 0.9)
      elseif item.active then
        elements[#elements + 1] = box(left + INDENT - 5, y + 1, width - INDENT + 5, item.h - 2, 6, theme.active, alpha)
      end
      local x = left + INDENT
      local strong = item.active or ghost
      local lightSpace = item.unread and LIGHT + 8 or 0
      text(styled(strong and "active" or "room", item.label, strong and theme.text or theme.muted, alpha),
        x, y, left + width - x - lightSpace, item.h)
      if item.unread then dot(left + width - PADDING / 2 - LIGHT / 2, y + item.h / 2, alpha) end
    elseif item.kind == "divider" then
      elements[#elements + 1] = box(left + 2, y + item.h / 2, width - 4, 1, 0, theme.dim, 0.6)
    elseif item.kind == "grip" then -- 좌우 화살표
      local on = self.hover and self.hover.edge == "right"
      elements[#elements + 1] = box(item.x, y, item.w, item.h, item.h / 2, on and theme.knob or theme.line)
      arrows(item.x + item.w / 2, y + item.h / 2, on and theme.text or theme.dim)
    else -- 화면 모드 토글: 해와 달 중 현재 모드 쪽에 손잡이가 놓인다.
      local half = item.w / 2
      elements[#elements + 1] = box(item.x, y, item.w, item.h, item.h / 2, theme.line)
      elements[#elements + 1] = box(item.x + (item.label == "dark" and half or 0) + 2, y + 2, half - 4, item.h - 4,
        (item.h - 4) / 2, theme.knob)
      for i, mode in ipairs({ "light", "dark" }) do
        local glyph = styled("theme", mode == "light" and "☀" or "☾", mode == item.label and theme.text or theme.dim)
        local w = hs.drawing.getTextDrawingSize(glyph).w + 1
        text(glyph, item.x + half * (i - 0.5) - w / 2, y, w, item.h)
      end
    end
  end
  -- 폭 조절 손잡이
  local hover, height = self.hover, self.canvas:frame().h
  local onEdge = hover and hover.edge == "left"
  elements[#elements + 1] = box(3, height / 2 - 24, 4, 48, 2, theme.dim)
  for _, item in ipairs(items) do drawItem(item, item.y) end
  if target and target.lineY then
    elements[#elements + 1] = box(left, target.lineY - 1, width, 2, 1, theme.text)
  end
  if drag then
    local y = drag.item.y + drag.y - drag.startY
    drawItem(drag.item, math.max(0, math.min(self.canvas:frame().h - drag.item.h, y)), true)
  end
  if onEdge then
    local y = math.max(10, math.min(height - 10, hover.y))
    elements[#elements + 1] = box(hover.x + 14, y - 10, 28, 20, 10, theme.text)
    arrows(hover.x + 28, y, theme.background)
  end
  self.canvas:replaceElements(elements)
end

function TabBar:setFrame(frame) self.canvas:frame(frame) end
function TabBar:isShowing() return self.canvas:isShowing() end

-- 다시 띄우면 다른 앱이 활성 상태여도 맨 앞에 놓인다.
function TabBar:raise()
  self.canvas:hide()
  self.canvas:show()
end

function TabBar:windowID()
  local f, pid = self.canvas:frame(), hs.processInfo.processID
  for _, w in ipairs(hs.window.list(false) or {}) do
    local b = w.kCGWindowBounds
    if w.kCGWindowOwnerPID == pid and b.Height == f.h and b.X == f.x and b.Y == f.y then
      return w.kCGWindowNumber
    end
  end
end

function TabBar:hide() self.canvas:hide() end
function TabBar:delete()
  self.tap:stop()
  self.clickTap:stop()
  self.canvas:delete()
end

return TabBar
