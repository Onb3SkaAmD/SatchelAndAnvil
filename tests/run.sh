#!/bin/sh
# Every test in a fresh Lua, from the top folder: sh tests/run.sh
bad=0
for t in tests/test_*.lua; do
  lua5.1 tests/wow.lua SatchelAndAnvil "$t" || bad=1
done
exit $bad
