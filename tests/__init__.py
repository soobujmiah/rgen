"""Test package marker.

Makes the repo importable no matter how the suite is invoked
(`python -m unittest discover -s tests` from the repo root, or via
an IDE), and documents where the shared sample data lives.
"""

import os
import sys

_REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _REPO_ROOT not in sys.path:
    sys.path.insert(0, _REPO_ROOT)
