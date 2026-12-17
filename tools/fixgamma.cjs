const {decode,encode}=require('./texture.cjs'),fs=require('node:fs'),path=require('node:path');
const [input,out]=process.argv.slice(2);
fs.mkdirSync(out,{recursive:true});
for(const name of fs.readdirSync(input)){
 const b=fs.readFileSync(path.join(input,name));
 const {p,w,h}=decode(b,b[25]!==6&&!b.includes(Buffer.from('tRNS')));
 fs.writeFileSync(path.join(out,name),encode(w,h,p));
}
