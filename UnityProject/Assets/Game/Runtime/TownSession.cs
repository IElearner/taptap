// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.Rendering;

namespace MerchantKnights.Runtime
{
    // Production scene integration. Full interface/environment acceptance is tracked separately.
    public sealed class TownSession:MonoBehaviour
    {
        public string Mode="peace",Difficulty="normal";public long Seed=17;
        public TownCameraRig CameraRig;
        public bool AutoStart=true;
        public bool BundledReview;
        public bool EnableOriginalInterface;
        public LuaFrontend Widgets{get;private set;}
        public OriginalTownInterface InterfaceView{get;private set;}
        public event Action<LuaTable> InterfaceAction;
        public bool Ready{get;private set;}public string Failure{get;private set;}
        public int BuildingCount=>buildings.Count;public int ActorCount=>frame?.Table("units").Count??0;
        public LuaTable PoseFrame=>frame;
        public bool Paused=>clock.Paused;
        public int DisplaySpeed=>clock.DisplaySpeed;
        public long Tick=>frame==null?0:frame.Integer("tick");
        public Action<string,double> PerformanceSample;
        private long TimerStart()=>PerformanceSample==null?0:System.Diagnostics.Stopwatch.GetTimestamp();
        private void Timed(ref long start,string phase){if(PerformanceSample==null)return;long now=System.Diagnostics.Stopwatch.GetTimestamp();PerformanceSample(phase,(now-start)*1000d/System.Diagnostics.Stopwatch.Frequency);start=now;}
        public TownTerrainView Terrain{get;private set;}
        public TownEnvironmentView EnvironmentView{get;private set;}
        public TownWorkpieces Workpieces{get;private set;}
        public TownConstructionView ConstructionView{get;private set;}
        public TownDepositView DepositView{get;private set;}
        public TownProductionObjectView ProductionObjects{get;private set;}
        public TownRoomView Rooms{get;private set;}
        public TownMountedView MountedView{get;private set;}
        public TownDistantActorView DistantView{get;private set;}
        public TownSourceEffects EffectsView{get;private set;}
        public TownNightLighting NightView{get;private set;}
        public TownMoneyHouseView MoneyView{get;private set;}
        public TownMeadowView MeadowView{get;private set;}
        private LegacyVisualPostProcess postProcess;
        private Cubemap originalEnvironmentCube;
        private TownActorResources actorResources;
        private long? inspectedBuilding;
        public LuaAuthority Authority{get;private set;}
        private readonly PresentationBinaryStringPool frameStrings=new PresentationBinaryStringPool();
        private TownAssetCatalog catalog;private readonly TownAssetStore store=new TownAssetStore();private readonly SimulationClock clock=new SimulationClock();
        private readonly Dictionary<long,GameObject> buildings=new Dictionary<long,GameObject>();
        private readonly Dictionary<long,TownRigView> actors=new Dictionary<long,TownRigView>();
        private readonly HashSet<string> requested=new HashSet<string>();
        private LuaTable frame,environmentFrame,constructionFrame,depositFrame;private Light sun;private bool editorSynchronous;
        private GenerationSaveStore saves;
        private double presentationEngineDelta;private long presentationFrameToken;
        private long failureRevision;
        private bool loadingSnapshot;
        private byte[] initialTerrainGeometry;
        private bool? environmentDistant;
        private IEnumerator Start(){if(AutoStart)yield return Guard(Initialize());}
        private IEnumerator Guard(IEnumerator operation)
        {
            var stack=new Stack<IEnumerator>();stack.Push(operation);
            try
            {
                while(stack.Count>0)
                {
                    object current=null;bool moved=false;
                    try{moved=stack.Peek().MoveNext();if(moved)current=stack.Peek().Current;}
                    catch(Exception error){ReportFailure(error);yield break;}
                    if(!moved){(stack.Pop() as IDisposable)?.Dispose();continue;}
                    if(current is IEnumerator nested){stack.Push(nested);continue;}
                    yield return current;
                }
            }
            finally{while(stack.Count>0)(stack.Pop() as IDisposable)?.Dispose();}
        }
        private void ReportFailure(Exception error)
        {
            failureRevision++;Failure=error.ToString();clock.SetPaused(true);Debug.LogException(error);
        }
        private void CreateAuthority()
        {
            frameStrings.Clear();
            GraphicsSettings.lightsUseLinearIntensity=true;
            if(CameraRig)CameraRig.Camera.allowHDR=true;
            originalEnvironmentCube=Resources.Load<Cubemap>("VisualEnvironment/DaySpecularHDR");if(!originalEnvironmentCube)throw new InvalidOperationException("Prepare the original environment cubemap.");
            catalog=Resources.Load<TownAssetCatalog>("Town/catalog");if(!catalog)throw new InvalidOperationException("Build the adopted town catalog first.");
            var gcMode=LuaGcPolicy.FromCommandLine(Environment.GetCommandLineArgs(),LuaGcMode.Incremental);
            Authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true,gcMode);
            Debug.Log("TOWN_LUA_GC_MODE "+gcMode);
            if(EnableOriginalInterface)Widgets=Authority.CreateInterface(Resources.Load<TextAsset>("LegacyFrontend.lua").text,Resources.Load<TextAsset>("LegacyInterface.lua").text,Saves);
            Authority.EnablePresentation(Resources.Load<TextAsset>("LegacyPresentation.lua").text);Authority.EnablePresentationBinary(Resources.Load<TextAsset>("LegacyPresentationBinary.lua").text);Widgets?.EnablePresentationBinary();Authority.ConfigurePresentation(catalog.SkeletonMetadata);
            Authority.NewGame(Mode,Difficulty,Seed);
            if(BundledReview)Authority.OpenPeace300Review(Resources.Load<TextAsset>("Reviews/peace300").text);
            Authority.SetDisplaySpeed(1);Authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);
            Authority.EnableAttachments(Resources.Load<TextAsset>("LegacySpatial.lua").text,Resources.Load<TextAsset>("LegacyAttachments.lua").text);
            Authority.EnableProduction(Resources.Load<TextAsset>("LegacyProduction.lua").text,Resources.Load<TextAsset>("LegacyBuildingMotion.lua").text);
            Authority.EnableDeposits(Resources.Load<TextAsset>("LegacyDeposits.lua").text,Resources.Load<TextAsset>("LegacyDepositsData").text);
            Authority.EnableProductionObjects(Resources.Load<TextAsset>("LegacyProductionObjects.lua").text,Resources.Load<TextAsset>("LegacyProductionObjectsData").text,Resources.Load<TextAsset>("LegacyRooms.lua").text);
            Authority.EnableActorRenderers(Resources.Load<TextAsset>("LegacyMounted.lua").text,Resources.Load<TextAsset>("LegacyDistantActors.lua").text,Resources.Load<TextAsset>("LegacyDistantActorsData").text,Resources.Load<TextAsset>("LegacyActorReadiness.lua").text,Resources.Load<TextAsset>("LegacyActorReadinessData").text,Resources.Load<TextAsset>("LegacyActorLines.lua").text);
            Authority.EnableStablesContact(Resources.Load<TextAsset>("LegacyStablesLeadContact.lua").text,Resources.Load<TextAsset>("LegacyStablesLeadPaths.lua").text,Resources.Load<TextAsset>("LegacyStablesContactContext.lua").text);
            Authority.EnablePoseTransitions(Resources.Load<TextAsset>("LegacyPoseTransitions.lua").text);
            Authority.EnableSourceEffects(Resources.Load<TextAsset>("LegacySourceEffects.lua").text,Resources.Load<TextAsset>("LegacySourceEffectsData").text);
            Authority.EnableNight(Resources.Load<TextAsset>("LegacyNight.lua").text,Resources.Load<TextAsset>("LegacyNightData").text,Resources.Load<TextAsset>("LegacyNightModels.lua").text,Resources.Load<TextAsset>("LegacyNightQuality.lua").text);
            Authority.EnableMoneyHouse(Resources.Load<TextAsset>("LegacyMoneyHouse.lua").text,Resources.Load<TextAsset>("LegacyMoneyHouseData").text);
            Authority.EnableMeadow(Resources.Load<TextAsset>("LegacyMeadow.lua").text,Resources.Load<TextAsset>("LegacyMeadowData").text);
            if(CameraRig){postProcess=CameraRig.Camera.gameObject.AddComponent<LegacyVisualPostProcess>();postProcess.Material=new Material(Resources.Load<Material>("LegacyVisualPostProcess"));}
            actorResources=new TownActorResources(catalog,Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog"),Resources.Load<TownDistantActorCatalog>("DistantActors/catalog"),Resources.Load<TownMountedCatalog>("Mounted/catalog"),store,Authority);
            Terrain=new GameObject("OriginalTerrain").AddComponent<TownTerrainView>();Terrain.transform.SetParent(transform,false);Terrain.Bind(catalog,store,indexPicking:true);
            initialTerrainGeometry=Authority.TerrainGeometry();
            sun=new GameObject("Sun").AddComponent<Light>();sun.transform.SetParent(transform,false);sun.type=LightType.Directional;
            sun.transform.rotation=Quaternion.LookRotation(new Vector3(.35f,-1,-.45f));sun.shadows=LightShadows.Soft;
            RenderSettings.ambientMode=AmbientMode.Flat;
            Workpieces=new GameObject("OriginalWorkpieces").AddComponent<TownWorkpieces>();Workpieces.transform.SetParent(transform,false);
            CreateObjectViews();
            if(Application.isPlaying&&EnableOriginalInterface&&CameraRig)
            {
                CameraRig.SceneSurface=gameObject.AddComponent<TownSceneSurface>();CameraRig.SceneSurface.Bind(CameraRig.Camera);
            }
            environmentFrame=ReadEnvironment();frame=ReadFrame();
            // Warm dependencies for the actual opening view, before authority
            // time starts. A focus at the default origin may contain no actors.
            if(CameraRig){CameraRig.Overview(frame.Table("buildings"));frame=ReadFrame();}
            EnvironmentView=new GameObject("OriginalEnvironment").AddComponent<TownEnvironmentView>();EnvironmentView.transform.SetParent(transform,false);
            environmentFrame=ReadEnvironment();
            CreateAuxiliaryViews();ReadAuxiliaryFrames();
        }
        private void CreateObjectViews()
        {
            if(ProductionObjects)Remove(ProductionObjects.gameObject);if(Rooms)Remove(Rooms.gameObject);
            if(MountedView)Remove(MountedView.gameObject);if(DistantView)Remove(DistantView.gameObject);
            if(EffectsView)Remove(EffectsView.gameObject);
            if(NightView)Remove(NightView.gameObject);
            if(MoneyView)Remove(MoneyView.gameObject);
            if(MeadowView)Remove(MeadowView.gameObject);
            var objects=Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog");if(!objects)throw new InvalidOperationException("Prepare the original production and room object catalog.");
            ProductionObjects=new GameObject("OriginalProductionObjects").AddComponent<TownProductionObjectView>();ProductionObjects.transform.SetParent(transform,false);ProductionObjects.Bind(objects,store);
            Rooms=new GameObject("OriginalRooms").AddComponent<TownRoomView>();Rooms.transform.SetParent(transform,false);Rooms.Bind(objects,store);Authority.ResetObjectGeometry();
            MountedView=new GameObject("OriginalMountsAndLivestock").AddComponent<TownMountedView>();MountedView.transform.SetParent(transform,false);MountedView.Bind(objects,Resources.Load<TownMountedCatalog>("Mounted/catalog"),store);
            DistantView=new GameObject("OriginalDistantActors").AddComponent<TownDistantActorView>();DistantView.transform.SetParent(transform,false);DistantView.Bind(Resources.Load<TownDistantActorCatalog>("DistantActors/catalog"),store);if(CameraRig)DistantView.LodCamera=CameraRig.Camera;
            EffectsView=new GameObject("OriginalCropAndProductionEffects").AddComponent<TownSourceEffects>();EffectsView.transform.SetParent(transform,false);EffectsView.Bind(Resources.Load<TownProductionObjectCatalog>("SourceEffects/catalog"),store);
            NightView=new GameObject("OriginalNightLighting").AddComponent<TownNightLighting>();NightView.transform.SetParent(transform,false);NightView.Bind(Resources.Load<TownProductionObjectCatalog>("Night/catalog"),objects,store);
            MoneyView=new GameObject("OriginalMoneyHouse").AddComponent<TownMoneyHouseView>();MoneyView.transform.SetParent(transform,false);MoneyView.Bind(Resources.Load<TownMoneyHouseCatalog>("MoneyHouse/catalog"),store);
            MeadowView=new GameObject("OriginalNearMeadow").AddComponent<TownMeadowView>();MeadowView.transform.SetParent(transform,false);MeadowView.Bind(Resources.Load<TownMeadowCatalog>("Meadow/catalog"),store);
        }
        private void CreateAuxiliaryViews()
        {
            Authority.ResetAuxiliaryViews();
            if(ConstructionView)Remove(ConstructionView.gameObject);
            ConstructionView=new GameObject("OriginalConstruction").AddComponent<TownConstructionView>();ConstructionView.transform.SetParent(transform,false);
            ConstructionView.Bind(catalog,store,catalog.ConstructionPrefab,catalog.ConstructionRanges);
            if(DepositView)Remove(DepositView.gameObject);
            DepositView=new GameObject("OriginalGeologyAndBridges").AddComponent<TownDepositView>();DepositView.transform.SetParent(transform,false);
            DepositView.Bind(Resources.Load<TownDepositCatalog>("Deposits/catalog"),store);
        }
        private void ReadAuxiliaryFrames()
        {
            constructionFrame=PresentationBinaryCodec.DecodeTable(Authority.ConstructionFrameBinary(Convert.ToDouble(frame.Get("time"))));
            depositFrame=PresentationBinaryCodec.DecodeTable(Authority.DepositFrameBinary(inspectedBuilding));
        }
        private IEnumerable<string> AuxiliaryModels()=>ConstructionView.RequiredModels(constructionFrame).Concat(DepositView.RequiredModels(depositFrame));
        private void ApplyAuxiliaryFrames()
        {
            ConstructionView.Apply(constructionFrame,Authority.ConstructionGeometry());DepositView.Apply(depositFrame,Authority.DepositGeometry());
        }
        public IEnumerator Initialize()
        {
            CreateAuthority();
            yield return WaitForActorEntry();
            foreach(var entry in catalog.Materials)yield return store.LoadAsync<Material>(entry.Resource);
            foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())yield return store.LoadAsync<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())yield return store.LoadAsync<UrhoAnimationAsset>(path);
            FinishInitialize();MarkReady();
        }
        private IEnumerator WaitForActorEntry()
        {
            const double stalledSeconds=60;
            long priorFailure=failureRevision;
            double lastCompletion=Time.realtimeSinceStartupAsDouble;
            while(!TownActorResources.EntryReady(frame))
            {
                bool started=false;
                foreach(var request in TownActorResources.Requests(frame))
                {
                    if(!actorResources.Begin(request))continue;
                    started=true;
                    yield return actorResources.Load(request);
                    lastCompletion=Time.realtimeSinceStartupAsDouble;
                }
                // Existing async requests may belong to the view before a restore.
                // They still complete into the shared store and current Lua stream.
                if(!started)yield return null;
                if(failureRevision!=priorFailure)throw new InvalidOperationException(Failure);
                if(Time.realtimeSinceStartupAsDouble-lastCompletion>=stalledSeconds)
                    throw new InvalidOperationException("Original actor entry resources did not settle.");
                frame=ReadFrame();
            }
        }
        public void InitializeSynchronously()
        {
            editorSynchronous=true;CreateAuthority();
            for(int attempt=0;!TownActorResources.EntryReady(frame);attempt++)
            {
                if(attempt>1024)throw new InvalidOperationException("Original actor entry resources did not settle.");
                foreach(var request in TownActorResources.Requests(frame))if(actorResources.Begin(request))actorResources.LoadSynchronously(request);
                frame=ReadFrame();
            }
            foreach(var entry in catalog.Materials)store.Load<Material>(entry.Resource);
            foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())store.Load<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())store.Load<UrhoAnimationAsset>(path);
            FinishInitialize();MarkReady();
        }
        private void FinishInitialize()
        {
            Terrain.Apply(initialTerrainGeometry??Authority.TerrainGeometry());initialTerrainGeometry=null;ApplyFrame(frame);EnvironmentView.Apply(environmentFrame,catalog,store);
            ApplyAuxiliaryFrames();
            if(CameraRig!=null)CameraRig.Overview(frame.Table("buildings"));
            if(EnableOriginalInterface)
            {
                if(!InterfaceView){InterfaceView=new GameObject("OriginalTownInterface").AddComponent<OriginalTownInterface>();InterfaceView.transform.SetParent(transform,false);InterfaceView.Session=this;InterfaceView.ActionRequested+=value=>InterfaceAction?.Invoke(value);}
                InterfaceView.Initialize();
            }
        }
        private void MarkReady()
        {
            Ready=true;
            Debug.Log("TOWN_READY buildings="+BuildingCount+" actors="+ActorCount+" terrainVertices="+Terrain.VertexCount+" tick="+Tick);
        }
        private bool EnvironmentDistant=>frame?.Get("visualSelection")is LuaTable selection&&selection.Get("environmentDistant")is bool far&&far;
        private LuaTable ReadEnvironment()
        {
            var result=PresentationBinaryCodec.DecodeTable(Authority.EnvironmentInstancesBinary());environmentDistant=EnvironmentDistant;return result;
        }
        private LuaTable ReadFrame()
        {
            if(CameraRig){var camera=CameraRig.Snapshot();camera["cameraMoving"]=CameraRig.Moving;camera["displayWidth"]=(double)CameraRig.DisplayWidth;camera["displayHeight"]=(double)CameraRig.DisplayHeight;camera["pixelRatio"]=(double)TownDisplayMetrics.PixelRatio(InterfaceView?InterfaceView.PixelRatio:1);camera["viewClock"]=Time.realtimeSinceStartupAsDouble;Authority.PresentationCamera(camera);}
            double delta=presentationEngineDelta;presentationEngineDelta=0;long timer=TimerStart();
            byte[] payload=Authority.PresentationFrameBinary(clock.Accumulator/SimulationClock.WallStepSeconds,clock.Paused,delta,++presentationFrameToken,onlyVisibleRooms:true);Timed(ref timer,"lua-frame-and-binary-encode");
            var result=PresentationBinaryCodec.DecodeTable(payload,stringPool:frameStrings);Timed(ref timer,"managed-frame-binary-decode");return result;
        }
        private IEnumerable<string> RequiredModels(LuaTable value)
        {
            foreach(var entry in value.Table("buildings"))
            {
                var row=(LuaTable)entry.Value;if((string)row.Get("state")!="complete")continue;var asset=catalog.Building((string)row.Get("kind"));
                bool bound=row.Get("boundDeposit")is bool hasDeposit&&hasDeposit;
                yield return asset.ExteriorFor(bound);
                if(WantsDetail((long)entry.Key,row))yield return asset.InteriorFor(row.Integer("recipeIndex"),bound).Resource;
            }
            if(value.Get("workpieces")is LuaTable pieces)
            {
                var rows=value.Table("buildings");
                foreach(LuaTable piece in pieces.Values)
                {
                    long id=piece.Integer("building");
                    if(rows.TryGetValue(id,out var candidate)&&candidate is LuaTable row&&(string)row.Get("state")=="complete"&&WantsDetail(id,row))
                        yield return catalog.Prop((string)piece.Get("prop"));
                }
            }
            foreach(LuaTable row in value.Table("units").Values)
            {
                if(row.Get("wantsNear")is bool wanted&&!wanted&&row.Get("nearVisible")is bool close&&!close)continue;
                yield return ActorAsset(row).Resource;
                if(row.Table("animation").Get("attachments")is LuaTable attachments)foreach(LuaTable item in attachments.Values)yield return catalog.Prop((string)item.Get("prop"));
            }
        }
        private bool WantsDetail(long id,LuaTable row)=>row.Get("visual")is LuaTable visual?
            visual.Get("wantsDetail")is bool detail&&detail:inspectedBuilding==id;
        private TownActorAsset ActorAsset(LuaTable row)
        {
            string model=(string)row.Table("animation").Get("model");
            var actor=catalog.Actor((string)row.Get("role"),row.Get("buildingKind")as string);
            if(actor.Model==model)return actor;
            return catalog.Model(model);
        }
        private IEnumerable<string> RequiredAnimations(LuaTable value)
        {
            foreach(LuaTable row in value.Table("units").Values)
            {if(row.Get("wantsNear")is bool wanted&&!wanted&&row.Get("nearVisible")is bool close&&!close)continue;foreach(LuaTable layer in row.Table("animation").Table("layers").Values)yield return catalog.Animation((string)layer.Get("file"));}
        }
        public void Advance(double seconds)
        {
            if(!Ready)throw new InvalidOperationException("Town is not ready.");
            presentationEngineDelta=seconds;
            if(InterfaceView){var extra=InterfaceView.Extra;inspectedBuilding=extra.Get("selectedId")is long selected?selected:(long?)null;}
            long timer=TimerStart();int steps=clock.Advance(seconds,()=>Authority.Step());Timed(ref timer,"simulation");frame=ReadFrame();Timed(ref timer,"read-frame-total");bool environmentChanged=environmentDistant!=EnvironmentDistant;if(steps>0||environmentChanged)environmentFrame=ReadEnvironment();Timed(ref timer,"environment-record-and-decode");
            ReadAuxiliaryFrames();Timed(ref timer,"auxiliary-record-and-decode");
            foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())if(!store.Get<GameObject>(path))Request<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())if(!store.Get<UrhoAnimationAsset>(path))Request<UrhoAnimationAsset>(path);Timed(ref timer,"resource-lookups");
            ApplyFrame(frame);Timed(ref timer,"apply-frame-total");EnvironmentView.Apply(environmentFrame,catalog,store);if(steps>0)Terrain.Apply(Authority.TerrainGeometry());Timed(ref timer,"apply-environment-and-terrain");
            ApplyAuxiliaryFrames();Timed(ref timer,"apply-auxiliary");
            foreach(var request in TownActorResources.Requests(frame))if(actorResources.Begin(request)){if(editorSynchronous)actorResources.LoadSynchronously(request);else StartCoroutine(Guard(actorResources.Load(request)));}
        }
        private void Request<T>(string path)where T:UnityEngine.Object
        {
            if(editorSynchronous){store.Load<T>(path);return;}
            if(requested.Add(path))StartCoroutine(Guard(LoadRequested<T>(path)));
        }
        private IEnumerator LoadRequested<T>(string path)where T:UnityEngine.Object
        {
            try{yield return store.LoadAsync<T>(path);}
            finally{requested.Remove(path);}
        }
        private void ApplyFrame(LuaTable value)
        {
            ProductionObjects.BeginFrame();
            if(value.Get("distantActors")is LuaTable distant)DistantView.Apply(distant);
            var live=new HashSet<long>();
            foreach(var entry in value.Table("buildings"))
            {
                long id=(long)entry.Key;var row=(LuaTable)entry.Value;if((string)row.Get("state")=="destroyed")continue;live.Add(id);
                if(!buildings.TryGetValue(id,out var instance))
                {
                    if((string)row.Get("state")!="complete")continue;
                    instance=new GameObject("Building-"+id);instance.transform.SetParent(transform,false);instance.AddComponent<TownBuildingView>().Bind(catalog.Building((string)row.Get("kind")));buildings.Add(id,instance);
                }
                var visual=row.Get("visual")as LuaTable;
                instance.GetComponent<TownBuildingView>().Apply(row,WantsDetail(id,row),store);instance.SetActive(visual==null||!(visual.Get("visible")is bool show)||show);
                instance.transform.localPosition=TownValues.Vector(row.Table("position"));
            }
            foreach(long id in buildings.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(buildings[id]);buildings.Remove(id);}
            live.Clear();
            foreach(var entry in value.Table("units"))
            {
                long id=(long)entry.Key;var row=(LuaTable)entry.Value;live.Add(id);
                actors.TryGetValue(id,out var actor);
                if(row.Get("nearVisible")is bool near&&!near){if(actor)(actor.UnitRoot?actor.UnitRoot:actor.transform).gameObject.SetActive(false);continue;}
                var asset=ActorAsset(row);
                bool retainPose=actor&&actor.ModelPath==asset.Model&&row.Get("heldForReady")is bool held&&held;
                if(!actor||actor.ModelPath!=asset.Model)
                {
                    var prefab=store.Get<GameObject>(asset.Resource);if(!prefab)continue;
                    if(actor)Remove((actor.UnitRoot?actor.UnitRoot:actor.transform).gameObject);
                    var anchor=new GameObject("Unit-"+id);anchor.transform.SetParent(transform,false);var instance=Instantiate(prefab,anchor.transform);instance.name="OriginalRig";actor=instance.AddComponent<TownRigView>();actor.UnitRoot=anchor.transform;actor.Bind(asset.Model);actors[id]=actor;
                }
                if(!retainPose)actor.Apply(row,catalog,store);
                if(row.Table("animation").Get("objectGraphs")is LuaTable graphs)foreach(var pair in graphs)
                {
                    var graph=(LuaTable)pair.Value;ProductionObjects.ApplyGraph("attachment:"+id+":"+pair.Key,graph.Table("graph"),(string)graph.Get("nodeKey"),actor.AttachmentNode((string)pair.Key));
                }
            }
            foreach(long id in actors.Keys.Where(x=>!live.Contains(x)).ToArray()){var actor=actors[id];Remove((actor.UnitRoot?actor.UnitRoot:actor.transform).gameObject);actors.Remove(id);}
            if(value.Get("mounted")is LuaTable mounts)MountedView.Apply(mounts,id=>actors.TryGetValue(id,out var actor)?actor.UnitRoot:null);
            Workpieces.Apply(value.Get("workpieces")as LuaTable,catalog,store,id=>buildings.TryGetValue(id,out var root)?root.GetComponent<TownBuildingView>():null);
            if(value.Get("productionObjects")is LuaTable objects)
            {
                foreach(var entry in objects.Table("workpieces"))
                {
                    var row=(LuaTable)entry.Value;ProductionObjects.ApplyGraph("workpiece:"+entry.Key,row.Table("graph"),(string)row.Get("nodeKey"),Workpieces.Node((string)entry.Key));
                }
                foreach(var entry in objects.Table("extras"))
                {
                    var row=(LuaTable)entry.Value;long id=row.Integer("building");var view=buildings.TryGetValue(id,out var root)?root.GetComponent<TownBuildingView>():null;
                    if(view&&view.Detailed)ProductionObjects.ApplyGraph("extra:"+entry.Key,row.Table("graph"),(string)row.Get("nodeKey"),view.DetailRoot,false,false);
                }
            }
            var finalFrames=new LuaTable();foreach(var entry in actors)if(value.Table("units").TryGetValue(entry.Key,out var current)){var frames=TownActorLines.Capture(entry.Value,(LuaTable)current);if(frames!=null)finalFrames[entry.Key.ToString(System.Globalization.CultureInfo.InvariantCulture)]=frames;}
            var effectsFrames=new LuaTable();foreach(var entry in actors)if(value.Table("units").TryGetValue(entry.Key,out var current)){var frames=TownSourceEffects.Capture(entry.Value,(LuaTable)current);if(frames!=null)effectsFrames[entry.Key.ToString(System.Globalization.CultureInfo.InvariantCulture)]=frames;}
            if(value.Get("moneyHouse")is LuaTable moneyHouse)MoneyView.Apply(moneyHouse);
            var finalized=PresentationBinaryCodec.DecodeTable(Authority.FinalizeActorPresentationBinary(finalFrames,effectsFrames,MoneyView.CaptureCargoSockets()));
            TownActorLines.Apply(finalized.Table("lines"),ProductionObjects,id=>actors.TryGetValue(id,out var actor)?actor:null,transform);EffectsView.Apply(finalized.Table("effects"));
            MoneyView.Apply(finalized.Table("moneyHouse"));
            byte[] geometry=Authority.ObjectGeometry();ProductionObjects.ApplyGeometry(geometry);MoneyView.ApplyGeometry(geometry);ProductionObjects.EndFrame();
            if(value.Get("rooms")is LuaTable roomFrame)
            {
                var sourceNodes=new List<string>();foreach(LuaTable actor in value.Table("units").Values)if(actor.Table("animation").Get("attachments")is LuaTable attachments)foreach(LuaTable attachment in attachments.Values)if(attachment.Get("SourceNodeKey")is string key)sourceNodes.Add(key);
                Rooms.Apply(roomFrame,geometry,sourceNodes);
            }
            var atmosphere=value.Table("atmosphere");sun.color=ColorOf(atmosphere.Table("sun"));sun.intensity=TownValues.Number(atmosphere.Get("power"));
            RenderSettings.ambientLight=ColorOf(atmosphere.Table("ambient"));RenderSettings.fogColor=ColorOf(atmosphere.Table("fog"));
            float daylight=TownValues.Number(atmosphere.Get("daylight")),cloud=TownValues.Number(atmosphere.Get("cloud"));var color=sun.color;
            var light=new Vector3(Mathf.Lerp(.31f,1,daylight),Mathf.Lerp(.35f,.99f,daylight)*Mathf.Lerp(.89f,1.01f,color.g),Mathf.Lerp(.45f,.92f,daylight)*Mathf.Lerp(.79f,1.03f,color.b))*(1-.12f*cloud);
            Terrain.SetAtmosphere(TownValues.Number(value.Get("time")),light,cloud);
            if(value.Get("meadow")is LuaTable meadowFrame)MeadowView.Apply(meadowFrame,Authority.MeadowGeometry());
            if(value.Get("night")is LuaTable night)
            {
                NightView.Apply(night,sun,id=>buildings.TryGetValue(id,out var root)?root.GetComponent<TownBuildingView>():null,Terrain.ApplySourceParameters);NightView.ApplyGeometry(geometry);
                MeadowView.ApplySourceParameters(night.Table("terrainMaterials"));
                var pipeline=night.Table("pipeline");
                // Verified native macOS ShaderCompileTask target platform 1 does
                // not define URHO3D_MOBILE; texture compression is not the selector.
                LegacyVisualEnvironment.Apply(originalEnvironmentCube,false,TownValues.Vector(night.Table("lighting").Table("ambient")),TownValues.Number(pipeline.Get("envSpecIntensity")),TownValues.Number(pipeline.Get("envCubeAngle")));
                if(postProcess){postProcess.FxaaEnabled=pipeline.Get("fxaa")is bool fxaa&&fxaa;postProcess.BloomThreshold=TownValues.Number(pipeline.Get("bloomThreshold"));postProcess.BloomWeight=TownValues.Number(pipeline.Get("bloomWeight"));}
            }
            if(CameraRig&&value.Get("visualSelection")is LuaTable selection)
            {
                CameraRig.ApplySourceCamera(selection);if(CameraRig.SceneSurface)CameraRig.SceneSurface.Apply(selection);
            }
        }
        private static Color ColorOf(LuaTable table){var v=TownValues.Vector(table);return new Color(v.x,v.y,v.z).gamma;}
        private static void Remove(GameObject instance){instance.SetActive(false);if(Application.isPlaying)Destroy(instance);else DestroyImmediate(instance);}
        public void InspectBuilding(long id)
        {
            inspectedBuilding=id;Authority.InspectPresentation(id,true);frame=ReadFrame();
            foreach(string path in RequiredModels(frame).Distinct())store.Load<GameObject>(path);ApplyFrame(frame);
            ReadAuxiliaryFrames();foreach(string path in AuxiliaryModels().Distinct())store.Load<GameObject>(path);ApplyAuxiliaryFrames();
        }
        public void ConfigureStorage(ISaveFiles files)=>saves=new GenerationSaveStore(files);
        private GenerationSaveStore Saves=>saves??(saves=new GenerationSaveStore(new DiskSaveFiles(Application.persistentDataPath)));
        private static bool ValidSlot(string slot)=>slot=="auto"||slot=="quick"||slot=="1"||slot=="2"||slot=="3";
        public void Save(string slot)
        {
            if(!Ready)throw new InvalidOperationException("Town is not ready.");
            if(BundledReview)throw new InvalidOperationException("测试城镇不覆盖个人存档。");
            if(!ValidSlot(slot))throw new ArgumentException("Unknown save slot.");
            Authority.Check();var data=(LuaTable)ExactSaveCodec.Decode(Authority.Snapshot()).Data;data["version"]=1L;
            if(CameraRig)data["camera"]=CameraRig.Snapshot();Saves.Write("save-"+slot,data);
            var prior=Saves.Read("slots");if(prior.Invalid)throw new InvalidOperationException("Save index is corrupt; original generations retained.");
            var list=(prior.Envelope?.Data as LuaTable)?.Get("slots")as LuaTable??new LuaTable();
            var world=data.Table("world");var campaign=world.Get("campaign")as LuaTable;
            long population=0;foreach(LuaTable unit in world.Table("units").Values)if(unit.Get("alive")is bool alive&&alive&&(!(unit.Get("team")is string team)||team=="player"))population++;
            object savedSlot=long.TryParse(slot,out var number)?(object)number:slot;
            list[slot]=new LuaTable{{"slot",savedSlot},{"tick",world.Get("tick")},{"mode",campaign?.Get("mode")??"frontier"},{"difficulty",world.Get("difficulty")??"normal"},{"population",population},{"seed",world.Get("seed")}};list["latest"]=slot;
            Saves.Write("slots",new LuaTable{{"version",1L},{"slots",list}});
        }
        public IEnumerator Load(string slot=null)
        {
            if(slot==null)
            {
                var index=Saves.Read("slots");if(index.Invalid)throw new InvalidOperationException("Save index is corrupt; files retained.");
                slot=((index.Envelope?.Data as LuaTable)?.Get("slots")as LuaTable)?.Get("latest")as string;
            }
            if(!ValidSlot(slot))throw new InvalidOperationException("No save is available.");
            var saved=Saves.Read("save-"+slot);if(saved.Envelope==null)throw new InvalidOperationException(saved.Missing?"No save is available.":"Save is corrupt; files retained.");
            yield return LoadSnapshot(ExactSaveCodec.Encode(saved.Envelope.Data,saved.Envelope.Generation));
        }
        public IEnumerator LoadSnapshot(string payload)
        {
            if(loadingSnapshot)throw new InvalidOperationException("A town restore is already in progress.");
            var data=(LuaTable)ExactSaveCodec.Decode(payload).Data;
            if(!(data.Get("version")is long version)||version!=1)throw new FormatException("Incompatible save version.");
            long priorFailure=failureRevision;
            loadingSnapshot=true;
            try
            {
                // The source validates a save before swapping the live authority.
                Authority.RestoreSnapshot(payload);
                Ready=false;BundledReview=false;inspectedBuilding=null;frameStrings.Clear();
                initialTerrainGeometry=Authority.TerrainGeometry();
                clock.SetPaused(false);clock.RestoreLegacySpeed(data.Table("world").Integer("speed"));Authority.SetDisplaySpeed(clock.DisplaySpeed);
                CreateObjectViews();
                if(CameraRig&&data.Get("camera")is LuaTable initialCamera)CameraRig.Restore(initialCamera);
                environmentFrame=ReadEnvironment();frame=ReadFrame();environmentFrame=ReadEnvironment();
                yield return WaitForActorEntry();
                Remove(EnvironmentView.gameObject);EnvironmentView=new GameObject("OriginalEnvironment").AddComponent<TownEnvironmentView>();EnvironmentView.transform.SetParent(transform,false);
                foreach(var instance in buildings.Values)Remove(instance);buildings.Clear();foreach(var actor in actors.Values)Remove((actor.UnitRoot?actor.UnitRoot:actor.transform).gameObject);actors.Clear();
                Remove(Workpieces.gameObject);Workpieces=new GameObject("OriginalWorkpieces").AddComponent<TownWorkpieces>();Workpieces.transform.SetParent(transform,false);
                CreateAuxiliaryViews();ReadAuxiliaryFrames();
                Remove(Terrain.gameObject);Terrain=new GameObject("OriginalTerrain").AddComponent<TownTerrainView>();Terrain.transform.SetParent(transform,false);Terrain.Bind(catalog,store,indexPicking:true);
                foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())yield return store.LoadAsync<GameObject>(path);
                foreach(string path in RequiredAnimations(frame).Distinct())yield return store.LoadAsync<UrhoAnimationAsset>(path);
                if(failureRevision!=priorFailure)throw new InvalidOperationException(Failure);
                FinishInitialize();
                if(InterfaceView)InterfaceView.LoadedCamera(data.Get("camera")as LuaTable);
                else if(CameraRig&&data.Get("camera")is LuaTable camera)CameraRig.Restore(camera);
                Failure=null;MarkReady();
            }
            finally{loadingSnapshot=false;}
        }
        public void LoadSlot(string slot=null)=>StartCoroutine(Guard(Load(slot)));
        public void SetPaused(bool paused)=>clock.SetPaused(paused);
        public void SetSpeed(int speed){clock.SetSpeed(speed);Authority.SetDisplaySpeed(speed);}
        private void Update()
        {
            if(!Ready||Failure!=null)return;
            try{Advance(Time.deltaTime);}catch(Exception error){ReportFailure(error);}
        }
        private void OnDestroy()
        {
            if(postProcess){postProcess.enabled=false;var material=postProcess.Material;if(Application.isPlaying){Destroy(material);Destroy(postProcess);}else{DestroyImmediate(material);DestroyImmediate(postProcess);}}
            LegacyVisualEnvironment.Disable();
            Widgets?.Dispose();Widgets=null;Authority?.Dispose();Authority=null;
        }
    }
}
