// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Globalization;

namespace MerchantKnights.Core
{
    // Staged rule preservation backend. Presentation and persistence stay in C#.
    public sealed class LuaAuthority : IDisposable
    {
        private readonly NativeLuaState vm;
        private readonly bool nativeSession;
        private bool presentationEnabled;
        public LuaAuthority(string verifiedSourceBundle, bool nativeSession = false)
        {
            this.nativeSession = nativeSession;
            vm = new NativeLuaState();
            try { vm.Execute(verifiedSourceBundle); }
            catch { vm.Dispose(); throw; }
        }

        private static string Quote(string value)
        {
            string separator = "=";
            while (value.Contains("]" + separator + "]")) separator += "=";
            return "[" + separator + "[" + value + "]" + separator + "]";
        }

        public void NewGame(string mode, string difficulty, long seed)
        {
            if (nativeSession) vm.Execute("if __mk_session then require('scheme1.NativeSession').Close(__mk_session) end;return ''");
            string options = "{mode=" + Quote(mode) + ",difficulty=" + Quote(difficulty) + ",seed=" + seed.ToString(CultureInfo.InvariantCulture) + "}";
            vm.Execute(nativeSession
                ? "__mk_session=require('scheme1.NativeSession').New(" + options + ");__mk_world=__mk_session.authority;return ''"
                : "__mk_world=require('sim.Game').New(" + options + ");return ''");
            if (presentationEnabled) vm.Execute("__mk_presentation.Attach(__mk_session);return ''");
        }
        public void EnablePresentation(string verifiedAdapter)
        {
            if (!nativeSession) throw new InvalidOperationException("The original 3D presentation needs NativeSession.");
            // The adapter returns its API without changing any frozen module source.
            vm.Execute("__mk_presentation=(function()\n" + verifiedAdapter + "\nend)();if __mk_session then __mk_presentation.Attach(__mk_session) end;return ''");
            presentationEnabled = true;
        }
        public string PresentationFrame(double interpolationFraction, bool paused = false)
        {
            if (!presentationEnabled) throw new InvalidOperationException("Presentation is not enabled.");
            if (double.IsNaN(interpolationFraction) || interpolationFraction < 0 || interpolationFraction > 1)
                throw new ArgumentOutOfRangeException(nameof(interpolationFraction));
            return vm.Execute("return __mk_presentation.Frame(" + interpolationFraction.ToString("R", CultureInfo.InvariantCulture) + "," + (paused ? "true" : "false") + ")");
        }
        public void Step(int count = 1)
        {
            if (count < 0) throw new ArgumentOutOfRangeException(nameof(count));
            vm.Execute("for i=1," + count.ToString(CultureInfo.InvariantCulture) + " do "
                + (presentationEnabled ? "__mk_presentation.BeforeStep();" : "") + "assert("
                + (nativeSession ? "require('scheme1.NativeSession').Step(__mk_session)" : "require('sim.Game').Step(__mk_world)") + ") end;return ''");
        }
        public string Snapshot()
            => vm.Execute("return require('platform.Codec').Encode(" + (nativeSession
                ? "{world=require('sim.Game').Snapshot(__mk_world),actors=__mk_session.actors,cargo=__mk_session.cargo}"
                : "require('sim.Game').Snapshot(__mk_world)") + ",7)");
        public void Check()
            => vm.Execute("local ok,errors=require('sim.Game').Check(__mk_world);assert(ok,table.concat(errors,'; '));return ''");
        public bool Command(LuaTable command)
        {
            string payload = Quote(ExactSaveCodec.Encode(command));
            return vm.Execute("local c=require('platform.Codec').Decode(" + payload
                + ");local ok=" + (nativeSession ? "require('scheme1.NativeSession').SourceCommand(__mk_session,c)"
                : "require('sim.Game').Command(__mk_world,c)") + ";return ok and 'true' or 'false'") == "true";
        }
        public void Dispose()
        {
            try { if (nativeSession) vm.Execute("if __mk_session then require('scheme1.NativeSession').Close(__mk_session);__mk_session=nil end;return ''"); }
            finally { vm.Dispose(); }
        }
    }
}
