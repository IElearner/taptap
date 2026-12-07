// SPDX-License-Identifier: AGPL-3.0-only
using System;
using UnityEngine;
namespace MerchantKnights.Runtime
{
    public sealed class TownDepositCatalog:ScriptableObject
    {
        public TownResource[] Models,Materials;
        public string SourceManifestSha256;
        public string Model(string path)
        {
            foreach(var row in Models)if(row.LegacyPath==path)return row.Resource;
            throw new InvalidOperationException("Missing original geological/roadwork model: "+path);
        }
        public string Material(string path)
        {
            foreach(var row in Materials)if(row.LegacyPath==path)return row.Resource;
            throw new InvalidOperationException("Missing original geological/roadwork material: "+path);
        }
    }
}
