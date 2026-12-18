# Emits C++ pass layouts (FFX3PassLayout setup calls) from the GLSL passes of an FFX component: Godot can't reflect
# binding names. Usage: gen_layouts.py SHADERS_DIR COMPONENT PREFIX file=PASS_ENUM ...
import os
import re
import sys

D, comp = sys.argv[1], sys.argv[2]
mapping = dict(a.split("=") for a in sys.argv[3:])
cb = open(os.path.join(D, f"ffx_{comp}_callbacks_glsl.h")).read()
decl = {}
for m in re.finditer(r"binding\s*=\s*(\w+)\s*,\s*std140\)\s*uniform\s+(\w+)_t", cb):
    decl[m.group(1)] = ("cb", m.group(2))
for m in re.finditer(r"binding\s*=\s*(\w+)[^)]*\)\s*([^;{]*?)\b(\w+)\s*(?:;|\n|\{)", cb):
    if m.group(1) in decl:
        continue
    rest, var = m.group(2), m.group(3)
    decl[m.group(1)] = ("buffer" if "buffer" in rest else "tex", var)
out = []
for f, enum in mapping.items():
    src = open(os.path.join(D, f)).read()
    srv: list[tuple[int, str]] = []
    uav: list[tuple[int, str]] = []
    sbuf: list[tuple[int, str]] = []
    ubuf: list[tuple[int, str]] = []
    cbs: list[tuple[int, str]] = []
    for m in re.finditer(r"#define\s+(\w+_BIND_(SRV|UAV|CB)_\w+)\s+(\d+)", src):
        d, kind, slot = m.group(1), m.group(2), int(m.group(3))
        k, var = decl[d]
        if kind == "CB":
            cbs.append((slot, var))
        elif k == "buffer":
            (sbuf if kind == "SRV" else ubuf).append((slot, "r_counters" if kind == "SRV" else "rw_counters"))
        else:
            (srv if kind == "SRV" else uav).append((slot, var))

    def fmt(bindings):
        return "{ " + ", ".join(f'{{ {slot}, L"{name}" }}' for slot, name in bindings) + " }" if bindings else "{}"

    out.append(
        "\t// {}{}\n\tlayout({}, {},\n\t\t\t{},\n\t\t\t{},\n\t\t\t{},\n\t\t\t{});".format(
            f, " (FFX_WAVE)" if "FFX_WAVE" in src else "", enum, fmt(srv), fmt(uav), fmt(sbuf), fmt(ubuf), fmt(cbs)
        )
    )
print("\n".join(out))
