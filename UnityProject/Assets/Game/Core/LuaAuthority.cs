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
        private bool geometryEnabled;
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
        public LuaFrontend CreateInterface(string widgetAdapter,string interfaceAdapter,GenerationSaveStore storage)
        {
            if(presentationEnabled)throw new InvalidOperationException("Create widgets before loading the original presentation modules.");
            return new LuaFrontend(vm,widgetAdapter,interfaceAdapter,storage);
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
        public void ConfigurePresentation(string skeletonMetadata)
        {
            if(!presentationEnabled)throw new InvalidOperationException("Presentation is not enabled.");
            vm.Execute("__mk_presentation.Configure(cjson.decode("+Quote(skeletonMetadata)+"));return ''");
        }
        public void SetDisplaySpeed(int speed)
        {
            if(speed!=1&&speed!=2)throw new ArgumentOutOfRangeException(nameof(speed));
            vm.Execute("__mk_world.speed="+(speed*2).ToString(CultureInfo.InvariantCulture)+";return ''");
        }
        public void RestoreSnapshot(string payload)
        {
            if(!nativeSession)throw new InvalidOperationException("Full session restoration requires NativeSession.");
            var data=ExactSaveCodec.Decode(payload).Data as LuaTable??throw new FormatException("Session save must be a table.");
            data.Table("world");
            if(data.Get("domain")is string domain&&domain!="original-sim-3d-normal-v1")throw new FormatException("Incompatible save domain.");
            if(data.Get("version")!=null&&!(data.Get("version")is long version&&version==1))throw new FormatException("Incompatible save version.");
            vm.Execute("local d=require('platform.Codec').Decode("+Quote(payload)+");local w,why=require('sim.Game').Restore(d.world);assert(w,why);"
                +"local native=require('scheme1.NativeSession');local candidate=native.Attach(w,d.actors,d.cargo);local ok,errors=native.Check(candidate);"
                +"if not ok then native.Close(candidate);error(table.concat(errors,'; '))end;"
                +"if __mk_session then native.Close(__mk_session)end;__mk_session=candidate;__mk_world=candidate.authority;return ''");
            if(presentationEnabled)vm.Execute("__mk_presentation.Attach(__mk_session);return ''");
        }
        public void OpenPeace300Review(string verifiedSnapshot)
        {
            if(!nativeSession)throw new InvalidOperationException("Review requires NativeSession.");
            // Original reader validates the domain, checkpoint tick, 240/60 population and native ledger.
            vm.Execute("__mk_files['saves/peace-population-300.json']="+Quote(verifiedSnapshot)+";local candidate,why=require('game.Persistence').ReadPeace300Review();assert(candidate,why);"
                +"if __mk_session then require('scheme1.NativeSession').Close(__mk_session)end;__mk_session=candidate;__mk_world=candidate.authority;return ''");
            if(presentationEnabled)vm.Execute("__mk_presentation.Attach(__mk_session);return ''");
        }
        public double Ground(double x,double z)
        {
            if(!nativeSession)throw new InvalidOperationException("Original ground coordinates require NativeSession.");
            if(double.IsNaN(x)||double.IsInfinity(x)||double.IsNaN(z)||double.IsInfinity(z))throw new ArgumentOutOfRangeException();
            return double.Parse(vm.Execute("return string.format('%.17g',require('scheme1.World').Ground(__mk_session.view,"+x.ToString("R",CultureInfo.InvariantCulture)+","+z.ToString("R",CultureInfo.InvariantCulture)+"))"),CultureInfo.InvariantCulture);
        }
        public void Step(int count = 1)
        {
            if (count < 0) throw new ArgumentOutOfRangeException(nameof(count));
            vm.Execute("for i=1," + count.ToString(CultureInfo.InvariantCulture) + " do "
                + (presentationEnabled ? "__mk_presentation.BeforeStep();" : "") + "assert("
                + (nativeSession ? "require('scheme1.NativeSession').Step(__mk_session)" : "require('sim.Game').Step(__mk_world)") + ") end;return ''");
        }
        public void EnableGeometryRecording(string verifiedRecorder)
        {
            if(!nativeSession)throw new InvalidOperationException("Terrain recording requires NativeSession.");
            vm.Execute("__mk_graphics=(function()\n"+verifiedRecorder+"\nend)();return ''");geometryEnabled=true;
        }
        public void EnableAttachments(string spatialMath,string attachmentRecorder)
        {
            if(!presentationEnabled)throw new InvalidOperationException("Presentation is not enabled.");
            vm.Execute("__mk_spatial=(function()\n"+spatialMath+"\nend)();__mk_presentation.Attachments((function()\n"+attachmentRecorder+"\nend)());return ''");
        }
        public void EnableProduction(string productionAdapter)
        {
            if(!presentationEnabled)throw new InvalidOperationException("Presentation is not enabled.");
            vm.Execute("__mk_presentation.Production((function()\n"+productionAdapter+"\nend)());return ''");
        }
        public void InspectPresentation(long id,bool cutaway)
            =>vm.Execute("local s=__mk_presentation.State();s.selectedId="+id.ToString(CultureInfo.InvariantCulture)+";s.cutaway="+(cutaway?"true":"false")+";return ''");
        public string EnvironmentInstances()
        {
            if(!geometryEnabled)throw new InvalidOperationException("Environment recording is not enabled.");
            return vm.Execute("return __mk_graphics.Instances(__mk_session.view)");
        }
        public string ConstructionFrame(double time)
            =>vm.Execute("return __mk_graphics.ConstructionFrame(__mk_session.view,"+time.ToString("R",CultureInfo.InvariantCulture)+",false)");
        public byte[] ConstructionGeometry()=>vm.ExecuteBytes("return __mk_graphics.ConstructionGeometry()");
        public void EnableDeposits(string adapter,string metadata)
            =>vm.Execute("__mk_deposits=(function()\n"+adapter+"\nend)();__mk_deposits.Configure(cjson.decode("+Quote(metadata)+"));return ''");
        public string DepositFrame(long? cutawayId=null)
            =>vm.Execute("return __mk_deposits.Frame(__mk_session.view,{cutawayId="+(cutawayId?.ToString(CultureInfo.InvariantCulture)??"nil")+"})");
        public byte[] DepositGeometry()=>vm.ExecuteBytes("return __mk_deposits.Geometry()");
        public void ResetAuxiliaryViews()=>vm.Execute("__mk_graphics.ResetConstruction();__mk_deposits.Reset();return ''");
        public byte[] TerrainGeometry()
        {
            if(!geometryEnabled)throw new InvalidOperationException("Geometry recording is not enabled.");
            return vm.ExecuteBytes("return __mk_graphics.Terrain(__mk_session.view)");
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
