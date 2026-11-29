// Measured part dimensions for the Oracle receiver box (mm, owner's calipers).
// include <oracle_parts.scad> from the enclosure design.

// Lonely Binary USB-C PD trigger board (measured 2026-11-28)
pd_w          = 11.71;   // board width
pd_l          = 26.15;   // board length
pd_l_usb      = 27.12;   // length including the USB-C receptacle's overhang
pd_t          = 1.92;    // board thickness
pd_usb_top    = 4.72;    // bottom of board to top of USB-C receptacle
pd_part_h     = 3.2;     // top of board to top of the tallest chip
pd_hdr_pitch  = 2.54;    // output header holes (2 pins)
pd_term_pitch = 3.5;     // output screw-terminal holes (2 pins)
// No mounting holes. Output (+/-) has two 2-hole footprints: header pins at
// 2.54 mm pitch (measured ~2.42) and screw terminal at 3.5 mm pitch (measured
// ~3.5). Only the 2.54 mm one fits perfboard. Mount on straight or
// right-angle headers into perfboard, or in a printed slot.

// Borsuer panel barrel jack, 5.5 x 2.1 mm (measured 2026-11-28)
barrel_thread_od = 10.8;   // outside of threads
barrel_thread_id = 9.5;    // root of threads
barrel_flange_d  = 12.5;   // knurled flange on the outside of the panel
barrel_nut_af    = 13.7;   // nut, across flats (across corners = af / cos 30 = 15.8)
barrel_hole_d    = 11.4;   // drawn panel hole: thread OD + ~0.5 (this printer prints holes ~0.4-0.5 undersize)
barrel_gap       = 1.0;    // unthreaded length, flange underside to first thread
barrel_thread_l  = 7.4;    // threaded length
barrel_body_l    = 5.0;    // narrower body behind the threads (contacts), before the solder lugs
barrel_washer_t  = 1.4;    // tethered rubber dust-plug washer, under the flange
barrel_nut_t     = 2.5;    // nut thickness
barrel_lockw_t   = 1.25;   // lock washer (inside, under the nut)
barrel_lockw_od  = 14.15;  // lock washer outside diameter
barrel_pocket_d  = 18;     // inside clear zone: nut corners 15.8 + room for a nut driver/wrench
// Grip = gap + thread - rubber washer = 7.0 mm for wall + lock washer + nut.
// Max wall = 7.0 - 1.25 - 2.5 = 3.25 mm with the nut fully on the thread.
// The rubber washer covers the unthreaded gap, so any thinner wall clamps.
barrel_wall      = 2.5;    // wall at the jack: leaves ~0.75 mm of thread past the nut
// Leave room outside for the plug to swing.

// Heat-set M3 inserts: drawn hole sizes from insert_test.scad (2026-11-23)
insert_long_hole  = 5.4; // 5.75 OD x 6.66 L
insert_short_hole = 5.6; // 5.65 OD x 3.85 L

// RadioShack 276-0148 dual perfboard (package: 1-3/4 x 3-5/8 in = 44 x 92 mm;
// snaps in half; takes 20-pin DIPs so 2.54 mm pitch). One half (~44 x 46 mm,
// verify after snapping) is plenty for the inverter.
perf_w      = 44;
perf_l      = 92;
perf_half_l = 46;    // verify after snapping
perf_pitch  = 2.54;
perf_t      = 1.84;  // measured 2026-11-28
