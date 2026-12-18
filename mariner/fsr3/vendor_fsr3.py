#!/usr/bin/env python3
# Copies the FSR 3.1 upscaler, frame interpolation and optical flow of AMD FidelityFX SDK 1.1.4 into thirdparty/amd-fsr3
# (flat layout: Godot's shader builder resolves #include relative to the including file). Then fix_fsr3.py (patch 0001)
# and godot_options_fsr3.py (patch 0002). Usage: vendor_fsr3.py SDK_DIR DST_DIR
import os
import shutil
import sys

SDK = sys.argv[1]  # .../FidelityFX-SDK (v1.1.4)
DST = sys.argv[2]  # .../thirdparty/amd-fsr3
S = os.path.join(SDK, "sdk")
host = [
    "ffx_fsr3upscaler.h",
    "ffx_frameinterpolation.h",
    "ffx_opticalflow.h",
    "ffx_interface.h",
    "ffx_types.h",
    "ffx_error.h",
    "ffx_util.h",
    "ffx_assert.h",
    "ffx_message.h",
]
src = [
    ("src/components/fsr3upscaler", ["ffx_fsr3upscaler.cpp", "ffx_fsr3upscaler_private.h"]),
    ("src/components/frameinterpolation", ["ffx_frameinterpolation.cpp", "ffx_frameinterpolation_private.h"]),
    ("src/components/opticalflow", ["ffx_opticalflow.cpp", "ffx_opticalflow_private.h"]),
    ("src/shared", ["ffx_assert.cpp", "ffx_message.cpp", "ffx_object_management.h", "ffx_object_management.cpp"]),
]
gpu = [
    "ffx_common_types.h",
    "ffx_core.h",
    "ffx_core_cpu.h",
    "ffx_core_glsl.h",
    "ffx_core_hlsl.h",
    "ffx_core_gpu_common.h",
    "ffx_core_gpu_common_half.h",
    "ffx_core_portability.h",
    "fsr1/ffx_fsr1.h",
    "spd/ffx_spd.h",
]
if os.path.exists(DST):
    shutil.rmtree(DST)
os.makedirs(os.path.join(DST, "shaders"))
shutil.copy(os.path.join(SDK, "LICENSE.txt"), os.path.join(DST, "LICENSE.txt"))
for f in host:
    shutil.copy(os.path.join(S, "include/FidelityFX/host", f), DST)
for d, files in src:
    for f in files:
        shutil.copy(os.path.join(S, d, f), DST)
for f in gpu:
    shutil.copy(os.path.join(S, "include/FidelityFX/gpu", f), os.path.join(DST, "shaders"))
for comp in ["fsr3upscaler", "frameinterpolation", "opticalflow"]:
    g = os.path.join(S, "include/FidelityFX/gpu", comp)
    for f in sorted(os.listdir(g)):
        if f.endswith(".h"):
            shutil.copy(os.path.join(g, f), os.path.join(DST, "shaders"))
    p = os.path.join(S, "src/backends/vk/shaders", comp)
    for f in sorted(os.listdir(p)):
        if f.endswith(".glsl"):
            shutil.copy(os.path.join(p, f), os.path.join(DST, "shaders"))
print("copied", sum(len(fs) for _, _, fs in os.walk(DST)), "files")
