-- M0 검증용: 카카오톡 창의 AX 구조만 출력한다.
-- 제목과 메시지 본문은 출력하지 않고 글자 수만 표시한다. 아무것도 클릭하거나 입력하지 않는다.
local MAX_NODES, MAX_DEPTH = 150, 8

local app = hs.application.get("com.kakao.KakaoTalkMac")
if not app then return "KakaoTalk is not running" end

local out = {}
local function add(...) out[#out + 1] = string.format(...) end
local function len(v) return type(v) == "string" and tostring(utf8.len(v) or #v) or "-" end

local function walk(el, depth, budget)
  if budget.n >= MAX_NODES or depth > MAX_DEPTH then return end
  budget.n = budget.n + 1
  local role = el:attributeValue("AXRole")
  add("%s%s/%s id=%s title=%s value=%s settable=%s actions=%s",
    ("  "):rep(depth), tostring(role), tostring(el:attributeValue("AXSubrole")),
    tostring(el:attributeValue("AXIdentifier")), len(el:attributeValue("AXTitle")),
    len(el:attributeValue("AXValue")), tostring(el:isAttributeSettable("AXValue")),
    table.concat(el:actionNames() or {}, ","))
  -- 메시지나 친구 목록의 행은 개수만 센다.
  if role == "AXTable" or role == "AXOutline" then
    add("%srows=%d", ("  "):rep(depth + 1), #(el:attributeValue("AXRows") or {}))
    return
  end
  for _, child in ipairs(el:attributeValue("AXChildren") or {}) do walk(child, depth + 1, budget) end
end

add("accessibility=%s version=%s", tostring(hs.accessibilityState()),
  hs.application.infoForBundleID("com.kakao.KakaoTalkMac").CFBundleShortVersionString)
local windows = app:allWindows()
add("windows=%d", #windows)
-- 다른 Space의 창은 allWindows에 나오지 않지만 포커스된 창은 읽을 수 있다.
if #windows == 0 then
  local focused = hs.axuielement.applicationElement(app):attributeValue("AXFocusedWindow")
  windows = { focused and focused:asHSWindow() }
  add("windows are on another Space; showing the focused one only")
end
for _, w in ipairs(windows) do
  add("\n== window id=%s standard=%s", tostring(w:id()), tostring(w:isStandard()))
  walk(hs.axuielement.windowElement(w), 0, { n = 0 })
end
return table.concat(out, "\n")
