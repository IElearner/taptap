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
        public int BuildingCount=>buildings.Count;public int ActorCount=>actors.Count;
        public LuaTable PoseFrame=>frame;
        public bool Paused=>clock.Paused;
        public int DisplaySpeed=>clock.DisplaySpeed;
        public long Tick=>frame==null?0:frame.Integer("tick");
        public TownTerrainView Terrain{get;private set;}
        public TownEnvironmentView EnvironmentView{get;private set;}
        public TownWorkpieces Workpieces{get;private set;}
        public TownConstructionView ConstructionView{get;private set;}
        public TownDepositView DepositView{get;private set;}
        private long? inspectedBuilding;
        public LuaAuthority Authority{get;private set;}
        private TownAssetCatalog catalog;private readonly TownAssetStore store=new TownAssetStore();private readonly SimulationClock clock=new SimulationClock();
        private readonly Dictionary<long,GameObject> buildings=new Dictionary<long,GameObject>();
        private readonly Dictionary<long,TownRigView> actors=new Dictionary<long,TownRigView>();
        private readonly HashSet<string> requested=new HashSet<string>();
        private LuaTable frame,environmentFrame,constructionFrame,depositFrame;private Light sun;private bool editorSynchronous;
        private GenerationSaveStore saves;
        private IEnumerator Start(){if(AutoStart)yield return Guard(Initialize());}
        private IEnumerator Guard(IEnumerator operation)
        {
            var stack=new Stack<IEnumerator>();stack.Push(operation);
            while(stack.Count>0)
            {
                object current=null;bool moved=false;
                try{moved=stack.Peek().MoveNext();if(moved)current=stack.Peek().Current;}
                catch(Exception error){Failure=error.ToString();clock.SetPaused(true);Debug.LogException(error);yield break;}
                if(!moved){stack.Pop();continue;}
                if(current is IEnumerator nested){stack.Push(nested);continue;}
                yield return current;
            }
        }
        private void CreateAuthority()
        {
            catalog=Resources.Load<TownAssetCatalog>("Town/catalog");if(!catalog)throw new InvalidOperationException("Build the adopted town catalog first.");
            Authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            if(EnableOriginalInterface)Widgets=Authority.CreateInterface(Resources.Load<TextAsset>("LegacyFrontend.lua").text,Resources.Load<TextAsset>("LegacyInterface.lua").text,Saves);
            Authority.EnablePresentation(Resources.Load<TextAsset>("LegacyPresentation.lua").text);Authority.ConfigurePresentation(catalog.SkeletonMetadata);
            Authority.NewGame(Mode,Difficulty,Seed);
            if(BundledReview)Authority.OpenPeace300Review(Resources.Load<TextAsset>("Reviews/peace300").text);
            Authority.SetDisplaySpeed(1);Authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);
            Authority.EnableAttachments(Resources.Load<TextAsset>("LegacySpatial.lua").text,Resources.Load<TextAsset>("LegacyAttachments.lua").text);
            Authority.EnableProduction(Resources.Load<TextAsset>("LegacyProduction.lua").text);
            Authority.EnableDeposits(Resources.Load<TextAsset>("LegacyDeposits.lua").text,Resources.Load<TextAsset>("LegacyDepositsData").text);
            Terrain=new GameObject("OriginalTerrain").AddComponent<TownTerrainView>();Terrain.transform.SetParent(transform,false);Terrain.Bind(catalog,store);
            sun=new GameObject("Sun").AddComponent<Light>();sun.transform.SetParent(transform,false);sun.type=LightType.Directional;
            sun.transform.rotation=Quaternion.LookRotation(new Vector3(.35f,-1,-.45f));sun.shadows=LightShadows.Soft;
            RenderSettings.ambientMode=AmbientMode.Flat;
            Workpieces=new GameObject("OriginalWorkpieces").AddComponent<TownWorkpieces>();Workpieces.transform.SetParent(transform,false);
            frame=ReadFrame();
            EnvironmentView=new GameObject("OriginalEnvironment").AddComponent<TownEnvironmentView>();EnvironmentView.transform.SetParent(transform,false);
            environmentFrame=ReadEnvironment();
            CreateAuxiliaryViews();ReadAuxiliaryFrames();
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
            constructionFrame=(LuaTable)ExactSaveCodec.Decode(Authority.ConstructionFrame(Convert.ToDouble(frame.Get("time")))).Data;
            depositFrame=(LuaTable)ExactSaveCodec.Decode(Authority.DepositFrame(inspectedBuilding)).Data;
        }
        private IEnumerable<string> AuxiliaryModels()=>ConstructionView.RequiredModels(constructionFrame).Concat(DepositView.RequiredModels(depositFrame));
        private void ApplyAuxiliaryFrames()
        {
            ConstructionView.Apply(constructionFrame,Authority.ConstructionGeometry());DepositView.Apply(depositFrame,Authority.DepositGeometry());
        }
        public IEnumerator Initialize()
        {
            CreateAuthority();
            foreach(var entry in catalog.Materials)yield return store.LoadAsync<Material>(entry.Resource);
            foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())yield return store.LoadAsync<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())yield return store.LoadAsync<UrhoAnimationAsset>(path);
            FinishInitialize();
        }
        public void InitializeSynchronously()
        {
            editorSynchronous=true;CreateAuthority();
            foreach(var entry in catalog.Materials)store.Load<Material>(entry.Resource);
            foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())store.Load<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())store.Load<UrhoAnimationAsset>(path);
            FinishInitialize();
        }
        private void FinishInitialize()
        {
            Terrain.Apply(Authority.TerrainGeometry());ApplyFrame(frame);EnvironmentView.Apply(environmentFrame,catalog,store);
            ApplyAuxiliaryFrames();
            if(CameraRig!=null)CameraRig.Overview(frame.Table("buildings"));
            Ready=true;
            if(EnableOriginalInterface)
            {
                if(!InterfaceView){InterfaceView=new GameObject("OriginalTownInterface").AddComponent<OriginalTownInterface>();InterfaceView.transform.SetParent(transform,false);InterfaceView.Session=this;InterfaceView.ActionRequested+=value=>InterfaceAction?.Invoke(value);}
                InterfaceView.Initialize();
            }
            Debug.Log("TOWN_READY buildings="+BuildingCount+" actors="+ActorCount+" terrainVertices="+Terrain.VertexCount+" tick="+Tick);
        }
        private LuaTable ReadEnvironment()=>(LuaTable)ExactSaveCodec.Decode(Authority.EnvironmentInstances()).Data;
        private LuaTable ReadFrame()=>(LuaTable)ExactSaveCodec.Decode(Authority.PresentationFrame(clock.Accumulator/SimulationClock.WallStepSeconds,clock.Paused)).Data;
        private IEnumerable<string> RequiredModels(LuaTable value)
        {
            foreach(var entry in value.Table("buildings"))
            {
                var row=(LuaTable)entry.Value;if((string)row.Get("state")!="complete")continue;var asset=catalog.Building((string)row.Get("kind"));yield return asset.Exterior;
                if(inspectedBuilding==(long)entry.Key)yield return asset.InteriorFor(row.Integer("recipeIndex")).Resource;
            }
            if(value.Get("workpieces")is LuaTable pieces)foreach(LuaTable piece in pieces.Values)if(inspectedBuilding==piece.Integer("building"))yield return catalog.Prop((string)piece.Get("prop"));
            foreach(LuaTable row in value.Table("units").Values)
            {
                yield return ActorAsset(row).Resource;
                if(row.Table("animation").Get("attachments")is LuaTable attachments)foreach(LuaTable item in attachments.Values)yield return catalog.Prop((string)item.Get("prop"));
            }
        }
        private TownActorAsset ActorAsset(LuaTable row)
        {
            string model=(string)row.Table("animation").Get("model");
            var actor=catalog.Actor((string)row.Get("role"),row.Get("buildingKind")as string);
            if(actor.Model==model)return actor;
            return catalog.Model(model);
        }
        private IEnumerable<string> RequiredAnimations(LuaTable value)
        {
            foreach(LuaTable row in value.Table("units").Values)foreach(LuaTable layer in row.Table("animation").Table("layers").Values)yield return catalog.Animation((string)layer.Get("file"));
        }
        public void Advance(double seconds)
        {
            if(!Ready)throw new InvalidOperationException("Town is not ready.");
            if(InterfaceView){var extra=InterfaceView.Extra;inspectedBuilding=extra.Get("selectedId")is long selected?selected:(long?)null;}
            int steps=clock.Advance(seconds,()=>Authority.Step());frame=ReadFrame();if(steps>0)environmentFrame=ReadEnvironment();
            ReadAuxiliaryFrames();
            foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())if(!store.Get<GameObject>(path))Request<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())if(!store.Get<UrhoAnimationAsset>(path))Request<UrhoAnimationAsset>(path);
            ApplyFrame(frame);EnvironmentView.Apply(environmentFrame,catalog,store);if(steps>0)Terrain.Apply(Authority.TerrainGeometry());
            ApplyAuxiliaryFrames();
        }
        private void Request<T>(string path)where T:UnityEngine.Object
        {
            if(editorSynchronous){store.Load<T>(path);return;}
            if(requested.Add(path))StartCoroutine(Guard(store.LoadAsync<T>(path)));
        }
        private void ApplyFrame(LuaTable value)
        {
            var live=new HashSet<long>();
            foreach(var entry in value.Table("buildings"))
            {
                long id=(long)entry.Key;var row=(LuaTable)entry.Value;if((string)row.Get("state")=="destroyed")continue;live.Add(id);
                if(!buildings.TryGetValue(id,out var instance))
                {
                    if((string)row.Get("state")!="complete")continue;
                    instance=new GameObject("Building-"+id);instance.transform.SetParent(transform,false);instance.AddComponent<TownBuildingView>().Bind(catalog.Building((string)row.Get("kind")));buildings.Add(id,instance);
                }
                instance.GetComponent<TownBuildingView>().Apply(row,inspectedBuilding==id,store);
                instance.transform.localPosition=TownValues.Vector(row.Table("position"));
            }
            foreach(long id in buildings.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(buildings[id]);buildings.Remove(id);}
            live.Clear();
            foreach(var entry in value.Table("units"))
            {
                long id=(long)entry.Key;var row=(LuaTable)entry.Value;live.Add(id);var asset=ActorAsset(row);
                actors.TryGetValue(id,out var actor);
                if(!actor||actor.ModelPath!=asset.Model)
                {
                    var prefab=store.Get<GameObject>(asset.Resource);if(!prefab)continue;
                    if(actor)Remove(actor.gameObject);
                    var instance=Instantiate(prefab,transform);instance.name="Unit-"+id;actor=instance.AddComponent<TownRigView>();actor.Bind(asset.Model);actors[id]=actor;
                }
                actor.Apply(row,catalog,store);
            }
            foreach(long id in actors.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(actors[id].gameObject);actors.Remove(id);}
            Workpieces.Apply(value.Get("workpieces")as LuaTable,catalog,store,id=>buildings.TryGetValue(id,out var root)?root.GetComponent<TownBuildingView>():null);
            var atmosphere=value.Table("atmosphere");sun.color=ColorOf(atmosphere.Table("sun"));sun.intensity=TownValues.Number(atmosphere.Get("power"));
            RenderSettings.ambientLight=ColorOf(atmosphere.Table("ambient"));RenderSettings.fogColor=ColorOf(atmosphere.Table("fog"));
            float daylight=TownValues.Number(atmosphere.Get("daylight")),cloud=TownValues.Number(atmosphere.Get("cloud"));var color=sun.color;
            var light=new Vector3(Mathf.Lerp(.31f,1,daylight),Mathf.Lerp(.35f,.99f,daylight)*Mathf.Lerp(.89f,1.01f,color.g),Mathf.Lerp(.45f,.92f,daylight)*Mathf.Lerp(.79f,1.03f,color.b))*(1-.12f*cloud);
            Terrain.SetAtmosphere(TownValues.Number(value.Get("time")),light,cloud);
        }
        private static Color ColorOf(LuaTable table){var v=TownValues.Vector(table);return new Color(v.x,v.y,v.z);}
        private static void Remove(GameObject instance){if(Application.isPlaying)Destroy(instance);else DestroyImmediate(instance);}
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
            var data=(LuaTable)ExactSaveCodec.Decode(payload).Data;
            if(!(data.Get("version")is long version)||version!=1)throw new FormatException("Incompatible save version.");
            // Original RestoreSnapshot validates the candidate before swapping the live authority.
            Authority.RestoreSnapshot(payload);
            Ready=false;BundledReview=false;clock.SetPaused(false);clock.RestoreLegacySpeed(data.Table("world").Integer("speed"));Authority.SetDisplaySpeed(clock.DisplaySpeed);
            frame=ReadFrame();environmentFrame=ReadEnvironment();
            Remove(EnvironmentView.gameObject);EnvironmentView=new GameObject("OriginalEnvironment").AddComponent<TownEnvironmentView>();EnvironmentView.transform.SetParent(transform,false);
            foreach(var instance in buildings.Values)Remove(instance);buildings.Clear();foreach(var actor in actors.Values)Remove(actor.gameObject);actors.Clear();
            Remove(Workpieces.gameObject);Workpieces=new GameObject("OriginalWorkpieces").AddComponent<TownWorkpieces>();Workpieces.transform.SetParent(transform,false);
            CreateAuxiliaryViews();ReadAuxiliaryFrames();
            Remove(Terrain.gameObject);Terrain=new GameObject("OriginalTerrain").AddComponent<TownTerrainView>();Terrain.transform.SetParent(transform,false);Terrain.Bind(catalog,store);
            foreach(string path in RequiredModels(frame).Concat(EnvironmentView.RequiredModels(environmentFrame,catalog)).Concat(AuxiliaryModels()).Distinct())yield return store.LoadAsync<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())yield return store.LoadAsync<UrhoAnimationAsset>(path);
            FinishInitialize();
            if(InterfaceView)InterfaceView.LoadedCamera(data.Get("camera")as LuaTable);
            else if(CameraRig&&data.Get("camera")is LuaTable camera)CameraRig.Restore(camera);
        }
        public void LoadSlot(string slot=null)=>StartCoroutine(Guard(Load(slot)));
        public void SetPaused(bool paused)=>clock.SetPaused(paused);
        public void SetSpeed(int speed){clock.SetSpeed(speed);Authority.SetDisplaySpeed(speed);}
        private void Update()
        {
            if(!Ready||Failure!=null)return;
            try{Advance(Time.deltaTime);}catch(Exception error){Failure=error.ToString();clock.SetPaused(true);Debug.LogException(error);}
        }
        private void OnDestroy(){Widgets?.Dispose();Widgets=null;Authority?.Dispose();Authority=null;}
    }
}
