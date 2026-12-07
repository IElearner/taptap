# Original near actor readiness

This adapter calls the frozen `SkinnedActors.ReadyPose` directly. It does not select clips or reconstruct their resource requirements. The existing DistantActors recorder exposes the same original `ViewResources.Request/Pump` state so the near and far renderers share one queue, one two-job pump budget and one completion map.

## Integration

1. Load `LegacyActorReadiness.lua` and `LegacyActorReadinessData` after the shared SDK and far recorder. Configure far with `{readyResources={}}` for genuine external loading, then `near.Configure(SDK, data, {stream=far})`.
2. Each frame call `far.Begin(s)` **once**, then `near.Begin(s)`. The original Pump runs only in far.Begin. Pump receives the original `s.cameraMoving` flag; the source itself starts zero new jobs while moving.
3. For the original Quality-selected near candidate call `near.Probe(id, definition, pose)`. It returns the actual original ReadyPose boolean and a trace row. Optional `near.WarmDiningBridge(d,seat)` calls the source helper unchanged.
4. Keep the displayed far body, sockets, props and dining ownership until Probe returns true. For an already displayed near actor, keep its previous complete animation/object graph while false; do not run new pose/attachment/ObjectMotion processing on it. Do not call far.Actor(...,false) until a complete near replacement is ready.
5. Export `frame.actorReadiness=near.Frame()`. It contains `actors[stringId]={ready,required[],optional[]}`, `requests[{kind,path,key}]`, and original queue statistics. Required/optional traces intercept and delegate the **original Request** calls with their source priorities; optional warm resources do not gate the original boolean.
6. C# resolves each actual request and yields `TownAssetStore.LoadAsync<T>` for its real asset. Only after completion return `near.ResourcesReady({keys...})` (equivalent to far.ResourcesReady). These keys may be combined with the far request list; deduplicate by key. Do not mark a request ready at coroutine creation or after only part of its dependencies.

Resolvers: Model → Town.catalog actors/alternate models, ProductionObjects model index, or DistantActors static frame index; Animation → Town.catalog.Animation / original UrhoAnimationAsset; Material → Town/ProductionObjects/DistantActors material indices. A Unity material completion includes its serialized texture dependencies. The adapter suppresses duplicate bare-path Texture2D requests only after that actual material completion.

The source Pump has a synchronous material branch. Before C# completion this branch receives nil and follows its original failed-request/retry path; the exported pending material request remains available to C#. After completion the source GetResource succeeds and the original Request can claim it. No placeholder material or fabricated texture-ready state is used. Models and animations retain the original async callback path.

## Preparation and evidence

`python3 Tools/prepare_actor_readiness_assets.py` verifies current selected Town inputs against both town-assets and the frozen transfer manifest. It produces private metadata for 1098 models, 184 materials and 2103 animations (3385 files). It never starts an engine. `--stage` explicitly copies only the readiness data/recording plus updated shared SDK and far recorder Resources; wait for the coordinated Assets window before using it.

```sh
python3 Tools/prepare_actor_readiness_assets.py
../Toolchain/bin/lua Tools/check_actor_readiness_recording.lua
../Toolchain/bin/lua Tools/check_actor_readiness_live.lua
```

`delivery-actor-readiness.json` covers blocked animation, blocked real Unity material completion, far body/socket/cargo retention, near handover only after true completion and source optional prefetches remaining pending without blocking the current pose. The CLI does not claim Unity loading or rendering verification.

An Editor UnityTest exercising actual TownAssetStore.LoadAsync and completion-key return is staged at `.local-evidence/actor-readiness-staging/Tests/Editor/ActorReadinessRecordingTests.cs`; it is not yet installed or run. Actual Assets remain unchanged during root integration.
