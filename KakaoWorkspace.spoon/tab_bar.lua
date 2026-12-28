-- 상단 탭 바. layout은 순수 함수이고 나머지는 hs.canvas로 그린다.
local TabBar = { height = 36 }
TabBar.__index = TabBar

local GAP, PLUS_WIDTH, MAX_TAB, CHIP = 4, 28, 160, 84
TabBar.colors = {
  blue = { hex = "#4C8DF6" }, orange = { hex = "#F2994A" }, green = { hex = "#4CAF7A" },
  purple = { hex = "#9B6DD6" }, red = { hex = "#E5605E" }, gray = { hex = "#8E8E93" },
}

-- 미분류 방과 활성 폴더의 방만 펼치고, 나머지 폴더는 방 개수를 담은 칩으로 접는다.
function TabBar.layout(groups, active, activeFolder, titles, width)
  local items, tabs = {}, 0
  for _, group in ipairs(groups) do
    local folder = group.folder
    local expanded = not folder or folder.id == activeFolder
    if folder then
      items[#items + 1] = {
        kind = "folder", id = folder.id, color = folder.color, expanded = expanded,
        label = expanded and folder.name or ("%s %d"):format(folder.name, #group.rooms),
      }
    end
    if expanded then
      for _, roomID in ipairs(group.rooms) do
        tabs = tabs + 1
        items[#items + 1] = {
          kind = "room", id = roomID, label = titles[roomID] or "…",
          color = folder and folder.color, active = roomID == active,
        }
      end
    end
  end
  items[#items + 1] = { kind = "add", id = "add", label = "+" }

  local chips = #items - tabs - 1
  local free = width - PLUS_WIDTH - GAP * (#items + 1) - chips * CHIP
  local tabWidth = tabs > 0 and math.max(0, math.min(MAX_TAB, free / tabs)) or 0
  local x = GAP
  for _, item in ipairs(items) do
    item.x = x
    item.w = item.kind == "room" and tabWidth or item.kind == "folder" and CHIP or PLUS_WIDTH
    x = x + item.w + GAP
  end
  return items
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
        hs.timer.doAfter(0, function() self.onClick(item, buttons.right == true) end)
        return
      end
    end
  end)
  return self
end

function TabBar:draw(items)
  self.items = items
  local h = TabBar.height
  local elements = { {
    type = "rectangle", action = "fill", fillColor = { hex = "#242426" },
    roundedRectRadii = { xRadius = 8, yRadius = 8 },
  } }
  for _, item in ipairs(items) do
    local color = TabBar.colors[item.color] or TabBar.colors.gray
    elements[#elements + 1] = {
      type = "rectangle", action = "fill",
      frame = { x = item.x, y = 5, w = item.w, h = h - 10 },
      roundedRectRadii = { xRadius = 6, yRadius = 6 },
      fillColor = item.active and { hex = "#F5F5F7" }
        or item.kind == "folder" and { hex = color.hex, alpha = item.expanded and 0.95 or 0.55 }
        or { hex = "#3A3A3C" },
    }
    elements[#elements + 1] = {
      type = "text", frame = { x = item.x + 6, y = 9, w = math.max(0, item.w - 12), h = h - 16 },
      text = hs.styledtext.new(item.label, {
        font = { name = ".AppleSystemUIFont", size = 12 },
        color = { hex = item.active and "#1C1C1E" or "#FFFFFF" },
        paragraphStyle = { alignment = "center", lineBreak = "truncateTail" },
      }),
    }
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
