// SPDX-License-Identifier: AGPL-3.0-only
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class UrhoPrefabProvenance : MonoBehaviour
    {
        public string LegacyPath, SourceSha256;
        public string ConverterVersion = "urho-prefab-unity-1";
    }
}
