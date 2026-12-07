// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // Opt-in player check. Ordinary launches never run this path or overwrite a personal slot.
    public sealed class TownPlayerCheck:MonoBehaviour
    {
        private IEnumerator Start()
        {
            string output=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-check=",StringComparison.Ordinal));
            if(output==null)yield break;output=output.Substring("--town-check=".Length);
            var session=GetComponent<TownSession>();double deadline=Time.realtimeSinceStartupAsDouble+180;
            while(!session.Ready&&session.Failure==null&&Time.realtimeSinceStartupAsDouble<deadline)yield return null;
            string result;
            try
            {
                if(!session.Ready||session.Failure!=null)throw new InvalidOperationException(session.Failure??"Town initialization timed out.");
                session.SetPaused(true);session.SetPaused(false);
                long start=session.Tick;for(int i=0;i<100;i++)session.Advance(.1);session.SetPaused(true);session.Authority.Check();
                if(session.Tick!=start+100||session.BuildingCount!=4||session.ActorCount!=9||session.GetComponentsInChildren<SkinnedMeshRenderer>().Length<9)throw new InvalidOperationException("Live town integration counts failed.");
                var data=(LuaTable)ExactSaveCodec.Decode(session.Authority.Snapshot()).Data;var world=data.Table("world");
                result="{\"passed\":true,\"tick\":"+session.Tick+",\"buildings\":"+session.BuildingCount+",\"actors\":"+session.ActorCount+",\"terrainVertices\":"+session.Terrain.VertexCount+",\"sourceSeed\":"+world.Integer("seed")+",\"fullMigrationAccepted\":false}\n";
                Debug.Log("TOWN_PLAYER_CHECK_PASS "+result);
            }
            catch(Exception error){result="{\"passed\":false,\"error\":"+Newtonsoft.Json.JsonConvert.ToString(error.ToString())+"}\n";Debug.LogException(error);}
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(output)));File.WriteAllText(output,result);Application.Quit(result.Contains("\"passed\":true")?0:1);
        }
    }
}
