// OpenHear v6 Patient-Zero Wrist Case
// Built on the unfinished v3 Slim Pebble draft (OpenHear Lead Engineer, 22 Dec 2026,
// /workspace/openhear-engineering/enclosure-v3-slim/, never committed to the repo).
//
// Parts for one enclosed, battery-powered wrist unit:
//   Seeed XIAO nRF52840 Sense, header pins trimmed short (21.0 x 17.8 mm)
//   Seeed Grove DRV2605L Haptic Motor v0.9 (40.2 x 20.6 mm), mounted COMPONENT SIDE DOWN
//     so the coin motor faces the wrist; unused Grove socket removed
//   500 mAh protected 3.7 V LiPo, 35 x 30 x 5 mm (The Pi Hut), on a drop-in tray
//   Right-angle SPDT sub-miniature toggle switch SMTS-102-2C3 (The Pi Hut), lever out the -X side
//   22 mm strap through recessed channels at both ends
//
// Licence: CERN-OHL-S-2.0
// Prepared 30 December 2026 (UK time). DRAFT: not printed, not fit-checked.
//
// part = "case" | "lid" | "lipo_tray" | "assembly" | "cutaway" | "hardware"
//      | "check_case_lid" | "check_case_tray" | "check_lid_tray" | "check_hw_enclosure"
//      | "check_motor_skin"
// Printable parts ("case", "lid", "lipo_tray") sit flat on Z = 0.

part = "assembly";
$fn = 48;

// ---------- Options ----------
xiao_pins_trimmed = true;    // false = original pre-soldered headers (~8.5 mm below PCB), taller case
grove_socket_removed = true; // false = Grove HY2.0 socket left on, motor cannot reach the floor

// ---------- Shell ----------
wall = 2.0;
floor_t = 1.6;                // wrist-side floor (v3: 1.4)
motor_skin_t = 0.8;           // floor left under the motor pocket (motor sits against the wrist)
lid_t = 1.6;

corner_r = 4.0;
inner_r = 0.7;
bottom_chamfer = 1.8;
top_chamfer = 1.2;

// ---------- Grove DRV2605L Haptic Motor (component side down) ----------
grove_len = 40.2;
grove_wid = 20.6;
grove_pcb_t = 1.6;
motor_d = 11.2;               // Eagle package MTR2-SMD-D11.2MM outline
motor_h = 3.2;                // ASSUMED, measure on LJ's board
motor_dx = 13.208;            // motor centre from board centre (Eagle), +X half
socket_h = 5.6;               // ASSUMED Grove socket height (only if not removed)
grove_comp_h = 2.2;           // ASSUMED tallest other component (capacitors), measure
grove_clr = 0.3;

grove_down_h = grove_socket_removed ? motor_h : max(motor_h, socket_h);
grove_ledge_z = motor_skin_t + grove_down_h + 0.2;   // underside of Grove PCB
grove_top_z = grove_ledge_z + grove_pcb_t;           // flat back of Grove PCB

// ---------- LiPo ----------
lipo_len = 35.0;              // The Pi Hut 500 mAh: 35 x 30 x 5 mm
lipo_wid = 30.0;
lipo_thk = 5.0;
tray_t = 1.0;
tray_clr = 0.25;
lipo_gap = 0.3;
tray_z = grove_top_z + lipo_gap;
lipo_top_z = tray_z + tray_t + lipo_thk;

// ---------- XIAO nRF52840 Sense ----------
xiao_len = 21.0;
xiao_wid = 17.8;
xiao_pcb_t = 1.6;
xiao_top_h = 3.2;             // USB-C receptacle + RF shield above PCB
xiao_below = xiao_pins_trimmed ? 1.0 : 8.5;  // trimmed solder tails vs full headers
xiao_usb_cz = 1.6;            // USB-C centre above PCB top (approx)

// ---------- Layout (Y) ----------
inner_x = 41.2;                              // Grove 40.2 + 1.0
bay_a_low_y = 21.4;                          // Grove pocket 20.6 + 0.8
shelf_w = 4.6;
bay_a_top_y = bay_a_low_y + 2 * shelf_w;     // 30.6: LiPo 30 + 0.6
rib_t = 1.4;
bay_b_y = 18.6;                              // XIAO 17.8 + 0.8
inner_y = bay_a_top_y + rib_t + bay_b_y;     // 50.6
outer_x = inner_x + 2 * wall;                // 45.2
outer_y = inner_y + 2 * wall;                // 54.6

// ---------- Height ----------
rim_z = lipo_top_z + 1.4 + 0.4;  // clear of the lid lip (lip_h)                    // headroom above LiPo
inner_h = rim_z - floor_t;

// ---------- Strap channels (22 mm strap) ----------
strap_w = 22.6;
strap_slot_y = 2.4;
strap_bar_y = 2.6;
strap_ext = strap_slot_y + strap_bar_y;      // 5.0 per end
lug_w = 39.2;

// ---------- Lid screws: 4 x M2 x 6 countersunk, from the top ----------
screw_x = 15.3;
screw_y = outer_y/2 + strap_ext/2;
boss_pos = [[-screw_x, -screw_y], [screw_x, -screw_y], [-screw_x, screw_y], [screw_x, screw_y]];
screw_pilot_d = 1.8;
screw_pilot_depth = 6.5;
screw_clear_d = 2.4;
screw_cs_d = 4.2;

// ---------- Internal Y coordinates ----------
y_in0 = -inner_y/2;
y_bay_a_c = y_in0 + bay_a_top_y/2;
y_rib0 = y_in0 + bay_a_top_y;
y_rib1 = y_rib0 + rib_t;
y_in1 = inner_y/2;
y_bay_b_c = (y_rib1 + y_in1)/2;

// Grove position: centred in Bay A
grove_cx = 0;
motor_cx = grove_cx + motor_dx;
motor_cy = y_bay_a_c;

// Tray footprint
tray_x0 = -lipo_len/2 - 0.6;
tray_x1 = lipo_len/2 + 0.6;
tray_w = bay_a_top_y - 2 * tray_clr;

// XIAO at +X end of Bay B, USB-C facing +X
xiao_x1 = inner_x/2 - 0.1;
xiao_x0 = xiao_x1 - 21.4;
xiao_cx = (xiao_x0 + xiao_x1)/2;
xiao_ledge_w = 1.6;
xiao_ledge_z = floor_t + xiao_below + 0.3;
usb_w = 11.5;
usb_z0 = xiao_ledge_z + xiao_pcb_t + xiao_usb_cz - 2.3;
usb_z1 = usb_z0 + 4.6;

// Switch: right-angle SPDT toggle, body in the -X end of Bay B, lever through -X wall
sw_hole_d = 5.4;              // bushing thread 5 mm
sw_cz = floor_t + 4.6;        // bushing centre height; body ~9.2 mm tall
sw_cy = y_bay_b_c;

// Lid lip
lip_h = 1.4;
lip_t = 1.25;
lip_clr = 0.45;
rib_relief = rib_t + 2 * 0.6;

// Lower signal wiring passage (8 mm wide, 2.2 mm high)
wire_pass_x0 = -10.5;
wire_pass_w = 8.0;
wire_pass_z0 = 1.8;
wire_pass_h = 2.2;

// ---------- Helpers ----------
module rrect(sx, sy, r) {
    rr = min(r, sx/2 - 0.01, sy/2 - 0.01);
    hull()
        for (x = [-sx/2 + rr, sx/2 - rr], y = [-sy/2 + rr, sy/2 - rr])
            translate([x, y]) circle(r = rr);
}

module body_outline_2d() {
    hull() {
        rrect(outer_x, outer_y, corner_r);
        for (sy = [-1, 1])
            translate([0, sy * (outer_y/2 + strap_ext - 2.2)])
                rrect(lug_w, 4.4, 2.2);
    }
}

module case_outer_solid() {
    hull() {
        linear_extrude(0.01) offset(delta = -bottom_chamfer) body_outline_2d();
        translate([0, 0, bottom_chamfer - 0.01]) linear_extrude(0.01) body_outline_2d();
    }
    translate([0, 0, bottom_chamfer])
        linear_extrude(rim_z - bottom_chamfer) body_outline_2d();
}

// ---------- CASE ----------
module case_part() {
    difference() {
        case_before_wiring();
        union() {
            // Lower signal-wire passage into the gap between switch and XIAO.
            translate([wire_pass_x0, y_bay_a_c + bay_a_low_y/2 - 1.6, wire_pass_z0])
                cube([wire_pass_w, y_rib1 - (y_bay_a_c + bay_a_low_y/2 - 1.6) + 0.5, wire_pass_h]);
            // Side channel beside the Grove board, below the battery tray shelf.
            translate([-20.5, y_bay_a_c + 10.4, wire_pass_z0])
                cube([18.0, 3.95, wire_pass_h]);
            // Entry into the side channel at the connector end.
            translate([-20.5, y_bay_a_c + 7.0, wire_pass_z0])
                cube([4.3, 7.35, wire_pass_h]);

        }
    }
}

module case_before_wiring() {
    union() {
        difference() {
            case_outer_solid();

            // Bay A lower pocket (Grove)
            translate([0, y_bay_a_c, floor_t])
                linear_extrude(rim_z - floor_t + 1)
                    rrect(inner_x, bay_a_low_y, inner_r);

            // Bay A upper pocket (tray + LiPo), wider, from tray_z
            translate([0, y_bay_a_c, tray_z])
                linear_extrude(rim_z - tray_z + 1)
                    rrect(inner_x, bay_a_top_y, inner_r);

            // Motor pocket: leaves motor_skin_t of floor under the motor
            translate([motor_cx, motor_cy, motor_skin_t])
                cylinder(d = motor_d + 1.2, h = floor_t - motor_skin_t + 0.01);

            // Bay B pocket (XIAO + switch + wiring)
            translate([0, y_bay_b_c, floor_t])
                linear_extrude(rim_z - floor_t + 1)
                    rrect(inner_x, bay_b_y, inner_r);

            // Wire notches through top of divider rib
            translate([-4.0, y_rib0 - 0.5, rim_z - 4.0])
                cube([6.0, rib_t + 1.0, 5.0]);
            translate([4.0, y_rib0 - 0.5, rim_z - 4.0])
                cube([6.0, rib_t + 1.0, 5.0]);

            // USB-C opening in +X wall (closed by lid)
            translate([inner_x/2 - 0.5, y_bay_b_c - usb_w/2, usb_z0])
                cube([wall + 2.0, usb_w, rim_z - usb_z0 + 1.0]);

            // Switch lever hole through -X wall
            // teardrop profile so the hole prints without supports
            translate([-outer_x/2 - 1, sw_cy, sw_cz])
                rotate([0, 90, 0]) rotate([0, 0, 0])
                    linear_extrude(wall + 2)
                        union() {
                            circle(d = sw_hole_d);
                            polygon([[-sw_hole_d/2 * 0.7071, sw_hole_d/2 * 0.7071],
                                     [ sw_hole_d/2 * 0.7071, sw_hole_d/2 * 0.7071],
                                     [0, sw_hole_d/2 * 1.4142]]);
                        }

            // Strap channels
            for (sy = [-1, 1]) {
                slot_y0 = sy > 0 ? outer_y/2 : -(outer_y/2 + strap_slot_y);
                translate([-strap_w/2, slot_y0, -1])
                    cube([strap_w, strap_slot_y, rim_z + 2]);
            }

            // M2 pilot holes, blind from top
            for (p = boss_pos)
                translate([p[0], p[1], rim_z - screw_pilot_depth])
                    cylinder(d = screw_pilot_d, h = screw_pilot_depth + 0.5);
        }

        // Grove support ledges along the two long sides of Bay A (under PCB edges)
        for (sy = [-1, 1])
            translate([grove_cx - grove_len/2 + 1.0, y_bay_a_c + (sy > 0 ? bay_a_low_y/2 - 1.3 : -bay_a_low_y/2), floor_t - 0.01])
                cube([grove_len - 2.0, 1.3, grove_ledge_z - floor_t + 0.01]);

        // XIAO short-end ledges
        translate([xiao_x0, y_rib1 + 0.4, floor_t - 0.5])
            cube([xiao_ledge_w, bay_b_y - 0.8, xiao_ledge_z - floor_t + 0.5]);
        translate([xiao_x1 - xiao_ledge_w, y_rib1 + 0.4, floor_t - 0.5])
            cube([xiao_ledge_w, bay_b_y - 0.8, xiao_ledge_z - floor_t + 0.5]);
    }
}

// ---------- LID (printed outer face down) ----------
module lid_plate_solid() {
    hull() {
        linear_extrude(0.01) offset(delta = -top_chamfer) body_outline_2d();
        translate([0, 0, top_chamfer - 0.01]) linear_extrude(0.01) body_outline_2d();
    }
    if (lid_t > top_chamfer)
        translate([0, 0, top_chamfer])
            linear_extrude(lid_t - top_chamfer) body_outline_2d();
}

module lid_part() {
    difference() {
        union() {
            lid_plate_solid();
            translate([0, 0, lid_t - 0.2])
                difference() {
                    linear_extrude(lip_h + 0.2)
                        difference() {
                            rrect(inner_x - 2 * lip_clr, inner_y - 2 * lip_clr, max(inner_r - lip_clr, 0.3));
                            rrect(inner_x - 2 * (lip_clr + lip_t), inner_y - 2 * (lip_clr + lip_t), max(inner_r - lip_clr - lip_t, 0.2));
                        }
                    translate([-inner_x/2 - 1, -y_rib1 - 0.6, -0.5])
                        cube([inner_x + 2, rib_relief, lip_h + 2]);
                    translate([inner_x/2 - lip_clr - lip_t - 1, -y_bay_b_c - usb_w/2 - 0.8, -0.5])
                        cube([lip_t + 3, usb_w + 1.6, lip_h + 2]);
                }
        }
        for (p = boss_pos) {
            translate([p[0], p[1], -0.1])
                cylinder(d = screw_clear_d, h = lid_t + lip_h + 1.0);
            translate([p[0], p[1], -0.01])
                cylinder(d1 = screw_cs_d, d2 = screw_clear_d, h = (screw_cs_d - screw_clear_d)/2 + 0.01);
        }
    }
}

// ---------- LIPO TRAY ----------
module lipo_tray_part() {
    tray_len = tray_x1 - tray_x0;
    difference() {
        linear_extrude(tray_t) rrect(tray_len, tray_w, 1.0);
        translate([-tray_len/2, 0, -0.1]) cylinder(d = 5.0, h = tray_t + 0.2);
    }
}

module lid_assembled() {
    translate([0, 0, rim_z + lid_t]) rotate([180, 0, 0]) lid_part();
}

module lipo_tray_assembled() {
    translate([(tray_x0 + tray_x1)/2, y_bay_a_c, tray_z + 0.02]) lipo_tray_part();
}

// ---------- Hardware blocks ----------
module hw_grove() {
    translate([grove_cx, y_bay_a_c, grove_ledge_z]) {
        color([0.16, 0.56, 0.26]) translate([-grove_len/2, -grove_wid/2, 0]) cube([grove_len, grove_wid, grove_pcb_t]);
        color([0.75, 0.78, 0.82]) translate([motor_dx, 0, -motor_h]) cylinder(d = motor_d, h = motor_h + 0.01);
        color([0.6, 0.6, 0.6]) translate([-8, -6, -grove_comp_h]) cube([12, 12, grove_comp_h + 0.01]);
        if (!grove_socket_removed)
            color([0.92, 0.92, 0.90]) translate([-19.8, -4.0, -socket_h]) cube([10.0, 8.0, socket_h + 0.01]);
    }
}

module hw_lipo() {
    color([0.85, 0.72, 0.25])
    translate([-lipo_len/2, y_bay_a_c - lipo_wid/2, tray_z + tray_t + 0.04])
        cube([lipo_len, lipo_wid, lipo_thk]);
}

module hw_xiao() {
    translate([xiao_cx, y_bay_b_c, xiao_ledge_z]) {
        color([0.12, 0.18, 0.25]) translate([-xiao_len/2, -xiao_wid/2, 0]) cube([xiao_len, xiao_wid, xiao_pcb_t]);
        color([0.78, 0.80, 0.83]) translate([3.0, -4.5, xiao_pcb_t]) cube([7.5, 9.0, xiao_top_h]);
        color([0.15, 0.15, 0.15])
        for (sy = [-1, 1])
            translate([-8.8, sy * 7.62 - 1.25, -xiao_below]) cube([17.6, 2.5, xiao_below + 0.01]);
    }
}

module hw_switch() {
    // SMTS-102-2C3 body approx 8.3 wide x 9.2 tall (datasheet), length approx 8 mm, behind -X wall
    color([0.2, 0.3, 0.8])
    translate([-inner_x/2 + 0.2, sw_cy - 4.15, sw_cz - 4.6]) cube([8.0, 8.3, 9.2]);
}


module wire_segment(a, b, d = 0.8) {
    hull() {
        translate(a) sphere(d=d, $fn=12);
        translate(b) sphere(d=d, $fn=12);
    }
}

// Four 0.8 mm representative signal wires from the former Grove connector pads.
// Routed toward -X, along the divider-side edge, and through the lower passage.
module signal_wires() {
    for (i=[0:3]) {
        pad_y = -3 + 2*i;
        left_x = -20.0 + i*0.95;
        route_y = y_bay_a_c + 13.8 - i*0.95;
        route_z = 3.0;
        exit_x = -9.5 + i*2.0;
        pts = [
            [-11.8, y_bay_a_c + pad_y, 3.3],
            [left_x, y_bay_a_c + pad_y, route_z],
            [left_x, route_y, route_z],
            [exit_x, route_y, route_z],
            [exit_x, y_rib1 + 1.0, route_z]
        ];
        color([0.1,0.7,0.3])
        for (j=[0:len(pts)-2]) wire_segment(pts[j], pts[j+1]);
    }
}

module all_hardware() {
    hw_grove();
    hw_lipo();
    hw_xiao();
    hw_switch();
}

if (part == "check_signal_wires_enclosure") {
    intersection() {
        union() { case_part(); lid_assembled(); lipo_tray_assembled(); }
        signal_wires();
    }
} else if (part == "check_signal_wires_hardware") {
    intersection() { all_hardware(); signal_wires(); }
} else if (part == "wiring_view") {
    color([0.7,0.7,0.7,0.35]) case_part();
    signal_wires();
} else if (part == "case") {
    case_part();
} else if (part == "lid") {
    lid_part();
} else if (part == "lipo_tray") {
    lipo_tray_part();
} else if (part == "section") {
    difference() {
        union() { case_part(); lid_assembled(); lipo_tray_assembled(); all_hardware(); }
        translate([motor_cx, -80, -1]) cube([80, 160, 60]);
    }
} else if (part == "assembly") {
    color([0.22, 0.25, 0.30]) case_part();
    color([0.32, 0.36, 0.42]) lid_assembled();
    color([0.85, 0.55, 0.20]) lipo_tray_assembled();
} else if (part == "cutaway") {
    difference() {
        union() { case_part(); lipo_tray_assembled(); }
        translate([-60, 0, -1]) cube([120, 80, 60]);
    }
    all_hardware();
} else if (part == "hardware") {
    all_hardware();
} else if (part == "check_case_lid") {
    intersection() { case_part(); lid_assembled(); }
} else if (part == "check_case_tray") {
    intersection() { case_part(); lipo_tray_assembled(); }
} else if (part == "check_lid_tray") {
    intersection() { lid_assembled(); lipo_tray_assembled(); }
} else if (part == "check_hw_enclosure") {
    intersection() {
        union() { case_part(); lid_assembled(); lipo_tray_assembled(); }
        all_hardware();
    }
} else if (part == "check_motor_skin") {
    // material between motor face and outside: expect a disc of motor_skin_t
    intersection() {
        case_part();
        translate([motor_cx, motor_cy, 0]) cylinder(d = motor_d, h = motor_skin_t + 0.001);
    }
}
