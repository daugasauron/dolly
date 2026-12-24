# Sourced by scripts/prepare-image-sources.sh.
if has_image libffi; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libffi)" python/libffi-3.8.3.tar.gz
  copy_static demos/python/libffi-dolly.c python/runtimes/libffi-dolly.c
fi
if has_image python; then
  for source in \
    cpython-platform.c cpython-extension-check.c \
    cpython-socket-stubs.c \
    cpython-process.c cpython-http.c cpython-subprocess.py \
    cpython-transport.py config.site-dolly; do
    copy_static "demos/python/${source}" "python/runtimes/${source}"
  done
  # The pinned commit with cpython-dolly.patch and the built-in modules
  # Setup.local adds; Dollyfile-python configures and builds it. Its
  # documentation, other systems' build files and mypy's links are left out.
  mkdir "${staging}/cpython"
  git -C "$(scripts/fetch-pinned-checkout.sh cpython)" archive --format=tar HEAD |
    tar -xf - -C "${staging}/cpython" --exclude=Doc --exclude=PC --exclude=PCbuild --exclude=Mac \
      --exclude=iOS --exclude=Android --exclude=Apple --exclude=Misc/mypy
  cp demos/python/cpython-Setup.local "${staging}/cpython/Modules/Setup.local"
  cp demos/python/cpython-process.c "${staging}/cpython/Modules/dolly_process.c"
  cp demos/python/cpython-http.c "${staging}/cpython/Modules/dolly_http.c"
  patch --batch --silent --fuzz=0 --no-backup-if-mismatch -d "${staging}/cpython" -p1 < demos/python/cpython-dolly.patch
  node scripts/build-source-tar.mjs "${static_dir}/python/cpython.tar.gz" \
    "${staging}/cpython" /usr/src/python \
    "${staging}/cpython/LICENSE" /usr/share/licenses/cpython/LICENSE
fi
# The openblas package's: upstream's release archive and the two lines its
# build needs.
if has_image openblas; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh openblas)" openblas/OpenBLAS-0.3.34.tar.gz
  copy_static demos/python/openblas-dolly.patch openblas/openblas-dolly.patch
  copy_static demos/python/openblas-tile.patch openblas/openblas-tile.patch
fi
# The Python packages' sources as PyPI publishes them, and Matplotlib's subprojects' (source pin, file
# name), for those packages and for Blender, which builds its own NumPy.
python_data=false
for image in numpy python-tzdata python-dateutil pandas pyparsing cycler fonttools kiwisolver contourpy pillow \
    matplotlib seaborn markupsafe jinja2 et-xmlfile openpyxl tabulate packaging pyproject-metadata meson-python cython \
    pybind11 setuptools setuptools-scm cppy versioneer scipy blender python-lsp-server; do
  if has_image "${image}"; then python_data=true; fi
done
if "${python_data}"; then
  while read -r python_data_pin python_data_file; do
    copy_static "$(bash scripts/fetch-pinned-archive.sh "${python_data_pin}")" "python-data/${python_data_file}"
  done <<'FILES'
numpy numpy-2.5.5.tar.gz
pandas pandas-3.1.2.tar.gz
scipy scipy-1.18.1.tar.gz
matplotlib matplotlib-3.11.2.tar.gz
pillow pillow-13.0.0.tar.gz
kiwisolver kiwisolver-1.5.1.tar.gz
contourpy contourpy-1.4.0.tar.gz
cycler cycler-0.12.1-py3-none-any.whl
fonttools fonttools-4.69.1-py3-none-any.whl
pyparsing pyparsing-3.3.3-py3-none-any.whl
packaging packaging-26.4-py3-none-any.whl
dateutil python_dateutil-4.0.0-py3-none-any.whl
tzdata tzdata-2026.6-py2.py3-none-any.whl
seaborn seaborn-0.13.2-py3-none-any.whl
markupsafe markupsafe-3.0.4.tar.gz
jinja2 jinja2-3.1.6-py3-none-any.whl
et_xmlfile et_xmlfile-2.0.0-py3-none-any.whl
openpyxl openpyxl-3.1.5-py2.py3-none-any.whl
tabulate tabulate-0.10.0-py3-none-any.whl
meson_python meson_python-0.22.1-py3-none-any.whl
cython cython-3.3.2-py3-none-any.whl
pyproject_metadata pyproject_metadata-0.12.1-py3-none-any.whl
pybind11 pybind11-3.1.0-py3-none-any.whl
setuptools setuptools-84.2.1-py3-none-any.whl
setuptools_scm setuptools_scm-9.2.2-py3-none-any.whl
cppy cppy-1.3.1-py3-none-any.whl
versioneer versioneer-0.30-py3-none-any.whl
mpl_qhull qhull-8.0.2.tar.gz
python_lsp_server python_lsp_server-1.15.0-py3-none-any.whl
python_lsp_jsonrpc python_lsp_jsonrpc-1.1.2-py3-none-any.whl
jedi jedi-0.20.2-py2.py3-none-any.whl
parso parso-0.8.8-py2.py3-none-any.whl
pluggy pluggy-1.7.0-py3-none-any.whl
docstring_to_markdown docstring_to_markdown-0.17-py3-none-any.whl
importlib_metadata importlib_metadata-8.9.0-py3-none-any.whl
zipp zipp-4.1.2-py3-none-any.whl
typing_extensions typing_extensions-4.16.0-py3-none-any.whl
pyflakes pyflakes-3.2.0-py2.py3-none-any.whl
mpl_libraqm libraqm-0.10.5.tar.gz
mpl_harfbuzz harfbuzz-14.1.0.tar.xz
mpl_sheenbidi sheenbidi-3.0.0.tar.gz
FILES
fi
if has_image numpy; then
  copy_static demos/python/numpy-dolly.patch python-data/numpy-dolly.patch
fi
if has_image scipy; then
  copy_static demos/python/scipy-dolly.patch python-data/scipy-dolly.patch
fi
