// SPDX-License-Identifier: AGPL-3.0-only
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class UrhoImportedModel : MonoBehaviour
    {
        public string SourceSha256;
        public string ConverterVersion = "umd2-unity-1";
        public bool TextureVFlipped;
        public Transform[] Bones;
        public float[] SourceLodDistances;
        public Renderer[] SourceLodRenderers;
    }
}
