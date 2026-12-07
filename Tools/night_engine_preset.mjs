// SPDX-License-Identifier: AGPL-3.0-only
// Read only one named engine resource. Node >=22.15 supplies the Zstd decoder.
import fs from 'node:fs';import zlib from 'node:zlib';import crypto from 'node:crypto';
const [pak,output]=process.argv.slice(2);const resource='LightGroup/Daytime.xml';if(!pak||!output)throw Error('Usage: node delivery_engine_pak_extract.mjs Data.pak output-Box.mdl');
const raw=fs.readFileSync(pak);let at=0;const u32=()=>{const n=raw.readUInt32LE(at);at+=4;return n};
if(raw.subarray(0,4).toString()!=='UZSD')throw Error('Only the observed official UZSD package is supported');at=4;
const count=u32(),packageChecksum=u32();if(count>100000)throw Error('Package index limit');let entry;
for(let i=0;i<count;i++){const end=raw.indexOf(0,at);if(end<at||end-at>4096)throw Error('Invalid package resource name');const key=raw.subarray(at,end).toString();at=end+1;const row={offset:u32(),size:u32(),checksum:u32()};if(key===resource)entry=row;}
if(!entry)throw Error('Official package lacks original LightGroup/Daytime.xml');
const mode=raw[at++],virtualBytes=u32(),dictBytes=u32();if(mode!==0||dictBytes>1048576)throw Error('Unmapped UZSD mode/dictionary');
const dictionary=raw.subarray(at,at+dictBytes);at+=dictBytes;const blocks=u32();if(blocks>100000)throw Error('Block index limit');
let packed=at+blocks*12;const pieces=[];let virtual=0;
for(let i=0;i<blocks;i++){
 const start=u32(),size=u32(),compressed=u32();if(start!==virtual||packed+compressed>raw.length)throw Error('Invalid UZSD block bounds');virtual+=size;
 if(start<entry.offset+entry.size&&start+size>entry.offset){const decoded=zlib.zstdDecompressSync(raw.subarray(packed,packed+compressed),{dictionary});if(decoded.length!==size)throw Error('Decoded block size mismatch');pieces.push(decoded.subarray(Math.max(0,entry.offset-start),Math.min(size,entry.offset+entry.size-start)));}
 packed+=compressed;
}
if(packed!==raw.length||virtual!==virtualBytes)throw Error('Package stream size mismatch');
const box=Buffer.concat(pieces);let checksum=0;for(const b of box)checksum=(b+(checksum<<6)+(checksum<<16)-checksum)>>>0;
if(box.length!==entry.size||checksum!==entry.checksum)throw Error('Original resource checksum mismatch');
const selectedSHA=crypto.createHash('sha256').update(box).digest('hex');if(selectedSHA!=='2ae2d730aab0873f14266b83809406daf94070debb447d9cf2dd31ffe2d7e8de')throw Error('Observed original daytime preset changed');
if(fs.existsSync(output)&&!fs.readFileSync(output).equals(box))throw Error('Refusing to overwrite a different extracted resource');fs.writeFileSync(output,box);
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');console.log(JSON.stringify({schema:'delivery-engine-package-extraction-1',resource,packageSHA256:sha(raw),packageChecksum,entry,mode,virtualBytes,dictBytes,blocks,sha256:sha(box),bytes:box.length,verifiedPackageStructureAndSelectedResourceChecksum:true}));
