--- KakaoWorkspace: 카카오톡 채팅창을 폴더와 탭으로 전환한다.
local obj = { name = "KakaoWorkspace", version = "0.1", license = "MIT" }

local here = debug.getinfo(1, "S").source:match("^@(.*/)")
local FolderKeeper = dofile(here .. "folder_keeper.lua")
local WM = dofile(here .. "window_manager.lua")
local TabBar = dofile(here .. "tab_bar.lua")

local STATE_DIR = os.getenv("HOME") .. "/Library/Application Support/KakaoWorkspace"
local STATE_FILE = STATE_DIR .. "/state.json"
local COLORS = { "blue", "orange", "green", "purple", "red", "gray" }

function obj:save()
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
      self.keeper:closeRoom(id)
      self.windows[id], self.titles[id] = nil, nil
      changed = true
    end
  end
  local new = {}
  for id, win in pairs(visible) do
    self.titles[id] = win:title()
    if not self.keeper:hasRoom(id) then new[#new + 1] = id end
  end
  table.sort(new)
  for _, id in ipairs(new) do self.keeper:openRoom(id); changed = true end
  if changed then self:save() end
  return app
end

function obj:refresh()
  local app = self:sync()
  local win = app and app:isFrontmost() and app:focusedWindow()
  local id = win and win:id() and WM.roomID(app, win)
  if not id or not self.keeper:hasRoom(id) or win:isFullScreen() then return self:hide() end

  if self.keeper.active ~= id then self.keeper:activate(id); self:save() end
  local f, top = win:frame(), win:screen():frame().y
  if f.y < top + TabBar.height then
    local bottom = f.y + f.h
    f.y = top + TabBar.height
    f.h = bottom - f.y
    win:setFrame(f, 0)
    f = win:frame()
  end
  self.bar:draw(
    TabBar.layout(self.keeper:groups(), id, self.keeper:folderOf(id), self.titles, f.w),
    { x = f.x, y = f.y - TabBar.height, w = f.w, h = TabBar.height })
  self.bar:show()
  for _, key in ipairs(self.hotkeys) do key:enable() end
end

function obj:hide()
  self.bar:hide()
  for _, key in ipairs(self.hotkeys) do key:disable() end
end

-- 현재 방과 같은 자리에 겹쳐 놓고 전환한다.
function obj:switchTo(id)
  local win, current = self.windows[id], self.windows[self.keeper.active]
  if not win or id == self.keeper.active then return end
  if current then win:setFrame(current:frame(), 0) end
  win:focus()
  self:refresh()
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
    folder = self.keeper:createFolder(name, COLORS[#self.keeper.state.folders.list % #COLORS + 1])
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

function obj:folderMenu(id)
  local folder, index = self.keeper:folder(id)
  local function move(to)
    return function() self.keeper:moveFolder(id, to); self:save(); self:refresh() end
  end
  return {
    { title = "이름 변경…", fn = function() self:promptFolder(folder); self:refresh() end },
    { title = "앞으로 이동", disabled = index == 1, fn = move(index - 1) },
    { title = "뒤로 이동", disabled = index == #self.keeper.state.folders.list, fn = move(index + 1) },
    { title = "-" },
    { title = "폴더 삭제 (채팅방은 미분류로)", fn = function()
      self.keeper:deleteFolder(id); self:save(); self:refresh()
    end },
  }
end

function obj:onClick(item, right)
  if right and item.kind ~= "add" then
    local menu = item.kind == "room" and self:roomMenu(item.id) or self:folderMenu(item.id)
    self.popup:setMenu(menu)
    self.popup:popupMenu(hs.mouse.absolutePosition())
  elseif item.kind == "room" then self:switchTo(item.id)
  elseif item.kind == "add" then self:promptFolder(); self:refresh()
  elseif not item.expanded then
    for i, folder in ipairs(self.keeper.state.folders.list) do
      if folder.id == item.id then self:switchTo(self.keeper:folderTarget(i)) end
    end
  end
end

function obj:start()
  if self.timer then return self end
  self.windows, self.titles = {}, {}
  local saved = hs.fs.attributes(STATE_FILE) and hs.json.read(STATE_FILE)
  self.keeper = FolderKeeper.new(saved)
  self.bar = TabBar.new(function(item, right) self:onClick(item, right) end)
  self.popup = hs.menubar.new(false)

  self.hotkeys = {
    hs.hotkey.new({ "ctrl" }, "tab", function() self:switchTo(self.keeper:neighbor(1)) end),
    hs.hotkey.new({ "ctrl", "shift" }, "tab", function() self:switchTo(self.keeper:neighbor(-1)) end),
  }
  for n = 1, 9 do
    table.insert(self.hotkeys, hs.hotkey.new({ "ctrl" }, tostring(n), function()
      self:switchTo(self.keeper:folderTarget(n))
    end))
  end

  -- 카카오톡이 앞에 있을 때만 주기적으로 갱신한다.
  self.timer = hs.timer.new(0.5, function() self:refresh() end)
  self.watcher = hs.application.watcher.new(function(_, event, app)
    if not app or app:bundleID() ~= WM.bundleID then return end
    if event == hs.application.watcher.activated then self:refresh(); self.timer:start()
    elseif event == hs.application.watcher.deactivated or event == hs.application.watcher.terminated then
      self.timer:stop(); self:hide()
    end
  end)
  self.watcher:start()
  local app = WM.app()
  if app and app:isFrontmost() then self:refresh(); self.timer:start() end
  return self
end

function obj:stop()
  if not self.timer then return self end
  self.timer:stop()
  self.watcher:stop()
  for _, key in ipairs(self.hotkeys) do key:delete() end
  self.bar:delete()
  self.popup:delete()
  self.timer = nil
  return self
end

return obj
