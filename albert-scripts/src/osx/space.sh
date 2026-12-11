#!/bin/bash

# @desc: 按 SSH host 结尾把全部 Desktop 上的 VS Code / Cursor 窗口归位，打印归位前后状态（逻辑在 ~/.hammerspoon/vsc-desktop.lua）
# @usage: ab.space.vsc
# @tags: macos hammerspoon vscode cursor desktop space
function ab.space.vsc {
  local call='package.loaded["vsc-desktop"] = nil; return require("vsc-desktop")'
  local sep='────────────────────────────────────────────────────────────'
  local from to title

  hs -c "$call.report()" 2>&1 | grep -v '^-- Loading extension'

  local plan
  plan=$(hs -c "$call.plan()" 2>&1 | grep -v '^-- Loading extension')
  if [[ -z $plan ]]; then
    return 0
  fi

  echo "$sep"
  while IFS=$'\t' read -r from to title; do
    # 先切到窗口所在 Desktop（macOS 只能搬眼前看得见的窗口）
    hs -c "$call.switchTo($from)" </dev/null >/dev/null 2>&1
    sleep 0.9
    hs -c "$call.moveTitle('$title', $to)" </dev/null >/dev/null 2>&1
    sleep 1.6
    echo "D$from → D$to  $title"
  done <<<"$plan"
  echo "$sep"

  hs -c "$call.report()" 2>&1 | grep -v '^-- Loading extension'
}
