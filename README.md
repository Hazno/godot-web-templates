# Godot web export templates

Ready-built Godot web export templates for deploy builds: CI, Cloudflare Pages, Netlify or any other host that
exports a Godot game for the web on each push. Each template is one small file at a fixed link.

## Why

A web export needs Godot's web template, and the usual ways to get it into a build are slow:

| Source | What each build fetches | Time per build |
|---|---|---|
| This repo | one template, 8 to 10 MB | about a second |
| Godot's official export templates | a package with every platform (1.35 GB for Godot 4.8), to unpack one file | about 30 s at 50 MB/s, over 2 minutes at 10 MB/s, unless the host caches it |
| Compiling it in the build | the Emscripten SDK and the Godot source, then a compile | 4 to 6 minutes on a 16-thread desktop, 15 to 30 minutes on a GitHub Actions runner |

No token, cache or toolchain needed: one `curl`.

## Templates

| Template | For | What it includes |
|---|---|---|
| `2d` | 2D games | Everything in Godot's web template except 3D: 2D rendering, physics and navigation, GUI and text, all audio and video formats, networking (HTTP, WebSocket, WebRTC, multiplayer), shaders. A 2D game runs on the web as it does in the editor, and players download about 20% less. |
| `3d` | 3D games, or games that mix 2D and 3D | Everything in Godot's web template. |

Both are single-threaded (`web_nothreads_release`), so the game runs on any web host, without cross-origin isolation
headers, and in Safari on iOS.

Available now, with the engine's download size for players:

| Godot | `2d` | `3d` |
|---|---|---|
| 4.8 | 7.7 MB | 9.5 MB |
| 4.7.2 | 8.2 MB | 10.1 MB |

```
web_nothreads_release-4.8-em6.0.12-2d-4029e836d36d.zip
web_nothreads_release-4.8-em6.0.12-3d-3c876f74e14d.zip
web_nothreads_release-4.7.2-em4.0.11-2d-4029e836d36d.zip
web_nothreads_release-4.7.2-em4.0.11-3d-3c876f74e14d.zip
```

All files are on the release [`web-template`](https://github.com/Hazno/godot-web-templates/releases/tag/web-template).

## Using one

Pin the file name in your game next to its Godot version, then install it in the deploy build:

```bash
curl -fsSL -o template.zip \
  "https://github.com/Hazno/godot-web-templates/releases/download/web-template/$WEB_TEMPLATE"
mkdir -p "$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
cp template.zip "$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable/web_nothreads_release.zip"
```

That is the Linux folder; on macOS it is `~/Library/Application Support/Godot/export_templates/`, on Windows
`%APPDATA%\Godot\export_templates\`. In the export preset, turn off *Thread Support*
(`variant/thread_support=false`) so Godot uses the no-threads template.

A file name reads `web_nothreads_release-<godot>-em<emscripten>-<template>-<hash>.zip`: the Emscripten version is the
one Godot's own web CI uses for that release, and the hash covers the build options. A published file is never
replaced: changed options make a new file name, so a pinned name always downloads the same file.

## Building one

For a Godot version that is not listed yet, open an issue, or build it yourself:

```bash
./build.sh <godot_version> <2d|3d> <work_dir>    # e.g. ./build.sh 4.8 2d /abs/path/wt-build
./build.sh --key <godot_version> <2d|3d>         # print the file name
```

It installs the Emscripten version Godot uses for that release, clones the Godot release and compiles the unmodified
source with the options in `profiles/2d.py` or `profiles/3d.py` (`optimize=size_extra`, the Closure compiler). The
file lands in `<work_dir>`, which keeps a few GB of toolchain and sources between runs. With write access to this
repo, `--upload` adds it to the release. Runs in Git Bash on Windows, on Linux and on macOS with the same result on
each; needs git, curl and Python 3.10+.

## License

The templates are Godot Engine, under its MIT license: see [`LICENSE-GODOT.txt`](LICENSE-GODOT.txt). The build
script and profiles are MIT-licensed: see [`LICENSE`](LICENSE).
