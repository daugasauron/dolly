# CPython is still configured around faults of the libc that was replaced

- STATUS: OPEN
- PRIORITY: 70
- TAGS: audit,python,ports

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. `demos/python/config.site-dolly` is the same on round/0.1.12. That the answers below can change is a guess until a build shows it.

## The finding
- Lines 10 to 14: `ac_cv_type___uint128_t=no`, since "the embedded compiler ... cannot yet link compiler-rt's multiplication and division helpers". The seed has built all of compiler-rt's builtins into
  `libclang_rt.builtins.a` since December (`libc/prepare.sh:350`), and the games' `-U__SIZEOF_INT128__` went on 2 November (20261102-133232-recipes-apps). `decimal` still runs libmpdec's slower portable arithmetic for it.
- Lines 47 to 50: "sigwait, sigwaitinfo and sigtimedwait fail with ENOTSUP". They work since 28eab7b42 (`rt_sigtimedwait` in `syscalls.def`). Only the comment is wrong; but Python's own tests of them may be switched off for it.

## Ways to reconcile
1. Recommended: delete the first answer, build, run the decimal tests and time `python3 -m timeit` on a long division; mend the comment. Python's image and what is built on it, no core.

## Done when
`python3 -c "import sysconfig; print(sysconfig.get_config_var('HAVE_GCC_UINT128_T'))"` prints 1 and `test_decimal` passes.
