# Tests
They load the add-on outside the game, with a stand-in for the game's own functions (`wow.lua`). They find faults in the Lua. They can't tell how the real game behaves.

- `luacheck SatchelAndAnvil`: finds names that don't exist, such as a local used above the line that makes it
- `sh tests/run.sh`: runs every `test_*.lua`

Both need Lua 5.1 and luacheck (`apt install lua5.1 lua-check`). Neither is part of the add-on's folder, so players don't get them.

When the add-on starts to use a new function of the game, add its name to `.luacheckrc`, and to `wow.lua` when a test needs an answer from it.
