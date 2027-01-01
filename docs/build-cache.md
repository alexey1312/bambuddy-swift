# The cache of Debug builds

`scripts/build_app.sh` turns on the compilation cache of Xcode for a Debug build on your computer.
A Release build and CI do not use it.

Each worktree and each platform has its own cache:
`Apps/DerivedData/<platform>/CompilationCache.noindex`.
The first build in a new worktree copies the cache of the main checkout.
Do not put a worktree in `/tmp`: this folder is a link, and the build then finds almost no Swift result in the copy.
Two worktrees do not use the same cache, because two builds at the same time can damage it.

## Keep the cache new

The copy helps only when the main checkout has a cache.
After a large change of `main`, update the main checkout and build there, for example with `mise run build:ios`.

## Result

Xcode 27.3, Apple M4 Pro, a Debug build for the iOS Simulator in a new worktree, 2 runs of each:

| Build | Time |
| --- | --- |
| No cache | 45 s |
| Copy of the cache, no change | 22 s |
| Copy of the cache, one changed file in `LayerbayUI` | 28 s |

One run of each other platform, with no change after the copy:

| Platform | No cache | Copy of the cache |
| --- | --- | --- |
| Mac | 21 s | 10 s |
| Apple TV | 17 s | 8 s |
| Apple Watch | 17 s | 7 s |

A copy of 1.2 GB uses no space at first, and 170 to 270 MB after the build.

## Breakpoints

With the cache, the debug data has the path `/^checkout` in the place of your folder.
A breakpoint with a file name works.
For a breakpoint with a full path, give LLDB the real folder:

```text
settings set target.source-map /^checkout /path/to/your/worktree
```

A build in the Xcode app does not use these settings.

## When a build fails

On Xcode 27.1 and 27.3, the build system can crash when it shows a warning from the cache again.
Layerbay did not have this crash in the tests.
If it occurs, build without the cache:

```sh
BUILD_CACHE=0 mise run build:ios
```
