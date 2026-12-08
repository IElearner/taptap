# Swine cooperative display candidate

This package is a user-authorized improvement of confirmed original pig/fence and pig/body intersections. It is not frozen original navigation and does not alter Pens.Tick, source animals, cargo, consumption, age, dimensions or assets. Actual Player/GPU acceptance remains pending.

`swine_navigation.lua` is a small wrapper: factory(Base,Coop). `swine_navigation_base.lua` preserves the complete previous navigation implementation and its public Pose/Route/Nearest/State-related API. The original conservative graph is preserved separately as `swine_navigation_original_data.lua` for regeneration. Runtime Base reads the adopted refined `swine_navigation_data.lua`; the factory shares these graph IDs and adds joint parking/reservation routing from `swine_cooperative_data.lua`. The unchanged `swine_contact.lua` continues to own feeding-event queue and contact phases.

`swine_room_bundle.py` embeds all six runtime Lua modules in dependency order before room_recording. There are no new Unity models, textures, catalogs, native ABI, shaders or standalone Resources. The ordinary production-object preparation command regenerates LegacyRooms:

```sh
python3 Tools/prepare_production_object_assets.py --stage
python3 Tools/delivery_swine_contract_smoke.py
```

The manifest pins all original pig/Structure/prefab/active/far geometry, every adopted module, ten producer-source files, the preserved original graph and the component322 classification. The graph and cooperative data hashes are respectively `5475cb1c3755c2263c02a3b322ea67be60bab6c9761098d7fe1c516dd01dd07e` and `70ab685cc488ac4139267af627288bfdf03fb8833a2d38f30f9f0f2dd8093276`. Any byte mismatch fails preparation; no old graph silently substitutes for the candidate.

For explicit CPU regeneration, the project numeric environment is numpy2.0.2/scipy1.13.1. Default invocation only validates and describes the pipeline. `--prepare` runs the reviewed producers in a temporary isolated Game layout, with fresh derived geometry caches and a newly compiled local GJK helper, using only the whitelisted original source geometry and preserved baseline graph. Adopted Tools and Assets are never overwritten. It can take minutes and was **not** rerun during packaging. Final output SHA equality is mandatory; a differing result is preserved for review and fails instead of being promoted.

```sh
../Toolchain/numeric-oracle/bin/python Tools/prepare_swine_cooperative.py
../Toolchain/numeric-oracle/bin/python Tools/prepare_swine_cooperative.py --prepare --output .local-fixtures/swine-cooperative-rebuild
```

The pipeline is curved baseline edges, Body/Head convex motion envelopes, six-part/static convex refinements, bounded local graph refinement, then joint parking/owner policy. It copies no existing Imported, Resources, Library, cached hulls or generated graph into the isolated work area. Original assets remain read-only inputs. The maintained baseline graph is an explicit derivation input, not a hidden private fixture.

Support component322 is the original horizontal .05m floor slab, with44 source triangles/12 horizontal top triangles. The independently recorded original gait can put a foot16.2168mm below this source top. This existing support contact is classified separately; the floor geometry and pig scale/height/curve remain unchanged. This is not a blanket exclusion of low wood: all other relevant low wooden components remain obstacles. No14mm floor separation is claimed.

The existing45-command preparation list retains its count; source hashes change, and its existing check_swine_contact step now observes1000 source ticks/3000 projection frames per age plus1000 fractional-age ticks. No source-state, identity, size, event-conservation, removal or pause assertion was relaxed. Packaging performed that12000-frame formal CPU check and13 negative contract checks. The former150-tick fractional observation failure remains archived. The authority scope of this particular formal check is isolated original Pens plus immutable actor/cargo sentinels, not a full live NativeSession.

Separate gameplay evidence reports290 legal reservation configurations/1450 reachable owner targets, recorded12000-frame Body/Head separation with6mm expansion per pig, and eight selected actual six-part triangle probes. Those probes do not establish every interframe six-part or leg/leg separation. Feeding clearance, delayed events over an already-empty source trough, continuous fractional feeding fallback, worker clearance and actual GPU appearance retain their documented boundaries. Original source contact code is unchanged. See delivery-swine-cooperative-adoption.json and the gameplay-swine-local reports; none marks the whole migration or pigs as GPU accepted.
