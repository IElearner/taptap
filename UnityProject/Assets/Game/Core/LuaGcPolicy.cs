// SPDX-License-Identifier: AGPL-3.0-only
// Explicit collector selection; the production fallback remains incremental. No frozen rules, scheduling or resource budgets are changed.
using System;
namespace MerchantKnights.Core
{
    public enum LuaGcMode { Incremental, Generational }
    public static class LuaGcPolicy
    {
        public static string Command(LuaGcMode mode)
        {
            switch (mode)
            {
                case LuaGcMode.Incremental: return "collectgarbage('incremental',200,100,13);return ''";
                case LuaGcMode.Generational: return "collectgarbage('generational',20,100);return ''";
                default: throw new ArgumentOutOfRangeException(nameof(mode));
            }
        }
        // Caller selects an explicit fallback; an absent flag never silently
        // opts into a candidate collector mode.
        public static LuaGcMode FromCommandLine(string[] args, LuaGcMode fallback)
        {
            Command(fallback);
            const string prefix = "--town-lua-gc=";
            LuaGcMode result = fallback;
            bool found = false;
            foreach (string arg in args ?? Array.Empty<string>())
            {
                if (arg == null || !arg.StartsWith(prefix, StringComparison.Ordinal)) continue;
                if (found) throw new ArgumentException("Duplicate --town-lua-gc option.");
                found = true;
                string value = arg.Substring(prefix.Length);
                if (value == "incremental") result = LuaGcMode.Incremental;
                else if (value == "generational") result = LuaGcMode.Generational;
                else throw new ArgumentException("--town-lua-gc requires incremental or generational.");
            }
            return result;
        }
    }
}
