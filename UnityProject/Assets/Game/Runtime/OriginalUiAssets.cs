// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class OriginalUiAssets
    {
        private readonly Dictionary<string,string> paths=new Dictionary<string,string>();
        private readonly Dictionary<string,Texture2D> textures=new Dictionary<string,Texture2D>();
        public readonly Font Font;
        public OriginalUiAssets()
        {
            var source=Resources.Load<TextAsset>("OriginalUI/catalog");if(!source)throw new InvalidOperationException("Prepare the original UI assets first.");
            foreach(var row in JObject.Parse(source.text)["files"])paths.Add((string)row["legacyPath"],(string)row["resource"]);
            Font=Resources.Load<Font>(paths["Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf"]);if(!Font)throw new InvalidOperationException("Original licensed Chinese font failed to load.");
        }
        public Texture2D Texture(string path)
        {
            if(path==null)return null;if(textures.TryGetValue(path,out var cached))return cached;
            if(!paths.TryGetValue(path,out var resource))throw new InvalidOperationException("Unregistered original UI image: "+path);
            var texture=Resources.Load<Texture2D>(resource);if(!texture)throw new InvalidOperationException("Missing original UI image: "+path);
            textures.Add(path,texture);return texture;
        }
    }
}
