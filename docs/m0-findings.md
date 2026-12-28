# M0 검증 기록

환경: macOS 14.6.1, KakaoTalk 26.11.0 (`com.kakao.KakaoTalkMac`), Hammerspoon 1.1.1.
`_NS:` 식별자는 앱 버전에 따라 바뀔 수 있다.

## 채팅창 1개에서 확인한 것

| 항목 | 결과 |
| --- | --- |
| 창 종류 | `AXWindow/AXStandardWindow`, `AXIdentifier=_NS:463` |
| 메시지 본문 | 접근 가능. `AXTable`의 행 안에서 `AXTextArea`의 `AXValue` |
| 발화자 | 직접적인 속성은 찾지 못함. 말풍선의 가로 위치로 추정할 수 있는지는 미검증 |
| 입력창 | `AXTextArea`, `AXValue` 설정 가능으로 표시됨. 비어 있는지 확인 가능 |
| 전송 버튼 | 입력창 오른쪽 아래의 `AXPress` 가능한 버튼으로 추정. 입력창이 비면 비활성 |
| 채팅방 고유 식별값 | 창 속성에서 찾지 못함. `AXIdentifier`는 `_NS:` 형식의 UI 식별자 |

## 창 3개(메인 1, 채팅 2) 비교

| 항목 | 결과 |
| --- | --- |
| 메인 창 | `AXIdentifier=Main Window`로 구분 가능 |
| 채팅창 | 두 창 모두 `_NS:463`. 메시지 `AXTable`과 편집 가능한 입력창 `AXTextArea`가 있음 |
| 창 간 차이 | 헤더 버튼 구성이 다르지만 방을 식별하는 값은 아님 |
| 닫힘 판정 | `hs.spaces.windowSpaces(id)`: 다른 Space의 창은 Space 번호, 없는 창 번호는 빈 목록 |

설정, 로그인, 파일 선택 팝업은 아직 비교하지 않았다. 실제로 닫은 채팅창의 판정도 미검증이다.

## 제약

- 다른 Space에 있는 창은 `AXWindows`와 `allWindows()`에 나오지 않는다. 포커스된 창 하나만 `AXFocusedWindow`로 읽을 수 있다.
- 창 목록에서 사라진 것을 곧바로 "닫힘"으로 처리하면 안 된다. Space 전환만으로도 사라진다.
- `hs` CLI는 표준 입력이 열려 있으면 종료되지 않는다. `</dev/null`을 연결한다.

## 미검증

- 프레임 정렬과 포커스 전환
- 실제 입력, 전송, 전송 결과 확인
