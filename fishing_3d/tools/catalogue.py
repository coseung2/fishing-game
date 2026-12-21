"""python -I -X utf8 catalogue.py CACHE; retain save slots, never reorder old scans."""
import sys,json,pathlib,shutil,re
r=pathlib.Path(__file__).resolve().parents[1];cache=pathlib.Path(sys.argv[1]);rows=json.loads((cache/'worldfish/manifest.json').read_text());cat=json.loads((r/'catalog.json').read_text());legacy=cat[:15];old=cat[15:];cat=legacy[:]
names='갈라테아첨치|긴코창꼬치|보우핀|등목어|대서양늑대고기|팽투스|손도끼고기|흰점복|광대쥐치|삼발이고기|금눈돔|베타|북극대구|무명갈전갱이|금붕어|백상아리|검은지느러미빙어|실나비고기|가물치|바이퍼피시|나폴레옹피시|토끼고기|주름상어|대서양청어|만새기|심해꼬리민태|잉어|제브라다니오|유럽농어|가시복|파타고니아이빨고기|대왕바리|강꼬치고기|날치|대서양대구|뱀상어|코끼리코고기|포트잭슨상어|초롱아귀|점해마|대서양넙치|오렌지러피|다뉴브연어|벨루가철갑상어|그리드아이|돛새치|가다랑어|붉평치|나일농어|실러캔스|긴코가아|블루길|아귀|청줄퉁돔|머리대구|통안어|청새치|신호등고기|제브라시클리드|보에세마니무지개어|큰입배스|마귀상어|대왕쥐가오리|개복치|민무늬까치상어|점샛비늘치|호주폐어|붉은이빨쥐치|무지개송어|홍연어|배럴아이|나일틸라피아|자이언트구라미|노란거북복|남극암치|참돔|메콩대왕메기|블루탱|네온테트라|유럽퍼치|제비활치|구피|미시시피주걱철갑상어|세네갈비처|황제엔젤피시|청새리상어|서아프리카폐어|블롭피시|쏠배감펭|담수엔젤피시|붉은피라냐|리갈엔젤피시|날새기|가시가오리|산갈치|고래상어|로치|대서양연어|갈색송어|북극곤들매기|유럽정어리|아시아아로와나|대서양고등어|터봇|황금볼락|유럽메기|그린란드상어|금빛도미|꼬치고기|큰귀상어|보아드래곤피시|블루디스커스|만다린피시|자주복|황다랑어|그레일링|대리석전기가오리|물총고기|황새치|깃대돔|옐로탱'.split('|')
assert len(names)==len(rows)==121 and rows[26]['id']=='cyprinus_carpio'
slots={26:1,28:3,68:4,90:5,101:6,76:7,108:8,77:9,99:11,34:12,40:13,106:14}
for i,x in enumerate(rows):
 z=x['zone'];m=float(x['max_length_cm']); idx=slots.get(i); site=13 if z in ['abyss','midnight','twilight'] else 7 if z=='reef' else [3,8,12,10][i%4]
 if z=='freshwater':site=5 if i in [3,11,27,36,48,58,59,66,71,72,78,81,83,86,89,111] else [0,2,4][i%3]
 if i in [42,98,115]:site=1
 if i in [12,16,74]:site=10
 if i in [69,97]:site=11
 if i in [117,93]:site=6
 if idx is None:
  d=dict(species_id=x['id'],name=names[i],sites=[site],color='#86b6b1',baits=[['worm','shrimp','lure'][i%3]],depth_min=x['depth_min_m'] or 0,depth_max=x['depth_max_m'] or 10,difficulty=min(55,13+int(m**.5*2.1)),speed=1.+i%7*.12,pattern=['steady','dive','dash','pattern_shift'][i%4],rarity='rare' if m>180 or site==13 else ('uncommon' if m>60 else 'common'),length_cm=round(min(180,m*.68),2),mass_factor=.009+(.001*(i%5)),form=4)
  cat.append(d)
 else:d=cat[idx]
 d.update(pack=x['id'],scientific=x['scientific'],asset_status='world_fish_cc0',max_cm=m)
 if idx in (9,14):d['name']=names[i]
seen={x['pack'] for x in cat if 'pack'in x}; assert len(seen)==121
info=json.loads((r.parent/'docs/ffish-cc0.json').read_text());(r/'specimens').mkdir(exist_ok=True)
scans=[]
for p in sorted((cache/'samples').glob('*.bin')):
 if not p.with_suffix('.sha').exists():continue
 k=p.stem;title=info[k][0];shutil.copyfile(p,r/'specimens'/p.name);scans.append(dict(uid=k,title=title,sha256=p.with_suffix('.sha').read_text()))
 for token,idx in [('68c19a6aa4224866a4f4674fbbf03eba',0),('c7b7b06dcd864db6843f8d2b3bee3f8a',2)]:
  if k==token:cat[idx]['scan']=k;cat[idx]['asset_status']='ffish_cc0'
 if 'smelt' in title.lower() and 'scan' not in cat[10]:cat[10]['scan']=k;cat[10]['asset_status']='ffish_cc0'
assert all(a['species_id']==b['species_id'] for a,b in zip(old,cat[15:]))
for name,val in [('catalog.json',cat),('specimens/index.json',scans),('../docs/worldfish-sources.json',[{k:x[k] for k in ['id','scientific','sha256','revision','file_name']} for x in rows])]: (r/name).write_text(json.dumps(val,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print(len(cat),len(scans))
