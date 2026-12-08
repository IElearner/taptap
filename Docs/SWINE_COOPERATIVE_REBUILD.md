# Swine routes and feeding clearance

The original pig routes intersected timber fences. The first joint reservation routes separated the pigs, but an actual Mac capture exposed a new intersection at the original worker station. The current routes reserve that station's full feeding loop and move the displayed feeding pig 0.25 m along the original trough. The original pig and worker models, worker pose, feeding events, and authority remain in use.

The room resource embeds eight Lua modules in dependency order. The route factory reads the adopted graph and joint reservation policy. The contact wrapper applies the sideways movement to the near and far display roots over the raise and lower phases. The original contact adapter still owns the feeding event queue and poses.

```sh
python3 Tools/prepare_production_object_assets.py --stage
python3 Tools/delivery_swine_contract_smoke.py
```

The manifest pins the original pig, worker, rig, animation, and building geometry together with the maintained generator and the two output tables. The final policy has 77 closed five-pig arrangements and 385 reachable feeding goals. The old Mac frame and intermediate CPU counterexamples remain in the validation reports.

```sh
../Toolchain/numeric-oracle/bin/python Tools/prepare_swine_cooperative.py
../Toolchain/numeric-oracle/bin/python Tools/prepare_swine_cooperative.py --prepare --output .local-fixtures/swine-cooperative-rebuild
```

The first command checks the hashes. The second runs eight producers in an isolated directory using numpy 2.0.2 and scipy 1.13.1. A fresh run reproduced both adopted tables byte for byte. It stages no Unity assets. The generated housing component 322 is the original floor slab. The recorded original gait can put a foot about 16 mm below that slab's top, so the report measures it separately from wood contacts.

The formal CPU regression covers 12,000 display frames across four original ages. It checks source state, size, event accounting, near and far selection, pause, and removal. The geometry audit uses the resulting root transforms and covers the original worker's feeding loop and all timber obstacles. Six samples from the actual gameplay replay clear the prior worker intersections. An older, real Mac capture revealed the problem and is retained as evidence. See [candidate and limits](validation/gameplay-swine-worker-contact-candidate.json).
