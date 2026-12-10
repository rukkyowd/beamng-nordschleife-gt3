"""Write the coloured prop shapes for the bay art.

`instanceColor` does not tint this DAE, and a renamed material does not load
(the built-in `lod_vertcol` shader is required). The colour therefore goes in a
vertex-colour stream that the shader already understands. The door keeps
`bay_slat.dae`; `gt3/bayDoor` matches only that name.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'art/shapes/gt3'
BASE = OUT / 'bay_slat.dae'

# suffix: (vertex RGB, emission RGB)
VARIANTS = {
    'dark': ((0.05, 0.06, 0.08), (0, 0, 0)),
    'white': ((0.92, 0.94, 0.97), (0.04, 0.04, 0.04)),
    'orange': ((0.98, 0.32, 0.06), (0.05, 0.02, 0.0)),
    'light': ((1.0, 0.96, 0.82), (1.0, 0.96, 0.82)),
}


def set_color(text, tag, rgb):
    value = ' '.join(str(part) for part in rgb) + ' 1'
    pattern = rf'(<{tag}>\s*<color>)[^<]*(</color>\s*</{tag}>)'
    return re.sub(pattern, rf'\g<1>{value}\g<2>', text, count=1)


def add_vertex_colors(text, rgb):
    rgba = ' '.join(str(part) for part in rgb) + ' 1'
    source = f'''        <source id="geom-BSP_box-colors">
          <float_array id="geom-BSP_box-colors-array" count="32">{' '.join([rgba] * 8)}</float_array>
          <technique_common>
            <accessor source="#geom-BSP_box-colors-array" count="8" stride="4">
              <param name="R" type="float"/>
              <param name="G" type="float"/>
              <param name="B" type="float"/>
              <param name="A" type="float"/>
            </accessor>
          </technique_common>
        </source>
'''
    anchor = '        <vertices id="geom-BSP_box-vertices">'
    text = text.replace(anchor, source + anchor, 1)
    texcoord = ('        <input semantic="TEXCOORD" source="#geom-BSP_box-map1" '
                'offset="2" set="0"/>')
    text = text.replace(texcoord, texcoord + '\n        <input semantic="COLOR" '
                        'source="#geom-BSP_box-colors" offset="3"/>', 1)
    match = re.search(r'<p>([^<]+)</p>', text)
    if not match:
        raise SystemExit('the base box has no triangle index list')
    values = [int(value) for value in match.group(1).split()]
    if len(values) % 3:
        raise SystemExit('the base box triangle list is not VERTEX/NORMAL/TEXCOORD')
    expanded = []
    for index in range(0, len(values), 3):
        vertex, normal, uv = values[index:index + 3]
        # The colour travels with the position, so its index is the vertex one.
        expanded.extend((vertex, normal, uv, vertex))
    text = text[:match.start(1)] + ' '.join(str(value) for value in expanded) + text[match.end(1):]
    return text


def center_z(text):
    """Move the box's origin from its base to its centre.

    The slat DAE spans z 0..1, and the door places slats by their base. The
    art props are placed by their centre, so their copies must be centred; the
    first art pass kept the base origin and every prop sat half its height too
    high (the cabinet floated and the board header crossed the number).
    """
    match = re.search(r'<float_array id="geom-BSP_box-positions-array" count="24">([^<]+)</float_array>', text)
    if not match:
        raise SystemExit('the base box has no position array')
    values = [float(value) for value in match.group(1).split()]
    for index in range(2, len(values), 3):
        values[index] -= 0.5
    text = text[:match.start(1)] + ' '.join(str(value) for value in values) + text[match.end(1):]
    return text


def main():
    base = BASE.read_text(encoding='utf-8')
    for suffix, (rgb, emission) in VARIANTS.items():
        # Keep the built-in material name; only the colours change. A renamed
        # material has no mapping and the whole shape fails to load.
        text = set_color(base, 'ambient', (1, 1, 1))
        text = set_color(text, 'diffuse', (1, 1, 1))
        text = set_color(text, 'emission', emission)
        text = set_color(text, 'specular', (0, 0, 0))
        text = center_z(text)
        text = add_vertex_colors(text, rgb)
        # The v2 name forces a fresh import; the engine caches a shape by path
        # and kept the old base-origin box after the first edit.
        target = OUT / f'bay_art_{suffix}_v2.dae'
        target.write_text(text, encoding='utf-8', newline='\n')
        print('wrote', target)


if __name__ == '__main__':
    main()
