# 2d: for 2D games. Every module of Godot's web template except 3D, so a 2D game runs on the web as it does in the
# editor and players download about 20% less.
#
# platform, target and threads are on the scons command line (build.sh): SConstruct reads them before this file.
arch = "wasm32"
production = "yes"
optimize = "size_extra"
debug_symbols = "no"
use_closure_compiler = "yes"
disable_3d = "yes"
