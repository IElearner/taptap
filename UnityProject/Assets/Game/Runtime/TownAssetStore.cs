// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class TownAssetStore
    {
        private const double AsyncWaitLimitSeconds=60;
        private readonly Dictionary<string,UnityEngine.Object> loaded=new Dictionary<string,UnityEngine.Object>();
        private readonly Dictionary<string,ResourceRequest> pending=new Dictionary<string,ResourceRequest>();
        private readonly Func<double> realtime;
        public TownAssetStore():this(()=>Time.realtimeSinceStartupAsDouble){}
        internal TownAssetStore(Func<double> realtime){this.realtime=realtime;}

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
                double deadline=realtime()+AsyncWaitLimitSeconds;
                while(!request.isDone)
                {
                    if(Get<T>(path))yield break;
                    if(realtime()>=deadline)throw new TimeoutException("Adopted resource did not finish loading: "+path);
                    yield return null;
                }
                if(Get<T>(path))yield break;
                if(!request.asset)throw new InvalidOperationException("Adopted resource failed to load: "+path);
                loaded.Add(path,request.asset);
            }
            finally
            {
                // Unity doesn't cancel ResourceRequest. A later waiter can join
                // the same load even after an earlier waiter reached its deadline.
                if(request.isDone&&pending.TryGetValue(path,out var current)&&current==request)pending.Remove(path);
            }
        }
    }
}
