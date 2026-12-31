-- 폴더 소속과 정규 순서를 관리하는 순수 로직. Hammerspoon API에 의존하지 않는다.
-- 사이드바, 탭 바, 단축키는 모두 여기서 계산한 순서를 사용한다.
local FolderKeeper = {}
FolderKeeper.__index = FolderKeeper

local function indexOf(list, match)
  for i, v in ipairs(list) do
    if v == match or (type(v) == "table" and v.id == match) then return i end
  end
end

local function insertAt(list, value, index)
  index = math.max(1, math.min(index or #list + 1, #list + 1))
  table.insert(list, index, value)
end

local function copy(t)
  local result = {}
  for k, v in pairs(t or {}) do result[k] = v end
  return result
end

-- hs.json.read는 빈 배열을 모두 같은 테이블로 돌려주므로 각각 복사한다.
function FolderKeeper.new(saved, newID)
  local folders = saved and saved.folders or {}
  return setmetatable({
    state = {
      version = 1,
      folders = {
        list = copy(folders.list),
        of = copy(folders.of),
        order = copy(folders.order),
        lastActive = copy(folders.lastActive),
      },
      agentAccess = copy(saved and saved.agentAccess),
      remembered = copy(saved and saved.remembered),
      theme = saved and saved.theme,
      width = saved and saved.width,
    },
    newID = newID or function() return hs.host.uuid() end,
    active = nil,
  }, FolderKeeper)
end

function FolderKeeper:folder(id)
  local i = indexOf(self.state.folders.list, id)
  return i and self.state.folders.list[i], i
end

function FolderKeeper:folderOf(roomID)
  return self.state.folders.of[roomID]
end

function FolderKeeper:hasRoom(roomID)
  return indexOf(self.state.folders.order, roomID) ~= nil
end

-- 폴더 순서대로이고 마지막 항목은 항상 미분류(folder = nil)다.
function FolderKeeper:groups()
  local groups, byID, loose = {}, {}, { rooms = {} }
  for _, folder in ipairs(self.state.folders.list) do
    local group = { folder = folder, rooms = {} }
    groups[#groups + 1] = group
    byID[folder.id] = group
  end
  groups[#groups + 1] = loose
  for _, roomID in ipairs(self.state.folders.order) do
    local group = byID[self:folderOf(roomID)] or loose
    table.insert(group.rooms, roomID)
  end
  return groups
end

function FolderKeeper:orderedRooms()
  local rooms = {}
  for _, group in ipairs(self:groups()) do
    for _, roomID in ipairs(group.rooms) do rooms[#rooms + 1] = roomID end
  end
  return rooms
end

function FolderKeeper:roomsIn(folderID)
  local _, index = self:folder(folderID)
  return self:groups()[index].rooms
end

function FolderKeeper:createFolder(name, color)
  local folder = { id = self.newID(), name = name, color = color, collapsed = false }
  table.insert(self.state.folders.list, folder)
  return folder
end

function FolderKeeper:moveFolder(id, index)
  local folder, from = self:folder(id)
  assert(folder, "unknown folder")
  table.remove(self.state.folders.list, from)
  insertAt(self.state.folders.list, folder, index)
end

function FolderKeeper:deleteFolder(id)
  local folder, index = self:folder(id)
  assert(folder, "unknown folder")
  local f = self.state.folders
  for roomID, folderID in pairs(f.of) do
    if folderID == id then f.of[roomID] = nil end
  end
  f.lastActive[id] = nil
  table.remove(f.list, index)
end

function FolderKeeper:openRoom(roomID)
  local f = self.state.folders
  if indexOf(f.order, roomID) then return end
  table.insert(f.order, roomID)
  f.of[roomID] = self.active and self:folderOf(self.active)
end

-- 방을 닫았다 열어도 같은 폴더에 넣도록 key(방 이름의 해시)별로 폴더를 기억한다. false는 미분류다.
-- 이름이 같다고 같은 방이라는 보장은 없으므로 배치에만 쓰고 권한은 복원하지 않는다.
function FolderKeeper:remember(roomID, key)
  self.state.remembered[key] = self:folderOf(roomID) or false
end

function FolderKeeper:recall(roomID, key)
  local folderID = self.state.remembered[key]
  if folderID == nil then return end
  self:moveRoom(roomID, folderID and self:folder(folderID) and folderID or nil)
end

-- 닫힌 방의 창 ID에 묶인 소속과 권한은 남기지 않는다.
function FolderKeeper:closeRoom(roomID)
  local f = self.state.folders
  local index = indexOf(f.order, roomID)
  if not index then return end
  table.remove(f.order, index)
  self:forgetLastActive(roomID)
  f.of[roomID] = nil
  self.state.agentAccess[roomID] = nil
  if self.active == roomID then self.active = nil end
end

function FolderKeeper:forgetLastActive(roomID)
  local lastActive, folderID = self.state.folders.lastActive, self:folderOf(roomID)
  if folderID and lastActive[folderID] == roomID then lastActive[folderID] = nil end
end

-- index는 대상 폴더 안에서의 위치이며 생략하면 맨 뒤다. folderID가 nil이면 미분류다.
function FolderKeeper:moveRoom(roomID, folderID, index)
  local f = self.state.folders
  assert(indexOf(f.order, roomID), "unknown room")
  assert(folderID == nil or self:folder(folderID), "unknown folder")
  if self:folderOf(roomID) ~= folderID then self:forgetLastActive(roomID) end

  table.remove(f.order, indexOf(f.order, roomID))
  f.of[roomID] = folderID
  local order = {}
  for _, group in ipairs(self:groups()) do
    if (group.folder and group.folder.id) == folderID then
      insertAt(group.rooms, roomID, index)
    end
    for _, id in ipairs(group.rooms) do order[#order + 1] = id end
  end
  f.order = order
end

function FolderKeeper:activate(roomID)
  self.active = roomID
  local folderID = self:folderOf(roomID)
  if folderID then self.state.folders.lastActive[folderID] = roomID end
end

function FolderKeeper:neighbor(delta)
  local rooms = self:orderedRooms()
  if #rooms == 0 then return nil end
  local index = indexOf(rooms, self.active)
  if not index then return rooms[1] end
  return rooms[(index - 1 + delta) % #rooms + 1]
end

-- roomID를 닫으면 이어서 볼 방: 같은 폴더의 다음, 이전, 없으면 전체 순서의 다음, 이전
function FolderKeeper:successor(roomID)
  local rooms = self:orderedRooms()
  local index = indexOf(rooms, roomID)
  if not index then return nil end
  local after, before, folderID = rooms[index + 1], rooms[index - 1], self:folderOf(roomID)
  if after and self:folderOf(after) == folderID then return after end
  if before and self:folderOf(before) == folderID then return before end
  return after or before
end

-- N번째 폴더로 전환할 때 열 방
function FolderKeeper:folderTarget(n)
  local group = self:groups()[n]
  if not group or not group.folder then return nil end
  return self.state.folders.lastActive[group.folder.id] or group.rooms[1]
end

-- 단축키용 폴더 번호. Herdr처럼 빈 폴더는 세지 않는다.
function FolderKeeper:numberedFolderTarget(n)
  for i, folder in ipairs(self.state.folders.list) do
    if #self:roomsIn(folder.id) > 0 then n = n - 1 end
    if n == 0 then return self:folderTarget(i) end
  end
end

-- 활성 방과 같은 폴더(또는 미분류)의 N번째 방
function FolderKeeper:siblingRoom(n)
  local folderID = self.active and self:folderOf(self.active)
  local groups = self:groups()
  local rooms = folderID and self:roomsIn(folderID) or groups[#groups].rooms
  return rooms[n]
end

return FolderKeeper
