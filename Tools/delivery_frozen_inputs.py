#!/usr/bin/env python3
"""Whitelist, archive and restore original runtime reconstruction inputs.
No credentials, private documents, authoring history, Unity, Git writes or GPU.
Default prints a reviewed plan. --pack creates deterministic LFS-sized chunks.
--restore requires a new empty destination; existing originals are never changed.
"""
import argparse,collections,gzip,hashlib,io,json,os,re,shutil,tarfile
from pathlib import Path,PurePosixPath
ROOT=Path(__file__).resolve().parents[1]
PACKAGE=ROOT/'RebuildSource/FrozenRuntime'
CHUNK=64*1024*1024
PATTERNS={
 'private-key':rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
 'github-token':rb'\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})\b',
 'aws-access-id':rb'\bAKIA[0-9A-Z]{16}\b',
 'credential-url':rb'https?://[^\s/:]{2,}:[^\s/@]{4,}@',
 'signed-auth-url':rb'(?i)(?:[?&](?:X-Amz-Signature|X-Amz-Credential|access_token|api_key)=)',
 'literal-api-secret':rb'''(?i)(?:api[_-]?key|access[_-]?token|client[_-]?secret)\s*[=:]\s*["'][A-Za-z0-9_\-]{24,}["']'''}
def sha(p):
 h=hashlib.sha256()
 with p.open('rb')as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def safe(name):
 p=PurePosixPath(name)
 if p.is_absolute()or '..'in p.parts or '\\'in name or not p.parts:raise ValueError('Unsafe path '+name)
 return p

def plan():
 private=ROOT.parent/'LegacyPrivate';legacy=private/'LegacyPublish';backup=private/'BackupBundle'
 transfer=json.loads((backup/'TRANSFER_MANIFEST.json').read_text())['files'];freeze=json.loads((ROOT/'Docs/runtime-freeze.json').read_text());entries={};raws={};filtered={};findings=[]
 def add(target,source,category,expected=None):
  safe(target);assert source.is_file()and not source.is_symlink(),'Missing or linked original '+target
  digest=sha(source)
  if expected:assert digest==expected,'Original differs '+target
  entries[target]=dict(path=target,bytes=source.stat().st_size,sha256=digest,category=category);raws[target]=source
 for name,row in sorted(transfer.items()):
  if name.startswith('LegacyPublish/assets/'):
   add(name,private/name,'frozen-runtime-asset',row['sha256']);filtered[name]=row
 for name,row in sorted(freeze.items()):
  if name.startswith('scripts/'):
   original='LegacyPublish/'+name;add(original,legacy/name,'frozen-game-lua',row if isinstance(row,str)else row['sha256']);filtered[original]=dict(bytes=entries[original]['bytes'],sha256=entries[original]['sha256'])
 name='LegacySource/tests/campaign-v1/json.lua';target='BackupBundle/'+name
 add(target,backup/name,'original-json-adapter',transfer[name]['sha256']);filtered[name]=transfer[name]
 for name in ['LICENSE','THIRD_PARTY_NOTICES.md']:add('LegacyPublish/'+name,legacy/name,'original-code-license-or-notice')
 # This inventory contains only included public runtime/script/adapter names.
 # The original full private inventory (historical blends/docs) is never copied.
 inventory=(json.dumps(dict(schema='filtered-runtime-transfer-1',sourceTransferSHA256=sha(backup/'TRANSFER_MANIFEST.json'),scope='Only original runtime assets, frozen game Lua and required JSON adapter; private original manifest excluded',files=filtered),ensure_ascii=False,indent=2)+'\n').encode()
 target='BackupBundle/TRANSFER_MANIFEST.json';entries[target]=dict(path=target,bytes=len(inventory),sha256=hashlib.sha256(inventory).hexdigest(),category='generated-filtered-transfer-inventory');raws[target]=inventory
 asset_count=sum(x['category']=='frozen-runtime-asset'for x in entries.values());script_count=sum(x['category']=='frozen-game-lua'for x in entries.values());assert asset_count==42748 and script_count==311
 for name,source in raws.items():
  if isinstance(source,bytes):data=source
  elif source.suffix.lower()in('.lua','.json','.xml','.meta','.shader','.md','.txt')or source.name=='LICENSE':data=source.read_bytes()
  else:continue
  for label,pattern in PATTERNS.items():
   if re.search(pattern,data):findings.append(dict(path=name,type=label))
 report=dict(schema='frozen-reconstruction-input-plan-1',counts=dict(files=len(entries),runtimeAssets=asset_count,frozenLua=script_count,jsonAdapters=1,licensesAndNotices=2,filteredInventories=1),uncompressedBytes=sum(x['bytes']for x in entries.values()),runtimeAssetBytes=sum(x['bytes']for x in entries.values()if x['category']=='frozen-runtime-asset'),chunkLimitBytes=CHUNK,sensitiveFindings=findings,originalTransferSHA256=sha(backup/'TRANSFER_MANIFEST.json'),freezeSHA256=sha(ROOT/'Docs/runtime-freeze.json'),excluded=['LegacySource/assets and all historical blend files','LegacyPublish/docs and private design chapters','LegacySource/docs','Handoff documents','Original full TRANSFER_MANIFEST with private/historical names','Maker credentials and SDK binaries/source/textures','Unity caches and generated Imported/Resources'],licensing='Original project AGPL code/notice retained; user-authorized frozen game runtime inputs. No ownership claim over official SDK resources; SDK package remains installed-tool prerequisite.',passed=not findings)
 return report,entries,raws

class Chunks(io.RawIOBase):
 def __init__(self,folder):self.folder=folder;self.stream=None;self.size=0;self.rows=[];self.total=0
 def writable(self):return True
 def write(self,b):
  data=memoryview(b);count=len(data)
  while data:
   if self.stream is None:
    path=self.folder/('runtime-%04d.part'%len(self.rows));self.stream=path.open('xb');self.size=0;self.rows.append(dict(file=path.name))
   n=min(len(data),CHUNK-self.size);self.stream.write(data[:n]);self.size+=n;self.total+=n;data=data[n:]
   if self.size==CHUNK:self.finish()
  return count
 def finish(self):
  if self.stream:
   path=Path(self.stream.name);self.stream.close();self.stream=None;self.rows[-1].update(bytes=path.stat().st_size,sha256=sha(path))
 def close(self):self.finish();super().close()

class Concatenated(io.RawIOBase):
 def __init__(self,paths):self.paths=iter(paths);self.stream=None
 def readable(self):return True
 def read(self,n=-1):
  if n<0:raise ValueError('Unbounded archive read refused')
  parts=[];left=n
  while left:
   if self.stream is None:
    try:self.stream=next(self.paths).open('rb')
    except StopIteration:break
   b=self.stream.read(left)
   if not b:self.stream.close();self.stream=None;continue
   parts.append(b);left-=len(b)
  return b''.join(parts)

def pack(report,entries,raws):
 assert report['passed'],'Sensitive filename/type findings require review before packaging'
 if(PACKAGE/'manifest.json').exists():
  old=json.loads((PACKAGE/'manifest.json').read_text());assert old['entries']==[entries[k]for k in sorted(entries)],'Existing frozen package differs; use a new version directory, never overwrite it'
  verify(PACKAGE);print(json.dumps(dict(reused=True,files=len(entries),chunks=len(old['chunks']))));return
 PACKAGE.mkdir(parents=True,exist_ok=True)
 assert not list(PACKAGE.glob('*.part')),'Partial archive present; preserve/inspect before retry, do not overwrite'
 (PACKAGE/'.gitattributes').write_text('* -text\n*.part filter=lfs diff=lfs merge=lfs -text\n')
 chunks=Chunks(PACKAGE)
 with gzip.GzipFile(fileobj=chunks,mode='wb',filename='',compresslevel=1,mtime=0)as compressed:
  with tarfile.open(fileobj=compressed,mode='w|',format=tarfile.PAX_FORMAT)as archive:
   for name in sorted(entries):
    row=entries[name];info=tarfile.TarInfo(name);info.size=row['bytes'];info.mode=0o644;info.mtime=0;info.uid=info.gid=0;info.uname=info.gname=''
    source=raws[name]
    with (io.BytesIO(source)if isinstance(source,bytes)else source.open('rb'))as f:archive.addfile(info,f)
 chunks.close();review=[]
 for name,row in sorted(entries.items()):
  if row['category']in('frozen-game-lua','original-json-adapter','original-code-license-or-notice'):
   destination=PACKAGE/'ReviewCode'/name;destination.parent.mkdir(parents=True,exist_ok=True);source=raws[name];shutil.copyfile(source,destination)
   review.append(dict(path=destination.relative_to(PACKAGE).as_posix(),originalEntry=name,sha256=row['sha256']))
 manifest=dict(reviewCopies=review,schema='frozen-runtime-reconstruction-package-1',format='deterministic gzip level1 over sorted POSIX tar; ordered chunks, each <=64MiB',plan=report,entries=[entries[k]for k in sorted(entries)],chunks=chunks.rows,compressedBytes=chunks.total,finalUnityRuntime=False,credentialsIncluded=False,privateDocumentsIncluded=False,legacyAuthoringHistoryIncluded=False)
 (PACKAGE/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(dict(packed=True,files=len(entries),chunks=len(chunks.rows),bytes=chunks.total)))

def verify(package):
 m=json.loads((package/'manifest.json').read_text())
 for row in m.get('reviewCopies',[]):
  safe(row['path']);assert sha(package/row['path'])==row['sha256'],'Readable code mirror differs '+row['path']
 for row in m['chunks']:
  safe(row['file']);p=package/row['file'];assert p.is_file()and p.stat().st_size==row['bytes']and sha(p)==row['sha256'],'Missing/different archive or LFS pointer '+row['file']
 return m

def restore(package,target):
 m=verify(package);target=target.resolve();assert not target.exists()or not any(target.iterdir()),'Restore requires a new empty destination'
 target.mkdir(parents=True,exist_ok=True);expected={r['path']:r for r in m['entries']};seen=set()
 for name in expected:safe(name)
 reader=Concatenated([package/r['file']for r in m['chunks']])
 with gzip.GzipFile(fileobj=reader,mode='rb')as decompressed:
  with tarfile.open(fileobj=decompressed,mode='r|')as archive:
   for info in archive:
    name=info.name;safe(name);assert info.isfile()and name in expected and name not in seen,'Unexpected/non-regular/duplicate archive entry '+name
    row=expected[name];assert info.size==row['bytes'],'Archive size mismatch '+name
    output=target/name;output.parent.mkdir(parents=True,exist_ok=True);digest=hashlib.sha256();size=0
    with archive.extractfile(info)as source,output.open('xb')as dest:
     for b in iter(lambda:source.read(1024*1024),b''):dest.write(b);digest.update(b);size+=len(b)
    assert size==row['bytes']and digest.hexdigest()==row['sha256'],'Restored SHA mismatch '+name;seen.add(name)
 assert seen==set(expected),'Archive missing expected entries'
 result=dict(schema='frozen-runtime-restoration-1',passed=True,files=len(seen),bytes=sum(x['bytes']for x in expected.values()),manifestSHA256=sha(package/'manifest.json'),sourcePackage=package.relative_to(ROOT).as_posix()if package.is_relative_to(ROOT)else package.name,destination=str(target),UnityLaunched=False,GPU=False,existingOriginalsChanged=False)
 (target/'RESTORATION.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result));return result

def main():
 p=argparse.ArgumentParser(description=__doc__);mode=p.add_mutually_exclusive_group();mode.add_argument('--pack',action='store_true');mode.add_argument('--verify',action='store_true');mode.add_argument('--restore',type=Path);p.add_argument('--package',type=Path,default=PACKAGE);a=p.parse_args()
 if a.verify:m=verify(a.package);print(json.dumps(dict(verified=True,files=len(m['entries']),chunks=len(m['chunks']))));return
 if a.restore:restore(a.package,a.restore);return
 report,entries,raws=plan();(ROOT/'Docs/validation/delivery-frozen-input-plan.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(json.dumps(report,ensure_ascii=False))
 if a.pack:pack(report,entries,raws)
if __name__=='__main__':main()
