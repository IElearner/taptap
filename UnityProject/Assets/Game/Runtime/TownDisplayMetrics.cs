// SPDX-License-Identifier: AGPL-3.0-only
using UnityEngine;

namespace MerchantKnights.Runtime
{
    internal static class TownDisplayMetrics
    {
#if UNITY_WEBGL && !UNITY_EDITOR
        [System.Runtime.InteropServices.DllImport("__Internal")]private static extern double mk_town_pixel_ratio();
#endif
#if UNITY_IOS && !UNITY_EDITOR
        [System.Runtime.InteropServices.DllImport("__Internal")]private static extern double mk_town_ios_pixel_ratio();
#endif
        public static float PixelRatio(float fallback=1)
        {
#if UNITY_WEBGL && !UNITY_EDITOR
            return Mathf.Max(.5f,(float)mk_town_pixel_ratio());
#elif UNITY_IOS && !UNITY_EDITOR
            return Mathf.Max(.5f,(float)mk_town_ios_pixel_ratio());
#elif UNITY_ANDROID && !UNITY_EDITOR
            using(var player=new AndroidJavaClass("com.unity3d.player.UnityPlayer"))
            using(var activity=player.GetStatic<AndroidJavaObject>("currentActivity"))
            using(var resources=activity.Call<AndroidJavaObject>("getResources"))
            using(var metrics=resources.Call<AndroidJavaObject>("getDisplayMetrics"))return Mathf.Max(.5f,metrics.Get<float>("density"));
#else
            return Mathf.Max(.5f,fallback);
#endif
        }
    }
}
