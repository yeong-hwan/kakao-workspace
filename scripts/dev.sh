#!/bin/sh
# 사용법: ./scripts/dev.sh start|stop
# 설정 파일을 바꾸지 않고 실행 중인 Hammerspoon에 임시로 올린다. 재시작하면 사라진다.
dir=$(cd "$(dirname "$0")/.." && pwd)
stop='if kakaoWorkspace then kakaoWorkspace:stop(); kakaoWorkspace = nil end'
case "$1" in
  start) code="$stop; kakaoWorkspace = dofile([[$dir/KakaoWorkspace.spoon/init.lua]]):start(); return 'started'" ;;
  stop) code="$stop; return 'stopped'" ;;
  *) echo "usage: $0 start|stop" >&2; exit 2 ;;
esac
exec hs -t 10 -c "$code" </dev/null
