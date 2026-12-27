const assert=require('assert'),fs=require('fs'),vm=require('vm')
const page=fs.readFileSync(__dirname+'/PokerLab-Preview.html','utf8')
const inline=page.split('<script>')[1].split('</script>')[0]
const code=inline.slice(inline.indexOf('function makeRanker()'),inline.indexOf('const odds=makeOdds(makeRanker),table='))
const cat=JSON.parse(fs.readFileSync(__dirname+'/PokerLab-Levels.json','utf8'))
assert.deepStrictEqual(JSON.parse(page.split('id="catalog">')[1].split('</script>')[0]),cat)
assert.equal(new Set(cat.routes.flatMap(r=>r.levelIds)).size,144)
assert.equal(cat.routes.flatMap(r=>r.levelIds).length,144)
assert.equal(cat.concepts.length,288)
assert(cat.levels.every(l=>l.trainingConstraints&&l.conceptIds.length))

const c=vm.runInThisContext('(function(){'+code+'; const odds=makeOdds(makeRanker);return {odds,table:makeTable(odds)}})()'),{odds:o,table:t}=c;
const calc=s=>o.calc({...s,seed:s.mc})
let modes=['any','range','known'],results=[];
for(let m of modes)for(let st of [0,3,4,5]){
 const a=t.deal(3270699,m,st),r=calc(a),count=st===0?(m==='known'?1712304:160000):r.opponents*({3:990,4:44,5:1}[st])
 assert.equal(r.n,count);assert.equal(r.counts.reduce((a,b)=>a+b),r.n)
 assert.equal(r.cats.reduce((a,b)=>a+b),r.n)
 assert.deepStrictEqual(a,t.deal(3270699,m,st))
 assert.equal(r.exact,st!==0||m==='known')
 if(!st)assert.deepStrictEqual(calc(a),r)
 if(st===3||st===4){
 let total=r.next.flat().reduce((a,b)=>a+b),avg=0
 assert.equal(total,(5-st)*r.n)
 for(const [idx,[w,d,l]] of r.next.entries())if(w+d+l){
 const nr=calc(t.update(a,'next',idx))
 assert.deepStrictEqual(nr.counts,[w,d,l]);avg+=(w+d+l)*nr.equity/total
 }
 assert.ok(Math.abs(avg-r.equity)<1e-10)
 }
 results.push([m,st,r.n,r.opponents,Math.round(r.equity*10000)/100])
}
console.log(results)
let p=t.deal(390,'any',5);p.board=[8,9,10,11,12];p.hero=[34,42]
let rr=calc(p);assert.deepStrictEqual(rr.counts,[0,990,0]);assert.equal(rr.equity,.5)
assert.equal(o.price(rr,40,33).ev,20)
assert.equal(o.price({equity:.3,margin:0,counts:[3,0,7],n:10,exact:true},40,30).action,'equal')
assert.equal(o.price({equity:.3,margin:.01,counts:[3,0,7],n:10,exact:false},40,30).action,'uncertain')
assert.throws(()=>calc({...p,hero:[7,7]}))
let classes=new Set(),counts={},tot=0
for(let j=0;j<3200;j++){
 let s=t.deal(j,modes[j%3]);
 classes.add(s.hero.slice().sort((a,b)=>a-b).join(':'));counts[s.board.length]=(counts[s.board.length]||0)+1
 for(let op of ['hero','stage','river','board','river','prices','villain']){
 let next=t.update(s,op,op==='stage'?4:op==='villain'?modes[(j+1)%3]:null)
 const k=[...next.hero,...next.board];
 assert.equal(k.length,new Set(k).size)
 if(op==='prices'){assert.deepStrictEqual(s.board,next.board);assert.equal(s.mc,next.mc)}
 if(op==='river'){assert.equal(next.board.length,5);assert.deepStrictEqual(s.hero,next.hero);assert.deepStrictEqual(s.board.slice(0,4),next.board.slice(0,4));if(s.board.length===5)assert.notEqual(s.board[4],next.board[4])}
 const z=t.showdown(next,j);
 assert.equal(new Set([...next.hero,...z.v,...z.b]).size,9)
 if(next.mode==='known')assert.deepStrictEqual(z.v,next.base[0])
 if(op==='hero')assert.deepStrictEqual(s.board,next.board)
 s=next;tot++
 }
}
console.log('random trials',tot,classes.size,counts)

{ const rank=o.score;
function five(a,b,c,d,e){
  const cards = [a,b,c,d,e], counts = new Uint8Array(13);
  const suit = Math.floor(a/13);
  let flush = true;
  for(const card of cards){ counts[card%13]++; if(Math.floor(card/13)!==suit)flush=false; }
  const sorted = [];
  for(let n=4;n>=1;n--)for(let r=12;r>=0;r--)if(counts[r]===n)sorted.push(r);
  const hi=sorted[0], next=sorted[1], num=counts[hi], num2=counts[next];
  const wheel = sorted.length===5 && hi===12 && next===3 && sorted[4]===0;
  const straight=sorted.length===5 && (wheel||hi-sorted[4]===4);
  const kind = flush&&straight?8:num===4?7:num===3&&num2===2?6:flush?5:straight?4:num===3?3:num===2&&num2===2?2:num===2?1:0;
  let result = 0;
  if(straight)result=wheel?3:hi;
  else for(const r of sorted)result=result*13+r;
  return kind*1e6+result;
}
function seven(cards){
 let best=0;
 for(let i=0;i<3;i++)for(let j=i+1;j<4;j++)for(let k=j+1;k<5;k++)for(let l=k+1;l<6;l++)for(let m=l+1;m<7;m++){
   const s=five(cards[i],cards[j],cards[k],cards[l],cards[m]); if(s>best) best=s;
 }
 return best;
}
let seed=0xab129823;
const rand=()=>{seed^=seed<<13; seed^=seed>>>17; seed^=seed<<5; return (seed>>>0)/4294967296};
const deck=Array.from({length:52},(_,i)=>i);
const n=Number(process.argv[2]||100000);
const pool=new Uint8Array(7*n), counts=new Array(9).fill(0);
function check(hand){
 const got=rank(...hand), expected=seven(hand);
 if(got!==expected)throw new Error(JSON.stringify({hand,got,expected}));
 assert(got>0 && Number.isInteger(got));
 counts[Math.floor(got/1e6)]++;
}
for(const text of ['Ac 2c 3c 4c 5c 6c 7c','Ac 2c 3c 4c 5c Kh Ks','As 2c 3d 4s 5c Jd Td','As 2c 3d 4s 5c 6d Td','As 2c 3d 4s 5c 6d 7d','As Ac Ah Kd Kh Ks 2c','Ac Ad As Ah Kd Kh Ks','Ac Ad 5c 5h 2c 2d Js','7d 7s 7c As Kh 2c 3c','Ac 2c 3c 4c 7s 5d 8c','Ac 2c 3c 4c 6c 7d 8c','Ac Kc Qc Jc Tc 6c 5c','7d 7s 7c 8s 6h 9d Td']){
  check(text.split(' ').map(c=>'cdhs'.indexOf(c[1])*13+'23456789TJQKA'.indexOf(c[0])));
}
for (let i=0;i<n;i++){
 for(let j=0;j<7;j++){
  const p=j+Math.floor(rand()*(52-j));
  [deck[j],deck[p]]=[deck[p],deck[j]];
  pool[7*i+j]=deck[j];
 }
 check(deck.slice(0,7));
}
console.log('PASS random',n,'plus 13 edge hands, categories', counts);

}
