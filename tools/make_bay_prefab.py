"""Write the mission bay prefab: the roller shutter plus the textured bay props.

The map opening: 5.4 m clear between the jambs, floor 392.35, canopy underside
396.192, doorway plane 2.85 m ahead of the spawn. Thirteen slats cover it; the
shutter rolls up by stacking every slat at the top slat's rest height.

The props are the textured number board, tool cabinet and six tyres
(`bay_sign_v7.dae`, `bay_cabinet_v7.dae`, `bay_wheel_v8.dae`) plus nine centred
vertex-colour boxes for the floor outline, hangers, plinth, top plate and
ceiling strips. `gt3/bayDoor` matches only `bay_slat.dae`, so it lifts only the
13 slats. Positions are measured from the real pit spawn, not from the door
centre: the car sits 0.65 m off the doorway centre, and the old props were
built around the door, which put the board behind the camera and the stacks
outside the bay.

The pit-box camera stands 6.5 m behind and 4 m to the right of the car. The
number board is over the car on orange hangers; the tyre stacks sit on the open
left side (the car is offset right, so the right flank has the cabinet); and the
orange floor outline crosses the box just ahead of the nose and runs back along
both flanks.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/deco_bay_v2.prefab'

# The map doorway plane centre (the shutter's rest pose).
CENTER = (-537.404136, -2369.090925)
# The real SpawnSphere_Pits position; every prop is measured from here.
SPAWN = (-539.882141, -2367.540283)
FLOOR = 392.35
SLAT_H = 0.292
COUNT = 13
WIDTH = 5.4
THICK = 0.08
FWD = (0.708531141, -0.705679536)       # car heading
SIDE = (-0.705679536, -0.708531141)     # car right-hand flank

# Rotation matrices in the engine's row-major order: the first row is the
# local X (width) axis, the second row the local Y (thickness) axis.
ROT_DOOR = (-0.7086, -0.7056, 0, 0.7056, -0.7086, 0, 0, 0, 1)       # x=side, y=forward
ROT_BOARD_FRONT = (0.7056, 0.7086, 0, -0.7086, 0.7056, 0, 0, 0, 1)  # face points back at the camera

BLOCK = '''   new TSStatic() {{
      shapeName = "/art/shapes/gt3/{shape}";
      dynamic = "0";
      playAmbient = "1";
      meshCulling = "0";
      originSort = "0";
      collisionType = "None";
      decalType = "None";
      prebuildCollisionData = "0";
      renderNormals = "1";
      forceDetail = "-1";
      position = "{x:.6f} {y:.6f} {z:.6f}";
      scale = "{sx} {sy} {sz}";
      rotationMatrix = "{rot}";
      isRenderEnabled = "true";
      canSave = "1";
      canSaveDynamicFields = "1";
   }};
'''

LIGHT = '''   new PointLight() {{
      position = "{x:.6f} {y:.6f} {z:.6f}";
      rotationMatrix = "1 0 0 0 1 0 0 0 1";
      isEnabled = "true";
      color = "1 0.94 0.84 1";
      brightness = "1.5";
      radius = "7";
      castShadows = "true";
   }};
'''


def point(forward, side, z):
    return (SPAWN[0] + FWD[0] * forward + SIDE[0] * side,
            SPAWN[1] + FWD[1] * forward + SIDE[1] * side, z)


def rotation(values):
    return ' '.join(str(value) for value in values)


def main():
    parts = ['//--- OBJECT WRITE BEGIN ---',
             '$ThisPrefab = new SimGroup() {',
             '   canSave = "1";',
             '   canSaveDynamicFields = "1";',
             '      groupPosition = "0 0 0";',
             '']
    for i in range(COUNT):
        z = FLOOR + SLAT_H * (i + 0.5)
        parts.append(BLOCK.format(shape='bay_slat.dae', x=CENTER[0], y=CENTER[1], z=z,
                                  sx=WIDTH, sy=THICK, sz=SLAT_H,
                                  rot=rotation(ROT_DOOR)))

    def prop(forward, side, z, sx, sy, sz, rot=ROT_DOOR, shade='dark'):
        x, y, _ = point(forward, side, z)
        parts.append(BLOCK.format(shape=f'bay_art_{shade}_v2.dae', x=x, y=y, z=z,
                                  sx=sx, sy=sy, sz=sz, rot=rotation(rot)))

    def prop_shape(shape, forward, side, z, sx, sy, sz, rot=ROT_DOOR):
        x, y, _ = point(forward, side, z)
        parts.append(BLOCK.format(shape=f'{shape}.dae', x=x, y=y, z=z,
                                  sx=sx, sy=sy, sz=sz, rot=rotation(rot)))

    # Threshold line just ahead of the nose, so the body cannot hide it from
    # the pit camera and the line still reads as the box's threshold. The two
    # side lines turn it into a pit box that also reads from above (Drone).
    # The art shapes are centred, so a base-height line uses z = FLOOR + half.
    prop(2.55, 0.0, FLOOR + 0.012, 5.2, 0.22, 0.024, shade='orange')
    for side in (-1.55, 1.55):
        # sy runs along the car's forward axis; sx is the line width.
        prop(0.25, side, FLOOR + 0.012, 0.08, 4.6, 0.024, shade='orange')

    # Hanging board over the car: one textured box with the number, header and
    # frame painted on it. The first pass built the number from three boxes at
    # a base-height origin, so it sat high and the header crossed it. The box
    # is centred, so the board is 394.15..394.95 and the hangers start at its
    # top.
    prop_shape('bay_sign_v7', 0.40, 0.0, 394.55, 2.60, 0.10, 0.80, ROT_BOARD_FRONT)
    for side in (-0.85, 0.85):
        prop(0.40, side, 395.575, 0.05, 0.05, 1.18, shade='orange')

    # Cabinet on the camera side: a textured drawer front, a dark plinth on
    # the floor and a light top plate. The face points back at the camera.
    prop_shape('bay_cabinet_v7', -0.20, 2.80, 392.95, 0.95, 0.55, 1.10,
               ROT_BOARD_FRONT)
    prop(-0.20, 2.80, 392.38, 0.85, 0.45, 0.06)
    prop(-0.20, 2.80, 393.515, 0.99, 0.59, 0.03, shade='white')

    # Two stacks of three textured tyres on the open left side. The car is
    # offset right, so a stack on its right flank would sit on the cabinet's
    # line and partly outside the doorway.
    for side in (-1.9, -2.6):
        for level in range(3):
            prop_shape('bay_wheel_v8', 2.0, side, FLOOR + 0.15 + level * 0.30,
                       1.0, 1.0, 1.0)

    # Two ceiling strips under the canopy, each with a real light below it.
    for side in (-1.25, 1.25):
        prop(0.10, side, 395.90, 0.26, 2.20, 0.08, shade='light')
        x, y, _ = point(0.10, side, 395.45)
        parts.append(LIGHT.format(x=x, y=y, z=395.45))

    parts.append('};')
    parts.append('//--- OBJECT WRITE END ---')
    with OUT.open('w', encoding='utf-8', newline='\r\n') as handle:
        handle.write('\n'.join(parts) + '\n')
    print(f'wrote {COUNT} door slats, the bay props and 2 lights to {OUT}')


if __name__ == '__main__':
    main()
