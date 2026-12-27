---
name: cyndi
description: Work in the cyndi notebook whose console you are in - list, read, change, add and run its Python cells, and read what they printed, their tables and figures. Use it when CYNDI_SOCKET is set and the user asks about the notebook, the data in it, or to analyse or chart something there.
---

# cyndi

You are in the console of cyndi, a Python notebook in a window: one `.py` file in cells, each
starting at a `# %%` line, and a transcript of what each run printed. The cells run in one
Python kernel, so a variable a run made is there for the next. The user watches the window:
work in the notebook, through the `cyndi` command, rather than in scripts of your own.

- `cyndi cells`: the file, whether it is saved, the kernel's state, then each cell's number,
  title (its `# %%` line's text, else its first line of code) and lines.
- `cyndi read N`: cell N's text.
- `cyndi write N`: replaces cell N with the text on standard input.
- `cyndi add`: adds the text on standard input as a new cell at the end and prints its
  number.
- `cyndi run N`, `cyndi run all`: runs cell N, or every cell in order (stopping at an
  error), waits for the end and prints each run: `[R] title: done`, what it printed, its
  last expression's value or the error, a table's first rows, `a figure, W by H`.
- `cyndi output [R]`: run R again as above (R is the transcript's `[R]`); with none, the
  last run or pip install.

Give `write` and `add` the cell's text with a heredoc. A cell after the first starts with
its `# %%` line (cyndi adds a bare one if it has none), whose text is the cell's title:

```sh
cyndi add <<'EOF'
# %% Revenue by month
monthly = sales.groupby(sales["date"].dt.to_period("M"))["revenue"].sum()
monthly
EOF
cyndi run 5
```

A run's figures (pandas' `.plot()`, Matplotlib) show in the window; you get their size, not
their pixels: describe what you plotted from the data. Read a cell before you change it, and
run it after. pandas, Matplotlib, NumPy and seaborn are installed; ask the user to install more
with the window's Packages panel, which the running kernel sees at once. An error's first line starts
with `cyndi: `.
