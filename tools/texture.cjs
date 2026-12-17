// Reproduce the display transform used by the v2.01 art. Only PNGs that specify gAMA=0.22727 need it.
// Remove metadata from the packed copies after storing the corrected sRGB values.
const z=require('node:zlib');
function chunk(key,data) {
 const buf=Buffer.alloc(12+data.length);
 buf.writeUInt32BE(data.length,0);buf.write(key,4);data.copy(buf,8);
 buf.writeUInt32BE(z.crc32(buf.subarray(4,-4)),buf.length-4); return buf
}
function encode(w,h,pixels) {
 const ihdr=Buffer.alloc(13);ihdr.writeUInt32BE(w);ihdr.writeUInt32BE(h,4);ihdr[8]=8;ihdr[9]=6;
 const rows=Buffer.alloc((w*4+1)*h);
 for(let y=0;y<h;y++)pixels.copy(rows,y*(w*4+1)+1,y*w*4,(y+1)*w*4);
 return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',ihdr),chunk('IDAT',z.deflateSync(rows,{level:8})),chunk('IEND',Buffer.alloc(0))])
}
function paeth(a,b,c) {
 const x=Math.abs(b-c),y=Math.abs(a-c),q=Math.abs(a+b-2*c);
 return x<=y&&x<=q?a:y<=q?b:c
}
function read(src) {
 let h,gamma,pal,tr,blocks=[];
 for(let i=8;i<src.length;) {
   const n=src.readUInt32BE(i),s=src.toString('ascii',i+4,i+8),b=src.subarray(i+8,i+n+8);
   if(s==='IHDR')h=b;
   if(s==='gAMA')gamma=b.readUInt32BE();
   if(s==='IDAT')blocks.push(b);
   if(s==='PLTE')pal=b;
   if(s==='tRNS')tr=b;
   i+=n+12
 }
 const w=h.readUInt32BE(),height=h.readUInt32BE(4),bits=h[8],type=h[9],stride=({2:3,3:1,6:4})[type];
 if(!stride||h[12]||bits>8||bits<1)throw Error('Unsupported PNG');
 const pitch=Math.ceil(bits*w*stride/8),p=Buffer.alloc(w*height*4),srcRows=z.inflateSync(Buffer.concat(blocks));
 let prev=Buffer.alloc(pitch),index=0;
 for(let y=0;y<height;y++) {
  const filter=srcRows[index++],row=srcRows.subarray(index,index+pitch);index+=pitch;
  if(filter>4)throw Error('Invalid PNG filter');
  for(let i=0;i<pitch;i++) {
   const x=i>=stride?row[i-stride]:0,b=prev[i],d=i>=stride?prev[i-stride]:0;
   row[i]+=filter===0?0:filter===1?x:filter===2?b:filter===3?(x+b)>>1:paeth(x,b,d)
  }
  for(let i=0;i<w;i++) {
   const k=(y*w+i)*4,di=type===3?((row[i*bits>>3]>>(8-bits-i*bits%8))&((1<<bits)-1)):0;
   const rgb=type===3?pal:row,off=type===3?3*di:i*stride;
   p[k]=rgb[off];p[k+1]=rgb[off+1];p[k+2]=rgb[off+2];p[k+3]=type===6?rgb[off+3]:(tr?.[di]??255);
  }
  prev=row
 }
 return {w,h:height,p,gamma}
}
function decode(src,black) {
 const tex=read(src),{p,gamma}=tex;
 if(gamma!==22727&&!black)return tex;
 for(let k=0;k<p.length;k+=4) {
   if(black&&!(p[k]|p[k+1]|p[k+2]))p[k+3]=0;
   if(gamma===22727)for(let j=k;j<k+3;j++)p[j]=Math.round(p[j]*p[j]/255)
 }
 return tex
}
module.exports={encode,decode,read};
