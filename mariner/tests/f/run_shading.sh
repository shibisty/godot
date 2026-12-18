#!/bin/sh
# M1-M3 end to end: the overrides are read at start-up, so the scene runs twice.
#   GODOT=/path/to/godot sh run_shading.sh     -> "shading_check ok"
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
cat > override.cfg <<'EOF'
[rendering]

shading/overrides/multiscatter_diffuse=false
shading/overrides/micro_shadowing=false
shading/overrides/multi_bounce_ao=false
EOF
$GODOT --path . --rendering-driver vulkan -s shading.gd
rm -f override.cfg
$GODOT --path . --rendering-driver vulkan -s shading.gd
