#!/usr/bin/env python3
"""
Gather all configmap.yaml files from the charts/ folder into a separate
output directory, sorting the key-value pairs inside the 'data:' section
in alphabetical order.

Usage:
    python gather-configmaps.py
"""

import os
import re
import sys
import shutil
from pathlib import Path

# ── Configuration ──────────────────────────────────────────────────────
CHARTS_DIR = "charts"
OUTPUT_DIR = "configmaps-collected"
TARGET_FILENAMES = ["configmap.yaml", "configmap.yml"]  # collect both extensions
OUTPUT_EXTENSION = ".yaml"  # normalise all outputs to .yaml


def find_configmap_files(base_dir: str) -> list[str]:
    """Recursively find all configmap.yaml / configmap.yml files under base_dir."""
    matches = []
    for root, _dirs, files in os.walk(base_dir):
        for fname in files:
            if fname in TARGET_FILENAMES:
                matches.append(os.path.join(root, fname))
    matches.sort()
    return matches


def parse_and_sort_configmap(content: str) -> str:
    """
    Parse a Kubernetes/Helm ConfigMap YAML and sort the keys under every
    `data:` (and `binaryData:`) block alphabetically.

    Handles:
      - simple  key: "value"  pairs
      - multi-line values  (key: |  /  key: >  blocks)
      - Helm template expressions  {{ ... }}
      - comments preceding a key (moved together with the key)
    """
    lines = content.splitlines(keepends=True)

    # Locate the top-level `data:` line(s).  There may also be a
    # `binaryData:` section – treat it exactly the same way.
    data_pattern = re.compile(r"^(data|binaryData)\s*:\s*(#.*)?$")

    result_lines: list[str] = []
    i = 0
    while i < len(lines):
        line = lines[i]

        # Check if this is a `data:` header
        if data_pattern.match(line.rstrip()):
            result_lines.append(line)  # keep the "data:" line itself
            i += 1

            # Determine the indentation of the keys (first non-blank,
            # non-comment line after `data:`).
            key_indent = None
            block_lines: list[str] = []

            while i < len(lines):
                cur = lines[i]
                stripped = cur.rstrip()

                # An empty line is kept in the block (may separate groups)
                if stripped == "":
                    block_lines.append(cur)
                    i += 1
                    continue

                cur_indent = len(cur) - len(cur.lstrip())

                # If we haven't determined the key indent yet, do so now
                if key_indent is None:
                    if cur.strip().startswith("#"):
                        # leading comment before first key
                        block_lines.append(cur)
                        i += 1
                        continue
                    key_indent = cur_indent

                # If indentation is less-or-equal to the data: line (0 or
                # same level), we've left the data block.
                if cur_indent < key_indent and not cur.strip().startswith("#"):
                    break

                block_lines.append(cur)
                i += 1

            # Now sort the collected block_lines by key name.
            if key_indent is not None:
                sorted_block = _sort_data_block(block_lines, key_indent)
                result_lines.extend(sorted_block)
            else:
                result_lines.extend(block_lines)
        else:
            result_lines.append(line)
            i += 1

    return "".join(result_lines)


def _sort_data_block(block_lines: list[str], key_indent: int) -> list[str]:
    """
    Given the lines belonging to a `data:` section, group them into
    per-key chunks and return the chunks sorted alphabetically by key name.

    A "key chunk" starts at a line whose indentation == key_indent and
    that looks like `<key>:`.  Subsequent lines with deeper indentation
    (or that are blank) belong to the same chunk (multi-line value).
    Comment lines immediately before a key are attached to that key.
    """
    chunks: list[tuple[str, list[str]]] = []  # (sort_key, lines)
    pending_comments: list[str] = []
    current_key: str | None = None
    current_lines: list[str] = []

    key_line_re = re.compile(
        r"^" + " " * key_indent + r"(\S[^:]*):" 
    )

    for line in block_lines:
        stripped = line.rstrip()

        # Blank line
        if stripped == "":
            if current_key is not None:
                current_lines.append(line)
            else:
                pending_comments.append(line)
            continue

        cur_indent = len(line) - len(line.lstrip())

        # Comment at key indent level – may belong to the *next* key
        if cur_indent == key_indent and stripped.lstrip().startswith("#"):
            if current_key is not None:
                # flush current chunk
                chunks.append((current_key.lower(), current_lines))
                current_key = None
                current_lines = []
            pending_comments.append(line)
            continue

        m = key_line_re.match(line)
        if m and cur_indent == key_indent:
            # Start of a new key
            if current_key is not None:
                chunks.append((current_key.lower(), current_lines))
            current_key = m.group(1).strip()
            current_lines = pending_comments + [line]
            pending_comments = []
        else:
            # Continuation line (multi-line value or deeper indent)
            if current_key is not None:
                current_lines.append(line)
            else:
                # Orphan line before any key – keep as-is in a special chunk
                pending_comments.append(line)

    # Flush last chunk
    if current_key is not None:
        chunks.append((current_key.lower(), current_lines))
    elif pending_comments:
        chunks.append(("", pending_comments))

    # Sort chunks alphabetically by key, then flatten
    chunks.sort(key=lambda c: c[0])
    sorted_lines: list[str] = []
    for _key, lines in chunks:
        sorted_lines.extend(lines)

    return sorted_lines


def print_progress(current: int, total: int, filepath: str) -> None:
    """Print a progress checklist line like  [3/59] ✔ charts/dev/..."""
    bar_width = 30
    filled = int(bar_width * current / total) if total else bar_width
    bar = "█" * filled + "░" * (bar_width - filled)
    pct = (current / total * 100) if total else 100
    check = "√" if sys.platform == "win32" else "✔"
    print(f"  [{current}/{total}] {bar} {pct:5.1f}%  {check} {filepath}")


def main() -> None:
    script_dir = os.path.dirname(os.path.abspath(__file__))
    charts_path = os.path.join(script_dir, CHARTS_DIR)
    output_path = os.path.join(script_dir, OUTPUT_DIR)

    if not os.path.isdir(charts_path):
        print(f"ERROR: charts directory not found at {charts_path}")
        sys.exit(1)

    # Discover files
    print("\n=== ConfigMap Gatherer ===\n")
    print(f"  Source : {charts_path}")
    print(f"  Output : {output_path}\n")
    print("  Scanning for configmap.yaml / configmap.yml files ...")

    files = find_configmap_files(charts_path)
    total = len(files)
    yml_count = sum(1 for f in files if f.endswith(".yml"))
    yaml_count = total - yml_count
    print(f"  Found {total} configmap file(s)  ({yaml_count} .yaml, {yml_count} .yml).")
    if yml_count:
        print(f"  Note: .yml files will be renamed to {OUTPUT_EXTENSION} in output.")
    print()

    if total == 0:
        print("  Nothing to do.")
        return

    # Prepare output directory
    if os.path.exists(output_path):
        shutil.rmtree(output_path)
    os.makedirs(output_path, exist_ok=True)

    # Process each file
    print("  Processing & sorting keys ...\n")
    for idx, src in enumerate(files, start=1):
        rel = os.path.relpath(src, charts_path)          # e.g. dev\common\Share...\templates\configmap.yaml

        # Normalise extension: .yml -> .yaml
        if rel.endswith(".yml"):
            rel = rel[:-4] + OUTPUT_EXTENSION

        dest = os.path.join(output_path, rel)

        # Read source
        with open(src, "r", encoding="utf-8") as f:
            content = f.read()

        # Sort keys
        sorted_content = parse_and_sort_configmap(content)

        # Write to output
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "w", encoding="utf-8", newline="\n") as f:
            f.write(sorted_content)

        # Progress
        print_progress(idx, total, rel.replace("\\", "/"))

    # Summary
    print(f"\n  Done!  {total} configmap(s) collected into '{OUTPUT_DIR}/'.\n")


if __name__ == "__main__":
    main()
