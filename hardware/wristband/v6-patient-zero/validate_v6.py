#!/usr/bin/env python3
"""Mesh and assembly checks for the OpenHear v6 patient-zero wrist case.

Usage: python3 validate_v6.py
Needs: openscad (2021.01), trimesh, numpy.
"""
import json, os, subprocess, tempfile
from collections import Counter
import numpy as np
import trimesh

DIR = os.path.dirname(os.path.abspath(__file__))
SCAD = os.path.join(DIR, "openhear_v6_patient_zero_wrist_case.scad")
STL = os.path.join(DIR, "stl")


def render(part, out, extra=None):
    cmd = ["openscad", "-o", out, "-D", f'part="{part}"']
    for e in extra or []:
        cmd += ["-D", e]
    cmd.append(SCAD)
    p = subprocess.run(cmd, capture_output=True, text=True)
    empty = "Current top level object is empty" in p.stderr or not os.path.exists(out) or os.path.getsize(out) == 0
    return empty, p.stderr


def mesh_report(path):
    m = trimesh.load(path, force="mesh")
    cnt = Counter(map(tuple, m.edges_sorted))
    n = m.face_normals
    cz = m.triangles_center[:, 2]
    ang = np.degrees(np.arccos(np.clip(-n[:, 2], -1, 1)))
    bad = (n[:, 2] < -0.01) & (cz > 0.05) & (ang < 44.5)
    return {
        "file": os.path.basename(path),
        "triangles": int(len(m.faces)),
        "bbox_mm": [round(float(x), 2) for x in m.extents],
        "z_min": round(float(m.bounds[0][2]), 3),
        "watertight": bool(m.is_watertight),
        "winding_consistent": bool(m.is_winding_consistent),
        "open_edges": sum(1 for x in cnt.values() if x == 1),
        "non_manifold_edges": sum(1 for x in cnt.values() if x > 2),
        "components": len(m.split(only_watertight=False)),
        "volume_cm3": round(float(m.volume) / 1000.0, 3),
        "downward_faces_over_45deg": int(bad.sum()),
    }


def collision(part, extra=None):
    with tempfile.NamedTemporaryFile(suffix=".stl", delete=False) as tf:
        out = tf.name
    try:
        empty, _ = render(part, out, extra)
        if empty:
            return 0.0
        return round(abs(float(trimesh.load(out, force="mesh").volume)), 3)
    finally:
        if os.path.exists(out):
            os.remove(out)


if __name__ == "__main__":
    print("=== MESH ===")
    for p in ["case", "lid", "lipo_tray"]:
        path = os.path.join(STL, f"openhear_v6_{p}.stl")
        if not os.path.exists(path):
            render(p, path)
        print(json.dumps(mesh_report(path)))
    print("=== COLLISIONS (0 = pass) ===")
    for c in ["check_case_lid", "check_case_tray", "check_lid_tray", "check_hw_enclosure",
             "check_signal_wires_enclosure", "check_signal_wires_hardware"]:
        print(json.dumps({"check": c, "overlap_mm3": collision(c)}))
    skin = collision("check_motor_skin")
    print(json.dumps({"check": "motor_skin_disc_volume_mm3", "value": skin,
                      "expected_for_0.8mm_skin": round(float(np.pi * 5.6 ** 2 * 0.8), 1)}))
    print("=== OPTIONS ===")
    for label, extra in [("pins_untrimmed", ["xiao_pins_trimmed=false"]),
                         ("grove_socket_left_on", ["grove_socket_removed=false"])]:
        with tempfile.NamedTemporaryFile(suffix=".stl", delete=False) as tf:
            out = tf.name
        render("case", out, extra)
        m = trimesh.load(out, force="mesh")
        hw = collision("check_hw_enclosure", extra)
        print(json.dumps({"option": label, "case_height_mm": round(float(m.extents[2]), 2),
                          "assembled_height_mm": round(float(m.extents[2]) + 1.6, 2),
                          "hardware_overlap_mm3": hw}))
        os.remove(out)
