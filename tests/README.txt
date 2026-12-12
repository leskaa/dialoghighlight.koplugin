Dialogue Highlight unit tests

Requirements: Bash, LuaJIT 2.1, and LuaCov 0.17.0 on Lua's module path.
The suite supplies fakes for KOReader's APIs and runs without a book or display.

From the project directory:

    bash tests/run.sh dialoghighlight-coverage.txt

Set LUAJIT to the path of your LuaJIT executable if it is not on PATH.
Use LUA_PATH if LuaCov is installed in a custom location. On Windows, run
the command from WSL with LuaJIT and LuaCov available in that environment.

The runner prints the test results and LuaCov line coverage. It exits with
an error if a test fails, the report omits a plugin source file, or any
plugin source file falls below 80%. The earlier popup patch is separate
from the plugin and is outside this suite.

Add passages to speaker_cases.lua as a description, a list of paragraphs,
and an ordered list of expected speaker keys. Use false for unknown speakers.
The suite checks the text scanner, identities and color slots together.

From the project root, run "luajit tests/benchmark.lua" to time the
same passages with speaker detection off and on. Pass an optional plugin
directory to compare builds. The benchmark reports median CPU time across
five batches of 50 scans after warm-up. Layout is mocked and painting is
excluded. Use the EPUB integration test to check actual rendered pages.

For a full-book scan, see lost-metal.md. The optional benchmark_epub.py
runner uses Python 3 and LuaJIT. The unit suite needs no Calibre library.
