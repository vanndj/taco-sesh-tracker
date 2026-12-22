"""Runs the Taco Sesh Tracker Lua tests under Lua 5.1 (the version WoW uses).

Requires: pip install lupa
Usage:    python tests/run.py
"""
import pathlib
import sys

try:
    import lupa.lua51 as lupa_rt
except ImportError:  # older lupa builds only ship a default runtime
    import lupa as lupa_rt

ROOT = pathlib.Path(__file__).resolve().parent.parent
TESTS = ROOT / "tests"


def toc_files():
    files = []
    for line in (ROOT / "TacoSeshTracker.toc").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            files.append(str(ROOT / line.replace("\\", "/")))
    return files


def run_file(path, addon_files):
    lua = lupa_rt.LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    g.ADDON_FILES = lua.table_from(addon_files)
    for helper in ("mock_wow.lua", "harness.lua"):
        lua.execute((TESTS / helper).read_text(encoding="utf-8"))
    try:
        lua.execute(path.read_text(encoding="utf-8"))
    except Exception as e:  # a test file that fails to load counts as one failure
        return 0, [("<load>", str(e))]
    results = g.__results
    passed, failed = 0, []
    for i in range(1, len(results) + 1):
        r = results[i]
        if r.ok:
            passed += 1
        else:
            failed.append((r.name, r.err))
    return passed, failed


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    addon_files = toc_files()
    total_passed, total_failed = 0, []
    for path in sorted(TESTS.glob("test_*.lua")):
        passed, failed = run_file(path, addon_files)
        total_passed += passed
        for name, err in failed:
            total_failed.append((path.name, name, err))
        print(f"{path.name}: {passed} passed, {len(failed)} failed")
    for fname, name, err in total_failed:
        print(f"\nFAIL {fname} :: {name}\n  {err}")
    print(f"\n{total_passed} passed, {len(total_failed)} failed")
    return 1 if total_failed else 0


if __name__ == "__main__":
    sys.exit(main())
