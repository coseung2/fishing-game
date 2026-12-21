"""Packs the bark and understory textures the game loads.

    python textures.py <originals> <assets/photoreal/trees> <assets/photoreal/understory>
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

SRC, TREES, UNDER = sys.argv[1:4]
for name, scan, tex in [('bark_pine', 'pine_sapling_medium', 'pine_sapling_medium_bark'), ('bark_fir', 'fir_tree_01', 'fir_tree_01_bark'),
                        ('trunk_fir_a', 'fir_tree_01', 'fir_tree_01_trunk_a'), ('trunk_fir_b', 'fir_tree_01', 'fir_tree_01_trunk_b'),
                        ('bark_broad_a', 'tree_small_02', 'tree_small_02'), ('twig_broad_a', 'tree_small_02', 'tree_small_02_branch'),
                        ('bark_broad_b', 'island_tree_01', 'island_tree_01')]:
    for a, b in (('diff', 'color'), ('nor_gl', 'normal')):
        path = f'{SRC}/trees/{scan}/textures/{tex}_{a}_1k.jpg'
        Image.open(path).convert('RGB').save(f'{TREES}/{name}_{b}.webp', quality=90)
os.makedirs(UNDER, exist_ok=True)
for scan in ['grass_medium_02', 'fern_02', 'shrub_01', 'shrub_02', 'shrub_03', 'weed_plant_02', 'tree_stump_01', 'tree_stump_02', 'root_cluster_01', 'dry_branches_medium_01']:
    base = f'{SRC}/plants/{scan}/textures/{scan}'; im = Image.open(base+'_diff_1k.jpg').convert('RGB')
    cut = next((base+'_alpha_1k.'+e for e in ('png', 'jpg') if os.path.exists(base+'_alpha_1k.'+e)), None)
    if cut:
        a = Image.open(cut).convert('L').resize(im.size); rgb = np.asarray(im, np.float32); w = (np.asarray(a, np.float32)/255.)[..., None]
        w = np.where(w > .9, w, 0); out = rgb.copy(); have = w[..., 0] > 0; fill = rgb*w
        for r in (2, 4, 8, 16, 32):  # leaf colour runs out under the cut edge
            f = np.asarray(Image.fromarray(fill.clip(0, 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(r)), np.float32)
            k = np.asarray(Image.fromarray((w[..., 0]*255).astype(np.uint8)).filter(ImageFilter.BoxBlur(r)), np.float32)/255.
            new = (~have) & (k > .02); out[new] = (f[new]/k[new][:, None]).clip(0, 255); have |= new
        im = Image.merge('RGBA', (*Image.fromarray(out.astype(np.uint8)).split(), a))
    if scan == 'shrub_01':
        # The scan's sheet has offcuts lying against the leaves: keep each leaf's own outline.
        a = np.asarray(im).copy(); h, w = a.shape[:2]; keep = np.zeros((h, w), bool)
        for u0, v0, u1, v1 in [(.05, .075, .21, .30), (.015, .585, .25, .90), (.21, .41, .47, .78), (.445, .02, .683, .355), (.717, .395, .922, .71)]:
            y, x = np.mgrid[int(v0*h):int(v1*h), int(u0*w):int(u1*w)]; t = (y/h-v0)/(v1-v0); s = np.abs((x/w-u0)/(u1-u0)*2-1)
            wide = np.minimum(np.minimum(1.0, 1.75*np.power(t, .8)+.05), np.maximum((.93-t)*3.6, .07)); keep[y, x] = s < wide
        a[..., 3] = np.where(keep, a[..., 3], 0); im = Image.fromarray(a)
    if scan == 'shrub_01':  # its yellowed leaves lie dead on the ground: dry them out
        px = np.asarray(im, np.float32).copy(); lum = px[..., :3]@np.array([.3, .59, .11], np.float32)
        px[..., :3] = (px[..., :3]*.42+lum[..., None]*np.array([.62, .42, .25], np.float32)*.95)*.82
        im = Image.fromarray(px.clip(0, 255).astype(np.uint8), im.mode)
    im.save(f'{UNDER}/{scan}_color.webp', quality=92, exact=True)
    Image.open(base+'_nor_gl_1k.jpg').convert('RGB').save(f'{UNDER}/{scan}_normal.webp', quality=92)
for scan in ['rock_moss_set_01', 'rock_moss_set_02', 'namaqualand_boulder_04', 'namaqualand_boulder_06', 'namaqualand_stones_01', 'namaqualand_rocks_01']:
    base = f'{SRC}/rocks/{scan}/textures/{scan}'
    for a, b in (('diff', 'color'), ('nor_gl', 'normal'), ('arm', 'arm')):
        if os.path.exists(f'{base}_{a}_2k.jpg'): Image.open(f'{base}_{a}_2k.jpg').convert('RGB').save(f'{UNDER}/{scan}_{b}.webp', quality=90)
    if os.path.exists(f'{base}_rough_2k.jpg'):
        r = Image.open(f'{base}_rough_2k.jpg').convert('L')
        Image.merge('RGB', (Image.new('L', r.size, 255), r, Image.new('L', r.size, 0))).save(f'{UNDER}/{scan}_arm.webp', quality=88)
