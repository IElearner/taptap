// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Globalization;

namespace MerchantKnights.Core
{
    // Original menu decisions and profile defaults remain in the frozen Lua modules.
    public sealed class LuaFrontend:IDisposable
    {
        private readonly NativeLuaState vm;
        private readonly GenerationSaveStore storage;
        private static string Quote(string value)
        {
            string separator="=";while(value.Contains("]"+separator+"]"))separator+="=";
            return "["+separator+"[\n"+value+"]"+separator+"]";
        }
        public LuaFrontend(string verifiedBundle,string widgetAdapter,GenerationSaveStore storage)
        {
            this.storage=storage??throw new ArgumentNullException(nameof(storage));vm=new NativeLuaState();
            try
            {
                vm.Execute(verifiedBundle);vm.Execute("__mk_frontend=(function()\n"+widgetAdapter+"\nend)();return ''");
                foreach(string name in new[]{"profile","slots"})
                {
                    var value=storage.Read(name);if(value.Invalid)throw new FormatException("Unreadable "+name+" generations; files retained.");
                    if(value.Envelope!=null)vm.Execute("__mk_frontend.SeedStorage("+Quote(name)+",require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(value.Envelope.Data))+"));return ''");
                }
            }
            catch{vm.Dispose();throw;}
        }
        private LuaTable Execute(string command)
        {
            var result=(LuaTable)ExactSaveCodec.Decode(vm.Execute(command+";return __mk_frontend.Snapshot()")).Data;
            foreach(var entry in result.Table("writes"))storage.Write((string)entry.Key,entry.Value);
            return result;
        }
        private static string Numbers(float width,float height,float dpr)
        {
            if(width<=0||height<=0||dpr<=0||float.IsInfinity(width)||float.IsInfinity(height)||float.IsNaN(width)||float.IsNaN(height)||float.IsNaN(dpr)||float.IsInfinity(dpr))throw new ArgumentOutOfRangeException();
            return width.ToString("R",CultureInfo.InvariantCulture)+","+height.ToString("R",CultureInfo.InvariantCulture)+","+dpr.ToString("R",CultureInfo.InvariantCulture);
        }
        public LuaTable Start(float width,float height,float dpr=1)=>Execute("__mk_frontend.Start("+Numbers(width,height,dpr)+")");
        public LuaTable Resize(float width,float height,float dpr=1)=>Execute("__mk_frontend.Resize("+Numbers(width,height,dpr)+")");
        public LuaTable Event(long uid,string kind,string value=null)
        {
            if(kind!="onClick"&&kind!="onChange")throw new ArgumentException("Unknown widget event.");
            return Execute("__mk_frontend.Event("+uid.ToString(CultureInfo.InvariantCulture)+","+Quote(kind)+","+(value==null?"nil":Quote(value))+")");
        }
        public LuaTable Layout(LuaTable values)=>Execute("__mk_frontend.Layout(require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(values))+"))");
        public LuaTable Back()=>Execute("__mk_frontend.Back()");
        public void Dispose()=>vm.Dispose();
    }
}
