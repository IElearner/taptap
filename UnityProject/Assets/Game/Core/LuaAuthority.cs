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
        private bool presentationBinaryEnabled;
        private bool geometryEnabled;
        public LuaGcMode GarbageCollectorMode { get; }
        public LuaAuthority(string verifiedSourceBundle, bool nativeSession = false, LuaGcMode gcMode = LuaGcMode.Incremental)
        {
            this.nativeSession = nativeSession;
            vm = new NativeLuaState();
            try { vm.Execute(LuaGcPolicy.Command(gcMode)); GarbageCollectorMode=gcMode; vm.Execute(verifiedSourceBundle); }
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
        public void EnablePresentationBinary(string adapter)
        {
            if(!presentationEnabled)throw new InvalidOperationException("Presentation is not enabled.");
            vm.Execute("__mk_presentation_binary=(function()\n"+adapter+"\nend)();__mk_presentation.Binary(__mk_presentation_binary.Encode);return ''");presentationBinaryEnabled=true;
        }
        public byte[] PresentationFrameBinary(double interpolationFraction,bool paused=false,double engineDelta=0,long frameToken=0,bool onlyVisibleRooms=false)
        {
            if(!presentationBinaryEnabled)throw new InvalidOperationException("Presentation binary transport is not enabled.");
            if(double.IsNaN(interpolationFraction)||interpolationFraction<0||interpolationFraction>1)throw new ArgumentOutOfRangeException(nameof(interpolationFraction));
            return vm.ExecuteBytes("return __mk_presentation.Frame("+interpolationFraction.ToString("R",CultureInfo.InvariantCulture)+","+(paused?"true":"false")+","+engineDelta.ToString("R",CultureInfo.InvariantCulture)+","+frameToken.ToString(CultureInfo.InvariantCulture)+",true,"+(onlyVisibleRooms?"true":"false")+")");
        }
        public string PresentationFrame(double interpolationFraction, bool paused = false,double engineDelta=0,long frameToken=0)
        {
            if (!presentationEnabled) throw new InvalidOperationException("Presentation is not enabled.");
            if (double.IsNaN(interpolationFraction) || interpolationFraction < 0 || interpolationFraction > 1)
                throw new ArgumentOutOfRangeException(nameof(interpolationFraction));
            return vm.Execute("return __mk_presentation.Frame(" + interpolationFraction.ToString("R", CultureInfo.InvariantCulture) + "," + (paused ? "true" : "false") + ","+engineDelta.ToString("R",CultureInfo.InvariantCulture)+","+frameToken.ToString(CultureInfo.InvariantCulture)+")");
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
            if(presentationEnabled)vm.Execute("local options=__mk_presentation.State().options;__mk_presentation.Attach(__mk_session);options.peace300Review=nil;__mk_presentation.State().options=options;return ''");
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
            vm.Execute("__mk_graphics=(function()\n"+verifiedRecorder+"\nend)();if __mk_presentation_binary then __mk_graphics.Binary(__mk_presentation_binary.Encode)end;return ''");geometryEnabled=true;
        }
        public void EnableAttachments(string spatialMath,string attachmentRecorder)
        {
            if(!presentationEnabled)throw new InvalidOperationException("Presentation is not enabled.");
            vm.Execute("__mk_spatial=(function()\n"+spatialMath+"\nend)();__mk_presentation.Attachments((function()\n"+attachmentRecorder+"\nend)());return ''");
        }
        public void EnableProduction(string productionAdapter,string buildingMotion)
        {
            if(!presentationEnabled)throw new InvalidOperationException("Presentation is not enabled.");
            vm.Execute("local motion=(function()\n"+buildingMotion+"\nend)();local p=(function()\n"+productionAdapter+"\nend)();p.BuildingMotion(motion);__mk_presentation.Production(p);return ''");
        }
        public void InspectPresentation(long id,bool cutaway)
            =>vm.Execute("local s=__mk_presentation.State();s.selectedId="+id.ToString(CultureInfo.InvariantCulture)+";s.cutaway="+(cutaway?"true":"false")+";return ''");
        public string EnvironmentInstances()
        {
            if(!geometryEnabled)throw new InvalidOperationException("Environment recording is not enabled.");
            return vm.Execute("local s=__mk_presentation and __mk_presentation.State();return __mk_graphics.Instances(__mk_session.view,s and s.visualSelection)");
        }
        public byte[] EnvironmentInstancesBinary()
        {
            if(!geometryEnabled||!presentationBinaryEnabled)throw new InvalidOperationException("Configure geometry and presentation transport.");
            return vm.ExecuteBytes("local s=__mk_presentation.State();return __mk_graphics.Instances(__mk_session.view,s.visualSelection,true)");
        }
        public byte[] ConstructionFrameBinary(double time)
            =>vm.ExecuteBytes("local s=__mk_presentation.State();return __mk_graphics.ConstructionFrame(__mk_session.view,"+time.ToString("R",CultureInfo.InvariantCulture)+",s.visualSelection and s.visualSelection.constructionDistant or false,true)");
        public byte[] DepositFrameBinary(long? cutawayId=null)
            =>vm.ExecuteBytes("return __mk_deposits.Frame(__mk_session.view,{cutawayId="+(cutawayId?.ToString(CultureInfo.InvariantCulture)??"nil")+"},true)");
        public string ConstructionFrame(double time)
            =>vm.Execute("local s=__mk_presentation and __mk_presentation.State();return __mk_graphics.ConstructionFrame(__mk_session.view,"+time.ToString("R",CultureInfo.InvariantCulture)+",s and s.visualSelection and s.visualSelection.constructionDistant or false)");
        public byte[] ConstructionGeometry()=>vm.ExecuteBytes("return __mk_graphics.ConstructionGeometry()");
        public void EnableDeposits(string adapter,string metadata)
            =>vm.Execute("__mk_deposits=(function()\n"+adapter+"\nend)();__mk_deposits.Configure(cjson.decode("+Quote(metadata)+"));if __mk_presentation_binary then __mk_deposits.Binary(__mk_presentation_binary.Encode)end;return ''");
        public string DepositFrame(long? cutawayId=null)
            =>vm.Execute("return __mk_deposits.Frame(__mk_session.view,{cutawayId="+(cutawayId?.ToString(CultureInfo.InvariantCulture)??"nil")+"})");
        public byte[] DepositGeometry()=>vm.ExecuteBytes("return __mk_deposits.Geometry()");
        public void ResetAuxiliaryViews()=>vm.Execute("__mk_graphics.ResetConstruction();__mk_deposits.Reset();return ''");
        public void EnableProductionObjects(string adapter,string metadata,string roomAdapter)
            =>vm.Execute("__mk_objects=(function()\n"+adapter+"\nend)();__mk_objects.Configure(cjson.decode("+Quote(metadata)+"));__mk_rooms=(function()\n"+roomAdapter+"\nend)();__mk_rooms.Configure(__mk_objects);__mk_presentation.ProductionObjects(__mk_objects);__mk_presentation.Rooms(__mk_rooms);return ''");
        public byte[] ObjectGeometry()=>vm.ExecuteBytes("return __mk_objects.Geometry()");
        public void ResetObjectGeometry()=>vm.Execute("__mk_objects.ResetGeometry();return ''");
        public void EnableActorRenderers(string mounted,string distant,string distantData,string readiness,string readinessData,string lines)
            =>vm.Execute("__mk_mounted=(function()\n"+mounted+"\nend)();__mk_mounted.Configure(__mk_objects);__mk_far=(function()\n"+distant+"\nend)();__mk_far.Configure(__mk_objects,cjson.decode("+Quote(distantData)+"),{readyResources={}});__mk_near=(function()\n"+readiness+"\nend)();__mk_near.Configure(__mk_objects,cjson.decode("+Quote(readinessData)+"),{stream=__mk_far});__mk_lines=(function()\n"+lines+"\nend)();__mk_lines.Configure(__mk_objects);__mk_presentation.Mounted(__mk_mounted);__mk_presentation.DistantActors(__mk_far);__mk_presentation.Readiness(__mk_near);return ''");
        public void EnableStablesContact(string contact,string paths,string context)
            =>vm.Execute("local contact=(function()\n"+contact+"\nend)();local paths=(function()\n"+paths+"\nend)();__mk_stablesContact=(function()\n"+context+"\nend)();__mk_stablesContact.Configure(contact,paths);__mk_rooms.Contacts(__mk_stablesContact);__mk_mounted.Contacts(__mk_stablesContact);return ''");
        public void PresentationCamera(LuaTable camera)=>vm.Execute("__mk_presentation.Camera(require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(camera))+"));return ''");
        public void ActorResourcesReady(LuaTable keys)=>vm.Execute("__mk_near.ResourcesReady(require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(keys))+"));return ''");
        public string FinalizeActorLines(LuaTable finalFrames)=>vm.Execute("return require('platform.Codec').Encode(__mk_lines.Frame(__mk_presentation.AnimationActors(),require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(finalFrames))+"),__mk_graphics.WaterY(__mk_session.view)),1)");
        public void EnableSourceEffects(string adapter,string data)=>vm.Execute("__mk_effects=(function()\n"+adapter+"\nend)();__mk_effects.Configure(__mk_objects,cjson.decode("+Quote(data)+"));return ''");
        public void EnableNight(string adapter,string data,string models,string quality)=>vm.Execute("__mk_night=(function()\n"+adapter+"\nend)();__mk_night.Configure(__mk_objects,cjson.decode("+Quote(data)+"),(function()\n"+models+"\nend)(),(function()\n"+quality+"\nend)());__mk_presentation.Night(__mk_night);return ''");
        public void EnableMoneyHouse(string adapter,string data)=>vm.Execute("__mk_money=(function()\n"+adapter+"\nend)();__mk_money.Configure(__mk_objects,cjson.decode("+Quote(data)+"));__mk_presentation.MoneyHouse(__mk_money);return ''");
        public void EnableMeadow(string adapter,string data)=>vm.Execute("__mk_meadow=(function()\n"+adapter+"\nend)();__mk_meadow.Configure(cjson.decode("+Quote(data)+"));__mk_presentation.Meadow(__mk_meadow);return ''");
        public byte[] MeadowGeometry()=>vm.ExecuteBytes("return __mk_meadow.Geometry()");
        public string FinalizeActorPresentation(LuaTable lines,LuaTable effects,LuaTable money)
        {
            var input=new LuaTable{{"lines",lines},{"effects",effects},{"money",money}};
            return vm.Execute("local input=require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(input))+");local actors=__mk_presentation.AnimationActors();local state=__mk_presentation.State();local water=__mk_graphics.WaterY(state.world);local lines=__mk_lines.Frame(actors,input.lines,water);local effects=__mk_effects.AfterBones(state,actors,input.effects,water);local money=__mk_money.AfterBones(input.money);return require('platform.Codec').Encode({lines=lines,effects=effects,moneyHouse=money},1)");
        }
        public byte[] FinalizeActorPresentationBinary(LuaTable lines,LuaTable effects,LuaTable money)
        {
            var input=new LuaTable{{"lines",lines},{"effects",effects},{"money",money}};
            return vm.ExecuteBytes("local input=require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(input))+");local actors=__mk_presentation.AnimationActors();local state=__mk_presentation.State();local water=__mk_graphics.WaterY(state.world);local lines=__mk_lines.Frame(actors,input.lines,water);local effects=__mk_effects.AfterBones(state,actors,input.effects,water);local money=__mk_money.AfterBones(input.money);return __mk_presentation_binary.Encode({lines=lines,effects=effects,moneyHouse=money})");
        }
        public void EnablePoseTransitions(string adapter)=>vm.Execute("local transitions=(function()\n"+adapter+"\nend)();transitions.Configure(__mk_objects);__mk_presentation.Transitions(transitions);return ''");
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
