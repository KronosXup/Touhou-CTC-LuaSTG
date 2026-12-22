// Compose the two HUD sheets from the local 2.01 font metrics and atlas.
// No captured game windows, installed fonts or pregenerated bitmaps are used.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {read, encode} = require('./texture.cjs');
const [input, output] = process.argv.slice(2);
const atlas = read(fs.readFileSync(path.join(input, 'font.png')));
const metrics = JSON.parse(fs.readFileSync(path.join(input, 'font.json'), 'utf8'));
const canvas = (w,h) => ({w,h,p:Buffer.alloc(w*h*4)});
const write = (file, t) => {
    const dest = path.join(output,file);
    fs.mkdirSync(path.dirname(dest), {recursive:true});
    fs.writeFileSync(dest,encode(t.w,t.h,t.p));
};

// Trim the horizontal transparent bearing but keep the shared baseline.
function glyph(ch, pt) {
    const [,u,v,w,h] = metrics[pt][ch];
    let left=w, right=-1, top=h, bottom=-1;
    for(let y=0;y<h;y++) for(let x=0;x<w;x++){
        if(atlas.p[4*((v+y)*atlas.w+u+x)+3] < 8) continue;
        left=Math.min(left,x); right=Math.max(right,x);
        top=Math.min(top,y); bottom=Math.max(bottom,y);
    }
    assert(right>=left, 'Empty glyph '+ch);
    return {u:u+left, v, w:right-left+1, top, bottom};
}
function label(dest, x, y, width, height, text, pt, tint, gap) {
    const run=[];
    let length=0, top=Infinity, bottom=-1;
    for (const ch of text) {
        if (ch===' ') { length+=Math.round(pt*.30);continue; }
        const g=glyph(ch,pt);
        run.push({...g,left:length});
        top=Math.min(top,g.top); bottom=Math.max(bottom,g.bottom);
        length+=g.w+gap;
    }
    length-=gap;
    const ink=bottom-top+1;
    // Compose at the font's native resolution, then area-filter the line.
    // Nearest-neighbour reduction can erase the cross stroke of a plus sign.
    const src=canvas(length,ink);
    for (const g of run) {
        for(let j=0;j<ink;j++) for(let i=0;i<g.w;i++) {
            const a=4*((g.v+top+j)*atlas.w+g.u+i);
            const b=4*(j*length+g.left+i);
            if(atlas.p[a+3]>src.p[b+3])atlas.p.copy(src.p,b,a,a+4);
        }
    }
    const dw=Math.min(width,length), dh=Math.min(height,ink);
    const dx=x+Math.floor((width-dw)/2), dy=y+Math.floor((height-dh)/2);
    assert(x+width<=dest.w && y+height<=dest.h);
    const pixels=fit(src,dw,dh);
    for (let j=0;j<dh;j++) for(let i=0;i<dw;i++) {
        const mix=j/Math.max(1,dh-1);
        const from=4*(j*dw+i), to=4*((dy+j)*dest.w+dx+i);
        for(let c=0;c<3;c++) {
            const scale=tint[0][c]*(1-mix)+tint[1][c]*mix;
            dest.p[to+c]=Math.round(pixels.p[from+c]*scale/255);
        }
        dest.p[to+3]=pixels.p[from+3];
    }
}
function fit(src,w,h) {
    const dst=canvas(w,h), sx=src.w/w,sy=src.h/h;
    for(let y=0;y<h;y++)for(let x=0;x<w;x++) {
        const to=4*(y*w+x);
        if (sx<=1 && sy<=1) {
            const from=4*(Math.floor((y+.5)*sy)*src.w+Math.floor((x+.5)*sx));
            src.p.copy(dst.p,to,from,from+4);
            continue;
        }
        const sums=[0,0,0];let coverage=0;
        for(let iy=Math.floor(y*sy);iy<Math.min(src.h,Math.ceil((y+1)*sy));iy++){
            for(let ix=Math.floor(x*sx);ix<Math.min(src.w,Math.ceil((x+1)*sx));ix++){
                const pos=4*(iy*src.w+ix);
                const area=(Math.min(ix+1,(x+1)*sx)-Math.max(ix,x*sx))*
                    (Math.min(iy+1,(y+1)*sy)-Math.max(iy,y*sy));
                const a=src.p[pos+3]*area;
                coverage+=a;
                for(let c=0;c<3;c++)sums[c]+=a*src.p[pos+c];
            }
        }
        if(coverage)for(let c=0;c<3;c++)dst.p[to+c]=Math.round(sums[c]/coverage);
        dst.p[to+3]=Math.round(coverage/(sx*sy));
    }
    return dst;
}
const labels=canvas(64,144);
const silver=[[244,238,249],[155,148,175]];
['Score','Graze','Point','Player','Bomb','/'].forEach((s,j)=>{
    label(labels,0,j*24,j===5?11:58,j===3||j===4?21:19,s,j===5?16:24,
          j===5?[[255,255,255],[195,195,255]]:silver,-2);
});
write('art/labels.png',labels);

const reward=canvas(256,48);
label(reward,0,0,184,23,'Spell Card Bonus !',24,[[218,218,255],[123,123,255]],-1);
const ruby=[[255,219,222],[255,124,124]];
for(let i=0;i<10;i++) label(reward,i*12,30,11,14,String(i),16,ruby,0);
label(reward,128,30,15,14,'+',16,ruby,0);
write('art/reward.png',reward);

// Original life marker from SetPlayerLifeImage. Keep its 48-pixel image exact.
const player=read(fs.readFileSync(path.join(input,'player.png')));
const hat=canvas(48,48);
assert(player.w>=240 && player.h>=48);
for(let y=0;y<48;y++){
    const row=4*(y*player.w+192);
    player.p.copy(hat.p,y*48*4,row,row+48*4);
}
write('runtime/icons/ctc.png',hat);
function sized(n) {
    const buf=fit(hat,n,n);
    return encode(n,n,buf.p);
}
const sizes=[128,64,48,32,16,20,24,40,96,256];
const head=Buffer.alloc(6+16*sizes.length);
head.writeUInt16LE(1,2);
head.writeUInt16LE(sizes.length,4);
let offset=head.length;
const icons=sizes.map((n,i)=>{
    const bytes=sized(n);
    const j=6+16*i;
    head[j]=head[j+1]=n%256;
    head.writeUInt16LE(1,j+4);
    head.writeUInt16LE(32,j+6);
    head.writeUInt32LE(bytes.length,j+8);
    head.writeUInt32LE(offset,j+12);
    offset+=bytes.length;
    return bytes;
});
fs.writeFileSync(path.join(output,'runtime/icons/ctc.ico'),Buffer.concat([head,...icons]));

// The focus indicator uses a 10x10 region at (27,27), separate from shots.
const focus = canvas(128, 64);
for (let y = 26; y < 38; y++) {
    for (let x = 26; x < 38; x++) {
        const distance = Math.hypot(x + .5 - 32, y + .5 - 32);
        const coverage = radius => Math.max(0, Math.min(1, radius + .5 - distance));
        const outer = Math.round(255 * coverage(4.75));
        const inner = Math.round(255 * coverage(2.75));
        focus.p.set([255, inner, inner, outer], (y * focus.w + x) * 4);
    }
}
write('art/focus.png', focus);
