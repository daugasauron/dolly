# Makes of a .blend file what the game reads: each collection one mesh of the same name, its
# modifiers applied, each corner's colour its paint darkened where other parts keep the sky from
# it, and in the colour's alpha how much of it is light of its own (a paint's Emission Strength).
#   blender -b boats.blend --python bake.py -- boats.baked
# It works from Blender's window too (Scripting, Run Script): change a boat, run it, start the game.
import math
import os
import sys

import bmesh
import bpy
import numpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

GROWN = {"shell", "skull", "chin", "brow", "neck", "leg", "tail", "ground"}  # whose paints run into each other
FINEST = {"lighthouse": 0.8, "harbour": 1.2, "hills": 1.6, "tortoise_shell": 0.9, "tortoise_head": 0.6, "tortoise_leg": 0.7, "tortoise_neck": 0.7, "little_shell": 3.0}  # the longest edge, in metres, so that shade has corners to lie on
FAR = {"lighthouse": 3.0, "harbour": 3.0, "hills": 4.0, "tortoise_shell": 3.0, "little_shell": 3.0, "tree_0": 2.5, "tree_1": 2.5, "puffin_body": 0.25, "puffin_head": 0.2, "puffin_foot": 0.1}  # how far a part shades another
DIM = {"tortoise_shell": 0.34, "little_shell": 0.34}  # how light the deepest shade is, where one stands beneath: else 0


def paint(material):
    if material is None or not material.use_nodes:
        return (0.8, 0.8, 0.8, 0.0)
    shader = next(node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    return (*shader.inputs["Base Color"].default_value[:3], shader.inputs["Emission Strength"].default_value)


def alike(rows, digits):
    """Rows that are the same when rounded: the first of each, and for each row which of them it is like, in the order they come."""
    whole = numpy.ascontiguousarray(numpy.rint(rows * 10.0 ** numpy.asarray(digits)).astype(numpy.int64))
    _, first, like = numpy.unique(whole.view([("", whole.dtype)] * whole.shape[1]).ravel(), return_index=True, return_inverse=True)
    order = numpy.argsort(first)
    place = numpy.empty_like(order)
    place[order] = numpy.arange(len(order))
    return first[order], place[like.ravel()]


def blended(places, paints, rounds):
    """What grew has no hard edge between two paints: each corner takes the mean of those that meet there, that many times over."""
    spots = alike(places, 3)[1]
    met = numpy.bincount(spots)
    mean = lambda corners: numpy.stack([numpy.bincount(spots, part) / met for part in corners.T], 1)[spots]
    for _ in range(rounds):
        faces = mean(paints).reshape(-1, 3, 4)
        paints = mean((0.25 * faces + 0.25 * faces.sum(axis=1, keepdims=True)).reshape(-1, 4))
    return paints


def rounded(places):
    """Each corner's normal: the faces' about its place that turn less than 40 degrees from its own, the larger the more. So a flat side stays flat beside a worn edge."""
    a, b, c = places.reshape(-1, 3, 3).transpose(1, 0, 2)
    ways = numpy.repeat(numpy.cross(b - a, c - a), 3, axis=0)
    long = numpy.linalg.norm(ways, axis=1)
    own = ways / numpy.maximum(long, 1e-30)[:, None]
    spots = alike(places, 4)[1]
    order = numpy.argsort(spots, kind="stable")
    met = spots[order]
    sums = ways.copy()
    # Each with the next about its place, the one after that and so on, while there are any.
    for step in range(1, numpy.bincount(spots).max()):
        at = numpy.flatnonzero(met[step:] == met[:-step])
        for one, other in ((order[at], order[at + step]), (order[at + step], order[at])):
            near = numpy.einsum("ij,ij->i", ways[other], own[one]) > 0.766 * long[other]
            sums[one[near]] += ways[other[near]]
    return sums / numpy.maximum(numpy.linalg.norm(sums, axis=1), 1e-30)[:, None]


def gathered(collection, graph):
    """The collection's meshes as one: the places, normals and colours of its triangles' corners."""
    places, normals, colours = [], [], []
    finest = FINEST.get(collection.name, 0.45)
    for part in list(collection.all_objects):
        if part.type not in {"MESH", "CURVE", "SURFACE", "FONT", "META"} or part.hide_render:
            continue
        mesh = bpy.data.meshes.new_from_object(part.evaluated_get(graph), depsgraph=graph)
        lump = bmesh.new()
        lump.from_mesh(mesh)
        for _ in range(3):
            long = [edge for edge in lump.edges if edge.calc_length() > finest]
            if not long:
                break
            bmesh.ops.subdivide_edges(lump, edges=long, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(lump, faces=lump.faces)
        lump.to_mesh(mesh)
        lump.free()
        if not len(mesh.polygons):
            continue
        read = lambda of, name, kind, wide=1: (values := numpy.empty(len(of) * wide, kind), of.foreach_get(name, values))[0]
        corners = read(mesh.loops, "vertex_index", "i").reshape(-1, 3)
        if part.matrix_world.determinant() < 0:
            corners = corners[:, ::-1]
        turn = numpy.array(part.matrix_world)
        at = (read(mesh.vertices, "co", "f", 3).reshape(-1, 3) @ turn[:3, :3].T + turn[:3, 3])[corners.ravel()]
        paints = numpy.array([paint(material) for material in mesh.materials] or [paint(None)])
        colour = numpy.repeat(paints[numpy.minimum(read(mesh.polygons, "material_index", "i"), len(paints) - 1)], 3, axis=0)
        if "grew" in mesh.attributes:
            # Made one mesh with others (shape.py), each corner knows whether it grew; its faces are finer there.
            grew = numpy.repeat((read(mesh.attributes["grew"].data, "value", "f")[corners] > 0.5).all(axis=1), 3)
            if grew.any():
                colour[grew] = blended(at[grew], colour[grew], 48)
        elif part.name.split(".")[0] in GROWN:
            colour = blended(at, colour, 3)
        bpy.data.meshes.remove(mesh)
        places.append(at)
        normals.append(rounded(at))
        colours.append(colour)
    return [numpy.concatenate(those) for those in (places, normals, colours)] if places else None


def shade(places, normals, colours, far, dim):
    tree = BVHTree.FromPolygons(places.tolist(), numpy.arange(len(places)).reshape(-1, 3).tolist())
    first, like = alike(numpy.concatenate([places, normals], 1), [3, 3, 3, 1, 1, 1])
    light = numpy.empty(len(first))
    for k, (place, normal) in enumerate(zip(places[first].tolist(), normals[first].tolist())):
        normal = Vector(normal)
        basis = normal.to_track_quat("Z", "Y").to_matrix()
        start, shut = Vector(place) + normal * 0.02, 0.0
        for way in WAYS:
            far_off = tree.ray_cast(start, basis @ way, far)[3]
            if far_off is not None:
                shut += 1 - 0.6 * far_off / far
        light[k] = dim + (1 - dim) * (1 - shut / len(WAYS)) ** 1.25
    light = numpy.where(colours[:, 3] == 0, light[like], 1.0)
    return numpy.concatenate([(colours[:, :3] * light[:, None]) ** (1 / 2.2), numpy.minimum(colours[:, 3:], 1.0)], 1)  # as picked


def written(file, name, places, normals, colours):
    """One mesh: a line "NAME CORNERS INDICES", then the places, normals and colours in 32-bit floats and the indices, as Godot's packed arrays lie in memory: y up, z where Blender's y goes, a face's corners clockwise."""
    corners = numpy.concatenate([places, normals, colours], 1).reshape(-1, 3, 10)[:, [0, 2, 1]].reshape(-1, 10)
    first, order = alike(corners, [4] * 3 + [2] * 7)
    kept = corners[first]
    file.write(f"{name} {len(kept)} {len(order)}\n".encode())
    for part, digits in ((kept[:, [0, 2, 1]] * [-1, 1, 1], 1e4), (kept[:, [3, 5, 4]] * [-1, 1, 1], 1e2), (kept[:, 6:], 1e2)):
        file.write((numpy.rint(part * digits) / digits).astype("f").tobytes())
    file.write(order.astype("i").tobytes())
    print(f"BAKED {name}", len(order) // 3, "triangles", len(kept), "corners")


def bake(out, names=None, rays=40):
    """Writes the scene's collections, or those of these names, to a file."""
    global WAYS
    # Ways up a hemisphere, more of them steep, evenly about.
    WAYS = [Vector((math.cos(2.39996 * i) * math.sqrt((i + 0.5) / rays), math.sin(2.39996 * i) * math.sqrt((i + 0.5) / rays), math.sqrt(1 - (i + 0.5) / rays))) for i in range(rays)]
    graph = bpy.context.evaluated_depsgraph_get()
    with open(out, "wb") as file:
        for collection in list(bpy.context.scene.collection.children):
            if names is None or collection.name in names:
                if (made := gathered(collection, graph)) is None:
                    continue  # all of it was taken away: the game keeps what it had
                places, normals, colours = made
                written(file, collection.name, places, normals, shade(places, normals, colours, FAR.get(collection.name, 1.2), DIM.get(collection.name, 0.0)))
    print("WROTE", out, os.path.getsize(out))


if __name__ == "__main__":
    bake(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.splitext(bpy.data.filepath)[0] + ".baked")
