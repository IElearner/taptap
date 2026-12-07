// SPDX-License-Identifier: AGPL-3.0-only
// Behavioral port of platform/Codec.lua from the frozen v1.2.29 baseline.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace MerchantKnights.Core
{
    public sealed class SaveEnvelope
    {
        public object Data { get; }
        public long Generation { get; }
        public SaveEnvelope(object data, long generation) { Data = data; Generation = generation; }
    }

    public static class ExactSaveCodec
    {
        public const string Schema = "kam-lua-exact-2";
        public const string LegacySchema = "kam-lua-exact-1";
        // Current formal 300-person worlds exceed the original 64 MiB gate.
        // Keep the exact schema/data and a bounded payload, without dropping history.
        public const int MaxPayloadBytes = 256 * 1024 * 1024;
        private static readonly CultureInfo Invariant = CultureInfo.InvariantCulture;

        public static SaveEnvelope Decode(string payload)
        {
            if (payload == null || Encoding.UTF8.GetByteCount(payload) > MaxPayloadBytes)
                throw new FormatException("Invalid save size.");
            using var input = new StringReader(payload);
            using var reader = new JsonTextReader(input) { DateParseHandling = DateParseHandling.None, MaxDepth = 256 };
            var root = JToken.ReadFrom(reader, new JsonLoadSettings { DuplicatePropertyNameHandling = DuplicatePropertyNameHandling.Error }) as JObject
                ?? throw new FormatException("Invalid save envelope.");
            if (reader.Read()) throw new FormatException("Trailing save content.");
            string schema = root.Value<string>("schema");
            if (schema != Schema && schema != LegacySchema) throw new FormatException("Incompatible save format.");
            var gen = root["generation"];
            if (gen == null || (gen.Type != JTokenType.Integer && gen.Type != JTokenType.Float))
                throw new FormatException("Invalid save generation.");
            double numericGeneration = gen.Value<double>();
            if (numericGeneration < 1 || numericGeneration % 1 != 0 || numericGeneration >= 9223372036854775808d)
                throw new FormatException("Invalid save generation.");
            long generation = gen.Type == JTokenType.Integer ? gen.Value<long>() : (long)numericGeneration;
            var data = root["data"] ?? throw new FormatException("Missing save data.");
            return new SaveEnvelope(Unpack(data, schema == Schema, 0), generation);
        }

        public static string Encode(object data, long generation = 1, bool legacy = false)
        {
            if (generation < 1) throw new ArgumentOutOfRangeException(nameof(generation));
            var root = new JObject {
                ["schema"] = legacy ? LegacySchema : Schema,
                ["generation"] = generation,
                ["data"] = Pack(data, !legacy, new HashSet<LuaTable>(), 0)
            };
            return root.ToString(Formatting.None);
        }

        private static void CheckDepth(int depth)
        {
            if (depth >= 100) throw new FormatException("Save nesting too deep.");
        }

        private static object Unpack(JToken value, bool compact, int depth)
        {
            CheckDepth(depth);
            if (value.Type == JTokenType.Null) return null;
            if (value.Type == JTokenType.Boolean) return value.Value<bool>();
            if (value.Type == JTokenType.String)
            {
                string text = value.Value<string>();
                if (!compact) return text;
                if (text.StartsWith("s", StringComparison.Ordinal)) return text.Substring(1);
                return ParseNumber(text);
            }
            if (compact)
            {
                if (!(value is JArray rows) || rows.Count % 2 != 1 || rows[0].Type != JTokenType.String || (string)rows[0] != "t")
                    throw new FormatException("Invalid compact Lua table.");
                var table = new LuaTable();
                for (int i = 1; i < rows.Count; i += 2)
                    Insert(table, Unpack(rows[i], true, depth + 1), Unpack(rows[i + 1], true, depth + 1));
                return table;
            }
            if (!(value is JObject tagged)) throw new FormatException("Invalid legacy value.");
            if ((string)tagged["t"] == "n" && tagged["v"]?.Type == JTokenType.String)
                return ParseNumber((string)tagged["v"]);
            if ((string)tagged["t"] != "t")
                throw new FormatException("Invalid legacy Lua table.");
            // cjson encodes an empty Lua table as {}, including the legacy row list.
            if (tagged["v"] is JObject empty && empty.Count == 0) return new LuaTable();
            if (!(tagged["v"] is JArray entries)) throw new FormatException("Invalid legacy row list.");
            var result = new LuaTable();
            foreach (var row in entries)
            {
                if (!(row is JObject pair) || pair["k"] == null || pair["v"] == null || pair["v"].Type == JTokenType.Null)
                    throw new FormatException("Invalid legacy table entry.");
                Insert(result, Unpack(pair["k"], false, depth + 1), Unpack(pair["v"], false, depth + 1));
            }
            return result;
        }

        private static void Insert(LuaTable table, object key, object value)
        {
            key = LuaTable.NormalizeKey(key);
            if (table.ContainsKey(key)) throw new FormatException("Duplicate Lua table key.");
            // Lua assignment of nil removes a key.
            if (value != null) table.Add(key, value);
        }

        private static object ParseNumber(string text)
        {
            if (string.IsNullOrEmpty(text)) throw new FormatException("Missing numeric tag.");
            if (text[0] == 'i' && long.TryParse(text.Substring(1), NumberStyles.Integer, Invariant, out long integer)) return integer;
            if (text[0] != 'f' || text.Length != 17) throw new FormatException("Invalid numeric tag.");
            ulong bits = 0;
            for (int i = 1; i < text.Length; i++)
            {
                char c = text[i];
                int nibble = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
                if (nibble < 0) throw new FormatException("Invalid double bits.");
                bits = (bits << 4) | (uint)nibble;
            }
            double number = BitConverter.Int64BitsToDouble(unchecked((long)bits));
            if (double.IsNaN(number) || double.IsInfinity(number)) throw new FormatException("Nonfinite save value.");
            return number;
        }

        private static string NumberTag(object value)
        {
            if (value is long integer) return "i" + integer.ToString(Invariant);
            if (value is double number && !double.IsNaN(number) && !double.IsInfinity(number))
                return "f" + unchecked((ulong)BitConverter.DoubleToInt64Bits(number)).ToString("x16", Invariant);
            throw new FormatException("Numbers must be Int64 or finite Double.");
        }

        private static JToken Pack(object value, bool compact, HashSet<LuaTable> seen, int depth)
        {
            CheckDepth(depth);
            if (value == null) return JValue.CreateNull();
            if (value is bool boolean) return new JValue(boolean);
            if (value is string text) return new JValue(compact ? "s" + text : text);
            if (value is long || value is double)
            {
                string tag = NumberTag(value);
                return compact ? (JToken)new JValue(tag) : new JObject { ["t"] = "n", ["v"] = tag };
            }
            if (!(value is LuaTable table)) throw new FormatException("Unsupported save value.");
            if (!seen.Add(table)) throw new FormatException("Cyclic game state.");
            var rows = new JArray();
            if (compact) rows.Add("t");
            var keys = new List<object>(table.Keys);
            foreach (object key in keys)
                if (!Equals(key, LuaTable.NormalizeKey(key))) throw new FormatException("Noncanonical numeric key.");
            keys.Sort(LuaTable.CompareKeys);
            foreach (object key in keys)
            {
                if (table[key] == null) continue;
                JToken k = Pack(key, compact, seen, depth + 1), v = Pack(table[key], compact, seen, depth + 1);
                if (compact) { rows.Add(k); rows.Add(v); }
                else rows.Add(new JObject { ["k"] = k, ["v"] = v });
            }
            seen.Remove(table);
            return compact ? (JToken)rows : new JObject { ["t"] = "t", ["v"] = rows };
        }

        public static bool Exact(object left, object right)
        {
            if (left == null || right == null) return left == right;
            if (left.GetType() != right.GetType()) return false;
            if (left is double a) return BitConverter.DoubleToInt64Bits(a) == BitConverter.DoubleToInt64Bits((double)right);
            if (!(left is LuaTable x)) return left.Equals(right);
            var y = (LuaTable)right;
            if (x.Count != y.Count) return false;
            foreach (var pair in x)
                if (!y.TryGetValue(pair.Key, out var other) || !Exact(pair.Value, other)) return false;
            return true;
        }
    }
}
