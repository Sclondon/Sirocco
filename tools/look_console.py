"""Renders the console model from the front, back, left, top and a three-quarter view, as the game draws it (its
baked texture, unlit), and with a moved pose (stick leaned, throttle up, fold lever thrown, fire and dock pressed).

    blender -b art/console/console.blend --python tools/look_console.py -- <out dir>
"""
import bpy
import math
import os
import sys
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(out, exist_ok=True)
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "FLAT"
scene.display.shading.color_type = "TEXTURE"
scene.render.resolution_x = 1400
scene.render.resolution_y = 700
scene.render.film_transparent = False
scene.display_settings.display_device = "sRGB"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w") if scene.world is None else scene.world
scene.world = world
scene.display.shading.background_type = "VIEWPORT" if hasattr(scene.display.shading, "background_type") else None
world.color = (0.12, 0.1, 0.14)

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = 7.8
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
centre = Vector((0.0, 0.0, 1.2))


def shoot(name, direction, persp=False):
    cam_data.type = "PERSP" if persp else "ORTHO"
    cam_data.lens = 35
    cam.location = centre + Vector(direction).normalized() * 14.0
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)


shoot("front", (0, -1, 0))
shoot("back", (0, 1, 0))
shoot("left", (-1, 0, 0.0001))
shoot("top", (0, -0.0001, 1))
shoot("threequarter", (0.8, -1.0, 0.7), persp=True)
# a moved pose
O = bpy.data.objects
O["Stick"].rotation_euler = (math.radians(-20), math.radians(25), 0)  # Blender: lean the grip right and up
O["Throttle"].location.z += 0.6
O["FoldLever"].rotation_euler.y = 0.62 * 2  # Blender's Y is the face normal: turns it from rest to thrown
O["Fire"].location.y += 0.12
O["Dock"].location.y += 0.1
shoot("moved_front", (0, -1, 0))
shoot("moved_threequarter", (-0.8, -1.0, 0.5), persp=True)
