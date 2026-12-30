# Windows x64 · test.4 (190547)

Use the attached RustReach-source ZIP for the populated, patched submodule and generated Flutter bridge files. Do not reapply the hbb_common patch to that ZIP.

For a Git checkout of the release tag, run `git submodule update --init --recursive`, then from the repository root run `git -C libs/hbb_common apply ../../rustreach-build/hbb_common.patch` against 4aa4ed26519b15ede45ca3fa5b955c687b4cd3ae. Copy the generated bridge inputs from the attached source ZIP or the corresponding [upstream bridge artifact](https://github.com/rustdesk/rustdesk/actions/runs/50764163152) (artifact 17423210224). Paths are src/bridge_generated{,.io}.rs, flutter/lib/generated_bridge{,.freezed}.dart, flutter/{macos,ios}/Runner/bridge_generated.h.

- Windows x64 MSVC, Rust 1.75.0, Flutter 3.24.5, Dart 3.5.4. Use a separate Flutter SDK checkout and apply flutter-3.24.5.patch from this directory to its root once. See FLUTTER-LICENSE.
- Follow the x64 toolchain, vcpkg and Flutter engine preparation in [.github/upstream-workflows/flutter-build.yml](../.github/upstream-workflows/flutter-build.yml). Use the [Windows engine](https://github.com/rustdesk/engine/releases/download/main/windows-x64-release.zip) with SHA-256 ec8cabf36ee4ff24c8d98de25b00e70781eb03876265aee84d0fe554a110036e under the Flutter SDK bin/cache/artifacts/engine/windows-x64-release directory.
- Set VCPKG_ROOT and use the x64-windows-static dependencies. Preserve the Cargo and Flutter lockfiles. With Rust, Python, Flutter, Visual Studio C++ tools and the native dependencies available, run from the project root in PowerShell:

```powershell
$env:RUSTREACH_SINGLE_MEDIA = '1'
$env:RUSTREACH_PERF_TEST = '1'
$env:RUSTREACH_WINDOWS_BUILD_ID = [DateTime]::UtcNow.Ticks.ToString()
python build.py --portable --flutter --skip-portable-pack --hwcodec --vram
```

The test build enables peer performance statistics. Omit RUSTREACH_PERF_TEST in a clean normal build to exclude this feature. The ZIP includes project sources, not a preinstalled toolchain. Rebuilding on a fresh machine and byte-for-byte reproducibility have not been verified.

For test.4 use Python 3, the Windows SDK (fxc), and the Intel Media SDK headers and libraries in the x64 static vcpkg tree. Run python flutter/windows/enhance/pack.py before building to regenerate the pinned display shader and digest. It writes rr-display-enhance@1.1.0.zip to the sibling directory 插件/待发布. Copy this ZIP next to rustdesk.exe for the optional test plugin. CMake adapts the pinned GPU texture renderer in the build directory. Keep the upstream licenses alongside the runtime.
