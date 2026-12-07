// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

namespace MerchantKnights.Core
{
    public interface ISaveFiles
    {
        bool Exists(string name);
        string Read(string name);
        void Write(string name,string value);
    }
    public sealed class DiskSaveFiles:ISaveFiles
    {
        private readonly string directory;
        public DiskSaveFiles(string directory){this.directory=Path.GetFullPath(directory);Directory.CreateDirectory(this.directory);}
        private string PathFor(string name){if(name.IndexOfAny(new[]{'/','\\'})>=0||name.Contains(".."))throw new ArgumentException("Invalid save filename.");return Path.Combine(directory,name);}
        public bool Exists(string name)=>File.Exists(PathFor(name));
        public string Read(string name)=>File.ReadAllText(PathFor(name),new UTF8Encoding(false,true));
        public void Write(string name,string value)
        {
            string path=PathFor(name),temporary=path+".pending";
            byte[] bytes=new UTF8Encoding(false,true).GetBytes(value);
            using(var file=new FileStream(temporary,FileMode.Create,FileAccess.Write,FileShare.None)){file.Write(bytes,0,bytes.Length);file.Flush(true);}
            // Verify before replacing the older generation; the other file stays intact.
            ExactSaveCodec.Decode(File.ReadAllText(temporary,new UTF8Encoding(false,true)));
            if(File.Exists(path))File.Replace(temporary,path,null);else File.Move(temporary,path);
        }
    }
    public sealed class SaveRead
    {
        public SaveEnvelope Envelope;public int WriteIndex=1;public bool Missing,Invalid;
    }
    public sealed class GenerationSaveStore
    {
        private readonly ISaveFiles files;
        public GenerationSaveStore(ISaveFiles files){this.files=files??throw new ArgumentNullException(nameof(files));}
        public static string Filename(string name,int index)
        {
            if(!Regex.IsMatch(name??"","^[A-Za-z0-9-]+$")||index<1||index>2)throw new ArgumentException("Invalid storage name.");
            return "river-valley-v1-"+name+"-"+index+".json";
        }
        private SaveEnvelope ReadFile(string name,int index,out bool missing)
        {
            string path=Filename(name,index);missing=!files.Exists(path);if(missing)return null;
            try{var result=ExactSaveCodec.Decode(files.Read(path));return result.Data is LuaTable?result:null;}
            catch(FormatException){return null;}catch(IOException){return null;}catch(DecoderFallbackException){return null;}
            catch(Newtonsoft.Json.JsonException){return null;}catch(OverflowException){return null;}
        }
        public SaveRead Read(string name)
        {
            var a=ReadFile(name,1,out bool ma);var b=ReadFile(name,2,out bool mb);
            if(a!=null&&(b==null||a.Generation>=b.Generation))return new SaveRead{Envelope=a,WriteIndex=2};
            if(b!=null)return new SaveRead{Envelope=b,WriteIndex=1};
            return new SaveRead{Missing=ma&&mb,Invalid=!(ma&&mb)};
        }
        public void Write(string name,object value)
        {
            if(!(value is LuaTable))throw new ArgumentException("Game storage values must be tables.");
            var prior=Read(name);if(prior.Invalid)throw new InvalidOperationException("Both save generations are unreadable; original files retained.");
            long generation=checked((prior.Envelope?.Generation??0)+1);
            string bytes=ExactSaveCodec.Encode(value,generation);
            files.Write(Filename(name,prior.WriteIndex),bytes);
            var verified=ReadFile(name,prior.WriteIndex,out _);
            if(verified==null||verified.Generation!=generation)throw new IOException("Save verification failed; preceding generation retained.");
        }
    }
}
