# TODO

Everything still open for Meridian, in one place. Collected from the design docs under
`doc/engine/` and the `TODO`/`FIXME` comments in `engine/` and `script/` (except `script/jit/`
and `_outdated` tests). Each item was checked against the code; finished items are left out.

When you finish an item, delete it here. When you find new work, add it here, not in a new plan doc.

## 1. Gameplay

In order: each step builds on the one before.

1. **Routes and waypoints.** Autopilot only flies to one target. Add a `NavigationComponent`
   (ordered waypoints, current leg, route state) and a `NavigationSystem` that feeds
   `AutoPilotSystem` one leg at a time. On `SystemMap`, shift-click appends a
   waypoint and the route is drawn with an ETA per leg. Add a `ClearRoute` binding. Pure Lua.
2. **Docking** (started). Still to do: docking ports and an approach path (ships now appear
   inside the station), and docking as a route waypoint.
4. **Obstacle avoidance.** Autopilot flies straight lines and can fly through a planet. Expose
   `Physics::shape_cast`/`shape_overlap` (`engine/lib/phx/src/physics/physics.rs`) to Lua, then
   steer around bodies' bounding spheres. Optional: smooth routes with a 3D Catmull-Rom or
   Bézier curve.
5. **Save persistence gaps** (`script/Shared/Save/`). Persist NPC ships across saves (they are
   regenerated on load).
6. **Economy.** What it does and how to tune it is in [doc/items.md](doc/items.md). Still to do:
   - [ ] Workers are only hands: never paid, never hired, their cargo irrelevant. Wages and a
         labour market would make a station's crew a real cost.
   - [ ] Ships the player can rename, and a fleet list away from the station screen (you can only
         see the ships parked where you are standing).
   - [ ] Balance: trading inside one system pays only about 11,000 credits an hour (safe work pays
         20,000-35,000), and crafting in some systems pays nothing. Tune with
         `luajit tools/economy-sim.lua --seeds 8 --prospector --trader`.
   - [ ] **Material mastery:** recipe mastery makes runs faster and cheaper to rent; let it also
         reduce the materials a run uses.
7. **NPCs and combat.** Still to do:
   - [ ] Manual fire for the player. Target lock exists (the overview's Target: every mount that
         can reach it takes it; Attack turns them on a ship that is not hostile), but the turrets
         still choose when to fire.
   - [ ] Prospecting follow-ups: hide unsurveyed belt compositions on the system map, and add a
         world marker for surveyed rocks (see [doc/items.md](doc/items.md)).
   - [ ] Legacy's dust clouds (the streaking dust is upstream's SpeedFeelSystem, which
         replaced this fork's port of Legacy's flecks; the clouds need their texture pass and
         shader converted).
   - [ ] Credits only come from bounties, trading and mining sales; they go on hull repairs,
         factory leases, fittings, hulls and ship insurance. Fuel and ammunition are the obvious
         sinks still missing.
   - [ ] **Hunters scan the player down.** Ships that hunt the player now just appear next to them:
         security hunter waves at 3+ stars (`Meridian:updateWanted`), the pirates' bounty
         hunters and nemeses (`Meridian:updateRevenge`), siege defenders. Have them find the
         player first: a hunter enters the system and sweeps it with scan pulses that narrow on
         the player's signature (bigger and louder ships, warp and weapons fire show up sooner;
         cloak, sensor masking deep in wells, and holding still after a jump hide it), then warps
         to where it got a fix. Each sweep that touches the player plays "Caution: scanner
         activity detected." (`scanner_activity`, recorded, not played yet) and puts a bearing on
         the HUD, so the player has time to run, hide or set up. Use it for border-war invasion
         fleets too, once they come for the player.

## 2. Performance

- [ ] **Stutter in the first 10 s of a new game** *(earmarked; performance work is on hold)*.
      Measured 2026-12-24 at `dc55c789d` on a Windows PC, two new games from the menu, 90 s each:
      worst frame about 150 ms on entering the game, 60-80 ms in the first 10 s, then mostly
      13-28 ms. Not known: how much of it is the garbage collector and how much is spawning,
      shader or texture work. Start with `HitchRecorder`, whose `gc step` mark tells them apart.
      What is known of the collector (`Application:onPostRender`, `script/States/Application.lua`):
      - "GC is behind the allocation rate" is logged once per new game, behind the loading screen,
        while the star system is built (heap peaks at 56-62 MB, 1.5-2.2x its margin, stepping
        24-35 ms a frame). It catches up before play (28-29 MB) and does not come back.
      - In play the heap stays at 26-46 MB, with 1-2 whole collection cycles a second, so the
        game allocates steadily; the hot paths listed below are the likely sources. No sign of a
        leak, but 90 s is too short to rule out a slow one.
      - Things to try: a full collect behind the loading screen just before it lifts, and fewer
        allocations while the system is built.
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
- [ ] **LuaJIT hot paths:** hoist per-frame `require(...)` calls and migrate `WeaponCombatSystem`
      / `CameraSystem` off `Registry:iterEntities` coroutines to `view`;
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
- [ ] **Fewer `unwrap()`s and panics** in `phx`, worst first: `engine/lib/phx/src/physics/`
      (replace raw `NonNull` pointers with arena indices), `engine/lib/phx/src/render/`, and
      the panic hook in `engine/lib/phx/src/engine/engine.rs` (`process::exit(1)` skips log
      flush). Return `Result`s; `engine/lib/phx/src/render/mesh.rs` asks for an error enum.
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
- [ ] **Intersection & math bugs:** `box_cast`/`sphere_cast` use `f32`, `ShapeCache::evict_all` misses
      scaled caches; `Quat::angle_between` (`NaN` acos) & `to_euler`/`from_euler` order mismatch;
      `Box3::intersects_ray` `inf * 0.0 = NaN`; `Rng::get_int` endpoint bias; `Profiler::sort_by`
      non-transitive comparator; `File::close` doesn't close FD and `write_str` ignores partial writes
      (`engine/lib/phx/src/system/file.rs`).
- [ ] **EventBus:** clean up `frame_stage_requests`/`current_message_request` on Lua error.
- [ ] **Unimplemented window and touch events** in `engine/lib/phx/src/engine/main_loop.rs`
      (`ScaleFactorChanged` doesn't notify renderer, `Resized` `try_resize` can drop final resize).
- [ ] **Window position:** `Automatic` and `Centered` do not work (`engine/lib/phx/src/window/mod.rs`).
- [ ] **Input:** only one device per type except gamepads (`engine/lib/phx/src/input/mod.rs`).
- [ ] **Lua error handler** does not print locals (`script/Core/Util/ErrorHandler.lua`); `Core.Call`
      vararg formatting bug (`script/Init.lua`).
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
- [ ] Procedural shaders built on `fract(sin(x) * 4137)` (planet ring, nebulae)
      change with the compiler's `sin`; replace with an integer hash.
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
      validate copy/readback bounds (`engine/lib/phx/src/render/thread/command_executor_wgpu/tex.rs`,
      `engine/lib/phx/src/render/thread/command_executor_wgpu/readback.rs`); guard `VertexRing`
      1 MiB overflow (`engine/lib/phx/src/render/gpu/uniform_ring.rs`); guard comment/array edge
      cases in GLSL adapter (`engine/lib/phx/src/render/thread/command_executor_wgpu/shader.rs`);
      prune `HmGui::data` and `HmGui::scaled_fonts` (`engine/lib/phx/src/ui/hmgui/gui.rs`); gate
      `Renderer::swap_buffers` unsafe FFI bypass (`engine/lib/phx/src/render/thread/renderer_ffi.rs`).
- [ ] UI font caching (`script/Render/Cache.lua`).

### Planet generator

One modular generator bakes every planet and moon (`script/Shared/Rendering/PlanetRecipes.lua`,
`res/shader/include/planetgen/`). Budgets at 1080p with a planet filling the screen: under 1 ms of
GPU on a GTX 1660 class card at High, 60 fps on an integrated GPU at Low, and no frame with over
4 ms of baking. Check them from `CAPTURE gpu_ms`.

- [ ] Bake a low-resolution cube first and swap in the full one.
- [ ] Clouds swirl oddly and land looks flat on some planets; judge it on a real GPU.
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

- [ ] **Multi-system load:** avoid building system 1 before jumping when loading a save in another
      system (`Meridian:loadGame` in `script/States/App/Meridian/SaveAndLifecycle.lua`).
- [ ] **Scene teardown & gate sync:** tear down `reputationListening` closures
      (`script/States/App/Meridian/SaveAndLifecycle.lua`); sync jump gate positions with orbiting
      planets/rings (`script/Modules/Navigation/Managers/JumpGateGenerator.lua`,
      `script/Modules/CelestialObjects/Systems/OrbitalSystem.lua`).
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
