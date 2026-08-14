# ====================================================================
# RGEN developer commands (Python CLI side)
# ====================================================================
#   make test   -> unit test suite (stdlib unittest, zero extra deps)
#   make lint   -> ruff static checks (identical to what CI runs)
#   make fix    -> auto-fix safe ruff issues
#   make format -> normalise formatting with ruff format
#   make check  -> everything the CI quality gate runs

.PHONY: test lint fix format check

test:
	python3 -m unittest discover -s tests -v

lint:
	ruff check .

fix:
	ruff check --fix .

format:
	ruff format .

check: test lint
