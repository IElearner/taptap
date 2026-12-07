# Adopted engine built-in resource

`Urho3D-1.7.1/Models/Box.mdl` contains the **actual bytes extracted from the installed official UrhoX runtime**, not a newly generated cube. Its archive name identifies the independently verified MIT provenance: the installed resource is byte-identical to official Urho3D tags 1.7.1 and 1.7. Urho3D 1.6 differs and is not adopted. `provenance.json` records source URLs, resource and package SHA256, runtime build version/commit and the comparison results.

Only this one 1436-byte resource and its applicable upstream MIT license are included. The UrhoX executable, SDK, packages and other SDK resources are not copied into the project. This is an engine primitive dependency, not editable authoring coverage for the game's models or animation.

The original file remains UMDL and unchanged. `python3 Tools/delivery_engine_builtin.py --check` checks its pinned SHA and license, then converts only the vertex declaration to the supported UMD2 descriptor layout in `.local-fixtures/engine-builtins/Models/Box.mdl`. Every original vertex, index and geometry-tail byte stays identical; no model coordinates, normals, UVs, tangents or triangles are generated. `prepare_production_object_assets.py --stage` explicitly imports this verified generated input alongside the frozen original game resources, with separate source and converted hashes.

To repeat the optional installed-package verification without starting the old engine:

```sh
../Toolchain/bin/node Tools/delivery_engine_pak_extract.mjs \
  "$HOME/.taptap-maker/runtime/<installed-runtime>/Autoload/Data.pak" \
  .local-evidence/Box-from-installed-runtime.mdl
```

The extractor requires Node with `node:zlib.zstdDecompressSync` (the current pinned local Node 22.23.5 supports it). It reads the package index, dictionary and selected compressed blocks, validates package boundaries and the selected resource's SDBM checksum and adopted SHA256. It does not read account configuration, start an engine, or contact a remote service. Normal daily preparation uses this archive and does not depend on the SDK installation.
