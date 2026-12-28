-- 상단 탭 바. layout은 순수 함수이고 나머지는 hs.canvas로 그린다.
local TabBar = { height = 36 }
TabBar.__index = TabBar

-- 크기, 색, 접힘 규칙은 Herdr의 상단 탭바를 따른다.
local ITEM_HEIGHT, PLUS_WIDTH, MAX_LABEL, MIN_TAB = 21, 28, 170, 34
local TAB_PADDING, CHIP_PADDING, SECTION_GAP = 7, 8, 8
TabBar.theme = { background = "#262427", active = "#1A181B", text = "#FCFCFA", muted = "#8B888F", raised = "#4A474D" }
TabBar.colors = {
  red = "#FF7272", orange = "#E8915A", yellow = "#EDB23E", lime = "#B5C95A", cyan = "#78BCE4",
  blue = "#3AB0E0", purple = "#A093E2", pink = "#E07BA8", slate = "#7D8FB3",
}
TabBar.colorOrder = { "red", "orange", "yellow", "lime", "cyan", "blue", "purple", "pink", "slate" }

-- 미분류 방과 활성 폴더의 방만 펼치고, 나머지 폴더는 방 개수를 담은 이름표로 접는다.
-- measure(kind, text)는 글자 폭을 돌려준다.
-- 두 번째 반환값은 펼친 폴더의 이름표부터 마지막 탭까지 감싸는 바탕이다.
function TabBar.layout(groups, active, activeFolder, titles, width, measure)
  local items, tabWidths, x, ground = {}, 0, 4, nil
  local function add(item, gap)
    x = x + gap
    item.gap = gap
    items[#items + 1] = item
    x = x + item.w
  end
  for _, group in ipairs(groups) do
    local folder = group.folder
    local expanded = not folder or folder.id == activeFolder
    if folder then
      local label = expanded and folder.name or ("%s %d"):format(folder.name, #group.rooms)
      add({ kind = "folder", id = folder.id, color = folder.color, expanded = expanded, label = label,
        w = math.min(150, measure("folder", label) + CHIP_PADDING * 2) }, #items == 0 and 2 or SECTION_GAP)
    end
    if expanded then
      for _, roomID in ipairs(group.rooms) do
        local label = titles[roomID] or "…"
        add({ kind = "room", id = roomID, label = label, active = roomID == active, folder = folder and folder.id,
          w = math.min(MAX_LABEL, measure("room", label)) + TAB_PADDING * 2 }, 4)
        tabWidths = tabWidths + items[#items].w
      end
    end
  end
  add({ kind = "add", id = "add", label = "+", w = PLUS_WIDTH }, 4)

  -- 넘치면 채팅방 탭만 같은 비율로 줄인다.
  local over = x + 4 - width
  local scale = over > 0 and tabWidths > 0 and math.max(0, (tabWidths - over) / tabWidths) or 1
  x = 4
  for _, item in ipairs(items) do
    x = x + item.gap
    item.x = x
    if item.kind == "room" then item.w = math.max(scale < 1 and 0 or MIN_TAB, item.w * scale) end
    x = x + item.w
    if item.kind == "folder" and item.expanded then
      ground = { x = item.x - 4, w = item.w + 8, color = item.color }
    elseif ground and item.folder == activeFolder and item.kind == "room" then
      ground.w = x + 4 - ground.x
    end
  end
  return items, ground
end

-- roomID를 x에 놓았을 때의 폴더와 순서. index는 자신을 뺀 위치이고 nil이면 맨 뒤다.
-- 바꿀 것이 없으면 nil을 돌려준다. chip은 강조할 폴더, lineX는 삽입 표시선 위치다.
function TabBar.dropTarget(items, roomID, x)
  local dragged, hit
  for _, item in ipairs(items) do
    if item.id == roomID then dragged = item end
    if not hit and item.kind ~= "add" and x < item.x + item.w + 2 then hit = item end
  end
  if not dragged or hit == dragged then return nil end
  if not hit then
    if not dragged.folder then return nil end
    local lineX = 4
    for _, item in ipairs(items) do
      if item.kind == "room" and not item.folder then lineX = item.x + item.w + 2 end
    end
    return { lineX = lineX }
  end
  if hit.kind == "folder" then
    if not hit.expanded then return { folder = hit.id, chip = hit.id } end
    return { folder = hit.id, index = 1, lineX = hit.x + hit.w + 2 }
  end
  local index = 1
  for _, item in ipairs(items) do
    if item.kind == "room" and item.folder == hit.folder and item ~= dragged and item.x + item.w / 2 < x then
      index = index + 1
    end
  end
  local after = x > hit.x + hit.w / 2
  return { folder = hit.folder, index = index, lineX = after and hit.x + hit.w + 2 or hit.x - 2 }
end

local FONTS = { folder = { name = ".AppleSystemUIFontDemi", size = 10.5 },
  room = { name = ".AppleSystemUIFont", size = 12.5 }, add = { name = ".AppleSystemUIFont", size = 16 } }

local function styled(kind, text, color, alpha)
  return hs.styledtext.new(text, { font = FONTS[kind], color = { hex = color, alpha = alpha or 1 },
    paragraphStyle = { alignment = "center", lineBreak = "truncateTail" } })
end

function TabBar.measure(kind, text)
  return math.ceil(hs.drawing.getTextDrawingSize(styled(kind, text, "#FFFFFF")).w) + 1
end

local DRAG_THRESHOLD = 4

function TabBar.new(onClick, onDrop)
  local self = setmetatable({ onClick = onClick, onDrop = onDrop, items = {} }, TabBar)
  self.canvas = hs.canvas.new({ x = 0, y = 0, w = 100, h = TabBar.height })
  self.canvas:level(hs.canvas.windowLevels.normal)
  self.canvas:behavior("moveToActiveSpace")
  self.canvas:clickActivating(false)
  self.canvas:canvasMouseEvents(true, false, false, false)
  self.canvas:mouseCallback(function(_, _, _, x)
    local buttons = hs.eventtap.checkMouseButtons()
    for _, item in ipairs(self.items) do
      if x >= item.x and x <= item.x + item.w then
        if buttons.right then self:later(function() self.onClick(item, true) end)
        else self:press(item, x) end
        return
      end
    end
  end)
  -- 포인터가 탭 바 밖으로 나가도 따라가도록, 누르고 있는 동안만 마우스를 추적한다.
  local types = hs.eventtap.event.types
  self.tap = hs.eventtap.new({ types.leftMouseDragged, types.leftMouseUp }, function(event)
    if event:getType() == types.leftMouseUp then self:release()
    else self:dragTo(event:location().x - self.canvas:frame().x) end
    return false
  end)
  return self
end

-- 마우스 콜백 안에서 캔버스를 다시 그리지 않도록 다음 루프로 넘긴다.
-- 타이머를 붙잡아 두지 않으면 실행 전에 GC되어 클릭이 사라질 수 있다.
function TabBar:later(fn) self.pending = hs.timer.doAfter(0, fn) end

function TabBar:press(item, x)
  self.drag = { item = item, startX = x, x = x, moved = false }
  self.tap:start()
  self:checkRelease()
end

function TabBar:dragTo(x)
  local drag = self.drag
  if not drag or drag.item.kind ~= "room" then return end
  if not drag.moved and math.abs(x - drag.startX) < DRAG_THRESHOLD then return end
  drag.moved, drag.x = true, x
  self:render()
end

function TabBar:release()
  local drag = self.drag
  if not drag then return end
  self.drag = nil
  self.tap:stop()
  if not drag.moved then return self:later(function() self.onClick(drag.item, false) end) end
  local target = TabBar.dropTarget(self.items, drag.item.id, drag.x)
  self:later(function()
    self:render()
    if target then self.onDrop(drag.item.id, target) end
  end)
end

-- 추적을 시작하기 전에 버튼을 뗐다면 놓은 이벤트가 오지 않는다.
function TabBar:checkRelease()
  if self.drag and not hs.eventtap.checkMouseButtons().left then self:release() end
end

function TabBar:draw(items, ground)
  self.items, self.ground = items, ground
  self:render()
end

function TabBar:render()
  local items, ground = self.items, self.ground
  local drag = self.drag and self.drag.moved and self.drag
  local target = drag and TabBar.dropTarget(items, drag.item.id, drag.x)
  local theme, h = TabBar.theme, TabBar.height
  local top = (h - ITEM_HEIGHT) / 2
  local function box(x, y, w, height, radius, color, alpha)
    return { type = "rectangle", action = "fill", frame = { x = x, y = y, w = w, h = height },
      roundedRectRadii = { xRadius = radius, yRadius = radius }, fillColor = { hex = color, alpha = alpha or 1 } }
  end
  local elements = { { type = "rectangle", action = "fill", fillColor = { hex = theme.background },
    roundedRectRadii = { xRadius = 9, yRadius = 9 } } }
  if ground then
    elements[#elements + 1] = box(ground.x, 3, ground.w, h - 6, 9, TabBar.colors[ground.color] or TabBar.colors.slate, 0.15)
  end
  local function drawItem(item, x, ghost)
    local ink, padding = theme.muted, 0
    local alpha = ghost and 0.55 or drag and item.id == drag.item.id and 0.3 or 1
    if item.kind == "folder" then
      ink, padding = theme.background, CHIP_PADDING
      if target and target.chip == item.id then
        elements[#elements + 1] = box(x - 3, top - 3, item.w + 6, ITEM_HEIGHT + 6, 8, theme.text)
      end
      elements[#elements + 1] = box(x, top, item.w, ITEM_HEIGHT, 6, TabBar.colors[item.color] or TabBar.colors.slate)
    elseif item.kind == "room" then
      padding = TAB_PADDING
      if item.active or ghost then
        ink = theme.text
        elements[#elements + 1] = box(x, top, item.w, ITEM_HEIGHT, 7, ghost and theme.raised or theme.active, alpha)
      end
    end
    local text = styled(item.kind, item.label, ink, ghost and 1 or alpha)
    local textHeight = hs.drawing.getTextDrawingSize(text).h
    elements[#elements + 1] = { type = "text", text = text, action = "fill",
      frame = { x = x + padding - 1, y = (h - textHeight) / 2, w = math.max(0, item.w - padding * 2 + 2), h = textHeight } }
  end
  for _, item in ipairs(items) do drawItem(item, item.x) end
  if target and target.lineX then
    elements[#elements + 1] = box(target.lineX - 1, 5, 2, h - 10, 1, theme.text)
  end
  if drag then
    local x = drag.item.x + drag.x - drag.startX
    drawItem(drag.item, math.max(0, math.min(self.canvas:frame().w - drag.item.w, x)), true)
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
  self.canvas:delete()
end

return TabBar
