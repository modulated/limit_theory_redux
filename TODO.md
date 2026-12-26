# TODO

Everything still open for Meridian, in one place. Collected from the design docs under
`doc/engine/` and the `TODO`/`FIXME` comments in `engine/` and `script/` (except `script/jit/`
and `_outdated` tests). Each item was checked against the code; finished items are left out.

When you finish an item, delete it here. When you find new work, add it here, not in a new plan doc.

## 1. Gameplay

In order: each step builds on the one before.

1. **Economy.** What it does and how to tune it is in [doc/items.md](doc/items.md). Still to do:
   - [ ] Workers are only hands: never paid, never hired, their cargo irrelevant. Wages and a
         labour market would make a station's crew a real cost.
   - [ ] Balance: trading inside one system pays only about 11,000 credits an hour (safe work pays
         20,000-35,000), and crafting in some systems pays nothing. Tune with
         `luajit tools/economy-sim.lua --seeds 8 --prospector --trader`.
   - [ ] **Material mastery:** recipe mastery makes runs faster and cheaper to rent; let it also
         reduce the materials a run uses.

2. **Agreed with the owner, in this order.**
   - [ ] **Jump gates that fit the lore.** New gate designs (the ones there were made before the lore was
         written), and something in the ring that shows how much gatefire is left. Concepts first, for the
         owner to choose from.
   - [ ] **Two more specialised stations**, right after the gates (designs agreed:
         https://claude.ai/artifact/MZCaXaf5fHbnybVrkrVAfT). The Astrolabe, a domed tower inside
         turning rings: the Vesperate's navigators' school, one or two in a galaxy, where licensed
         navigators are hired. The Long Eye, a great mirror of hexagons: a sun harvester close to
         its star, which makes energy cells and other power goods cheaply.
   - [ ] **Hidden places, the rest of them** (`res/data/landmarks.toml`, `LandmarkScenes`; ten
         strange sights and five that do something are in). Next, six natural spectacles: The Glass
         Reef, The Scar, The Weeping Moon, The Flock, The Storm Wall, Black Noon. Then twelve
         more: The Burrow, The Test Course, The Broken Seal, The Refrain, The Keeper's Hut, The Door,
         The Flawed Casting, The Banked Fire, The Second Wake, The Galley, The Tidy Rows, The Study.
         Story is told by places, never by dialogue or a quest log: no markers,
         no reward screen, nothing to sell, and the Meridian Log never says how many are left.
   - [ ] **New lore cards and realm doctrines.** Cards for Groundfolk, The Long Dark, The realms, The
         clans, Keepers and Familiar Core (`res/data/lore.toml`). Each realm's doctrine
         (`res/data/polity_doctrines.toml`) shows on its card, changes what it does (tolls, bans,
         patrols, quarrels) and how its stations and ships look (banners, lamps, hull trim).
   - [ ] **Ships that tell a story**, passing through and never explained: a funeral convoy, a levy
         ship, pilgrims, a lamp tender, political escorts.
   - [ ] *Later:* boarding ships; passengers.
   - [ ] *Later:* **a jump gate burning with gatefire** when it is destroyed: slow, white, nearly silent,
         and the frame keeps burning. Design it on the three gate models (`GateModels`)
         and the fire in them (`GateWindow`).
   - [ ] *Later:* a garrison's batteries can be shot out one at a time, which opens a safe way in.

## 2. Performance

- [ ] **Lua garbage in play:** about 60 KB a frame at 400 fps. The largest left: drawing the UI (18 KB)
      and the sensors (3 KB: a `Position` per signature each frame, which contacts keep a reference to).
- [ ] **Collision shapes on macOS:** the Windows and Linux releases carry them finished
      (`doc/releasing.md`); a Mac still makes its own in the first game.
- [ ] **Stack overflow seen once** (main thread, 24 s into a new game, 2026-12-26) in 1 of 17
      runs, with LuaJIT's sampling profiler (`jit.profile`, 1 ms) on. Not reproduced since; none in
      the 9 runs without the profiler.
- [ ] **WeaponSystem Lua hot path follow-up:** add a batched per-battery line-of-sight call, and
      re-profile a Lawless combat scene to record the new numbers (`doc/engine/lua-workers.md`,
      step plan A; L1 in `doc/engine/parallel-recording.md`).
- [ ] **Worker-based ship generation**, only if a spawn measures over ~20 ms
      (`doc/engine/lua-workers.md`, step plan B, steps 1 and 3-6).
- [ ] **Earlier wgpu submit (P1):** submit after the last scene pass, not only at
      `SwapBuffers`, if GPU timing shows the GPU idling at the start of the frame.
- [ ] **Parallel wgpu pass encoding (R1):** deferred until render-thread CPU time exceeds ~70%
      of the frame (`doc/engine/parallel-recording.md` §5).
- [ ] **Mesh batching:** merge LOD meshes into one vertex and index buffer
      (`engine/lib/phx/src/render/lod_mesh.rs`); 16-bit indices where they fit.
- [ ] **HmGui:** skip layout and drawing of widgets outside the screen or a clipped container;
      reuse unchanged widgets instead of clearing all layers; fold stable IDs into widget hashes
      (`engine/lib/phx/src/ui/hmgui/gui.rs`, `engine/lib/phx/src/ui/hmgui/container.rs`,
      `engine/lib/phx/src/ui/hmgui/widget.rs`).
- [ ] **Text:** a texture per large text block costs memory
      (`engine/lib/phx/src/ui/hmgui/text/text_data.rs`); reuse persistent `Tex2D` on edit when
      size matches; optimize `Atlas::flush` dirty region (`engine/lib/phx/src/render/font.rs`).
- [ ] **Distribution sampling** is O(n); use the alias method (`script/Core/Util/Distribution.lua`).
- [ ] **glam `scalar-math`:** check whether SIMD can be turned on without breaking the Lua FFI
      struct layouts (introduce 4-byte-aligned FFI wrapper structs for `Vec4`/`Mat4`/`Quat`).
- [ ] **Rust hot-path allocations & locks:** index `Profiler` scopes by ID
      (`engine/lib/phx/src/system/profiler.rs`), share `EventBus` `Payload` via `Arc` and index
      entity-targeted subscribers + replace `Vec::insert(0)`
      (`engine/lib/phx/src/engine/event_bus/bus.rs`), replace `FrameTimer` `HashMap` with fixed
      array, and avoid dummy `PhysicsWorld` alloc in `RapierWrapper::replace`
      (`engine/lib/phx/src/physics/wrappers.rs`).
- [ ] **LuaJIT hot paths:** hoist per-frame `require(...)` calls;
      cache view models/timers in `StationTabs` instead of rebuilding/sorting
      every frame; preallocate scratch tables in `EnginePlumeSystem`, `AsteroidFieldSystem`,
      `NpcSystem`, and `RenderCoreSystem`; cache `ffi.typeof` in
      `engine/lib/phx/script/ffi_gen/EventBus.lua` / `script/Core/Util/PayloadConverter.lua`.

## 3. Engine robustness

- [ ] **Harden FFI inputs & buffers.** Validate nullable pointers / enum discriminants in
      `luajit-ffi-gen` instead of taking `&T`/`&mut T`/`Box<T>`/Rust enums directly
      (`engine/lib/luajit-ffi-gen/src/impl_item/generate_rust.rs`,
      `engine/lib/luajit-ffi-gen/src/enum_item/generate_rust.rs`), and replace single-slot
      `thread_local!` buffer overwrites in `static_string!` / `gen_buffered_ret`.
- [ ] **Fewer `unwrap()`s and panics** in `phx`: physics handles and raw `NonNull` pointers
      (`engine/lib/phx/src/physics/physics.rs`; arena indices instead).
      `engine/lib/phx/src/render/mesh.rs` asks for an error enum.
- [ ] **Remove `#[allow(unsafe_code)]`** where marked `TODO: remove`:
      `engine/lib/phx/src/physics/rigid_body.rs`,
      `engine/lib/phx/src/render/mesh.rs` (`get_vertex` aliasing UB),
      `engine/lib/phx/src/render/gpu/render_pass.rs` (`RenderPass_Alloc` raw `*mut u8`
      use-after-flush), `engine/lib/phx/src/system/mem_pool.rs`,
      `engine/lib/phx/src/system/memory.rs`, `engine/lib/phx/src/error.rs`,
      `engine/lib/phx/src/engine/engine.rs`, `engine/lib/phx/src/engine/task_queue/lua_worker.rs`,
      `engine/lib/phx/src/ui/hmgui/mod.rs`, and the `luajit-ffi-gen` tests.
- [ ] **Bad indices return silent defaults** in input state
      (`engine/lib/phx/src/input/button_state.rs`, `engine/lib/phx/src/input/axis_state.rs`,
      `engine/lib/phx/src/input/devices/gamepad/state.rs`); decide on errors or warnings.
- [ ] **Hanging worker threads** have no handling
      (`engine/lib/phx/src/engine/task_queue/worker_instance.rs`).
- [ ] **Intersection & math bugs:** `box_cast`/`sphere_cast` use `f32`; `to_euler`/`from_euler`
      order mismatch; `Rng::get_int` endpoint bias (fixing it changes every generated system);
      `File::close` doesn't close FD (`engine/lib/phx/src/system/file.rs`).
- [ ] **Touch and input-method text entry** (Chinese, Japanese and Korean typing) are not handled
      in `engine/lib/phx/src/engine/main_loop.rs`.
- [ ] **Lua error handler** does not print locals (`script/Core/Util/ErrorHandler.lua`).
- [ ] **Lua FFI `Type` hacks** (`script/Core/CFFI/Type.lua`) and `PayloadConverter.Cache`
      unbounded leak (`script/Core/Util/PayloadConverter.lua`).
- [ ] **ECS `DeepClone`:** `DeepClone` aliases native `cdata` (`script/Core/ECS/Registry.lua`,
      `script/Core/Util/Clone.lua`).

## 4. Rendering (wgpu)

Left over from the wgpu port (`doc/engine/wgpu-migration-gaps.md`, "Left after S11", and
`doc/engine/render-api-v2.md`, "What is not covered").

- [ ] `Tex2D::deep_clone` (`CopyTexture2DFromFramebufferByResource`) is a logged no-op. Nothing
      active calls it.
- [ ] Depth textures cannot be read back.
- [ ] No multisampling; `MirrorClamp` behaves as clamp-to-edge; wireframe needs
      `POLYGON_MODE_LINE`.
- [ ] The 16F fallback for adapters without `FLOAT32_FILTERABLE`/`FLOAT32_BLENDABLE` has never
      been run.
- [ ] Effect shaders that write only `outColor` leave other MRT attachments undefined.
- [ ] The window renders to an offscreen backbuffer and blits at present: one extra full-screen
      copy per frame.
- [ ] The stats dashboard's per-category timing is not collected on wgpu (gap 17).
- [ ] Untested: a lost or outdated swapchain, resizing with a pass open, shader hot reload
      (`tools/render_validation/hot_reload_probe.py` not run), the `GenerateMips` grow path on
      cube and 3D textures.
- [ ] 3D layer attachments use the whole volume view (`depth_slice`,
      `doc/engine/render-api-v2.md` S2 notes).
- [ ] Text rendering works around a 1-pixel shift from `swash`/`zeno`
      (`engine/lib/phx/src/ui/hmgui/text/text_render.rs`,
      `engine/lib/phx/src/ui/hmgui/text/text_data.rs`).
- [ ] **wgpu format & cache robustness:** avoid forcing `R32F`/`RGBA32F` down when only
      `FLOAT32_FILTERABLE` is present (`engine/lib/phx/src/render/thread/command_executor_wgpu.rs`);
      add scene-reset cache eviction (`engine/lib/phx/src/render/thread/command_executor_wgpu.rs`);
      guard comment/array edge
      cases in GLSL adapter (`engine/lib/phx/src/render/thread/command_executor_wgpu/shader.rs`); gate
      `Renderer::swap_buffers` unsafe FFI bypass (`engine/lib/phx/src/render/thread/renderer_ffi.rs`).

### Planet generator

One modular generator bakes every planet and moon (`script/Shared/Rendering/PlanetRecipes.lua`,
`res/shader/include/planetgen/`). Budgets at 1080p with a planet filling the screen: under 1 ms of
GPU on a GTX 1660 class card at High, 60 fps on an integrated GPU at Low, and no frame with over
4 ms of baking. Check them from `CAPTURE gpu_ms`.

- [ ] Bake a low-resolution cube first and swap in the full one.
- [ ] PG7 Performance: High is over budget (1.0-1.4 ms of planet on an RTX 2080 Ti at 1080p, so
      about 2.8 ms on a GTX 1660), mostly the air at 16 samples; Low and Medium are 0.5 and
      0.65-0.9 ms. Make High cheaper, then check the budgets on a mid-range GPU and an iGPU.

## 5. Build, CI and tooling

- [ ] **Generated-bindings drift check:** fail CI if building `phx` changes
      `engine/lib/phx/script/ffi_gen` or `engine/lib/phx/script/meta/`.
- [ ] **Duplicate font crates:** `parley` 0.13 and `swash` 0.2 need different `skrifa`,
      `read-fonts` and `font-types` versions. Unify when `swash` accepts `skrifa` 0.49.
- [ ] **Release CPU target:** decide whether shipped x86_64 builds should target `x86-64-v2`.
- [ ] **Tests for pure logic:** `engine/lib/phx/src/math/` (intersections, octree, frustum planes)
      and golden tests for the FFI generator's Lua output.
- [ ] **Generator TODOs:** enum `repr` from `#[repr(...)]`, copyable-type marking, the
      `OUT_DIR` workaround (`engine/lib/luajit-ffi-gen/src/`).
- [ ] **Split large files:** `engine/lib/phx/src/ui/hmgui/gui.rs`, the wgpu executor.

## 6. Lua & Gameplay Correctness

- [ ] **Settings & core Lua utils:** fix `IOEx` `io.mkdir` (`script/Core/LuaExtensions/IOEx.lua`)
      and `InitFiles:writeUserInits` (`script/Core/Util/InitFiles.lua`); throttle
      `MemoryReporter` logging (`script/Modules/Profiling/MemoryReporter.lua`).
- [ ] `PlanetaryRingMotionComponent` and `CloudMotionComponent` subscribe to events themselves;
      move that logic into a system (`script/Modules/CelestialObjects/Components/Simulation/`).

## 7. Architecture & Modularity

- [ ] **Modularize `ContractBoard`:** replace `offer.kind` `if/elseif` chains with a per-kind
      handler table.
- [ ] **Separate engine subsystems & `internal`/`luajit-ffi-gen` boundaries:** replace `Engine_*`
      raw pointer callbacks with scoped subsystem borrows (`engine/lib/phx/src/engine/engine.rs`,
      `engine/lib/phx/src/engine/main_loop.rs`), pass `#[repr(C)]` settings across `meridian` ->
      `phx`, and decouple `luajit-ffi-gen` from hardcoded `phx` paths/`COPY_TYPES`.
- [ ] **Decouple generators from `_G`/ECS/GPU for Lua workers:** emit plain vertex/index/data
      buffers from procedural generators and instantiate `Mesh`/`Tex2D`/ECS on the main thread;
      retire `Namespace.Inline` global pollution.
