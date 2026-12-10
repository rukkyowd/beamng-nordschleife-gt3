"""Make the textured bay props: number board, cabinet and wheels.

The first pass was flat coloured boxes, and the box DAEs have their origin at
the base, so the props also sat half their height too high. These props are
real meshes with a centred origin and their own textures, so a prop looks like
a sign, a tool cabinet and a tyre instead of a slab.

Textures are generated with Pillow. The font is the mod's own numberplate font,
so no system file is used. The material names are defined in
`art/shapes/gt3/scintillagt3races_bay.materials.json` beside the shapes. The
name is unique on purpose: the base game already ships
`/art/shapes/gt3/main.materials.json` with a `bay_white` material, and that file
shadows a mod file with the same path. The bay door loads the unique file with
`loadJsonMaterialsFile` before the prefab spawns; a shape loaded without its
material keeps the fallback and cannot be fixed by a later reload.
"""
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'art/shapes/gt3'
FONT = ROOT / 'vehicles/scintilla/bodywork/numberplates/GRAYSTROKE REGULAR.otf'

WHITE = (242, 244, 246)
DARK = (18, 20, 23)
GREY = (120, 128, 136)


def font(size):
    return ImageFont.truetype(str(FONT), size)


def text_center(draw, text, face, cx, cy, fill):
    box = draw.textbbox((0, 0), text, font=face)
    width, height = box[2] - box[0], box[3] - box[1]
    draw.text((cx - width / 2 - box[0], cy - height / 2 - box[1]), text,
              font=face, fill=fill)


class Mesh:
    """A small Collada builder: positions, normals, UVs and one material."""

    def __init__(self, material):
        self.material = material
        self.positions = []
        self.normals = []
        self.uvs = []
        self.triangles = []

    def quad(self, points, normal, uvs):
        # positions holds 3 floats per vertex, so the vertex index is the
        # float count divided by 3. The first version used the float count,
        # which scrambled every quad after the first and dropped the tyre
        # tread, so the stacks looked like loose rings.
        base = len(self.positions) // 3
        for point, uv in zip(points, uvs):
            self.positions.extend(point)
            self.normals.extend(normal)
            self.uvs.extend(uv)
        # Collada's <p> is per corner: one index for each input (VERTEX,
        # NORMAL, TEXCOORD). The first pass wrote only the vertex index, so
        # the importer ran off the end of the list and drew nothing.
        for triangle in ((base, base + 1, base + 2), (base, base + 2, base + 3)):
            for index in triangle:
                self.triangles.extend((index, index, index))

    def box(self, sx, sy, sz, front_uv, side_uv):
        # Every face is counter-clockwise as seen from outside. The first
        # pass used clockwise quads, so the back-face cull hid the whole prop.
        x, y, z = sx / 2, sy / 2, sz / 2
        self.quad([(-x, y, -z), (-x, y, z), (x, y, z), (x, y, -z)], (0, 1, 0), front_uv)
        self.quad([(x, -y, -z), (x, -y, z), (-x, -y, z), (-x, -y, -z)], (0, -1, 0),
                  [side_uv] * 4)
        self.quad([(x, y, -z), (x, y, z), (x, -y, z), (x, -y, -z)], (1, 0, 0),
                  [side_uv] * 4)
        self.quad([(-x, -y, -z), (-x, -y, z), (-x, y, z), (-x, y, -z)], (-1, 0, 0),
                  [side_uv] * 4)
        self.quad([(-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)], (0, 0, 1),
                  [side_uv] * 4)
        self.quad([(-x, y, -z), (x, y, -z), (x, -y, -z), (-x, -y, -z)], (0, 0, -1),
                  [side_uv] * 4)


def write_dae(path, mesh):
    def floats(values):
        return ' '.join('%.6f' % value for value in values)

    material = mesh.material
    count = len(mesh.triangles) // 9
    text = f'''<?xml version="1.0" encoding="utf-8"?>
<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">
  <asset>
    <contributor><authoring_tool>scintillagt3races</authoring_tool></contributor>
    <unit name="meter" meter="1"/>
    <up_axis>Z_UP</up_axis>
  </asset>
  <library_effects>
    <effect id="{material}-effect">
      <profile_COMMON>
        <technique sid="common">
          <blinn>
            <emission><color>0 0 0 1</color></emission>
            <ambient><color>1 1 1 1</color></ambient>
            <diffuse><color>1 1 1 1</color></diffuse>
            <specular><color>0 0 0 1</color></specular>
            <shininess><float>10</float></shininess>
          </blinn>
        </technique>
      </profile_COMMON>
    </effect>
  </library_effects>
  <library_materials>
    <material id="{material}-material" name="{material}">
      <instance_effect url="#{material}-effect"/>
    </material>
  </library_materials>
  <library_geometries>
    <geometry id="geom-{material}" name="{material}">
      <mesh>
        <source id="geom-{material}-positions">
          <float_array id="geom-{material}-positions-array" count="{len(mesh.positions)}">{floats(mesh.positions)}</float_array>
          <technique_common>
            <accessor source="#geom-{material}-positions-array" count="{len(mesh.positions)//3}" stride="3">
              <param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/>
            </accessor>
          </technique_common>
        </source>
        <source id="geom-{material}-normals">
          <float_array id="geom-{material}-normals-array" count="{len(mesh.normals)}">{floats(mesh.normals)}</float_array>
          <technique_common>
            <accessor source="#geom-{material}-normals-array" count="{len(mesh.normals)//3}" stride="3">
              <param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/>
            </accessor>
          </technique_common>
        </source>
        <source id="geom-{material}-map1">
          <float_array id="geom-{material}-map1-array" count="{len(mesh.uvs)}">{floats(mesh.uvs)}</float_array>
          <technique_common>
            <accessor source="#geom-{material}-map1-array" count="{len(mesh.uvs)//2}" stride="2">
              <param name="S" type="float"/><param name="T" type="float"/>
            </accessor>
          </technique_common>
        </source>
        <vertices id="geom-{material}-vertices">
          <input semantic="POSITION" source="#geom-{material}-positions"/>
        </vertices>
        <triangles material="{material}" count="{count}">
          <input semantic="VERTEX" source="#geom-{material}-vertices" offset="0"/>
          <input semantic="NORMAL" source="#geom-{material}-normals" offset="1"/>
          <input semantic="TEXCOORD" source="#geom-{material}-map1" offset="2" set="0"/>
          <p>{' '.join(str(index) for index in mesh.triangles)}</p>
        </triangles>
      </mesh>
    </geometry>
  </library_geometries>
  <library_visual_scenes>
    <visual_scene id="Scene">
      <node id="node-{material}" name="{material}">
        <instance_geometry url="#geom-{material}">
          <bind_material><technique_common>
            <instance_material symbol="{material}" target="#{material}-material"/>
          </technique_common></bind_material>
        </instance_geometry>
      </node>
    </visual_scene>
  </library_visual_scenes>
  <scene><instance_visual_scene url="#Scene"/></scene>
</COLLADA>
'''
    path.write_text(text, encoding='utf-8', newline='\n')
    print('wrote', path, count, 'triangles')


def sign_texture(path):
    # Texture sizes must be a power of two. The 320 px design sits in the
    # middle of a 1024 x 512 sheet; the sign face samples only that band.
    width, height, design = 1024, 512, 320
    top = (height - design) // 2
    image = Image.new('RGB', (width, height), DARK)
    draw = ImageDraw.Draw(image)
    draw.rectangle([0, 0, width - 1, top - 1], fill=(10, 11, 13))
    draw.rectangle([0, top + design, width - 1, height - 1], fill=(10, 11, 13))
    for y in range(top, top + design, 8):
        for x in range(0, width, 8):
            if (x // 8 + y // 8) % 2 == 0:
                draw.rectangle([x, y, x + 7, min(y + 7, top + design - 1)], fill=(23, 26, 29))
    draw.rectangle([0, top, width - 1, top + design - 1], outline=(64, 68, 74), width=5)
    draw.rectangle([5, top + 5, width - 6, top + design - 6], outline=(252, 120, 28), width=3)
    draw.rectangle([8, top + 8, width - 9, top + 72], fill=(252, 120, 28))
    draw.rectangle([8, top + 66, width - 9, top + 72], fill=(190, 70, 10))
    text_center(draw, 'SCINTILLA', font(40), width / 2, top + 40, WHITE)
    text_center(draw, '1', font(190), width / 2, top + 182, WHITE)
    small = font(24)
    draw.text((24, top + design - 38), 'GT3', font=small, fill=WHITE)
    label = 'NURBURGRING'
    box = draw.textbbox((0, 0), label, font=small)
    draw.text((width - 24 - (box[2] - box[0]), top + design - 38), label, font=small, fill=GREY)
    # The thin side faces sample this strip.
    draw.rectangle([0, 0, 6, height], fill=(10, 11, 13))
    draw.rectangle([width - 7, 0, width - 1, height], fill=(10, 11, 13))
    image.save(path)
    print('wrote', path)


def cabinet_texture(path):
    width = height = 1024
    image = Image.new('RGB', (width, height), (60, 65, 72))
    draw = ImageDraw.Draw(image)
    # Brushed metal: fine horizontal streaks. The garage light is dim, so the
    # first grey read as a black box; this is a light tool-cabinet grey.
    for y in range(0, height, 3):
        shade = 60 + (y * 7 % 11)
        draw.line([(0, y), (width, y)], fill=(shade, shade + 4, shade + 9))
    # Light border, four drawers, orange top band.
    draw.rectangle([0, 0, width - 1, height - 1], fill=(44, 48, 54))
    draw.rectangle([26, 26, width - 27, 150], fill=(252, 120, 28))
    draw.rectangle([26, 138, width - 27, 150], fill=(190, 70, 10))
    text_center(draw, 'SCINTILLA', font(54), width / 2, 90, WHITE)
    for index in range(4):
        top = 190 + index * 196
        draw.rectangle([26, top, width - 27, top + 168], fill=(82, 88, 96))
        draw.rectangle([26, top, width - 27, top + 5], fill=(38, 41, 47))
        draw.rectangle([44, top + 26, width - 45, top + 140], fill=(70, 75, 83))
        draw.rectangle([44, top + 26, width - 45, top + 31], fill=(104, 110, 118))
        # Handle bar with a shadow.
        draw.rectangle([width / 2 - 120, top + 78, width / 2 + 120, top + 94],
                       fill=(206, 213, 220))
        draw.rectangle([width / 2 - 120, top + 94, width / 2 + 120, top + 100],
                       fill=(30, 32, 36))
        draw.rectangle([width / 2 - 130, top + 70, width / 2 - 112, top + 102],
                       fill=(220, 226, 232))
        draw.rectangle([width / 2 + 112, top + 70, width / 2 + 130, top + 102],
                       fill=(220, 226, 232))
    draw.text((44, height - 46), 'GT3  //  PIT', font=font(26), fill=(190, 196, 204))
    # The thin side faces sample this dark edge.
    draw.rectangle([0, 0, 4, height], fill=(14, 15, 18))
    draw.rectangle([width - 5, 0, width - 1, height], fill=(14, 15, 18))
    image.save(path)
    print('wrote', path)


def wheel_texture(path):
    size = 1024
    image = Image.new('RGB', (size, size), (12, 13, 15))
    draw = ImageDraw.Draw(image)
    centre = size / 2
    # Sidewall rings: the visible band is r 0.20..0.34 of the wheel, which is
    # 0.59..1.0 of the half texture. The old near-black sidewall left only the
    # orange ring visible, so a stack read as three loose hoops. A mid-grey
    # sidewall shows the tyre body and the orange band becomes a thin stripe.
    draw.ellipse([centre - 500, centre - 500, centre + 500, centre + 500], fill=(52, 54, 58))
    draw.ellipse([centre - 430, centre - 430, centre + 430, centre + 430], fill=(38, 40, 44))
    draw.ellipse([centre - 420, centre - 420, centre + 420, centre + 420],
                 outline=(242, 106, 27), width=14)
    draw.ellipse([centre - 382, centre - 382, centre + 382, centre + 382],
                 outline=(225, 230, 234), width=5)
    # Tread band: the tread samples the bottom 8% of the sheet. That strip used
    # to cross the orange sidewall ring, so every tyre had an orange line at
    # its top edge. Wipe the whole band first, then cut tread grooves into it.
    draw.rectangle([0, size - 100, size, size - 1], fill=(56, 58, 62))
    for x in range(-80, size + 80, 56):
        draw.line([(x, size - 100), (x - 100, size)], fill=(30, 32, 36), width=14)
    draw.rectangle([0, size - 100, size, size - 94], fill=(26, 28, 32))
    draw.rectangle([0, 0, 8, size], fill=(14, 15, 18))
    draw.rectangle([0, 0, size, 8], fill=(14, 15, 18))
    image.save(path)
    print('wrote', path)


def materials(path):
    def entry(name, texture, metallic, roughness, emissive=False):
        stage = {
            'baseColorMap': '/art/shapes/gt3/' + texture,
            'metallicFactor': metallic,
            'roughnessFactor': roughness,
        }
        if emissive:
            # The garage light is dim. A sign is lit in a real pit box, so a
            # little self-illumination keeps the white and orange readable.
            stage['emissive'] = True
            stage['emissiveFactor'] = [0.35, 0.35, 0.35]
            stage['emissiveMap'] = '/art/shapes/gt3/' + texture
        return {'name': name, 'mapTo': name, 'class': 'Material',
                'Stages': [stage], 'version': 1.5}
    # A fresh material name per texture edit: the live shape kept the texture
    # it was imported with even after the JSON hot reload.
    data = {
        'gt3_bay_sign_v4': entry('gt3_bay_sign_v4', 'bay_sign_v4.color.png', 0.1, 0.55, True),
        'gt3_bay_cabinet_v4': entry('gt3_bay_cabinet_v4', 'bay_cabinet_v4.color.png', 0.5, 0.4),
        'gt3_bay_wheel_v6': entry('gt3_bay_wheel_v6', 'bay_wheel_v6.color.png', 0.0, 0.95),
    }
    path.write_text(json.dumps(data, indent=2) + '\n', encoding='utf-8')
    print('wrote', path)


def make_sign():
    mesh = Mesh('gt3_bay_sign_v4')
    # Sample only the 320 px design band in the middle of the 512 px sheet.
    low, high = 0.1875, 0.8125
    # The board's local X is the car's left, which is the viewer's right from
    # the pit camera. U must run the other way, or the header reads backwards.
    mesh.box(1.0, 1.0, 1.0, [(1, low), (1, high), (0, high), (0, low)], (0.003, 0.5))
    write_dae(OUT / 'bay_sign_v7.dae', mesh)


def make_cabinet():
    mesh = Mesh('gt3_bay_cabinet_v4')
    # Front face is +Y; the prefab turns it toward the pit camera. U is
    # reversed for the same reason as the sign, so the header is not mirrored.
    mesh.box(1.0, 1.0, 1.0, [(1, 0), (1, 1), (0, 1), (0, 0)], (0.002, 0.5))
    write_dae(OUT / 'bay_cabinet_v7.dae', mesh)


def make_wheel():
    mesh = Mesh('gt3_bay_wheel_v6')
    segments = 24
    # The tread reaches the sidewall plane. The first wheel stopped 0.02 m
    # short, so each tyre had an open shoulder and the stack read as three
    # separate rings from above.
    outer, inner, half, tread = 0.34, 0.20, 0.15, 0.15

    def uv(x, y):
        return (0.5 + 0.5 * x / outer, 0.5 + 0.5 * y / outer)

    for index in range(segments):
        a0 = 2 * math.pi * index / segments
        a1 = 2 * math.pi * (index + 1) / segments
        mid = (a0 + a1) / 2
        # Top and bottom sidewalls.
        top = [(inner * math.cos(a0), inner * math.sin(a0), half),
               (outer * math.cos(a0), outer * math.sin(a0), half),
               (outer * math.cos(a1), outer * math.sin(a1), half),
               (inner * math.cos(a1), inner * math.sin(a1), half)]
        mesh.quad(top, (0, 0, 1), [uv(point[0], point[1]) for point in top])
        bottom = [(inner * math.cos(a1), inner * math.sin(a1), -half),
                  (outer * math.cos(a1), outer * math.sin(a1), -half),
                  (outer * math.cos(a0), outer * math.sin(a0), -half),
                  (inner * math.cos(a0), inner * math.sin(a0), -half)]
        mesh.quad(bottom, (0, 0, -1), [uv(point[0], point[1]) for point in bottom])
        # Tread: a dark strip at the texture edge.
        u0, u1 = index / segments, (index + 1) / segments
        tread_quad = [(outer * math.cos(a0), outer * math.sin(a0), -tread),
                      (outer * math.cos(a1), outer * math.sin(a1), -tread),
                      (outer * math.cos(a1), outer * math.sin(a1), tread),
                      (outer * math.cos(a0), outer * math.sin(a0), tread)]
        mesh.quad(tread_quad, (math.cos(mid), math.sin(mid), 0),
                  [(u0, 0.01), (u1, 0.01), (u1, 0.08), (u0, 0.08)])
    write_dae(OUT / 'bay_wheel_v8.dae', mesh)


def main():
    # New texture names force the cooker to import the changed images; a
    # changed file under the same name kept the cooked DDS in one test. A mesh
    # edit also needs a new .dae path: the engine caches a shape by path.
    sign_texture(OUT / 'bay_sign_v4.color.png')
    cabinet_texture(OUT / 'bay_cabinet_v4.color.png')
    wheel_texture(OUT / 'bay_wheel_v6.color.png')
    make_sign()
    make_cabinet()
    make_wheel()
    materials(OUT / 'scintillagt3races_bay.materials.json')


if __name__ == '__main__':
    main()
