"""Run from Blender with the packed preview open, -- <new color directory>."""
import hashlib
import sys
from pathlib import Path
import bpy

out = Path(sys.argv[sys.argv.index('--')+1]).resolve()
if hashlib.sha256(Path(bpy.data.filepath).read_bytes()).hexdigest() != '8a32619d5c7a22ec923f96b8447853d365c8590689353a54faec8ed68ffa106c':
    raise ValueError('Use the unmodified packed preview')
if (out/'candidate.blend').exists() or list(out.glob('*.png')):
    raise FileExistsError(out)
s = bpy.context.scene
s.render.engine = 'CYCLES'
s.cycles.samples = 12
s.cycles.use_denoising = True
s.render.resolution_percentage = 100
s.render.image_settings.file_format = 'PNG'
s.render.image_settings.color_mode = 'RGBA'
s.render.film_transparent = True
s.world = bpy.data.worlds.new('Neutral fill')
s.world.color = (.45, .45, .45)
for y in [-1, 1]:
    bpy.ops.object.light_add(type='AREA', location=(.35, y, 1.15))
    light = bpy.context.object
    light.rotation_euler = (-light.location).to_track_quat('-Z', 'Y').to_euler()
    light.data.energy = 43
    light.data.size = 1.3
bpy.ops.object.camera_add()
cam = s.camera = bpy.context.object
cam.data.type = 'ORTHO'
views = {'front': (2,0,0), 'rear': (-2,0,0), 'left': (0,-2,0), 'right': (0,2,0)}
for variant in ['before', 'after']:
    if variant == 'after':
        obj = s.objects['Body']
        mat = obj.active_material = obj.active_material.copy()
        mat.name = 'Topmouth / olive dorsal'
        nodes = mat.node_tree.nodes
        tex = next(n for n in nodes if n.type == 'TEX_IMAGE')
        tex.image = bpy.data.images.load(str(out/'topmouth_gudgeon_body.webp'), check_existing=False)
        tex.image.pack()
        bsdf = next(n for n in nodes if n.type == 'BSDF_PRINCIPLED')
        bsdf.inputs['Roughness'].default_value = .54
        bsdf.inputs['Specular IOR Level'].default_value = .35
    for name, pos in views.items():
        cam.location = pos
        cam.rotation_euler = (-cam.location).to_track_quat('-Z', 'Y').to_euler()
        cam.data.ortho_scale = .52 if pos[0] else 1.12
        s.render.resolution_x = 540 if pos[0] else 1120
        s.render.resolution_y = 540
        s.render.filepath = str(out/f'{variant}-{name}.png')
        bpy.ops.render.render(write_still=True)
s.render.filepath = '//preview.png'
bpy.ops.wm.save_as_mainfile(filepath=str(out/'candidate.blend'), compress=True)
