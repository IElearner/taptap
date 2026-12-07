// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Text;

namespace MerchantKnights.Core
{
    // Lua tables have stable numeric/string keys; an empty table is not a JSON object or array.
    public sealed class LuaTable : Dictionary<object, object>
    {
        public LuaTable() { }
        public LuaTable(int capacity) : base(capacity) { }
        public object Get(string key) => TryGetValue(key, out var value) ? value : null;
        public LuaTable Table(string key) => Get(key) as LuaTable
            ?? throw new FormatException("Missing table: " + key);
        public long Integer(string key) => Get(key) is long value ? value
            : throw new FormatException("Missing integer: " + key);

        internal static object NormalizeKey(object key)
        {
            if (key is string || key is long) return key;
            if (key is double d && !double.IsNaN(d) && !double.IsInfinity(d)
                && d % 1 == 0 && d >= -9223372036854775808d && d < 9223372036854775808d)
                return (long)d;
            throw new FormatException("A Lua save key must be a string or an integral number.");
        }

        internal static int CompareKeys(object left, object right)
        {
            if (left is long a) return right is long b ? a.CompareTo(b) : -1;
            if (right is long) return 1;
            // Lua's default C locale compares UTF-8 bytes, including supplementary characters.
            byte[] x = Encoding.UTF8.GetBytes((string)left), y = Encoding.UTF8.GetBytes((string)right);
            for (var i = 0; i < Math.Min(x.Length, y.Length); i++)
                if (x[i] != y[i]) return x[i].CompareTo(y[i]);
            return x.Length.CompareTo(y.Length);
        }
    }
}
