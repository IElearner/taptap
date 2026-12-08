// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class TownAssetStore
    {
        private readonly Dictionary<string,UnityEngine.Object> loaded=new Dictionary<string,UnityEngine.Object>();
        private readonly Dictionary<string,ResourceRequest> pending=new Dictionary<string,ResourceRequest>();
        public T Get<T>(string path)where T:UnityEngine.Object=>loaded.TryGetValue(path,out var asset)?asset as T:null;
        public T Load<T>(string path)where T:UnityEngine.Object
        {
            if(Get<T>(path))return Get<T>(path);
            var asset=Resources.Load<T>(path);
            if(!asset)throw new InvalidOperationException("Adopted resource failed to load: "+path);
            loaded.Add(path,asset);return asset;
        }
        public IEnumerator LoadAsync<T>(string path)where T:UnityEngine.Object
        {
            if(Get<T>(path))yield break;
            if(!pending.TryGetValue(path,out var request)){request=Resources.LoadAsync<T>(path);pending.Add(path,request);}
            try
            {
                yield return request;
                if(!request.asset)throw new InvalidOperationException("Adopted resource failed to load: "+path);
                if(!loaded.ContainsKey(path))loaded.Add(path,request.asset);
            }
            finally
            {
                if(request.isDone&&pending.TryGetValue(path,out var current)&&current==request)pending.Remove(path);
            }
        }
    }
}
