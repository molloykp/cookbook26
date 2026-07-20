Cookbook LaTeX generator update: seasonality best-month badge

Replace your existing file:

  scripts/generate_latex.py

with the version in this ZIP.

Change made:

  seasonality:
    availability: year_round
    best_months: [4, 5, 6]

now renders in the PDF badge line as:

  Year-round · Best Apr-Jun

Other examples:

  availability: seasonal
  best_months: [10, 11, 12]

renders as:

  Seasonal · Best Oct-Dec

Older recipes that only use best_seasons still fall back to the prior behavior,
such as rendering Summer.

After replacing the file, run:

  ./build.sh --deep-clean

or at least:

  ./build.sh
