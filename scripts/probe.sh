#!/bin/sh
# 사용법: ./scripts/probe.sh  (Hammerspoon 설정에 require("hs.ipc")가 있어야 한다)
# hs CLI는 표준 입력이 열려 있으면 종료되지 않으므로 /dev/null을 연결한다.
dir=$(cd "$(dirname "$0")" && pwd)
exec hs -t 20 -c "return dofile([[$dir/probe.lua]])" </dev/null
