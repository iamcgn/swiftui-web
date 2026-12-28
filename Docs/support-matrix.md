# Support matrix

The support matrix is on the progress page: https://iamcgn.github.io/swiftui-web/progress/
(every API with its status, notes and the fixtures that prove it, with search and filters, and
the totals per framework and status).

Its data is [`support.json`](support.json). `python3 scripts/gen-progress.py` writes the full
matrix as a table to `Docs/support-matrix.full.md`, which git ignores: a committed copy, with a
line per row, made pull requests that changed rows next to each other conflict (Dec 28).
