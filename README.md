# Kakao Workspace

macOS 공식 카카오톡 앱의 채팅방을 폴더와 탭으로 정리하고, Slack에서 지시한 메시지를 내 Mac의 카카오톡으로 보내기 위한 개인용 도구입니다.

> **개발 초기 단계입니다. 아직 설치해서 쓸 수 있는 기능이 없습니다.**
> 카카오 또는 Slack의 공식 제품이 아닙니다.

## 진행 상황

- [ ] M0 카카오톡 창 식별, 포커스, 전송 가능 범위 검증
- [ ] M1 폴더와 채팅방 탭 (상단 탭 바 첫 버전 구현, 실사용 검증 전. 사이드바는 아직 없음)
- [ ] M2 로컬 메시지 전송
- [ ] M3 Slack 연동
- [ ] M4 쉬운 설치
- [ ] M5 대화 맥락 조회와 자동 답장

## 개발용 실행

Hammerspoon이 실행 중이고 손쉬운 사용 권한과 `require("hs.ipc")`가 설정되어 있어야 합니다.

```bash
./scripts/dev.sh start
./scripts/dev.sh stop
lua tests/test_folder_keeper.lua && lua tests/test_tab_bar.lua
```

## 원칙

- 공식 카카오톡 UI와 macOS 손쉬운 사용(Accessibility) API만 사용합니다.
- 원격 전송과 자동 답장은 기본으로 꺼져 있습니다.
- 대화 본문을 저장하거나 로그에 남기지 않습니다.
- 대상 채팅방이 확실하지 않으면 보내지 않습니다.

## License

MIT
