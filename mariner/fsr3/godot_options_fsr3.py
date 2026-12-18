# Godot options for FSR 3.1 (patch 0002): reprojection matrix for invalid MVs, reactive clamp, storage formats.
import os
import sys

DST = sys.argv[1]


def edit(rel, pairs):
    p = os.path.join(DST, rel)
    s = open(p).read()
    for old, new in pairs:
        assert s.count(old) == 1, (rel, old)
        s = s.replace(old, new)
    open(p, "w").write(s)


edit(
    "ffx_fsr3upscaler.h",
    [
        (
            """    uint32_t                    flags;                              ///< combination of FfxFsr3UpscalerDispatchFlags
} FfxFsr3UpscalerDispatchDescription;""",
            """    uint32_t                    flags;                              ///< combination of FfxFsr3UpscalerDispatchFlags
    float                       reprojectionMatrix[16];             ///< Godot: the matrix used for reprojecting pixels with invalid motion vectors by using the depth.
} FfxFsr3UpscalerDispatchDescription;""",
        )
    ],
)

edit(
    "ffx_fsr3upscaler_private.h",
    [
        (
            """    float                       minDisocclusionAccumulation;
} Fsr3UpscalerConstants;""",
            """    float                       minDisocclusionAccumulation;

    float                       pad[3];                     // Godot: std140 alignment of the matrix.
    float                       reprojectionMatrix[16];     // Godot: see FfxFsr3UpscalerDispatchDescription.
} Fsr3UpscalerConstants;""",
        )
    ],
)

edit(
    "ffx_fsr3upscaler.cpp",
    [
        (
            """    // reactive mask bias
    const int32_t threadGroupWorkRegionDim = 8;""",
            """    memcpy(context->constants.reprojectionMatrix, params->reprojectionMatrix, sizeof(context->constants.reprojectionMatrix)); // Godot.

    // reactive mask bias
    const int32_t threadGroupWorkRegionDim = 8;""",
        )
    ],
)

edit(
    "shaders/ffx_fsr3upscaler_callbacks_glsl.h",
    [
        (
            """        FfxFloat32    fMinDisocclusionAccumulation;
	} cbFSR3Upscaler;""",
            """        FfxFloat32    fMinDisocclusionAccumulation;

        mat4          mReprojectionMatrix; // Godot.
	} cbFSR3Upscaler;""",
        ),
        (
            """	return texelFetch(r_reactive_mask, FfxInt32x2(iPxPos), 0).r * cbFSR3Upscaler.fReactivenessScale;""",
            """#if FFX_FSR3UPSCALER_OPTION_GODOT_REACTIVE_MASK_CLAMP
	return min(texelFetch(r_reactive_mask, FfxInt32x2(iPxPos), 0).r, 0.9f) * cbFSR3Upscaler.fReactivenessScale;
#else
	return texelFetch(r_reactive_mask, FfxInt32x2(iPxPos), 0).r * cbFSR3Upscaler.fReactivenessScale;
#endif""",
        ),
        (
            """	return textureLod(sampler2D(r_reactive_mask, s_LinearClamp), fUV, 0.0).x * cbFSR3Upscaler.fReactivenessScale;""",
            """#if FFX_FSR3UPSCALER_OPTION_GODOT_REACTIVE_MASK_CLAMP
	return min(textureLod(sampler2D(r_reactive_mask, s_LinearClamp), fUV, 0.0).x, 0.9f) * cbFSR3Upscaler.fReactivenessScale;
#else
	return textureLod(sampler2D(r_reactive_mask, s_LinearClamp), fUV, 0.0).x * cbFSR3Upscaler.fReactivenessScale;
#endif""",
        ),
        (
            """	FfxFloat32x2 fSrcMotionVector = texelFetch(r_input_motion_vectors, iPxDilatedMotionVectorPos, 0).xy;

	FfxFloat32x2 fUvMotionVector = fSrcMotionVector * MotionVectorScale();""",
            """	FfxFloat32x2 fSrcMotionVector = texelFetch(r_input_motion_vectors, iPxDilatedMotionVectorPos, 0).xy;

#if FFX_FSR3UPSCALER_OPTION_GODOT_DERIVE_INVALID_MOTION_VECTORS
	bool bInvalidMotionVector = all(lessThanEqual(fSrcMotionVector, vec2(-1.0f, -1.0f)));
	if (bInvalidMotionVector)
	{
		FfxFloat32 fSrcDepth = LoadInputDepth(iPxDilatedMotionVectorPos);
		FfxFloat32x2 fUv = (iPxDilatedMotionVectorPos + FfxFloat32(0.5)) / RenderSize();
		fSrcMotionVector = FFX_FSR3UPSCALER_OPTION_GODOT_DERIVE_INVALID_MOTION_VECTORS_FUNCTION(fUv, fSrcDepth, cbFSR3Upscaler.mReprojectionMatrix);
	}
#endif

	FfxFloat32x2 fUvMotionVector = fSrcMotionVector * MotionVectorScale();""",
        ),
        # The luma history surface is created as R16G16B16A16_FLOAT; the storage image must declare the same format.
        (
            """layout (set = 0, binding = FSR3UPSCALER_BIND_UAV_LUMA_HISTORY, rgba8) uniform image2D  rw_luma_history;""",
            """layout (set = 0, binding = FSR3UPSCALER_BIND_UAV_LUMA_HISTORY, rgba16f) uniform image2D  rw_luma_history; // Godot: was rgba8, the surface is R16G16B16A16_FLOAT.""",
        ),
    ],
)
