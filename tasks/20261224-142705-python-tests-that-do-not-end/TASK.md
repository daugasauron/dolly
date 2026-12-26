# Fifteen of Python's test files do not come to their end

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: python,process,tests,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The `tests` image runs Python's own tests (3.14.11, 129 files) as it is built, four at a time, a file 60 s at most. 86 files are kept: whole and green within 8 s. 28 end, but take longer or have
failures. 15 do not end. Each of these was run by itself in the page (24 December, Chrome, three at a time, 45 s at most, one run each): `python -m unittest -v test.NAME`, once with Python as it is and once with the section
`dolly.process.stack` (see `10-python-stack.md`).

| file | its last test | last words | with the section |
| --- | --- | --- | --- |
| test_ast | `test_recursion_direct` | Maximum call stack size exceeded, status 126 | the same |
| test_copy | `test_deepcopy_reflexive_dict` | the same | the same |
| test_dict | `test_repr_deep` | the same | the same |
| test_functools | `test_lru_recursion` | the same | the same |
| test_json | `test_endless_recursion` | the same | the same |
| test_list | `test_repr_deep` | the same | the same |
| test_traceback | `test_exception_group_depth_limit` | the same | gets to `test_exception_group_deep_recursion_…`, then the same |
| test_tuple | `test_hash_deeply_nested` | the same | the same |
| test_typing | `test_parameters_deep_recursion` | the same | the same |
| test_userdict | `test_repr_deep` | the same | the same |
| test_userlist | `test_repr_deep` | the same | the same |
| test_xml_etree | `test_deeply_nested_deepcopy` | the same | the same |
| test_hashlib | `test_sha3_256_update_over_4gb` | none, still at work after 45 s | the same |
| test_math | `test_sumprod_stress` | none, still at work after 45 s | the same |
| test_statistics | `test_kde_random` | none, still at work after 45 s | the same |

**What the deeper stack brought back:** `test_ordered_dict`, whole and green (299). Of these fifteen none. `test_io` ended too in the build with it, after 57 s of the 60; alone it stood at 45 s with a slow test, so that is its time, not the stack.

**Two causes, not fifteen.**
- Twelve of them recurse deeply on purpose; most expect Python to say `RecursionError`, which does not come (`10-python-stack.md`: "A smaller number"). Upstream knows it of the browser: eleven of these twelve last tests (not test_traceback's) are marked `@skip_emscripten_stack_overflow()` ("Exhausts stack on
  Emscripten"), most also `@skip_wasi_stack_overflow()`, but both ask for `sys.platform`, and Dolly's is "dolly". That Python in Dolly dies here is no worse than on those two, but not what a program expects either.
- Three only compute for long: their last tests are marked `requires_resource('cpu')`, which upstream's own runner leaves out unless asked, and `unittest` does not.

**Ways to do it**
1. `Lib/test/support/__init__.py` in `cpython-dolly.patch`: the two skips hold for "dolly" too. Two words; it hides the gap honestly, as upstream does. Only useful to somebody who runs these tests.
2. Python raising in time: the C calls counted, see the other file. That mends programs too, not only tests.

**How to know it's done.** `python -m unittest test.test_dict test.test_json test.test_tuple` ends in the page with OK. A file may hold more such tests behind the one named here: only the first was seen.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
