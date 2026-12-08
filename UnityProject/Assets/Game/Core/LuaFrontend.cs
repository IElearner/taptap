// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Globalization;
using System.Text;

namespace MerchantKnights.Core
{
    // Original menu decisions and profile defaults remain in the frozen Lua modules.
    public sealed class LuaFrontend:IDisposable
    {
        private readonly NativeLuaState vm;
        private readonly GenerationSaveStore storage;
        private readonly bool ownsVm;
        private bool presentationBinary;
        private static string Quote(string value)
        {
            string separator="=";while(value.Contains("]"+separator+"]"))separator+="=";
            return "["+separator+"[\n"+value+"]"+separator+"]";
        }
        public LuaFrontend(string verifiedBundle,string widgetAdapter,GenerationSaveStore storage)
        {
            this.storage=storage??throw new ArgumentNullException(nameof(storage));vm=new NativeLuaState();ownsVm=true;
            try{vm.Execute(verifiedBundle);Initialize(widgetAdapter);}catch{vm.Dispose();throw;}
        }
        internal LuaFrontend(NativeLuaState shared,string widgetAdapter,string interfaceAdapter,GenerationSaveStore storage)
        {
            vm=shared;this.storage=storage??throw new ArgumentNullException(nameof(storage));ownsVm=false;Initialize(widgetAdapter);
            vm.Execute("local install=(function()\n"+interfaceAdapter+"\nend)();install(__mk_frontend);return ''");
        }
        private void Initialize(string widgetAdapter)
        {
            vm.Execute("__mk_frontend=(function()\n"+widgetAdapter+"\nend)();return ''");
            foreach(string name in new[]{"profile","slots"})
            {
                var value=storage.Read(name);if(value.Invalid)vm.Execute("__mk_frontend.SeedInvalidStorage("+Quote(name)+");return ''");
                if(value.Envelope!=null)vm.Execute("__mk_frontend.SeedStorage("+Quote(name)+",require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(value.Envelope.Data))+"));return ''");
            }
        }
        public void EnablePresentationBinary(string verifiedAdapter=null)
        {
            if(verifiedAdapter!=null)vm.Execute("__mk_ui_binary=(function()\n"+verifiedAdapter+"\nend)();__mk_frontend.Binary(__mk_ui_binary.Encode);return ''");
            else vm.Execute("__mk_frontend.Binary(assert(__mk_presentation_binary,'Configure presentation transport first').Encode);return ''");
            presentationBinary=true;
        }
        private LuaTable Execute(string command)
        {
            string pending="__mk_frontend.Run(function() "+command+" end)";
            LuaTable result;
            while(true)
            {
                if(presentationBinary)
                {
                    byte[] payload=vm.ExecuteBytes(pending+";return __mk_frontend.Snapshot(true)");
                    result=payload.Length>=4&&payload[0]==77&&payload[1]==75&&payload[2]==80&&payload[3]==49
                        ?PresentationBinaryCodec.DecodeTable(payload)
                        :(LuaTable)ExactSaveCodec.Decode(System.Text.Encoding.UTF8.GetString(payload)).Data;
                }
                else result=(LuaTable)ExactSaveCodec.Decode(vm.Execute(pending+";return __mk_frontend.Snapshot()")).Data;
                if(!(result.Get("writeRequest")is LuaTable request))break;
                string failure=null;
                try{storage.Write((string)request.Get("name"),request.Get("value"));}
                catch(InvalidOperationException){failure="存档损坏，原文件已保留。";}
                catch(System.IO.IOException error){failure=error.Message.Contains("verification")?"存档校验失败，上一份进度已保留。":"无法写入存档。";}
                catch(UnauthorizedAccessException){failure="无法写入存档。";}
                pending="__mk_frontend.ResumeStorage("+(failure==null?"true":"false,"+Quote(failure))+")";
            }
            foreach(var entry in result.Table("writes"))storage.Write((string)entry.Key,entry.Value);
            return result;
        }
        private static string Numbers(float width,float height,float dpr)
        {
            if(width<=0||height<=0||dpr<=0||float.IsInfinity(width)||float.IsInfinity(height)||float.IsNaN(width)||float.IsNaN(height)||float.IsNaN(dpr)||float.IsInfinity(dpr))throw new ArgumentOutOfRangeException();
            return width.ToString("R",CultureInfo.InvariantCulture)+","+height.ToString("R",CultureInfo.InvariantCulture)+","+dpr.ToString("R",CultureInfo.InvariantCulture);
        }
        public LuaTable ReadLegacy(string first,string second)=>(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__mk_frontend.ReadLegacy("+(first==null?"nil":Quote(first))+","+(second==null?"nil":Quote(second))+"),1)")).Data;
        public LuaTable Start(float width,float height,float dpr=1)=>Execute("__mk_frontend.Start("+Numbers(width,height,dpr)+")");
        public LuaTable Resize(float width,float height,float dpr=1)=>Execute("__mk_frontend.Resize("+Numbers(width,height,dpr)+")");
        public LuaTable Event(long uid,string kind,object value=null)
        {
            if(kind!="onClick"&&kind!="onChange")throw new ArgumentException("Unknown widget event.");
            return Execute("__mk_frontend.Event("+uid.ToString(CultureInfo.InvariantCulture)+","+Quote(kind)+","+(value==null?"nil":value is string text?Quote(text):"require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(value))+")")+")");
        }
        public LuaTable Layout(LuaTable values)=>Execute("__mk_frontend.Layout(require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(values))+"))");
        public LuaTable Back()=>Execute("__mk_frontend.Back()");
        public LuaTable StartTown(float width,float height,float dpr=1)=>Execute("__mk_frontend.StartTown(__mk_presentation.State(),"+Numbers(width,height,dpr)+")");
        public LuaTable RefreshTown(LuaTable values=null)=>Execute("__mk_frontend.RefreshTown("+(values==null?"{}":"require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(values))+")")+")");
        public LuaTable ResizeTown(float width,float height,float dpr=1)=>Execute("__mk_frontend.TownResize("+Numbers(width,height,dpr)+")");
        public LuaTable TownPage(string page)=>Execute("__mk_frontend.TownPage("+Quote(page)+")");
        public LuaTable Measure(LuaTable values)=>Execute("__mk_frontend.Measure(require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(values))+"))");
        public LuaTable TownLoadedCamera(LuaTable saved=null)=>Execute("__mk_frontend.TownLoadedCamera("+(saved==null?"nil":"require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(saved))+")")+")");
        public LuaTable TownLoadFailure(string message,bool initial=false)=>Execute("__mk_frontend.TownLoadFailure("+Quote(message)+","+(initial?"true":"false")+")");
        public LuaTable SaveTown(string slot)=>Execute("__mk_frontend.TownSave("+Quote(slot)+")");
        public bool TownBlocks(float x,float y)=>vm.Execute("return __mk_frontend.TownBlocks("+x.ToString("R",CultureInfo.InvariantCulture)+","+y.ToString("R",CultureInfo.InvariantCulture)+")and'true'or'false'")=="true";
        public LuaTable TownAction(string kind,object value=null)=>Execute("__mk_frontend.TownAction("+Quote(kind)+","+(value==null?"nil":"require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(value))+")")+")");
        public LuaTable TownPointer(string kind,double x=0,double y=0,string hitKind=null,long id=0)=>Execute("__mk_frontend.TownPointer("+Quote(kind)+","+x.ToString("R",CultureInfo.InvariantCulture)+","+y.ToString("R",CultureInfo.InvariantCulture)+","+(hitKind==null?"nil":Quote(hitKind))+","+id.ToString(CultureInfo.InvariantCulture)+")");
        public LuaTable TownThoughts(LuaTable poses,LuaTable points,LuaTable camera)=>Execute("__mk_frontend.TownThoughts(require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(poses))+"),require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(points))+"),require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(camera))+"))");
        // Optional numeric-only inbound transport. The existing public API remains intact.
        private static string ThoughtDouble(double value)
        {
            if(double.IsNaN(value)||double.IsInfinity(value))throw new ArgumentOutOfRangeException(nameof(value),"Thought coordinates must be finite.");
            if(value==0&&BitConverter.DoubleToInt64Bits(value)<0)return "-0.0";
            string text=value.ToString("R",CultureInfo.InvariantCulture);
            return text.IndexOf('.')>=0||text.IndexOf('E')>=0||text.IndexOf('e')>=0?text:text+".0";
        }
        private static string ThoughtPoints(LuaTable points)
        {
            if(points==null)throw new ArgumentNullException(nameof(points));
            var text=new StringBuilder(points.Count*64+2);text.Append('{');
            foreach(var entry in points)
            {
                if(!(entry.Key is long id)||!(entry.Value is LuaTable point)||point.Count!=2||!(point.Get("x")is double x)||!(point.Get("y")is double y))throw new ArgumentException("Thought points require Int64 ids and exactly two double coordinates x/y.",nameof(points));
                text.Append('[').Append(id==long.MinValue?"(-9223372036854775807-1)":id.ToString(CultureInfo.InvariantCulture)).Append("]={x=").Append(ThoughtDouble(x)).Append(",y=").Append(ThoughtDouble(y)).Append("},");
            }
            return text.Append('}').ToString();
        }
        public LuaTable TownThoughtsFromPresentation(LuaTable points,LuaTable camera)=>Execute("__mk_frontend.TownThoughtsFromPresentation("+ThoughtPoints(points)+",require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(camera))+"))");
        public LuaTable TownMinimap()=>(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__mk_frontend.TownMinimap(),1)")).Data;
        public byte[] TownGeometry()=>vm.ExecuteBytes("return __mk_frontend.TownGeometry()");
        public LuaTable BackTown()=>Execute("__mk_frontend.BackTown()");
        public void Dispose(){if(ownsVm)vm.Dispose();}
    }
}
