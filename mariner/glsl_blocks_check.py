#!/usr/bin/env python3
# Mariner: GLSL interface blocks and structs must end with ";" (or an instance name and ";").
# clang-format (RemoveSemicolon: true) drops the ";" of blocks without an instance name - the shader no longer compiles.
# Usage: glsl_blocks_check.py FILE... ; prints "file:line: ..." for each bad block, exit 1 if any.
import re
import sys

OPEN = re.compile(
    r"^\s*(layout\s*\(.*\)\s*)?((restrict|readonly|writeonly|coherent|volatile)\s+)*(uniform|buffer|struct)\s+\w+\s*\{"
)
bad = 0
for path in sys.argv[1:]:
    try:
        lines = open(path, encoding="utf-8").read().split("\n")
    except OSError:
        continue
    i = 0
    while i < len(lines):
        if OPEN.match(lines[i]) and "}" not in lines[i]:
            depth = lines[i].count("{") - lines[i].count("}")
            j = i + 1
            while j < len(lines) and depth > 0:
                prev = lines[j - 1].strip()
                if "{" in lines[j] and (prev.startswith("#else") or prev.startswith("#elif")):
                    j += 1  # The same block opened again in another preprocessor branch.
                    continue
                depth += lines[j].count("{") - lines[j].count("}")
                j += 1
            close = lines[j - 1].strip()
            nxt = lines[j].strip() if j < len(lines) else ""
            if not (
                re.match(r"^}\s*\w*\s*(\[.*\])?\s*;", close)
                or (close == "}" and re.match(r"^\w+\s*(\[.*\])?\s*;", nxt))
            ):
                print(f'{path}:{j}: block opened at line {i + 1} does not end with ";"')
                bad += 1
            i = j
        else:
            i += 1
sys.exit(1 if bad else 0)
