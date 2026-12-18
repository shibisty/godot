#!/usr/bin/env python3
# Build fixes for thirdparty/amd-fsr3 (patch 0001): flat includes, no #version in the passes, no windows.h, C++ linkage,
# renamed assert functions (FSR 2.2 has the same C names), MSVC extensions, context sizes for 4-byte wchar_t, RCAS include.

import os
import re
import sys

DST = sys.argv[1]


def edit(path, fn):
    s = open(path, encoding="utf-8", errors="surrogateescape").read()
    t = fn(s)
    if t != s:
        open(path, "w", encoding="utf-8", errors="surrogateescape", newline="").write(t)


for root, _, files in os.walk(DST):
    for f in files:
        path = os.path.join(root, f)
        if not (f.endswith(".h") or f.endswith(".cpp") or f.endswith(".glsl")):
            continue

        def flat(s):
            s = re.sub(r'#include\s*[<"]FidelityFX/host/([\w.]+)[>"]', r'#include "\1"', s)
            s = re.sub(r"#include\s*<FidelityFX/gpu/(?:\w+/)?([\w.]+)>", r'#include "shaders/\1"', s)
            s = re.sub(r"#include\s*<(ffx_object_management\.h)>", r'#include "\1"', s)
            if root.endswith("shaders"):
                s = re.sub(
                    r'#include\s*"(?:fsr3upscaler|frameinterpolation|opticalflow|fsr1|spd)/([\w.]+)"',
                    r'#include "\1"',
                    s,
                )
            return s

        edit(path, flat)
        if f.endswith(".glsl") and "_pass" in f:
            edit(path, lambda s: s.replace("\n#version 450", "\n//#version 450", 1))


def assert_h(s):
    return s.replace(
        '#ifdef __cplusplus\nextern "C" {',
        '// Godot: FSR 2.2 (thirdparty/amd-fsr2) defines the same C functions.\n#define ffxAssertReport ffx3AssertReport\n#define ffxAssertSetPrintingCallback ffx3AssertSetPrintingCallback\n\n#ifdef __cplusplus\nextern "C" {',
        1,
    )


edit(os.path.join(DST, "ffx_assert.h"), assert_h)


def no_windows(s):
    # The library is compiled inside a C++ namespace: no <windows.h> there. Use the non-Windows (printf) paths.
    return s.replace("#ifdef _WIN32", "#if 0 // Godot: no <windows.h> inside the FFX3 namespace (was: #ifdef _WIN32)")


for f in ["ffx_assert.cpp", "ffx_message.cpp"]:
    edit(os.path.join(DST, f), no_windows)


def countof(s):
    return s.replace(
        '#include "ffx_fsr3upscaler_private.h"',
        '#include "ffx_fsr3upscaler_private.h"\n\n// Godot: MSVC extensions.\n#ifndef _countof\n#define _countof(array) (sizeof(array) / sizeof(array[0]))\n#endif\n#ifndef _MSC_VER\n#include <wchar.h>\n#define wcscpy_s wcscpy\n#endif',
        1,
    )


edit(os.path.join(DST, "ffx_fsr3upscaler.cpp"), countof)


# The host library is compiled inside "namespace FFX3" (see Godot's fsr3_upscaler.cpp), so C linkage would let its
# symbols collide with FSR 2's. Drop the extern "C" blocks: plain C++ linkage inside the namespace.
def no_extern_c(s):
    return re.sub(
        r"^#(ifdef __cplusplus|if defined\(__cplusplus\))[ \t]*$",
        "#if 0 // Godot: C++ linkage inside the FFX3 namespace (was: #\\1)",
        s,
        flags=re.M,
    )


for f in [
    "ffx_assert.h",
    "ffx_fsr3upscaler.h",
    "ffx_frameinterpolation.h",
    "ffx_opticalflow.h",
    "ffx_interface.h",
    "ffx_object_management.h",
    "ffx_message.h",
    "ffx_types.h",
]:
    edit(os.path.join(DST, f), no_extern_c)


def hoist_ffx_cpu(s):
    old = "#if 0 // Godot: C++ linkage inside the FFX3 namespace (was: #if defined(__cplusplus))\n#define FFX_CPU\n"
    assert old in s
    return s.replace(
        old,
        '#define FFX_CPU // Godot: hoisted out of the (disabled) extern "C" block.\n#if 0 // Godot: C++ linkage inside the FFX3 namespace (was: #if defined(__cplusplus))\n',
    )


edit(os.path.join(DST, "ffx_interface.h"), hoist_ffx_cpu)


def ctx_size(s):
    old = "#define FFX_FSR3UPSCALER_CONTEXT_SIZE (FFX_SDK_DEFAULT_CONTEXT_SIZE)"
    assert old in s
    # wchar_t is 4 bytes outside Windows, so the private context (pipeline names) outgrows the default opaque size.
    return s.replace(
        old,
        "#define FFX_FSR3UPSCALER_CONTEXT_SIZE (FFX_SDK_DEFAULT_CONTEXT_SIZE * 2) // Godot: 4-byte wchar_t (was: FFX_SDK_DEFAULT_CONTEXT_SIZE)",
    )


edit(os.path.join(DST, "ffx_fsr3upscaler.h"), ctx_size)


def rcas_single_include(s):
    old = '\t#include "ffx_fsr1.h"\n\t\n\tvoid CurrFilterPaired('
    assert old in s
    # Godot's shader builder inlines each file at its first #include only: the first one here sits in the (Xbox only)
    # paired branch, which is compiled out, so FsrRcasF() would be missing from the 32-bit branch.
    return s.replace(
        old,
        '\t// Godot: "ffx_fsr1.h" is included once, in the #else branch (Godot\'s shader builder inlines a file only at its\n\t// first #include, and this branch is compiled out).\n\t\n\tvoid CurrFilterPaired(',
    )


edit(os.path.join(DST, "shaders", "ffx_fsr3upscaler_rcas.h"), rcas_single_include)


# Frame interpolation and optical flow (E24b): MSVC extensions; 4-byte wchar_t context sizes.
def countof_for(private):
    def fn(s):
        old = f'#include "{private}"'
        assert old in s
        return s.replace(
            old,
            old
            + "\n\n// Godot: MSVC extensions.\n#ifndef _countof\n#define _countof(array) (sizeof(array) / sizeof(array[0]))\n#endif\n#ifndef _MSC_VER\n#include <wchar.h>\n#define wcscpy_s wcscpy\n#endif",
            1,
        )

    return fn


edit(os.path.join(DST, "ffx_frameinterpolation.cpp"), countof_for("ffx_frameinterpolation_private.h"))
edit(os.path.join(DST, "ffx_opticalflow.cpp"), countof_for("ffx_opticalflow_private.h"))


def ctx_size_for(macro):
    def fn(s):
        old = f"#define {macro} (FFX_SDK_DEFAULT_CONTEXT_SIZE)"
        assert old in s
        return s.replace(
            old,
            f"#define {macro} (FFX_SDK_DEFAULT_CONTEXT_SIZE * 2) // Godot: 4-byte wchar_t (was: FFX_SDK_DEFAULT_CONTEXT_SIZE)",
        )

    return fn


edit(os.path.join(DST, "ffx_frameinterpolation.h"), ctx_size_for("FFX_FRAMEINTERPOLATION_CONTEXT_SIZE"))
edit(os.path.join(DST, "ffx_opticalflow.h"), ctx_size_for("FFX_OPTICALFLOW_CONTEXT_SIZE"))
