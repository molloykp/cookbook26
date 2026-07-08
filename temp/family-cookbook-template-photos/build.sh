#!/usr/bin/env bash
set -euo pipefail
python3 -m pip install -r requirements.txt
python3 scripts/generate_latex.py
cd latex
lualatex -interaction=nonstopmode main.tex
makeindex main
lualatex -interaction=nonstopmode main.tex
lualatex -interaction=nonstopmode main.tex
