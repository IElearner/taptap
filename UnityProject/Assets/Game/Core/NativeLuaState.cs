// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Runtime.InteropServices;
using System.Text;

namespace MerchantKnights.Core
{
    // Main-thread owned. No finalizer calls into an interpreter from the GC thread.
    public sealed class NativeLuaState : IDisposable
    {
#if UNITY_WEBGL && !UNITY_EDITOR
        private const string Library = "__Internal";
#else
        private const string Library = "mk_lua54";
#endif
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
        private static extern IntPtr mk_lua_create();
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
        private static extern void mk_lua_close(IntPtr state);
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
        private static extern int mk_lua_eval(IntPtr state, byte[] source, UIntPtr length, out IntPtr output, out UIntPtr outputLength);
        private IntPtr state;

        public NativeLuaState()
        {
            state = mk_lua_create();
            if (state == IntPtr.Zero) throw new InvalidOperationException("Unable to allocate Lua state.");
        }

        public string Execute(string source)
            => Encoding.UTF8.GetString(ExecuteBytes(source));

        public byte[] ExecuteBytes(string source)
        {
            if (state == IntPtr.Zero) throw new ObjectDisposedException(nameof(NativeLuaState));
            byte[] bytes = Encoding.UTF8.GetBytes(source);
            int status = mk_lua_eval(state, bytes, (UIntPtr)(uint)bytes.Length, out IntPtr output, out UIntPtr length);
            ulong count = length.ToUInt64();
            if (count > int.MaxValue) throw new InvalidOperationException("Lua output exceeds managed string limit.");
            byte[] result = new byte[(int)count];
            if (result.Length > 0) Marshal.Copy(output, result, 0, result.Length);
            if (status != 0) throw new InvalidOperationException("Original Lua authority: " + Encoding.UTF8.GetString(result));
            return result;
        }

        public void Dispose()
        {
            if (state == IntPtr.Zero) return;
            mk_lua_close(state); state = IntPtr.Zero;
        }
    }
}
