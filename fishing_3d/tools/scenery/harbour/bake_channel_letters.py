"""Offline Noto Sans CJK KR Bold, OFL lettering bake; no font shipped.
Usage: python bake_channel_letters.py /usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc output.gd
Requires Pillow/numpy/scipy. Bake exact 192px em, 5px outline expansion, except 3px for dense syllables 솔/협;
the actual glyph union, not a font triangulation with self-intersections.
"""
import base64, hashlib, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, maximum_filter, label
font_path=Path(sys.argv[1])
font=ImageFont.truetype(str(font_path),192,index=1)
assert font.getname()==('Noto Sans CJK KR','Bold'),font.getname()
lines=[]
for text in ('솔바람항 위판장','솔바람 수협'):
    im=Image.new('L',(int(font.getlength(text))+60,300),0)
    ImageDraw.Draw(im).text((30,10),text,font=font,fill=255)
    a=np.array(im)>=128
    dist=distance_transform_edt(~a)
    a=dist<=5
    # 솔 has six closely stacked horizontal strokes; a uniform 5px
    # thickening closes its ㄹ. Preserve the first syllable's inner spaces.
    boundary=30+round(font.getlength("솔"))
    a[:,:boundary]=dist[:,:boundary]<=3
    if text.endswith("협"):
        boundary=30+round(font.getlength(text[:-1]))
        a[:,boundary:]=dist[:,boundary:]<=3
    yy,xx=np.nonzero(a);a=a[yy.min():yy.max()+1,xx.min():xx.max()+1]
    h,w=a.shape
    d=distance_transform_edt(a);ridge=(d==maximum_filter(d,3))&(d>0)
    widths=2*d[ridge]*.66/h
    # Local width estimates at all discrete medial ridges, including corners;
    # the p10 deliberately measures low-width principal strokes, not extrema
    # at polygon tips/chamfers. Preserve connected components / counters.
    print(text,'size',w,h,'world width',w/h*.66,'p10',np.quantile(widths,.1),'p50',np.median(widths),'min',min(widths),'components',label(a)[1],flush=True)
    data=base64.b64encode(np.packbits(a,axis=None,bitorder='little').tobytes()).decode()
    if len(sys.argv)>3:
        dest=Path(sys.argv[3]);dest.mkdir(parents=True,exist_ok=True)
        Image.fromarray(np.uint8(~a)*255).save(dest/("hall-glyph.png" if "위판장" in text else "cooperative-glyph.png"))
    lines.append(f'\t"{text}": [{w}, {h}, "{data}"],')
p=Path(sys.argv[2])
template=p.read_text() if p.exists() else ''
assert '# BEGIN BAKED' in template and '# END BAKED' in template
p.write_text(template.split('# BEGIN BAKED')[0]+'# BEGIN BAKED\nconst MASKS:={\n'+'\n'.join(lines)+'\n}\n# END BAKED'+template.split('# END BAKED')[1])
print('font SHA256',hashlib.sha256(font_path.read_bytes()).hexdigest(),flush=True)
