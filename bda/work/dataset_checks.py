"""Preflight checks for the datasets used by the BDA notebooks.

The helpers fail fast with an actionable message instead of letting Spark or
Pandas raise a low-level error.  The setup documentation is
``docs/DATASET_SETUP.md`` in the repository root.

This file is mounted into the container as ``/work/dataset_checks.py``.
"""

from __future__ import annotations

import os
import subprocess

SETUP_DOC = "docs/DATASET_SETUP.md"


def require_local_dataset(path, label=None, min_bytes=1):
    """Return *path* if it exists locally, otherwise raise FileNotFoundError."""
    label = label or os.path.basename(path)
    if not os.path.isfile(path):
        raise FileNotFoundError(
            f"Required dataset {label} was not found.\n"
            f"Expected local path: {path}\n"
            f"Please download or generate it and place it at that path.\n"
            f"See {SETUP_DOC} for instructions."
        )
    if os.path.getsize(path) < min_bytes:
        raise FileNotFoundError(
            f"Required dataset {label} is empty or incomplete.\n"
            f"Expected local path: {path}\n"
            f"See {SETUP_DOC} for instructions."
        )
    return path


def require_hdfs_dataset(path, label=None, hint=None):
    """Return *path* if it exists in HDFS, otherwise raise FileNotFoundError."""
    label = label or os.path.basename(path)
    try:
        result = subprocess.run(
            ["hdfs", "dfs", "-test", "-e", path],
            capture_output=True,
            text=True,
        )
    except FileNotFoundError as exc:
        raise RuntimeError(
            "The 'hdfs' command is not available. Run the notebooks inside the "
            "project's Docker container (docker exec -it bigdata bash).\n"
            f"See {SETUP_DOC} for setup instructions."
        ) from exc
    if result.returncode != 0:
        detail = hint or (
            "Upload the dataset to HDFS following the commands in "
            f"{SETUP_DOC}."
        )
        raise FileNotFoundError(
            f"Required dataset {label} was not found in HDFS.\n"
            f"Expected HDFS path: {path}\n"
            f"{detail}"
        )
    return path
