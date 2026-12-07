// SPDX-License-Identifier: AGPL-3.0-only
// Internal compatibility scene; never a replacement for the migrated game's frontend.
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class AuthorityProbe : MonoBehaviour
    {
        [Serializable] private sealed class Expected { public string sha256; }
#if UNITY_WEBGL && !UNITY_EDITOR
        [DllImport("__Internal")] private static extern void MK_ReportProbe(string payload);
#endif
        private string result = "Checking original rule backend…";
        private void Start()
        {
            try
            {
                var source = Resources.Load<TextAsset>("LegacyAuthority.lua");
                var expected = JsonUtility.FromJson<Expected>(Resources.Load<TextAsset>("AuthorityProbeExpected").text);
                using var authority = new LuaAuthority(source.text, true);
                authority.NewGame("peace", "normal", 17);
                authority.Step(100); authority.Check();
                string snapshot = authority.Snapshot();
                using var hash = SHA256.Create();
                string sha = BitConverter.ToString(hash.ComputeHash(Encoding.UTF8.GetBytes(snapshot))).Replace("-", "").ToLowerInvariant();
                bool passed = sha == expected.sha256;
                result = (passed ? "PASS" : "FAIL") + " | original NativeSession Lua 5.4.8 | seed 17 | 100 real simulation ticks | SHA256 " + sha;
                if (!passed) Debug.LogError(result); else Debug.Log(result);
            }
            catch (Exception error) { result = "FAIL | " + error; Debug.LogException(error); }
#if UNITY_WEBGL && !UNITY_EDITOR
            MK_ReportProbe(result);
#else
            File.WriteAllText(Path.Combine(Application.persistentDataPath, "authority-probe.txt"), result);
            if (Application.isBatchMode) Application.Quit(result.StartsWith("PASS", StringComparison.Ordinal) ? 0 : 1);
#endif
        }
        private void OnGUI() => GUI.Label(new Rect(20, 20, Screen.width - 40, Screen.height - 40), result);
    }
}
