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
        public bool Ready{get;private set;}public string Failure{get;private set;}
        public int BuildingCount=>buildings.Count;public int ActorCount=>actors.Count;
        public long Tick=>frame==null?0:frame.Integer("tick");
        public TownTerrainView Terrain{get;private set;}
        public LuaAuthority Authority{get;private set;}
        private TownAssetCatalog catalog;private readonly TownAssetStore store=new TownAssetStore();private readonly SimulationClock clock=new SimulationClock();
        private readonly Dictionary<long,GameObject> buildings=new Dictionary<long,GameObject>();
        private readonly Dictionary<long,TownRigView> actors=new Dictionary<long,TownRigView>();
        private readonly HashSet<string> requested=new HashSet<string>();
        private LuaTable frame;private Light sun;private bool editorSynchronous;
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
            Authority.EnablePresentation(Resources.Load<TextAsset>("LegacyPresentation.lua").text);Authority.ConfigurePresentation(catalog.SkeletonMetadata);
            Authority.NewGame(Mode,Difficulty,Seed);Authority.SetDisplaySpeed(1);Authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);
            Terrain=new GameObject("OriginalTerrain").AddComponent<TownTerrainView>();Terrain.transform.SetParent(transform,false);Terrain.Bind(catalog,store);
            sun=new GameObject("Sun").AddComponent<Light>();sun.transform.SetParent(transform,false);sun.type=LightType.Directional;
            sun.transform.rotation=Quaternion.LookRotation(new Vector3(.35f,-1,-.45f));sun.shadows=LightShadows.Soft;
            RenderSettings.ambientMode=AmbientMode.Flat;
            frame=ReadFrame();
        }
        public IEnumerator Initialize()
        {
            CreateAuthority();
            foreach(var entry in catalog.Materials)yield return store.LoadAsync<Material>(entry.Resource);
            foreach(string path in RequiredModels(frame).Distinct())yield return store.LoadAsync<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())yield return store.LoadAsync<UrhoAnimationAsset>(path);
            FinishInitialize();
        }
        public void InitializeSynchronously()
        {
            editorSynchronous=true;CreateAuthority();
            foreach(var entry in catalog.Materials)store.Load<Material>(entry.Resource);
            foreach(string path in RequiredModels(frame).Distinct())store.Load<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())store.Load<UrhoAnimationAsset>(path);
            FinishInitialize();
        }
        private void FinishInitialize()
        {
            Terrain.Apply(Authority.TerrainGeometry());ApplyFrame(frame);
            if(CameraRig!=null&&frame.Table("buildings").Count>0)CameraRig.FocusBuilding((LuaTable)frame.Table("buildings").OrderBy(x=>(long)x.Key).First().Value);
            Ready=true;Debug.Log("TOWN_READY buildings="+BuildingCount+" actors="+ActorCount+" terrainVertices="+Terrain.VertexCount+" tick="+Tick);
        }
        private LuaTable ReadFrame()=>(LuaTable)ExactSaveCodec.Decode(Authority.PresentationFrame(clock.Accumulator/SimulationClock.WallStepSeconds,clock.Paused)).Data;
        private IEnumerable<string> RequiredModels(LuaTable value)
        {
            foreach(LuaTable row in value.Table("buildings").Values)if((string)row.Get("state")=="complete")yield return catalog.Building((string)row.Get("kind")).Exterior;
            foreach(LuaTable row in value.Table("units").Values)yield return ActorAsset(row).Resource;
        }
        private TownActorAsset ActorAsset(LuaTable row)
        {
            string model=(string)row.Table("animation").Get("model");
            var actor=catalog.Actor((string)row.Get("role"),row.Get("buildingKind")as string);
            if(actor.Model==model)return actor;
            return catalog.Actors.FirstOrDefault(x=>x.Model==model)??throw new InvalidOperationException("Alternate original model is not registered: "+model);
        }
        private IEnumerable<string> RequiredAnimations(LuaTable value)
        {
            foreach(LuaTable row in value.Table("units").Values)foreach(LuaTable layer in row.Table("animation").Table("layers").Values)yield return catalog.Animation((string)layer.Get("file"));
        }
        public void Advance(double seconds)
        {
            if(!Ready)throw new InvalidOperationException("Town is not ready.");
            int steps=clock.Advance(seconds,()=>Authority.Step());frame=ReadFrame();
            foreach(string path in RequiredModels(frame).Distinct())if(!store.Get<GameObject>(path))Request<GameObject>(path);
            foreach(string path in RequiredAnimations(frame).Distinct())if(!store.Get<UrhoAnimationAsset>(path))Request<UrhoAnimationAsset>(path);
            ApplyFrame(frame);if(steps>0)Terrain.Apply(Authority.TerrainGeometry());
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
                long id=(long)entry.Key;var row=(LuaTable)entry.Value;live.Add(id);
                if(!buildings.TryGetValue(id,out var instance))
                {
                    if((string)row.Get("state")!="complete")continue;
                    var prefab=store.Get<GameObject>(catalog.Building((string)row.Get("kind")).Exterior);if(!prefab)continue;
                    instance=Instantiate(prefab,transform);instance.name="Building-"+id;buildings.Add(id,instance);
                }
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
            var atmosphere=value.Table("atmosphere");sun.color=ColorOf(atmosphere.Table("sun"));sun.intensity=TownValues.Number(atmosphere.Get("power"));
            RenderSettings.ambientLight=ColorOf(atmosphere.Table("ambient"));RenderSettings.fogColor=ColorOf(atmosphere.Table("fog"));
            float daylight=TownValues.Number(atmosphere.Get("daylight")),cloud=TownValues.Number(atmosphere.Get("cloud"));var color=sun.color;
            var light=new Vector3(Mathf.Lerp(.31f,1,daylight),Mathf.Lerp(.35f,.99f,daylight)*Mathf.Lerp(.89f,1.01f,color.g),Mathf.Lerp(.45f,.92f,daylight)*Mathf.Lerp(.79f,1.03f,color.b))*(1-.12f*cloud);
            Terrain.SetAtmosphere(TownValues.Number(value.Get("time")),light,cloud);
        }
        private static Color ColorOf(LuaTable table){var v=TownValues.Vector(table);return new Color(v.x,v.y,v.z);}
        private static void Remove(GameObject instance){if(Application.isPlaying)Destroy(instance);else DestroyImmediate(instance);}
        public void SetPaused(bool paused)=>clock.SetPaused(paused);
        public void SetSpeed(int speed){clock.SetSpeed(speed);Authority.SetDisplaySpeed(speed);}
        private void Update()
        {
            if(!Ready||Failure!=null)return;
            try{Advance(Time.deltaTime);}catch(Exception error){Failure=error.ToString();clock.SetPaused(true);Debug.LogException(error);}
        }
        private void OnDestroy(){Authority?.Dispose();Authority=null;}
    }
}
