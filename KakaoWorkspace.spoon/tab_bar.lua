-- 채팅창 왼쪽의 사이드 탭. layout은 순수 함수이고 나머지는 hs.canvas로 그린다.
local TabBar = { width = 170 }
TabBar.__index = TabBar

local ROOM_HEIGHT, FOLDER_HEIGHT, MARGIN, SECTION_GAP, PADDING, LIGHT = 28, 21, 8, 12, 8, 8
TabBar.themes = {
  dark = { background = "#262427", active = "#1A181B", text = "#FCFCFA", muted = "#8B888F", raised = "#4A474D",
    unread = "#FF5F57", ground = 0.15 },
  light = { background = "#F1F0F2", active = "#FFFFFF", text = "#262427", muted = "#6C6871", raised = "#D8D5DC",
    unread = "#E5342B", ground = 0.25 },
}
TabBar.mode = "dark"
local CHIP_INK = "#262427"
TabBar.colors = {
  red = "#FF7272", orange = "#E8915A", yellow = "#EDB23E", lime = "#B5C95A", cyan = "#78BCE4",
  blue = "#3AB0E0", purple = "#A093E2", pink = "#E07BA8", slate = "#7D8FB3",
}
TabBar.colorOrder = { "red", "orange", "yellow", "lime", "cyan", "blue", "purple", "pink", "slate" }
TabBar.colorNames = { red = "빨강", orange = "주황", yellow = "노랑", lime = "연두", cyan = "하늘",
  blue = "파랑", purple = "보라", pink = "분홍", slate = "회청" }

-- 모든 폴더를 펼치고, 높이가 모자라면 활성 폴더만 남기고 접는다. 그래도 넘치면 탭 높이를 줄인다.
-- 두 번째 반환값은 펼친 폴더마다 이름표부터 마지막 탭까지 감싸는 바탕이다.
function TabBar.layout(groups, active, activeFolder, titles, unread, height)
  local themeY = height - MARGIN - FOLDER_HEIGHT
  local function build(collapse, roomHeight)
    local items, grounds, y = {}, {}, MARGIN
    local function add(item, gap, h)
      item.y, item.h = y + (#items > 0 and gap or 0), h
      items[#items + 1] = item
      y = item.y + h
    end
    for _, group in ipairs(groups) do
      local folder, ground = group.folder, nil
      local expanded = not folder or not collapse or folder.id == activeFolder
      if folder then
        local item = { kind = "folder", id = folder.id, color = folder.color, expanded = expanded,
          label = expanded and folder.name or ("%s %d"):format(folder.name, #group.rooms) }
        add(item, SECTION_GAP, FOLDER_HEIGHT)
        if expanded then
          ground = { y = item.y - 4, color = folder.color }
          grounds[#grounds + 1] = ground
        else
          for _, roomID in ipairs(group.rooms) do item.unread = item.unread or unread[roomID] end
        end
      end
      if expanded then
        for _, roomID in ipairs(group.rooms) do
          add({ kind = "room", id = roomID, label = titles[roomID] or "…", active = roomID == active,
            unread = unread[roomID], folder = folder and folder.id }, 2, roomHeight)
        end
      end
      if ground then ground.h = y + 4 - ground.y end
    end
    add({ kind = "add", id = "add", label = "+" }, SECTION_GAP, FOLDER_HEIGHT)
    -- 화면 모드 전환은 맨 아래에 고정한다.
    items[#items + 1] = { kind = "theme", id = "theme", y = themeY, h = FOLDER_HEIGHT,
      label = TabBar.mode == "dark" and "☀ 라이트 모드" or "☾ 다크 모드" }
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
    if not hit and (item.kind == "folder" or item.kind == "room") and y < item.y + item.h + 1 then hit = item end
  end
  if not dragged or hit == dragged then return nil end
  if not hit then
    if not dragged.folder then return nil end
    local lineY = MARGIN / 2
    for _, item in ipairs(items) do
      if item.kind == "room" and not item.folder then lineY = item.y + item.h + 1 end
    end
    return { lineY = lineY }
  end
  if hit.kind == "folder" then
    if not hit.expanded then return { folder = hit.id, chip = hit.id } end
    return { folder = hit.id, index = 1, lineY = hit.y + hit.h + 1 }
  end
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
  room = { name = ".AppleSystemUIFont", size = 12.5 }, add = { name = ".AppleSystemUIFont", size = 16 },
  theme = { name = ".AppleSystemUIFont", size = 11.5 } }

local function styled(kind, text, color, alpha)
  return hs.styledtext.new(text, { font = FONTS[kind], color = { hex = color, alpha = alpha or 1 },
    paragraphStyle = { alignment = kind == "add" and "center" or "left", lineBreak = "truncateTail" } })
end

local DRAG_THRESHOLD = 4

function TabBar.new(onClick, onDrop)
  local self = setmetatable({ onClick = onClick, onDrop = onDrop, items = {} }, TabBar)
  self.canvas = hs.canvas.new({ x = 0, y = 0, w = TabBar.width, h = 100 })
  self.canvas:level(hs.canvas.windowLevels.normal)
  self.canvas:behavior("moveToActiveSpace")
  self.canvas:clickActivating(false)
  self.canvas:canvasMouseEvents(true, false, false, false)
  self.canvas:mouseCallback(function(_, _, _, _, y)
    for _, item in ipairs(self.items) do
      if y >= item.y and y <= item.y + item.h then
        if self.rightClick then self:later(function() self.onClick(item, true) end)
        else self:press(item, y) end
        return
      end
    end
  end)
  -- 포인터가 탭 바 밖으로 나가도 따라가도록, 누르고 있는 동안만 마우스를 추적한다.
  local types = hs.eventtap.event.types
  self.tap = hs.eventtap.new({ types.leftMouseDragged, types.leftMouseUp }, function(event)
    if event:getType() == types.leftMouseUp then self:release()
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
  local elements = { { type = "rectangle", action = "fill", fillColor = { hex = theme.background },
    roundedRectRadii = { xRadius = 9, yRadius = 9 } } }
  for _, ground in ipairs(self.grounds) do
    elements[#elements + 1] = box(left - 4, ground.y, width + 8, ground.h, 9,
      TabBar.colors[ground.color] or TabBar.colors.slate, theme.ground)
  end
  local function drawItem(item, y, ghost)
    local ink = item.unread and theme.text or theme.muted
    local alpha = ghost and 0.55 or drag and item.id == drag.item.id and 0.3 or 1
    if item.kind == "folder" then
      ink = CHIP_INK
      if target and target.chip == item.id then
        elements[#elements + 1] = box(left - 3, y - 3, width + 6, item.h + 6, 8, theme.text)
      end
      elements[#elements + 1] = box(left, y, width, item.h, 6, TabBar.colors[item.color] or TabBar.colors.slate)
    elseif item.active or ghost then
      ink = theme.text
      elements[#elements + 1] = box(left, y, width, item.h, 7, ghost and theme.raised or theme.active, alpha)
    end
    local text = styled(item.kind, item.label, ink, ghost and 1 or alpha)
    local textHeight = hs.drawing.getTextDrawingSize(text).h
    local lightSpace = item.unread and LIGHT + 6 or 0
    elements[#elements + 1] = { type = "text", text = text, action = "fill",
      frame = { x = left + PADDING, y = y + (item.h - textHeight) / 2, w = width - PADDING * 2 - lightSpace, h = textHeight } }
    if item.unread then
      if item.kind == "folder" then -- 폴더 색에 묻히지 않도록 어두운 테두리를 두른다.
        local size = LIGHT + 5
        elements[#elements + 1] = box(left + width - PADDING - LIGHT / 2 - size / 2, y + (item.h - size) / 2,
          size, size, size / 2, CHIP_INK)
      end
      elements[#elements + 1] = { type = "circle", action = "fill", radius = LIGHT / 2,
        center = { x = left + width - PADDING - LIGHT / 2, y = y + item.h / 2 },
        fillColor = { hex = theme.unread, alpha = alpha }, withShadow = true,
        shadow = { blurRadius = 6, color = { hex = theme.unread }, offset = { w = 0, h = 0 } } }
    end
  end
  for _, item in ipairs(items) do drawItem(item, item.y) end
  if target and target.lineY then
    elements[#elements + 1] = box(left, target.lineY - 1, width, 2, 1, theme.text)
  end
  if drag then
    local y = drag.item.y + drag.y - drag.startY
    drawItem(drag.item, math.max(0, math.min(self.canvas:frame().h - drag.item.h, y)), true)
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
