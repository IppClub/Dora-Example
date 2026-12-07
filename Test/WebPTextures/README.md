# Static WebP texture regression

Requires Python with Pillow and matching native Dora build artifacts. From the
Dora-SSR checkout, set `DORA_ENGINE_ROOT` to that checkout and `DORA_TEST_REPO`
to Dora-Example. Use the same platform, architecture and build mode for the
decoder test as for the native libraries.

```sh
python "$DORA_TEST_REPO/Test/WebPTextures/fixtures.py" build/webp-fixtures
(
  cd "$DORA_TEST_REPO/Test/WebPTextures"
  xmake f -p macosx -a arm64 -m release
  xmake build WebPTextures
  xmake run WebPTextures "$DORA_ENGINE_ROOT/build/webp-fixtures"
)
xmake test-suite --repo="$DORA_TEST_REPO" --case=test_webp_textures_engine -- build/macosx/arm64/release/Dora build/webp-runtime
```

The decoder checks exact lossless RGBA pixels, orientation, partial alpha,
lossy pixels with tolerance, content detection despite a PNG suffix, rejected
animation/truncated/invalid inputs, and allocation failure. PNG/JPG are controls.
The engine checks synchronous/asynchronous cache loading, unloading/reloading,
Texture2D and Sprite construction, and matching PNG/WebP GPU readback. It saves
an ImGui screenshot for visual inspection; `--cover` also exercises an actual
downloaded cover without committing third-party artwork as a fixture.
Pass `--godot-library /path/to/dora_godot.dll` to also load an existing matching
Godot runtime and check GDScript in the same process before the texture checks.
Windows runs use an isolated exported-game ID, leaving an existing editor alone.
