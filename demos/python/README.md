# Python

CPython 3.14 compiled inside Dolly with libffi, `_ctypes` and C/C++ extension
builds, plus stock pip over Dolly's HTTP broker.

## Images

- `python`: `python3` and `pip` (CPython), with the `cc` package for native builds.
- `libffi`: libffi with Dolly's target: calls and closures through `dso@0`.
- `python-data`: Python with NumPy, pandas, Matplotlib and seaborn, imported at once.
- `numpy`: NumPy 2.5.5, the arrays and numerical routines of Python, compiled in Dolly.
- `pandas`: pandas 3.1.2 with NumPy, python-dateutil, tzdata, Jinja and openpyxl.
- `matplotlib`: Matplotlib 3.11.2, drawing with Agg into PNG, SVG and PDF files.
- `seaborn`: seaborn 0.13.2, statistical plots on pandas and Matplotlib.
- `python-dateutil`: python-dateutil 4.0.0 with the time zones it reads, for pandas.
- `python-tzdata`: tzdata 2026.6, the IANA time zones as a Python package.
- `pyparsing`: pyparsing 3.3.3, Matplotlib's mathtext and fontconfig patterns.
- `cycler`: cycler 0.12.1, Matplotlib's style cycles.
- `fonttools`: fontTools 4.69.1, Matplotlib's font subsetting, with `ttx` and `pyftsubset`.
- `kiwisolver`: Kiwi 1.5.1, Matplotlib's constraint solver, compiled in Dolly.
- `contourpy`: contourpy 1.4.0, Matplotlib's contours, compiled in Dolly.
- `pillow`: Pillow 13.0.0 with libjpeg-turbo and FreeType, compiled in Dolly.
- `markupsafe`: MarkupSafe 3.0.4 with its C speedups, Jinja's escaping.
- `jinja2`: Jinja 3.1.6, templates: pandas' Styler.
- `et-xmlfile`: et_xmlfile 2.0.0, openpyxl's XML writer.
- `openpyxl`: openpyxl 3.1.5, Excel files for pandas.
- `tabulate`: tabulate 0.10.0, text tables: pandas' `to_markdown`.
- `packaging`: packaging 26.4, version and requirement parsing.
- `pyproject-metadata`: pyproject-metadata 0.12.1, for meson-python.
- `meson-python`: meson-python 0.22.1, the build backend of NumPy, pandas and Matplotlib.
- `cython`: Cython 3.3.2, which compiles NumPy's and pandas' extensions.
- `pybind11`: pybind11 3.1.0, the C++ bindings of Matplotlib and contourpy.
- `setuptools`: setuptools 84.2.1, the build backend of Pillow and kiwisolver.
- `setuptools-scm`: setuptools-scm 9.2.2, the versions of Matplotlib and kiwisolver.
- `cppy`: cppy 1.3.1, kiwisolver's C++ helpers.
- `versioneer`: Versioneer 0.30, pandas' version.
- `openblas`: BLAS and LAPACK with SIMD128 kernels, one thread, callable from several.
- `scipy`: SciPy 1.18.1 on OpenBLAS, without Fortran (no `scipy.odr`), compiled in Dolly.
- `python-lsp-server`: pylsp 1.15.0, the Python language server, with Jedi and pyflakes.

Install it with `INSTALL` or `amy install python`; build with
`npm run image -- python`.

## Use

- `pip install PACKAGE` installs wheels and builds sdists (PEP 517, isolated
  build environments). An sdist with C code needs the compiler, which the
  package installs. One built with Meson (NumPy, Pandas) needs Ninja too,
  which is the session's to install: `amy install python ninja`.
- `urllib.request` and `requests`, including pip's vendored copy, send
  through `env.dolly_http_dispatch` and its browser policy.
- `sys.platform` is `"dolly"`. Emscripten/Pyodide wheels are not compatible.
- A program that embeds Python (Blender) links `-lpython3.14` and, from
  `/usr/lib/python3.14/embed`, CPython's own expat (`-lpyexpat`) and its HACL
  archives (`-lHacl_HMAC -lHacl_Hash_*`), which its build makes and installs nowhere, with
  SQLite, bzip2, XZ, zlib, libffi and curl, which the program installs: in a
  session, `amy install python sqlite bzip2 xz zlib curl`.
- pip's settings live in `/etc/pip.conf` ([`Dollyfile-python`](Dollyfile-python)); sdists build
  as upstream builds its wheels.

## The data libraries

Each library is a package of its own: one with native code is compiled in Dolly
from its PyPI sdist at the settings of upstream's wheels (meson-python's
`buildtype=release`), with its build tools for that build alone (`USE`); a pure
Python one is its wheel. Each `INSTALL`s the packages it imports, so one row
takes a library into an image with what it needs (`python` among them), and
`amy install matplotlib` into a session:

```text
INSTALL /demos/python/Dollyfile-matplotlib SHA256
```

| Package | It installs |
| --- | --- |
| `numpy` 2.5.5, with OpenBLAS in its extensions | `python` |
| `python-dateutil` 4.0.0 | `python-tzdata` |
| `pandas` 3.1.2 | `numpy`, `python-dateutil`, and for its HTML, Excel and Markdown `jinja2`, `openpyxl`, `tabulate` |
| `matplotlib` 3.11.2, with the `freetype` package's FreeType, its Qhull and its libraqm (HarfBuzz, SheenBidi) | `numpy`, `python-dateutil`, `pillow`, `kiwisolver`, `contourpy`, `cycler`, `fonttools`, `pyparsing`, `packaging` |
| `seaborn` 0.13.2 | `pandas`, `matplotlib` |
| `scipy` 1.18.1, with OpenBLAS in its extensions | `numpy` |

pip lists and uninstalls what the packages hold. `python-data` installs them all.

Matplotlib draws with Agg: `savefig` writes PNG, SVG or PDF files, and
`plt.show()` has no window. A PNG written to the terminal as one kitty graphics
escape shows at the cursor, at its own size in the screen's pixels; `c=N` after
`f=100` scales it to N columns:

```python
import base64, matplotlib.pyplot as plt
plt.plot([1, 3, 2]); plt.savefig("/tmp/plot.png")
print(f"\033_Ga=T,f=100;{base64.b64encode(open('/tmp/plot.png', 'rb').read()).decode()}\033\\")
```

## Key files

- [`Dollyfile-python`](Dollyfile-python), [`cpython-dolly.patch`](cpython-dolly.patch):
  the interpreter, configured in Dolly with the answers of [`config.site-dolly`](config.site-dolly).
- [`Dollyfile-libffi`](Dollyfile-libffi), [`libffi-dolly.c`](libffi-dolly.c): FFI over process-local calls.
- [`cpython-http.c`](cpython-http.c), [`cpython-transport.py`](cpython-transport.py):
  the built-in `_dolly_http` (start, poll, cancel of
  [`http.h`](../../host/http/http.h)) and `_dolly_transport`, which `site.py`
  imports so that urllib and requests use it, in venvs too.
- [`Dollyfile-python`](Dollyfile-python): pip and its configuration, a later image step.
- [`Dollyfile-openblas`](Dollyfile-openblas), [`openblas-dolly.patch`](openblas-dolly.patch), [`openblas-tile.patch`](openblas-tile.patch): OpenBLAS
  with LAPACK's subroutines returning void, as their callers declare them (WebAssembly traps a call
  of another type) and matrix kernels for 128-bit vectors; each patch's head says why.
- The data libraries, a recipe each, with why each build setting ([`Dollyfile-numpy`](Dollyfile-numpy)
  with [`numpy-dolly.patch`](numpy-dolly.patch),
  [`Dollyfile-pandas`](Dollyfile-pandas), [`Dollyfile-matplotlib`](Dollyfile-matplotlib),
  [`Dollyfile-pillow`](Dollyfile-pillow), [`Dollyfile-contourpy`](Dollyfile-contourpy) …);
  [`Dollyfile-python-data`](Dollyfile-python-data): the image with them all.
- Tests: [`test/`](test/).

## Limits

- Network sockets and `ssl` fail explicitly (`socket.socket()` raises
  `EAFNOSUPPORT`), so do httpx, aiohttp and other network clients. `asyncio`
  runs, and `AF_UNIX` stream sockets connect processes inside Dolly. Fork is
  absent. Threads are Dolly's (`threads@0`), a Worker each, at most 32 a process; an
  extension module and a `ctypes` callback work in every thread.
- The browser owns TLS, redirects and content decoding: client certificates
  and custom TLS verification fail.
- In a session pip builds NumPy (without OpenBLAS) and pandas from source;
  other native packages may not build.
- SciPy is the `scipy` package (`amy install scipy`, which cyndi's pip line runs for it),
  not in python-data: pip alone cannot build it, as it needs Fortran by default.
  scikit-learn and statsmodels, which need it, are untried
  ([task](../../tasks/20261103-133557-scipy/TASK.md)).

Test: `npm run test:demos -- python` ([`test/`](test/)).
