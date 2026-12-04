#!/bin/sh
# 用法（token 只走环境变量，不落盘、不进 git 配置）：
#   GITHUB_TOKEN=github_pat_xxx ./push.sh 用户名/AFNLite
set -e
REPO="$1"
if [ -z "$REPO" ]; then
  echo "用法: GITHUB_TOKEN=github_pat_xxx ./push.sh 用户名/AFNLite"
  exit 1
fi
if [ -z "$GITHUB_TOKEN" ]; then
  echo "缺少 GITHUB_TOKEN 环境变量"
  exit 1
fi
cd "$(dirname "$0")"
git remote remove origin 2>/dev/null || true
git remote add origin "https://github.com/${REPO}.git"
git -c credential.helper='!f() { echo username=x-access-token; echo password=$GITHUB_TOKEN; }; f' \
    push -u origin main
echo "已推送 -> https://github.com/${REPO}"
echo "去 Actions 页看编译：https://github.com/${REPO}/actions"
