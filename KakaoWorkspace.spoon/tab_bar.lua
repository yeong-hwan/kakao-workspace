-- 상단 탭 바. layout은 순수 함수이고 나머지는 hs.canvas로 그린다.
local TabBar = { height = 36 }
TabBar.__index = TabBar

-- 크기, 색, 접힘 규칙은 Herdr의 상단 탭바를 따른다.
local ITEM_HEIGHT, PLUS_WIDTH, MAX_LABEL, MIN_TAB = 21, 28, 170, 34
local TAB_PADDING, CHIP_PADDING, SECTION_GAP = 7, 8, 8
TabBar.theme = { background = "#262427", active = "#1A181B", text = "#FCFCFA", muted = "#8B888F" }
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

local FONTS = { folder = { name = ".AppleSystemUIFontDemi", size = 10.5 },
  room = { name = ".AppleSystemUIFont", size = 12.5 }, add = { name = ".AppleSystemUIFont", size = 16 } }

local function styled(kind, text, color)
  return hs.styledtext.new(text, { font = FONTS[kind], color = { hex = color },
    paragraphStyle = { alignment = "center", lineBreak = "truncateTail" } })
end

function TabBar.measure(kind, text)
  return math.ceil(hs.drawing.getTextDrawingSize(styled(kind, text, "#FFFFFF")).w) + 1
end

function TabBar.new(onClick)
  local self = setmetatable({ onClick = onClick, items = {} }, TabBar)
  self.canvas = hs.canvas.new({ x = 0, y = 0, w = 100, h = TabBar.height })
  self.canvas:level(hs.canvas.windowLevels.normal)
  self.canvas:behavior("moveToActiveSpace")
  self.canvas:clickActivating(false)
  self.canvas:canvasMouseEvents(true, false, false, false)
  self.canvas:mouseCallback(function(_, _, _, x)
    local buttons = hs.eventtap.checkMouseButtons()
    for _, item in ipairs(self.items) do
      if x >= item.x and x <= item.x + item.w then
        -- 콜백 안에서 캔버스를 다시 그리지 않도록 다음 루프로 넘긴다.
        -- 타이머를 붙잡아 두지 않으면 실행 전에 GC되어 클릭이 사라질 수 있다.
        self.clickTimer = hs.timer.doAfter(0, function() self.onClick(item, buttons.right == true) end)
        return
      end
    end
  end)
  return self
end

function TabBar:draw(items, ground)
  self.items = items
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
  for _, item in ipairs(items) do
    local ink, padding = theme.muted, 0
    if item.kind == "folder" then
      ink, padding = theme.background, CHIP_PADDING
      elements[#elements + 1] = box(item.x, top, item.w, ITEM_HEIGHT, 6, TabBar.colors[item.color] or TabBar.colors.slate)
    elseif item.kind == "room" then
      padding = TAB_PADDING
      if item.active then
        ink = theme.text
        elements[#elements + 1] = box(item.x, top, item.w, ITEM_HEIGHT, 7, theme.active)
      end
    end
    local text = styled(item.kind, item.label, ink)
    local textHeight = hs.drawing.getTextDrawingSize(text).h
    elements[#elements + 1] = { type = "text", text = text,
      frame = { x = item.x + padding - 1, y = (h - textHeight) / 2, w = math.max(0, item.w - padding * 2 + 2), h = textHeight } }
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
function TabBar:delete() self.canvas:delete() end

return TabBar
