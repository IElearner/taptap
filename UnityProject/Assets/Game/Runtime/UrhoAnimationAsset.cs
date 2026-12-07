// SPDX-License-Identifier: AGPL-3.0-only
using System;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    [Serializable] public sealed class UrhoAnimationKeys
    {
        public string BoneName;
        public int Channels;
        public int Columns;
        public float[] Keys;
    }
    public sealed class UrhoAnimationAsset : ScriptableObject
    {
        public string SourceSha256;
        public string OriginalName;
        public float Duration;
        public UrhoAnimationKeys[] Tracks;
    }
}
