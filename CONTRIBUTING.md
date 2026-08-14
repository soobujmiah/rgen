# Contributing to RGEN

Thanks for helping out! RGEN is a document-fidelity tool: the whole
point is that generated PDFs match the official reference documents
exactly. That makes regression guards more important here than in a
typical app - please read the short guide below.

## Development setup

```bash
git clone https://github.com/soobujmiah/rgen.git
cd rgen

# Python CLI (needed for the tests below)
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

# Optional, for linting/formatting (CI uses ruff==0.16.3)
pip install ruff
```

Dependencies are **pinned exactly** on purpose (see the header of
`requirements.txt`) - typography can shift between library versions.

## Running tests and lint

```bash
make check      # = make test + make lint (what CI runs)
make test       # python3 -m unittest discover -s tests -v
make lint       # ruff check .
make fix        # auto-fix safe ruff issues
make format     # normalise formatting
```

The test suite uses only the Python standard library's `unittest`, so
it also runs on Termux with zero extra installs. Image-export tests
skip themselves automatically when PyMuPDF is absent.

## CI quality gates

Four workflows protect `main`:

| Workflow | What it guards |
| --- | --- |
| **Python CLI - Tests & Lint** | 59 unit tests + ruff on every push/PR |
| **Verify Testimonial Engine** | Renders real PDFs; asserts watermark opacity, font metrics, reflow, colon alignment, image magic bytes |
| **Build Android Release APK** | Asserts every APK asset is byte-identical to `assets/`, then builds the APK |
| **Security Scan** | Gitleaks on every push/PR + weekly full-history sweep |

## Commit conventions

Use [Conventional Commits](https://www.conventionalcommits.org/):

```
feat: add admit-card generator to the CLI
fix(cli): report skipped device export instead of staying silent
ci: pin ruff version in the lint job
docs: document the testing workflow
```

## Assets are mirrored, never edited in place

`android_app/assets/` is a mirror of `assets/` (templates, fonts,
images). When you change anything under `assets/`:

1. Copy it into `android_app/assets/` too.
2. Commit both - CI refuses to build the APK if they drift apart.

## Layout changes need eyes

If you touch coordinates, fonts, colours or any template:

1. Run the full test suite (`make check`).
2. Generate a sample and look at it - the "Verify Testimonial Engine"
   workflow uploads rendered PDFs/PNGs as artifacts you can open on a
   phone.
3. For the testimonial engine, the reference coordinates were
   reverse-engineered from the source PDF; see
   `DEVELOPER_GUIDE.md` §10 before changing them.

## Adding a new tool

Follow `DEVELOPER_GUIDE.md` §6 step by step, then add tests under
`tests/` mirroring `test_certificate_engine.py`.
