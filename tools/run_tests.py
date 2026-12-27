"""Run the Lua CI suite on Windows with Lupa's standard Lua 5.1 build."""
import os
from pathlib import Path
import re
import subprocess
import sys

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def main():
    os.chdir(ROOT)
    workflow = Path(".github/workflows/lua-tests.yml").read_text(encoding="utf-8")
    tests = re.findall(r"(?m)^\s*- run: lua5\.1 (tests/[\w.-]+\.lua)\s*$", workflow)
    files = {path.as_posix() for path in Path("tests").glob("*.lua")}
    if not tests or sorted(tests) != sorted(files):
        sys.exit("Check Lua CI commands against tests/*.lua. Refusing a partial run.")

    for test in tests:
        print("Running", test, flush=True)
        lua = LuaRuntime(encoding=None)
        lua.eval(b"dofile")(test.encode())

    subprocess.run([sys.executable, "-X", "utf8", "tools/generate_bundled_samples.py",
                    "--check"], check=True)
    sources = sorted(Path(".").glob("*.lua"))
    compile_file = LuaRuntime(encoding=None).eval(b"function(path) assert(loadfile(path)) end")
    for source in sources:
        compile_file(source.name.encode())
    print(f"PASS: {len(tests)} Lua scripts, bundled samples and {len(sources)} syntax checks.")


if __name__ == "__main__":
    main()
